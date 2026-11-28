import 'package:flutter_test/flutter_test.dart';
import 'package:ripple/ripple.dart';

void main() {
  toStringTests();

  group('Signal', () {
    test('notifies when the value changes', () {
      final s = Signal(0);
      var calls = 0;
      s.addListener(() => calls++);
      s.value = 1;
      s.value = 2;
      expect(calls, 2);
      expect(s.value, 2);
    });

    test('an equal value does not notify and keeps the version', () {
      final s = Signal(1);
      var calls = 0;
      s.addListener(() => calls++);
      final v = s.version;
      s.value = 1;
      expect(calls, 0);
      expect(s.version, v);
    });

    test('equals decides what counts as the same', () {
      final s = Signal<List<int>>(
        [1],
        equals: (a, b) => a.length == b.length,
      );
      var calls = 0;
      s.addListener(() => calls++);
      s.value = [9];
      expect(calls, 0);
      s.value = [1, 2];
      expect(calls, 1);
    });

    test('update and set', () {
      final s = Signal(1);
      s.update((n) => n + 1);
      expect(s.value, 2);
      s.set(5);
      expect(s.value, 5);
    });

    test('notify announces an in-place change', () {
      final s = Signal<List<int>>([1]);
      var calls = 0;
      s.addListener(() => calls++);
      s.value.add(2);
      s.notify();
      expect(calls, 1);
    });
  });

  group('Batch', () {
    test('several sets give one notification per signal', () {
      final a = Signal(0);
      final b = Signal(0);
      var ca = 0;
      var cb = 0;
      a.addListener(() => ca++);
      b.addListener(() => cb++);
      Batch.run(() {
        a.value = 1;
        a.value = 2;
        a.value = 3;
        b.value = 1;
      });
      expect(ca, 1);
      expect(cb, 1);
      expect(a.value, 3);
    });

    test('nothing is announced until the outermost batch ends', () {
      final a = Signal(0);
      var calls = 0;
      a.addListener(() => calls++);
      Batch.run(() {
        Batch.run(() => a.value = 1);
        expect(calls, 0);
        a.value = 2;
      });
      expect(calls, 1);
    });

    test('returns the result and still announces when the body throws', () {
      final a = Signal(0);
      var calls = 0;
      a.addListener(() => calls++);
      expect(Batch.run(() => 42), 42);
      expect(
        () => Batch.run(() {
          a.value = 1;
          throw StateError('x');
        }),
        throwsStateError,
      );
      expect(calls, 1);
    });

    test('derived values read inside a batch are already up to date', () {
      final a = Signal(1);
      final doubled = a.map((n) => n * 2);
      Batch.run(() {
        a.value = 5;
        expect(doubled.value, 10);
      });
    });
  });

  group('Computed', () {
    test('select notifies only when the selected result changes', () {
      final zoom = Signal(1.0);
      final label = zoom.select((z) => '${(z * 100).round()}%');
      final seen = <String>[];
      label.addListener(() => seen.add(label.value));
      zoom.value = 1.001; // still 100%
      zoom.value = 1.5;
      expect(seen, ['150%']);
    });

    test('is lazy: no subscriptions without listeners', () {
      final a = Signal(1);
      final c = a.map((n) => n + 1);
      expect(c.value, 2);
      expect(a.hasObservers, isFalse);
      void listener() {}
      c.addListener(listener);
      expect(a.hasObservers, isTrue);
      c.removeListener(listener);
      expect(a.hasObservers, isFalse);
    });

    test('recomputes only when a source changed', () {
      final a = Signal(1);
      var runs = 0;
      final c = a.map((n) {
        runs++;
        return n + 1;
      });
      expect(c.value, 2);
      expect(c.value, 2);
      expect(runs, 1);
      a.value = 2;
      expect(c.value, 3);
      expect(runs, 2);
    });

    test('equal results do not change the version', () {
      final a = Signal(1);
      final c = a.map((n) => n.isEven);
      final v = c.version;
      a.value = 3;
      expect(c.version, v);
    });

    test('combine2 and combine3', () {
      final a = Signal(1);
      final b = Signal(2);
      final c = Signal(3);
      final sum2 = combine2<int, int, int>(a, b, (x, y) => x + y);
      final sum3 =
          combine3<int, int, int, int>(a, b, c, (x, y, z) => x + y + z);
      expect(sum2.value, 3);
      expect(sum3.value, 6);
      c.value = 10;
      expect(sum3.value, 13);
      expect(sum2.value, 3);
    });

    test('combineAll', () {
      final list = [Signal(1), Signal(2), Signal(3)];
      final total =
          combineAll<int, int>(list, (v) => v.reduce((a, b) => a + b));
      expect(total.value, 6);
      list[1].value = 10;
      expect(total.value, 14);
    });

    test('a diamond recomputes once and notifies once', () {
      final s = Signal(1);
      final a = s.map((n) => n + 1);
      final b = s.map((n) => n * 10);
      var runs = 0;
      final c = combine2<int, int, int>(a, b, (x, y) {
        runs++;
        return x + y;
      });
      var calls = 0;
      c.addListener(() => calls++);
      final base = runs;
      s.value = 2;
      expect(c.value, 3 + 20);
      expect(runs - base, 1);
      expect(calls, 1);
    });

    test('listeners hear about a change made in a batch', () {
      final s = Signal(1);
      final c = s.map((n) => n * 2);
      var calls = 0;
      c.addListener(() => calls++);
      Batch.run(() {
        s.value = 2;
        expect(c.value, 4); // read inside the batch
      });
      expect(calls, 1);
    });

    test('chains of computed values', () {
      final s = Signal(1);
      final a = s.map((n) => n + 1);
      final b = a.map((n) => n * 2);
      final seen = <int>[];
      b.addListener(() => seen.add(b.value));
      s.value = 2;
      s.value = 3;
      expect(seen, [6, 8]);
    });
  });
}

void toStringTests() {
  test('toString is the value', () {
    expect('${Signal(5)}', '5');
    expect('${Signal('John Smith', label: 'name')}', 'John Smith');
    expect('${Signal<int?>(null)}', 'null');
  });
}
