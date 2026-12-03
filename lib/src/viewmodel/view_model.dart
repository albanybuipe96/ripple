import 'package:flutter/foundation.dart';

import '../computed.dart';
import '../owned.dart';
import '../signal.dart';

/// The home of one screen's state and the code that changes it.
///
/// A ViewModel holds signals, exposes them to the UI as read-only
/// `ReadSignal`s, and offers methods for the UI to call. It knows nothing
/// about widgets, so it can be tested as plain Dart.
///
/// ```dart
/// class CounterViewModel extends ViewModel {
///   late final _count = own(Signal(0));
///   ReadSignal<int> get count => _count;
///   void increment() => _count.update((n) => n + 1);
/// }
/// ```
///
/// Everything passed to [own] is disposed with the ViewModel, newest first, so
/// an `Effect` is stopped before the signals it watches are disposed.
/// `ViewModelScope` creates a ViewModel when a screen opens and disposes it
/// when the screen closes.
abstract class ViewModel {
  final Owned _owned = Owned();

  /// Whether [dispose] has been called.
  bool get isDisposed => _owned.isClosed;

  /// Registers [resource] to be disposed with this ViewModel and returns it.
  ///
  /// Accepts anything with a `dispose`: signals, collections, `Computed`,
  /// `AsyncSignal`, `PersistedSignal`, other `ChangeNotifier`s, and an
  /// `Effect`; also a `StreamSubscription` or a `Timer`, which are cancelled.
  ///
  /// Use it in `late final` fields (a plain field initializer cannot call it).
  T own<T extends Object>(T resource) =>
      _owned.add(resource, owner: 'a ViewModel');

  /// Makes a [Signal] holding [value], owned like [own]: disposed with this
  /// ViewModel, newest first. `late final count = signal(0);` is
  /// `late final count = own(Signal(0));`. For a nullable value give the type:
  /// `signal<int?>(null)`.
  Signal<T> signal<T>(
    T value, {
    bool Function(T a, T b)? equals,
    String? label,
  }) =>
      own(Signal<T>(value, equals: equals, label: label));

  /// Makes a [Computed] from [sources], owned like [own]: disposed with this
  /// ViewModel, newest first. It is `own(Computed(sources, compute, ...))`
  /// without the constructor.
  ///
  /// Safe in a `late final` field: a `Computed` is lazy and does nothing until
  /// it is read.
  ///
  /// ```dart
  /// late final ReadSignal<List<Story>> visible = computed(
  ///   [_stories, _sort],
  ///   () => _sorted(_stories.value, _sort.value),
  ///   equals: listEquals,
  /// );
  /// ```
  ///
  /// A function that returns a list or another object builds a new one each
  /// time, which always counts as a change; give [equals] (for example
  /// `listEquals`) to compare by content and skip needless notifications.
  Computed<T> computed<T>(
    List<ReadSignal<Object?>> sources,
    T Function() compute, {
    bool Function(T a, T b)? equals,
    String? label,
  }) =>
      own(Computed<T>(sources, compute, equals: equals, label: label));

  /// Starts an [Effect] on [sources] and owns it, like [own]: it stops when
  /// this ViewModel is disposed, before the signals declared earlier. It is
  /// `own(Effect(sources, run, ...))` without the constructor.
  ///
  /// Call it from the constructor body (or an init method), not from a
  /// `late final` field: a late field only runs when something reads it, so
  /// the effect might never start.
  ///
  /// ```dart
  /// FeedViewModel(this._settings) {
  ///   effect([_settings.category], _reload, immediate: true, label: 'feed');
  /// }
  /// ```
  ///
  /// [run] is not awaited: if it starts async work, wrap it in `unawaited` and
  /// handle that work's errors inside it.
  Effect effect(
    List<Listenable> sources,
    VoidCallback run, {
    bool immediate = false,
    void Function(Object error, StackTrace stackTrace)? onError,
    String? label,
  }) =>
      own(Effect(sources, run,
          immediate: immediate, onError: onError, label: label));

  /// Disposes everything owned, newest first. Safe to call more than once.
  /// Override to add work, and call `super.dispose()`.
  @mustCallSuper
  void dispose() => _owned.disposeAll();
}
