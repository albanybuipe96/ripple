import 'package:flutter_test/flutter_test.dart';
import 'package:ripple/ripple.dart';

void main() {
  group('HistorySignal', () {
    test('undo and redo walk through values', () {
      final s = HistorySignal<int>(0);
      s.value = 1;
      s.value = 2;
      expect(s.undo(), isTrue);
      expect(s.value, 1);
      expect(s.undo(), isTrue);
      expect(s.value, 0);
      expect(s.undo(), isFalse);
      expect(s.redo(), isTrue);
      expect(s.value, 1);
      expect(s.redoDepth, 1);
    });

    test('a new change drops redo', () {
      final s = HistorySignal<int>(0);
      s.value = 1;
      s.undo();
      s.value = 5;
      expect(s.redo(), isFalse);
      expect(s.undoDepth, 1);
    });

    test('equal values are not recorded', () {
      final s = HistorySignal<int>(0);
      s.value = 0;
      expect(s.undoDepth, 0);
    });

    test('maxLength drops the oldest', () {
      final s = HistorySignal<int>(0, maxLength: 2);
      for (var i = 1; i <= 5; i++) {
        s.value = i;
      }
      expect(s.undoDepth, 2);
      s.undo();
      s.undo();
      expect(s.value, 3);
      expect(s.undo(), isFalse);
    });

    test('group is one step and one notification', () {
      final s = HistorySignal<int>(0);
      var calls = 0;
      s.addListener(() => calls++);
      s.group(() {
        s.value = 1;
        s.value = 2;
        s.value = 3;
      });
      expect(calls, 1);
      expect(s.undoDepth, 1);
      s.undo();
      expect(s.value, 0);
    });

    test('coalesce merges quick changes; commit splits them', () {
      final s = HistorySignal<int>(0, coalesce: const Duration(hours: 1));
      s.value = 1;
      s.value = 2;
      expect(s.undoDepth, 1);
      s.commit();
      s.value = 3;
      expect(s.undoDepth, 2);
    });

    test('canUndo and canRedo follow the stacks', () {
      final s = HistorySignal<int>(0);
      final u = s.canUndo;
      final r = s.canRedo;
      expect(u.value, isFalse);
      s.value = 1;
      expect(u.value, isTrue);
      expect(r.value, isFalse);
      s.undo();
      expect(u.value, isFalse);
      expect(r.value, isTrue);
      s.clearHistory();
      expect(r.value, isFalse);
    });

    test('undo notifies listeners', () {
      final s = HistorySignal<int>(0);
      s.value = 1;
      var calls = 0;
      s.addListener(() => calls++);
      s.undo();
      expect(calls, 1);
    });
  });

  group('Field', () {
    test('error follows the value', () {
      final f = Field<String>.of('', validator: Validators.required());
      expect(f.error.value, 'Required');
      expect(f.isValid.value, isFalse);
      f.value = 'x';
      expect(f.error.value, isNull);
      expect(f.isValid.value, isTrue);
    });

    test('visibleError waits for touched', () {
      final f = Field<String>.of('', validator: Validators.required());
      expect(f.visibleError.value, isNull);
      f.markTouched();
      expect(f.visibleError.value, 'Required');
    });

    test('dirty and reset', () {
      final f = Field<String>.of('a');
      expect(f.isDirty.value, isFalse);
      f.value = 'b';
      f.markTouched();
      expect(f.isDirty.value, isTrue);
      f.reset();
      expect(f.value, 'a');
      expect(f.isDirty.value, isFalse);
      expect(f.touched.value, isFalse);
    });

    test('no validator means valid', () {
      final f = Field<int>.of(0);
      expect(f.error.value, isNull);
    });

    test('wraps an existing signal without disposing it', () {
      final s = Signal<String>('');
      final f = Field<String>(s, validator: Validators.minLength(2));
      s.value = 'a';
      expect(f.error.value, isNotNull);
      f.dispose();
      s.value = 'ab';
      expect(s.value, 'ab');
      s.dispose();
    });
  });

  group('Validators', () {
    test('compose returns the first error', () {
      final v = Validators.compose<String>([
        Validators.required(),
        Validators.minLength(3),
        Validators.pattern(RegExp(r'^\d+$'), 'Digits only'),
      ]);
      expect(v(''), 'Required');
      expect(v('12'), 'At least 3 characters');
      expect(v('abc'), 'Digits only');
      expect(v('123'), isNull);
    });

    test('maxLength and notNull', () {
      expect(Validators.maxLength(2)('abc'), 'At most 2 characters');
      expect(Validators.notNull<int>()(null), 'Required');
      expect(Validators.notNull<int>()(1), isNull);
    });
  });

  group('FieldGroup', () {
    test('isValid combines fields', () {
      final a = Field<String>.of('', validator: Validators.required());
      final b = Field<String>.of('x', validator: Validators.required());
      final g = FieldGroup([a, b]);
      expect(g.isValid.value, isFalse);
      expect(g.invalid, [a]);
      a.value = 'y';
      expect(g.isValid.value, isTrue);
    });

    test('submit touches all and runs only when valid', () {
      final a = Field<String>.of('', validator: Validators.required());
      final g = FieldGroup([a]);
      var ran = 0;
      expect(g.submit(() => ran++), isFalse);
      expect(ran, 0);
      expect(a.visibleError.value, 'Required');
      a.value = 'ok';
      expect(g.submit(() => ran++), isTrue);
      expect(ran, 1);
    });

    test('isDirty and reset', () {
      final a = Field<int>.of(0);
      final g = FieldGroup([a]);
      expect(g.isDirty.value, isFalse);
      a.value = 3;
      expect(g.isDirty.value, isTrue);
      g.reset();
      expect(a.value, 0);
    });
  });
}
