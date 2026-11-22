import 'package:ai_chat/src/core/api/auth_headers_interceptor.dart';
import 'package:dio/dio.dart';
import 'package:talker_dio_logger/talker_dio_logger.dart';
import 'package:talker_flutter/talker_flutter.dart';

abstract interface class IApiClient {
  Dio get dio;
}

final class ApiClient implements IApiClient {
  const ApiClient({
    required this._talker,
    required this._baseUrl,
    required this._appToken,
    required this._clientId,
  });

  final Talker _talker;

  final String _baseUrl;

  /// Общий токен приложения для `Authorization: Bearer`
  final String _appToken;

  /// UUID устройства для `X-Client-Id`
  final String _clientId;

  static Duration get _timeoutDurarion => const Duration(seconds: 15);

  @override
  Dio get dio => Dio()
    ..options = BaseOptions(
      baseUrl: _baseUrl,
      connectTimeout: _timeoutDurarion,
      receiveTimeout: _timeoutDurarion,
      sendTimeout: _timeoutDurarion,
      headers: {
        'Accept': 'application/json',
      },
      contentType: Headers.jsonContentType,
    )
    ..interceptors.addAll(
      [
        AuthHeadersInterceptor(appToken: _appToken, clientId: _clientId),
        TalkerDioLogger(
          talker: _talker,
          settings: const TalkerDioLoggerSettings(
            printErrorHeaders: false,
          ),
        ),
      ],
    );
}
