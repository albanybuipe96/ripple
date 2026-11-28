import 'package:material_ui/material_ui.dart';
import 'package:ripple/ripple.dart';

import 'demo_card.dart';

/// AnimatedSignal eases a box to a new size; AnimationSignal pulses a dot.
class AnimationDemo extends StatefulWidget {
  /// Creates the demo.
  const AnimationDemo({super.key});

  @override
  State<AnimationDemo> createState() => _AnimationDemoState();
}

class _AnimationDemoState extends State<AnimationDemo>
    with OwnsSignals<AnimationDemo> {
  late final size = signal(60.0);
  late final shown = own(
    size.animated(const Duration(milliseconds: 300), curve: Curves.easeOut),
  );
  late final pulse = own(
    AnimationSignal(duration: const Duration(milliseconds: 800)),
  );

  @override
  Widget build(BuildContext context) => DemoCard(
        title: 'Animation: AnimatedSignal and AnimationSignal',
        note: 'The size jumps; the box follows it with an eased glide. The '
            'dot pulses from an AnimationSignal with no TickerProvider. '
            'Both tick only while moving.',
        children: [
          Observer<double>(
            signal: shown,
            builder: (_, s, __) => Container(
              width: s,
              height: s,
              color: Colors.teal,
            ),
          ),
          Row(
            children: [
              TextButton(
                onPressed: () => size.value = 60,
                child: const Text('Small'),
              ),
              TextButton(
                onPressed: () => size.value = 160,
                child: const Text('Large'),
              ),
              const SizedBox(width: 16),
              TextButton(
                onPressed: () => pulse.repeat(reverse: true),
                child: const Text('Pulse'),
              ),
              TextButton(onPressed: pulse.reset, child: const Text('Stop')),
            ],
          ),
          Observer<double>(
            signal: pulse,
            builder: (_, t, __) => Opacity(
              opacity: 0.3 + 0.7 * t,
              child: const Icon(Icons.circle, color: Colors.teal),
            ),
          ),
        ],
      );
}
