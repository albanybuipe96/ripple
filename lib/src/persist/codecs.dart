import 'dart:convert';

/// A pair of functions that turn a value into text and back, for a
/// `PersistedSignal` (see `PersistedSignal.withCodec`).
class TextCodec<T> {
  /// Creates a codec from [encode] and [decode].
  const TextCodec({required this.encode, required this.decode});

  /// Turns a value into text.
  final String Function(T value) encode;

  /// Turns text back into a value; throws on text it cannot read.
  final T Function(String text) decode;
}

/// Ready-made [TextCodec]s.
abstract final class Codecs {
  /// Whole numbers.
  static const TextCodec<int> integer = TextCodec<int>(
    encode: _toText,
    decode: int.parse,
  );

  /// Decimal numbers.
  static const TextCodec<double> number = TextCodec<double>(
    encode: _toText,
    decode: double.parse,
  );

  /// True or false.
  static const TextCodec<bool> boolean = TextCodec<bool>(
    encode: _toText,
    decode: _toBool,
  );

  /// Text as it is.
  static const TextCodec<String> string = TextCodec<String>(
    encode: _same,
    decode: _same,
  );

  /// An enum, saved by name, so reordering its values later is safe. Text
  /// that names no value throws, and `PersistedSignal` then keeps its initial
  /// value.
  static TextCodec<E> enumName<E extends Enum>(List<E> values) =>
      TextCodec<E>(encode: (value) => value.name, decode: values.byName);

  /// Anything that converts to and from JSON.
  ///
  /// ```dart
  /// Codecs.json<Settings>(Settings.fromJson, (s) => s.toJson())
  /// ```
  static TextCodec<T> json<T>(
    T Function(Object? json) fromJson,
    Object? Function(T value) toJson,
  ) =>
      TextCodec<T>(
        encode: (value) => jsonEncode(toJson(value)),
        decode: (text) => fromJson(jsonDecode(text)),
      );

  static String _toText(Object value) => '$value';

  static String _same(String value) => value;

  static bool _toBool(String text) {
    if (text == 'true') return true;
    if (text == 'false') return false;
    throw FormatException('not a bool', text);
  }
}
