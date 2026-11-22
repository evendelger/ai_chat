import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ru.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'arb/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('ru')];

  /// No description provided for @appName.
  ///
  /// In ru, this message translates to:
  /// **'AI Chat'**
  String get appName;

  /// No description provided for @chatLabel.
  ///
  /// In ru, this message translates to:
  /// **'Чат'**
  String get chatLabel;

  /// No description provided for @chatNew.
  ///
  /// In ru, this message translates to:
  /// **'Новый чат'**
  String get chatNew;

  /// No description provided for @chatOpenMenu.
  ///
  /// In ru, this message translates to:
  /// **'Открыть меню'**
  String get chatOpenMenu;

  /// No description provided for @chatWelcomeTitle.
  ///
  /// In ru, this message translates to:
  /// **'Чем могу помочь?'**
  String get chatWelcomeTitle;

  /// No description provided for @chatSuggestionExplain.
  ///
  /// In ru, this message translates to:
  /// **'Объясни квантовую запутанность простыми словами'**
  String get chatSuggestionExplain;

  /// No description provided for @chatSuggestionCode.
  ///
  /// In ru, this message translates to:
  /// **'Напиши на Dart функцию быстрой сортировки'**
  String get chatSuggestionCode;

  /// No description provided for @chatSuggestionPlan.
  ///
  /// In ru, this message translates to:
  /// **'Составь план тренировок на неделю'**
  String get chatSuggestionPlan;

  /// No description provided for @chatSuggestionIdeas.
  ///
  /// In ru, this message translates to:
  /// **'Придумай идеи для пет-проекта на Flutter'**
  String get chatSuggestionIdeas;

  /// No description provided for @chatInputHint.
  ///
  /// In ru, this message translates to:
  /// **'Спросите что-нибудь'**
  String get chatInputHint;

  /// No description provided for @chatStop.
  ///
  /// In ru, this message translates to:
  /// **'Остановить'**
  String get chatStop;

  /// No description provided for @chatScrollToBottom.
  ///
  /// In ru, this message translates to:
  /// **'Вниз'**
  String get chatScrollToBottom;

  /// No description provided for @chatConnecting.
  ///
  /// In ru, this message translates to:
  /// **'Подключение…'**
  String get chatConnecting;

  /// No description provided for @chatOffline.
  ///
  /// In ru, this message translates to:
  /// **'Нет соединения'**
  String get chatOffline;

  /// No description provided for @chatAnswerCancelled.
  ///
  /// In ru, this message translates to:
  /// **'Остановлено'**
  String get chatAnswerCancelled;

  /// No description provided for @chatAnswerInterrupted.
  ///
  /// In ru, this message translates to:
  /// **'Ответ прерван'**
  String get chatAnswerInterrupted;

  /// No description provided for @chatCopy.
  ///
  /// In ru, this message translates to:
  /// **'Скопировать'**
  String get chatCopy;

  /// No description provided for @chatCopyCode.
  ///
  /// In ru, this message translates to:
  /// **'Скопировать код'**
  String get chatCopyCode;

  /// No description provided for @chatDeleteTitle.
  ///
  /// In ru, this message translates to:
  /// **'Удалить чат?'**
  String get chatDeleteTitle;

  /// No description provided for @chatDeleteText.
  ///
  /// In ru, this message translates to:
  /// **'Чат «{title}» будет удалён без возможности восстановления.'**
  String chatDeleteText(String title);

  /// No description provided for @chatsEmpty.
  ///
  /// In ru, this message translates to:
  /// **'Чатов пока нет'**
  String get chatsEmpty;

  /// No description provided for @chatErrorGetMessages.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось загрузить сообщения'**
  String get chatErrorGetMessages;

  /// No description provided for @chatErrorBusy.
  ///
  /// In ru, this message translates to:
  /// **'Дождитесь окончания ответа'**
  String get chatErrorBusy;

  /// No description provided for @chatErrorRateLimited.
  ///
  /// In ru, this message translates to:
  /// **'Лимит запросов исчерпан, попробуйте позже'**
  String get chatErrorRateLimited;

  /// No description provided for @chatErrorProvider.
  ///
  /// In ru, this message translates to:
  /// **'Модель не ответила, попробуйте ещё раз'**
  String get chatErrorProvider;

  /// No description provided for @chatErrorUnknown.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось получить ответ'**
  String get chatErrorUnknown;

  /// No description provided for @chatsErrorGetChats.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось загрузить чаты'**
  String get chatsErrorGetChats;

  /// No description provided for @chatsErrorDeleteChat.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось удалить чат'**
  String get chatsErrorDeleteChat;

  /// No description provided for @emptyText.
  ///
  /// In ru, this message translates to:
  /// **'Здесь пока пусто'**
  String get emptyText;

  /// No description provided for @darkThemeLabel.
  ///
  /// In ru, this message translates to:
  /// **'Темная тема'**
  String get darkThemeLabel;

  /// No description provided for @lightThemeLabel.
  ///
  /// In ru, this message translates to:
  /// **'Светлая тема'**
  String get lightThemeLabel;

  /// No description provided for @systemThemeLabel.
  ///
  /// In ru, this message translates to:
  /// **'Системная тема'**
  String get systemThemeLabel;

  /// No description provided for @yesLabel.
  ///
  /// In ru, this message translates to:
  /// **'Да'**
  String get yesLabel;

  /// No description provided for @noLabel.
  ///
  /// In ru, this message translates to:
  /// **'Нет'**
  String get noLabel;

  /// No description provided for @actionSend.
  ///
  /// In ru, this message translates to:
  /// **'Отправить'**
  String get actionSend;

  /// No description provided for @actionDelete.
  ///
  /// In ru, this message translates to:
  /// **'Удалить'**
  String get actionDelete;

  /// No description provided for @actionCancel.
  ///
  /// In ru, this message translates to:
  /// **'Отмена'**
  String get actionCancel;

  /// No description provided for @actionConfirm.
  ///
  /// In ru, this message translates to:
  /// **'Подтвердить'**
  String get actionConfirm;

  /// No description provided for @actionRetry.
  ///
  /// In ru, this message translates to:
  /// **'Повторить'**
  String get actionRetry;

  /// No description provided for @copiedLabel.
  ///
  /// In ru, this message translates to:
  /// **'Скопировано'**
  String get copiedLabel;

  /// No description provided for @error.
  ///
  /// In ru, this message translates to:
  /// **'Ошибка'**
  String get error;

  /// No description provided for @errorUnknown.
  ///
  /// In ru, this message translates to:
  /// **'Неизвестная ошибка, попробуйте позже'**
  String get errorUnknown;

  /// No description provided for @errorNetwork.
  ///
  /// In ru, this message translates to:
  /// **'Нет соединения с сервером'**
  String get errorNetwork;

  /// No description provided for @errorUnauthorized.
  ///
  /// In ru, this message translates to:
  /// **'Неверный токен приложения'**
  String get errorUnauthorized;

  /// No description provided for @errorSomethingWrong.
  ///
  /// In ru, this message translates to:
  /// **'Что-то пошло не так.\nПопробуйте позже.'**
  String get errorSomethingWrong;

  /// No description provided for @errorGetData.
  ///
  /// In ru, this message translates to:
  /// **'Произошла ошибка при получении данных'**
  String get errorGetData;

  /// No description provided for @errorEmptyHeader.
  ///
  /// In ru, this message translates to:
  /// **'Пусто'**
  String get errorEmptyHeader;

  /// No description provided for @errorEmptyText.
  ///
  /// In ru, this message translates to:
  /// **'Нет данных для отображения.'**
  String get errorEmptyText;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ru'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ru':
      return AppLocalizationsRu();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
