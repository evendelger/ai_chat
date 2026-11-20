import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:ai_chat/src/core/model/exceptions/exceptions.dart';
import 'package:ai_chat/src/core/utils/utils.dart';
import 'package:ai_chat/src/core/ws/ws.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:rxdart/rxdart.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/status.dart' as close_codes;

/// {@template ws_client}
/// WebSocket-клиент с автоматическим переподключением.
///
/// Протокол чата не знает: отдаёт входящие JSON-объекты как
/// `Map<String, Object?>` и принимает такие же на отправку. Разбор в
/// `ServerEvent` и сборка `ClientCommand` — дело репозитория.
///
/// [status] и [messages] живут всё время жизни клиента, а канал под ними
/// пересоздаётся при каждом переподключении. Подписчики переподключений не
/// замечают, кроме смены [status].
/// {@endtemplate}
abstract interface class IWsClient {
  /// Статус соединения. Новый подписчик сразу получает текущее значение
  Stream<WsStatus> get status;

  /// Текущий статус синхронно — для проверок и начального состояния bloc
  WsStatus get currentStatus;

  /// Входящие сообщения сервера (broadcast). Без подписчиков теряются
  Stream<Map<String, Object?>> get messages;

  /// Запускает подключение и не ждёт его результата: исход виден в
  /// [status]. Повторный вызов при `connecting`/`connected` ничего не делает,
  /// при `reconnecting` — подключается сразу, не дожидаясь таймера
  void connect();

  /// Отправляет JSON-объект.
  ///
  /// Бросает [NetworkException], если соединение не `connected`. Очереди
  /// нет намеренно: вопрос, отправленный повторно после реконнекта, мог бы
  /// дойти до сервера дважды
  void send(Map<String, Object?> json);

  /// Закрывает соединение навсегда. После вызова клиент не переподключится
  Future<void> close();
}

/// {@macro ws_client}
final class WsClient implements IWsClient {
  /// {@macro ws_client}
  WsClient({required this._uri, required this._headers}) {
    // iOS убивает сокеты приложения в фоне. При возврате переподключаемся
    // сразу, а не ждём таймер backoff, который мог дорасти до 30 с
    _lcListener = AppLifecycleListener(
      onResume: () {
        if (_disposed) return;
        if (_status.value != WsStatus.connected) {
          _retryCount = 0;
          connect();
        }
      },
    );
  }

  final Uri _uri;

  /// Заголовки handshake. WebSocket передаёт их только в первом HTTP-запросе
  /// (upgrade), поэтому нужен `IOWebSocketChannel`: кросс-платформенный
  /// `WebSocketChannel.connect` заголовки задавать не умеет
  final Map<String, String> _headers;

  /// `BehaviorSubject` помнит последнее значение: подписчик, пришедший позже,
  /// сразу узнаёт текущий статус
  final _status = BehaviorSubject<WsStatus>.seeded(WsStatus.offline);
  final _messages = StreamController<Map<String, Object?>>.broadcast();

  /// Текущий канал. Одноразовый: на каждое подключение создаётся новый.
  /// Не `null` только в статусе `connected`
  IOWebSocketChannel? _channel;
  StreamSubscription<Object?>? _subscription;

  Timer? _reconnectTimer;

  /// Номер попытки подряд для [Backoff]. Сбрасывается на первом входящем
  /// сообщении, а не на `channel.ready`: сервер может принять upgrade и сразу
  /// закрыть соединение, и тогда сброс по `ready` дал бы переподключение
  /// раз в секунду без роста задержки
  int _retryCount = 0;

  /// После `close()` клиент не должен оживать. Флаг проверяется после
  /// каждого `await` и в колбэках таймера и lifecycle
  bool _disposed = false;

  final _backoff = Backoff(
    initial: const Duration(seconds: 1),
    max: const Duration(seconds: 30),
    random: Random(),
  );

  late final AppLifecycleListener _lcListener;

  @override
  Stream<WsStatus> get status => _status.stream;

  @override
  WsStatus get currentStatus => _status.value;

  @override
  Stream<Map<String, Object?>> get messages => _messages.stream;

  @override
  void connect() => unawaited(_connect());

  Future<void> _connect() async {
    if (_disposed) return;
    // Одна попытка за раз. Новый канал создаётся только после того, как
    // старый закрылся (onDone), поэтому колбэки старого канала не могут
    // сработать поверх нового
    if ([WsStatus.connecting, WsStatus.connected].contains(_status.value)) {
      return;
    }
    // Ручной connect() (например, из onResume) отменяет ожидающий таймер,
    // иначе он позже запустил бы вторую попытку
    _reconnectTimer?.cancel();

    _setStatus(WsStatus.connecting);

    final channel = IOWebSocketChannel.connect(
      _uri,
      headers: _headers,
      // Протокольные ping-кадры: без pong за интервал соединение считается
      // мёртвым и закрывается. TCP сам об обрыве не сообщает. Ping также
      // продлевает 60-секундный дедлайн чтения на сервере
      pingInterval: const Duration(seconds: 20),
      connectTimeout: const Duration(seconds: 10),
    );

    try {
      // Завершается после ответа 101 Switching Protocols. Сервер недоступен,
      // таймаут, 401 (неверный APP_TOKEN) — всё приходит сюда исключением
      await channel.ready;
    } on Object catch (e, st) {
      // Ожидаемая ситуация при отсутствии сети, поэтому warning, а не error
      mainTalker.warning('WS: не удалось подключиться', e, st);
      _scheduleReconnect();
      return;
    }

    // Пока ждали ready, клиент могли закрыть
    if (_disposed) {
      await channel.sink.close(close_codes.normalClosure);
      return;
    }

    _channel = channel;
    _setStatus(WsStatus.connected);

    // Подписываемся после ready: stream single-subscription и буферизует
    // данные, так что сообщения, пришедшие раньше listen, не теряются
    _subscription = channel.stream.listen(
      _onData,
      // После ошибки стрим всё равно закрывается и вызывает onDone. Решения
      // принимаются только там, чтобы реконнект не запустился дважды
      onError: (Object error, StackTrace st) {
        mainTalker.warning('WS: ошибка соединения', error, st);
      },
      onDone: _onDone,
    );
  }

  void _onData(Object? data) {
    // Сервер ответил хоть чем-то (первым всегда идёт `ready`) — соединение
    // настоящее, задержка backoff начинается заново
    _retryCount = 0;

    if (data is! String) {
      mainTalker.warning('WS: бинарный кадр проигнорирован');
      return;
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(data);
    } on FormatException catch (e, st) {
      mainTalker.warning('WS: невалидный JSON', e, st);
      return;
    }

    if (decoded is Map<String, Object?>) {
      _messages.add(decoded);
    } else {
      mainTalker.warning('WS: ожидался JSON-объект, пришло: $data');
    }
  }

  void _onDone() {
    // 1000 — нормальное закрытие, 1001 — сервер останавливается,
    // null — кадра close не было, соединение просто оборвалось
    final channel = _channel;
    mainTalker.info(
      'WS: соединение закрыто, '
      'code=${channel?.closeCode}, reason=${channel?.closeReason}',
    );

    _channel = null;
    _scheduleReconnect();
  }

  /// Единственное место, где меняется статус: все переходы видны в логе
  void _setStatus(WsStatus status) {
    // После close() subject закрыт, и add() бросил бы StateError
    if (_disposed) return;

    _status.add(status);
    mainTalker.log(status);
  }

  @override
  void send(Map<String, Object?> json) {
    if (_status.value != WsStatus.connected) {
      throw const NetworkException();
    } else {
      _channel!.sink.add(jsonEncode(json));
    }
  }

  void _scheduleReconnect() {
    if (_disposed) return;

    // Сразу reconnecting, без промежуточного offline: offline значит
    // «переподключаться не будем», и UI мигнул бы «нет соединения»
    _setStatus(WsStatus.reconnecting);
    final delay = _backoff.next(retryCount: _retryCount++);
    _reconnectTimer = Timer(delay, connect);
  }

  @override
  Future<void> close() async {
    // Флаг первым: всё, что проснётся после await ниже, увидит его и выйдет
    _disposed = true;
    _reconnectTimer?.cancel();
    _lcListener.dispose();
    // Подписку отменяем до закрытия канала: после close() колбэки канала
    // (_onData, _onDone) вызываться не должны
    await _subscription?.cancel();
    await _channel?.sink.close(close_codes.normalClosure);
    await _status.close();
    await _messages.close();
  }
}
