import 'package:flutter/widgets.dart';

import 'view_model.dart';

/// Builds the content of a [ViewModelScope] from its ViewModel.
typedef ViewModelScopeBuilder<T extends ViewModel> = Widget Function(
  BuildContext context,
  T viewModel,
);

/// Shorter ways to reach the nearest [ViewModelScope]'s ViewModel.
///
/// ```dart
/// final vm = context.of<ProfileViewModel>();
/// ```
///
/// The same as [ViewModelScope.of]: it does not make the widget rebuild when
/// the ViewModel changes.
extension ViewModelContext on BuildContext {
  /// The nearest [T] above this context. Throws if there is none.
  T of<T extends ViewModel>() => ViewModelScope.of<T>(this);

  /// The nearest [T] above this context, or null if there is none.
  T? maybeOf<T extends ViewModel>() => ViewModelScope.maybeOf<T>(this);
}

/// Creates a [ViewModel] when this widget enters the tree, hands it to
/// [builder] and to every descendant, and disposes it when the widget leaves.
///
/// ```dart
/// ViewModelScope<ProfileViewModel>(
///   create: () => ProfileViewModel(api),
///   builder: (context, vm) => ProfileView(vm),
/// )
/// ```
///
/// Descendants that are far from the builder can get it with
/// [ViewModelScope.of] or `context.of<T>()`. That does not make them rebuild when the ViewModel
/// changes: the ViewModel is the same object for the life of the scope, and
/// widgets listen to its signals through `Observer`.
class ViewModelScope<T extends ViewModel> extends StatefulWidget {
  /// Creates a scope.
  const ViewModelScope({
    super.key,
    required this.create,
    required this.builder,
  });

  /// Makes the ViewModel. Called once, when the scope enters the tree.
  final T Function() create;

  /// Builds the content.
  final ViewModelScopeBuilder<T> builder;

  /// The nearest [T] above [context]. Throws if there is none.
  static T of<T extends ViewModel>(BuildContext context) {
    final found = maybeOf<T>(context);
    if (found == null) {
      throw FlutterError(
        'No ViewModelScope<$T> found above this context.\n'
        'Wrap the screen in a ViewModelScope<$T>.',
      );
    }
    return found;
  }

  /// The nearest [T] above [context], or null if there is none.
  static T? maybeOf<T extends ViewModel>(BuildContext context) {
    final provider = context.getInheritedWidgetOfExactType<_ScopeProvider<T>>();
    return provider?.viewModel;
  }

  @override
  State<ViewModelScope<T>> createState() => _ViewModelScopeState<T>();
}

class _ViewModelScopeState<T extends ViewModel>
    extends State<ViewModelScope<T>> {
  late final T _viewModel = widget.create();

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _ScopeProvider<T>(
        viewModel: _viewModel,
        child: Builder(
          builder: (context) => widget.builder(context, _viewModel),
        ),
      );
}

// Never tells dependents to rebuild: the ViewModel does not change.
class _ScopeProvider<T extends ViewModel> extends InheritedWidget {
  const _ScopeProvider({required this.viewModel, required super.child});

  final T viewModel;

  @override
  bool updateShouldNotify(_ScopeProvider<T> oldWidget) => false;
}
