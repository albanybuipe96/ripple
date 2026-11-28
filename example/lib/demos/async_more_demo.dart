import 'package:material_ui/material_ui.dart';
import 'package:ripple/ripple.dart';

import 'demo_card.dart';

/// A page that reloads when its number changes, and a save that cannot be
/// double-tapped.
class AsyncMoreDemo extends StatefulWidget {
  /// Creates the demo.
  const AsyncMoreDemo({super.key});

  @override
  State<AsyncMoreDemo> createState() => _AsyncMoreDemoState();
}

class _AsyncMoreDemoState extends State<AsyncMoreDemo> with OwnsSignals {
  late final page = own(Signal(1));
  late final content = own(
    AsyncSignal<String>.watching(
      [page],
      () async {
        final n = page.value;
        await Future<void>.delayed(const Duration(milliseconds: 600));
        return 'page $n of the results';
      },
      debounce: const Duration(milliseconds: 400),
    ),
  );
  late final save = own(
    AsyncAction<String>(() async {
      await Future<void>.delayed(const Duration(seconds: 1));
      return 'saved page ${page.value}';
    }),
  );

  @override
  Widget build(BuildContext context) => DemoCard(
        title: 'AsyncSignal.watching and AsyncAction',
        note: 'Tap + or - quickly: it loads once, 400 ms after you stop, and '
            'an older answer never wins. Tap Save twice: it runs once.',
        children: [
          Observer.async<String>(
            signal: content,
            loading: (_) => const Text('loading...'),
            data: (_, text) => Text(text),
            error: (_, e, __) => Text('error: $e'),
          ),
          Row(children: [
            OutlinedButton(
              onPressed: page.decrement,
              child: const Text('-'),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: page.increment,
              child: const Text('+'),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: save.run,
              child: Observer.async<String>(
                signal: save,
                idle: (_) => const Text('Save'),
                loading: (_) => const Text('Saving...'),
                data: (_, text) => Text(text),
                error: (_, e, __) => const Text('Failed'),
              ),
            ),
          ]),
        ],
      );
}
