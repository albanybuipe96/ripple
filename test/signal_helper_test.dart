import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripple/ripple.dart';

class _Vm extends ViewModel {
  late final count = signal(0);
  late final name = signal('Ada', label: 'name');
  late final picked = signal<int?>(null);
}

class _Host extends StatefulWidget {
  const _Host(this.onState);

  final void Function(_HostState state) onState;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> with OwnsSignals<_Host> {
  late final count = signal(1);
  late final items = signal<List<int>>(
    [],
    equals: (a, b) => a.length == b.length,
  );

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
    var calls = 0;
    vm.count.addListener(() => calls++);
    vm.dispose();
    expect(vm.isDisposed, isTrue);
    vm.count.value = 9; // a disposed signal no longer notifies
    expect(calls, 0);
  });

  testWidgets('OwnsSignals.signal makes signals disposed with the State',
      (t) async {
    late _HostState state;
    await t.pumpWidget(_Host((s) => state = s));
    expect(state.count.value, 1);
    state.items.value = [1];
    state.items.value = [2]; // same length: equal by the given test
    var calls = 0;
    state.count.addListener(() => calls++);
    state.count.value = 5;
    expect(calls, 1);
    await t.pumpWidget(const SizedBox());
    state.count.value = 6;
    expect(calls, 1);
  });
}
