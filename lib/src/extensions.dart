import 'signal.dart';

/// Shortcuts for a `Signal<bool>`.
extension BoolSignalActions on Signal<bool> {
  /// Flips the value.
  void toggle() => value = !value;
}

/// Shortcuts for a `Signal<int>`.
extension IntSignalActions on Signal<int> {
  /// Adds [by] (1 by default).
  void increment([int by = 1]) => value += by;

  /// Subtracts [by] (1 by default).
  void decrement([int by = 1]) => value -= by;
}
