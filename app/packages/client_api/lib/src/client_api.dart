import 'package:client_api/src/model/chats/dtos/chat_dto.dart';
import 'package:client_api/src/model/chats/dtos/chat_message_dto.dart';
import 'package:client_api/src/model/common/api_response.dart';
import 'package:dio/dio.dart';
import 'package:retrofit/retrofit.dart';

part 'client_api.g.dart';

/// {@template client_api}
/// REST API сервера чата.
/// {@endtemplate}
@RestApi()
abstract class ClientApi {
  /// {@macro client_api}
  factory ClientApi(
    Dio dio, {
    String? baseUrl,
  }) = _ClientApi;

  /// Получить список чатов
  @GET('/chats')
  Future<ApiResponse<List<ChatDto>>> getChats();

  /// Получить сообщения чата
  @GET('/chats/{id}/messages')
  Future<ApiResponse<List<ChatMessageDto>>> getChatMessages({
    @Path('id') required String chatId,
  });

  /// Удалить чат
  @DELETE('/chats/{id}')
  Future<ApiResponse<void>> deleteChat({
    @Path('id') required String chatId,
  });
}
