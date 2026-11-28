import 'package:material_ui/material_ui.dart';
import 'package:ripple/ripple.dart';

import 'demo_card.dart';

/// A pretend API call: slow, and every third call fails.
class AsyncDemo extends StatefulWidget {
  /// Creates the demo.
  const AsyncDemo({super.key});

  @override
  State<AsyncDemo> createState() => _AsyncDemoState();
}

class _AsyncDemoState extends State<AsyncDemo> {
  int _calls = 0;
  late final AsyncSignal<String> reply = AsyncSignal<String>(_fetch);

  Future<String> _fetch() async {
    final call = ++_calls;
    await Future<void>.delayed(const Duration(milliseconds: 800));
    if (call % 3 == 0) throw Exception('server said no (call $call)');
    return 'reply number $call';
  }

  @override
  void dispose() {
    reply.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DemoCard(
        title: 'AsyncSignal and Observer.async',
        note: 'Reload: the old reply stays while the new one loads. Every '
            'third call fails. Press Reload twice quickly: only the last '
            'answer counts.',
        children: [
          Observer.async<String>(
            signal: reply,
            loading: (_) => const Text('loading...'),
            data: (_, text) => Text(text),
            error: (_, e, __) => Text('error: $e'),
          ),
          Observer<AsyncState<String>>(
            signal: reply,
            builder: (_, s, __) => Text(s.isLoading ? 'working' : 'idle'),
          ),
          FilledButton(
            onPressed: reply.reload,
            child: const Text('Reload'),
          ),
        ],
      );
}
