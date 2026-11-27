import 'package:flutter/foundation.dart';

/// Something with a current value that can be listened to.
///
/// Implemented by [Signal] and `Computed`. [Observer] and the derived values
/// accept any [ReadSignal].
abstract interface class ReadSignal<T> implements ValueListenable<T> {
  /// Counts the changes this value has had. Derived values compare versions
  /// to find out cheaply whether they need to recompute.
  int get version;
}

/// Holds a value and notifies its listeners when that value changes.
///
/// Setting a value equal to the current one does nothing: no notification and
/// no version change. Equality is `==` unless [equals] is given.
///
/// Costs about the same as a bare `ValueNotifier`: one object, one value, one
/// version number.
class Signal<T> extends ChangeNotifier implements ReadSignal<T> {
  /// Creates a signal holding [value].
  ///
  /// Give [equals] to decide when two values count as the same (for example
  /// to compare lists by content, or to skip the check with `(a, b) => false`).
  /// [label] only helps when debugging.
  Signal(T value, {bool Function(T a, T b)? equals, this.label})
      : _value = value,
        _equals = equals;

  /// A name for debugging.
  final String? label;

  final bool Function(T a, T b)? _equals;
  T _value;
  int _version = 0;
  bool _queued = false;
  bool _disposed = false;

  @override
  T get value => _value;

  /// Sets the value; listeners hear about it only if it changed.
  set value(T next) {
    final eq = _equals;
    if (eq == null ? _value == next : eq(_value, next)) return;
    _value = next;
    _changed();
  }

  /// The same as `signal.value = next`.
  void set(T next) => value = next;

  /// Sets the value from the current one: `count.update((n) => n + 1)`.
  void update(T Function(T current) change) => value = change(_value);

  /// Announces a change when the value was changed in place (for example a
  /// list that was added to) and so cannot be told apart by `==`.
  void notify() => _changed();

  @override
  int get version => _version;

  /// True while anything listens. For tests.
  @visibleForTesting
  bool get hasObservers => hasListeners;

  void _changed() {
    _version++;
    if (Batch._depth == 0) {
      notifyListeners();
    } else if (!_queued) {
      _queued = true;
      Batch._pending.add(this);
    }
  }

  void _flush() {
    if (!_queued || _disposed) return;
    _queued = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _queued = false;
    super.dispose();
  }

  @override
  String toString() => 'Signal${label == null ? '' : '($label)'}($_value)';
}

/// Groups several changes into one notification cycle.
///
/// Inside [run], signals change at once but their listeners hear about it only
/// when the outermost [run] ends, once per signal however many times it was
/// set. Derived values read inside the batch are already up to date.
abstract final class Batch {
  static int _depth = 0;
  static final List<Signal<Object?>> _pending = <Signal<Object?>>[];

  /// Runs [body] and returns its result; notifications wait until it ends,
  /// even if it throws.
  static R run<R>(R Function() body) {
    _depth++;
    try {
      return body();
    } finally {
      if (--_depth == 0) _flush();
    }
  }

  static void _flush() {
    if (_pending.isEmpty) return;
    // Listeners may start batches of their own: work on a copy.
    final list = List<Signal<Object?>>.of(_pending);
    _pending.clear();
    for (final signal in list) {
      signal._flush();
    }
  }
}
