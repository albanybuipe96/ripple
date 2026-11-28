import 'package:material_ui/material_ui.dart';
import 'package:ripple/ripple.dart';

import 'demo_card.dart';

/// All the state and logic of the card below; no widgets in here.
class ScoreViewModel extends ViewModel {
  late final _home = own(Signal(0));
  late final _away = own(Signal(0));
  late final ReadSignal<String> summary = own(
    combine2<int, int, String>(_home, _away, (h, a) => '$h : $a'),
  );

  ReadSignal<int> get home => _home;
  ReadSignal<int> get away => _away;

  void scoreHome() => _home.update((n) => n + 1);
  void scoreAway() => _away.update((n) => n + 1);
  void reset() => Batch.run(() {
        _home.value = 0;
        _away.value = 0;
      });
}

/// A screen with its own ViewModel: created when it opens, disposed when it
/// closes.
class ViewModelDemo extends StatelessWidget {
  /// Creates the demo.
  const ViewModelDemo({super.key});

  @override
  Widget build(BuildContext context) => ViewModelScope<ScoreViewModel>(
        create: ScoreViewModel.new,
        builder: (context, vm) => DemoCard(
          title: 'ViewModel and ViewModelScope',
          note: 'The widgets only read signals and call methods. The '
              'ViewModel owns the state and is disposed with the screen.',
          children: [
            Observer<String>(
              signal: vm.summary,
              builder: (_, s, __) => Text('score $s'),
            ),
            Row(children: [
              FilledButton(
                onPressed: vm.scoreHome,
                child: const Text('Home'),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: vm.scoreAway,
                child: const Text('Away'),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: vm.reset,
                child: const Text('Reset'),
              ),
            ]),
          ],
        ),
      );
}
