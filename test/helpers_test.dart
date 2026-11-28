import 'package:flutter_test/flutter_test.dart';
import 'package:ripple/ripple.dart';

enum Colour { yellow, green, pink }

void main() {
  group('setClamped', () {
    test('limits a double to the range', () {
      final zoom = Signal(1.0);
      zoom.setClamped(5.0, 0.5, 3.0);
      expect(zoom.value, 3.0);
      zoom.setClamped(0.1, 0.5, 3.0);
      expect(zoom.value, 0.5);
      zoom.setClamped(2.0, 0.5, 3.0);
      expect(zoom.value, 2.0);
    });

    test('works for an int', () {
      final n = Signal(0);
      n.setClamped(15, 0, 10);
      expect(n.value, 10);
      n.setClamped(-5, 0, 10);
      expect(n.value, 0);
    });

    test('an in-range value that is the same does not notify', () {
      final n = Signal(5);
      var hits = 0;
      n.addListener(() => hits++);
      n.setClamped(5, 0, 10);
      expect(hits, 0);
    });

    test('throws when min is above max', () {
      expect(() => Signal(1).setClamped(1, 5, 2), throwsArgumentError);
    });
  });

  group('cycle', () {
    test('moves through the values and wraps', () {
      final c = Signal(Colour.yellow);
      c.cycle(Colour.values);
      expect(c.value, Colour.green);
      c.cycle(Colour.values);
      expect(c.value, Colour.pink);
      c.cycle(Colour.values);
      expect(c.value, Colour.yellow);
    });

    test('goes to the first when the value is not in the list', () {
      final s = Signal('x');
      s.cycle(['a', 'b']);
      expect(s.value, 'a');
    });

    test('a one-item list stays put and does not notify', () {
      final s = Signal(1);
      var hits = 0;
      s.addListener(() => hits++);
      s.cycle([1]);
      expect(hits, 0);
    });

    test('throws for an empty list', () {
      expect(() => Signal(1).cycle(<int>[]), throwsArgumentError);
    });
  });

  group('not', () {
    test('follows the opposite of the source', () {
      final loading = Signal(true);
      final enabled = loading.not();
      expect(enabled.value, isFalse);
      loading.value = false;
      expect(enabled.value, isTrue);
    });

    test('notifies when the source flips', () {
      final on = Signal(false);
      final off = on.not();
      final seen = <bool>[];
      off.addListener(() => seen.add(off.value));
      on.toggle();
      on.toggle();
      expect(seen, [false, true]);
      off.dispose();
    });
  });
}
