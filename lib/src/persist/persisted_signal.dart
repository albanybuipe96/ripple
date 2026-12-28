import 'dart:async';

import 'package:flutter/foundation.dart';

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
///   Unsaved local edits take precedence while dirty or while writes are queued.
/// * Encoding and write failures are reported through [onError]. Failed local
///   values stay pending so a later [flush] can retry them.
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
  int _savedVersion = 0;
  final List<_PendingWrite> _pendingWrites = <_PendingWrite>[];
  bool _closed = false;

  Future<void> _load() async {
    try {
      final text = await store.read(key);
      if (_closed) return;
      // Someone set a value before the read finished: keep theirs.
      // Subscribe before publishing the loaded value: a listener may write
      // synchronously while reacting to it.
      _watching = store.watch(key)?.listen(_external);
      if (version == 0 && text != null) _apply(text);
    } catch (error, stackTrace) {
      _report(error, stackTrace);
    }
  }

  void _apply(String text) {
    try {
      final next = decode(text);
      beginTransition();
      try {
        value = next;
        _applied = version;
        _lastText = text;
      } finally {
        endTransition();
      }
    } catch (error, stackTrace) {
      _report(error, stackTrace);
    }
  }

  void _external(String? text) {
    if (_closed || text == null) return;
    // Store.watch may echo our writes. Every queued write remains identifiable
    // until it completes, rather than comparing with only the newest text.
    if (_pendingWrites.any((write) => write.text == text)) return;
    if (_hasLocalChanges || _pendingWrites.isNotEmpty || text == _lastText) {
      return;
    }
    _apply(text);
  }

  /// Tells [onError]. If that throws too, the new error is reported and goes no
  /// further: it must not break the chain of queued writes.
  void _report(Object error, StackTrace stackTrace) {
    try {
      onError?.call(error, stackTrace);
    } catch (handlerError, handlerStackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: handlerError,
          stack: handlerStackTrace,
          library: 'ripple',
          context: ErrorDescription('while running a PersistedSignal onError'),
        ),
      );
    }
  }

  bool get _hasLocalChanges =>
      version != 0 && version != _applied && version != _savedVersion;

  bool get _hasQueuedCurrentVersion =>
      _pendingWrites.any((write) => write.version == version);

  void _changed() {
    // A value that came from the store does not need saving again.
    if (!_hasLocalChanges || _hasQueuedCurrentVersion) return;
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
    if (_hasLocalChanges && !_hasQueuedCurrentVersion) {
      final String text;
      try {
        text = encode(value);
      } catch (error, stackTrace) {
        _report(error, stackTrace);
        return _writing;
      }
      final write = _PendingWrite(text, version);
      _pendingWrites.add(write);
      _writing = _writing.then((_) async {
        try {
          await store.write(key, write.text);
          _lastText = write.text;
          _savedVersion = write.version;
        } catch (error, stackTrace) {
          // No successful revision is recorded, so flush() can retry.
          _report(error, stackTrace);
        } finally {
          _pendingWrites.remove(write);
        }
      });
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

final class _PendingWrite {
  _PendingWrite(this.text, this.version);

  final String text;
  final int version;
}
