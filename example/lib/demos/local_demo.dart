import 'package:material_ui/material_ui.dart';
import 'package:ripple/ripple.dart';

import 'demo_card.dart';

/// Small pieces of state that live and die with their own widget.
class LocalDemo extends StatelessWidget {
  /// Creates the demo.
  const LocalDemo({super.key});

  @override
  Widget build(BuildContext context) => const DemoCard(
        title: 'Local: state for a small piece of a screen',
        note: 'Each block owns its signal and disposes it when it goes. '
            'No StatefulWidget, no dispose.',
        children: [_Details(), SizedBox(height: 8), _Taps()],
      );
}

class _Details extends StatelessWidget {
  const _Details();

  @override
  Widget build(BuildContext context) => Local<bool>(
        initial: false,
        builder: (context, open, child) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextButton(
              onPressed: open.toggle,
              child: Text(open.value ? 'Hide details' : 'Show details'),
            ),
            if (open.value) child!,
          ],
        ),
        child: const Text('Details that never rebuild (they are the child).'),
      );
}

class _Taps extends StatelessWidget {
  const _Taps();

  @override
  Widget build(BuildContext context) => Local<int>(
        initial: 0,
        builder: (context, taps, child) => Row(children: [
          FilledButton(
            onPressed: taps.increment,
            child: const Text('Tap'),
          ),
          const SizedBox(width: 12),
          Text('tapped ${taps.value} times'),
        ]),
      );
}
