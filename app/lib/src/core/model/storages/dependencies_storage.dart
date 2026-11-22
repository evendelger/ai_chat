import 'dart:async';

import 'package:ai_chat/src/core/api/api_client.dart';
import 'package:ai_chat/src/core/constant/config.dart';
import 'package:ai_chat/src/core/utils/client_id_storage.dart';
import 'package:ai_chat/src/core/utils/logger.dart';
import 'package:ai_chat/src/core/ws/ws.dart';
import 'package:client_api/client_api.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract class IDependenciesStorage {
  Dio get dio;
  SharedPreferences get sharedPreferences;
  ClientApi get client;
  FlutterSecureStorage get secureStorage;

  /// UUID устройства для заголовка `X-Client-Id`
  String get clientId;
  IWsClient get wsClient;

  void close();
}

final class DependenciesStorage implements IDependenciesStorage {
  DependenciesStorage._({
    required this.dio,
    required this.sharedPreferences,
    required this.client,
    required this.secureStorage,
    required this.clientId,
    required this.wsClient,
  });

  static Future<DependenciesStorage> create({
    required SharedPreferences sharedPreferences,
  }) async {
    const secureStorage = FlutterSecureStorage();

    final clientId = await ClientIdStorage(secureStorage).getOrCreate();

    final apiClient = ApiClient(
      talker: mainTalker,
      baseUrl: Config.apiBaseUrl,
      appToken: Config.appToken,
      clientId: clientId,
    );
    final dio = apiClient.dio;

    final client = ClientApi(
      dio,
      baseUrl: Config.apiBaseUrl,
    );

    // connect() не ждёт подключения: если сервер недоступен, старт
    // приложения не блокируется, клиент сам переподключается в фоне
    final wsClient = WsClient(
      uri: Uri.parse(Config.wsUrl),
      headers: {
        'Authorization': 'Bearer ${Config.appToken}',
        'X-Client-Id': clientId,
      },
    )..connect();

    return DependenciesStorage._(
      dio: dio,
      sharedPreferences: sharedPreferences,
      client: client,
      secureStorage: secureStorage,
      clientId: clientId,
      wsClient: wsClient,
    );
  }

  @override
  final Dio dio;

  @override
  final SharedPreferences sharedPreferences;

  @override
  final ClientApi client;

  @override
  final FlutterSecureStorage secureStorage;

  @override
  final String clientId;

  @override
  final IWsClient wsClient;

  @override
  void close() {
    dio.close();
    unawaited(wsClient.close());
  }
}
