import 'dart:io' show Platform;

import 'package:flutter/widgets.dart' show Size, visibleForTesting;

/// Конфигурация приложения
abstract base class Config {
  /// Environment flavor.
  static final environment = EnvironmentFlavor.from(
    const String.fromEnvironment('ENVIRONMENT', defaultValue: 'development'),
  );

  /// Base url for api.
  static final apiBaseUrl = _resolveLocalhost(
    const String.fromEnvironment('API_BASE_URL'),
  );

  /// Адрес WebSocket-эндпоинта сервера (`ws://…/ws`, `wss://…/ws`)
  static final wsUrl = _resolveLocalhost(
    const String.fromEnvironment('WS_URL'),
  );

  /// Общий токен приложения для `Authorization: Bearer`.
  ///
  /// Извлекаем из сборки: защищает квоту LLM от случайных людей,
  /// но не от атакующего.
  static const appToken = String.fromEnvironment('APP_TOKEN');

  /// Support url.
  static const supportUrl = String.fromEnvironment('SUPPORT_URL');

  /// Site url.
  static const siteUrl = String.fromEnvironment('SITE_URL');

  /// Store url.
  static String storeUrl = Platform.isIOS
      ? const String.fromEnvironment('APP_STORE_URL')
      : const String.fromEnvironment('PLAY_STORE_URL');

  /// Application name
  static const appName = 'AI Chat';

  /// Префикс ключей в SharedPreferences
  static const prefsNamespace = 'ai_chat';

  /// DB file name
  static const dbName = 'app_database.db';

  /// Таймаут соединения с серверером
  static const connectionTimeout = Duration(seconds: 15);

  /// Текущая платформа в строковом формате: `ios` `android`
  static final platform = Platform.isIOS ? 'ios' : 'android';

  /// Дефолтные значение для длительности анимации
  static const animationDuration = Duration(milliseconds: 250);

  static String _resolveLocalhost(String url) =>
      replaceLocalhost(url, isAndroid: Platform.isAndroid);

  /// Подменяет `localhost` в [url] на `10.0.2.2`, если [isAndroid].
  ///
  /// Android-эмулятор видит хост-машину по адресу `10.0.2.2`, а `localhost`
  /// у него — сам эмулятор. iOS-симулятор видит Mac по `localhost`, поэтому
  /// там адрес не меняется. Реальному устройству нужен локальный IP Mac —
  /// его подмена не трогает.
  @visibleForTesting
  static String replaceLocalhost(String url, {required bool isAndroid}) {
    if (!isAndroid) return url;
    final uri = Uri.tryParse(url);
    if (uri == null || !_localHosts.contains(uri.host)) return url;
    return uri.replace(host: '10.0.2.2').toString();
  }

  static const _localHosts = {'localhost', '127.0.0.1'};
}

/// Конфигурация UI
abstract final class UIConfig extends Config {
  /// Общий радиус скругления
  static const double kBorderRadius = 8;

  /// Отступ внутри списка
  static const double kListPadding = 16;

  /// Отступ боковых панелей от краев экрана
  static const double kSidePadding = 20;

  /// Высота картинки сбора
  static const double kCardImageHeight = 420;

  /// Размер растянутой кнопки
  static const kMaxButtonSize = Size.fromHeight(52);

  /// Размер сжатой кнопки
  static const kMinButtonSize = Size(0, 52);

  /// Высота нижнего отступа
  static const double kBottomPadding = 8;
}

/// Конфигурация окружения
enum EnvironmentFlavor {
  /// Development
  development('development'),

  /// Production
  production('production')
  ;

  /// Create environment flavor.
  const EnvironmentFlavor(this.value);

  /// Create environment flavor from string.
  factory EnvironmentFlavor.from(String? value) => switch (value
      ?.trim()
      .toLowerCase()) {
    'development' || 'debug' || 'develop' || 'dev' => development,
    'production' || 'release' || 'prod' || 'prd' => production,
    _ =>
      const bool.fromEnvironment('dart.vm.product') ? production : development,
  };

  /// development, staging, production
  final String value;

  /// Whether the environment is development.
  bool get isDevelopment => this == development;

  /// Whether the environment is production.
  bool get isProduction => this == production;
}
