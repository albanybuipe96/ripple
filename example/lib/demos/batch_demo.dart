import 'package:material_ui/material_ui.dart';
import 'package:ripple/ripple.dart';

import 'demo_card.dart';

/// Two changes at once: announced once with a batch, twice without.
class BatchDemo extends StatefulWidget {
  /// Creates the demo.
  const BatchDemo({super.key});

  @override
  State<BatchDemo> createState() => _BatchDemoState();
}

class _BatchDemoState extends State<BatchDemo> {
  final x = Signal(0);
  final y = Signal(0);
  late final sum = combine2<int, int, int>(x, y, (a, b) => a + b);
  final announced = Signal(0);

  @override
  void initState() {
    super.initState();
    sum.addListener(_count);
  }

  void _count() => announced.update((n) => n + 1);

  @override
  void dispose() {
    sum.removeListener(_count);
    sum.dispose();
    x.dispose();
    y.dispose();
    announced.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DemoCard(
        title: 'Batch',
        note: 'x + y = sum. Both change together. Without a batch the sum is '
            'announced twice; with Batch.run, once.',
        children: [
          Observer<int>(
            signal: sum,
            builder: (_, v, __) => Text('sum = $v'),
          ),
          Observer<int>(
            signal: announced,
            builder: (_, n, __) => Text('announced $n times'),
          ),
          Row(children: [
            FilledButton(
              onPressed: () {
                x.update((n) => n + 1);
                y.update((n) => n + 1);
              },
              child: const Text('Both +1'),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: () => Batch.run(() {
                x.update((n) => n + 1);
                y.update((n) => n + 1);
              }),
              child: const Text('Both +1 (batch)'),
            ),
          ]),
        ],
      );
}
