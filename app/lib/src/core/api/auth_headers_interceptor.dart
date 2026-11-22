import 'package:dio/dio.dart';

/// {@template auth_headers_interceptor}
/// Добавляет к каждому REST-запросу `Authorization: Bearer <appToken>`
/// и `X-Client-Id: <clientId>` — те же заголовки, что и в хендшейке WebSocket.
///
/// Без них сервер отвечает 401 (`RequireAuth`).
/// {@endtemplate}
final class AuthHeadersInterceptor extends Interceptor {
  /// {@macro auth_headers_interceptor}
  const AuthHeadersInterceptor({
    required this._appToken,
    required this._clientId,
  });

  final String _appToken;
  final String _clientId;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.headers['Authorization'] = 'Bearer $_appToken';
    options.headers['X-Client-Id'] = _clientId;
    handler.next(options);
  }
}
