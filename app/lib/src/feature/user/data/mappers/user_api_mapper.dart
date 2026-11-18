import 'package:ai_chat/src/feature/user/model/user.dart';
import 'package:client_api/client_api.dart';

extension UserApiMapper on UserDto {
  User toDomain() => User(
    id: id,
    name: name,
    phone: phone,
    avatar: avatar,
  );
}
