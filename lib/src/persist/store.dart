import 'dart:async';

import 'package:flutter/foundation.dart';

/// Where [PersistedSignal]s keep their values: text under a key.
///
/// Implement it over `shared_preferences`, a file, a database or a server.
/// The core package ships only [MemoryStore], so it needs no platform code.
abstract class Store {
  /// Creates a store.
  const Store();

  /// The text saved under [key], or null if there is none.
  Future<String?> read(String key);

  /// Saves [value] under [key].
  Future<void> write(String key, String value);

  /// Removes whatever is saved under [key].
  Future<void> delete(String key);

  /// Changes made to [key] by someone else (another window, a sync), or null
  /// if this store cannot tell. A null event means the key was deleted.
  Stream<String?>? watch(String key) => null;
}

/// A [Store] that keeps everything in memory. For tests and demos.
class MemoryStore extends Store {
  /// Creates a store, optionally with [initial] contents.
  MemoryStore([Map<String, String>? initial])
      : _data = Map<String, String>.of(initial ?? const <String, String>{});

  final Map<String, String> _data;
  final StreamController<MapEntry<String, String?>> _changes =
      StreamController<MapEntry<String, String?>>.broadcast(sync: true);

  /// How many times [write] has been called, as something to listen to.
  final ValueNotifier<int> writeCount = ValueNotifier<int>(0);

  /// How many times [write] has been called.
  int get writes => writeCount.value;

  /// A copy of what is stored.
  Map<String, String> get snapshot => Map<String, String>.of(_data);

  @override
  Future<String?> read(String key) async => _data[key];

  @override
  Future<void> write(String key, String value) async {
    writeCount.value++;
    _data[key] = value;
    _changes.add(MapEntry<String, String?>(key, value));
  }

  @override
  Future<void> delete(String key) async {
    _data.remove(key);
    _changes.add(MapEntry<String, String?>(key, null));
  }

  /// Changes the stored text as if another process had, so watchers hear
  /// about it.
  void changeExternally(String key, String? value) {
    if (value == null) {
      _data.remove(key);
    } else {
      _data[key] = value;
    }
    _changes.add(MapEntry<String, String?>(key, value));
  }

  @override
  Stream<String?> watch(String key) => _changes.stream
      .where((entry) => entry.key == key)
      .map((entry) => entry.value);
}
