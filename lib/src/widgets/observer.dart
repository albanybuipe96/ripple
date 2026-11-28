import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../async_signal.dart';

/// Builds the content of an [Observer] from the signal's current [value].
/// [child] is the widget given to the observer, built once and never rebuilt
/// by it.
typedef ObserverBuilder<T> = Widget Function(
  BuildContext context,
  T value,
  Widget? child,
);

/// Rebuilds only its own content when [signal] changes.
///
/// [signal] can be any `ValueListenable`: a ripple signal, or a plain
/// `ValueNotifier` you already have.
///
/// Costs one element and one listener: it does not copy the value, and it
/// allocates nothing when the signal changes. Put anything that does not
/// depend on the value in [child].
class Observer<T> extends StatefulWidget {
  /// Creates an observer of [signal].
  const Observer({
    super.key,
    required this.signal,
    required this.builder,
    this.child,
  });

  /// The value to watch.
  final ValueListenable<T> signal;

  /// Builds the content from the current value.
  final ObserverBuilder<T> builder;

  /// A subtree that does not depend on the value; passed to [builder].
  final Widget? child;

  /// Watches [signal] but rebuilds only when `select(value)` changes.
  ///
  /// Cheaper than `signal.select(...)` plus an [Observer] when the selected
  /// value is used by one widget only: it makes no derived object, only one
  /// comparison per change. [equals] decides what counts as the same.
  static Widget select<S, T>({
    Key? key,
    required ValueListenable<S> signal,
    required T Function(S value) select,
    required ObserverBuilder<T> builder,
    Widget? child,
    bool Function(T a, T b)? equals,
  }) =>
      _SelectObserver<S, T>(
        key: key,
        signal: signal,
        select: select,
        builder: builder,
        equals: equals,
        child: child,
      );

  /// Shows an [AsyncSignal] (or any signal of an [AsyncState]): [data] when
  /// there is data, [loading] while it loads, [error] after a failure.
  ///
  /// While reloading, the previous data stays on screen through [data] unless
  /// [keepPrevious] is false. Without [loading] a loading state shows nothing.
  static Widget async<T>({
    Key? key,
    required ValueListenable<AsyncState<T>> signal,
    required Widget Function(BuildContext context, T value) data,
    required Widget Function(
      BuildContext context,
      Object error,
      StackTrace stackTrace,
    ) error,
    Widget Function(BuildContext context)? loading,
    Widget Function(BuildContext context)? idle,
    bool keepPrevious = true,
  }) =>
      Observer<AsyncState<T>>(
        key: key,
        signal: signal,
        builder: (context, state, _) => switch (state) {
          AsyncData<T>(:final value) => data(context, value),
          AsyncLoading<T>(:final previous) => keepPrevious && previous != null
              ? data(context, previous)
              : loading?.call(context) ?? const SizedBox.shrink(),
          AsyncFailure<T>(error: final e, stackTrace: final st) =>
            error(context, e, st),
          AsyncIdle<T>() =>
            (idle ?? loading)?.call(context) ?? const SizedBox.shrink(),
        },
      );

  @override
  State<Observer<T>> createState() => _ObserverState<T>();
}

class _ObserverState<T> extends State<Observer<T>> {
  @override
  void initState() {
    super.initState();
    widget.signal.addListener(_changed);
  }

  @override
  void didUpdateWidget(Observer<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.signal != widget.signal) {
      oldWidget.signal.removeListener(_changed);
      widget.signal.addListener(_changed);
    }
  }

  @override
  void dispose() {
    widget.signal.removeListener(_changed);
    super.dispose();
  }

  // a shared function, so a change allocates no closure
  void _changed() => setState(_nothing);

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, widget.signal.value, widget.child);
}

void _nothing() {}

class _SelectObserver<S, T> extends StatefulWidget {
  const _SelectObserver({
    super.key,
    required this.signal,
    required this.select,
    required this.builder,
    this.child,
    this.equals,
  });

  final ValueListenable<S> signal;
  final T Function(S value) select;
  final ObserverBuilder<T> builder;
  final Widget? child;
  final bool Function(T a, T b)? equals;

  @override
  State<_SelectObserver<S, T>> createState() => _SelectObserverState<S, T>();
}

class _SelectObserverState<S, T> extends State<_SelectObserver<S, T>> {
  late T _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.select(widget.signal.value);
    widget.signal.addListener(_changed);
  }

  @override
  void didUpdateWidget(_SelectObserver<S, T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.signal != widget.signal) {
      oldWidget.signal.removeListener(_changed);
      widget.signal.addListener(_changed);
    }
    _selected = widget.select(widget.signal.value);
  }

  @override
  void dispose() {
    widget.signal.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    final next = widget.select(widget.signal.value);
    final eq = widget.equals;
    if (eq == null ? _selected == next : eq(_selected, next)) return;
    _selected = next;
    setState(_nothing);
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, _selected, widget.child);
}

/// Builds the content of an [ObserverAll]. [child] is the widget given to the
/// observer, built once and never rebuilt by it.
typedef ObserverAllBuilder = Widget Function(
  BuildContext context,
  Widget? child,
);

/// Rebuilds when any of [signals] changes. One element and one listener per
/// signal, however many signals there are.
///
/// The builder reads the values it needs from the signals itself:
///
/// ```dart
/// ObserverAll(
///   signals: [first, last],
///   builder: (_, __) => Text('${first.value} ${last.value}'),
/// )
/// ```
class ObserverAll extends StatefulWidget {
  /// Creates an observer of all of [signals].
  const ObserverAll({
    super.key,
    required this.signals,
    required this.builder,
    this.child,
  });

  /// The values to watch.
  final List<Listenable> signals;

  /// Builds the content.
  final ObserverAllBuilder builder;

  /// A subtree that does not depend on the values; passed to [builder].
  final Widget? child;

  @override
  State<ObserverAll> createState() => _ObserverAllState();
}

class _ObserverAllState extends State<ObserverAll> {
  @override
  void initState() {
    super.initState();
    _listen(widget.signals);
  }

  @override
  void didUpdateWidget(ObserverAll oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_same(oldWidget.signals, widget.signals)) {
      _unlisten(oldWidget.signals);
      _listen(widget.signals);
    }
  }

  @override
  void dispose() {
    _unlisten(widget.signals);
    super.dispose();
  }

  void _listen(List<Listenable> signals) {
    for (final signal in signals) {
      signal.addListener(_changed);
    }
  }

  void _unlisten(List<Listenable> signals) {
    for (final signal in signals) {
      signal.removeListener(_changed);
    }
  }

  static bool _same(List<Listenable> a, List<Listenable> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!identical(a[i], b[i])) return false;
    }
    return true;
  }

  void _changed() => setState(_nothing);

  @override
  Widget build(BuildContext context) => widget.builder(context, widget.child);
}

/// Builds the content of an [ObserverLayout].
typedef ObserverLayoutBuilder<T> = Widget Function(
  BuildContext context,
  BoxConstraints constraints,
  T value,
  Widget? child,
);

/// Like [Observer], and also knows the space it is given: rebuilds when
/// [signal] changes or when the constraints change.
///
/// Keeps the layout builder inside the observer, so a signal change does not
/// need a layout builder to be rebuilt around it, and the builder runs no
/// side effects of its own.
class ObserverLayout<T> extends StatelessWidget {
  /// Creates a layout-aware observer of [signal].
  const ObserverLayout({
    super.key,
    required this.signal,
    required this.builder,
    this.child,
  });

  /// The value to watch.
  final ValueListenable<T> signal;

  /// Builds the content from the constraints and the current value.
  final ObserverLayoutBuilder<T> builder;

  /// A subtree that does not depend on the value; passed to [builder].
  final Widget? child;

  @override
  Widget build(BuildContext context) => Observer<T>(
        signal: signal,
        child: child,
        builder: (context, value, child) => LayoutBuilder(
          builder: (context, constraints) =>
              builder(context, constraints, value, child),
        ),
      );
}
