import 'dart:async';

import 'package:flutter/foundation.dart';

import '../signal.dart';

/// The home of one screen's state and the code that changes it.
///
/// A ViewModel holds signals, exposes them to the UI as read-only
/// [ReadSignal]s, and offers methods for the UI to call. It knows nothing
/// about widgets, so it can be tested as plain Dart.
///
/// ```dart
/// class CounterViewModel extends ViewModel {
///   late final _count = own(Signal(0));
///   ReadSignal<int> get count => _count;
///   void increment() => _count.update((n) => n + 1);
/// }
/// ```
///
/// Everything passed to [own] is disposed with the ViewModel, newest first, so
/// an [Effect] is stopped before the signals it watches are disposed.
/// `ViewModelScope` creates a ViewModel when a screen opens and disposes it
/// when the screen closes.
abstract class ViewModel {
  final List<Object> _owned = <Object>[];
  bool _disposed = false;

  /// Whether [dispose] has been called.
  bool get isDisposed => _disposed;

  /// Registers [resource] to be disposed with this ViewModel and returns it.
  ///
  /// Accepts anything with a `dispose`: signals, collections, `Computed`,
  /// `AsyncSignal`, `PersistedSignal`, other `ChangeNotifier`s, and an
  /// [Effect]; also a `StreamSubscription` or a `Timer`, which are cancelled.
  ///
  /// Use it in `late final` fields (a plain field initializer cannot call it).
  T own<T extends Object>(T resource) {
    if (resource is! ChangeNotifier &&
        resource is! Effect &&
        resource is! StreamSubscription<Object?> &&
        resource is! Timer) {
      throw ArgumentError.value(
        resource,
        'resource',
        'cannot be disposed by a ViewModel',
      );
    }
    if (_disposed) {
      _release(resource);
    } else {
      _owned.add(resource);
    }
    return resource;
  }

  static void _release(Object resource) {
    if (resource is ChangeNotifier) {
      resource.dispose();
    } else if (resource is Effect) {
      resource.dispose();
    } else if (resource is StreamSubscription<Object?>) {
      unawaited(resource.cancel());
    } else if (resource is Timer) {
      resource.cancel();
    }
  }

  /// Disposes everything owned, newest first. Safe to call more than once.
  /// Override to add work, and call `super.dispose()`.
  @mustCallSuper
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final resource in _owned.reversed) {
      _release(resource);
    }
    _owned.clear();
  }
}
