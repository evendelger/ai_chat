import 'package:ai_chat/src/core/extension/extension.dart';
import 'package:ai_chat/src/core/model/model.dart';
import 'package:ai_chat/src/feature/chat/model/chat_exception.dart';
import 'package:ai_chat/src/feature/chats/model/chats_exception.dart';
import 'package:flutter/widgets.dart';

extension AppExceptionLocalizedX on AppException {
  /// Текст ошибки для пользователя.
  ///
  /// Ошибки фич — по типу операции: так текст не зависит от языка сообщения
  /// сервера. Кейсы фич стоят раньше [ApiException], иначе их перехватит он
  String localized(BuildContext context) {
    final l10n = context.l10n;

    return switch (this) {
      NetworkException() => l10n.errorNetwork,
      UnauthorizedException() => l10n.errorUnauthorized,
      ChatException(:final type) => switch (type) {
        ChatErrorType.getMessages => l10n.chatErrorGetMessages,
        ChatErrorType.busy => l10n.chatErrorBusy,
        ChatErrorType.rateLimited => l10n.chatErrorRateLimited,
        ChatErrorType.provider => l10n.chatErrorProvider,
        ChatErrorType.unknown => l10n.chatErrorUnknown,
      },
      ChatsException(:final type) => switch (type) {
        ChatsErrorType.getChats => l10n.chatsErrorGetChats,
        ChatsErrorType.deleteChat => l10n.chatsErrorDeleteChat,
        ChatsErrorType.unknown => l10n.errorUnknown,
      },
      final ApiException e => e.message ?? l10n.errorUnknown,
      _ => l10n.errorUnknown,
    };
  }
}
