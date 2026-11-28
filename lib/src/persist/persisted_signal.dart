import 'dart:async';

import '../signal.dart';
import 'codecs.dart';
import 'store.dart';

/// A [Signal] that keeps its value in a [Store].
///
/// ```dart
/// final zoom = PersistedSignal<double>(
///   store: store,
///   key: 'zoom',
///   initial: 1.0,
///   encode: (v) => '$v',
///   decode: double.parse,
/// );
/// ```
///
/// * Starts with [initial] and replaces it with the stored value as soon as
///   that has been read ([ready] completes then). A value set before that
///   wins over the stored one.
/// * Writes are debounced: a burst of changes (a slider) is saved once, after
///   [debounce] without a change. With [Duration.zero] every change is saved
///   at once. [flush] saves now, and [dispose] saves anything pending.
/// * Several changes inside one `Batch` count as one change.
/// * If the store can `watch`, changes made elsewhere update the signal.
/// * A stored text that [decode] cannot read is ignored (see [onError]).
class PersistedSignal<T> extends Signal<T> {
  /// Creates a signal saved under [key] in [store].
  PersistedSignal({
    required this.store,
    required this.key,
    required T initial,
    required this.encode,
    required this.decode,
    this.debounce = const Duration(milliseconds: 300),
    this.onError,
    super.equals,
    super.label,
  }) : super(initial) {
    addListener(_changed);
    ready = _load();
  }

  /// Like the main constructor, with [encode] and [decode] taken from [codec]:
  ///
  /// ```dart
  /// final zoom = PersistedSignal<double>.withCodec(
  ///   store: store,
  ///   key: 'zoom',
  ///   initial: 1.0,
  ///   codec: Codecs.number,
  /// );
  /// ```
  PersistedSignal.withCodec({
    required Store store,
    required String key,
    required T initial,
    required TextCodec<T> codec,
    Duration debounce = const Duration(milliseconds: 300),
    void Function(Object error, StackTrace stackTrace)? onError,
    bool Function(T a, T b)? equals,
    String? label,
  }) : this(
          store: store,
          key: key,
          initial: initial,
          encode: codec.encode,
          decode: codec.decode,
          debounce: debounce,
          onError: onError,
          equals: equals,
          label: label,
        );

  /// Where the value is kept.
  final Store store;

  /// The key it is kept under.
  final String key;

  /// Turns a value into text.
  final String Function(T value) encode;

  /// Turns text back into a value; may throw on text it cannot read.
  final T Function(String text) decode;

  /// How long to wait after a change before saving.
  final Duration debounce;

  /// Told about load, decode and save failures. They never reach the caller.
  final void Function(Object error, StackTrace stackTrace)? onError;

  /// Completes when the stored value has been read and applied.
  late final Future<void> ready;

  Timer? _timer;
  StreamSubscription<String?>? _watching;
  Future<void> _writing = Future<void>.value();
  int _applied = -1;
  String? _lastText;
  bool _dirty = false;
  bool _applying = false;
  bool _closed = false;

  Future<void> _load() async {
    try {
      final text = await store.read(key);
      if (_closed) return;
      // Someone set a value before the read finished: keep theirs.
      if (version == 0 && text != null) _apply(text);
      _lastText = text;
      _watching = store.watch(key)?.listen(_external);
    } catch (error, stackTrace) {
      onError?.call(error, stackTrace);
    }
  }

  void _apply(String text) {
    try {
      final next = decode(text);
      _applying = true;
      value = next;
      _applied = version;
    } catch (error, stackTrace) {
      onError?.call(error, stackTrace);
    } finally {
      _applying = false;
    }
  }

  void _external(String? text) {
    if (_closed || text == null || text == _lastText) return;
    _lastText = text;
    _apply(text);
  }

  void _changed() {
    // A value that came from the store does not need saving again.
    if (_applying || version == _applied) return;
    _dirty = true;
    _timer?.cancel();
    if (debounce == Duration.zero) {
      unawaited(flush());
    } else {
      _timer = Timer(debounce, () => unawaited(flush()));
    }
  }

  /// Saves the current value now, if it has changed since the last save.
  /// Completes when the write is done.
  Future<void> flush() {
    _timer?.cancel();
    _timer = null;
    if (_dirty) {
      _dirty = false;
      final text = encode(value);
      _lastText = text;
      _writing = _writing.then((_) => store.write(key, text)).catchError(
        (Object error, StackTrace stackTrace) {
          onError?.call(error, stackTrace);
        },
      );
    }
    return _writing;
  }

  @override
  void dispose() {
    if (!_closed) {
      _closed = true;
      unawaited(flush());
      unawaited(_watching?.cancel());
    }
    super.dispose();
  }
}
