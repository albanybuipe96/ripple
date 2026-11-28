import 'package:flutter/widgets.dart';

import 'signal.dart';

/// A text value that is also a `TextEditingController`, kept in step both
/// ways, so a `TextField` and the rest of the app share one value.
///
/// ```dart
/// final name = TextSignal('Ada');
///
/// TextField(controller: name.controller)
/// Observer<String>(signal: name, builder: (_, v, __) => Text('Hi $v'))
///
/// name.value = '';        // clears the field
/// ```
///
/// Typing changes [value]; setting [value] changes the field and puts the
/// cursor at the end. A change that leaves the text as it was (moving the
/// cursor, selecting) does not notify. [dispose] disposes the controller too.
class TextSignal extends Signal<String> {
  /// Creates a text signal and its controller, starting at [initial].
  // The controller needs the same text, so this cannot be a super parameter.
  // ignore: use_super_parameters
  TextSignal([String initial = '', String? label])
      : controller = TextEditingController(text: initial),
        super(initial, label: label) {
    controller.addListener(_fromController);
    addListener(_fromSignal);
  }

  /// The controller to give to a `TextField`.
  final TextEditingController controller;

  void _fromController() {
    final text = controller.text;
    if (text != value) value = text;
  }

  void _fromSignal() {
    final text = value;
    if (controller.text == text) return;
    controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  @override
  void dispose() {
    controller.removeListener(_fromController);
    controller.dispose();
    super.dispose();
  }
}
