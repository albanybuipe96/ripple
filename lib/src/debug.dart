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

/// Like [ConsoleObserver], but with ANSI colours: names in cyan, old values
/// red and new values green, recomputes yellow, batches magenta, effects blue,
/// async states in the colour of their state, errors bold red.
///
/// Works in terminals and in the debug consoles of VS Code and Android
/// Studio. If colour codes show up as plain text in yours, use
/// [ConsoleObserver].
class ColorObserver extends RippleObserver {
  /// Prints with [log], which is `debugPrint` unless you give another.
  const ColorObserver({this.log = _print});

  /// Where lines go.
  final void Function(String line) log;

  static void _print(String line) => debugPrint(line);

  static String _c(String code, Object? text) => '\x1B[${code}m$text\x1B[0m';

  static String _name(String name) => _c('36', name);

  @override
  void onChange(String name, Object? from, Object? to) =>
      log('${_name(name)} ${_c('31', from)} -> ${_c('32', to)}');

  @override
  void onRecompute(String name, {required bool changed}) => log(
        '${_name(name)} ${_c('33', 'recomputed')} '
        '${changed ? _c('32', 'changed') : _c('2', 'same')}',
      );

  @override
  void onBatch(int signals, int effects) =>
      log(_c('35', 'batch: $signals signals, $effects effects'));

  @override
  void onEffect(String name, Duration took) =>
      log('${_name(name)} ${_c('34', 'ran in ${took.inMicroseconds} us')}');

  @override
  void onAsync(String name, Object state) {
    final text = state.toString();
    final code = text.startsWith('data')
        ? '32'
        : text.startsWith('failure')
            ? '31'
            : '33';
    log('${_name(name)} ${_c(code, text)}');
  }

  @override
  void onError(String name, Object error, StackTrace stackTrace) =>
      log('${_name(name)} ${_c('1;31', 'threw: $error')}');
}
