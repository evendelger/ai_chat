import 'package:dio/dio.dart';
import 'package:retrofit/retrofit.dart';

part 'client_api.g.dart';

/// {@template client_api}
/// REST API сервера чата.
///
/// Эндпоинты чатов (`chats`, `chats/{id}/messages`) добавляются на шаге 8
/// плана.
/// {@endtemplate}
@RestApi()
abstract class ClientApi {
  /// {@macro client_api}
  factory ClientApi(
    Dio dio, {
    String? baseUrl,
  }) = _ClientApi;
}
