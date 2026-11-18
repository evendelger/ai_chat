import 'package:ai_chat/src/core/extension/extension.dart';
import 'package:ai_chat/src/core/model/model.dart';
import 'package:flutter/widgets.dart';

extension AppExceptionLocalizedX on AppException {
  String localized(BuildContext context) {
    final l10n = context.l10n;

    return switch (this) {
      final ApiException e => e.message ?? l10n.errorUnknown,
      _ => l10n.errorUnknown,
    };
  }
}
