import 'package:material_ui/material_ui.dart';
import 'package:ripple/ripple.dart';

import 'demo_card.dart';

/// A resend-code button that waits, driven by a CountdownSignal.
class CountdownDemo extends StatefulWidget {
  /// Creates the demo.
  const CountdownDemo({super.key});

  @override
  State<CountdownDemo> createState() => _CountdownDemoState();
}

class _CountdownDemoState extends State<CountdownDemo> {
  final sent = Signal(0);
  late final CountdownSignal wait = CountdownSignal();

  @override
  void dispose() {
    wait.dispose();
    sent.dispose();
    super.dispose();
  }

  void _send() {
    sent.update((n) => n + 1);
    wait.start(10);
  }

  @override
  Widget build(BuildContext context) => DemoCard(
        title: 'CountdownSignal',
        note: 'Send starts a 10 second wait. Pause and resume keep what is '
            'left; reset stops it. One timer, cancelled when it finishes.',
        children: [
          Observer<int>(
            signal: wait,
            builder: (_, left, __) => FilledButton(
              onPressed: left == 0 ? _send : null,
              child: Text(left == 0 ? 'Send code' : 'Resend in $left s'),
            ),
          ),
          Observer<int>(
            signal: sent,
            builder: (_, n, __) => Text('codes sent: $n'),
          ),
          Row(
            children: [
              TextButton(onPressed: wait.pause, child: const Text('Pause')),
              TextButton(onPressed: wait.resume, child: const Text('Resume')),
              TextButton(onPressed: wait.reset, child: const Text('Reset')),
            ],
          ),
        ],
      );
}
