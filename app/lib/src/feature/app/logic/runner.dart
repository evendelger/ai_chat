import 'dart:async';

import 'package:ai_chat/src/core/extension/extension.dart';
import 'package:ai_chat/src/core/model/model.dart';
import 'package:ai_chat/src/core/utils/utils.dart';
import 'package:ai_chat/src/feature/app/app_root.dart';
import 'package:ai_chat/src/feature/app/widget/app_error.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:talker_bloc_logger/talker_bloc_logger_observer.dart';
import 'package:talker_bloc_logger/talker_bloc_logger_settings.dart';

/// {@template main_runner}
/// Точка входа приложения: инициализация биндингов, логирования,
/// зависимостей и репозиториев.
/// {@endtemplate}
mixin MainRunner {
  static void _amendFlutterError() {
    const log = AppLogger.logFlutterError;

    FlutterError.onError = FlutterError.onError?.amend(log) ?? log;
  }

  static void _runZoned<T>(T Function() body) =>
      runZonedGuarded(body, AppLogger.logZoneError);

  /// {@macro main_runner}
  static Future<void> run() async => _runZoned(
    () async {
      final wb = WidgetsFlutterBinding.ensureInitialized();
      FlutterNativeSplash.preserve(widgetsBinding: wb);

      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
      ]);

      _amendFlutterError();

      Bloc.observer = TalkerBlocObserver(
        talker: mainTalker,
        settings: TalkerBlocLoggerSettings(
          printCreations: true,
          printClosings: true,
          printStateFullData: false,
          transitionFilter: (bloc, transition) => true,
          eventFilter: (bloc, event) => true,
        ),
      );

      try {
        final sharedPreferences = await SharedPreferences.getInstance();

        final dependencies = await DependenciesStorage.create(
          sharedPreferences: sharedPreferences,
        );

        final repositories = RepositoryStorage(
          sharedPreferences: sharedPreferences,
          clientApi: dependencies.client,
          wsClient: dependencies.wsClient,
        );

        FlutterNativeSplash.remove();

        return runApp(
          AppRoot(
            dependencies: dependencies,
            repositories: repositories,
          ),
        );
      } on Object catch (error, stackTrace) {
        mainTalker.handle(error, stackTrace);
        FlutterNativeSplash.remove();
        return runApp(AppError(error: error));
      }
    },
  );
}
