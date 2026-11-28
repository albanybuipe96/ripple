import 'package:material_ui/material_ui.dart';
import 'package:ripple/ripple.dart';

import 'demo_card.dart';

/// The Flutter counter demo: the number is shown in one place and changed
/// from a button somewhere else.
class SignalBuilderDemo extends StatefulWidget {
  /// Creates the demo.
  const SignalBuilderDemo({super.key});

  @override
  State<SignalBuilderDemo> createState() => _SignalBuilderDemoState();
}

class _SignalBuilderDemoState extends State<SignalBuilderDemo> {
  final counter = Signal(0);

  @override
  void dispose() {
    counter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DemoCard(
        title: 'SignalBuilder: show a signal you own',
        note: 'Local owns its signal. SignalBuilder shows one made elsewhere, '
            'so the button below can change it from outside the display.',
        children: [
          SignalBuilder<int>(
            signal: counter,
            builder: (_, c, __) => Text('count: ${c.value}'),
          ),
          FilledButton(
            onPressed: counter.increment,
            child: const Text('Add one, from outside'),
          ),
        ],
      );
}
