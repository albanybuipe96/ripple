import 'package:flutter/foundation.dart';

import 'async_signal.dart';
import 'computed.dart';
import 'debug.dart';
import 'signal.dart';

/// Debug-only bookkeeping for the guards: which signals a `Computed` reads
/// while it computes. Every use sits behind `kDebugMode`, so release builds
/// drop it.
///
/// Not exported from `package:ripple/ripple.dart`.
abstract final class Tracking {
  static final List<Set<Object>> _frames = <Set<Object>>[];

  /// Notes that [source]'s value was read.
  static void read(Object source) {
    if (_frames.isNotEmpty) _frames.last.add(source);
  }

  /// Whether a `Computed` is computing now.
  static bool get computing => _frames.isNotEmpty;

  /// Starts collecting reads and returns the set they go into.
  static Set<Object> begin() {
    final set = Set<Object>.identity();
    _frames.add(set);
    return set;
  }

  /// Stops the collecting started by the last [begin].
  static void end() => _frames.removeLast();

  /// A readable name for [source].
  static String describe(Object source) => Ripple.nameOf(
        source,
        source is Signal
            ? source.label
            : source is Computed
                ? source.label
                : source is AsyncSignal
                    ? source.label
                    : null,
      );

  /// Shows a guard message as a Flutter error (red in the console, a failure
  /// in tests) without stopping the app.
  static void warn(String message) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: FlutterError(message),
        library: 'ripple',
        context: ErrorDescription('while checking ripple usage'),
      ),
    );
  }
}
