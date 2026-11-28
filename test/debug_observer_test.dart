import 'package:flutter_test/flutter_test.dart';
import 'package:ripple/ripple.dart';

void main() {
  late List<String> lines;

  setUp(() {
    lines = <String>[];
    Ripple.observer = ConsoleObserver(log: lines.add);
  });

  tearDown(() => Ripple.observer = null);

  test('changes are logged with label, old and new value', () {
    final count = Signal(0, label: 'count');
    count.value = 1;
    count.value = 1; // equal: not a change
    expect(lines, ['ripple count: 0 -> 1']);
  });

  test('unlabeled signals get a type and an id', () {
    Signal(0).value = 1;
    expect(lines.single, startsWith('ripple Signal<int>#'));
  });

  test('batches and effects are reported', () {
    final a = Signal(0, label: 'a');
    final b = Signal(0, label: 'b');
    final e = Effect([a, b], () {}, label: 'saver');
    lines.clear();
    Batch.run(() {
      a.value = 1;
      b.value = 1;
    });
    expect(lines.where((l) => l.startsWith('ripple a:')), hasLength(1));
    expect(lines.any((l) => l.startsWith('ripple saver ran in')), isTrue);
    expect(lines.last, 'ripple batch: 2 signals, 1 effects');
    e.dispose();
  });

  test('computed recomputes are reported with changed or same', () {
    final n = Signal(1);
    final parity = Computed<bool>([n], () => n.value.isOdd, label: 'odd');
    expect(parity.value, isTrue);
    lines.clear();
    n.value = 3;
    expect(parity.value, isTrue);
    expect(lines.last, 'ripple odd recomputed (same)');
    n.value = 4;
    expect(parity.value, isFalse);
    expect(lines.last, 'ripple odd recomputed (changed)');
  });

  test('effect errors are reported and still handled', () {
    final a = Signal(0);
    final e = Effect(
      [a],
      () => throw StateError('boom'),
      label: 'bad',
      onError: (_, __) {},
    );
    a.value = 1;
    expect(lines.any((l) => l.startsWith('ripple bad threw')), isTrue);
    e.dispose();
  });

  test('async transitions are reported', () async {
    final s = AsyncSignal<int>(() async => 7, label: 'load');
    await Future<void>.delayed(Duration.zero);
    expect(
      lines,
      containsAllInOrder(['ripple load: loading', 'ripple load: data(7)']),
    );
    s.dispose();
  });

  colorTests();

  test('with no observer nothing is logged', () {
    Ripple.observer = null;
    Signal(0).value = 1;
    expect(lines, isEmpty);
  });
}

void colorTests() {
  test('ColorObserver prefixes a marker and is plain by default', () {
    final lines = <String>[];
    Ripple.observer = ColorObserver(log: lines.add);
    Signal(0, label: 'n').value = 1;
    Ripple.observer = null;
    expect(lines.single, '🟢 n 0 -> 1');
  });

  test('ColorObserver with ansi wraps parts in colour codes', () {
    final lines = <String>[];
    Ripple.observer = ColorObserver(log: lines.add, ansi: true);
    Signal(0, label: 'n').value = 1;
    Ripple.observer = null;
    expect(lines.single, contains('\x1B[36mn\x1B[0m'));
    expect(lines.single, contains('\x1B[32m1\x1B[0m'));
  });
}
