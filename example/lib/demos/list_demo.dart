import 'package:material_ui/material_ui.dart';
import 'package:ripple/ripple.dart';

import 'demo_card.dart';

/// A list of 1,000 rows: changing one row rebuilds that row and nothing else.
class ListDemo extends StatefulWidget {
  /// Creates the demo.
  const ListDemo({super.key});

  @override
  State<ListDemo> createState() => _ListDemoState();
}

class _ListDemoState extends State<ListDemo> {
  final rows = SignalList<int>(List<int>.filled(1000, 0));
  final totalBuilds = Signal(0);
  int _builds = 0;

  @override
  void dispose() {
    rows.dispose();
    totalBuilds.dispose();
    super.dispose();
  }

  // Rows are built while the list is laid out: report after the frame.
  void _built() {
    _builds++;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) totalBuilds.value = _builds;
    });
  }

  @override
  Widget build(BuildContext context) => DemoCard(
        title: '1,000 rows',
        note: 'Tap a row to add 1 to it. Only that row is built again; '
            'the counter below counts every row build since the start '
            '(visible rows only, since the list is lazy).',
        children: [
          Observer<int>(
            signal: totalBuilds,
            builder: (_, n, __) => Text('row builds so far: $n'),
          ),
          Row(children: [
            FilledButton(
              onPressed: () => rows.update(500, (n) => n + 1),
              child: const Text('+1 on row 500'),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: () => rows.add(0),
              child: const Text('Add a row'),
            ),
          ]),
          const SizedBox(height: 8),
          SizedBox(
            height: 220,
            child: Observer<int>(
              signal: rows.lengthSignal,
              builder: (_, count, __) => ListView.builder(
                itemCount: count,
                itemExtent: 40,
                itemBuilder: (_, i) => Observer<int?>(
                  signal: rows.at(i),
                  builder: (_, v, __) {
                    _built();
                    return ListTile(
                      dense: true,
                      title: Text('Row $i: $v'),
                      onTap: () => rows.update(i, (n) => n + 1),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      );
}
