import 'package:flutter/foundation.dart';

import 'debug.dart';
import 'tracking.dart';

/// Something with a current value that can be listened to.
///
/// Implemented by [Signal] and `Computed`. [Observer] and the derived values
/// accept any [ReadSignal].
abstract interface class ReadSignal<T> implements ValueListenable<T> {
  /// Counts the changes this value has had. Derived values compare versions
  /// to find out cheaply whether they need to recompute.
  int get version;
}

/// The part of [Signal] that collections share: a version number and
/// notifications that wait for the end of a [Batch].
///
/// Not exported from `package:ripple/ripple.dart`.
abstract class BatchedNotifier extends ChangeNotifier {
  int _version = 0;
  bool _queued = false;
  bool _disposed = false;

  /// Counts the changes so far.
  int get version => _version;

  /// Records a change and tells listeners now, or at the end of the batch.
  @protected
  void changed() {
    _version++;
    if (Batch._depth == 0 && !Batch._flushing) {
      notifyListeners();
    } else if (!_queued) {
      _queued = true;
      Batch._pending.add(this);
    }
  }

  /// Starts a synchronous transition whose notifications wait for its end.
  /// Pair with [endTransition] in a finally block. Nested transitions join
  /// the surrounding batch without allocating a callback.
  @protected
  void beginTransition() => Batch._depth++;

  /// Ends the transition started by [beginTransition].
  @protected
  void endTransition() {
    if (--Batch._depth == 0) Batch._flush();
  }

  /// Advances the version without notifying. Used to validate dormant views.
  @protected
  void advanceVersion() => _version++;

  void _flush() {
    if (!_queued || _disposed) return;
    _queued = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _queued = false;
    super.dispose();
  }
}

/// Holds a value and notifies its listeners when that value changes.
///
/// Setting a value equal to the current one does nothing: no notification and
/// no version change. Equality is `==` unless [equals] is given.
///
/// Costs about the same as a bare `ValueNotifier`: one object, one value, one
/// version number.
class Signal<T> extends BatchedNotifier implements ReadSignal<T> {
  /// Creates a signal holding [value].
  ///
  /// Give [equals] to decide when two values count as the same (for example
  /// to compare lists by content, or to skip the check with `(a, b) => false`).
  /// [label] only helps when debugging.
  Signal(T value, {bool Function(T a, T b)? equals, this.label})
      : _value = value,
        _equals = equals;

  /// A name for debugging.
  final String? label;

  final bool Function(T a, T b)? _equals;
  T _value;

  @override
  T get value {
    if (kDebugMode) Tracking.read(this);
    return _value;
  }

  /// Sets the value; listeners hear about it only if it changed.
  set value(T next) {
    final eq = _equals;
    if (eq == null ? _value == next : eq(_value, next)) return;
    final from = _value;
    _value = next;
    if (kDebugMode) {
      if (Tracking.computing) {
        Tracking.warn(
          '${Tracking.describe(this)} was changed while a Computed was '
          'computing. A Computed function must only read signals; do the '
          'change in an Effect or an event handler.',
        );
      }
      Ripple.observer?.onChange(Ripple.nameOf(this, label), from, next);
    }
    changed();
  }

  /// The same as `signal.value = next`.
  void set(T next) => value = next;

  /// Sets the value from the current one: `count.update((n) => n + 1)`.
  void update(T Function(T current) change) => value = change(_value);

  /// Announces a change when the value was changed in place (for example a
  /// list that was added to) and so cannot be told apart by `==`.
  void notify() => changed();

  /// True while anything listens. For tests.
  @visibleForTesting
  bool get hasObservers => hasListeners;

  /// The value as text, so `'$count'` and `Text('$count')` show `5` and not
  /// a description of the signal. Like reading [value], it does not make
  /// anything rebuild by itself: use it inside an `Observer` builder.
  /// (For a name in logs, give the signal a [label].)
  @override
  String toString() => '$_value';
}

/// Groups several changes into one notification cycle.
///
/// Inside [run], signals change at once but their listeners hear about it only
/// when the outermost [run] ends, once per signal however many times it was
/// set. Derived values read inside the batch are already up to date.
abstract final class Batch {
  static int _depth = 0;
  static bool _flushing = false;
  static final List<BatchedNotifier> _pending = <BatchedNotifier>[];
  static final List<Effect> _effects = <Effect>[];

  /// Runs [body] and returns its result; notifications wait until it ends,
  /// even if it throws.
  static R run<R>(R Function() body) {
    _depth++;
    try {
      return body();
    } finally {
      if (--_depth == 0) _flush();
    }
  }

  /// How many times one flush may be extended by its own listeners or effects
  /// before ripple decides that it will never settle.
  static const int _maxRounds = 100;

  static void _flush() {
    if (_flushing || _pending.isEmpty) return;
    _flushing = true;
    var signals = 0;
    var effects = 0;
    var nextEffect = 0;
    var rounds = 0;
    var roundEnd = 0;
    try {
      // Drain notifications before each effect. Reentrant batches append to
      // these queues; they never recursively flush or reset the outer state.
      while (_pending.isNotEmpty || nextEffect < _effects.length) {
        signals += _notifyPending();
        if (nextEffect == _effects.length) break;
        if (nextEffect == roundEnd) {
          // Everything queued by the round before has run.
          if (++rounds > _maxRounds) {
            final effect = _effects[nextEffect];
            _reportEndless(Ripple.nameOf(effect, effect.label), 'effects');
            break;
          }
          roundEnd = _effects.length;
        }
        effects++;
        _effects[nextEffect++]._run();
      }
    } finally {
      _flushing = false;
      // An effect left marked as queued would never be queued again.
      for (var i = nextEffect; i < _effects.length; i++) {
        _effects[i]._queued = false;
      }
      _effects.clear();
    }
    if (kDebugMode) Ripple.observer?.onBatch(signals, effects);
  }

  /// Tells the listeners of every pending signal, including signals that
  /// change meanwhile. Returns how many signals were announced.
  static int _notifyPending() {
    var next = 0;
    var rounds = 0;
    var roundEnd = 0;
    while (next < _pending.length) {
      if (next == roundEnd) {
        if (++rounds > _maxRounds) {
          _reportEndless(Tracking.describe(_pending[next]), 'listeners');
          for (var i = next; i < _pending.length; i++) {
            _pending[i]._queued = false;
          }
          break;
        }
        roundEnd = _pending.length;
      }
      _pending[next++]._flush();
    }
    _pending.clear();
    return next;
  }

  static void _reportEndless(String name, String kind) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: FlutterError(
          'A batch did not settle after $_maxRounds rounds, so ripple stopped '
          'it at $name. Its $kind keep changing something that runs them '
          'again. Change a source only when its value needs to be different.',
        ),
        library: 'ripple',
        context: ErrorDescription('while finishing a Batch'),
      ),
    );
  }
}

/// Runs a side effect when any of its sources change.
///
/// Use it for work that is not drawing: saving, logging, starting a request.
/// [run] reads whatever it needs from the signals itself.
///
/// When several sources change together inside a [Batch], [run] happens once,
/// after all of them have been announced. A change outside a batch runs it
/// straight away.
///
/// Call [dispose] to stop it.
class Effect {
  /// Starts watching [sources].
  ///
  /// With [immediate] true, [run] also runs once now.
  Effect(
    List<Listenable> sources,
    VoidCallback run, {
    bool immediate = false,
    this.onError,
    this.label,
  })  : assert(
          sources.isNotEmpty,
          'An Effect with no sources would never run. Pass the signals it '
          'should react to.',
        ),
        _sources = List<Listenable>.of(sources, growable: false),
        _body = run {
    for (final source in _sources) {
      source.addListener(_onSource);
    }
    if (immediate) _invoke();
  }

  /// Told when [run] throws, instead of the error being reported through
  /// `FlutterError.reportError`. Either way an error in one effect never stops
  /// the others from running.
  final void Function(Object error, StackTrace stackTrace)? onError;

  /// A name for debugging.
  final String? label;

  final List<Listenable> _sources;
  final VoidCallback _body;
  bool _queued = false;
  bool _disposed = false;

  void _onSource() {
    if (_disposed) return;
    if (Batch._flushing) {
      if (_queued) return;
      _queued = true;
      Batch._effects.add(this);
    } else {
      _invoke();
    }
  }

  void _run() {
    if (!_queued) return;
    _queued = false;
    if (!_disposed) _invoke();
  }

  void _invoke() {
    final watcher = kDebugMode ? Ripple.observer : null;
    final clock = watcher == null ? null : (Stopwatch()..start());
    try {
      _body();
      if (watcher != null) {
        watcher.onEffect(Ripple.nameOf(this, label), clock!.elapsed);
      }
    } catch (error, stackTrace) {
      watcher?.onError(Ripple.nameOf(this, label), error, stackTrace);
      final handler = onError;
      if (handler != null) {
        handler(error, stackTrace);
      } else {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stackTrace,
            library: 'ripple',
            context: ErrorDescription('while running an Effect'),
          ),
        );
      }
    }
  }

  /// Stops watching. Safe to call more than once.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _queued = false;
    for (final source in _sources) {
      source.removeListener(_onSource);
    }
  }
}
