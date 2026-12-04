import 'package:ai_chat/src/core/model/model.dart';
import 'package:ai_chat/src/core/widget/widget.dart';
import 'package:material_ui/material_ui.dart';

class RepositoryScope extends Scope {
  const RepositoryScope({
    required this.storage,
    required super.child,
    super.key,
  });

  static const DelegateAccess<_RepositoryScopeDelegate> _delegateOf =
      Scope.delegateOf<RepositoryScope, _RepositoryScopeDelegate>;

  final IRepositoryStorage storage;

  static IRepositoryStorage of(BuildContext context) =>
      _delegateOf(context).storage;

  @override
  ScopeDelegate<RepositoryScope> createDelegate() => _RepositoryScopeDelegate();
}

class _RepositoryScopeDelegate extends ScopeDelegate<RepositoryScope> {
  IRepositoryStorage get storage => widget.storage;
}
