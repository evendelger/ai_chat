import 'package:ai_chat/src/core/constant/constant.dart';
import 'package:material_ui/material_ui.dart';

/// {@template logo}
/// Лого приложкеия
/// {@endtemplate}
class AppLogo extends StatelessWidget {
  /// {@macro logo}
  const AppLogo({super.key});

  @override
  Widget build(BuildContext context) {
    return Assets.icons.logo.svg();
  }
}
