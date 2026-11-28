import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripple/ripple.dart';

Widget host(Widget child) =>
    Directionality(textDirection: TextDirection.ltr, child: child);

void main() {
  group('Observer.select', () {
    testWidgets('rebuilds only when the selected value changes', (t) async {
      final person = Signal<(String, int)>(('Ada', 36));
      var builds = 0;
      await t.pumpWidget(host(Observer.select<(String, int), String>(
        signal: person,
        select: (p) => p.$1,
        builder: (_, name, __) {
          builds++;
          return Text(name);
        },
      )));
      expect(builds, 1);
      person.value = ('Ada', 37);
      await t.pump();
      expect(builds, 1);
      person.value = ('Grace', 37);
      await t.pump();
      expect(builds, 2);
      expect(find.text('Grace'), findsOneWidget);
    });

    testWidgets('equals decides what counts as the same', (t) async {
      final n = Signal(0);
      var builds = 0;
      await t.pumpWidget(host(Observer.select<int, int>(
        signal: n,
        select: (v) => v,
        equals: (a, b) => a ~/ 10 == b ~/ 10,
        builder: (_, v, __) {
          builds++;
          return Text('$v');
        },
      )));
      n.value = 5;
      await t.pump();
      expect(builds, 1);
      n.value = 15;
      await t.pump();
      expect(builds, 2);
    });

    testWidgets('stops listening when removed', (t) async {
      final n = Signal(0);
      await t.pumpWidget(host(Observer.select<int, int>(
        signal: n,
        select: (v) => v,
        builder: (_, v, __) => Text('$v'),
      )));
      expect(n.hasObservers, isTrue);
      await t.pumpWidget(host(const SizedBox()));
      expect(n.hasObservers, isFalse);
    });
  });

  group('ObserverAll', () {
    testWidgets('rebuilds when any signal changes, once per frame', (t) async {
      final a = Signal('x');
      final b = Signal('y');
      var builds = 0;
      await t.pumpWidget(host(ObserverAll(
        signals: [a, b],
        builder: (_, __) {
          builds++;
          return Text('${a.value}${b.value}');
        },
      )));
      expect(builds, 1);
      Batch.run(() {
        a.value = 'p';
        b.value = 'q';
      });
      await t.pump();
      expect(builds, 2);
      expect(find.text('pq'), findsOneWidget);
    });

    testWidgets('follows a changed list of signals', (t) async {
      final a = Signal(1);
      final b = Signal(2);
      Widget make(List<Listenable> s) => host(ObserverAll(
            signals: s,
            builder: (_, __) => Text('${a.value}${b.value}'),
          ));
      await t.pumpWidget(make([a]));
      await t.pumpWidget(make([b]));
      expect(a.hasObservers, isFalse);
      expect(b.hasObservers, isTrue);
    });
  });

  group('ObserverLayout', () {
    testWidgets('rebuilds for a new value and for new constraints', (t) async {
      final n = Signal(1);
      var builds = 0;
      Widget make(double width) => host(Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: ObserverLayout<int>(
                signal: n,
                builder: (_, c, v, __) {
                  builds++;
                  return Text('$v ${c.maxWidth}');
                },
              ),
            ),
          ));
      await t.pumpWidget(make(100));
      expect(find.text('1 100.0'), findsOneWidget);
      n.value = 2;
      await t.pump();
      expect(find.text('2 100.0'), findsOneWidget);
      await t.pumpWidget(make(200));
      expect(find.text('2 200.0'), findsOneWidget);
      expect(builds, 3);
    });
  });

  group('Effect', () {
    test('runs when a source changes, not for an equal value', () {
      final s = Signal(0);
      var runs = 0;
      final e = Effect([s], () => runs++);
      s.value = 1;
      s.value = 1;
      s.value = 2;
      expect(runs, 2);
      e.dispose();
    });

    test('immediate runs once now', () {
      final s = Signal(0);
      var runs = 0;
      final e = Effect([s], () => runs++, immediate: true);
      expect(runs, 1);
      e.dispose();
    });

    test('runs once for several sources changed in a batch', () {
      final a = Signal(0);
      final b = Signal(0);
      var runs = 0;
      final e = Effect([a, b], () => runs++);
      Batch.run(() {
        a.value = 1;
        b.value = 1;
      });
      expect(runs, 1);
      a.value = 2;
      expect(runs, 2);
      e.dispose();
    });

    test('sees the final values after a batch', () {
      final a = Signal(0);
      final b = Signal(0);
      final seen = <int>[];
      final e = Effect([a, b], () => seen.add(a.value + b.value));
      Batch.run(() {
        a.value = 1;
        b.value = 10;
      });
      expect(seen, [11]);
      e.dispose();
    });

    test('dispose stops it, even inside a pending batch', () {
      final s = Signal(0);
      var runs = 0;
      final e = Effect([s], () => runs++);
      Batch.run(() {
        s.value = 1;
        e.dispose();
      });
      s.value = 2;
      expect(runs, 0);
      expect(s.hasObservers, isFalse);
    });

    test('works with a Computed source', () {
      final a = Signal(1);
      final doubled = a.map((n) => n * 2);
      final seen = <int>[];
      final e = Effect([doubled], () => seen.add(doubled.value));
      a.value = 2;
      a.value = 3;
      expect(seen, [4, 6]);
      e.dispose();
    });
  });
}
