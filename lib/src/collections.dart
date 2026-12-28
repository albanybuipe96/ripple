import 'dart:collection';

import 'computed.dart';
import 'signal.dart';

/// Watches one slot of a collection (an index, a key, a membership).
///
/// Holds its owner's registry entry only while something listens, so
/// forgotten watchers do not pile up.
class _Item<K, V> extends BatchedNotifier implements ReadSignal<V> {
  _Item(this._owner, this._key, this._read)
      : _last = _read(),
        _ownerVersion = _owner._source.version;

  final _Watchers<K, V> _owner;
  final K _key;
  final V Function() _read;
  V _last;
  int _ownerVersion;

  @override
  V get value => _read();

  @override
  int get version {
    _syncDormant();
    return super.version;
  }

  void _syncDormant() {
    if (hasListeners) return;
    final nextVersion = _owner._source.version;
    if (nextVersion == _ownerVersion) return;
    _ownerVersion = nextVersion;
    _last = _read();
    // A dormant item has no registry entry. Conservatively invalidate on any
    // owner edit, including touch() on a mutable value that still compares ==.
    advanceVersion();
  }

  void check() {
    _ownerVersion = _owner._source.version;
    final next = _read();
    if (next == _last) return;
    _last = next;
    changed();
  }

  void force() {
    _ownerVersion = _owner._source.version;
    _last = _read();
    changed();
  }

  @override
  void addListener(void Function() listener) {
    _syncDormant();
    final first = !hasListeners;
    super.addListener(listener);
    if (first) (_owner._byKey[_key] ??= <_Item<K, V>>{}).add(this);
  }

  @override
  void removeListener(void Function() listener) {
    super.removeListener(listener);
    if (hasListeners) return;
    final items = _owner._byKey[_key];
    items?.remove(this);
    if (items != null && items.isEmpty) _owner._byKey.remove(_key);
  }
}

/// Only actively listened-to items occupy the registry. More than one handle
/// can be active for a key when an older, detached handle is reused.
class _Watchers<K, V> {
  _Watchers(this._source);

  final BatchedNotifier _source;
  final Map<K, Set<_Item<K, V>>> _byKey = <K, Set<_Item<K, V>>>{};

  ReadSignal<V> of(K key, V Function() read) =>
      _byKey[key]?.first ?? _Item<K, V>(this, key, read);

  void check(K key) {
    final items = _byKey[key];
    if (items == null) return;
    for (final item in items) {
      item.check();
    }
  }

  void force(K key) {
    final items = _byKey[key];
    if (items == null) return;
    for (final item in items) {
      item.force();
    }
  }

  void checkAll() {
    for (final items in _byKey.values) {
      for (final item in items) {
        item.check();
      }
    }
  }

  void dispose() {
    for (final items in _byKey.values) {
      for (final item in items) {
        item.dispose();
      }
    }
    _byKey.clear();
  }
}

/// A list that tells its listeners when it changes, in place.
///
/// * Each edit is one notification, however many items it touches. Group
///   several edits with `Batch.run` to get one notification in total.
/// * Edits that change nothing (`clear` on an empty list) notify nobody.
/// * [value] is a read-only view of the live list: reading it allocates
///   nothing.
/// * [at] watches a single index. Setting `list[i]` or calling [update] tells
///   only the watcher of `i`, in constant time. Adding at the end tells only
///   the watcher of the new last index. Edits that shift items ([insert],
///   [removeAt], [sort], ...) check every watcher once, so they cost in
///   proportion to the number of watched indexes.
class SignalList<T> extends BatchedNotifier implements ReadSignal<List<T>> {
  /// Creates a list holding a copy of [initial].
  SignalList([Iterable<T> initial = const []]) : _items = List<T>.of(initial);

  final List<T> _items;
  late final UnmodifiableListView<T> _view = UnmodifiableListView<T>(_items);
  late final _Watchers<int, T?> _watch = _Watchers<int, T?>(this);
  Computed<int>? _length;
  Computed<bool>? _empty;

  /// A read-only view of the items. It is the same object every time and
  /// shows later changes too.
  @override
  List<T> get value => _view;

  /// The number of items.
  int get length => _items.length;

  /// Whether there are no items.
  bool get isEmpty => _items.isEmpty;

  /// Whether there is at least one item.
  bool get isNotEmpty => _items.isNotEmpty;

  /// The item at [index].
  T operator [](int index) => _items[index];

  /// Replaces the item at [index]; nothing happens if it is `==` the old one.
  void operator []=(int index, T item) {
    if (_items[index] == item) return;
    _items[index] = item;
    _changedAt(index);
  }

  /// Replaces the item at [index] with a function of it.
  void update(int index, T Function(T current) change) =>
      this[index] = change(_items[index]);

  /// Announces that the item at [index] was changed in place (for example a
  /// mutable object), which `==` cannot show.
  void touch(int index) {
    _changedAt(index, force: true);
  }

  /// Adds [item] at the end.
  void add(T item) {
    _items.add(item);
    _changedAt(_items.length - 1);
  }

  /// Adds all of [items] at the end, as one change.
  void addAll(Iterable<T> items) {
    final before = _items.length;
    _items.addAll(items);
    if (_items.length == before) return;
    beginTransition();
    try {
      changed();
      for (var i = before; i < _items.length; i++) {
        _watch.check(i);
      }
    } finally {
      endTransition();
    }
  }

  /// Inserts [item] so that it ends up at [index].
  void insert(int index, T item) {
    _items.insert(index, item);
    _shifted();
  }

  /// Removes and returns the item at [index].
  T removeAt(int index) {
    final removed = _items.removeAt(index);
    _shifted();
    return removed;
  }

  /// Removes and returns the last item.
  T removeLast() {
    final removed = _items.removeLast();
    _changedAt(_items.length);
    return removed;
  }

  /// Removes the first item that is `==` [item]; returns whether one was.
  bool remove(Object? item) {
    final found = _items.remove(item);
    if (found) _shifted();
    return found;
  }

  /// Removes every item for which [test] is true.
  void removeWhere(bool Function(T item) test) {
    final before = _items.length;
    _items.removeWhere(test);
    if (_items.length != before) _shifted();
  }

  /// Removes all items.
  void clear() {
    if (_items.isEmpty) return;
    _items.clear();
    _shifted();
  }

  /// Replaces all items with a copy of [items], as one change.
  void replace(Iterable<T> items) {
    final copy = List<T>.of(items);
    _items
      ..clear()
      ..addAll(copy);
    _shifted();
  }

  /// Sorts in place (stable order is not promised, as for `List.sort`).
  void sort([int Function(T a, T b)? compare]) {
    _items.sort(compare);
    _shifted();
  }

  void _changedAt(int index, {bool force = false}) {
    beginTransition();
    try {
      changed();
      if (force) {
        _watch.force(index);
      } else {
        _watch.check(index);
      }
    } finally {
      endTransition();
    }
  }

  void _shifted() {
    beginTransition();
    try {
      changed();
      _watch.checkAll();
    } finally {
      endTransition();
    }
  }

  /// Watches the item at [index]: its value is `null` while the list is
  /// shorter than that. Listeners hear about it only when that item changes.
  ///
  /// Handles remain valid after losing their last listener. Unobserved
  /// handles hold no entry in the collection's watcher registry.
  ReadSignal<T?> at(int index) =>
      _watch.of(index, () => index < _items.length ? _items[index] : null);

  /// The number of items as a value that notifies only when the count
  /// changes. Made on first use.
  ReadSignal<int> get lengthSignal =>
      _length ??= Computed<int>([this], () => _items.length);

  /// Whether the list is empty, as a value that notifies only when that
  /// changes. Made on first use.
  ReadSignal<bool> get isEmptySignal =>
      _empty ??= Computed<bool>([this], () => _items.isEmpty);

  @override
  void dispose() {
    _watch.dispose();
    _length?.dispose();
    _empty?.dispose();
    super.dispose();
  }

  @override
  String toString() => 'SignalList($_items)';
}

/// A map that tells its listeners when it changes, in place.
///
/// Like [SignalList]: one notification per edit, none for edits that change
/// nothing, and a read-only live [value]. [at] watches one key, and setting or
/// removing that key tells only its watcher, in constant time.
class SignalMap<K, V> extends BatchedNotifier implements ReadSignal<Map<K, V>> {
  /// Creates a map holding a copy of [initial].
  SignalMap([Map<K, V> initial = const {}]) : _map = Map<K, V>.of(initial);

  final Map<K, V> _map;
  late final UnmodifiableMapView<K, V> _view = UnmodifiableMapView<K, V>(_map);
  late final _Watchers<K, V?> _watch = _Watchers<K, V?>(this);
  Computed<int>? _length;

  /// A read-only view of the entries. The same object every time.
  @override
  Map<K, V> get value => _view;

  /// The number of entries.
  int get length => _map.length;

  /// Whether there are no entries.
  bool get isEmpty => _map.isEmpty;

  /// Whether there is at least one entry.
  bool get isNotEmpty => _map.isNotEmpty;

  /// The keys, live.
  Iterable<K> get keys => _map.keys;

  /// Whether [key] is present.
  bool containsKey(Object? key) => _map.containsKey(key);

  /// The value for [key], or null.
  V? operator [](Object? key) => _map[key];

  /// Sets [key]; nothing happens if it already maps to an `==` value.
  void operator []=(K key, V item) {
    if (_map.containsKey(key) && _map[key] == item) return;
    _map[key] = item;
    _changedKey(key);
  }

  /// Sets [key] from its current value (null when absent).
  void update(K key, V Function(V? current) change) =>
      this[key] = change(_map[key]);

  /// Announces that the value at [key] was changed in place.
  void touch(K key) {
    _changedKey(key, force: true);
  }

  /// Sets [key] to [item] only if it is absent; returns the value it has.
  V putIfAbsent(K key, V Function() item) {
    if (_map.containsKey(key)) return _map[key] as V;
    final made = item();
    this[key] = made;
    return made;
  }

  /// Removes [key] and returns its value.
  V? remove(Object? key) {
    if (!_map.containsKey(key)) return null;
    final removed = _map.remove(key);
    _changedKey(key as K);
    return removed;
  }

  /// Adds all of [other], as one change.
  void addAll(Map<K, V> other) {
    var any = false;
    for (final entry in other.entries) {
      if (_map.containsKey(entry.key) && _map[entry.key] == entry.value) {
        continue;
      }
      _map[entry.key] = entry.value;
      any = true;
    }
    if (!any) return;
    beginTransition();
    try {
      changed();
      for (final key in other.keys) {
        _watch.check(key);
      }
    } finally {
      endTransition();
    }
  }

  /// Removes every entry for which [test] is true.
  void removeWhere(bool Function(K key, V item) test) {
    final before = _map.length;
    _map.removeWhere(test);
    if (_map.length != before) _shifted();
  }

  /// Removes all entries.
  void clear() {
    if (_map.isEmpty) return;
    _map.clear();
    _shifted();
  }

  /// Replaces all entries with a copy of [other], as one change.
  void replace(Map<K, V> other) {
    final copy = Map<K, V>.of(other);
    _map
      ..clear()
      ..addAll(copy);
    _shifted();
  }

  void _changedKey(K key, {bool force = false}) {
    beginTransition();
    try {
      changed();
      if (force) {
        _watch.force(key);
      } else {
        _watch.check(key);
      }
    } finally {
      endTransition();
    }
  }

  void _shifted() {
    beginTransition();
    try {
      changed();
      _watch.checkAll();
    } finally {
      endTransition();
    }
  }

  /// Watches one key: its value is `null` while the key is absent.
  ///
  /// Handles remain valid after losing their last listener. Unobserved
  /// handles hold no entry in the collection's watcher registry.
  ReadSignal<V?> at(K key) => _watch.of(key, () => _map[key]);

  /// The number of entries as a value that notifies only when it changes.
  ReadSignal<int> get lengthSignal =>
      _length ??= Computed<int>([this], () => _map.length);

  @override
  void dispose() {
    _watch.dispose();
    _length?.dispose();
    super.dispose();
  }

  @override
  String toString() => 'SignalMap($_map)';
}

/// A set that tells its listeners when it changes, in place.
///
/// Like [SignalMap]. [has] watches membership of one item: it notifies only
/// when that item enters or leaves.
class SignalSet<T> extends BatchedNotifier implements ReadSignal<Set<T>> {
  /// Creates a set holding a copy of [initial].
  SignalSet([Iterable<T> initial = const []]) : _set = Set<T>.of(initial);

  final Set<T> _set;
  late final UnmodifiableSetView<T> _view = UnmodifiableSetView<T>(_set);
  late final _Watchers<T, bool> _watch = _Watchers<T, bool>(this);
  Computed<int>? _length;

  /// A read-only view of the items. The same object every time.
  @override
  Set<T> get value => _view;

  /// The number of items.
  int get length => _set.length;

  /// Whether there are no items.
  bool get isEmpty => _set.isEmpty;

  /// Whether [item] is in the set right now.
  bool contains(Object? item) => _set.contains(item);

  /// Adds [item]; returns whether it was new.
  bool add(T item) {
    if (!_set.add(item)) return false;
    _changedItem(item);
    return true;
  }

  /// Adds all of [items], as one change.
  void addAll(Iterable<T> items) {
    final added = <T>[];
    for (final item in items) {
      if (_set.add(item)) added.add(item);
    }
    if (added.isEmpty) return;
    beginTransition();
    try {
      changed();
      added.forEach(_watch.check);
    } finally {
      endTransition();
    }
  }

  /// Removes [item]; returns whether it was there.
  bool remove(Object? item) {
    if (!_set.remove(item)) return false;
    _changedItem(item as T);
    return true;
  }

  /// Adds [item] if absent, removes it if present.
  void toggle(T item) {
    if (!remove(item)) add(item);
  }

  /// Removes all items.
  void clear() {
    if (_set.isEmpty) return;
    _set.clear();
    _shifted();
  }

  /// Replaces all items with a copy of [items], as one change.
  void replace(Iterable<T> items) {
    final copy = Set<T>.of(items);
    _set
      ..clear()
      ..addAll(copy);
    _shifted();
  }

  void _changedItem(T item) {
    beginTransition();
    try {
      changed();
      _watch.check(item);
    } finally {
      endTransition();
    }
  }

  void _shifted() {
    beginTransition();
    try {
      changed();
      _watch.checkAll();
    } finally {
      endTransition();
    }
  }

  /// Watches whether [item] is in the set.
  ///
  /// Handles remain valid after losing their last listener. Unobserved
  /// handles hold no entry in the collection's watcher registry.
  ReadSignal<bool> has(T item) => _watch.of(item, () => _set.contains(item));

  /// The number of items as a value that notifies only when it changes.
  ReadSignal<int> get lengthSignal =>
      _length ??= Computed<int>([this], () => _set.length);

  @override
  void dispose() {
    _watch.dispose();
    _length?.dispose();
    super.dispose();
  }

  @override
  String toString() => 'SignalSet($_set)';
}
