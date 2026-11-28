import 'package:flutter/foundation.dart';

import 'debug.dart';
import 'signal.dart';
import 'tracking.dart';

/// A value derived from other signals that notifies only when its *result*
/// changes.
///
/// Lazy and cheap:
/// * With no listeners it holds no subscriptions, so it cannot leak, and it
///   recomputes only when read after a source changed (version check).
/// * With listeners it listens to its sources and recomputes once per change,
///   however many sources changed together.
///
/// Make one with [select], [map], [combine2], [combine3], [combineAll], or
/// directly.
class Computed<T> extends ChangeNotifier implements ReadSignal<T> {
  /// Creates a value computed by [compute] from [sources].
  ///
  /// [compute] reads the sources' `value`s. Only changes in [sources] cause a
  /// recompute. [equals] decides whether a new result differs from the last.
  Computed(
    List<ReadSignal<Object?>> sources,
    T Function() compute, {
    bool Function(T a, T b)? equals,
    this.label,
  })  : _sources = List<ReadSignal<Object?>>.of(sources, growable: false),
        _seen = List<int>.filled(sources.length, -1),
        _compute = compute,
        _equals = equals;

  /// A name for debugging.
  final String? label;

  final List<ReadSignal<Object?>> _sources;
  final List<int> _seen;
  final T Function() _compute;
  final bool Function(T a, T b)? _equals;

  late T _value;
  bool _ready = false;
  int _version = 0;
  int _notified = 0;
  bool _attached = false;

  @override
  T get value {
    if (kDebugMode) Tracking.read(this);
    _refresh();
    return _value;
  }

  @override
  int get version {
    _refresh();
    return _version;
  }

  /// True while anything listens. For tests.
  @visibleForTesting
  bool get hasObservers => hasListeners;

  void _refresh() {
    if (_ready) {
      var same = true;
      for (var i = 0; i < _sources.length; i++) {
        if (_sources[i].version != _seen[i]) {
          same = false;
          break;
        }
      }
      if (same) return;
    }
    final next = kDebugMode ? _checkedCompute() : _compute();
    for (var i = 0; i < _sources.length; i++) {
      _seen[i] = _sources[i].version;
    }
    if (!_ready) {
      _value = next;
      _ready = true;
      _version++;
      if (kDebugMode) _report(changed: true);
      return;
    }
    final eq = _equals;
    final differs = !(eq == null ? _value == next : eq(_value, next));
    if (differs) {
      _value = next;
      _version++;
    }
    if (kDebugMode) _report(changed: differs);
  }

  void _report({required bool changed}) {
    final watcher = Ripple.observer;
    if (watcher == null) return;
    watcher.onRecompute(Ripple.nameOf(this, label), changed: changed);
  }

  bool _warned = false;

  // Debug only: runs the function and complains, once, about a signal it read
  // that is not in the sources, since changes to that one would never reach it.
  T _checkedCompute() {
    final reads = Tracking.begin();
    final T result;
    try {
      result = _compute();
    } finally {
      Tracking.end();
    }
    if (!_warned) {
      for (final read in reads) {
        if (identical(read, this)) continue;
        if (_sources.any((source) => identical(source, read))) continue;
        _warned = true;
        Tracking.warn(
          '${Tracking.describe(this)} read ${Tracking.describe(read)}, which '
          'is not in its sources, so it will not update when that changes. '
          'Add it to the sources list.',
        );
        break;
      }
    }
    return result;
  }

  void _onSource() {
    _refresh();
    if (_version != _notified) {
      _notified = _version;
      notifyListeners();
    }
  }

  void _attach() {
    _refresh();
    _notified = _version;
    for (final s in _sources) {
      s.addListener(_onSource);
    }
    _attached = true;
  }

  void _detach() {
    if (!_attached) return;
    for (final s in _sources) {
      s.removeListener(_onSource);
    }
    _attached = false;
  }

  @override
  void addListener(VoidCallback listener) {
    final first = !hasListeners;
    super.addListener(listener);
    if (first) _attach();
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (!hasListeners) _detach();
  }

  @override
  void dispose() {
    _detach();
    super.dispose();
  }

  @override
  String toString() =>
      'Computed${label == null ? '' : '($label)'}(${_ready ? _value : '?'})';
}

/// Ways to derive a [Computed] from one signal.
extension ReadSignalDerive<T> on ReadSignal<T> {
  /// A value that follows `selector(value)` and notifies only when that
  /// *result* changes (by `==`, or by [equals]).
  ///
  /// Worth it when what depends on the result is more expensive to rebuild
  /// than the check; for a small widget a plain `Observer` is cheaper.
  Computed<R> select<R>(
    R Function(T value) selector, {
    bool Function(R a, R b)? equals,
  }) =>
      Computed<R>(
        <ReadSignal<Object?>>[this],
        () => selector(value),
        equals: equals,
      );

  /// The same as [select]; reads better for a plain transform.
  Computed<R> map<R>(
    R Function(T value) transform, {
    bool Function(R a, R b)? equals,
  }) =>
      select<R>(transform, equals: equals);
}

/// A [Computed] from two signals.
Computed<R> combine2<A, B, R>(
  ReadSignal<A> a,
  ReadSignal<B> b,
  R Function(A a, B b) combine, {
  bool Function(R a, R b)? equals,
}) =>
    Computed<R>(
      <ReadSignal<Object?>>[a, b],
      () => combine(a.value, b.value),
      equals: equals,
    );

/// A [Computed] from three signals.
Computed<R> combine3<A, B, C, R>(
  ReadSignal<A> a,
  ReadSignal<B> b,
  ReadSignal<C> c,
  R Function(A a, B b, C c) combine, {
  bool Function(R a, R b)? equals,
}) =>
    Computed<R>(
      <ReadSignal<Object?>>[a, b, c],
      () => combine(a.value, b.value, c.value),
      equals: equals,
    );

/// A [Computed] from any number of signals of the same type.
Computed<R> combineAll<T, R>(
  List<ReadSignal<T>> signals,
  R Function(List<T> values) combine, {
  bool Function(R a, R b)? equals,
}) =>
    Computed<R>(
      signals,
      () => combine(<T>[for (final s in signals) s.value]),
      equals: equals,
    );
