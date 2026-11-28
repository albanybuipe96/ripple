import 'dart:async';

import 'signal.dart';

/// Whole seconds (or another [step]) left on a countdown, as a value to
/// listen to.
///
/// ```dart
/// final resend = CountdownSignal(onDone: () => print('can resend'));
///
/// resend.start(30);
/// Observer<int>(
///   signal: resend,
///   builder: (_, left, __) => TextButton(
///     onPressed: left == 0 ? sendCode : null,
///     child: Text(left == 0 ? 'Resend' : 'Resend in $left s'),
///   ),
/// )
/// ```
///
/// Idle it holds 0 and has no timer. While running it owns one periodic
/// [Timer], which is cancelled when it finishes, pauses, resets or is
/// disposed. Each tick is one notification.
class CountdownSignal extends BatchedNotifier implements ReadSignal<int> {
  /// An idle countdown. [onDone] runs when it reaches zero by itself (not
  /// when [reset] stops it). Each tick lasts [step].
  CountdownSignal({
    this.step = const Duration(seconds: 1),
    this.onDone,
    this.label,
  });

  /// The time between ticks.
  final Duration step;

  /// Runs when the countdown reaches zero.
  final void Function()? onDone;

  /// A name for debugging.
  final String? label;

  int _left = 0;
  Timer? _timer;

  @override
  int get value => _left;

  /// Whether a timer is ticking now.
  bool get isRunning => _timer != null;

  /// Whether the countdown is stopped part way (paused, not finished).
  bool get isPaused => _timer == null && _left > 0;

  /// Starts counting down from [from] ticks, replacing any run in progress.
  /// Starting at zero or less finishes at once.
  void start(int from) {
    _stop();
    if (from <= 0) {
      _set(0);
      onDone?.call();
      return;
    }
    _set(from);
    _timer = Timer.periodic(step, _tick);
  }

  /// Stops ticking and keeps what is left.
  void pause() => _stop();

  /// Carries on from what is left after a [pause]. Does nothing if it is
  /// running or has finished.
  void resume() {
    if (_timer != null || _left <= 0) return;
    _timer = Timer.periodic(step, _tick);
  }

  /// Stops and goes back to zero. [onDone] does not run.
  void reset() {
    _stop();
    _set(0);
  }

  void _tick(Timer _) {
    _set(_left - 1);
    if (_left <= 0) {
      _stop();
      onDone?.call();
    }
  }

  void _set(int next) {
    if (next == _left) return;
    _left = next;
    changed();
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }
}
