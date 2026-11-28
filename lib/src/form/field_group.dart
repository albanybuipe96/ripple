import '../computed.dart';
import '../signal.dart';
import 'field.dart';

/// Several [Field]s that make up one form.
///
/// ```dart
/// final form = FieldGroup([name, email]);
///
/// Observer<bool>(signal: form.isValid, builder: ...)   // enable the button
///
/// form.submit(() => save());   // touches every field; runs save only if valid
/// ```
///
/// Does not own the fields: dispose them yourself, and the group with
/// [dispose].
class FieldGroup {
  /// A group over [fields].
  FieldGroup(List<Field<Object?>> fields)
      : fields = List<Field<Object?>>.of(fields, growable: false);

  /// The fields, in order.
  final List<Field<Object?>> fields;

  Computed<bool>? _valid;
  Computed<bool>? _dirty;

  /// Whether every field passes its validator.
  ReadSignal<bool> get isValid => _valid ??= Computed<bool>(
        [for (final field in fields) field.error],
        () => fields.every((field) => field.error.value == null),
      );

  /// Whether any field differs from its starting value.
  ReadSignal<bool> get isDirty => _dirty ??= Computed<bool>(
        [for (final field in fields) field.isDirty],
        () => fields.any((field) => field.isDirty.value),
      );

  /// The fields that currently have an error.
  List<Field<Object?>> get invalid => [
        for (final field in fields)
          if (field.error.value != null) field,
      ];

  /// Marks every field as touched, so every error shows.
  void touchAll() => Batch.run(() {
        for (final field in fields) {
          field.markTouched();
        }
      });

  /// Touches every field, then runs [onValid] if the form is valid. Returns
  /// whether it was.
  bool submit(void Function() onValid) {
    touchAll();
    if (!isValid.value) return false;
    onValid();
    return true;
  }

  /// Resets every field.
  void reset() => Batch.run(() {
        for (final field in fields) {
          field.reset();
        }
      });

  /// Disposes what the group made (not the fields).
  void dispose() {
    _valid?.dispose();
    _dirty?.dispose();
  }
}
