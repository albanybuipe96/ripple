import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripple/ripple.dart';

void main() {
  late List<FlutterErrorDetails> reported;
  late FlutterExceptionHandler? previous;

  setUp(() {
    reported = <FlutterErrorDetails>[];
    previous = FlutterError.onError;
    FlutterError.onError = reported.add;
  });

  tearDown(() => FlutterError.onError = previous);

  test('an effect that keeps changing its source is stopped', () {
    final list = SignalList<int>();
    final effect = Effect([list], () => list.add(1), label: 'grow');
    list.add(0);
    expect(reported, hasLength(1));
    expect(reported.single.library, 'ripple');
    expect('${reported.single.exception}', contains('grow'));

    // It is not left stuck in the queue: the next change runs it again.
    final length = list.length;
    list.add(0);
    expect(list.length, greaterThan(length + 1));
    expect(reported, hasLength(2));
    effect.dispose();
    list.dispose();
  });

  test('two effects that keep changing each other are stopped', () {
    final a = Signal(0);
    final b = Signal(0);
    final first = Effect([a], () => b.value++);
    final second = Effect([b], () => a.value++);
    Batch.run(() => a.value++);
    expect(reported, hasLength(1));
    first.dispose();
    second.dispose();
    a.dispose();
    b.dispose();
  });

  test('a listener that keeps changing its signal is stopped', () {
    final n = Signal(0);
    void grow() => n.value++;
    n.addListener(grow);
    Batch.run(() => n.value++);
    expect(reported, hasLength(1));

    n.removeListener(grow);
    var calls = 0;
    n.addListener(() => calls++);
    Batch.run(() => n.value++);
    expect(calls, 1);
    n.dispose();
  });

  test('an effect that settles is left alone', () {
    final n = Signal(0);
    final effect = Effect([n], () {
      if (n.value < 20) n.value++;
    });
    Batch.run(() => n.value = 1);
    expect(n.value, 20);
    expect(reported, isEmpty);
    effect.dispose();
    n.dispose();
  });

  test('effects skipped by a throwing onError run on the next change', () {
    final n = Signal(0);
    var calls = 0;
    final bad = Effect(
      [n],
      () => throw StateError('boom'),
      onError: (error, _) => throw error,
    );
    final good = Effect([n], () => calls++);
    expect(() => Batch.run(() => n.value++), throwsStateError);
    bad.dispose();
    Batch.run(() => n.value++);
    expect(calls, 1);
    good.dispose();
    n.dispose();
  });
}
