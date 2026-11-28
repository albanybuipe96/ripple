import 'package:material_ui/material_ui.dart';
import 'package:ripple/ripple.dart';

import 'demo_card.dart';

/// A value that changes often, and a label made from it that changes rarely.
class ZoomDemo extends StatefulWidget {
  /// Creates the demo.
  const ZoomDemo({super.key});

  @override
  State<ZoomDemo> createState() => _ZoomDemoState();
}

class _ZoomDemoState extends State<ZoomDemo> {
  final zoom = Signal(1.0);
  late final label = zoom.select((z) => '${(z * 10).round() * 10}%');
  final builtBox = BuildCount();
  final builtLabel = BuildCount();

  @override
  void dispose() {
    label.dispose();
    zoom.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DemoCard(
        title: 'select: a label that changes rarely',
        note: 'Drag the slider. The box follows every step; the label (rounded '
            'to 10%) is built again only when its text changes.',
        children: [
          Observer<double>(
            signal: zoom,
            builder: (_, z, __) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Slider(
                  value: z,
                  min: 0.5,
                  max: 3,
                  onChanged: (v) => zoom.value = v,
                ),
                Text('box built ${builtBox.hit()}x'),
                Transform.scale(
                  scale: z,
                  child: const SizedBox(
                    width: 40,
                    height: 40,
                    child: ColoredBox(color: Colors.teal),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Observer<String>(
            signal: label,
            builder: (_, t, __) =>
                Text('$t  (label built ${builtLabel.hit()}x)'),
          ),
        ],
      );
}
