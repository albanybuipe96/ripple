// Exact memory held by each variant: heap in use after a forced collection,
// with the 1,000 rows on screen, minus the heap before. Then again after the
// rows are removed, to show nothing is left behind.
//
// Run with `flutter test --enable-vmservice` on this file. It uses the VM
// service of the test process.
import 'dart:developer' as dev;
import 'dart:isolate' as iso;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vm_service/vm_service.dart';
import 'package:vm_service/vm_service_io.dart';

import 'variants.dart';

class _Row {
  _Row(this.name, this.heldBytes, this.leftBytes);

  final String name;
  final int heldBytes;
  final int leftBytes;
}

final List<_Row> _results = <_Row>[];

Future<int> _heap(VmService service, String isolateId) async {
  final profile = await service.getAllocationProfile(isolateId, gc: true);
  return profile.memoryUsage?.heapUsage ?? 0;
}

Future<void> _measure(
  WidgetTester tester,
  VmService service,
  String isolateId,
  String name,
  Widget Function(Count, Handle) make,
) async {
  // Build and remove once so that code is compiled and caches are warm.
  await tester.pumpWidget(app(make(Count(), Handle())));
  await tester.pumpWidget(const SizedBox());

  await tester.runAsync(() async {
    final before = await _heap(service, isolateId);
    await tester.pumpWidget(app(make(Count(), Handle())));
    final held = await _heap(service, isolateId);
    await tester.pumpWidget(const SizedBox());
    final after = await _heap(service, isolateId);
    _results.add(_Row(name, held - before, after - before));
  });
}

void main() {
  late VmService service;
  late String isolateId;

  setUpAll(() async {
    var info = await dev.Service.getInfo();
    if (info.serverUri == null) {
      info = await dev.Service.controlWebServer(enable: true);
    }
    final uri = info.serverWebSocketUri;
    if (uri == null) throw StateError('VM service is not available');
    service = await vmServiceConnectUri(uri.toString());
    isolateId = dev.Service.getIsolateId(iso.Isolate.current)!;
  });

  tearDownAll(() async {
    final b = StringBuffer()
      ..writeln('')
      ..writeln('rows=$rows, heap in use after GC')
      ..writeln('| variant | held KB | per row bytes | left after KB |')
      ..writeln('|---|---|---|---|');
    for (final r in _results) {
      final kb = r.heldBytes ~/ 1024;
      final perRow = r.heldBytes ~/ rows;
      final left = r.leftBytes ~/ 1024;
      b.writeln('| ${r.name} | $kb | $perRow | $left |');
    }
    // ignore: avoid_print
    print(b);
    await service.dispose();
  });

  testWidgets('memory per variant', (tester) async {
    final variants = <String, Widget Function(Count, Handle)>{
      'setState (parent)': SetStateRows.new,
      'ValueNotifier per row': NotifierRows.new,
      'ripple SignalList.at': ListRows.new,
      'ripple Signal per row': SignalRows.new,
    };
    for (final entry in variants.entries) {
      await _measure(tester, service, isolateId, entry.key, entry.value);
    }
    expect(_results.length, variants.length);
  });
}
