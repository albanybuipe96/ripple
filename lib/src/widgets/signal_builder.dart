import 'package:flutter/widgets.dart';

import '../signal.dart';

/// Builds the content of a [SignalBuilder]. [signal] is the one given to the
/// widget; [child] is the widget given to [SignalBuilder], built once.
typedef SignalWidgetBuilder<T> = Widget Function(
  BuildContext context,
  Signal<T> signal,
  Widget? child,
);

/// Shows a signal that someone else owns, in the same style as [Local].
///
/// Use it when the value has to be changed from somewhere else, as in the
/// Flutter counter demo, where the number is shown in one place and the
/// button that changes it is in another:
///
/// ```dart
/// final counter = Signal(0);   // in a State, a ViewModel, anywhere
///
/// SignalBuilder<int>(
///   signal: counter,
///   builder: (context, counter, child) => Text('${counter.value}'),
/// )
///
/// FloatingActionButton(onPressed: counter.increment)
/// ```
///
/// The builder gets the signal itself, so it can change it too. It runs again
/// whenever the value changes; put what does not depend on the value in
/// [child]. The widget does not dispose the signal: whoever made it does.
/// Giving a different signal later switches over to it.
///
/// To read just the value, `Observer` does the same with `(context, value,
/// child)`.
class SignalBuilder<T> extends StatefulWidget {
  /// Creates a widget that shows [signal].
  const SignalBuilder({
    super.key,
    required this.signal,
    required this.builder,
    this.child,
  });

  /// The signal to show.
  final Signal<T> signal;

  /// Builds the content from the signal.
  final SignalWidgetBuilder<T> builder;

  /// A subtree that does not depend on the value; passed to [builder].
  final Widget? child;

  @override
  State<SignalBuilder<T>> createState() => _SignalBuilderState<T>();
}

class _SignalBuilderState<T> extends State<SignalBuilder<T>> {
  @override
  void initState() {
    super.initState();
    widget.signal.addListener(_changed);
  }

  @override
  void didUpdateWidget(SignalBuilder<T> oldWidget) {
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
      widget.builder(context, widget.signal, widget.child);
}

void _nothing() {}
