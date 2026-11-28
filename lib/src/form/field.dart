import '../computed.dart';
import '../signal.dart';
import 'validators.dart';

/// One input of a form: its value, its error, and whether the user has
/// touched or changed it.
///
/// ```dart
/// final email = Field<String>.of(
///   '',
///   validator: Validators.compose([
///     Validators.required(),
///     Validators.pattern(RegExp(r'^\S+@\S+$'), 'Not an email'),
///   ]),
/// );
///
/// TextField(onChanged: (v) => email.value = v)
/// Observer<String?>(signal: email.visibleError, builder: (_, e, __) => ...)
/// ```
///
/// Everything beyond the value is made on first use and runs only while
/// something listens, so a field you never ask for errors costs a `Signal`.
/// The validator runs when its result is read, not on every keystroke.
class Field<T> {
  /// A field over an existing [signal] (a `TextSignal`, a `PersistedSignal`).
  /// The field does not dispose it.
  Field(this.signal, {this.validator})
      : initial = signal.value,
        _owns = false;

  /// A field that makes and owns its signal, starting at [initial].
  Field.of(this.initial, {this.validator, bool Function(T a, T b)? equals})
      : signal = Signal<T>(initial, equals: equals),
        _owns = true;

  /// The value.
  final Signal<T> signal;

  /// The value the field started with; [reset] goes back to it.
  final T initial;

  /// Returns an error message for a value, or null. Null means no checks.
  final Validator<T>? validator;

  final bool _owns;
  Computed<String?>? _error;
  Computed<bool>? _valid;
  Computed<bool>? _dirty;
  Signal<bool>? _touched;
  ReadSignal<String?>? _visible;

  /// The current value.
  T get value => signal.value;

  set value(T next) => signal.value = next;

  /// The error for the current value, or null. Always up to date.
  ReadSignal<String?> get error => _error ??= Computed<String?>(
        [signal],
        () => validator?.call(signal.value),
      );

  /// Whether the current value passes the validator.
  ReadSignal<bool> get isValid =>
      _valid ??= Computed<bool>([error], () => error.value == null);

  /// Whether the value differs (`!=`) from [initial].
  ReadSignal<bool> get isDirty =>
      _dirty ??= Computed<bool>([signal], () => signal.value != initial);

  /// Whether the user has touched the field: set it with [markTouched], for
  /// example when it loses focus or the form is submitted.
  ReadSignal<bool> get touched => _touchedSignal;

  Signal<bool> get _touchedSignal => _touched ??= Signal<bool>(false);

  /// The error, but only once the field has been touched: what to show under
  /// the input so it does not shout before the user has typed anything.
  ReadSignal<String?> get visibleError => _visible ??= combine2<String?, bool,
          String?>(error, touched, (e, t) => t ? e : null);

  /// Marks the field as touched.
  void markTouched() => _touchedSignal.value = true;

  /// Goes back to [initial] and clears touched.
  void reset() => Batch.run(() {
        signal.value = initial;
        _touched?.value = false;
      });

  /// Disposes what the field made, and its signal if it made it.
  void dispose() {
    (_visible as Computed<String?>?)?.dispose();
    _valid?.dispose();
    _error?.dispose();
    _dirty?.dispose();
    _touched?.dispose();
    if (_owns) signal.dispose();
  }
}
