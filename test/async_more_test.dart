import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripple/ripple.dart';

Future<void> wait([int ms = 40]) =>
    Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  group('AsyncSignal.watching', () {
    test('loads now and again when a source changes', () async {
      final query = Signal('a');
      final asked = <String>[];
      final results = AsyncSignal<String>.watching([query], () async {
        asked.add(query.value);
        return 'result ${query.value}';
      });
      await wait(1);
      expect(results.data, 'result a');
      query.value = 'b';
      await wait(1);
      expect(results.data, 'result b');
      expect(asked, ['a', 'b']);
      results.dispose();
      query.dispose();
    });

    test('autoLoad false waits for the first change', () async {
      final n = Signal(0);
      var calls = 0;
      final s = AsyncSignal<int>.watching(
        [n],
        () async => ++calls,
        autoLoad: false,
      );
      expect(s.value, isA<AsyncIdle<int>>());
      n.value = 1;
      await wait(1);
      expect(calls, 1);
      s.dispose();
      n.dispose();
    });

    test('debounce loads once after the changes stop', () async {
      final query = Signal('');
      var calls = 0;
      final s = AsyncSignal<String>.watching(
        [query],
        () async {
          calls++;
          return query.value;
        },
        debounce: const Duration(milliseconds: 20),
        autoLoad: false,
      );
      query.value = 'a';
      query.value = 'ab';
      query.value = 'abc';
      expect(calls, 0);
      await wait(60);
      expect(calls, 1);
      expect(s.data, 'abc');
      s.dispose();
      query.dispose();
    });

    test('sources changed in a batch cause one load', () async {
      final a = Signal(0);
      final b = Signal(0);
      var calls = 0;
      final s = AsyncSignal<int>.watching(
        [a, b],
        () async => ++calls,
        autoLoad: false,
      );
      Batch.run(() {
        a.value = 1;
        b.value = 1;
      });
      await wait(1);
      expect(calls, 1);
      s.dispose();
    });

    test('an older slow answer does not overwrite a newer one', () async {
      final id = Signal(1);
      final slow = Completer<String>();
      final s = AsyncSignal<String>.watching([id], () {
        if (id.value == 1) return slow.future;
        return Future<String>.value('two');
      });
      id.value = 2;
      await wait(1);
      slow.complete('one');
      await wait(1);
      expect(s.data, 'two');
      s.dispose();
      id.dispose();
    });

    test('dispose stops listening and cancels a waiting load', () async {
      final n = Signal(0);
      var calls = 0;
      final s = AsyncSignal<int>.watching(
        [n],
        () async => ++calls,
        debounce: const Duration(milliseconds: 20),
        autoLoad: false,
      );
      n.value = 1;
      s.dispose();
      await wait(50);
      expect(calls, 0);
      expect(n.hasObservers, isFalse);
      n.dispose();
    });
  });

  group('AsyncAction', () {
    test('is idle until run, then loading, then data', () async {
      final c = Completer<int>();
      final action = AsyncAction<int>(() => c.future);
      expect(action.value, isA<AsyncIdle<int>>());
      expect(action.isRunning, isFalse);
      final done = action.run();
      expect(action.isRunning, isTrue);
      c.complete(3);
      final state = await done;
      expect(state, isA<AsyncData<int>>());
      expect(action.isRunning, isFalse);
      expect(action.data, 3);
    });

    test('a second run while running does not run the body again', () async {
      var calls = 0;
      final c = Completer<int>();
      final action = AsyncAction<int>(() {
        calls++;
        return c.future;
      });
      final first = action.run();
      final second = action.run();
      expect(identical(first, second), isTrue);
      c.complete(1);
      await first;
      expect(calls, 1);
    });

    test('can run again after it finished', () async {
      var calls = 0;
      final action = AsyncAction<int>(() async => ++calls);
      await action.run();
      await action.run();
      expect(calls, 2);
      expect(action.data, 2);
    });

    test('a failure is kept in the state, not thrown', () async {
      final action = AsyncAction<int>(() async => throw StateError('no'));
      final state = await action.run();
      expect(state, isA<AsyncFailure<int>>());
      expect(action.value.hasError, isTrue);
    });

    test('a failed run can be retried', () async {
      var calls = 0;
      final action = AsyncAction<int>(() async {
        if (++calls == 1) throw StateError('first');
        return calls;
      });
      await action.run();
      final state = await action.run();
      expect(state, isA<AsyncData<int>>());
    });

    test('reset goes back to idle', () async {
      final action = AsyncAction<int>(() async => 1);
      await action.run();
      action.reset();
      expect(action.value, isA<AsyncIdle<int>>());
    });

    test('listeners hear running and finished', () async {
      final action = AsyncAction<int>(() async => 1);
      final seen = <bool>[];
      action.addListener(() => seen.add(action.isRunning));
      await action.run();
      expect(seen, [true, false]);
    });

    testWidgets('Observer.async shows its states', (t) async {
      final c = Completer<String>();
      final action = AsyncAction<String>(() => c.future);
      await t.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: Observer.async<String>(
          signal: action,
          idle: (_) => const Text('Save'),
          loading: (_) => const Text('Saving'),
          data: (_, v) => Text('Saved $v'),
          error: (_, e, __) => const Text('Failed'),
        ),
      ));
      expect(find.text('Save'), findsOneWidget);
      unawaited(action.run());
      await t.pump();
      expect(find.text('Saving'), findsOneWidget);
      c.complete('ok');
      await t.idle();
      await t.pump();
      expect(find.text('Saved ok'), findsOneWidget);
    });
  });
}
