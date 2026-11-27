# ripple: specification (draft 1)

A small, fast state-management package for Flutter. Private for now. Flutter
package, no dependencies beyond the SDK.

## 1. Goal and rules

A change in a value rebuilds only the widgets that show that value. Nothing else.

1. **Explicit.** You say what a widget watches. No hidden tracking in the core.
   (An optional auto-tracking `Watch.auto` may come later, never required.)
2. **Built on the framework's own parts.** `ValueNotifier`, `ListenableBuilder`,
   `LayoutBuilder`. No streams, zero-cost when idle.
3. **Equal means no change.** Setting an equal value does not notify.
4. **Small.** No global store, dependency injection, code generation, routing or
   reducers.
5. **Measured.** Every performance claim has a rebuild-count test or a benchmark.

## 2. Pieces

### 2.1 Values
- `ReadVal<T>` is `ValueListenable<T>`: something you can read and listen to.
- `Val<T>(initial, {equals, label})` is a `ValueNotifier<T>` that skips equal
  sets. `set(v)`, `update((v) => ...)`.
- `v.select((x) => ...)` returns a `ReadVal<R>` that notifies only when the
  *selected* result changes. Lazy: it listens to its source only while it has
  listeners, so it cannot leak.
- `v.map(f)` is `select` for a plain transform.
- `combine2(a, b, f)`, `combine3(...)`, `combineAll([..], f)`: a derived value
  that recomputes once per change and notifies only if the result changed.
- `batch(() { ... })`: several sets, one notification per value, and derived
  values recompute once.

### 2.2 Collections
- `ListVal<T>`, `MapVal<K, V>`, `SetVal<T>`: change in place, notify once per
  operation (once per `batch`). Expose an unmodifiable view.
- `list.at(i)`, `map.at(key)`: a `ReadVal` that notifies only when that item
  changes, so changing one row does not rebuild the list.
- `list.length`, `map.keys`: ready-made selected values.

### 2.3 Widgets
- `Watch<T>(val, builder: (ctx, v, child) => ..., child: ...)`. The `child` is
  never rebuilt. Wraps `ListenableBuilder`.
- `Watch.select(val, select: ..., builder: ...)`: rebuilds only when the
  selected part changes.
- `WatchAll([a, b, c], builder: (ctx, child) => ...)`: several values, one
  builder (read `.value` inside).
- `WatchLayout<T>(select: (BoxConstraints c) => T, builder: (ctx, T v, child) => ...)`:
  a `LayoutBuilder` that rebuilds its content only when the *selected* result
  changes (a breakpoint, orientation, "is compact"), not on every pixel of
  resizing. Works by handing back the same widget instance when the result is
  equal, so the framework skips the subtree.
- `Watch.async(asyncVal, data:, loading:, error:)`.

### 2.4 Async
- `AsyncState<T>`: `AsyncLoading(previous)`, `AsyncData(value)`,
  `AsyncError(error, stack, previous)`. Keeps the old data while reloading.
- `AsyncVal<T>`: `load(() => future)`, `refresh()`. The last call wins; older
  results are dropped. Works for API calls, files, anything with a future.

### 2.5 Sources and storage
- `Val.fromStream(stream, initial)`: subscribes when the first listener arrives,
  cancels when the last leaves. For database watchers, sockets, platform streams.
- `Val.fromListenable(listenable, read)`: bridge any existing `Listenable`.
- `Store` (abstract): `read`, `write`, optional `watch`. `PersistedVal<T>(store,
  key, codec, initial, {debounce})` loads once, writes debounced, and follows
  external changes when the store can `watch`. A `shared_preferences` store is a
  separate add-on package so the core stays dependency-free.

### 2.6 Lifecycle
- `own(Val(0))` in a `State` (via a small mixin) disposes the value with the
  widget.
- Debug only (asserts, removed in release): `label`s, a per-widget rebuild
  counter, a warning for values that were never disposed.

## 3. How it should look
```dart
final zoom = Val(1.0);
final label = zoom.select((z) => '${(z * 100).round()}%'); // changes only when the text does

Watch(zoom, builder: (ctx, z, child) => Transform.scale(scale: z, child: child), child: page);
Watch(label, builder: (ctx, t, _) => Text(t));
```

## 4. Package layout
```
lib/ripple.dart              exports only the public API
lib/src/val.dart             Val, ReadVal
lib/src/derived.dart         select, map, combine
lib/src/batch.dart
lib/src/collections/         ListVal, MapVal, SetVal
lib/src/widgets/             Watch, WatchAll, WatchLayout
lib/src/async/               AsyncState, AsyncVal
lib/src/sources/             fromStream, fromListenable
lib/src/persist/             Store, PersistedVal
lib/src/debug/
test/  example/  benchmark/  docs/
```
`publish_to: none` for now. `flutter_lints` plus stricter analysis options.

## 5. Proof of performance
- **Rebuild-count tests**: for every widget, a test that changes value A and
  asserts that the widget showing B did not rebuild.
- **Benchmark app**: the same screens written with `setState`, `ripple`, Provider
  and signals, comparing rebuild counts and frame times (profile mode, on device).
- **Rules for the code**: no allocation on the notify path; a single-listener
  fast path; no streams or futures in the core.

## 6. Milestones
- **M0** Scaffold: `pubspec`, analysis options, CI (analyze + test), README.
- **M1** `Val`, `ReadVal`, `select`/`map`/`combine`, `batch`, `Watch`, tests.
- **M2** Collections and item-level watching.
- **M3** `Watch.select`, `WatchAll`, `WatchLayout`.
- **M4** `AsyncVal`, `Watch.async`, `fromStream`, `fromListenable`.
- **M5** `Store`, `PersistedVal`.
- **M6** Example app and benchmark; README with numbers.
- **M7** Adopt in Paper Reader Phase 1 (zoom, page renderer) as a git dependency.

## 7. Open points
1. Batching: explicit `batch()` only (proposed), or also coalesce to the next
   frame automatically?
2. Multi-value selects: Dart records, `combine((a, b))`, or the numbered
   `combine2/3`?
3. Do derived values compute on read (pull) or on change (push)? Proposed: pull
   with version stamps, so nothing is computed that nobody reads.
4. Add the `shared_preferences` store in this repo as a sub-package, or later?

## 8. Working agreement
Branches: `master` (default), `dev` (where work happens). Feature branches go
into `dev` through pull requests. Commits are authored as `albanybuipe96`;
Claude is added as co-author only occasionally.
