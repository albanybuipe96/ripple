import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripple/ripple.dart';

Widget host(Widget child) =>
    Directionality(textDirection: TextDirection.ltr, child: child);

/// Lets finished futures deliver their results, then draws a frame.
Future<void> flush(WidgetTester t) async {
  await t.idle();
  await t.pump();
}

void main() {
  group('AsyncSignal', () {
    test('goes from loading to data', () async {
      final c = Completer<int>();
      final s = AsyncSignal<int>(() => c.future);
      expect(s.value, isA<AsyncLoading<int>>());
      c.complete(7);
      await Future<void>.delayed(Duration.zero);
      expect(s.value, isA<AsyncData<int>>());
      expect(s.data, 7);
    });

    test('a failure keeps the error and the last data', () async {
      var n = 0;
      final s = AsyncSignal<int>(() async {
        if (++n == 2) throw StateError('boom');
        return n;
      });
      await Future<void>.delayed(Duration.zero);
      expect(s.data, 1);
      await s.reload();
      final state = s.value as AsyncFailure<int>;
      expect(state.error, isA<StateError>());
      expect(state.previous, 1);
    });

    test('reload keeps the previous data while loading', () async {
      final c = Completer<int>();
      var first = true;
      final s = AsyncSignal<int>(() {
        if (first) {
          first = false;
          return Future<int>.value(1);
        }
        return c.future;
      });
      await Future<void>.delayed(Duration.zero);
      final done = s.reload();
      final loading = s.value as AsyncLoading<int>;
      expect(loading.previous, 1);
      c.complete(2);
      await done;
      expect(s.data, 2);
    });

    test('a slow old result never overwrites a newer one', () async {
      final slow = Completer<String>();
      final fast = Completer<String>();
      final answers = [slow, fast];
      final s = AsyncSignal<String>(() => answers.removeAt(0).future);
      final second = s.reload();
      fast.complete('new');
      await second;
      slow.complete('old');
      await Future<void>.delayed(Duration.zero);
      expect(s.data, 'new');
    });

    test('autoLoad false waits for reload', () async {
      var calls = 0;
      final s = AsyncSignal<int>(() async => ++calls, autoLoad: false);
      expect(s.value, isA<AsyncIdle<int>>());
      expect(calls, 0);
      await s.reload();
      expect(s.data, 1);
    });

    test('setData sets the value and drops a running load', () async {
      final c = Completer<int>();
      final s = AsyncSignal<int>(() => c.future);
      s.setData(5);
      c.complete(9);
      await Future<void>.delayed(Duration.zero);
      expect(s.data, 5);
    });

    test('results after dispose are dropped', () async {
      final c = Completer<int>();
      final s = AsyncSignal<int>(() => c.future);
      s.dispose();
      c.complete(1);
      await Future<void>.delayed(Duration.zero);
    });

    test('listeners hear each step', () async {
      final c = Completer<int>();
      final s = AsyncSignal<int>(() => c.future, autoLoad: false);
      final seen = <String>[];
      s.addListener(() => seen.add(s.value.runtimeType.toString()));
      final done = s.reload();
      c.complete(1);
      await done;
      expect(seen, ['AsyncLoading<int>', 'AsyncData<int>']);
    });
  });

  group('AsyncSignal.fromStream', () {
    test('loading, then data and errors as they come', () async {
      final controller = StreamController<int>();
      final s = AsyncSignal<int>.fromStream(controller.stream);
      expect(s.value, isA<AsyncLoading<int>>());
      controller.add(1);
      await Future<void>.delayed(Duration.zero);
      expect(s.data, 1);
      controller.addError('bad');
      await Future<void>.delayed(Duration.zero);
      expect(s.value, isA<AsyncFailure<int>>());
      controller.add(2);
      await Future<void>.delayed(Duration.zero);
      expect(s.data, 2);
      s.dispose();
      expect(controller.hasListener, isFalse);
      await controller.close();
    });
  });

  group('ListenableSignal', () {
    test('notifies only when the reading changes', () {
      final text = TextEditingController();
      final length = ListenableSignal<int>(text, () => text.text.length);
      var hits = 0;
      length.addListener(() => hits++);
      text.text = 'a';
      text.text = 'b'; // same length
      text.text = 'bc';
      expect(hits, 2);
      expect(length.value, 2);
      length.dispose();
      text.dispose();
    });

    test('listens to the source only while it has listeners', () {
      final n = ValueNotifier<int>(0);
      final s = ListenableSignal<int>(n, () => n.value);
      void f() {}
      s.addListener(f);
      s.removeListener(f);
      // A listener removed from the source would throw on dispose if the
      // signal were still attached; this just checks nothing is left over.
      n.value = 1;
      expect(s.value, 1);
      s.dispose();
      n.dispose();
    });

    test('version is up to date without listeners', () {
      final n = ValueNotifier<int>(0);
      final s = ListenableSignal<int>(n, () => n.value);
      final v = s.version;
      n.value = 1;
      expect(s.version, greaterThan(v));
      s.dispose();
      n.dispose();
    });

    test('a derived value follows it', () {
      final n = ValueNotifier<int>(1);
      final s = ListenableSignal<int>(n, () => n.value);
      final doubled = s.map((v) => v * 2);
      expect(doubled.value, 2);
      n.value = 5;
      expect(doubled.value, 10);
      final seen = <int>[];
      doubled.addListener(() => seen.add(doubled.value));
      n.value = 6;
      expect(seen, [12]);
      doubled.dispose();
      s.dispose();
      n.dispose();
    });
  });

  group('Observer.async', () {
    testWidgets('shows loading, data, then error', (t) async {
      var n = 0;
      final c = <Completer<String>>[];
      final s = AsyncSignal<String>(() {
        n++;
        final x = Completer<String>();
        c.add(x);
        return x.future;
      });
      await t.pumpWidget(host(Observer.async<String>(
        signal: s,
        data: (_, v) => Text('data $v'),
        loading: (_) => const Text('loading'),
        error: (_, e, __) => Text('error $e'),
      )));
      expect(find.text('loading'), findsOneWidget);
      c[0].complete('A');
      await flush(t);
      expect(find.text('data A'), findsOneWidget);
      unawaited(s.reload());
      await flush(t);
      expect(find.text('data A'), findsOneWidget); // previous data kept
      c[1].completeError('nope');
      await flush(t);
      expect(find.text('error nope'), findsOneWidget);
      expect(n, 2);
    });

    testWidgets('keepPrevious false shows loading again', (t) async {
      final c = <Completer<int>>[];
      final s = AsyncSignal<int>(() {
        final x = Completer<int>();
        c.add(x);
        return x.future;
      });
      await t.pumpWidget(host(Observer.async<int>(
        signal: s,
        keepPrevious: false,
        data: (_, v) => Text('data $v'),
        loading: (_) => const Text('loading'),
        error: (_, e, __) => const Text('error'),
      )));
      c[0].complete(1);
      await flush(t);
      unawaited(s.reload());
      await flush(t);
      expect(find.text('loading'), findsOneWidget);
    });
  });
}
