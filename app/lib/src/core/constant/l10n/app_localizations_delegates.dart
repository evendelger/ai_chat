import 'package:ai_chat/src/core/constant/l10n/arb/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// Делегаты локализации для `MaterialApp.localizationsDelegates`.
///
/// Заменяет `AppLocalizations.localizationsDelegates`: gen-l10n подключает
/// Material- и Cupertino-делегаты из `flutter_localizations`, а виджеты
/// `material_ui` / `cupertino_ui` ищут локализации своих типов и без этих
/// делегатов падают на локали `ru`.
const List<LocalizationsDelegate<dynamic>> appLocalizationsDelegates = [
  AppLocalizations.delegate,
  ...GlobalMaterialLocalizations.delegates,
];
