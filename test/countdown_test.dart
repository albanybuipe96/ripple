import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripple/ripple.dart';

void main() {
  test('counts down and calls onDone once', () {
    fakeAsync((async) {
      var done = 0;
      final c = CountdownSignal(onDone: () => done++);
      final seen = <int>[];
      c.addListener(() => seen.add(c.value));
      c.start(3);
      expect(c.value, 3);
      expect(c.isRunning, isTrue);
      async.elapse(const Duration(seconds: 5));
      expect(seen, [3, 2, 1, 0]);
      expect(done, 1);
      expect(c.isRunning, isFalse);
      c.dispose();
    });
  });

  test('pause keeps the remainder and resume carries on', () {
    fakeAsync((async) {
      final c = CountdownSignal();
      c.start(5);
      async.elapse(const Duration(seconds: 2));
      c.pause();
      expect(c.value, 3);
      expect(c.isPaused, isTrue);
      async.elapse(const Duration(seconds: 10));
      expect(c.value, 3);
      c.resume();
      async.elapse(const Duration(seconds: 3));
      expect(c.value, 0);
      c.dispose();
    });
  });

  test('reset stops without onDone; start restarts', () {
    fakeAsync((async) {
      var done = 0;
      final c = CountdownSignal(onDone: () => done++);
      c.start(5);
      c.reset();
      expect(c.value, 0);
      expect(done, 0);
      c.start(2);
      async.elapse(const Duration(seconds: 1));
      c.start(4);
      expect(c.value, 4);
      async.elapse(const Duration(seconds: 4));
      expect(done, 1);
      c.dispose();
    });
  });

  test('start at zero finishes at once; dispose cancels the timer', () {
    fakeAsync((async) {
      var done = 0;
      final c = CountdownSignal(onDone: () => done++);
      c.start(0);
      expect(done, 1);
      c.start(3);
      c.dispose();
      expect(async.pendingTimers, isEmpty);
    });
  });
}
