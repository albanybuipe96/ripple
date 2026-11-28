import 'package:material_ui/material_ui.dart';
import 'package:ripple/ripple.dart';

import 'demo_card.dart';

/// The Flutter counter demo: the number is shown in one place and changed
/// from a button somewhere else.
class LocalSharedDemo extends StatefulWidget {
  /// Creates the demo.
  const LocalSharedDemo({super.key});

  @override
  State<LocalSharedDemo> createState() => _LocalSharedDemoState();
}

class _LocalSharedDemoState extends State<LocalSharedDemo>
    with OwnsSignals<LocalSharedDemo> {
  late final counter = own(Signal(0));

  @override
  Widget build(BuildContext context) => DemoCard(
        title: 'Local.shared: show a signal you own',
        note: 'Local owns its signal. Local.shared shows one made elsewhere, '
            'so the button below changes it from outside the display. The '
            'State disposes it, not the Local.',
        children: [
          Local<int>.shared(
            counter,
            builder: (_, c, __) => Text('count: ${c.value}'),
          ),
          FilledButton(
            onPressed: counter.increment,
            child: const Text('Add one, from outside'),
          ),
        ],
      );
}
