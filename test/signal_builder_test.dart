import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripple/ripple.dart';

Widget host(Widget child) =>
    Directionality(textDirection: TextDirection.ltr, child: child);

void main() {
  group('SignalBuilder', () {
    testWidgets('shows an outside signal and follows changes', (t) async {
      final count = Signal(1);
      await t.pumpWidget(host(SignalBuilder<int>(
        signal: count,
        builder: (_, s, __) => Text('${s.value}'),
      )));
      expect(find.text('1'), findsOneWidget);
      count.value = 2;
      await t.pump();
      expect(find.text('2'), findsOneWidget);
    });

    testWidgets('the builder can change the signal', (t) async {
      final count = Signal(0);
      late Signal<int> seen;
      await t.pumpWidget(host(SignalBuilder<int>(
        signal: count,
        builder: (_, s, __) {
          seen = s;
          return Text('${s.value}');
        },
      )));
      seen.update((n) => n + 5);
      await t.pump();
      expect(find.text('5'), findsOneWidget);
      expect(count.value, 5);
    });

    testWidgets('does not dispose the signal and stops listening',
        (t) async {
      final count = Signal(0);
      await t.pumpWidget(host(SignalBuilder<int>(
        signal: count,
        builder: (_, s, __) => Text('${s.value}'),
      )));
      expect(count.hasObservers, isTrue);
      await t.pumpWidget(host(const SizedBox()));
      expect(count.hasObservers, isFalse);
      count.value = 1; // still usable
      expect(count.value, 1);
    });

    testWidgets('switching signals moves the listener', (t) async {
      final a = Signal('a');
      final b = Signal('b');
      Widget build(Signal<String> s) => host(SignalBuilder<String>(
            signal: s,
            builder: (_, s, __) => Text(s.value),
          ));
      await t.pumpWidget(build(a));
      await t.pumpWidget(build(b));
      expect(find.text('b'), findsOneWidget);
      expect(a.hasObservers, isFalse);
      b.value = 'c';
      await t.pump();
      expect(find.text('c'), findsOneWidget);
    });

    testWidgets('child is passed through and built once', (t) async {
      final count = Signal(0);
      var childBuilds = 0;
      await t.pumpWidget(host(SignalBuilder<int>(
        signal: count,
        child: Builder(builder: (_) {
          childBuilds++;
          return const Text('static');
        }),
        builder: (_, s, child) => Column(
          children: [Text('${s.value}'), child!],
        ),
      )));
      count.value = 1;
      await t.pump();
      expect(childBuilds, 1);
      expect(find.text('static'), findsOneWidget);
    });
  });
}
