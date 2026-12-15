import 'package:flutter/material.dart';

import '../theme.dart';
import 'focus_ring.dart' show isDesktop;
import 'motion_patterns.dart' show MyChange;

// The motion patterns that move whole surfaces (0.9 plan §10, DESIGN_SYSTEM
// Motion): pages, tab changes, sheets and dialogs. Each is instant with
// reduced motion, and none holds a tap back: the page or dialog that's
// arriving takes input at once.

/// Page forward and back, as the theme's builder, so a `MaterialPageRoute`
/// (Go to on a phone, onboarding's Connection page) moves like the pages
/// `openDemoPage` pushes.
class SalapiyaPageTransitions extends PageTransitionsBuilder {
  const SalapiyaPageTransitions();

  @override
  Duration get transitionDuration => Motion.long;

  @override
  Duration get reverseTransitionDuration => Motion.exitOf(Motion.long);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => PageMotion(
    animation: animation,
    secondary: secondaryAnimation,
    child: child,
  );
}

/// Page forward and back. On a phone the new page slides in the full width
/// from the end edge; on Windows it slides [Motion.distance] and fades in
/// (shared axis). Either way the page under it moves back
/// [Motion.distance] and stays opaque, over [Motion.long] on
/// [Motion.enter]; back reverses on [Motion.exit].
class PageMotion extends StatefulWidget {
  const PageMotion({
    super.key,
    required this.animation,
    required this.secondary,
    required this.child,
  });
  final Animation<double> animation, secondary;
  final Widget child;

  @override
  State<PageMotion> createState() => _PageMotionState();
}

class _PageMotionState extends State<PageMotion> {
  late CurvedAnimation incoming = _curve(widget.animation);
  late CurvedAnimation under = _curve(widget.secondary);

  static CurvedAnimation _curve(Animation<double> parent) => CurvedAnimation(
    parent: parent,
    curve: Motion.enter,
    reverseCurve: Motion.exit,
  );

  @override
  void didUpdateWidget(PageMotion old) {
    super.didUpdateWidget(old);
    if (old.animation != widget.animation) {
      incoming.dispose();
      incoming = _curve(widget.animation);
    }
    if (old.secondary != widget.secondary) {
      under.dispose();
      under = _curve(widget.secondary);
    }
  }

  @override
  void dispose() {
    incoming.dispose();
    under.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (Motion.reduced(context)) return widget.child;
    final sign = Directionality.of(context) == TextDirection.rtl ? -1.0 : 1.0;
    final Widget page = isDesktop(context)
        ? FadeTransition(
            opacity: incoming,
            child: AnimatedBuilder(
              animation: incoming,
              child: widget.child,
              builder: (context, child) => Transform.translate(
                offset: Offset(
                  sign * Motion.distance * (1 - incoming.value),
                  0,
                ),
                child: child,
              ),
            ),
          )
        : SlideTransition(
            position: Tween<Offset>(
              begin: Offset(sign, 0),
              end: Offset.zero,
            ).animate(incoming),
            child: widget.child,
          );
    return AnimatedBuilder(
      animation: under,
      child: page,
      // The same widgets at rest and moving, so nothing is built again.
      builder: (context, child) => Transform.translate(
        offset: Offset(-sign * Motion.distance * under.value, 0),
        child: child,
      ),
    );
  }
}

/// Sheets and dialogs: the route's timing, from tokens. Null with reduced
/// motion's `noAnimation`.
AnimationStyle modalAnimationStyle(BuildContext context) =>
    Motion.reduced(context)
    ? AnimationStyle.noAnimation
    : AnimationStyle(
        duration: Motion.medium,
        reverseDuration: Motion.exitOf(Motion.medium),
        curve: Motion.enter,
        reverseCurve: Motion.exit,
      );

/// A dialog's entrance, on top of the route's fade: it scales up from
/// [Motion.enterScale] on Windows and rises [Motion.distance] on a phone,
/// driven by its own route's animation. Leaving reverses it on
/// [Motion.exit]. Wrap the dialog itself, inside the builder.
class ModalEntrance extends StatefulWidget {
  const ModalEntrance({super.key, required this.child});
  final Widget child;

  @override
  State<ModalEntrance> createState() => _ModalEntranceState();
}

class _ModalEntranceState extends State<ModalEntrance> {
  CurvedAnimation? curved;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final animation = ModalRoute.of(context)?.animation;
    if (animation != curved?.parent) {
      curved?.dispose();
      curved = animation == null
          ? null
          : CurvedAnimation(
              parent: animation,
              curve: Motion.enter,
              reverseCurve: Motion.exit,
            );
    }
  }

  @override
  void dispose() {
    curved?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = curved;
    if (a == null || Motion.reduced(context)) return widget.child;
    final desktop = isDesktop(context);
    return AnimatedBuilder(
      animation: a,
      child: widget.child,
      // The same widgets at rest and moving: swapping them would build the
      // modal's content again as it opens and as it starts to close.
      builder: (context, child) => desktop
          ? Transform.scale(
              scale: Motion.enterScale + (1 - Motion.enterScale) * a.value,
              child: child,
            )
          : Transform.translate(
              offset: Offset(0, Motion.distance * (1 - a.value)),
              child: child,
            ),
    );
  }
}

/// Tab change on the bottom bar and the Windows sidebar, over [children]
/// (every tab, each keeping its state and scroll, as an `IndexedStack`
/// would); [index] is the tab showing, in dock order.
///
/// On a phone the two tabs move together, like pages under a finger: the
/// new one slides in the full width from the side it lies on (from the
/// right when it's after the one I left), and the one I left slides out
/// the other way, over [Motion.long] on [Motion.enter] (13 December). The
/// one leaving takes no taps. On Windows the tab I left is gone at once
/// and the new one fades in over [Motion.short] (fade through).
class TabFade extends StatefulWidget {
  const TabFade({super.key, required this.index, required this.children});
  final int index;
  final List<Widget> children;

  @override
  State<TabFade> createState() => _TabFadeState();
}

class _TabFadeState extends State<TabFade> with SingleTickerProviderStateMixin {
  late final controller = AnimationController(vsync: this, value: 1)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed && _leaving != null) {
        setState(() => _leaving = null);
      }
    });
  late final eased = CurvedAnimation(parent: controller, curve: Motion.enter);

  /// 1 slides in from the right, -1 from the left, 0 fades.
  double _side = 0;

  /// The tab sliding out, drawn until the slide ends.
  int? _leaving;
  int _moves = 0;

  @override
  void didUpdateWidget(TabFade old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index) return;
    final slide = !isDesktop(context);
    final duration = Motion.of(context, slide ? Motion.long : Motion.short);
    final run = ++_moves;
    if (duration == Duration.zero) {
      _leaving = null;
      controller.value = 1;
      return;
    }
    _side = slide ? (widget.index > old.index ? 1 : -1) : 0;
    _leaving = slide ? old.index : null;
    controller
      ..duration = duration
      ..value = 0;
    // Held back for the frame that builds it; the clock starts after.
    afterThisFrame(() {
      if (mounted && run == _moves) controller.forward();
    });
  }

  @override
  void dispose() {
    eased.dispose();
    controller.dispose();
    super.dispose();
  }

  // The same widgets moving and at rest, so no tab is built again.
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final width = box.maxWidth;
      return AnimatedBuilder(
        animation: eased,
        builder: (context, _) {
          final t = eased.value;
          return Stack(
            fit: StackFit.expand,
            children: [
              for (var i = 0; i < widget.children.length; i++)
                _tab(i, switch (i) {
                  _ when i == widget.index => _side * width * (1 - t),
                  _ when i == _leaving => -_side * width * t,
                  _ => 0,
                }),
            ],
          );
        },
      );
    },
  );

  Widget _tab(int i, double dx) {
    final leaving = i == _leaving;
    // Kept, as in an IndexedStack, but a hidden tab is offstage: no paint,
    // taps, focus or screen reader (`Visibility.maintain` would keep the
    // last three).
    return Visibility(
      visible: i == widget.index || leaving,
      maintainState: true,
      maintainAnimation: true,
      child: TickerMode(
        enabled: !leaving,
        child: IgnorePointer(
          ignoring: leaving,
          child: ExcludeSemantics(
            excluding: leaving,
            child: Transform.translate(
              offset: Offset(dx, 0),
              child: FadeTransition(
                opacity: i == widget.index && _side == 0
                    ? eased
                    : kAlwaysCompleteAnimation,
                child: widget.children[i],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Runs [then] once the frame being built (or the next one) has been laid
/// out and painted. A motion that starts there times itself from the frame
/// after, so a slow build (a new tab, a debug build) doesn't use the motion
/// up before its first frame shows.
void afterThisFrame(VoidCallback then) {
  WidgetsBinding.instance
    ..addPostFrameCallback((_) => then())
    ..scheduleFrame();
}

/// Whether [context] is on screen to move: its tab is the one showing (an
/// `IndexedStack` child or a `TickerMode`).
bool shownNow(BuildContext context) =>
    TickerMode.valuesOf(context).enabled && Visibility.of(context);

/// Sheets and dialogs share their timing with disclosures (`medium`).
AnimationStyle revealAnimationStyle(BuildContext context) =>
    modalAnimationStyle(context);

/// Disclosure and card expand: [child] grows open and fades in over
/// [Motion.medium] on [Motion.enter], and closes quicker
/// (`exitOf(medium)`, [Motion.exit]). Built only while open or closing.
/// Instant with reduced motion or on a tab that isn't showing.
class Reveal extends StatefulWidget {
  const Reveal({super.key, required this.open, required this.child});
  final bool open;
  final Widget child;

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  late final controller =
      AnimationController(
        vsync: this,
        value: widget.open ? 1 : 0,
        duration: Motion.medium,
        reverseDuration: Motion.exitOf(Motion.medium),
      )..addStatusListener((_) {
        if (mounted) setState(() {});
      });
  late final curved = CurvedAnimation(
    parent: controller,
    curve: Motion.enter,
    reverseCurve: Motion.exit,
  );

  @override
  void didUpdateWidget(Reveal old) {
    super.didUpdateWidget(old);
    if (old.open == widget.open) return;
    if (Motion.reduced(context) || !shownNow(context)) {
      controller.value = widget.open ? 1 : 0;
    } else if (widget.open) {
      controller.forward();
    } else {
      controller.reverse();
    }
  }

  @override
  void dispose() {
    curved.dispose();
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (controller.isDismissed) return const SizedBox.shrink();
    if (controller.isCompleted) return widget.child;
    return SizeTransition(
      sizeFactor: curved,
      alignment: AlignmentDirectional.topStart,
      child: FadeTransition(opacity: curved, child: widget.child),
    );
  }
}

/// List insert and remove: [children] (each with its own key) in a column.
/// After my own change ([MyChange]), a row that arrives grows and fades in
/// over [Motion.medium] on [Motion.enter], and a row that leaves shrinks
/// and fades out over `exitOf(medium)` on [Motion.exit], [Motion.stagger]
/// apart when several move together.
///
/// - Anything else swaps: a filter, a month step, a sync, a screen opening,
///   more than [Motion.staggerMax] rows changing, reduced motion, or a tab
///   that isn't showing.
/// - Only rows on screen move: a row outside the scroll view's viewport
///   takes its place, or leaves, at once.
/// - A row that's leaving takes no taps and isn't read out.
/// - A change made while a form covers the list waits for the form to
///   close, as a rolling total does.
class AnimatedEntries extends StatefulWidget {
  const AnimatedEntries({super.key, required this.children});

  /// Each child needs a key, unique in the list.
  final List<Widget> children;

  /// Whether [children] can animate: every one has a key, none repeated.
  static bool keyed(List<Widget> children) {
    final keys = {for (final c in children) ?c.key};
    return keys.length == children.length;
  }

  @override
  State<AnimatedEntries> createState() => _AnimatedEntriesState();
}

enum _Phase { present, entering, leaving }

class _Entry {
  _Entry(this.key, this.child, [this.phase = _Phase.present, this.order = 0]);
  final Key key;
  Widget child;
  _Phase phase;

  /// Its place in a staggered group.
  int order;
}

class _AnimatedEntriesState extends State<AnimatedEntries> {
  late List<_Entry> shown = _plain();

  /// Every row in place, nothing moving. Rows without their own keys can't
  /// be told apart, so they never move.
  List<_Entry> _plain() => AnimatedEntries.keyed(widget.children)
      ? [for (final c in widget.children) _Entry(c.key!, c)]
      : const [];

  @override
  void didUpdateWidget(AnimatedEntries old) {
    super.didUpdateWidget(old);
    if (!AnimatedEntries.keyed(widget.children) ||
        !AnimatedEntries.keyed(old.children)) {
      shown = _plain();
      return;
    }
    final next = {for (final c in widget.children) c.key!: c};
    final before = {for (final e in shown) e.key: e};
    final arriving = [
      for (final k in next.keys)
        if (!before.containsKey(k) || before[k]!.phase == _Phase.leaving) k,
    ];
    final leaving = [
      for (final e in shown)
        if (!next.containsKey(e.key) && e.phase != _Phase.leaving) e.key,
    ];
    final changed = arriving.length + leaving.length;
    // The same rows rebuilt (or reordered) keep moving; new and gone rows
    // move only after my own change. Under a page (offstage, so not
    // shown) the change waits for the page to close, as a rolling total
    // does; each row checks then whether it's on screen.
    final covered = !(ModalRoute.isCurrentOf(context) ?? true);
    final animate =
        changed == 0 ||
        (changed <= Motion.staggerMax &&
            MyChange.fresh &&
            !Motion.reduced(context) &&
            (covered || shownNow(context)));
    if (!animate) {
      shown = _plain();
      return;
    }
    // The new order, with each leaving row kept after the row it followed.
    var order = 0;
    final merged = <_Entry>[
      for (final c in widget.children)
        if (arriving.contains(c.key))
          _Entry(c.key!, c, _Phase.entering, order++)
        else
          (before[c.key]!..child = c),
    ];
    Key? previous;
    for (final e in shown) {
      if (leaving.contains(e.key)) {
        var at = previous == null
            ? 0
            : merged.indexWhere((m) => m.key == previous) + 1;
        while (at < merged.length && merged[at].phase == _Phase.leaving) {
          at++;
        }
        merged.insert(
          at,
          e
            ..phase = _Phase.leaving
            ..order = order++,
        );
      } else if (next.containsKey(e.key)) {
        previous = e.key;
      } else if (e.phase == _Phase.leaving) {
        // Already leaving from an earlier change: stays where it was.
        final at = previous == null
            ? 0
            : merged.indexWhere((m) => m.key == previous) + 1;
        merged.insert(at, e);
        previous = e.key;
      }
    }
    shown = merged;
  }

  void gone(Key key) {
    if (!mounted) return;
    setState(() => shown.removeWhere((e) => e.key == key));
  }

  void arrived(_Entry entry) {
    if (entry.phase == _Phase.entering) entry.phase = _Phase.present;
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (!AnimatedEntries.keyed(widget.children)) ...widget.children,
      for (final e in shown)
        _EntryMotion(
          key: _EntryKey(e.key),
          phase: e.phase,
          order: e.order,
          onGone: () => gone(e.key),
          onArrived: () => arrived(e),
          child: e.child,
        ),
    ],
  );
}

/// Keeps an entry's state apart from the row's own key.
class _EntryKey extends ValueKey<Key> {
  const _EntryKey(super.value);
}

class _EntryMotion extends StatefulWidget {
  const _EntryMotion({
    super.key,
    required this.phase,
    required this.order,
    required this.onGone,
    required this.onArrived,
    required this.child,
  });
  final _Phase phase;
  final int order;
  final VoidCallback onGone, onArrived;
  final Widget child;

  @override
  State<_EntryMotion> createState() => _EntryMotionState();
}

class _EntryMotionState extends State<_EntryMotion>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
    vsync: this,
    value: widget.phase == _Phase.entering ? 0 : 1,
  );

  /// Waiting for its page to show again, or for its first layout.
  bool waiting = false;

  /// Keeps the row's own state when it starts or stops moving.
  final keep = GlobalKey();

  @override
  void initState() {
    super.initState();
    if (widget.phase == _Phase.entering) _schedule();
  }

  @override
  void didUpdateWidget(_EntryMotion old) {
    super.didUpdateWidget(old);
    if (old.phase == widget.phase) return;
    if (widget.phase == _Phase.present) {
      // Swapped in place: whatever it was doing ends at once.
      waiting = false;
      controller
        ..stop()
        ..value = 1;
    } else {
      _schedule();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Depends on whether its page is on top, so a waiting change starts
    // when the form over it closes.
    ModalRoute.isCurrentOf(context);
    if (waiting) _schedule();
  }

  void _schedule() {
    waiting = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  void _start() {
    if (!mounted || !waiting) return;
    if (!(ModalRoute.isCurrentOf(context) ?? true)) return; // Waits.
    waiting = false;
    final leaving = widget.phase == _Phase.leaving;
    if (Motion.reduced(context) || !shownNow(context) || !_onScreen()) {
      _finish();
      return;
    }
    final delay = Motion.stagger * widget.order;
    final run = leaving ? Motion.exitOf(Motion.medium) : Motion.medium;
    final total = delay + run;
    // The stagger is a pause at the start of the same run.
    final start = delay.inMicroseconds / total.inMicroseconds;
    if (leaving) {
      controller
          .animateBack(
            0,
            duration: total,
            curve: Interval(start, 1, curve: Motion.exit),
          )
          .whenCompleteOrCancel(() {
            if (mounted && widget.phase == _Phase.leaving) widget.onGone();
          });
    } else {
      controller
          .animateTo(
            1,
            duration: total,
            curve: Interval(start, 1, curve: Motion.enter),
          )
          .whenCompleteOrCancel(widget.onArrived);
    }
  }

  void _finish() {
    if (widget.phase == _Phase.leaving) {
      widget.onGone();
    } else {
      controller.value = 1;
      widget.onArrived();
      setState(() {});
    }
  }

  /// Whether any of it is inside its scroll view's viewport.
  bool _onScreen() {
    final scrollable = Scrollable.maybeOf(context);
    final box = context.findRenderObject();
    final view = scrollable?.context.findRenderObject();
    if (scrollable == null || box is! RenderBox || view is! RenderBox) {
      return true;
    }
    if (!box.attached || !view.attached || !box.hasSize) return true;
    final top = box.localToGlobal(Offset.zero, ancestor: view).dy;
    return top + box.size.height >= 0 && top <= view.size.height;
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final leaving = widget.phase == _Phase.leaving;
    final row = IgnorePointer(
      ignoring: leaving,
      child: ExcludeSemantics(excluding: leaving, child: widget.child),
    );
    return AnimatedBuilder(
      animation: controller,
      // Moves the row between rest and moving without building it again.
      child: KeyedSubtree(key: keep, child: row),
      builder: (context, child) => controller.value == 1
          ? child!
          : ClipRect(
              child: Align(
                alignment: AlignmentDirectional.topStart,
                heightFactor: controller.value,
                child: Opacity(opacity: controller.value, child: child),
              ),
            ),
    );
  }
}

/// A progress bar's fill, [fraction] of the width from the start edge. It
/// scales rather than resizing, so a bar moving to its new value only
/// repaints.
class ProgressFill extends StatelessWidget {
  const ProgressFill({super.key, required this.fraction, required this.color});
  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) => Transform(
    alignment: AlignmentDirectional.centerStart.resolve(
      Directionality.of(context),
    ),
    transform: Matrix4.diagonal3Values(fraction.clamp(0, 1).toDouble(), 1, 1),
    child: ColoredBox(color: color),
  );
}

/// Progress change (0.9, §10): [value] moves to its new figure over
/// [Motion.long] on [Motion.move], starting where it was, so the first
/// build shows it in place. Like a rolling total, a change made while a
/// form covers it waits and moves when the form closes. Instant with
/// reduced motion or on a tab that isn't showing.
class ProgressTween extends StatefulWidget {
  const ProgressTween({super.key, required this.value, required this.builder});
  final double value;
  final Widget Function(BuildContext context, double value) builder;

  @override
  State<ProgressTween> createState() => _ProgressTweenState();
}

class _ProgressTweenState extends State<ProgressTween>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
    vsync: this,
    value: 1,
    duration: Motion.long,
  );
  late double from = widget.value, to = widget.value;

  /// Waiting for its page to show again.
  bool waiting = false;

  double get current =>
      from + (to - from) * Motion.move.transform(controller.value);

  @override
  void didUpdateWidget(ProgressTween old) {
    super.didUpdateWidget(old);
    if (old.value == widget.value) return;
    from = current;
    to = widget.value;
    controller.value = 0;
    _start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Depends on whether its page is on top, so a waiting change starts
    // when the form over it closes.
    ModalRoute.isCurrentOf(context);
    if (waiting) _start();
  }

  void _start() {
    if (!(ModalRoute.isCurrentOf(context) ?? true)) {
      waiting = true; // Holds where it was.
    } else if (Motion.reduced(context) || !shownNow(context)) {
      waiting = false;
      controller.value = 1;
    } else {
      waiting = false;
      controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) => widget.builder(context, current),
  );
}

/// Hide amounts (0.9, §10): when an amount turns into "Amount hidden", or
/// back, the new words fade in over [Motion.short] while the old ones fade
/// out a little quicker. Layout follows the new words at once; the old
/// ones take no taps and aren't read out. Any other change swaps, so
/// hiding never rolls a figure. Instant with reduced motion.
class HideFade extends StatefulWidget {
  const HideFade({
    super.key,
    required this.text,
    required this.alignment,
    required this.child,
  });
  final String? text;
  final AlignmentGeometry alignment;
  final Widget child;

  /// What an amount reads while amounts are hidden.
  static const hidden = 'Amount hidden';

  @override
  State<HideFade> createState() => _HideFadeState();
}

class _HideFadeState extends State<HideFade>
    with SingleTickerProviderStateMixin {
  late final controller =
      AnimationController(vsync: this, value: 1, duration: Motion.short)
        ..addStatusListener((s) {
          if (s == AnimationStatus.completed && mounted) {
            setState(() => old = null);
          }
        });
  late final incoming = CurvedAnimation(
    parent: controller,
    curve: Motion.enter,
  );
  late final outgoing = ReverseAnimation(
    CurvedAnimation(
      parent: controller,
      curve: Interval(0, .75, curve: Motion.exit),
    ),
  );

  /// The amount as it was, fading out.
  Widget? old;

  @override
  void didUpdateWidget(HideFade before) {
    super.didUpdateWidget(before);
    if (before.text == widget.text) return;
    final flipped =
        (before.text == HideFade.hidden) != (widget.text == HideFade.hidden);
    if (flipped && !Motion.reduced(context) && shownNow(context)) {
      old = before.child;
      controller.forward(from: 0);
    } else {
      old = null;
      controller.value = 1;
    }
  }

  @override
  void dispose() {
    incoming.dispose();
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final was = old;
    if (was == null) return widget.child;
    return Stack(
      clipBehavior: Clip.none,
      alignment: widget.alignment,
      children: [
        FadeTransition(opacity: incoming, child: widget.child),
        Positioned.fill(
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: FadeTransition(
                opacity: outgoing,
                // The old words keep their own width: "Amount hidden" is
                // wider than most figures, and squeezed it would be cut.
                child: OverflowBox(
                  alignment: widget.alignment,
                  maxWidth: double.infinity,
                  maxHeight: double.infinity,
                  child: was,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
