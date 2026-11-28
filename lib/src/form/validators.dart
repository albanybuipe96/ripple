/// Checks a value and returns an error message, or null if it is fine.
typedef Validator<T> = String? Function(T value);

/// Ready-made [Validator]s. Combine them with [compose].
abstract final class Validators {
  /// Text that is not empty or only spaces.
  static Validator<String> required([String message = 'Required']) =>
      (value) => value.trim().isEmpty ? message : null;

  /// A value that is not null.
  static Validator<T?> notNull<T>([String message = 'Required']) =>
      (value) => value == null ? message : null;

  /// Text of at least [length] characters (empty text fails; add [required]
  /// first to show "Required" for it instead).
  static Validator<String> minLength(int length, [String? message]) =>
      (value) => value.length < length
          ? message ?? 'At least $length characters'
          : null;

  /// Text of at most [length] characters.
  static Validator<String> maxLength(int length, [String? message]) =>
      (value) => value.length > length
          ? message ?? 'At most $length characters'
          : null;

  /// Text that matches [regex].
  static Validator<String> pattern(RegExp regex, String message) =>
      (value) => regex.hasMatch(value) ? null : message;

  /// Runs [validators] in order and returns the first error.
  static Validator<T> compose<T>(List<Validator<T>> validators) {
    final list = List<Validator<T>>.of(validators, growable: false);
    return (value) {
      for (final validator in list) {
        final error = validator(value);
        if (error != null) return error;
      }
      return null;
    };
  }
}
