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
  String get chatNew => 'Новый чат';

  @override
  String get chatOpenMenu => 'Открыть меню';

  @override
  String get chatWelcomeTitle => 'Чем могу помочь?';

  @override
  String get chatSuggestionExplain =>
      'Объясни квантовую запутанность простыми словами';

  @override
  String get chatSuggestionCode => 'Напиши на Dart функцию быстрой сортировки';

  @override
  String get chatSuggestionPlan => 'Составь план тренировок на неделю';

  @override
  String get chatSuggestionIdeas => 'Придумай идеи для пет-проекта на Flutter';

  @override
  String get chatInputHint => 'Спросите что-нибудь';

  @override
  String get chatStop => 'Остановить';

  @override
  String get chatScrollToBottom => 'Вниз';

  @override
  String get chatConnecting => 'Подключение…';

  @override
  String get chatOffline => 'Нет соединения';

  @override
  String get chatAnswerCancelled => 'Остановлено';

  @override
  String get chatAnswerInterrupted => 'Ответ прерван';

  @override
  String get chatCopy => 'Скопировать';

  @override
  String get chatCopyCode => 'Скопировать код';

  @override
  String get chatDeleteTitle => 'Удалить чат?';

  @override
  String chatDeleteText(String title) {
    return 'Чат «$title» будет удалён без возможности восстановления.';
  }

  @override
  String get chatsEmpty => 'Чатов пока нет';

  @override
  String get chatErrorGetMessages => 'Не удалось загрузить сообщения';

  @override
  String get chatErrorBusy => 'Дождитесь окончания ответа';

  @override
  String get chatErrorRateLimited =>
      'Лимит запросов исчерпан, попробуйте позже';

  @override
  String get chatErrorProvider => 'Модель не ответила, попробуйте ещё раз';

  @override
  String get chatErrorUnknown => 'Не удалось получить ответ';

  @override
  String get chatsErrorGetChats => 'Не удалось загрузить чаты';

  @override
  String get chatsErrorDeleteChat => 'Не удалось удалить чат';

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
  String get copiedLabel => 'Скопировано';

  @override
  String get error => 'Ошибка';

  @override
  String get errorUnknown => 'Неизвестная ошибка, попробуйте позже';

  @override
  String get errorNetwork => 'Нет соединения с сервером';

  @override
  String get errorUnauthorized => 'Неверный токен приложения';

  @override
  String get errorSomethingWrong => 'Что-то пошло не так.\nПопробуйте позже.';

  @override
  String get errorGetData => 'Произошла ошибка при получении данных';

  @override
  String get errorEmptyHeader => 'Пусто';

  @override
  String get errorEmptyText => 'Нет данных для отображения.';
}
