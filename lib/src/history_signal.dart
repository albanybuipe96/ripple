import 'dart:collection';

import 'signal.dart';

/// A [Signal] that remembers its past values, so they can be undone and
/// redone.
///
/// ```dart
/// final text = HistorySignal('', coalesce: Duration(seconds: 1));
/// text.value = 'a';
/// text.value = 'ab';
/// text.undo();            // back to ''  (one step, because of coalesce)
/// text.redo();            // 'ab'
/// ```
///
/// What it costs, and only for whoever uses it: one list append per change,
/// at most [maxLength] old values kept, and nothing at all for notifying.
/// [canUndo] and [canRedo] are made on first use. A plain `Signal` is not
/// touched by any of this.
///
/// * Only replaced values are recorded. A change made in place followed by
///   `notify()` has no earlier value to go back to.
/// * A new change after an undo drops the values that could be redone.
/// * With [coalesce], changes that follow each other within that time are one
///   step, so typing or dragging does not make a step per tick. [commit]
///   ends the current step by hand.
/// * [group] makes everything inside it one step and one notification.
class HistorySignal<T> extends Signal<T> {
  /// Starts at [value]. Keeps at most [maxLength] steps; the oldest are
  /// dropped first.
  HistorySignal(
    super.value, {
    this.maxLength = 100,
    this.coalesce = Duration.zero,
    super.equals,
    super.label,
  }) : assert(maxLength > 0, 'maxLength must be at least 1');

  /// How many steps are kept.
  final int maxLength;

  /// Changes closer together than this are one step. Zero: every change is a
  /// step.
  final Duration coalesce;

  final ListQueue<T> _undo = ListQueue<T>();
  final ListQueue<T> _redo = ListQueue<T>();
  Stopwatch? _clock;
  Duration _lastChange = Duration.zero;
  bool _boundary = false;
  bool _applying = false;
  bool _inGroup = false;
  bool _groupStarted = false;
  Signal<bool>? _canUndo;
  Signal<bool>? _canRedo;

  /// Whether there is something to undo, as a value to listen to.
  ReadSignal<bool> get canUndo => _canUndo ??= Signal<bool>(_undo.isNotEmpty);

  /// Whether there is something to redo, as a value to listen to.
  ReadSignal<bool> get canRedo => _canRedo ??= Signal<bool>(_redo.isNotEmpty);

  /// How many steps can be undone.
  int get undoDepth => _undo.length;

  /// How many steps can be redone.
  int get redoDepth => _redo.length;

  @override
  set value(T next) {
    if (_applying) {
      super.value = next;
      return;
    }
    beginTransition();
    try {
      final before = super.value;
      final version = this.version;
      super.value = next;
      if (this.version != version) _record(before);
    } finally {
      endTransition();
    }
  }

  void _record(T before) {
    _redo.clear();
    var merge = false;
    if (_inGroup) {
      merge = _groupStarted;
      _groupStarted = true;
    } else if (coalesce > Duration.zero) {
      final now = (_clock ??= Stopwatch()..start()).elapsed;
      merge = !_boundary && _undo.isNotEmpty && now - _lastChange <= coalesce;
      _lastChange = now;
    }
    _boundary = false;
    if (!merge) {
      _undo.addLast(before);
      if (_undo.length > maxLength) _undo.removeFirst();
    }
    _flags();
  }

  /// Ends the current step, so the next change starts a new one even within
  /// [coalesce].
  void commit() => _boundary = true;

  /// Runs [body] so that all its changes are one undo step and one
  /// notification.
  void group(void Function() body) {
    if (_inGroup) {
      body();
      return;
    }
    _inGroup = true;
    _groupStarted = false;
    beginTransition();
    try {
      body();
    } finally {
      _inGroup = false;
      _boundary = true;
      endTransition();
    }
  }

  /// Goes back one step. Returns false if there was nothing to undo.
  bool undo() {
    if (_undo.isEmpty) return false;
    final current = super.value;
    final previous = _undo.removeLast();
    _redo.addLast(current);
    if (_redo.length > maxLength) _redo.removeFirst();
    _apply(previous);
    return true;
  }

  /// Goes forward one step. Returns false if there was nothing to redo.
  bool redo() {
    if (_redo.isEmpty) return false;
    final current = super.value;
    final next = _redo.removeLast();
    _undo.addLast(current);
    if (_undo.length > maxLength) _undo.removeFirst();
    _apply(next);
    return true;
  }

  void _apply(T target) {
    beginTransition();
    _applying = true;
    try {
      super.value = target;
      _boundary = true;
      _flags();
    } finally {
      _applying = false;
      endTransition();
    }
  }

  /// Forgets all steps; the current value stays.
  void clearHistory() {
    beginTransition();
    try {
      _undo.clear();
      _redo.clear();
      _boundary = true;
      _flags();
    } finally {
      endTransition();
    }
  }

  void _flags() {
    _canUndo?.value = _undo.isNotEmpty;
    _canRedo?.value = _redo.isNotEmpty;
  }

  @override
  void dispose() {
    _canUndo?.dispose();
    _canRedo?.dispose();
    super.dispose();
  }
}
