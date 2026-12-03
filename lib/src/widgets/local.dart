import 'package:flutter/widgets.dart';

import '../computed.dart';
import '../owned.dart';
import '../signal.dart';

/// Builds the content of a [Local]. [state] is the signal the widget owns;
/// [child] is the widget given to [Local], built once.
typedef LocalBuilder<T> = Widget Function(
  BuildContext context,
  Signal<T> state,
  Widget? child,
);

/// A piece of state that belongs to one small part of the screen.
///
/// Replaces a `StatefulWidget` + `ValueNotifier` + `dispose` for things like a
/// toggle, a counter or a selected tab:
///
/// ```dart
/// Local<bool>(
///   initial: false,
///   builder: (context, open, child) => Column(children: [
///     TextButton(onPressed: open.toggle, child: const Text('Details')),
///     if (open.value) const Details(),
///   ]),
/// )
/// ```
///
/// The signal is made once, when the widget enters the tree, and disposed when
/// it leaves. It survives rebuilds of the parent. The builder runs again when
/// the value changes, as `StatefulBuilder` does: put what does not depend on
/// the value in [child], or use an `Observer` inside for a smaller rebuild.
///
/// To change the value from somewhere else, make the signal yourself and use
/// [Local.shared].
class Local<T> extends StatefulWidget {
  /// Creates a widget that owns a signal starting at [initial].
  const Local({
    super.key,
    required T this.initial,
    required this.builder,
    this.equals,
    this.child,
  })  : _shared = null,
        _create = null;

  /// Creates a widget that owns a signal whose starting value is made by
  /// [create], when the widget enters the tree.
  ///
  /// Use it when the starting value costs something to make (parsing,
  /// reading a large list), so the work happens when this widget is shown and
  /// not when its parent builds the widget:
  ///
  /// ```dart
  /// Local<List<Row>>.create(
  ///   create: () => loadRows(),
  ///   builder: (context, rows, child) => RowsView(rows.value),
  /// )
  /// ```
  ///
  /// [create] runs once; later changes to it are ignored.
  const Local.create({
    super.key,
    required T Function() create,
    required this.builder,
    this.equals,
    this.child,
  })  : _create = create,
        _shared = null,
        initial = null;

  /// Creates a widget that shows [signal], which belongs to someone else.
  ///
  /// Use it when the value is changed from elsewhere, as in the Flutter
  /// counter demo, where the number is shown in one place and the button is
  /// in another:
  ///
  /// ```dart
  /// final counter = Signal(0);
  ///
  /// Local<int>.shared(
  ///   counter,
  ///   builder: (context, counter, child) => Text('${counter.value}'),
  /// )
  /// ```
  ///
  /// The widget never disposes [signal]: whoever made it does (an
  /// `OwnsSignals` state, a `ViewModel`). It only stops listening when it
  /// leaves the tree. Giving a different signal later switches to it.
  const Local.shared(
    Signal<T> signal, {
    super.key,
    required this.builder,
    this.child,
  })  : _shared = signal,
        _create = null,
        initial = null,
        equals = null;

  /// The starting value of an owned signal. Read once; later changes to it
  /// are ignored. Null for [Local.shared] and [Local.create].
  final T? initial;

  /// Builds the content from the signal.
  final LocalBuilder<T> builder;

  /// What counts as the same value (`==` by default). Not used by
  /// [Local.shared].
  final bool Function(T a, T b)? equals;

  /// A subtree that does not depend on the value; passed to [builder].
  final Widget? child;

  final Signal<T>? _shared;
  final T Function()? _create;

  @override
  State<Local<T>> createState() => _LocalState<T>();
}

class _LocalState<T> extends State<Local<T>> {
  late Signal<T> _signal;
  late bool _owns;

  @override
  void initState() {
    super.initState();
    _use(widget);
  }

  void _use(Local<T> w) {
    final shared = w._shared;
    _owns = shared == null;
    // owned: the value comes from create, or else from initial, which is T
    // then (the cast only unwraps the nullable field)
    _signal = shared ??
        Signal<T>(
          w._create != null ? w._create() : w.initial as T,
          equals: w.equals,
        );
    _signal.addListener(_changed);
  }

  void _release() {
    _signal.removeListener(_changed);
    if (_owns) _signal.dispose();
  }

  @override
  void didUpdateWidget(Local<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    final shared = widget._shared;
    final switched = _owns ? shared != null : shared != _signal;
    if (switched) {
      _release();
      _use(widget);
    }
  }

  @override
  void dispose() {
    _release();
    super.dispose();
  }

  // a shared function, so a change allocates no closure
  void _changed() => setState(_nothing);

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, _signal, widget.child);
}

void _nothing() {}

/// Lets a `State` own signals, effects, subscriptions and timers that are
/// disposed with it, newest first:
///
/// ```dart
/// class _CardState extends State<Card> with OwnsSignals<Card> {
///   late final open = own(Signal(false));
///   ...
/// }
/// ```
///
/// Use it in `late final` fields (a plain field initializer cannot call it);
/// start effects with `effect(...)` in `initState`.
mixin OwnsSignals<W extends StatefulWidget> on State<W> {
  final Owned _owned = Owned();

  /// Registers [resource] to be disposed with this `State` and returns it.
  T own<T extends Object>(T resource) => _owned.add(resource, owner: 'a State');

  /// Makes a [Signal] holding [value], owned like [own]: disposed with this
  /// `State`, newest first. `late final count = signal(0);` is
  /// `late final count = own(Signal(0));`. For a nullable value give the type:
  /// `signal<int?>(null)`.
  Signal<T> signal<T>(
    T value, {
    bool Function(T a, T b)? equals,
    String? label,
  }) =>
      own(Signal<T>(value, equals: equals, label: label));

  /// Makes a [Computed] from [sources], owned like [own]: disposed with this
  /// `State`, newest first. It is `own(Computed(sources, compute, ...))`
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
  /// this `State` is disposed, before the signals declared earlier. It is
  /// `own(Effect(sources, run, ...))` without the constructor.
  ///
  /// Call it from `initState`, not from a
  /// `late final` field: a late field only runs when something reads it, so
  /// the effect might never start.
  ///
  /// ```dart
  /// @override
  /// void initState() {
  ///   super.initState();
  ///   effect([filter], _reload, immediate: true, label: 'list');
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

  @override
  void dispose() {
    _owned.disposeAll();
    super.dispose();
  }
}
