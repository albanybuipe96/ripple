# ripple: specification (draft 1)

A small, fast state-management package for Flutter. Private for now. Flutter
package, no dependencies beyond the SDK.

## 1. Goal and rules

**The goal is fewer *unnecessary* rebuilds at a lower total cost, not fewer
rebuilds at any cost.** A rebuild avoided is worth nothing if the dependency
tracking, memory allocation or scheduling needed to avoid it costs as much as
the rebuild would have. Every feature must come out ahead against that
baseline, or it does not go in.

1. **Pay only for what you use.** A plain `Signal` and a `Observer` cost about the same
   as a bare `ValueNotifier` and `ValueListenableBuilder`: no extra object per
   listener, no registry, no zone or global lookup on the hot path. Anything
   more (select, combine, batch, async, persistence) is paid for only by the code
   that asks for it.
2. **Explicit.** You say what a widget watches. No hidden tracking in the core.
   (An optional auto-tracking `Observer.auto` may come later, never required, and
   only if the benchmarks show its cost is acceptable.)
3. **Built on the framework's own parts.** `ValueNotifier`, `ListenableBuilder`,
   `LayoutBuilder`. No streams in the core.
4. **Equal means no change.** Setting an equal value does not notify. The check is
   one `==` call, and can be switched off for types where `==` is costly.
5. **Nothing is computed that nobody reads.** Derived values are lazy and hold
   no subscriptions while they have no listeners.
6. **Small.** No global store, dependency injection, code generation, routing or
   reducers.
7. **Measured against the total.** Every performance claim is judged on the
   whole cost, not on rebuild counts alone (see section 5).

### 1.1 When not to use the clever parts
`select`, `combine`, item-level watching and `batch` are tools for the case where
a rebuild is *expensive* or *frequent*. For a small widget that changes rarely,
a plain `Observer` is faster overall, because a selector adds an object, a
comparison and a listener. The documentation says so, with the numbers, next to
each feature, and the benchmark includes the "too small to be worth it" cases.

## 2. Pieces

Names (decided): `Signal`, `Computed`, `SignalList`, `SignalMap`, `Observer`,
`Effect`, `Batch`. Names added to complete the set: `ReadSignal` (read-only
interface), `SignalSet`, `ObserverLayout`, `ObserverAll`, `AsyncSignal`,
`PersistedSignal`.


### 2.1 Values
- `ReadSignal<T>` is `ValueListenable<T>`: something you can read and listen to.
- `Signal<T>(initial, {equals, label})` is a `ValueNotifier<T>` that skips equal
  sets. `set(v)`, `update((v) => ...)`.
- `v.select((x) => ...)` returns a `Computed<R>` (a `ReadSignal<R>`) that notifies only when the
  *selected* result changes. Lazy: it listens to its source only while it has
  listeners, so it cannot leak.
- `v.map(f)` is `select` for a plain transform.
- `combine2(a, b, f)`, `combine3(...)`, `combineAll([..], f)`: a `Computed<R>`
  that recomputes once per change and notifies only if the result changed.
- `Batch.run(() { ... })`: several sets, one notification per value, and derived
  values recompute once.

### 2.2 Collections
- `SignalList<T>`, `SignalMap<K, V>`, `SignalSet<T>`: change in place, notify once per
  operation (once per `batch`). Expose an unmodifiable view.
- `list.at(i)`, `map.at(key)`: a `ReadSignal` that notifies only when that item
  changes, so changing one row does not rebuild the list.
- `list.length`, `map.keys`: ready-made selected values.

### 2.3 Widgets
- `Observer<T>(val, builder: (ctx, v, child) => ..., child: ...)`. The `child` is
  never rebuilt. Wraps `ListenableBuilder`.
- `Observer.select(val, select: ..., builder: ...)`: rebuilds only when the
  selected part changes.
- `ObserverAll([a, b, c], builder: (ctx, child) => ...)`: several values, one
  builder (read `.value` inside).
- `ObserverLayout<T>(select: (BoxConstraints c) => T, builder: (ctx, T v, child) => ...)`:
  a `LayoutBuilder` that rebuilds its content only when the *selected* result
  changes (a breakpoint, orientation, "is compact"), not on every pixel of
  resizing. Works by handing back the same widget instance when the result is
  equal, so the framework skips the subtree.
- `Observer.async(asyncSignal, data:, loading:, error:)`.

### 2.3b Effects
- `ViewModel.computed(sources, compute, ...)` / `OwnsSignals.computed(...)`: a
  `Computed` owned by the ViewModel or `State`; lazy, so `late final` is fine.
- `ViewModel.effect(sources, run, ...)` / `OwnsSignals.effect(...)`: an
  `Effect` owned by the ViewModel or `State`, stopped with it. Call it from the
  constructor or `initState`, not a `late final` field.
- `Effect(signals, (…) { ... })`: runs a side effect when the given signals
  change (logging, saving, navigation). Returns a handle with `dispose()`; the
  `State` mixin disposes it with the widget. Same cost rules as everything else.

### 2.4 Async
- `AsyncState<T>`: `AsyncLoading(previous)`, `AsyncData(value)`,
  `AsyncError(error, stack, previous)`. Keeps the old data while reloading.
- `AsyncSignal<T>`: `load(() => future)`, `refresh()`. The last call wins; older
  results are dropped. Works for API calls, files, anything with a future.

### 2.5 Sources and storage
- `Signal.fromStream(stream, initial)`: subscribes when the first listener arrives,
  cancels when the last leaves. For database watchers, sockets, platform streams.
- `Signal.fromListenable(listenable, read)`: bridge any existing `Listenable`.
- `Store` (abstract): `read`, `write`, optional `watch`. `PersistedSignal<T>(store,
  key, codec, initial, {debounce})` loads once, writes debounced, and follows
  external changes when the store can `watch`. A `shared_preferences` store is a
  separate add-on package so the core stays dependency-free.

### 2.6 Lifecycle
- `ViewModel` (built): a screen's state and logic in a plain class. `own(x)`
  registers signals, effects, subscriptions and timers, disposed newest first.
  `ViewModelScope<T>` creates it when the screen opens, disposes it when it
  closes, and `ViewModelScope.of<T>(context)` (or the shorter
  `context.of<T>()`, with `context.maybeOf<T>()` for a null instead of an
  error) finds it below (no rebuilds: the object never changes).
  `ViewModelScope<T>.value(value:, builder:)` provides a ViewModel that
  already exists and never disposes it, for a sheet or dialog that sits under
  the Navigator, not under the screen. Keep the same ViewModel for the scope's
  life (another one needs another key).
- Debug only (asserts, removed in release): `label`s, a per-widget rebuild
  counter, a warning for values that were never disposed.

## 3. How it should look
```dart
final zoom = Signal(1.0);
final label = zoom.select((z) => '${(z * 100).round()}%'); // changes only when the text does

Observer(zoom, builder: (ctx, z, child) => Transform.scale(scale: z, child: child), child: page);
Observer(label, builder: (ctx, t, _) => Text(t));
```

## 4. Package layout
```
lib/ripple.dart              exports only the public API
lib/src/signal.dart             Signal, ReadSignal
lib/src/derived.dart         select, map, combine
lib/src/batch.dart   (Batch)
lib/src/collections/         SignalList, SignalMap, SignalSet
lib/src/widgets/             Observer, ObserverAll, ObserverLayout
lib/src/async/               AsyncState, AsyncSignal
lib/src/sources/             fromStream, fromListenable
lib/src/persist/             Store, PersistedSignal
lib/src/debug/
test/  example/  benchmark/  docs/
```
`publish_to: none` for now. `flutter_lints` plus stricter analysis options.

## 5. Proof of performance
Rebuild counts alone can be gamed, so every benchmark records the **total cost**:
- **Rebuild-count tests**: changing value A must not rebuild the widget showing
  B (correctness of the promise).
- **Cost tests**: the same scenario against the plain baseline (`setState`,
  bare `ValueNotifier` + `ValueListenableBuilder`, Provider, signals). Recorded
  per scenario: frame build and raster time (profile mode, on device), object
  allocations per update and per widget (Dart VM allocation profile), memory per
  1,000 watchers, listener add/remove time, and the time for one update with 1,
  10 and 1,000 listeners.
- **Break-even cases**: for each feature, find where it stops paying (for
  example, how expensive a subtree must be before `select` beats a plain
  `Observer`) and publish the threshold.
- **Rules for the code**: no allocation on the notify path; a single-listener
  fast path; no closures created per notify; no streams or futures in the core;
  no global state touched on the plain path.
- A feature that is slower in total than the baseline in its intended use is
  redesigned or removed, even if it reduces rebuilds.

## 6. Milestones
- **M0** Scaffold: `pubspec`, analysis options, CI (analyze + test), README.
- **M1** `Signal`, `ReadSignal`, `select`/`map`/`combine`, `batch`, `Observer`, tests.
- **M2** Collections and item-level watching. (Built: `SignalList`,
  `SignalMap`, `SignalSet`; `at(i)`, `at(key)`, `has(item)` watch one slot,
  edits to one slot tell one watcher in constant time; structural edits check
  each watcher once.)
- **M3** `Observer.select`, `ObserverAll`, `ObserverLayout`, `Effect`.
  (Built. `Effect` coalesces: several sources changed in one `Batch` run it
  once.)
- **M4** `AsyncSignal`, `Observer.async`, `AsyncSignal.fromStream`,
  `ListenableSignal` (the spec's `fromListenable`; a class, because Dart cannot
  add static members to `Signal` from another file). Stale results from a
  superseded load are ignored. Also built: `AsyncSignal.watching` (reload when
  sources change, `Effect`-coalesced, optional debounce) and `AsyncAction`
  (`run()`, joins a run in flight, errors kept in the state, `reset()`).
- **M5** `Store`, `MemoryStore`, `PersistedSignal`. (Built. Debounced writes
  (default 300 ms, zero = at once), `flush`, save on dispose, `watch` support,
  decode and write errors go to `onError`. The `shared_preferences` store is a
  later separate package.)
- **M6** README with numbers. (Built. The example app and benchmarks came
  earlier; `select` break-even and allocation counts are still unmeasured.)
- **M6b** Local state (built): `Local<T>` owns one signal for a small piece of
  UI, `OwnsSignals` mixin for an existing `State`, `toggle` / `increment` /
  `decrement` on `Signal<bool>` / `Signal<int>`, and `Observer` and friends
  accept any `ValueListenable`. Also `setClamped`, `cycle`, `not()`, `Codecs` and
  `PersistedSignal.withCodec`, `debounced` / `throttled`, `TextSignal`, and
  `Effect.onError` (an error in one effect no longer stops the rest of a
  batch).
- **M7** Adopt in Paper Reader Phase 1 (zoom, page renderer) as a git dependency.

## 7. Open points
1. Batching: explicit `Batch` only (proposed), or also coalesce to the next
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
