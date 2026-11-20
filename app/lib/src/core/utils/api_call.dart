import 'package:ai_chat/src/core/extension/extension.dart';
import 'package:ai_chat/src/core/model/model.dart';
import 'package:ai_chat/src/core/utils/logger.dart';
import 'package:client_api/client_api.dart';
import 'package:dio/dio.dart';

Future<T> apiCall<T, E extends AppException>(
  Future<T> Function() body, {
  required E fallback,
  required E Function(String message) fromMessage,
}) async {
  try {
    return await body();
  } on AppException {
    rethrow; // уже типизирована
  } on DioException catch (e) {
    e.throwCustom(
      e.stackTrace,
      unknownError: fallback,
      errorBuilder: fromMessage,
    );
  } on Object catch (e, st) {
    mainTalker.handle(
      e,
      st,
    ); // иначе TypeError в маппере молча станет «не удалось загрузить»
    Error.throwWithStackTrace(fallback, st);
  }
}

extension ApiResponseX<T> on ApiResponse<T> {
  /// Пустой `data` превратится в `fallback` веткой `on Object`
  T requireData() => data ?? (throw StateError('ApiResponse.data is null'));
}
