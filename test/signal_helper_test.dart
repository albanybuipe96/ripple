import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripple/ripple.dart';

class _Vm extends ViewModel {
  _Vm() {
    effect([count], () => seen.add(count.value), label: 'count');
  }

  final seen = <int>[];
  late final count = signal(0);
  late final doubled = computed([count], () => count.value * 2);
  late final parity = computed(
    [count],
    () => count.value.isEven,
    label: 'parity',
  );
  late final shown = computed<List<int>>(
    [count],
    () => [count.value ~/ 10],
    equals: (a, b) => a.first == b.first,
  );
  late final name = signal('Ada', label: 'name');
  late final picked = signal<int?>(null);
}

class _ImmediateVm extends ViewModel {
  _ImmediateVm() {
    effect([count], () => runs++, immediate: true);
  }

  int runs = 0;
  late final count = signal(0);
}

class _Host extends StatefulWidget {
  const _Host(this.onState);

  final void Function(_HostState state) onState;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> with OwnsSignals<_Host> {
  late final count = signal(1);
  late final tripled = computed([count], () => count.value * 3);
  late final items = signal<List<int>>(
    [],
    equals: (a, b) => a.length == b.length,
  );
  final seen = <int>[];

  @override
  void initState() {
    super.initState();
    effect([count], () => seen.add(count.value), immediate: true);
  }

  @override
  Widget build(BuildContext context) {
    widget.onState(this);
    return const SizedBox();
  }
}

void main() {
  test('ViewModel.signal makes typed signals and disposes them', () {
    final vm = _Vm();
    expect(vm.count.value, 0);
    vm.count.value = 2;
    expect(vm.count.value, 2);
    expect(vm.name.label, 'name');
    expect(vm.picked.value, isNull);
    vm.picked.value = 3;
    expect(vm.picked.value, 3);
    vm.dispose();
    expect(vm.isDisposed, isTrue);
    // a disposed signal cannot be changed any more
    expect(() => vm.count.value = 9, throwsFlutterError);
  });

  testWidgets('OwnsSignals.signal makes signals disposed with the State',
      (t) async {
    late _HostState state;
    await t.pumpWidget(_Host((s) => state = s));
    expect(state.count.value, 1);
    state.items.value = [1];
    state.items.value = [2]; // same length: equal by the given test
    state.count.value = 5;
    expect(state.count.value, 5);
    await t.pumpWidget(const SizedBox());
    expect(() => state.count.value = 6, throwsFlutterError);
  });

  test('ViewModel.effect runs on change, stops on dispose', () {
    final vm = _Vm();
    vm.count.value = 1;
    vm.count.value = 2;
    expect(vm.seen, [1, 2]);
    vm.dispose();
    expect(vm.seen, [1, 2]);
  });

  test('ViewModel.effect with immediate runs once now', () {
    final vm = _ImmediateVm();
    expect(vm.runs, 1);
    vm.count.value = 1;
    expect(vm.runs, 2);
    vm.dispose();
  });

  testWidgets('OwnsSignals.effect runs now, then on change', (t) async {
    late _HostState state;
    await t.pumpWidget(_Host((s) => state = s));
    expect(state.seen, [1]);
    state.count.value = 4;
    expect(state.seen, [1, 4]);
    await t.pumpWidget(const SizedBox());
    expect(state.seen, [1, 4]);
  });

  test('ViewModel.computed follows its sources', () {
    final vm = _Vm();
    expect(vm.doubled.value, 0);
    vm.count.value = 4;
    expect(vm.doubled.value, 8);
    expect(vm.parity.label, 'parity');
    vm.dispose();
  });

  test('ViewModel.computed notifies only when the result changes', () {
    final vm = _Vm();
    var notified = 0;
    vm.parity.value;
    vm.parity.addListener(() => notified++);
    vm.count.value = 1; // odd: changed
    vm.count.value = 3; // still odd: not changed
    vm.count.value = 4; // even: changed
    expect(notified, 2);
    vm.dispose();
  });

  test('ViewModel.computed uses equals to skip a same-content result', () {
    final vm = _Vm();
    var notified = 0;
    vm.shown.value;
    vm.shown.addListener(() => notified++);
    vm.count.value = 3; // 0
    vm.count.value = 7; // 0 again, a new list
    vm.count.value = 12; // 1
    expect(notified, 1);
    vm.dispose();
  });

  testWidgets('OwnsSignals.computed follows its sources', (t) async {
    late _HostState state;
    await t.pumpWidget(_Host((s) => state = s));
    expect(state.tripled.value, 3);
    state.count.value = 5;
    expect(state.tripled.value, 15);
  });
}
