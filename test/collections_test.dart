import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripple/ripple.dart';

int _count(Listenable l, List<int> sink) {
  l.addListener(() => sink.add(1));
  return 0;
}

void main() {
  group('SignalList', () {
    test('one notification per edit', () {
      final list = SignalList<int>([1, 2]);
      final hits = <int>[];
      _count(list, hits);
      list.add(3);
      list.addAll([4, 5, 6]);
      list.removeAt(0);
      list.sort((a, b) => b.compareTo(a));
      expect(hits.length, 4);
      expect(list.value, [6, 5, 4, 3, 2]);
    });

    test('edits that change nothing notify nobody', () {
      final list = SignalList<int>([1]);
      final hits = <int>[];
      _count(list, hits);
      list[0] = 1;
      list.addAll(const []);
      list.removeWhere((n) => n > 10);
      expect(list.remove(99), isFalse);
      SignalList<int>().clear();
      expect(hits, isEmpty);
    });

    test('value is a read-only live view', () {
      final list = SignalList<int>([1]);
      final view = list.value;
      list.add(2);
      expect(identical(list.value, view), isTrue);
      expect(view, [1, 2]);
      expect(() => view.add(3), throwsUnsupportedError);
    });

    test('Batch gives one notification for many edits', () {
      final list = SignalList<int>();
      final hits = <int>[];
      _count(list, hits);
      Batch.run(() {
        list.add(1);
        list.add(2);
        list.clear();
        list.add(3);
      });
      expect(hits.length, 1);
      expect(list.value, [3]);
    });

    test('at(i) hears only about its own item', () {
      final list = SignalList<int>([10, 20, 30]);
      final a = <int>[];
      final b = <int>[];
      _count(list.at(0), a);
      _count(list.at(2), b);
      list[2] = 31;
      expect(a, isEmpty);
      expect(b.length, 1);
      list.update(0, (n) => n + 1);
      expect(a.length, 1);
      expect(list.at(0).value, 11);
    });

    test('add tells only the watcher of the new index', () {
      final list = SignalList<int>([1]);
      final first = <int>[];
      final next = <int>[];
      _count(list.at(0), first);
      _count(list.at(1), next);
      list.add(2);
      expect(first, isEmpty);
      expect(next.length, 1);
      expect(list.at(1).value, 2);
    });

    test('shifting edits tell the watchers whose item changed', () {
      final list = SignalList<String>(['a', 'b', 'c']);
      final w0 = <int>[];
      final w2 = <int>[];
      _count(list.at(0), w0);
      _count(list.at(2), w2);
      list.removeAt(1); // a, c: index 2 is gone, index 0 is unchanged
      expect(w0, isEmpty);
      expect(w2.length, 1);
      expect(list.at(2).value, isNull);
    });

    test('touch announces an in-place change', () {
      final item = <int>[1];
      final list = SignalList<List<int>>([item]);
      final hits = <int>[];
      _count(list.at(0), hits);
      item.add(2);
      list.touch(0);
      expect(hits.length, 1);
    });

    test('lengthSignal notifies only when the count changes', () {
      final list = SignalList<int>([1, 2]);
      final hits = <int>[];
      _count(list.lengthSignal, hits);
      list[0] = 9;
      expect(hits, isEmpty);
      list.add(3);
      expect(hits.length, 1);
      expect(list.lengthSignal.value, 3);
    });

    test('a watcher with no listeners is forgotten', () {
      final list = SignalList<int>([1]);
      final watcher = list.at(0);
      void f() {}
      watcher.addListener(f);
      watcher.removeListener(f);
      expect(identical(list.at(0), watcher), isFalse);
    });
  });

  group('SignalMap', () {
    test('at(key) hears only about its own key', () {
      final map = SignalMap<String, int>({'a': 1, 'b': 2});
      final a = <int>[];
      final b = <int>[];
      _count(map.at('a'), a);
      _count(map.at('b'), b);
      map['b'] = 3;
      expect(a, isEmpty);
      expect(b.length, 1);
      map.remove('a');
      expect(a.length, 1);
      expect(map.at('a').value, isNull);
    });

    test('equal sets and absent removes notify nobody', () {
      final map = SignalMap<String, int>({'a': 1});
      final hits = <int>[];
      _count(map, hits);
      map['a'] = 1;
      map.remove('zzz');
      map.addAll({'a': 1});
      expect(hits, isEmpty);
    });

    test('addAll is one notification and tells the touched keys', () {
      final map = SignalMap<String, int>();
      final all = <int>[];
      final x = <int>[];
      final y = <int>[];
      _count(map, all);
      _count(map.at('x'), x);
      _count(map.at('y'), y);
      map.addAll({'x': 1, 'z': 3});
      expect(all.length, 1);
      expect(x.length, 1);
      expect(y, isEmpty);
    });

    test('a key set to null is present', () {
      final map = SignalMap<String, int?>();
      final hits = <int>[];
      _count(map, hits);
      map['a'] = null;
      expect(hits.length, 1);
      expect(map.containsKey('a'), isTrue);
    });

    test('putIfAbsent and update', () {
      final map = SignalMap<String, int>();
      expect(map.putIfAbsent('a', () => 1), 1);
      expect(map.putIfAbsent('a', () => 2), 1);
      map.update('a', (n) => (n ?? 0) + 10);
      expect(map['a'], 11);
    });

    test('replace tells watchers whose value changed', () {
      final map = SignalMap<String, int>({'a': 1, 'b': 2});
      final a = <int>[];
      final b = <int>[];
      _count(map.at('a'), a);
      _count(map.at('b'), b);
      map.replace({'a': 1});
      expect(a, isEmpty);
      expect(b.length, 1);
    });
  });

  group('SignalSet', () {
    test('has(item) hears only about its own item', () {
      final set = SignalSet<int>({1});
      final one = <int>[];
      final two = <int>[];
      _count(set.has(1), one);
      _count(set.has(2), two);
      set.add(2);
      expect(one, isEmpty);
      expect(two.length, 1);
      expect(set.has(2).value, isTrue);
      set.toggle(2);
      expect(two.length, 2);
      expect(set.has(2).value, isFalse);
    });

    test('adding a present item notifies nobody', () {
      final set = SignalSet<int>({1});
      final hits = <int>[];
      _count(set, hits);
      expect(set.add(1), isFalse);
      expect(set.remove(5), isFalse);
      set.addAll([1]);
      expect(hits, isEmpty);
    });
  });

  group('with Observer', () {
    testWidgets('a row rebuilds alone when its item changes', (tester) async {
      final list = SignalList<int>([0, 0, 0]);
      final built = List<int>.filled(3, 0);
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Column(
            children: [
              for (var i = 0; i < 3; i++)
                Observer<int?>(
                  signal: list.at(i),
                  builder: (_, v, __) {
                    built[i]++;
                    return Text('$v');
                  },
                ),
            ],
          ),
        ),
      );
      expect(built, [1, 1, 1]);
      list[1] = 5;
      await tester.pump();
      expect(built, [1, 2, 1]);
      expect(find.text('5'), findsOneWidget);
    });
  });
}
