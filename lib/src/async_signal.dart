import 'dart:async';

import 'package:flutter/foundation.dart';

import 'debug.dart';
import 'signal.dart';
import 'tracking.dart';

/// Where an [AsyncSignal] stands: not started, loading, done or failed.
///
/// Loading and failed states carry the last good data, if there was any, so a
/// screen can keep showing it while it refreshes.
sealed class AsyncState<T> {
  const AsyncState();

  /// The data this state holds or last had; null if there never was any.
  T? get dataOrNull;

  /// True while a load is running.
  bool get isLoading => this is AsyncLoading<T>;

  /// True after a failed load.
  bool get hasError => this is AsyncFailure<T>;
}

/// A load that has not been started.
final class AsyncIdle<T> extends AsyncState<T> {
  /// Creates the state.
  const AsyncIdle();

  @override
  T? get dataOrNull => null;

  @override
  String toString() => 'idle';
}

/// A load is running. [previous] is the last good data, if any.
final class AsyncLoading<T> extends AsyncState<T> {
  /// Creates the state.
  const AsyncLoading([this.previous]);

  /// The last good data, if any.
  final T? previous;

  @override
  T? get dataOrNull => previous;

  @override
  String toString() => 'loading';
}

/// The load finished with [value].
final class AsyncData<T> extends AsyncState<T> {
  /// Creates the state.
  const AsyncData(this.value);

  /// The loaded data.
  final T value;

  @override
  T? get dataOrNull => value;

  @override
  String toString() => 'data($value)';
}

/// The load failed. [previous] is the last good data, if any.
final class AsyncFailure<T> extends AsyncState<T> {
  /// Creates the state.
  const AsyncFailure(this.error, this.stackTrace, [this.previous]);

  /// What was thrown.
  final Object error;

  /// Where it was thrown.
  final StackTrace stackTrace;

  /// The last good data, if any.
  final T? previous;

  @override
  T? get dataOrNull => previous;

  @override
  String toString() => 'failure($error)';
}

/// The state of a load (an API call, a read from storage) or of a stream.
///
/// ```dart
/// final user = AsyncSignal(() => api.fetchUser());
/// ...
/// Observer.async<User>(
///   signal: user,
///   data: (_, u) => Text(u.name),
///   loading: (_) => const CircularProgressIndicator(),
///   error: (_, e, __) => Text('$e'),
/// )
/// ```
///
/// * [reload] runs the load again; the previous data stays in the state while
///   it runs.
/// * If a reload starts before the last one finished, the old result is
///   ignored, so a slow early answer never overwrites a newer one.
/// * After [dispose], late results are dropped.
class AsyncSignal<T> extends BatchedNotifier
    implements ReadSignal<AsyncState<T>> {
  /// A signal for the result of [load]. It starts loading straight away
  /// unless [autoLoad] is false, in which case call [reload] when needed.
  AsyncSignal(Future<T> Function() load, {bool autoLoad = true, this.label})
      : _load = load,
        _state = AsyncIdle<T>() {
    if (autoLoad) reload();
  }

  /// A signal that loads again whenever one of [sources] changes: search as
  /// you type, "the user with this id", a page number.
  ///
  /// [load] reads what it needs from the sources itself:
  ///
  /// ```dart
  /// final results = AsyncSignal.watching(
  ///   [query],
  ///   () => api.search(query.value),
  ///   debounce: const Duration(milliseconds: 300),
  /// );
  /// ```
  ///
  /// With [debounce], the load waits until the sources have been quiet for
  /// that long. Sources changed together in a `Batch` cause one load. A load
  /// that was started earlier and is still running is ignored once a newer
  /// one starts. Starts loading now unless [autoLoad] is false.
  AsyncSignal.watching(
    List<Listenable> sources,
    Future<T> Function() load, {
    Duration debounce = Duration.zero,
    bool autoLoad = true,
    this.label,
  })  : _load = load,
        _state = AsyncIdle<T>() {
    _effect = Effect(sources, () => _sourcesChanged(debounce));
    if (autoLoad) reload();
  }

  /// A signal that follows [stream]: loading until the first event, then
  /// data for each event, and a failure for each error (the stream carries
  /// on). The subscription ends on [dispose].
  AsyncSignal.fromStream(Stream<T> stream, {this.label})
      : _load = null,
        _state = AsyncLoading<T>() {
    _subscription = stream.listen(
      (value) => _set(AsyncData<T>(value)),
      onError: (Object error, StackTrace stackTrace) =>
          _set(AsyncFailure<T>(error, stackTrace, _state.dataOrNull)),
    );
  }

  /// A name for debugging.
  final String? label;

  final Future<T> Function()? _load;
  StreamSubscription<T>? _subscription;
  Effect? _effect;
  Timer? _timer;
  AsyncState<T> _state;
  int _run = 0;
  bool _closed = false;

  @override
  AsyncState<T> get value {
    if (kDebugMode) Tracking.read(this);
    return _state;
  }

  /// The loaded data, or the last good data while reloading; null if none.
  T? get data => _state.dataOrNull;

  /// Runs the load again. Completes when this run is done (also when its
  /// result was ignored). Does nothing for a stream signal.
  Future<void> reload() {
    final load = _load;
    if (load == null || _closed) return Future<void>.value();
    final run = ++_run;
    if (_state is! AsyncLoading<T>) _set(AsyncLoading<T>(_state.dataOrNull));
    return _finish(load, run);
  }

  Future<void> _finish(Future<T> Function() load, int run) async {
    try {
      final result = await load();
      if (run != _run || _closed) return;
      _set(AsyncData<T>(result));
    } catch (error, stackTrace) {
      if (run != _run || _closed) return;
      _set(AsyncFailure<T>(error, stackTrace, _state.dataOrNull));
    }
  }

  /// Sets the data by hand (for example after saving), and drops the result
  /// of any load still running.
  void setData(T next) {
    _run++;
    _set(AsyncData<T>(next));
  }

  void _sourcesChanged(Duration debounce) {
    if (debounce == Duration.zero) {
      unawaited(reload());
      return;
    }
    _timer?.cancel();
    _timer = Timer(debounce, () => unawaited(reload()));
  }

  void _set(AsyncState<T> next) {
    if (_closed) return;
    _state = next;
    if (kDebugMode) {
      Ripple.observer?.onAsync(Ripple.nameOf(this, label), next);
    }
    changed();
  }

  @override
  void dispose() {
    _closed = true;
    _run++;
    _subscription?.cancel();
    _effect?.dispose();
    _timer?.cancel();
    super.dispose();
  }

  @override
  String toString() => 'AsyncSignal${label == null ? '' : '($label)'}($_state)';
}

/// Something the user does (save, send, delete), as opposed to something that
/// is loaded: it has a running state, a result and an error, and ignores a
/// second tap while it is running.
///
/// ```dart
/// final save = AsyncAction(() => api.save(form.value));
///
/// FilledButton(
///   onPressed: save.isRunning ? null : save.run,
///   child: Observer.async<void>(
///     signal: save,
///     idle: (_) => const Text('Save'),
///     loading: (_) => const Text('Saving...'),
///     data: (_, __) => const Text('Saved'),
///     error: (_, e, __) => Text('Failed: $e'),
///   ),
/// )
/// ```
///
/// It is an [AsyncSignal] that does not run by itself: idle until [run],
/// loading while running, then data or failure. Errors are kept in the state,
/// not thrown, so a button handler needs no try/catch.
class AsyncAction<T> extends AsyncSignal<T> {
  /// Creates an action that runs [body] each time [run] is called.
  AsyncAction(super.body, {super.label}) : super(autoLoad: false);

  Future<AsyncState<T>>? _inFlight;

  /// True while the body is running.
  bool get isRunning => value.isLoading;

  /// Runs the body and completes with the final state (data or failure).
  ///
  /// While it is already running, does not run it again and completes when
  /// the running one does.
  Future<AsyncState<T>> run() {
    final running = _inFlight;
    if (running != null) return running;
    final completion = Completer<AsyncState<T>>();
    _inFlight = completion.future;
    unawaited(_completeRun(completion));
    return completion.future;
  }

  Future<void> _completeRun(Completer<AsyncState<T>> completion) async {
    try {
      await reload();
      _inFlight = null;
      completion.complete(value);
    } catch (error, stackTrace) {
      _inFlight = null;
      completion.completeError(error, stackTrace);
    }
  }

  /// Goes back to idle and forgets the last result and error. A run that is
  /// still going finishes without changing the state.
  void reset() {
    _run++;
    _set(AsyncIdle<T>());
  }
}
