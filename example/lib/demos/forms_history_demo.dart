import 'package:material_ui/material_ui.dart';
import 'package:ripple/ripple.dart';

import 'demo_card.dart';

/// A small form built from Field and FieldGroup, and a note with undo/redo.
class FormsHistoryDemo extends StatefulWidget {
  /// Creates the demo.
  const FormsHistoryDemo({super.key});

  @override
  State<FormsHistoryDemo> createState() => _FormsHistoryDemoState();
}

class _FormsHistoryDemoState extends State<FormsHistoryDemo> {
  final name = Field<String>.of('', validator: Validators.required());
  final email = Field<String>.of(
    '',
    validator: Validators.compose([
      Validators.required(),
      Validators.pattern(RegExp(r'^\S+@\S+\.\S+$'), 'Not an email'),
    ]),
  );
  late final FieldGroup form = FieldGroup([name, email]);
  final status = Signal('Not submitted');
  final note = HistorySignal<String>('', coalesce: const Duration(seconds: 1));
  final controller = TextEditingController();

  @override
  void dispose() {
    form.dispose();
    name.dispose();
    email.dispose();
    status.dispose();
    note.dispose();
    controller.dispose();
    super.dispose();
  }

  void _submit() {
    final ok = form.submit(() {});
    status.value = ok ? 'Submitted ${name.value}' : 'Fix the errors above';
  }

  void _step(bool Function() move) {
    if (move()) controller.text = note.value;
  }

  Widget _input(String label, Field<String> field) => Observer<String?>(
        signal: field.visibleError,
        builder: (_, error, __) => TextField(
          decoration: InputDecoration(labelText: label, errorText: error),
          onChanged: (v) => field.value = v,
          onEditingComplete: field.markTouched,
          onTapOutside: (_) => field.markTouched(),
        ),
      );

  @override
  Widget build(BuildContext context) => DemoCard(
        title: 'Forms and undo',
        note: 'Errors show once a field is touched (tap outside it) or on '
            'submit. The note groups quick typing into one undo step.',
        children: [
          _input('Name', name),
          _input('Email', email),
          Row(
            children: [
              Observer<bool>(
                signal: form.isValid,
                builder: (_, ok, __) => FilledButton(
                  onPressed: _submit,
                  child: Text(ok ? 'Submit' : 'Submit (invalid)'),
                ),
              ),
              const SizedBox(width: 12),
              Observer<String>(
                signal: status,
                builder: (_, s, __) => Text(s),
              ),
            ],
          ),
          const Divider(),
          TextField(
            controller: controller,
            decoration: const InputDecoration(labelText: 'Note'),
            onChanged: (v) => note.value = v,
          ),
          Row(
            children: [
              Observer<bool>(
                signal: note.canUndo,
                builder: (_, can, __) => TextButton(
                  onPressed: can ? () => _step(note.undo) : null,
                  child: const Text('Undo'),
                ),
              ),
              Observer<bool>(
                signal: note.canRedo,
                builder: (_, can, __) => TextButton(
                  onPressed: can ? () => _step(note.redo) : null,
                  child: const Text('Redo'),
                ),
              ),
            ],
          ),
        ],
      );
}
