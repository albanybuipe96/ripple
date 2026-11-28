import 'package:flutter/widgets.dart';

import '../owned.dart';
import '../signal.dart';

/// Builds the content of a [Local]. [state] is the signal the widget owns;
/// [child] is the widget given to [Local], built once.
typedef LocalBuilder<T> = Widget Function(
  BuildContext context,
  Signal<T> state,
  Widget? child,
);

/// A piece of state that belongs to one small part of the screen.
///
/// Replaces a `StatefulWidget` + `ValueNotifier` + `dispose` for things like a
/// toggle, a counter or a selected tab:
///
/// ```dart
/// Local<bool>(
///   initial: false,
///   builder: (context, open, child) => Column(children: [
///     TextButton(onPressed: open.toggle, child: const Text('Details')),
///     if (open.value) const Details(),
///   ]),
/// )
/// ```
///
/// The signal is made once, when the widget enters the tree, and disposed when
/// it leaves. It survives rebuilds of the parent. The builder runs again when
/// the value changes, as `StatefulBuilder` does: put what does not depend on
/// the value in [child], or use an `Observer` inside for a smaller rebuild.
class Local<T> extends StatefulWidget {
  /// Creates a widget that owns a signal starting at [initial].
  const Local({
    super.key,
    required this.initial,
    required this.builder,
    this.equals,
    this.child,
  });

  /// The starting value. Read once; later changes to it are ignored.
  final T initial;

  /// Builds the content from the signal.
  final LocalBuilder<T> builder;

  /// What counts as the same value (`==` by default).
  final bool Function(T a, T b)? equals;

  /// A subtree that does not depend on the value; passed to [builder].
  final Widget? child;

  @override
  State<Local<T>> createState() => _LocalState<T>();
}

class _LocalState<T> extends State<Local<T>> {
  late final Signal<T> _signal = Signal<T>(
    widget.initial,
    equals: widget.equals,
  );

  @override
  void initState() {
    super.initState();
    _signal.addListener(_changed);
  }

  @override
  void dispose() {
    _signal.removeListener(_changed);
    _signal.dispose();
    super.dispose();
  }

  // a shared function, so a change allocates no closure
  void _changed() => setState(_nothing);

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, _signal, widget.child);
}

void _nothing() {}

/// Lets a `State` own signals, effects, subscriptions and timers that are
/// disposed with it, newest first:
///
/// ```dart
/// class _CardState extends State<Card> with OwnsSignals<Card> {
///   late final open = own(Signal(false));
///   ...
/// }
/// ```
///
/// Use it in `late final` fields (a plain field initializer cannot call it).
mixin OwnsSignals<W extends StatefulWidget> on State<W> {
  final Owned _owned = Owned();

  /// Registers [resource] to be disposed with this `State` and returns it.
  T own<T extends Object>(T resource) => _owned.add(resource, owner: 'a State');

  @override
  void dispose() {
    _owned.disposeAll();
    super.dispose();
  }
}
