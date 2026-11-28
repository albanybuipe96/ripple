import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripple/ripple.dart';

const ms100 = Duration(milliseconds: 100);

void main() {
  group('AnimatedSignal', () {
    testWidgets('starts at the target and glides to a new one', (t) async {
      final target = Signal(0.0);
      final shown = target.animated(const Duration(milliseconds: 200));
      expect(shown.value, 0.0);
      expect(shown.isAnimating, isFalse);

      target.value = 10;
      await t.pump(); // the first frame starts the clock
      await t.pump(ms100);
      expect(shown.value, closeTo(5, 0.01));
      expect(shown.isAnimating, isTrue);
      await t.pump(ms100);
      expect(shown.value, 10.0);
      await t.pump(ms100);
      expect(shown.isAnimating, isFalse);
      shown.dispose();
      target.dispose();
    });

    testWidgets('a new target in mid-flight glides from where it is',
        (t) async {
      final target = Signal(0.0);
      final shown = target.animated(const Duration(milliseconds: 200));
      target.value = 10;
      await t.pump();
      await t.pump(ms100);
      final midway = shown.value;
      expect(midway, closeTo(5, 0.01));
      target.value = 0;
      await t.pump();
      await t.pump(const Duration(milliseconds: 200));
      expect(shown.value, 0.0);
      shown.dispose();
      target.dispose();
    });

    testWidgets('notifies while moving', (t) async {
      final target = Signal(0.0);
      final shown = target.animated(const Duration(milliseconds: 100));
      var calls = 0;
      shown.addListener(() => calls++);
      target.value = 1;
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
      await t.pump(const Duration(milliseconds: 50));
      expect(calls, greaterThanOrEqualTo(2));
      shown.dispose();
      target.dispose();
    });

    testWidgets('blends colours and ints; zero duration jumps', (t) async {
      final color = Signal(const Color(0xFF000000));
      final c = color.animated(ms100);
      color.value = const Color(0xFFFFFFFF);
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(c.value, const Color(0xFFFFFFFF));
      c.dispose();

      final n = Signal(0);
      final jump = n.animated(Duration.zero);
      n.value = 7;
      expect(jump.value, 7);
      jump.dispose();
    });

    test('a type it cannot blend is rejected at once', () {
      final target = Signal('a');
      expect(
        () => AnimatedSignal<String>(target, duration: ms100),
        throwsArgumentError,
      );
      final ok = AnimatedSignal<String>(
        target,
        duration: ms100,
        lerp: (a, b, t) => t < 0.5 ? a : b,
      );
      ok.dispose();
    });

    testWidgets('dispose stops listening to the target', (t) async {
      final target = Signal(0.0);
      final shown = target.animated(ms100);
      shown.dispose();
      expect(target.hasObservers, isFalse);
      target.value = 1; // no error
      target.dispose();
    });
  });

  group('AnimationSignal', () {
    testWidgets('forward runs from 0 to 1 and completes', (t) async {
      final a = AnimationSignal(duration: const Duration(milliseconds: 200));
      expect(a.value, 0.0);
      final done = a.forward();
      await t.pump();
      await t.pump(ms100);
      expect(a.value, closeTo(0.5, 0.01));
      await t.pump(const Duration(milliseconds: 200));
      await done;
      expect(a.value, 1.0);
      a.dispose();
    });

    testWidgets('status follows the run', (t) async {
      final a = AnimationSignal(duration: ms100);
      final status = a.status;
      expect(status.value, AnimationStatus.dismissed);
      unawaited(a.forward());
      await t.pump();
      expect(status.value, AnimationStatus.forward);
      await t.pump(const Duration(milliseconds: 200));
      expect(status.value, AnimationStatus.completed);
      a.dispose();
    });

    testWidgets('repeat, stop, reset and jumpTo', (t) async {
      final a = AnimationSignal(duration: ms100);
      unawaited(a.repeat(reverse: true));
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
      expect(a.isAnimating, isTrue);
      a.stop();
      expect(a.isAnimating, isFalse);
      a.jumpTo(0.75);
      expect(a.value, 0.75);
      a.reset();
      expect(a.value, 0.0);
      a.dispose();
    });

    testWidgets('curve applies to the value', (t) async {
      final a = AnimationSignal(duration: ms100, curve: Curves.easeIn);
      a.jumpTo(0.5);
      expect(a.value, lessThan(0.5));
      a.dispose();
    });

    testWidgets('an Observer follows it', (t) async {
      final a = AnimationSignal(duration: ms100);
      await t.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: Observer<double>(
          signal: a,
          builder: (_, v, __) => Text(v.toStringAsFixed(1)),
        ),
      ));
      expect(find.text('0.0'), findsOneWidget);
      a.jumpTo(1);
      await t.pump();
      expect(find.text('1.0'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      a.dispose();
    });
  });
}
