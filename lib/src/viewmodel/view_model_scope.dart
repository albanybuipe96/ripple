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
    required T Function() this.create,
    required this.builder,
  }) : _value = null;

  /// Provides a ViewModel that already exists, and does not own it: the scope
  /// never disposes it, whoever made it does.
  ///
  /// For a place that is not under the screen's scope, such as a bottom sheet
  /// or a dialog (they sit under the Navigator), so the widgets inside can
  /// still reach the screen's ViewModel with `context.of<T>()`:
  ///
  /// ```dart
  /// showModalBottomSheet(
  ///   context: context,
  ///   builder: (_) => ViewModelScope<ProfileViewModel>.value(
  ///     value: viewModel,
  ///     builder: (context, viewModel) => const ProfileSheet(),
  ///   ),
  /// );
  /// ```
  ///
  /// If the scope is rebuilt with another ViewModel, the descendants get it.
  const ViewModelScope.value({
    super.key,
    required T value,
    required this.builder,
  })  : create = null,
        _value = value;

  /// Makes the ViewModel. Called once, when the scope enters the tree. Null
  /// for [ViewModelScope.value].
  final T Function()? create;

  final T? _value;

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
  // Made here, and so disposed here; null when the scope was handed one.
  late final T? _owned = widget.create?.call();

  T get _viewModel => _owned ?? widget._value!;

  @override
  void dispose() {
    _owned?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final viewModel = _viewModel;
    return _ScopeProvider<T>(
      viewModel: viewModel,
      child: Builder(
        builder: (context) => widget.builder(context, viewModel),
      ),
    );
  }
}

// Tells dependents to rebuild only if a `.value` scope is given another
// ViewModel; a created one is the same object for the life of the scope.
class _ScopeProvider<T extends ViewModel> extends InheritedWidget {
  const _ScopeProvider({required this.viewModel, required super.child});

  final T viewModel;

  @override
  bool updateShouldNotify(_ScopeProvider<T> oldWidget) =>
      !identical(viewModel, oldWidget.viewModel);
}
