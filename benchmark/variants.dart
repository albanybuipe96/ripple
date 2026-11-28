// The four row variants shared by the benchmarks.
import 'package:flutter/widgets.dart';
import 'package:ripple/ripple.dart';

const int rows = 1000;

class Count {
  int builds = 0;
}

class Handle {
  void Function(int index) bump = (_) {};
}

Widget app(Widget child) =>
    Directionality(textDirection: TextDirection.ltr, child: child);

Widget column(List<Widget> children) => SingleChildScrollView(
      child: Column(children: children),
    );

// A: one setState at the top rebuilds every row.
class SetStateRows extends StatefulWidget {
  const SetStateRows(this.count, this.handle, {super.key});

  final Count count;
  final Handle handle;

  @override
  State<SetStateRows> createState() => _SetStateRowsState();
}

class _SetStateRowsState extends State<SetStateRows> {
  final List<int> values = List<int>.filled(rows, 0);

  @override
  void initState() {
    super.initState();
    widget.handle.bump = (i) => setState(() => values[i]++);
  }

  @override
  Widget build(BuildContext context) => column([
        for (var i = 0; i < rows; i++) RowCell(widget.count, values[i]),
      ]);
}

class RowCell extends StatelessWidget {
  const RowCell(this.count, this.value, {super.key});

  final Count count;
  final int value;

  @override
  Widget build(BuildContext context) {
    count.builds++;
    return SizedBox(height: 20, child: Text('$value'));
  }
}

// B: a bare ValueNotifier per row and a ValueListenableBuilder.
class NotifierRows extends StatefulWidget {
  const NotifierRows(this.count, this.handle, {super.key});

  final Count count;
  final Handle handle;

  @override
  State<NotifierRows> createState() => _NotifierRowsState();
}

class _NotifierRowsState extends State<NotifierRows> {
  final List<ValueNotifier<int>> items =
      List<ValueNotifier<int>>.generate(rows, (_) => ValueNotifier<int>(0));

  @override
  void initState() {
    super.initState();
    widget.handle.bump = (i) => items[i].value++;
  }

  @override
  void dispose() {
    for (final item in items) {
      item.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => column([
        for (final item in items)
          ValueListenableBuilder<int>(
            valueListenable: item,
            builder: (_, v, __) => RowCell(widget.count, v),
          ),
      ]);
}

// C: one SignalList, each row watches its own index.
class ListRows extends StatefulWidget {
  const ListRows(this.count, this.handle, {super.key});

  final Count count;
  final Handle handle;

  @override
  State<ListRows> createState() => _ListRowsState();
}

class _ListRowsState extends State<ListRows> {
  final SignalList<int> list = SignalList<int>(List<int>.filled(rows, 0));

  @override
  void initState() {
    super.initState();
    widget.handle.bump = (i) => list.update(i, (n) => n + 1);
  }

  @override
  void dispose() {
    list.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => column([
        for (var i = 0; i < rows; i++)
          Observer<int?>(
            signal: list.at(i),
            builder: (_, v, __) => RowCell(widget.count, v ?? 0),
          ),
      ]);
}

// D: a Signal per row and an Observer.
class SignalRows extends StatefulWidget {
  const SignalRows(this.count, this.handle, {super.key});

  final Count count;
  final Handle handle;

  @override
  State<SignalRows> createState() => _SignalRowsState();
}

class _SignalRowsState extends State<SignalRows> {
  final List<Signal<int>> items =
      List<Signal<int>>.generate(rows, (_) => Signal<int>(0));

  @override
  void initState() {
    super.initState();
    widget.handle.bump = (i) => items[i].update((n) => n + 1);
  }

  @override
  void dispose() {
    for (final item in items) {
      item.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => column([
        for (final item in items)
          Observer<int>(
            signal: item,
            builder: (_, v, __) => RowCell(widget.count, v),
          ),
      ]);
}
