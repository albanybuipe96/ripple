import 'package:material_ui/material_ui.dart';
import 'package:ripple/ripple.dart';

import 'demo_card.dart';

/// Two counters: pressing one rebuilds only its own text.
class CounterDemo extends StatefulWidget {
  /// Creates the demo.
  const CounterDemo({super.key});

  @override
  State<CounterDemo> createState() => _CounterDemoState();
}

class _CounterDemoState extends State<CounterDemo> {
  final a = Signal(0);
  final b = Signal(0);
  final builtA = BuildCount();
  final builtB = BuildCount();
  final builtCard = BuildCount();

  @override
  void dispose() {
    a.dispose();
    b.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DemoCard(
        title: 'Two counters',
        note: 'Press A: only the A line is built again. '
            'The card itself is built once, ever.',
        children: [
          Text('this card built ${builtCard.hit()}x'),
          Observer<int>(
            signal: a,
            builder: (_, v, __) => Text('A = $v  (built ${builtA.hit()}x)'),
          ),
          Observer<int>(
            signal: b,
            builder: (_, v, __) => Text('B = $v  (built ${builtB.hit()}x)'),
          ),
          Row(children: [
            FilledButton(
              onPressed: () => a.update((n) => n + 1),
              child: const Text('A +1'),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: () => b.update((n) => n + 1),
              child: const Text('B +1'),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: () => a.value = a.value,
              child: const Text('A = same'),
            ),
          ]),
        ],
      );
}
