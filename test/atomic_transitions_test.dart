import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ripple/ripple.dart';

void main() {
  test('a detached collection item keeps a lazy computed current', () {
    final list = SignalList<int>([1]);
    final item = list.at(0);
    final doubled = item.map((n) => (n ?? 0) * 2);
    void listener() {}
    doubled.addListener(listener);
    expect(doubled.value, 2);
    doubled.removeListener(listener);
    list[0] = 2;
    expect(doubled.value, 4);
    doubled.addListener(listener);
    list[0] = 3;
    expect(doubled.value, 6);
    doubled.dispose();
    list.dispose();
  });

  test('old and new handles can both reattach to the same collection key', () {
    final map = SignalMap<String, int>({'a': 1});
    final old = map.at('a');
    void listener() {}
    old.addListener(listener);
    old.removeListener(listener);
    final fresh = map.at('a');
    var oldCalls = 0;
    var freshCalls = 0;
    fresh.addListener(() => freshCalls++);
    old.addListener(() => oldCalls++);
    map['a'] = 2;
    expect(oldCalls, 1);
    expect(freshCalls, 1);
    map.dispose();
  });

  test('unsubscribed item reads do not populate the watcher registry', () {
    final list = SignalList<int>([1]);
    expect(identical(list.at(0), list.at(0)), isFalse);
    list.dispose();
  });

  test('a dormant item invalidates after an in-place touch', () {
    final list = SignalList<List<int>>([
      [1],
    ]);
    final derived = list.at(0).map((v) => v!.length);
    void listener() {}
    derived.addListener(listener);
    expect(derived.value, 1);
    derived.removeListener(listener);
    list[0].add(2);
    list.touch(0);
    expect(derived.value, 2);
    derived.dispose();
    list.dispose();
  });

  test('parent listeners see fresh item-derived values', () {
    final list = SignalList<int>([1, 2]);
    final first = list.at(0).map((v) => v! * 2);
    final second = list.at(1).map((v) => v! * 2);
    void listener() {}
    first.addListener(listener);
    second.addListener(listener);
    final seen = <List<int>>[];
    final effect = Effect([list], () => seen.add([first.value, second.value]));
    list[0] = 3;
    list.replace([4, 5]);
    expect(seen, [
      [6, 4],
      [8, 10],
    ]);
    effect.dispose();
    first.dispose();
    second.dispose();
    list.dispose();
  });

  test('all item listeners see a consistent structural edit', () {
    final list = SignalList<int>([1, 2]);
    final first = list.at(0);
    final second = list.at(1).map((v) => v! * 2);
    void listener() {}
    second.addListener(listener);
    final seen = <int>[];
    first.addListener(() => seen.add(second.value));
    list.replace([3, 4]);
    expect(seen, [8]);
    second.dispose();
    list.dispose();
  });

  test('map and set parent effects see updated item versions', () {
    final map = SignalMap<String, int>({'a': 1});
    final set = SignalSet<int>();
    final mapped = map.at('a').map((v) => v! * 2);
    final membership = set.has(1).map((v) => v ? 'yes' : 'no');
    expect(mapped.value, 2);
    expect(membership.value, 'no');
    final seen = <Object>[];
    final a = Effect([map], () => seen.add(mapped.value));
    final b = Effect([set], () => seen.add(membership.value));
    map['a'] = 2;
    set.add(1);
    expect(seen, [4, 'yes']);
    a.dispose();
    b.dispose();
    mapped.dispose();
    membership.dispose();
    map.dispose();
    set.dispose();
  });

  test('a nested batch during notification coalesces outer effects', () {
    final a = Signal(0);
    final b = Signal(0);
    final c = Signal(0);
    a.addListener(() => Batch.run(() => c.value++));
    var calls = 0;
    final effect = Effect([a, b, c], () => calls++);
    Batch.run(() {
      a.value = 1;
      b.value = 1;
    });
    expect(calls, 1);
    effect.dispose();
    a.dispose();
    b.dispose();
    c.dispose();
  });

  test('effect-induced notifications settle before the next queued effect', () {
    final a = Signal(0);
    final b = Signal(0);
    var calls = 0;
    final first = Effect([a], () => b.value++);
    final second = Effect([a, b], () => calls++);
    Batch.run(() => a.value = 1);
    expect(calls, 1);
    first.dispose();
    second.dispose();
    a.dispose();
    b.dispose();
  });

  test('history and flags settle before value listeners run', () {
    final history = HistorySignal<int>(0);
    final seen = <bool>[];
    history.addListener(() => seen.add(history.canUndo.value));
    history.value = 1;
    expect(seen, [true]);
    history.dispose();
  });

  test('reentrant history edits preserve chronological undo order', () {
    final history = HistorySignal<int>(0);
    void listener() {
      if (history.value == 1) history.value = 2;
    }

    history.addListener(listener);
    history.value = 1;
    expect(history.value, 2);
    expect(history.undoDepth, 2);
    history.removeListener(listener);
    expect(history.undo(), isTrue);
    expect(history.value, 1);
    expect(history.undo(), isTrue);
    expect(history.value, 0);
    history.dispose();
  });

  test('AsyncAction reserves its future before announcing loading', () async {
    final result = Completer<int>();
    var calls = 0;
    final action = AsyncAction<int>(() {
      calls++;
      return result.future;
    });
    Future<AsyncState<int>>? reentrant;
    action.addListener(() {
      if (action.isRunning) reentrant = action.run();
    });
    final first = action.run();
    expect(calls, 1);
    expect(identical(first, reentrant), isTrue);
    result.complete(7);
    await first;
    action.dispose();
  });
}
