import 'package:flutter/widgets.dart';

import '../signal.dart';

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
  final ReadSignal<T> signal;

  /// Builds the content from the current value.
  final ObserverBuilder<T> builder;

  /// A subtree that does not depend on the value; passed to [builder].
  final Widget? child;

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
