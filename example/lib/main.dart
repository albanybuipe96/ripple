import 'package:material_ui/material_ui.dart';

import 'demos/all_demo.dart';
import 'demos/animation_demo.dart';
import 'demos/async_demo.dart';
import 'demos/async_more_demo.dart';
import 'demos/batch_demo.dart';
import 'demos/countdown_demo.dart';
import 'demos/counter_demo.dart';
import 'demos/forms_history_demo.dart';
import 'demos/four_more_demo.dart';
import 'demos/list_demo.dart';
import 'demos/local_demo.dart';
import 'demos/local_shared_demo.dart';
import 'demos/persist_demo.dart';
import 'demos/viewmodel_demo.dart';
import 'demos/zoom_demo.dart';

void main() => runApp(const ExampleApp());

/// The example app: one card per feature.
class ExampleApp extends StatelessWidget {
  /// Creates the app.
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'ripple example',
        theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
        home: Scaffold(
          appBar: AppBar(title: const Text('ripple')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: const [
              CounterDemo(),
              ZoomDemo(),
              BatchDemo(),
              ListDemo(),
              LocalDemo(),
              LocalSharedDemo(),
              AllDemo(),
              AsyncDemo(),
              AsyncMoreDemo(),
              FourMoreDemo(),
              PersistDemo(),
              ViewModelDemo(),
              FormsHistoryDemo(),
              CountdownDemo(),
              AnimationDemo(),
            ],
          ),
        ),
      );
}
