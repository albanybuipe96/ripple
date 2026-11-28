// Compares four ways of showing 1,000 rows when one row changes.
//
// Run with `flutter test benchmark`. It runs on the host without a GPU, so
// the times show CPU work for the widget layer only (build, element update,
// layout) and are for comparing the variants with each other, not for frame
// budgets. Numbers on a device come from the example app.
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripple/ripple.dart';

const int rows = 1000;
const int updates = 200;
const int target = 500;

class _Count {
  int builds = 0;
}

class _Handle {
  void Function(int index) bump = (_) {};
}

class _Result {
  _Result(this.name, this.builds, this.setupMs, this.updateMs, this.rssKb);

  final String name;
  final int builds;
  final double setupMs;
  final double updateMs;
  final int rssKb;
}

final List<_Result> _results = <_Result>[];

Widget _app(Widget child) =>
    Directionality(textDirection: TextDirection.ltr, child: child);

Widget _column(List<Widget> children) => SingleChildScrollView(
      child: Column(children: children),
    );

// A: one setState at the top rebuilds every row.
class _SetStateRows extends StatefulWidget {
  const _SetStateRows(this.count, this.handle);

  final _Count count;
  final _Handle handle;

  @override
  State<_SetStateRows> createState() => _SetStateRowsState();
}

class _SetStateRowsState extends State<_SetStateRows> {
  final List<int> values = List<int>.filled(rows, 0);

  @override
  void initState() {
    super.initState();
    widget.handle.bump = (i) => setState(() => values[i]++);
  }

  @override
  Widget build(BuildContext context) => _column([
        for (var i = 0; i < rows; i++) _Row(widget.count, values[i]),
      ]);
}

class _Row extends StatelessWidget {
  const _Row(this.count, this.value);

  final _Count count;
  final int value;

  @override
  Widget build(BuildContext context) {
    count.builds++;
    return SizedBox(height: 20, child: Text('$value'));
  }
}

// B: a bare ValueNotifier per row and a ValueListenableBuilder.
class _NotifierRows extends StatefulWidget {
  const _NotifierRows(this.count, this.handle);

  final _Count count;
  final _Handle handle;

  @override
  State<_NotifierRows> createState() => _NotifierRowsState();
}

class _NotifierRowsState extends State<_NotifierRows> {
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
  Widget build(BuildContext context) => _column([
        for (final item in items)
          ValueListenableBuilder<int>(
            valueListenable: item,
            builder: (_, v, __) => _Row(widget.count, v),
          ),
      ]);
}

// C: one SignalList, each row watches its own index.
class _ListRows extends StatefulWidget {
  const _ListRows(this.count, this.handle);

  final _Count count;
  final _Handle handle;

  @override
  State<_ListRows> createState() => _ListRowsState();
}

class _ListRowsState extends State<_ListRows> {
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
  Widget build(BuildContext context) => _column([
        for (var i = 0; i < rows; i++)
          Observer<int?>(
            signal: list.at(i),
            builder: (_, v, __) => _Row(widget.count, v ?? 0),
          ),
      ]);
}

// D: a Signal per row and an Observer.
class _SignalRows extends StatefulWidget {
  const _SignalRows(this.count, this.handle);

  final _Count count;
  final _Handle handle;

  @override
  State<_SignalRows> createState() => _SignalRowsState();
}

class _SignalRowsState extends State<_SignalRows> {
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
  Widget build(BuildContext context) => _column([
        for (final item in items)
          Observer<int>(
            signal: item,
            builder: (_, v, __) => _Row(widget.count, v),
          ),
      ]);
}

Future<int> _measure(
  WidgetTester tester,
  String name,
  Widget Function(_Count, _Handle) make,
) async {
  final count = _Count();
  final handle = _Handle();
  final rssBefore = ProcessInfo.currentRss;
  final setup = Stopwatch()..start();
  await tester.pumpWidget(_app(make(count, handle)));
  setup.stop();
  final rssKb = (ProcessInfo.currentRss - rssBefore) ~/ 1024;

  for (var i = 0; i < 20; i++) {
    handle.bump(target);
    await tester.pump();
  }
  count.builds = 0;
  final timer = Stopwatch()..start();
  for (var i = 0; i < updates; i++) {
    handle.bump(target);
    await tester.pump();
  }
  timer.stop();
  _results.add(_Result(
    name,
    count.builds,
    setup.elapsedMicroseconds / 1000,
    timer.elapsedMicroseconds / 1000,
    rssKb,
  ));
  await tester.pumpWidget(const SizedBox());
  return count.builds;
}

void main() {
  tearDownAll(() {
    final b = StringBuffer()
      ..writeln('')
      ..writeln('rows=$rows, $updates updates of one row (after 20 warm-up)')
      ..writeln('| variant | builds | setup ms | update ms | rss KB |')
      ..writeln('|---|---|---|---|---|');
    for (final r in _results) {
      b.writeln('| ${r.name} | ${r.builds} | ${r.setupMs.toStringAsFixed(1)} '
          '| ${r.updateMs.toStringAsFixed(1)} | ${r.rssKb} |');
    }
    debugPrint(b.toString());
  });

  testWidgets('A setState on the parent', (tester) async {
    final builds =
        await _measure(tester, 'setState (parent)', _SetStateRows.new);
    expect(builds, updates * rows);
  });

  testWidgets('B ValueNotifier + ValueListenableBuilder', (tester) async {
    final builds =
        await _measure(tester, 'ValueNotifier per row', _NotifierRows.new);
    expect(builds, updates);
  });

  testWidgets('C ripple SignalList.at(i) + Observer', (tester) async {
    final builds =
        await _measure(tester, 'ripple SignalList.at', _ListRows.new);
    expect(builds, updates);
  });

  testWidgets('D ripple Signal per row + Observer', (tester) async {
    final builds =
        await _measure(tester, 'ripple Signal per row', _SignalRows.new);
    expect(builds, updates);
  });
}
