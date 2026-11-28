import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripple/ripple.dart';

Widget host(Widget child) =>
    Directionality(textDirection: TextDirection.ltr, child: child);

class _Owner extends StatefulWidget {
  const _Owner(this.onState);

  final void Function(Signal<int> signal) onState;

  @override
  State<_Owner> createState() => _OwnerState();
}

class _OwnerState extends State<_Owner> with OwnsSignals<_Owner> {
  late final count = own(Signal(0));

  @override
  Widget build(BuildContext context) {
    widget.onState(count);
    return const SizedBox();
  }
}

void main() {
  sharedTests();
  createTests();

  group('Local', () {
    testWidgets('builds from the initial value and rebuilds on change',
        (t) async {
      late Signal<int> state;
      var builds = 0;
      await t.pumpWidget(host(Local<int>(
        initial: 5,
        builder: (_, s, __) {
          state = s;
          builds++;
          return Text('${s.value}');
        },
      )));
      expect(find.text('5'), findsOneWidget);
      state.increment();
      await t.pump();
      expect(find.text('6'), findsOneWidget);
      expect(builds, 2);
    });

    testWidgets('an equal value does not rebuild', (t) async {
      late Signal<int> state;
      var builds = 0;
      await t.pumpWidget(host(Local<int>(
        initial: 1,
        builder: (_, s, __) {
          state = s;
          builds++;
          return const SizedBox();
        },
      )));
      state.value = 1;
      await t.pump();
      expect(builds, 1);
    });

    testWidgets('keeps its value when the parent rebuilds', (t) async {
      late Signal<bool> state;
      Widget make() => host(Local<bool>(
            initial: false,
            builder: (_, s, __) {
              state = s;
              return Text('${s.value}');
            },
          ));
      await t.pumpWidget(make());
      state.toggle();
      await t.pump();
      await t.pumpWidget(make());
      expect(find.text('true'), findsOneWidget);
    });

    testWidgets('disposes its signal when removed', (t) async {
      late Signal<int> state;
      await t.pumpWidget(host(Local<int>(
        initial: 0,
        builder: (_, s, __) {
          state = s;
          return const SizedBox();
        },
      )));
      await t.pumpWidget(host(const SizedBox()));
      expect(() => state.addListener(() {}), throwsFlutterError);
    });

    testWidgets('child is passed through and not rebuilt', (t) async {
      late Signal<int> state;
      var childBuilds = 0;
      await t.pumpWidget(host(Local<int>(
        initial: 0,
        child: Builder(builder: (_) {
          childBuilds++;
          return const Text('static');
        }),
        builder: (_, s, child) {
          state = s;
          return Column(children: [Text('${s.value}'), child!]);
        },
      )));
      state.increment();
      await t.pump();
      expect(find.text('static'), findsOneWidget);
      expect(childBuilds, 1);
    });

    testWidgets('equals decides what counts as the same', (t) async {
      late Signal<int> state;
      var builds = 0;
      await t.pumpWidget(host(Local<int>(
        initial: 0,
        equals: (a, b) => a ~/ 10 == b ~/ 10,
        builder: (_, s, __) {
          state = s;
          builds++;
          return const SizedBox();
        },
      )));
      state.value = 5;
      await t.pump();
      expect(builds, 1);
      state.value = 15;
      await t.pump();
      expect(builds, 2);
    });
  });

  group('OwnsSignals', () {
    testWidgets('disposes what the State owns', (t) async {
      late Signal<int> count;
      await t.pumpWidget(host(_Owner((s) => count = s)));
      count.increment();
      await t.pumpWidget(host(const SizedBox()));
      expect(() => count.addListener(() {}), throwsFlutterError);
    });
  });

  group('signal shortcuts', () {
    test('toggle', () {
      final s = Signal(false);
      s.toggle();
      expect(s.value, isTrue);
      s.toggle();
      expect(s.value, isFalse);
    });

    test('increment and decrement', () {
      final s = Signal(10);
      s.increment();
      s.increment(5);
      s.decrement();
      s.decrement(2);
      expect(s.value, 13);
    });

    test('work on a PersistedSignal too', () async {
      final p = PersistedSignal<int>(
        store: MemoryStore(),
        key: 'n',
        initial: 0,
        encode: (v) => '$v',
        decode: int.parse,
        debounce: Duration.zero,
      );
      await p.ready;
      p.increment();
      expect(p.value, 1);
      await p.flush();
      p.dispose();
    });
  });

  group('Observer with plain ValueListenables', () {
    testWidgets('Observer works with a ValueNotifier', (t) async {
      final n = ValueNotifier<int>(0);
      await t.pumpWidget(host(Observer<int>(
        signal: n,
        builder: (_, v, __) => Text('$v'),
      )));
      n.value = 3;
      await t.pump();
      expect(find.text('3'), findsOneWidget);
      await t.pumpWidget(host(const SizedBox()));
      n.dispose();
    });

    testWidgets('Observer.select works with a ValueNotifier', (t) async {
      final n = ValueNotifier<int>(0);
      var builds = 0;
      await t.pumpWidget(host(Observer.select<int, bool>(
        signal: n,
        select: (v) => v.isEven,
        builder: (_, even, __) {
          builds++;
          return Text('$even');
        },
      )));
      n.value = 2; // still even
      await t.pump();
      expect(builds, 1);
      n.value = 3;
      await t.pump();
      expect(builds, 2);
      await t.pumpWidget(host(const SizedBox()));
      n.dispose();
    });
  });
}

void sharedTests() {
  group('Local.shared', () {
    testWidgets('shows an outside signal and follows changes', (t) async {
      final count = Signal(1);
      await t.pumpWidget(host(Local<int>.shared(
        count,
        builder: (_, s, __) => Text('${s.value}'),
      )));
      expect(find.text('1'), findsOneWidget);
      count.value = 2;
      await t.pump();
      expect(find.text('2'), findsOneWidget);
    });

    testWidgets('the builder can change the signal', (t) async {
      final count = Signal(0);
      late Signal<int> seen;
      await t.pumpWidget(host(Local<int>.shared(
        count,
        builder: (_, s, __) {
          seen = s;
          return Text('${s.value}');
        },
      )));
      seen.update((n) => n + 5);
      await t.pump();
      expect(find.text('5'), findsOneWidget);
      expect(count.value, 5);
    });

    testWidgets('never disposes the signal and stops listening', (t) async {
      final count = Signal(0);
      await t.pumpWidget(host(Local<int>.shared(
        count,
        builder: (_, s, __) => Text('${s.value}'),
      )));
      expect(count.hasObservers, isTrue);
      await t.pumpWidget(host(const SizedBox()));
      expect(count.hasObservers, isFalse);
      count.value = 1; // still alive: setting a disposed signal would throw
      expect(count.value, 1);
    });

    testWidgets('switching signals moves the listener', (t) async {
      final a = Signal('a');
      final b = Signal('b');
      Widget build(Signal<String> s) => host(Local<String>.shared(
            s,
            builder: (_, s, __) => Text(s.value),
          ));
      await t.pumpWidget(build(a));
      await t.pumpWidget(build(b));
      expect(find.text('b'), findsOneWidget);
      expect(a.hasObservers, isFalse);
      b.value = 'c';
      await t.pump();
      expect(find.text('c'), findsOneWidget);
    });

    testWidgets('an owned Local still disposes its own signal', (t) async {
      late Signal<int> made;
      await t.pumpWidget(host(Local<int>(
        initial: 0,
        builder: (_, s, __) {
          made = s;
          return const SizedBox();
        },
      )));
      await t.pumpWidget(host(const SizedBox()));
      expect(made.hasObservers, isFalse);
    });
  });
}

void createTests() {
  group('Local.create', () {
    testWidgets('makes the value once, when mounted, and rebuilds on change',
        (t) async {
      var made = 0;
      late Signal<int> state;
      await t.pumpWidget(host(Local<int>.create(
        create: () => ++made * 10,
        builder: (_, s, __) {
          state = s;
          return Text('${s.value}');
        },
      )));
      expect(find.text('10'), findsOneWidget);
      state.increment();
      await t.pump();
      expect(find.text('11'), findsOneWidget);
      expect(made, 1);
    });

    testWidgets('a parent rebuild does not call create again', (t) async {
      var made = 0;
      final tick = Signal(0);
      await t.pumpWidget(host(Observer<int>(
        signal: tick,
        builder: (_, __, ___) => Local<int>.create(
          create: () => ++made,
          builder: (_, s, __) => Text('${s.value}'),
        ),
      )));
      tick.increment();
      await t.pump();
      expect(made, 1);
    });

    testWidgets('does not call create until the widget is built', (t) async {
      var made = 0;
      final show = Signal(false);
      await t.pumpWidget(host(Observer<bool>(
        signal: show,
        builder: (_, on, __) => on
            ? Local<int>.create(
                create: () => ++made,
                builder: (_, s, __) => Text('${s.value}'),
              )
            : const SizedBox(),
      )));
      expect(made, 0);
      show.value = true;
      await t.pump();
      expect(made, 1);
    });

    testWidgets('disposes the signal it made', (t) async {
      late Signal<int> state;
      await t.pumpWidget(host(Local<int>.create(
        create: () => 1,
        builder: (_, s, __) {
          state = s;
          return const SizedBox();
        },
      )));
      await t.pumpWidget(host(const SizedBox()));
      expect(() => state.value = 2, throwsFlutterError);
    });
  });
}
