import 'dart:async';

import 'signal.dart';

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
}

/// A load is running. [previous] is the last good data, if any.
final class AsyncLoading<T> extends AsyncState<T> {
  /// Creates the state.
  const AsyncLoading([this.previous]);

  /// The last good data, if any.
  final T? previous;

  @override
  T? get dataOrNull => previous;
}

/// The load finished with [value].
final class AsyncData<T> extends AsyncState<T> {
  /// Creates the state.
  const AsyncData(this.value);

  /// The loaded data.
  final T value;

  @override
  T? get dataOrNull => value;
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
  AsyncState<T> _state;
  int _run = 0;
  bool _closed = false;

  @override
  AsyncState<T> get value => _state;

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

  void _set(AsyncState<T> next) {
    if (_closed) return;
    _state = next;
    changed();
  }

  @override
  void dispose() {
    _closed = true;
    _run++;
    _subscription?.cancel();
    super.dispose();
  }

  @override
  String toString() => 'AsyncSignal${label == null ? '' : '($label)'}($_state)';
}
