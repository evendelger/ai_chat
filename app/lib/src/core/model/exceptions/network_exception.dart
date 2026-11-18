import 'package:ai_chat/src/core/model/model.dart';

/// Ошибка отсутствия интернет-соединения
final class NetworkException implements AppException {
  const NetworkException();
}

/// Сервер ответил 401: неверный или отсутствующий `APP_TOKEN`
final class UnauthorizedException implements AppException {
  const UnauthorizedException();
}
