import 'package:material_ui/material_ui.dart';
import 'package:ripple/ripple.dart';

import 'demo_card.dart';

/// A text field bound to a signal, and a debounced copy of it.
class FourMoreDemo extends StatefulWidget {
  /// Creates the demo.
  const FourMoreDemo({super.key});

  @override
  State<FourMoreDemo> createState() => _FourMoreDemoState();
}

class _FourMoreDemoState extends State<FourMoreDemo> with OwnsSignals {
  late final text = own(TextSignal());
  late final settled = own(text.debounced(const Duration(milliseconds: 500)));
  final builtLive = BuildCount();
  final builtSettled = BuildCount();

  @override
  Widget build(BuildContext context) => DemoCard(
        title: 'TextSignal and debounced',
        note: 'Type quickly. The first line follows every key; the second '
            'settles 500 ms after you stop, so a filter or a search can use '
            'it without running on every key. The buttons set the field from '
            'the signal.',
        children: [
          TextField(controller: text.controller),
          Observer<String>(
            signal: text,
            builder: (_, v, __) =>
                Text('live: "$v" (built ${builtLive.hit()}x)'),
          ),
          Observer<String>(
            signal: settled,
            builder: (_, v, __) =>
                Text('settled: "$v" (built ${builtSettled.hit()}x)'),
          ),
          Row(children: [
            OutlinedButton(
              onPressed: () => text.value = 'ripple',
              child: const Text('Fill'),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: () => text.value = '',
              child: const Text('Clear'),
            ),
          ]),
        ],
      );
}
