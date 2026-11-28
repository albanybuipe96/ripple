import 'package:material_ui/material_ui.dart';
import 'package:ripple/ripple.dart';

import 'demo_card.dart';

/// A saved counter: many quick taps, one write.
class PersistDemo extends StatefulWidget {
  /// Creates the demo.
  const PersistDemo({super.key});

  @override
  State<PersistDemo> createState() => _PersistDemoState();
}

class _PersistDemoState extends State<PersistDemo> {
  final store = MemoryStore();
  late final PersistedSignal<int> count = PersistedSignal<int>(
    store: store,
    key: 'count',
    initial: 0,
    encode: (v) => '$v',
    decode: int.parse,
    debounce: const Duration(seconds: 1),
  );

  @override
  void dispose() {
    count.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DemoCard(
        title: 'PersistedSignal',
        note: 'Tap fast. The value changes at once; it is saved once, a '
            'second after you stop. (A memory store, so it is gone when the '
            'app closes; a real store keeps it.)',
        children: [
          ObserverAll(
            signals: [count, store.writeCount],
            builder: (_, __) => Text(
              'count ${count.value}, saved ${store.snapshot['count'] ?? '-'}, '
              'writes so far ${store.writes}',
            ),
          ),
          FilledButton(
            onPressed: () => count.update((n) => n + 1),
            child: const Text('+1'),
          ),
        ],
      );
}
