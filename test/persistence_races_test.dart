import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripple/ripple.dart';

PersistedSignal<int> make(
  Store store, {
  String Function(int)? encode,
  void Function(Object, StackTrace)? onError,
}) =>
    PersistedSignal<int>(
      store: store,
      key: 'n',
      initial: 0,
      encode: encode ?? (v) => '$v',
      decode: int.parse,
      debounce: const Duration(hours: 1),
      onError: onError,
    );

void main() {
  test('flush inside a batch saves the current revision once', () async {
    final store = MemoryStore();
    final signal = make(store);
    await signal.ready;
    late Future<void> saved;
    Batch.run(() {
      signal.value = 5;
      saved = signal.flush();
    });
    await saved;
    await signal.flush();
    expect(store.snapshot['n'], '5');
    expect(store.writes, 1);
    signal.dispose();
  });

  test(
    'dispose inside a batch saves before the notification is discarded',
    () async {
      final store = MemoryStore();
      final signal = make(store);
      await signal.ready;
      Batch.run(() {
        signal.value = 5;
        signal.dispose();
      });
      await signal.flush();
      expect(store.snapshot['n'], '5');
    },
  );

  test('queued write echoes do not overwrite a newer debounced edit', () async {
    final store = MemoryStore();
    final signal = make(store);
    await signal.ready;
    signal.value = 1;
    final first = signal.flush();
    signal.value = 2;
    final second = signal.flush();
    signal.value = 3;
    await Future.wait([first, second]);
    expect(signal.value, 3);
    await signal.flush();
    expect(store.snapshot['n'], '3');
    signal.dispose();
  });

  test('local edits made by a load listener are persisted', () async {
    final store = MemoryStore({'n': '1'});
    final signal = make(store);
    signal.addListener(() {
      if (signal.value == 1) signal.value = 2;
    });
    await signal.ready;
    expect(signal.value, 2);
    await signal.flush();
    expect(store.snapshot['n'], '2');
    signal.dispose();
  });

  test('local pending edits win over external changes', () async {
    final store = MemoryStore();
    final signal = make(store);
    await signal.ready;
    signal.value = 2;
    store.changeExternally('n', '1');
    expect(signal.value, 2);
    await signal.flush();
    expect(store.snapshot['n'], '2');
    store.changeExternally('n', '3');
    expect(signal.value, 3);
    signal.dispose();
  });

  test('encoding failures are reported and can be retried', () async {
    final store = MemoryStore();
    var fail = true;
    final errors = <Object>[];
    final signal = make(
      store,
      encode: (v) {
        if (fail) throw StateError('encode failed');
        return '$v';
      },
      onError: (e, _) => errors.add(e),
    );
    await signal.ready;
    signal.value = 4;
    await signal.flush();
    expect(errors, hasLength(1));
    fail = false;
    await signal.flush();
    expect(store.snapshot['n'], '4');
    signal.dispose();
  });

  test(
    'write failures leave the latest revision available for retry',
    () async {
      final store = RetryStore();
      final errors = <Object>[];
      final signal = make(store, onError: (e, _) => errors.add(e));
      await signal.ready;
      signal.value = 4;
      await signal.flush();
      expect(errors, hasLength(1));
      store.fail = false;
      await signal.flush();
      expect(store.snapshot['n'], '4');
      signal.dispose();
    },
  );

  test('an onError that throws does not stop later saves', () async {
    final reported = <FlutterErrorDetails>[];
    final previous = FlutterError.onError;
    FlutterError.onError = reported.add;
    addTearDown(() => FlutterError.onError = previous);

    final store = RetryStore();
    final signal = make(
      store,
      onError: (_, __) => throw StateError('handler failed'),
    );
    await signal.ready;
    signal.value = 4;
    await signal.flush();
    expect(reported, hasLength(1));
    expect(reported.single.library, 'ripple');

    store.fail = false;
    signal.value = 5;
    await signal.flush();
    expect(store.snapshot['n'], '5');
    store.changeExternally('n', '6');
    expect(signal.value, 6);
    signal.dispose();
  });
}

class RetryStore extends MemoryStore {
  bool fail = true;

  @override
  Future<void> write(String key, String value) async {
    if (fail) throw StateError('write failed');
    await super.write(key, value);
  }
}
