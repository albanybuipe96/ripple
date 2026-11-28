import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripple/ripple.dart';

Widget host(List<Widget> children) => Directionality(
      textDirection: TextDirection.ltr,
      child: Column(children: children),
    );

void main() {
  testWidgets('changing A rebuilds only the widget showing A', (tester) async {
    final a = Signal(0);
    final b = Signal(0);
    var buildsA = 0;
    var buildsB = 0;
    await tester.pumpWidget(host([
      Observer<int>(
        signal: a,
        builder: (_, v, __) {
          buildsA++;
          return Text('a$v');
        },
      ),
      Observer<int>(
        signal: b,
        builder: (_, v, __) {
          buildsB++;
          return Text('b$v');
        },
      ),
    ]));
    expect([buildsA, buildsB], [1, 1]);

    a.value = 1;
    await tester.pump();
    expect([buildsA, buildsB], [2, 1]);
    expect(find.text('a1'), findsOneWidget);

    b.value = 1;
    await tester.pump();
    expect([buildsA, buildsB], [2, 2]);
  });

  testWidgets('an equal value does not rebuild', (tester) async {
    final a = Signal(1);
    var builds = 0;
    await tester.pumpWidget(host([
      Observer<int>(
        signal: a,
        builder: (_, v, __) {
          builds++;
          return Text('$v');
        },
      ),
    ]));
    a.value = 1;
    await tester.pump();
    expect(builds, 1);
  });

  testWidgets('the child is not rebuilt', (tester) async {
    final a = Signal(0);
    var childBuilds = 0;
    await tester.pumpWidget(host([
      Observer<int>(
        signal: a,
        child: Builder(
          builder: (_) {
            childBuilds++;
            return const Text('child');
          },
        ),
        builder: (_, v, child) => Column(children: [Text('$v'), child!]),
      ),
    ]));
    a.value = 1;
    await tester.pump();
    a.value = 2;
    await tester.pump();
    expect(childBuilds, 1);
    expect(find.text('2'), findsOneWidget);
  });

  testWidgets('a selected value rebuilds only when its result changes',
      (tester) async {
    final zoom = Signal(1.0);
    final label = zoom.select((z) => '${(z * 100).round()}%');
    var builds = 0;
    await tester.pumpWidget(host([
      Observer<String>(
        signal: label,
        builder: (_, t, __) {
          builds++;
          return Text(t);
        },
      ),
    ]));
    zoom.value = 1.001;
    await tester.pump();
    expect(builds, 1);
    zoom.value = 1.5;
    await tester.pump();
    expect(builds, 2);
    expect(find.text('150%'), findsOneWidget);
  });

  testWidgets('a batch of changes rebuilds once', (tester) async {
    final a = Signal(0);
    final b = Signal(0);
    final sum = combine2<int, int, int>(a, b, (x, y) => x + y);
    var builds = 0;
    await tester.pumpWidget(host([
      Observer<int>(
        signal: sum,
        builder: (_, v, __) {
          builds++;
          return Text('$v');
        },
      ),
    ]));
    Batch.run(() {
      a.value = 1;
      b.value = 2;
    });
    await tester.pump();
    expect(builds, 2);
    expect(find.text('3'), findsOneWidget);
  });

  testWidgets('swapping the signal moves the listener', (tester) async {
    final a = Signal(1);
    final b = Signal(2);
    Widget build(Signal<int> s) => host([
          Observer<int>(signal: s, builder: (_, v, __) => Text('$v')),
        ]);
    await tester.pumpWidget(build(a));
    await tester.pumpWidget(build(b));
    expect(a.hasObservers, isFalse);
    expect(b.hasObservers, isTrue);
    expect(find.text('2'), findsOneWidget);
  });

  testWidgets('removing the widget removes the listener', (tester) async {
    final a = Signal(1);
    await tester.pumpWidget(host([
      Observer<int>(signal: a, builder: (_, v, __) => Text('$v')),
    ]));
    expect(a.hasObservers, isTrue);
    await tester.pumpWidget(const SizedBox());
    expect(a.hasObservers, isFalse);
  });
}
