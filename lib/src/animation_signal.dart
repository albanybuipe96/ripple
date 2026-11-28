import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'signal.dart';

/// Hands out plain tickers, so animations need no `TickerProvider` State.
class _Tickers implements TickerProvider {
  const _Tickers();

  @override
  Ticker createTicker(TickerCallback onTick) => Ticker(onTick);
}

Object? _lerpAny(Object? a, Object? b, double t) {
  if (a is double && b is double) return a + (b - a) * t;
  if (a is int && b is int) return (a + (b - a) * t).round();
  if (a is Color && b is Color) return Color.lerp(a, b, t);
  if (a is Offset && b is Offset) return Offset.lerp(a, b, t);
  if (a is Size && b is Size) return Size.lerp(a, b, t);
  if (a is Rect && b is Rect) return Rect.lerp(a, b, t);
  if (a is EdgeInsetsGeometry && b is EdgeInsetsGeometry) {
    return EdgeInsetsGeometry.lerp(a, b, t);
  }
  if (a is AlignmentGeometry && b is AlignmentGeometry) {
    return AlignmentGeometry.lerp(a, b, t);
  }
  throw ArgumentError(
    'AnimatedSignal cannot blend ${a.runtimeType} values by itself; '
    'give it a lerp function.',
  );
}

T _defaultLerp<T>(T a, T b, double t) => _lerpAny(a, b, t) as T;

/// A value that glides to whatever another signal becomes.
///
/// ```dart
/// final zoom = Signal(1.0);
/// final shownZoom = zoom.animated(const Duration(milliseconds: 200),
///     curve: Curves.easeOut);
///
/// zoom.value = 2.0;                    // shownZoom eases from 1.0 to 2.0
/// Observer<double>(signal: shownZoom, builder: ...)
/// ```
///
/// It starts at the target's current value and does not animate at first. A
/// new target in mid-flight starts a new glide from where it is now.
/// Blending works for `double`, `int`, `Color`, `Offset`, `Size`, `Rect`,
/// `EdgeInsets` and `Alignment`; for anything else give [lerp].
///
/// It ticks only while moving: at rest there is no ticker and no frames. Each
/// frame is one notification, so use it in a small subtree. Dispose it when
/// done; it does not dispose [target].
class AnimatedSignal<T> extends BatchedNotifier implements ReadSignal<T> {
  /// Follows [target], taking [duration] for each glide.
  AnimatedSignal(
    this.target, {
    required this.duration,
    this.curve = Curves.linear,
    T Function(T a, T b, double t)? lerp,
    this.label,
  })  : _lerp = lerp ?? _defaultLerp<T>,
        _value = target.value {
    // fail now, not on the first change, if T cannot be blended
    if (lerp == null) _defaultLerp<T>(_value, _value, 0);
    _from = _value;
    _to = _value;
    _controller = AnimationController(
      vsync: const _Tickers(),
      duration: duration,
    )..addListener(_tick);
    target.addListener(_retarget);
  }

  /// The signal being followed.
  final ReadSignal<T> target;

  /// How long each glide takes.
  final Duration duration;

  /// The easing of each glide.
  final Curve curve;

  /// A name for debugging.
  final String? label;

  final T Function(T a, T b, double t) _lerp;
  late final AnimationController _controller;
  T _value;
  late T _from;
  late T _to;

  @override
  T get value => _value;

  /// Whether it is moving now.
  bool get isAnimating => _controller.isAnimating;

  void _retarget() {
    _from = _value;
    _to = target.value;
    if (duration == Duration.zero) {
      _controller.stop();
      _set(_to);
      return;
    }
    _controller.forward(from: 0);
  }

  void _tick() {
    final t = curve.transform(_controller.value);
    _set(_controller.value >= 1 ? _to : _lerp(_from, _to, t));
  }

  void _set(T next) {
    if (next == _value) return;
    _value = next;
    changed();
  }

  @override
  void dispose() {
    target.removeListener(_retarget);
    _controller.dispose();
    super.dispose();
  }

  @override
  String toString() => '$_value';
}

/// Adds `target.animated(duration)` to any signal.
extension ReadSignalAnimate<T> on ReadSignal<T> {
  /// A signal that glides to this one's value over [duration]. See
  /// [AnimatedSignal].
  AnimatedSignal<T> animated(
    Duration duration, {
    Curve curve = Curves.linear,
    T Function(T a, T b, double t)? lerp,
    String? label,
  }) =>
      AnimatedSignal<T>(
        this,
        duration: duration,
        curve: curve,
        lerp: lerp,
        label: label,
      );
}

/// An animation controller as a signal: progress from 0 to 1, started and
/// stopped by method calls, with no `TickerProvider` and no `State`.
///
/// ```dart
/// final pulse = AnimationSignal(duration: const Duration(seconds: 1));
/// pulse.repeat(reverse: true);
///
/// Observer<double>(
///   signal: pulse,
///   builder: (_, t, child) => Opacity(opacity: 0.4 + 0.6 * t, child: child),
///   child: const Icon(Icons.favorite),
/// )
/// ```
///
/// [value] is the progress with [curve] applied. It ticks only while running.
/// Each frame is one notification. Dispose it with whatever owns it.
class AnimationSignal extends BatchedNotifier implements ReadSignal<double> {
  /// An animation of [duration], resting at [initial] (0 to 1).
  AnimationSignal({
    required Duration duration,
    Duration? reverseDuration,
    this.curve = Curves.linear,
    double initial = 0,
    this.label,
  }) {
    _controller = AnimationController(
      vsync: const _Tickers(),
      duration: duration,
      reverseDuration: reverseDuration,
      value: initial,
    )..addListener(changed);
  }

  /// The easing applied to [value].
  final Curve curve;

  /// A name for debugging.
  final String? label;

  late final AnimationController _controller;
  Signal<AnimationStatus>? _status;

  /// The progress, 0 to 1, with [curve] applied.
  @override
  double get value => curve.transform(_controller.value);

  /// Whether it is moving now.
  bool get isAnimating => _controller.isAnimating;

  /// Where it is: dismissed (0), forward, reverse or completed (1), as a
  /// value to listen to.
  ReadSignal<AnimationStatus> get status {
    final existing = _status;
    if (existing != null) return existing;
    final made = Signal<AnimationStatus>(_controller.status);
    _controller.addStatusListener((s) => made.value = s);
    return _status = made;
  }

  /// Runs to 1, from [from] if given. Completes when it gets there.
  Future<void> forward({double? from}) => _controller.forward(from: from);

  /// Runs back to 0, from [from] if given. Completes when it gets there.
  Future<void> reverse({double? from}) => _controller.reverse(from: from);

  /// Runs to [target] (0 to 1), over [duration] if given.
  Future<void> animateTo(
    double target, {
    Duration? duration,
    Curve curve = Curves.linear,
  }) =>
      _controller.animateTo(target, duration: duration, curve: curve);

  /// Runs forward again and again. With [reverse] it runs back and forth.
  Future<void> repeat({bool reverse = false, Duration? period}) =>
      _controller.repeat(reverse: reverse, period: period);

  /// Stops where it is.
  void stop() => _controller.stop();

  /// Stops and goes back to 0.
  void reset() => _controller.reset();

  /// Moves to [progress] (0 to 1) at once.
  void jumpTo(double progress) => _controller.value = progress;

  @override
  void dispose() {
    _status?.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  String toString() => '$value';
}
