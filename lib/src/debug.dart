import 'package:flutter/foundation.dart';

/// Hears what ripple does, for debugging. Override only what you need.
///
/// ```dart
/// void main() {
///   Ripple.observer = ConsoleObserver();
///   runApp(const MyApp());
/// }
/// ```
///
/// Only debug builds call it: in profile and release builds the hooks are
/// removed at compile time, so it costs nothing there. With no observer set,
/// a debug build pays one null check per change.
///
/// Callbacks run inside the change, so keep them quick and never change a
/// signal from one.
abstract class RippleObserver {
  /// Creates an observer.
  const RippleObserver();

  /// A [Signal] was set to a different value.
  void onChange(String name, Object? from, Object? to) {}

  /// A [Computed] ran its function. [changed] says whether its value did.
  void onRecompute(String name, {required bool changed}) {}

  /// A batch ended, and told [signals] listeners, then ran [effects] effects.
  void onBatch(int signals, int effects) {}

  /// An [Effect] ran, taking [took].
  void onEffect(String name, Duration took) {}

  /// An [AsyncSignal] moved to [state].
  void onAsync(String name, Object state) {}

  /// An [Effect] threw.
  void onError(String name, Object error, StackTrace stackTrace) {}
}

/// Prints everything it hears, one line each, starting with `ripple`.
class ConsoleObserver extends RippleObserver {
  /// Prints with [log], which is `debugPrint` unless you give another.
  const ConsoleObserver({this.log = _print});

  /// Where lines go.
  final void Function(String line) log;

  static void _print(String line) => debugPrint(line);

  @override
  void onChange(String name, Object? from, Object? to) =>
      log('ripple $name: $from -> $to');

  @override
  void onRecompute(String name, {required bool changed}) =>
      log('ripple $name recomputed (${changed ? 'changed' : 'same'})');

  @override
  void onBatch(int signals, int effects) =>
      log('ripple batch: $signals signals, $effects effects');

  @override
  void onEffect(String name, Duration took) =>
      log('ripple $name ran in ${took.inMicroseconds} us');

  @override
  void onAsync(String name, Object state) => log('ripple $name: $state');

  @override
  void onError(String name, Object error, StackTrace stackTrace) =>
      log('ripple $name threw: $error');
}

/// The place to set the [observer].
abstract final class Ripple {
  /// Hears what ripple does in debug builds. Null (the default) means no one.
  static RippleObserver? observer;

  /// A readable name: [label] if there is one, else type and identity.
  static String nameOf(Object source, String? label) =>
      label ??
      '${source.runtimeType}#${identityHashCode(source).toRadixString(16)}';
}
