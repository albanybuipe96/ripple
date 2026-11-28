import 'dart:async';

import 'package:flutter/foundation.dart';

import 'signal.dart';

/// A list of things to dispose together, newest first.
///
/// Shared by `ViewModel` and `OwnsSignals`. Not exported.
final class Owned {
  final List<Object> _items = <Object>[];
  bool _closed = false;

  /// Whether [disposeAll] has run.
  bool get isClosed => _closed;

  /// Adds [resource] and returns it. Throws for something that cannot be
  /// disposed; disposes at once if everything was already disposed.
  T add<T extends Object>(T resource, {required String owner}) {
    if (resource is! ChangeNotifier &&
        resource is! Effect &&
        resource is! StreamSubscription<Object?> &&
        resource is! Timer) {
      throw ArgumentError.value(
        resource,
        'resource',
        'cannot be disposed by $owner',
      );
    }
    if (_closed) {
      _release(resource);
    } else {
      _items.add(resource);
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

  /// Disposes everything added, newest first. Safe to call more than once.
  void disposeAll() {
    if (_closed) return;
    _closed = true;
    for (final resource in _items.reversed) {
      _release(resource);
    }
    _items.clear();
  }
}
