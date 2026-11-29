import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripple/ripple.dart';

class CounterViewModel extends ViewModel {
  late final _count = own(Signal(0));
  ReadSignal<int> get count => _count;
  void increment() => _count.update((n) => n + 1);
}

class LogViewModel extends ViewModel {
  LogViewModel(this.log);

  final List<String> log;
  late final first = own(Signal(0, label: 'first'));
  late final second = own(Signal(0, label: 'second'));

  @override
  void dispose() {
    log.add('dispose');
    super.dispose();
  }
}

Widget host(Widget child) =>
    Directionality(textDirection: TextDirection.ltr, child: child);

void main() {
  group('ViewModel', () {
    test('holds state and changes it through methods', () {
      final vm = CounterViewModel();
      final seen = <int>[];
      vm.count.addListener(() => seen.add(vm.count.value));
      vm.increment();
      vm.increment();
      expect(seen, [1, 2]);
      vm.dispose();
    });

    test('own returns the same object', () {
      final vm = CounterViewModel();
      final s = Signal(1);
      expect(identical(vm.own(s), s), isTrue);
      vm.dispose();
    });

    test('dispose disposes what is owned, and only once', () {
      final vm = CounterViewModel();
      final s = vm.own(Signal(0));
      vm.dispose();
      expect(vm.isDisposed, isTrue);
      // A disposed ChangeNotifier throws if used.
      expect(() => s.addListener(() {}), throwsFlutterError);
      vm.dispose(); // no error
    });

    test('an Effect is stopped before the signals it watches', () {
      final vm = CounterViewModel();
      final s = vm.own(Signal(0));
      var runs = 0;
      vm.own(Effect([s], () => runs++));
      vm.dispose();
      expect(runs, 0);
    });

    test('owned subscriptions and timers are cancelled', () async {
      final vm = CounterViewModel();
      final controller = StreamController<int>();
      vm.own(controller.stream.listen((_) {}));
      var fired = false;
      vm.own(Timer(const Duration(milliseconds: 5), () => fired = true));
      vm.dispose();
      expect(controller.hasListener, isFalse);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(fired, isFalse);
      await controller.close();
    });

    test('own rejects something it cannot dispose', () {
      final vm = CounterViewModel();
      expect(() => vm.own('text'), throwsArgumentError);
      vm.dispose();
    });

    test('own after dispose disposes at once', () {
      final vm = CounterViewModel()..dispose();
      final s = Signal(0);
      vm.own(s);
      expect(() => s.addListener(() {}), throwsFlutterError);
    });
  });

  group('ViewModelScope', () {
    testWidgets('creates once, provides it, disposes on removal', (t) async {
      final log = <String>[];
      var created = 0;
      Widget scope() => host(ViewModelScope<LogViewModel>(
            create: () {
              created++;
              return LogViewModel(log);
            },
            builder: (context, vm) => Text(
              '${identical(vm, ViewModelScope.of<LogViewModel>(context))}',
            ),
          ));
      await t.pumpWidget(scope());
      expect(find.text('true'), findsOneWidget);
      await t.pumpWidget(scope()); // a parent rebuild
      expect(created, 1);
      expect(log, isEmpty);
      await t.pumpWidget(host(const SizedBox()));
      expect(log, ['dispose']);
    });

    testWidgets('a deep descendant finds it with of()', (t) async {
      await t.pumpWidget(host(ViewModelScope<CounterViewModel>(
        create: CounterViewModel.new,
        builder: (context, vm) => Column(children: [
          const _Deep(),
          GestureDetector(
            onTap: vm.increment,
            child: const Text('tap'),
          ),
        ]),
      )));
      expect(find.text('0'), findsOneWidget);
      await t.tap(find.text('tap'));
      await t.pump();
      expect(find.text('1'), findsOneWidget);
    });

    testWidgets('context.of finds the same ViewModel as the scope', (t) async {
      late CounterViewModel given;
      late CounterViewModel found;
      late CounterViewModel viaStatic;
      await t.pumpWidget(host(ViewModelScope<CounterViewModel>(
        create: CounterViewModel.new,
        builder: (context, vm) => Builder(builder: (inner) {
          given = vm;
          found = inner.of<CounterViewModel>();
          viaStatic = ViewModelScope.of<CounterViewModel>(inner);
          return const SizedBox();
        }),
      )));
      expect(identical(found, given), isTrue);
      expect(identical(found, viaStatic), isTrue);
    });

    testWidgets('context.of throws a clear error without a scope', (t) async {
      await t.pumpWidget(host(Builder(builder: (context) {
        context.of<CounterViewModel>();
        return const SizedBox();
      })));
      expect(t.takeException(), isA<FlutterError>());
    });

    testWidgets('context.maybeOf is null without a scope, found within',
        (t) async {
      CounterViewModel? outside = CounterViewModel();
      CounterViewModel? inside;
      await t.pumpWidget(host(Column(children: [
        Builder(builder: (context) {
          outside = context.maybeOf<CounterViewModel>();
          return const SizedBox();
        }),
        ViewModelScope<CounterViewModel>(
          create: CounterViewModel.new,
          builder: (context, vm) => Builder(builder: (inner) {
            inside = inner.maybeOf<CounterViewModel>();
            return const SizedBox();
          }),
        ),
      ])));
      expect(outside, isNull);
      expect(inside, isNotNull);
    });

    testWidgets('maybeOf is null without a scope', (t) async {
      CounterViewModel? found = CounterViewModel();
      await t.pumpWidget(host(Builder(builder: (context) {
        found = ViewModelScope.maybeOf<CounterViewModel>(context);
        return const SizedBox();
      })));
      expect(found, isNull);
    });

    testWidgets('of throws a clear error without a scope', (t) async {
      await t.pumpWidget(host(Builder(builder: (context) {
        ViewModelScope.of<CounterViewModel>(context);
        return const SizedBox();
      })));
      expect(t.takeException(), isA<FlutterError>());
    });

    testWidgets('.value provides a ViewModel and does not dispose it',
        (t) async {
      final owned = CounterViewModel();
      late CounterViewModel seen;
      await t.pumpWidget(host(ViewModelScope<CounterViewModel>.value(
        value: owned,
        builder: (context, vm) {
          seen = context.of<CounterViewModel>();
          return const _Deep();
        },
      )));
      expect(identical(seen, owned), isTrue);
      expect(find.text('0'), findsOneWidget);

      await t.pumpWidget(host(const SizedBox()));
      // still usable: the scope did not dispose it
      owned.increment();
      expect(owned.count.value, 1);
      owned.dispose();
    });

    testWidgets('.value given another ViewModel updates the descendants',
        (t) async {
      final first = CounterViewModel()..increment();
      final second = CounterViewModel()
        ..increment()
        ..increment();
      Widget scope(CounterViewModel vm) =>
          host(ViewModelScope<CounterViewModel>.value(
            value: vm,
            builder: (context, _) => const _Deep(),
          ));
      await t.pumpWidget(scope(first));
      expect(find.text('1'), findsOneWidget);
      await t.pumpWidget(scope(second));
      expect(find.text('2'), findsOneWidget);
      first.dispose();
      second.dispose();
    });

    testWidgets('two scopes of one type: the nearest wins', (t) async {
      late CounterViewModel outer;
      late CounterViewModel inner;
      late CounterViewModel seen;
      await t.pumpWidget(host(ViewModelScope<CounterViewModel>(
        create: CounterViewModel.new,
        builder: (context, a) {
          outer = a;
          return ViewModelScope<CounterViewModel>(
            create: CounterViewModel.new,
            builder: (context, b) {
              inner = b;
              seen = ViewModelScope.of<CounterViewModel>(context);
              return const SizedBox();
            },
          );
        },
      )));
      expect(identical(seen, inner), isTrue);
      expect(identical(seen, outer), isFalse);
    });
  });
}

class _Deep extends StatelessWidget {
  const _Deep();

  @override
  Widget build(BuildContext context) {
    final vm = ViewModelScope.of<CounterViewModel>(context);
    return Observer<int>(
      signal: vm.count,
      builder: (_, n, __) => Text('$n'),
    );
  }
}
