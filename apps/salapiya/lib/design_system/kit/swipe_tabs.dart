import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../cue.dart';
import '../theme.dart';
import 'focus_ring.dart';
import 'motion_transitions.dart' show afterThisFrame, shownNow;

/// Swiping between the views of an [AppTabs] page, on Android. It wraps what
/// sits under the tab row; the row itself stays the way to choose by tap,
/// keyboard and screen reader.
///
/// A fling of at least [flingVelocity], or a drag past a third of the width,
/// goes to the next or previous entry of [tabs]. It stops at the first and
/// last, where the content gives a little ([edgeTravel]) and springs back.
/// The content follows the finger and the new view slides in; with reduced
/// motion it doesn't move, and the tab just changes. A tap on the row slides
/// the new view in the same way, from the side it lies on, over
/// [Motion.long] (12 December). The view I left slides out the other way
/// alongside it, taking no taps, so the two move like pages (13 December).
///
/// Under a [SwipeArea] the swipe starts anywhere in that area, such as the
/// empty space below a short tab; without one, only on [child].
///
/// Anything inside that takes a sideways drag wins it, and so does whatever
/// sits in a [NoTabSwipe], such as a chart that tracks touch.
class SwipeTabs<T> extends StatefulWidget {
  const SwipeTabs({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onSelected,
    required this.child,
    this.enabled,
    this.joinArea = true,
    this.clip = false,
  });

  /// Keeps the moving content inside its own bounds, so a filter's swipe
  /// stays in its card ([SwipeChoices]).
  final bool clip;

  /// False for a filter's swipe inside a tab ([SwipeChoices]): it swipes
  /// only on its own [child] and leaves the section's [SwipeArea] to the
  /// tabs.
  final bool joinArea;

  /// The tabs on show, in order: a hidden tab isn't here, so it's skipped.
  final List<T> tabs;
  final T selected;

  /// What a tap on the tab row calls, so a swipe does what a tap does.
  final ValueChanged<T> onSelected;
  final Widget child;

  /// Defaults to touch platforms: Android, not Windows.
  final bool? enabled;

  /// Logical pixels a second.
  static const flingVelocity = 600.0;

  /// How far the content gives past the first or last tab.
  static const edgeTravel = Space.xxxl;

  @override
  State<SwipeTabs<T>> createState() => _SwipeTabsState<T>();
}

/// What a [SwipeArea] drives: the [SwipeTabs] inside it.
abstract class _Swipeable {
  bool get swipes;
  void start(DragStartDetails d);
  void update(DragUpdateDetails d);
  void end(DragEndDetails d);
  void settle();
}

class _SwipeTabsState<T> extends State<SwipeTabs<T>>
    with SingleTickerProviderStateMixin
    implements _Swipeable {
  late final offset = AnimationController.unbounded(vsync: this);

  /// Pointers that went down inside a [NoTabSwipe], when there's no area.
  final _excluded = <int>{};
  _SwipeAreaState? _area;
  double width = 0, travelled = 0;

  /// The change in hand came from a swipe, which already slid it in.
  bool _swiped = false;

  /// The view sliding out, as it was last built, until the slide ends.
  ({int key, Widget child})? _leaving;

  /// The key of the view showing. A slide gives the new view the next one,
  /// so the old one keeps its element as it leaves; a change that doesn't
  /// slide (Windows, reduced motion) updates the view in place.
  int _key = 0;

  /// The view I'm leaving, handed its key; the new one gets the next.
  ({int key, Widget child}) _leave(Widget child) => (key: _key++, child: child);

  /// The side the new view comes from: 1 the right, -1 the left.
  double _side = 1;

  /// How far a view travels: off the screen, or out of its own bounds when
  /// [SwipeTabs.clip] keeps it there.
  double distance = 0;

  /// Counts slides and drags, so a slide waiting for its frame gives way
  /// to anything that started after it.
  int _moves = 0;

  /// Slides the view at [offset] back to its place. The clock starts after
  /// the frame that builds the new tab, so a slow build doesn't use up the
  /// slide before anything is drawn.
  void _slideIn(Duration duration) {
    final run = ++_moves;
    afterThisFrame(() {
      if (!mounted || run != _moves) return;
      offset.animateTo(0, duration: duration, curve: Motion.enter).whenComplete(
        () {
          if (mounted && run == _moves && _leaving != null) {
            setState(() => _leaving = null);
          }
        },
      );
    });
  }

  int get index => widget.tabs.indexOf(widget.selected);
  bool get still => Motion.of(context, Motion.short) == Duration.zero;

  @override
  bool get swipes =>
      mounted &&
      (widget.enabled ?? !isDesktop(context)) &&
      widget.tabs.length > 1 &&
      index >= 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final area = widget.joinArea
        ? context.getInheritedWidgetOfExactType<_SwipeAreaScope>()?.area
        : null;
    if (area != _area) {
      _area?.release(this);
      _area = area?..hold(this);
    }
  }

  @override
  void didUpdateWidget(SwipeTabs<T> old) {
    super.didUpdateWidget(old);
    if (old.selected == widget.selected) return;
    if (_swiped) {
      _swiped = false;
      _leaving = still ? null : _leave(old.child);
      return;
    }
    // A tap on the row: the new view comes in from the side it lies on, as a
    // swipe would bring it. The next tab comes from the right. It crosses
    // the whole width, so it takes a page's time.
    final from = widget.tabs.indexOf(old.selected);
    final duration = Motion.of(context, Motion.long);
    if (!swipes ||
        from < 0 ||
        duration == Duration.zero ||
        !shownNow(context)) {
      _moves++;
      offset.stop();
      offset.value = 0;
      _leaving = null;
      return;
    }
    offset.stop();
    _side = index > from ? 1 : -1;
    offset.value = _side * distance;
    _leaving = _leave(old.child);
    _slideIn(duration);
  }

  @override
  void dispose() {
    _area?.release(this);
    offset.dispose();
    super.dispose();
  }

  @override
  void start(DragStartDetails _) {
    _moves++;
    offset.stop();
    travelled = 0;
    // Caught mid-slide: the view leaving goes, and the new one is held.
    if (_leaving != null) setState(() => _leaving = null);
  }

  @override
  void update(DragUpdateDetails d) {
    final delta = d.primaryDelta ?? 0;
    travelled += delta;
    if (still) return;
    final next = offset.value + delta;
    final pastStart = index <= 0 && next > 0;
    final pastEnd = index >= widget.tabs.length - 1 && next < 0;
    offset.value = pastStart || pastEnd
        // Resisted, and only so far.
        ? (offset.value + delta / 2).clamp(
            -SwipeTabs.edgeTravel,
            SwipeTabs.edgeTravel,
          )
        : next;
  }

  @override
  void end(DragEndDetails d) {
    final velocity = d.primaryVelocity ?? 0;
    final fling = velocity.abs() >= SwipeTabs.flingVelocity;
    // Leftward goes to the next tab, rightward to the previous one.
    final step = fling
        ? (velocity < 0 ? 1 : -1)
        : travelled.abs() >= width / 3
        ? (travelled < 0 ? 1 : -1)
        : 0;
    final to = index + step;
    if (step == 0 || index < 0 || to < 0 || to >= widget.tabs.length) {
      settle();
      return;
    }
    if (still) {
      offset.value = 0;
    } else {
      // The new view comes in from the side the old one left by, and the
      // old one carries on out from where the finger left it.
      _side = step.toDouble();
      offset.value = offset.value + step * distance;
      _slideIn(Motion.short);
    }
    Cue.selection(context);
    _swiped = true;
    widget.onSelected(widget.tabs[to]);
    // In case the page didn't take the change.
    WidgetsBinding.instance.addPostFrameCallback((_) => _swiped = false);
  }

  /// Springs back to where it was. A tap or scroll during a slide lands
  /// here too and takes the slide over, so the view leaving goes once it's
  /// back; kept, it held the page at its height, leaving empty space under
  /// a shorter tab (Releasing 0.9).
  @override
  void settle() {
    if (!mounted || offset.value == 0) return;
    final run = ++_moves;
    void done() {
      if (mounted && run == _moves && _leaving != null) {
        setState(() => _leaving = null);
      }
    }

    final duration = Motion.of(context, Motion.short);
    if (duration == Duration.zero) {
      offset.value = 0;
      done();
    } else {
      offset
          .animateTo(0, duration: duration, curve: Motion.enter)
          .whenComplete(done);
    }
  }

  Widget _view(int key, Widget child, double dx, {bool leaving = false}) =>
      KeyedSubtree(
        key: ValueKey<int>(key),
        child: TickerMode(
          enabled: !leaving,
          child: IgnorePointer(
            ignoring: leaving,
            child: ExcludeSemantics(
              excluding: leaving,
              child: Transform.translate(offset: Offset(dx, 0), child: child),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final content = LayoutBuilder(
      builder: (context, box) {
        width = math.max(box.maxWidth, 1);
        // Inside its own bounds, its width takes it out; otherwise the
        // screen's, so neither view shows a sliver in the gutter.
        distance = widget.clip
            ? width
            : math.max(width, MediaQuery.sizeOf(context).width);
        final moving = AnimatedBuilder(
          animation: offset,
          builder: (context, _) {
            final leaving = _leaving;
            // The same widgets at rest and moving, each view keyed, so the
            // view leaving keeps its state and isn't built again.
            return Stack(
              fit: StackFit.passthrough,
              clipBehavior: Clip.none,
              children: [
                if (leaving != null)
                  _view(
                    leaving.key,
                    leaving.child,
                    offset.value - _side * distance,
                    leaving: true,
                  ),
                _view(_key, widget.child, offset.value),
              ],
            );
          },
        );
        return widget.clip ? ClipRect(child: moving) : moving;
      },
    );
    // Under an area, the area takes the gesture; the detector stays (with
    // nothing in it) so the content keeps its state.
    final own = _area == null && swipes;
    return _SwipeScope(
      exclude: (pointer) => (_area?.excluded ?? _excluded).add(pointer),
      child: _SwipeDetector(
        gestures: own ? this : null,
        excluded: _excluded,
        child: content,
      ),
    );
  }
}

/// Swiping between a filter's options (All, Money out, Money in…) on
/// Android, over what the filter shows (24 November): wrap the content
/// only, never the filter's row or a search field. A swipe that starts
/// there changes the filter, as a tap on it does, and the content moves
/// inside its own bounds while the row stays and its pill slides; anywhere
/// else in the tab it still changes the tab, because this is deeper in the
/// hit path and wins only where it is.
class SwipeChoices<T> extends StatelessWidget {
  const SwipeChoices({
    super.key,
    required this.choices,
    required this.selected,
    required this.onSelected,
    required this.child,
  });
  final List<T> choices;
  final T selected;
  final ValueChanged<T> onSelected;
  final Widget child;
  @override
  Widget build(BuildContext context) => SwipeTabs<T>(
    tabs: choices,
    selected: selected,
    onSelected: onSelected,
    joinArea: false,
    clip: true,
    child: child,
  );
}

/// Widens the [SwipeTabs] inside it to the whole of [child], so a swipe
/// starts anywhere in the section, the empty space below a short tab
/// included. With no [SwipeTabs] inside, or one that's off, it does nothing.
class SwipeArea extends StatefulWidget {
  const SwipeArea({super.key, required this.child});
  final Widget child;
  @override
  State<SwipeArea> createState() => _SwipeAreaState();
}

class _SwipeAreaState extends State<SwipeArea> implements _Swipeable {
  _Swipeable? _tabs;
  final excluded = <int>{};

  void hold(_Swipeable tabs) => _tabs = tabs;
  void release(_Swipeable tabs) {
    if (_tabs == tabs) _tabs = null;
  }

  @override
  bool get swipes => _tabs?.swipes ?? false;
  @override
  void start(DragStartDetails d) => _tabs?.start(d);
  @override
  void update(DragUpdateDetails d) => _tabs?.update(d);
  @override
  void end(DragEndDetails d) => _tabs?.end(d);
  @override
  void settle() => _tabs?.settle();

  @override
  Widget build(BuildContext context) => _SwipeAreaScope(
    area: this,
    child: _SwipeDetector(
      gestures: this,
      excluded: excluded,
      child: widget.child,
    ),
  );
}

/// The swipe's own recognizer: it joins only for a [_Swipeable] that
/// swipes, and never for a pointer that went down in a [NoTabSwipe].
class _SwipeDetector extends StatelessWidget {
  const _SwipeDetector({
    required this.gestures,
    required this.excluded,
    required this.child,
  });
  final _Swipeable? gestures;
  final Set<int> excluded;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final target = gestures;
    return Listener(
      // Runs after the detector has seen the pointer down.
      onPointerUp: (e) => excluded.remove(e.pointer),
      onPointerCancel: (e) => excluded.remove(e.pointer),
      child: RawGestureDetector(
        behavior: HitTestBehavior.translucent,
        // Screen readers choose with the tab row's buttons.
        excludeFromSemantics: true,
        gestures: {
          if (target != null)
            _SwipeRecognizer:
                GestureRecognizerFactoryWithHandlers<_SwipeRecognizer>(
                  () => _SwipeRecognizer(),
                  (r) => r
                    ..allowed = ((pointer) =>
                        target.swipes && !excluded.contains(pointer))
                    ..onStart = target.start
                    ..onUpdate = target.update
                    ..onEnd = target.end
                    ..onCancel = target.settle,
                ),
        },
        child: child,
      ),
    );
  }
}

/// A sideways drag that starts in [child] never changes tab. For content
/// whose own touch handling would lose to the swipe: fl_chart's pan needs a
/// longer drag than a horizontal swipe does.
class NoTabSwipe extends StatelessWidget {
  const NoTabSwipe({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Listener(
    // Inner listeners run first, so this marks the pointer before the swipe
    // is offered it.
    onPointerDown: (e) => context
        .getInheritedWidgetOfExactType<_SwipeScope>()
        ?.exclude(e.pointer),
    child: child,
  );
}

class _SwipeScope extends InheritedWidget {
  const _SwipeScope({required this.exclude, required super.child});
  final bool Function(int pointer) exclude;
  @override
  bool updateShouldNotify(_SwipeScope old) => false;
}

class _SwipeAreaScope extends InheritedWidget {
  const _SwipeAreaScope({required this.area, required super.child});
  final _SwipeAreaState area;
  @override
  bool updateShouldNotify(_SwipeAreaScope old) => false;
}

class _SwipeRecognizer extends HorizontalDragGestureRecognizer {
  bool Function(int pointer) allowed = _none;
  static bool _none(int _) => false;
  @override
  bool isPointerAllowed(PointerEvent event) =>
      allowed(event.pointer) && super.isPointerAllowed(event);
}
