import 'package:flutter/foundation.dart';

import 'signal.dart';

/// Turns any [Listenable] (a `TextEditingController`, a `ScrollController`, an
/// `AnimationController`, a plain `ValueNotifier`) into a signal that
/// notifies only when the value you read from it changes.
///
/// ```dart
/// final length = ListenableSignal(controller, () => controller.text.length);
/// ```
///
/// Like a derived value it is lazy: it listens to [source] only while it has
/// listeners of its own, and reading [value] or [version] is always up to
/// date.
class ListenableSignal<T> extends BatchedNotifier implements ReadSignal<T> {
  /// Reads [read] whenever [source] notifies.
  ///
  /// [equals] decides whether a new reading differs from the last (`==` by
  /// default).
  ListenableSignal(
    this.source,
    T Function() read, {
    bool Function(T a, T b)? equals,
    this.label,
  })  : _read = read,
        _equals = equals,
        _last = read();

  /// What is being listened to.
  final Listenable source;

  /// A name for debugging.
  final String? label;

  final T Function() _read;
  final bool Function(T a, T b)? _equals;
  T _last;
  int _stamp = 0;
  int _notified = 0;
  bool _attached = false;

  @override
  T get value => _read();

  @override
  int get version {
    _sync();
    return _stamp;
  }

  bool _sync() {
    final next = _read();
    final eq = _equals;
    if (eq == null ? _last == next : eq(_last, next)) return false;
    _last = next;
    _stamp++;
    return true;
  }

  void _onSource() {
    _sync();
    if (_stamp == _notified) return;
    _notified = _stamp;
    changed();
  }

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    if (_attached) return;
    _attached = true;
    _sync();
    _notified = _stamp;
    source.addListener(_onSource);
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    _detachIfIdle();
  }

  void _detachIfIdle() {
    if (!_attached || hasListeners) return;
    _attached = false;
    source.removeListener(_onSource);
  }

  @override
  void dispose() {
    if (_attached) {
      _attached = false;
      source.removeListener(_onSource);
    }
    super.dispose();
  }

  @override
  String toString() =>
      'ListenableSignal${label == null ? '' : '($label)'}($_last)';
}
