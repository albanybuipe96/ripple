# ripple

A small Flutter state-management package built around `ChangeNotifier`-backed `signals`, with custom
`Observer` widgets and `LayoutBuilder` integration.

A change in a value rebuilds only the widgets that show that value, and nothing
else on the page. It does this without costing more than it saves: in the
benchmark below it matches a bare `ValueNotifier` and `ValueListenableBuilder`
in time and memory, and adds batching, derived values, collections, async
state, persistence and ViewModels on top.

Private package. Add it from git:

```yaml
dependencies:
  ripple:
    git:
      url: https://github.com/albanybuipe96/ripple.git
      ref: dev
```

## The basics

```dart
final count = Signal(0);

// Show it. Only this widget is built again when `count` changes.
Observer<int>(
  signal: count,
  builder: (context, value, child) => Text('$value'),
)

count.value++; // or count.update((n) => n + 1)
```

* Setting a value equal to the current one does nothing.
* `Observer` takes a `child` that is built once and never rebuilt by it, and
  works with any `ValueListenable`, so a plain `ValueNotifier` is fine.
* A `Signal<Person>` works too. Replace the value (`person.value =
  person.value.copyWith(...)`); after changing an object in place call
  `person.notify()`.

## What is in it

|                                                                     |                                                                                               |
|---------------------------------------------------------------------|-----------------------------------------------------------------------------------------------|
| `Signal<T>`, `ReadSignal<T>`                                        | a value that notifies when it changes                                                         |
| `Observer<T>`                                                       | rebuilds itself when a signal changes                                                         |
| `Observer.select`                                                   | rebuilds only when `select(value)` changes                                                    |
| `ObserverAll`                                                       | one widget watching several signals                                                           |
| `ObserverLayout`                                                    | an observer that also sees its constraints                                                    |
| `Observer.async`                                                    | data / loading / error from an `AsyncSignal`                                                  |
| `signal.select`, `signal.map`, `combine2`, `combine3`, `combineAll` | derived values, lazy and glitch-free                                                          |
| `Batch.run`                                                         | many changes, one notification per signal                                                     |
| `Effect`                                                            | a side effect when signals change; once per batch                                             |
| `SignalList`, `SignalMap`, `SignalSet`                              | in-place collections with `at(i)`, `at(key)`, `has(item)`                                     |
| `AsyncSignal`, `AsyncSignal.fromStream`                             | API calls and streams as state                                                                |
| `AsyncSignal.watching`                                              | a load that runs again when other signals change, with optional debounce                      |
| `AsyncAction`                                                       | something the user does (save, send): running state, no double runs, errors kept              |
| `ListenableSignal`                                                  | any `Listenable` (a controller) as a signal                                                   |
| `Store`, `MemoryStore`, `PersistedSignal`, `Codecs`                 | values kept in storage, saved debounced; ready-made codecs for numbers, bools, enums and JSON |
| `debounced`, `throttled`                                            | a signal that settles after quiet, or changes at most once per interval                       |
| `TextSignal`                                                        | a text value and its `TextEditingController`, in step both ways                               |
| `Local<T>`                                                          | state for one small piece of UI, owned and disposed by the widget                             |
| `OwnsSignals`                                                       | `own(...)` inside an existing `State`                                                         |
| `toggle()`, `increment()`, `decrement()`                            | shortcuts on `Signal<bool>` and `Signal<int>`                                                 |
| `setClamped(v, min, max)`, `cycle(values)`, `not()`                 | set within a range; step through a list and wrap; the opposite of a boolean signal            |
| `ViewModel`, `ViewModelScope`                                       | a screen's state and logic, created and disposed with the screen                              |

The `example/` app has one card per feature, each showing how many times its
parts were built. Run `flutter create .` inside `example` once to make the
platform folders.

## Small pieces of state

For a toggle, a counter or a selected tab, skip the `StatefulWidget`:

```dart
Local<bool>(
  initial: false,
  builder: (context, open, child) => Column(children: [
    TextButton(onPressed: open.toggle, child: const Text('Details')),
    if (open.value) const Details(),
  ]),
)
```

The signal is made once and disposed when the widget leaves. The builder
reruns when it changes, like `StatefulBuilder`; put static parts in `child`.
In an existing `State`, mix in `OwnsSignals` and write
`late final open = own(Signal(false));`.

Make a derived value with `computed(sources, compute, equals: ...)`; it is
lazy and disposed with its owner, so `late final` is fine. Start a side
effect that stops with its owner with `effect(...)`: in a
ViewModel's constructor, or in `initState`:
`effect([filter], _reload, immediate: true)`.

## ViewModels

Keep a screen's state and the code that changes it out of the widgets:

```dart
class ProfileViewModel extends ViewModel {
  ProfileViewModel(this._api);

  final Api _api;

  late final _saving = own(Signal(false));
  late final user = own(AsyncSignal(_api.fetchUser));

  ReadSignal<bool> get saving => _saving; // read-only for the UI

  Future<void> save() async {
    _saving.value = true;
    try {
      await _api.save();
    } finally {
      _saving.value = false;
    }
  }
}

ViewModelScope<ProfileViewModel>(
  create: () => ProfileViewModel(api),
  builder: (context, vm) => ProfileView(vm),
)
```

Everything passed to `own` is disposed with the ViewModel, newest first. The
ViewModel is plain Dart, so it tests without widgets. Deep descendants get it
with `context.of<ProfileViewModel>()` (the same as
`ViewModelScope.of<ProfileViewModel>(context)`), which does not cause
rebuilds. `context.maybeOf<T>()` gives null when there is no scope.

A bottom sheet or dialog sits under the Navigator, not under the screen's scope.
Give it the screen's ViewModel with `ViewModelScope<T>.value(value: vm,
builder: …)`: it provides an existing ViewModel and does not dispose it. Keep
the same ViewModel for the scope's life.

## Collections

```dart
final rows = SignalList<int>(List.filled(1000, 0));

Observer<int?>(
  signal: rows.at(i), // hears only about row i
  builder: (_, v, __) => Text('$v'),
)

rows.update(500, (n) => n + 1); // tells row 500 only
```

Each edit is one notification, however many items it touches, and edits that
change nothing notify nobody. Changing one slot costs the same with 10 or
10,000 watched slots. Edits that shift items (`insert`, `removeAt`, `sort`)
check every watched slot once.

## Measured

The benchmark builds 1,000 rows four ways and changes one row 200 times.
`flutter test benchmark` runs it; the CI `benchmark` job prints the tables.
It runs on a host without a GPU, so the times show the widget layer's CPU work
for comparing the variants with each other, not frame budgets.

Row builds for 200 updates of one row:

| variant                   | row builds |
|---------------------------|------------|
| `setState` on the parent  | 200,000    |
| `ValueNotifier` per row   | 200        |
| ripple `Signal` per row   | 200        |
| ripple `SignalList.at(i)` | 200        |

Time for those 200 updates, from three CI runs (it moves with the runner's
load, so read the ratios, not the milliseconds):

| variant                   | fastest run | slowest run |
|---------------------------|-------------|-------------|
| `setState` on the parent  | 2,104 ms    | 4,684 ms    |
| `ValueNotifier` per row   | 648 ms      | 1,543 ms    |
| ripple `Signal` per row   | 586 ms      | 1,362 ms    |
| ripple `SignalList.at(i)` | 585 ms      | 1,581 ms    |

* Against `setState`, all three signal variants build 1,000 times fewer rows
  and run about 2 to 3 times faster.
* Against a bare `ValueNotifier`, ripple is within the noise (about 15%) in
  both directions. It does not beat it on speed; what it adds is the features.

Memory held with the 1,000 rows on screen (heap in use after a forced
collection):

| variant                   | per row |
|---------------------------|---------|
| `setState` on the parent  | 10.4 KB |
| `ValueNotifier` per row   | 10.0 KB |
| ripple `SignalList.at(i)` | 10.1 KB |
| ripple `Signal` per row   | 9.9 KB  |

Nearly all of it is the row's own widgets, elements and render objects. The
state-management layer adds a few hundred bytes at most, and nothing was left
behind after the rows were removed.

**Not measured yet:** allocations per update, frame times on a device, and the
break-even size at which `select` or `Observer.select` start to pay for their
extra comparison. Until then, use the rule below.

## When not to use the clever parts

`select`, `combine`, `ObserverAll` and item-level `at()` pay for themselves
when a rebuild is expensive or frequent. For a small widget that changes
rarely, a plain `Observer` is the cheapest: a selector adds an object, a
comparison and a listener. Reach for the cleverer part when you can name the
rebuild it saves.

## Design notes

[docs/SPEC.md](docs/SPEC.md) has the goals, the rules the code follows (no
allocation on the notify path, no streams or futures in the core, nothing
global on the plain path) and the milestones. Notifications are batched only
when you ask (`Batch.run`); derived values are computed when read and cached by
version, and listen to their sources only while something listens to them.

## Text fields

`TextSignal` is a `Signal<String>` that also owns the `TextEditingController`.
Typing changes the signal; setting the signal changes the field. A complete
screen:

```dart
import 'package:flutter/material.dart';
import 'package:ripple/ripple.dart';

class GreetingScreen extends StatefulWidget {
  const GreetingScreen({super.key});

  @override
  State<GreetingScreen> createState() => _GreetingScreenState();
}

class _GreetingScreenState extends State<GreetingScreen>
    with OwnsSignals<GreetingScreen> {
  // Disposed with this State, and so is its controller.
  late final name = own(TextSignal('Ada'));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Greeting')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // The field and the signal share one value.
            TextField(
              controller: name.controller,
              decoration: const InputDecoration(labelText: 'Your name'),
            ),
            const SizedBox(height: 16),
            // Rebuilds on every keystroke, and only this Text.
            Observer<String>(
              signal: name,
              builder: (context, value, child) => Text('Hello, $value!'),
            ),
            // Setting the value updates the field and moves the cursor to the end.
            TextButton(
              onPressed: () => name.value = '',
              child: const Text('Clear'),
            ),
          ],
        ),
      ),
    );
  }
}
```

## Forms and undo

| Piece                   | What it gives you                                                                                  |
|-------------------------|----------------------------------------------------------------------------------------------------|
| `Field<T>` / `Field.of` | value, lazy `error`, `isValid`, `touched`, `visibleError`, `isDirty`, `reset()`                    |
| `Validators`            | `required`, `minLength`, `maxLength`, `pattern`, `notNull`, `compose`                              |
| `FieldGroup`            | `isValid`, `isDirty`, `touchAll()`, `submit(onValid)`, `reset()`                                   |
| `CountdownSignal`       | seconds left as a `ReadSignal<int>`: `start`, `pause`, `resume`, `reset`, `onDone`; owns one timer |
| `HistorySignal<T>`      | a `Signal` with `undo()`, `redo()`, `canUndo`, `canRedo`, `group`, `coalesce`, `maxLength`         |

`HistorySignal` is a separate class: a plain `Signal` has no history hooks and pays nothing for it.

## Debugging

```dart
void main() {
  Ripple.observer = ConsoleObserver();
  runApp(const MyApp());
}
```

Prints each signal change (`ripple count: 0 -> 1`), computed recomputes, batch flushes, effect run
times, async transitions and effect errors. Give signals a `label` to name them. `ColorObserver`
prints the same with a coloured marker per kind of line (add `ansi: true` for coloured text in
consoles that support it). Implement `RippleObserver` to send them elsewhere.

Only debug builds call the observer; the hooks are compiled out of profile and release builds. With
no observer set, a debug build pays one null check per change.

`'$count'` on a `Signal` gives its value (`5`), so `Text('$count')` works inside an `Observer`
builder. Outside one it is just a read and will not update by itself.

`Local<T>.shared(signal, builder: ...)` shows a signal you made and change from elsewhere, as in the
counter demo. `Local` never disposes it; whoever made it does.

In a `State` (with `OwnsSignals`) or a `ViewModel`, `late final count = signal(0);` makes a signal
that is disposed with its owner. It is `own(Signal(0))` without the constructor.

## Animation

| Piece                               | What it gives you                                                                                                                          |
|-------------------------------------|--------------------------------------------------------------------------------------------------------------------------------------------|
| `target.animated(duration, curve:)` | a `ReadSignal` that glides to the target's value (double, int, Color, Offset, Size, Rect, EdgeInsets, Alignment, or your own `lerp`)       |
| `AnimationSignal`                   | an animation controller as a signal: `forward`, `reverse`, `repeat`, `animateTo`, `stop`, `reset`, `jumpTo`, `status`; no `TickerProvider` |

Both tick only while moving, so at rest they cost nothing. Each frame is a notification: use them in
a small subtree with `child` for the static parts.
