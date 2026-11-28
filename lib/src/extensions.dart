import 'computed.dart';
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

/// Shortcuts for a `Signal<int>` or `Signal<double>` that has a valid range.
extension NumSignalActions<N extends num> on Signal<N> {
  /// Sets the value to [next] limited to [min]..[max], for things like zoom
  /// and volume. Throws if [min] is greater than [max].
  void setClamped(N next, N min, N max) => value = next.clamp(min, max) as N;
}

/// Shortcuts for moving through a fixed list of choices.
extension CycleSignalActions<T> on Signal<T> {
  /// Moves to the item after the current one in [values], and from the last
  /// back to the first. If the current value is not in [values], goes to the
  /// first. Throws if [values] is empty.
  ///
  /// ```dart
  /// colour.cycle(NoteColour.values);
  /// ```
  void cycle(List<T> values) {
    if (values.isEmpty) {
      throw ArgumentError.value(values, 'values', 'must not be empty');
    }
    final next = (values.indexOf(value) + 1) % values.length;
    value = values[next];
  }
}

/// Shortcuts for a boolean signal you only read.
extension BoolReadSignalDerive on ReadSignal<bool> {
  /// A signal that is true when this one is false and the other way round.
  ///
  /// Makes a new derived value on each call, so call it once and keep the
  /// result (a field), not in a `build` method.
  Computed<bool> not() => map<bool>((v) => !v);
}
