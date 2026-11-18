// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Russian (`ru`).
class AppLocalizationsRu extends AppLocalizations {
  AppLocalizationsRu([String locale = 'ru']) : super(locale);

  @override
  String get appName => 'AI Chat';

  @override
  String get chatLabel => 'Чат';

  @override
  String get emptyText => 'Здесь пока пусто';

  @override
  String get darkThemeLabel => 'Темная тема';

  @override
  String get lightThemeLabel => 'Светлая тема';

  @override
  String get systemThemeLabel => 'Системная тема';

  @override
  String get yesLabel => 'Да';

  @override
  String get noLabel => 'Нет';

  @override
  String get actionSend => 'Отправить';

  @override
  String get actionDelete => 'Удалить';

  @override
  String get actionCancel => 'Отмена';

  @override
  String get actionConfirm => 'Подтвердить';

  @override
  String get actionRetry => 'Повторить';

  @override
  String get error => 'Ошибка';

  @override
  String get errorUnknown => 'Неизвестная ошибка, попробуйте позже';

  @override
  String get errorSomethingWrong => 'Что-то пошло не так.\nПопробуйте позже.';

  @override
  String get errorGetData => 'Произошла ошибка при получении данных';

  @override
  String get errorEmptyHeader => 'Пусто';

  @override
  String get errorEmptyText => 'Нет данных для отображения.';
}
