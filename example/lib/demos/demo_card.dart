import 'package:material_ui/material_ui.dart';

/// Counts how many times something has been built.
class BuildCount {
  /// The number of builds so far.
  int n = 0;

  /// Counts one build and returns the new total.
  int hit() => ++n;
}

/// A titled card around a demo.
class DemoCard extends StatelessWidget {
  /// Creates a card.
  const DemoCard({
    super.key,
    required this.title,
    required this.note,
    required this.children,
  });

  /// The card's heading.
  final String title;

  /// What to look for.
  final String note;

  /// The demo itself.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: 16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(note, style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 12),
              ...children,
            ],
          ),
        ),
      );
}
