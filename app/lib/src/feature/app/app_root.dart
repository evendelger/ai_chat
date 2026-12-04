import 'package:ai_chat/src/core/model/model.dart';
import 'package:ai_chat/src/core/widget/widget.dart';
import 'package:ai_chat/src/feature/app/widget/app_configuration.dart';
import 'package:ai_chat/src/feature/app/widget/app_scope.dart';
import 'package:material_ui/material_ui.dart';

class AppRoot extends StatelessWidget {
  const AppRoot({
    required this.dependencies,
    required this.repositories,
    super.key,
  });

  final IDependenciesStorage dependencies;

  final IRepositoryStorage repositories;

  @override
  Widget build(BuildContext context) {
    return DependenciesScope(
      storage: dependencies,
      child: RepositoryScope(
        storage: repositories,
        child: const AppScope(
          child: AppConfiguration(),
        ),
      ),
    );
  }
}
