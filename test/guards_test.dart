import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripple/ripple.dart';

/// Runs [body] and returns the messages ripple reported as Flutter errors.
List<String> reported(void Function() body) {
  final messages = <String>[];
  final previous = FlutterError.onError;
  FlutterError.onError = (details) => messages.add('${details.exception}');
  try {
    body();
  } finally {
    FlutterError.onError = previous;
  }
  return messages;
}

void main() {
  group('guards', () {
    test('a Computed reading a signal not in its sources is reported once',
        () {
      final a = Signal(1, label: 'a');
      final b = Signal(2, label: 'b');
      final sum = Computed<int>([a], () => a.value + b.value, label: 'sum');
      final messages = reported(() {
        expect(sum.value, 3);
        a.value = 5;
        expect(sum.value, 7);
      });
      expect(messages, hasLength(1));
      expect(messages.single, contains('sum'));
      expect(messages.single, contains('b'));
      expect(messages.single, contains('not in its sources'));
    });

    test('a Computed with all its sources declared is quiet', () {
      final a = Signal(1);
      final b = Signal(2);
      final sum = Computed<int>([a, b], () => a.value + b.value);
      final doubled = Computed<int>([sum], () => sum.value * 2);
      final messages = reported(() {
        expect(doubled.value, 6);
        a.value = 2;
        expect(doubled.value, 8);
      });
      expect(messages, isEmpty);
    });

    test('derived helpers are quiet', () {
      final a = Signal(1);
      final b = Signal(2);
      final messages = reported(() {
        expect(a.select((n) => n + 1).value, 2);
        expect(a.map((n) => n * 3).value, 3);
        expect(combine2<int, int, int>(a, b, (x, y) => x + y).value, 3);
      });
      expect(messages, isEmpty);
    });

    test('changing a signal inside a Computed is reported', () {
      final a = Signal(1);
      final other = Signal(0, label: 'other');
      final c = Computed<int>([a], () {
        other.value = a.value;
        return a.value;
      });
      final messages = reported(() => c.value);
      expect(messages, hasLength(1));
      expect(messages.single, contains('other'));
      expect(messages.single, contains('while a Computed was computing'));
    });

    test('an Effect with no sources is rejected', () {
      expect(() => Effect(const <Listenable>[], () {}), throwsAssertionError);
    });
  });
}
