import 'package:ai_chat/src/core/constant/constant.dart';
import 'package:ai_chat/src/core/model/model.dart';
import 'package:ai_chat/src/core/widget/widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keyboard_controller/keyboard_controller.dart';

/// Хелпер для рендеринга виджета с локализациями приложения
extension PumpApp on WidgetTester {
  /// [repository] нужен виджетам, которые создают свои scope, например
  /// `ChatScope`
  Future<void> pumpApp(Widget widget, {IRepositoryStorage? repository}) {
    final app = MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => KeyboardScope(child: child!),
      home: widget,
    );

    return pumpWidget(
      repository == null
          ? app
          : RepositoryScope(storage: repository, child: app),
    );
  }
}
