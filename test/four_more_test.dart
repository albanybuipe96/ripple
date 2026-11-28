import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripple/ripple.dart';

enum Mode { light, dark, system }

class Settings {
  Settings(this.size);

  factory Settings.fromJson(Object? json) =>
      Settings((json! as Map<String, Object?>)['size']! as int);

  final int size;

  Map<String, Object?> toJson() => {'size': size};
}

Future<void> wait([int ms = 40]) =>
    Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  group('Codecs', () {
    test('round trips', () {
      expect(Codecs.integer.decode(Codecs.integer.encode(42)), 42);
      expect(Codecs.number.decode(Codecs.number.encode(1.5)), 1.5);
      expect(Codecs.boolean.decode(Codecs.boolean.encode(true)), isTrue);
      expect(Codecs.boolean.decode(Codecs.boolean.encode(false)), isFalse);
      expect(Codecs.string.decode(Codecs.string.encode('a b')), 'a b');
    });

    test('boolean rejects other text', () {
      expect(() => Codecs.boolean.decode('yes'), throwsFormatException);
    });

    test('enumName saves the name', () {
      final codec = Codecs.enumName(Mode.values);
      expect(codec.encode(Mode.dark), 'dark');
      expect(codec.decode('system'), Mode.system);
      expect(() => codec.decode('blue'), throwsArgumentError);
    });

    test('json round trips an object', () {
      final codec = Codecs.json<Settings>(Settings.fromJson, (s) => s.toJson());
      final text = codec.encode(Settings(14));
      expect(codec.decode(text).size, 14);
    });

    test('PersistedSignal.withCodec loads and saves', () async {
      final store = MemoryStore({'mode': 'dark'});
      final mode = PersistedSignal<Mode>.withCodec(
        store: store,
        key: 'mode',
        initial: Mode.light,
        codec: Codecs.enumName(Mode.values),
        debounce: Duration.zero,
      );
      await mode.ready;
      expect(mode.value, Mode.dark);
      mode.value = Mode.system;
      await mode.flush();
      expect(store.snapshot['mode'], 'system');
      mode.dispose();
    });

    test('an unknown enum name keeps the initial value', () async {
      final errors = <Object>[];
      final mode = PersistedSignal<Mode>.withCodec(
        store: MemoryStore({'mode': 'blue'}),
        key: 'mode',
        initial: Mode.light,
        codec: Codecs.enumName(Mode.values),
        onError: (e, _) => errors.add(e),
      );
      await mode.ready;
      expect(mode.value, Mode.light);
      expect(errors, hasLength(1));
      mode.dispose();
    });
  });

  group('debounced', () {
    test('settles after the source has been quiet', () async {
      final query = Signal('');
      final settled = query.debounced(const Duration(milliseconds: 20));
      final seen = <String>[];
      settled.addListener(() => seen.add(settled.value));
      query.value = 'a';
      query.value = 'ab';
      query.value = 'abc';
      expect(settled.value, '');
      await wait(60);
      expect(seen, ['abc']);
      settled.dispose();
      query.dispose();
    });

    test('a change back to the old value does not notify', () async {
      final n = Signal(1);
      final d = n.debounced(const Duration(milliseconds: 10));
      var hits = 0;
      d.addListener(() => hits++);
      n.value = 2;
      n.value = 1;
      await wait(40);
      expect(hits, 0);
      d.dispose();
      n.dispose();
    });

    test('dispose stops it', () async {
      final n = Signal(0);
      final d = n.debounced(const Duration(milliseconds: 10));
      n.value = 1;
      d.dispose();
      await wait(40);
      expect(d.value, 0);
      expect(n.hasObservers, isFalse);
      n.dispose();
    });

    test('works with a plain ValueNotifier', () async {
      final n = ValueNotifier<int>(0);
      final d = n.debounced(const Duration(milliseconds: 10));
      n.value = 5;
      await wait(40);
      expect(d.value, 5);
      d.dispose();
      n.dispose();
    });
  });

  group('throttled', () {
    test('the first change is immediate, the rest are held', () async {
      final n = Signal(0);
      final t = n.throttled(const Duration(milliseconds: 40));
      final seen = <int>[];
      t.addListener(() => seen.add(t.value));
      n.value = 1;
      expect(seen, [1]);
      n.value = 2;
      n.value = 3;
      expect(seen, [1]);
      await wait(70);
      expect(seen, [1, 3]);
      t.dispose();
      n.dispose();
    });

    test('goes quiet again after a window with no changes', () async {
      final n = Signal(0);
      final t = n.throttled(const Duration(milliseconds: 20));
      n.value = 1;
      await wait(70);
      n.value = 2;
      expect(t.value, 2);
      t.dispose();
      n.dispose();
    });
  });

  group('TextSignal', () {
    test('starts with the initial text in both', () {
      final s = TextSignal('Ada');
      expect(s.value, 'Ada');
      expect(s.controller.text, 'Ada');
      s.dispose();
    });

    test('typing changes the value', () {
      final s = TextSignal();
      final seen = <String>[];
      s.addListener(() => seen.add(s.value));
      s.controller.text = 'hi';
      expect(seen, ['hi']);
      s.dispose();
    });

    test('setting the value changes the field, cursor at the end', () {
      final s = TextSignal('a');
      s.value = 'hello';
      expect(s.controller.text, 'hello');
      expect(s.controller.selection.baseOffset, 5);
      s.dispose();
    });

    test('moving the cursor does not notify', () {
      final s = TextSignal('hello');
      var hits = 0;
      s.addListener(() => hits++);
      s.controller.selection = const TextSelection.collapsed(offset: 2);
      expect(hits, 0);
      s.dispose();
    });

    test('no loop: one change, one notification', () {
      final s = TextSignal();
      var hits = 0;
      s.addListener(() => hits++);
      s.value = 'x';
      s.controller.text = 'xy';
      expect(hits, 2);
      s.dispose();
    });
  });

  group('Effect errors', () {
    test('onError receives the error', () {
      final n = Signal(0);
      final errors = <Object>[];
      final e = Effect(
        [n],
        () => throw StateError('boom'),
        onError: (error, _) => errors.add(error),
      );
      n.value = 1;
      expect(errors, hasLength(1));
      e.dispose();
    });

    test('one failing effect does not stop the others in a batch', () {
      final a = Signal(0);
      final b = Signal(0);
      final errors = <Object>[];
      var ran = 0;
      final bad = Effect(
        [a],
        () => throw StateError('boom'),
        onError: (error, _) => errors.add(error),
      );
      final good = Effect([b], () => ran++);
      Batch.run(() {
        a.value = 1;
        b.value = 1;
      });
      expect(errors, hasLength(1));
      expect(ran, 1);
      bad.dispose();
      good.dispose();
    });

    test('a failing effect still runs on the next change', () {
      final a = Signal(0);
      final b = Signal(0);
      var runs = 0;
      final bad = Effect(
        [a, b],
        () {
          runs++;
          throw StateError('boom');
        },
        onError: (_, __) {},
      );
      Batch.run(() {
        a.value = 1;
        b.value = 1;
      });
      a.value = 2;
      expect(runs, 2);
      bad.dispose();
    });

    test('without onError the error goes to FlutterError', () {
      final n = Signal(0);
      final reported = <FlutterErrorDetails>[];
      final previous = FlutterError.onError;
      FlutterError.onError = reported.add;
      final e = Effect([n], () => throw StateError('boom'));
      n.value = 1;
      FlutterError.onError = previous;
      expect(reported, hasLength(1));
      expect(reported.single.library, 'ripple');
      e.dispose();
    });
  });
}
