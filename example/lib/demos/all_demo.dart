import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ripple/ripple.dart';

import 'demo_card.dart';

/// ObserverAll, Observer.select and Effect on a first name and a last name.
class AllDemo extends StatefulWidget {
  /// Creates the demo.
  const AllDemo({super.key});

  @override
  State<AllDemo> createState() => _AllDemoState();
}

class _AllDemoState extends State<AllDemo> {
  final first = Signal('Ada');
  final last = Signal('Lovelace');
  final saves = Signal(0);
  late final Effect saver;
  final builtFull = BuildCount();
  final builtFirst = BuildCount();

  @override
  void initState() {
    super.initState();
    // Stands in for saving to storage: counted once per batch.
    saver = Effect([first, last], () => saves.update((n) => n + 1));
  }

  @override
  void dispose() {
    saver.dispose();
    first.dispose();
    last.dispose();
    saves.dispose();
    super.dispose();
  }

  void _swapFirst() => first.value = first.value == 'Ada' ? 'Eve' : 'Ada';

  @override
  Widget build(BuildContext context) => DemoCard(
        title: 'ObserverAll, select and Effect',
        note: 'The full name listens to both names in one widget. The first '
            'name line uses Observer.select on a letter count, so it is built '
            'again only when the length changes. The effect "saves" once per '
            'batch.',
        children: [
          ObserverAll(
            signals: [first, last],
            builder: (_, __) => Text(
              '${first.value} ${last.value}  (built ${builtFull.hit()}x)',
            ),
          ),
          Observer.select<String, int>(
            signal: first,
            select: (s) => s.length,
            builder: (_, n, __) =>
                Text('first name has $n letters (built ${builtFirst.hit()}x)'),
          ),
          Observer<int>(
            signal: saves,
            builder: (_, n, __) => Text('saved $n times'),
          ),
          Row(children: [
            FilledButton(
              onPressed: _swapFirst,
              child: const Text('Swap first'),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: () => Batch.run(() {
                first.value = first.value == 'Ada' ? 'Grace' : 'Ada';
                last.value = last.value == 'Lovelace' ? 'Hopper' : 'Lovelace';
              }),
              child: const Text('Swap both (batch)'),
            ),
          ]),
        ],
      );
}
