// Compares four ways of showing 1,000 rows when one row changes.
//
// Run with `flutter test benchmark`. It runs on the host without a GPU, so
// the times show CPU work for the widget layer only (build, element update,
// layout) and are for comparing the variants with each other, not for frame
// budgets. Numbers on a device come from the example app.
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'variants.dart';

const int updates = 200;
const int target = 500;

class _Result {
  _Result(this.name, this.builds, this.setupMs, this.updateMs, this.rssKb);

  final String name;
  final int builds;
  final double setupMs;
  final double updateMs;
  final int rssKb;
}

final List<_Result> _results = <_Result>[];

Future<int> _measure(
  WidgetTester tester,
  String name,
  Widget Function(Count, Handle) make,
) async {
  final count = Count();
  final handle = Handle();
  final rssBefore = ProcessInfo.currentRss;
  final setup = Stopwatch()..start();
  await tester.pumpWidget(app(make(count, handle)));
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
        await _measure(tester, 'setState (parent)', SetStateRows.new);
    expect(builds, updates * rows);
  });

  testWidgets('B ValueNotifier + ValueListenableBuilder', (tester) async {
    final builds =
        await _measure(tester, 'ValueNotifier per row', NotifierRows.new);
    expect(builds, updates);
  });

  testWidgets('C ripple SignalList.at(i) + Observer', (tester) async {
    final builds =
        await _measure(tester, 'ripple SignalList.at', ListRows.new);
    expect(builds, updates);
  });

  testWidgets('D ripple Signal per row + Observer', (tester) async {
    final builds =
        await _measure(tester, 'ripple Signal per row', SignalRows.new);
    expect(builds, updates);
  });
}
