import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ripple/ripple.dart';

PersistedSignal<int> make(
  Store store, {
  int initial = 0,
  Duration debounce = const Duration(milliseconds: 10),
  void Function(Object, StackTrace)? onError,
}) =>
    PersistedSignal<int>(
      store: store,
      key: 'n',
      initial: initial,
      encode: (v) => '$v',
      decode: int.parse,
      debounce: debounce,
      onError: onError,
    );

Future<void> wait([int ms = 40]) =>
    Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  group('PersistedSignal', () {
    test('loads the stored value', () async {
      final store = MemoryStore({'n': '42'});
      final s = make(store);
      expect(s.value, 0);
      await s.ready;
      expect(s.value, 42);
      expect(store.writes, 0); // loading is not a change
      s.dispose();
    });

    test('keeps its initial value when nothing is stored', () async {
      final s = make(MemoryStore(), initial: 7);
      await s.ready;
      expect(s.value, 7);
      s.dispose();
    });

    test('a value set before the read finishes wins', () async {
      final store = MemoryStore({'n': '42'});
      final s = make(store);
      s.value = 5;
      await s.ready;
      expect(s.value, 5);
      await wait();
      expect(store.snapshot['n'], '5');
      s.dispose();
    });

    test('a burst of changes is saved once, with the last value', () async {
      final store = MemoryStore();
      final s = make(store);
      await s.ready;
      s.value = 1;
      s.value = 2;
      s.value = 3;
      expect(store.writes, 0);
      await wait();
      expect(store.writes, 1);
      expect(store.snapshot['n'], '3');
      s.dispose();
    });

    test('Batch counts as one change', () async {
      final store = MemoryStore();
      final s = make(store, debounce: Duration.zero);
      await s.ready;
      Batch.run(() {
        s.value = 1;
        s.value = 2;
      });
      await s.flush();
      expect(store.writes, 1);
      expect(store.snapshot['n'], '2');
      s.dispose();
    });

    test('zero debounce saves at once', () async {
      final store = MemoryStore();
      final s = make(store, debounce: Duration.zero);
      await s.ready;
      s.value = 1;
      await s.flush();
      expect(store.snapshot['n'], '1');
      s.dispose();
    });

    test('an equal value is not saved', () async {
      final store = MemoryStore();
      final s = make(store);
      await s.ready;
      s.value = 0;
      await wait();
      expect(store.writes, 0);
      s.dispose();
    });

    test('flush saves now', () async {
      final store = MemoryStore();
      final s = make(store, debounce: const Duration(seconds: 10));
      await s.ready;
      s.value = 9;
      await s.flush();
      expect(store.snapshot['n'], '9');
      s.dispose();
    });

    test('dispose saves what is pending', () async {
      final store = MemoryStore();
      final s = make(store, debounce: const Duration(seconds: 10));
      await s.ready;
      s.value = 4;
      s.dispose();
      await wait();
      expect(store.snapshot['n'], '4');
    });

    test('unreadable stored text is ignored and reported', () async {
      final errors = <Object>[];
      final s = make(
        MemoryStore({'n': 'not a number'}),
        initial: 3,
        onError: (e, _) => errors.add(e),
      );
      await s.ready;
      expect(s.value, 3);
      expect(errors, hasLength(1));
      s.dispose();
    });

    test('follows changes made elsewhere, without saving them back', () async {
      final store = MemoryStore();
      final s = make(store);
      await s.ready;
      store.changeExternally('n', '11');
      expect(s.value, 11);
      await wait();
      expect(store.writes, 0);
      s.dispose();
    });

    test('its own save does not come back as a change', () async {
      final store = MemoryStore();
      final s = make(store, debounce: Duration.zero);
      await s.ready;
      var hits = 0;
      s.addListener(() => hits++);
      s.value = 1;
      await s.flush();
      expect(hits, 1);
      s.dispose();
    });

    test('a failing write is reported, not thrown', () async {
      final errors = <Object>[];
      final s = make(
        _FailingStore(),
        debounce: Duration.zero,
        onError: (e, _) => errors.add(e),
      );
      await s.ready;
      s.value = 1;
      await s.flush();
      expect(errors, hasLength(1));
      s.dispose();
    });
  });
}

class _FailingStore extends Store {
  @override
  Future<String?> read(String key) async => null;

  @override
  Future<void> write(String key, String value) async =>
      throw StateError('disk full');

  @override
  Future<void> delete(String key) async {}
}
