import 'dart:async';

import 'package:flutter/foundation.dart';

import 'signal.dart';

/// Follows [source] but only settles on a value once [source] has been quiet
/// for [delay]. Made by `source.debounced(delay)`.
///
/// Listens to the source from the start, so call [dispose] (or give it to
/// `ViewModel.own` / `OwnsSignals.own`).
class DebouncedSignal<T> extends BatchedNotifier implements ReadSignal<T> {
  /// Follows [source].
  DebouncedSignal(this.source, this.delay) : _value = source.value {
    source.addListener(_onSource);
  }

  /// What is followed.
  final ValueListenable<T> source;

  /// How long [source] must stay unchanged.
  final Duration delay;

  T _value;
  Timer? _timer;

  @override
  T get value => _value;

  void _onSource() {
    _timer?.cancel();
    _timer = Timer(delay, _settle);
  }

  void _settle() {
    final next = source.value;
    if (next == _value) return;
    _value = next;
    changed();
  }

  @override
  void dispose() {
    source.removeListener(_onSource);
    _timer?.cancel();
    super.dispose();
  }
}

/// Follows [source] but changes at most once every [interval]: the first
/// change goes through at once, later ones inside the interval are held and
/// the latest is applied when it ends. Made by `source.throttled(interval)`.
///
/// Listens to the source from the start, so call [dispose] (or give it to
/// `ViewModel.own` / `OwnsSignals.own`).
class ThrottledSignal<T> extends BatchedNotifier implements ReadSignal<T> {
  /// Follows [source].
  ThrottledSignal(this.source, this.interval) : _value = source.value {
    source.addListener(_onSource);
  }

  /// What is followed.
  final ValueListenable<T> source;

  /// The shortest time between two changes.
  final Duration interval;

  T _value;
  Timer? _window;
  bool _pending = false;

  @override
  T get value => _value;

  void _onSource() {
    if (_window == null) {
      _apply();
      _window = Timer(interval, _windowEnded);
    } else {
      _pending = true;
    }
  }

  void _windowEnded() {
    if (_pending) {
      _pending = false;
      _apply();
      _window = Timer(interval, _windowEnded);
    } else {
      _window = null;
    }
  }

  void _apply() {
    final next = source.value;
    if (next == _value) return;
    _value = next;
    changed();
  }

  @override
  void dispose() {
    source.removeListener(_onSource);
    _window?.cancel();
    super.dispose();
  }
}

/// `debounced` and `throttled` for any signal or `ValueNotifier`.
extension FollowSlowly<T> on ValueListenable<T> {
  /// A signal that settles once this one has been quiet for [delay]: for a
  /// search box that should not filter on every key.
  DebouncedSignal<T> debounced(Duration delay) =>
      DebouncedSignal<T>(this, delay);

  /// A signal that changes at most once every [interval]: for a slider or a
  /// scroll position that should not drive expensive work on every tick.
  ThrottledSignal<T> throttled(Duration interval) =>
      ThrottledSignal<T>(this, interval);
}
