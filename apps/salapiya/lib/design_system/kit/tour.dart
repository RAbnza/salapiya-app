import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'menus.dart';
import 'tabs.dart' show RenderPinnedTabs;
import 'tour_gate.dart';
import 'tour_view.dart';

export 'tour_gate.dart';

/// A guided tour (1.0, the tour kit): a few steps, each pointing at one
/// part of the screen. docs/DESIGN_SYSTEM.md §5 "Guided tour" has the rules.
class GuidedTour {
  const GuidedTour({required this.id, required this.steps, this.label});

  /// What its seen mark is saved as (`app`, `money`).
  final String id;
  final List<TourStep> steps;

  /// A tag on every step card: "Sample data" while a section tour shows
  /// the sample (1.0).
  final String? label;
}

/// One step: the [TourTarget] it spotlights and what the card says.
class TourStep {
  /// A step that only shows and tells: Back, Next and Skip move on.
  const TourStep({
    required this.target,
    required this.title,
    required this.body,
    this.chapter,
  }) : action = null,
       onAction = null,
       opens = false;

  /// A step that asks for a tap on the real thing (open a tab, open New).
  /// The card's main button is named [action] ("Open Debts") and does the
  /// same as the tap, through the target's `onActivate`. With [opens], the
  /// tap opens a menu, a sheet or a page that the following steps point
  /// into; it closes when a step points elsewhere, the tour goes back to
  /// this step, or the tour ends. Back on the first step inside a page
  /// closes it.
  const TourStep.tapThrough({
    required this.target,
    required this.title,
    required this.body,
    required String this.action,
    this.opens = false,
    this.chapter,
  }) : onAction = null;

  /// A first step on the app as it is, before the tour changes it (1.0,
  /// picked 21 Dec): a section with nothing in it yet, before the sample
  /// shows. Its main button [action] ("Show me") runs [onAction], then the
  /// tour moves on. It isn't counted and carries no tag; once past, it
  /// can't be gone back to. When its target isn't on screen (the section
  /// has records), [onAction] runs before the tour starts and the step is
  /// left out.
  const TourStep.lead({
    required this.target,
    required this.title,
    required this.body,
    required String this.action,
    required VoidCallback this.onAction,
  }) : chapter = null,
       opens = false;

  final String target, title, body;

  /// The part of a long tour the step is in, a section's tab ("Planning"):
  /// the card reads "Planning · 3 of 11", counting only that part's steps.
  final String? chapter;
  final String? action;
  final VoidCallback? onAction;
  final bool opens;
  bool get tapThrough => action != null && onAction == null;
  bool get lead => onAction != null;
}

/// How a tour ended.
enum TourEnd {
  /// Done on the last step.
  finished,

  /// Skip, Esc or Back.
  skipped,

  /// Stopped from outside (App lock, the host going away). Not marked seen.
  interrupted,

  /// None of its targets was on screen, so nothing showed. Not marked seen.
  empty,
}

/// Starts [tour] in the nearest [TourHost], with its card in [context]'s
/// theme. Marks it seen in [marks] when it finishes or is skipped. A tour
/// already running, or no host, gives [TourEnd.empty].
Future<TourEnd> startTour(
  BuildContext context,
  GuidedTour tour, {
  TourMarks? marks,
}) {
  final host = context.getInheritedWidgetOfExactType<_TourScope>()?.host;
  if (host == null || host._tour != null) return Future.value(TourEnd.empty);
  return host._start(context, tour, marks);
}

/// The bottom [bottom] of [child] has something drawn over it (the shell's
/// dock), so a tour scrolls what it points at clear of it and never lights
/// it (1.0 milestone 5).
class TourCover extends InheritedWidget {
  const TourCover({super.key, required this.bottom, required super.child});
  final double bottom;

  @override
  bool updateShouldNotify(TourCover old) => old.bottom != bottom;
}

/// Marks a part of a screen a tour can point at. It changes nothing about
/// the layout. [onActivate] does what a tap on it does, for a tap-through
/// step's card button (keyboard and screen readers).
class TourTarget extends StatefulWidget {
  const TourTarget({
    super.key,
    required this.id,
    this.onActivate,
    required this.child,
  });
  final String id;
  final VoidCallback? onActivate;
  final Widget child;
  @override
  State<TourTarget> createState() => _TourTargetState();
}

class _TourTargetState extends State<TourTarget> {
  _TourHostState? _host;

  /// False under a hidden tab or a covered page, where tickers stop.
  bool _ticking = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ticking = TickerMode.valuesOf(context).enabled;
    final host = context.getInheritedWidgetOfExactType<_TourScope>()?.host;
    if (host != _host) {
      _host?._unregister(this);
      _host = host?.._register(this);
    } else {
      _host?._settleSoon();
    }
  }

  @override
  void didUpdateWidget(TourTarget old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) {
      _host?._unregister(this, id: old.id);
      _host?._register(this);
    }
  }

  @override
  void dispose() {
    _host?._unregister(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Watches a navigator while a tour runs: a route the step didn't ask for
/// (a form, a page, a dialog) is closed as soon as it's pushed, and a menu
/// or sheet the step opened is followed. One per navigator.
class TourRouteGuard extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _TourHostState._active?._routePushed(route, navigator);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _TourHostState._active?._routeGone(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _TourHostState._active?._routeGone(route);
}

/// Holds the tour layer above the app's navigator, so menus, sheets and
/// dialogs a step opens stay under the dim. Wrap `MaterialApp.builder`'s
/// child in it.
class TourHost extends StatefulWidget {
  const TourHost({super.key, required this.child});
  final Widget child;

  /// Stops the running tour without marking it seen (App lock).
  static void interrupt() => _TourHostState._active?._end(TourEnd.interrupted);

  @override
  State<TourHost> createState() => _TourHostState();
}

class _TourScope extends InheritedWidget {
  const _TourScope({required this.host, required super.child});
  final _TourHostState host;
  @override
  bool updateShouldNotify(_TourScope old) => false;
}

class _TourHostState extends State<TourHost>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  static _TourHostState? _active;

  final _targets = <String, List<_TourTargetState>>{};

  GuidedTour? _tour;
  TourMarks? _marks;
  Completer<TourEnd>? _done;
  ThemeData? _theme;
  NavigatorState? _navigator;
  _TourRoute? _route;
  FocusNode? _before;

  /// The step showing, as an index into the tour's steps.
  int _index = -1;

  /// The steps on screen now: this one's place among them, and how many.
  int _position = 0, _count = 0;
  bool _last = false;
  bool _canGoBack = false;

  /// The target's own rect, in this host's coordinates.
  Rect? _target;

  /// The cut-out moves from [_from] to [_to].
  Rect _from = Rect.zero, _to = Rect.zero;
  late final AnimationController _move = AnimationController(vsync: this);
  late final AnimationController _appear = AnimationController(vsync: this);
  late final AnimationController _card = AnimationController(vsync: this);
  late final Animation<double> _moveCurve = CurvedAnimation(
    parent: _move,
    curve: Motion.move,
  );

  /// Measures every frame for a short while after anything that could move
  /// a target: a step change, a scroll, a resize, a target appearing.
  late final Ticker _settle = createTicker(_tick);
  Duration _settleUntil = Duration.zero, _elapsed = Duration.zero;
  static final _settleSpan = Motion.long * 2;

  /// Steps counted when a tap-through step was tapped: a tab it opens hides
  /// the steps before it, which still count toward "2 of 6" (1.0,
  /// milestone 3).
  final _carried = <int>{};

  /// Menus, sheets and pages the tour let a step open, in the order they
  /// opened, and the step that opened each.
  final _popups = <Route<dynamic>>[];
  final _openers = <Route<dynamic>, int>{};
  bool _expectPopup = false, _closing = false, _advancing = false;
  bool _disposing = false;

  Offset? _down;
  int? _pointer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _disposing = true;
    if (_tour != null) _end(TourEnd.interrupted);
    WidgetsBinding.instance.removeObserver(this);
    _settle.dispose();
    _move.dispose();
    _appear.dispose();
    _card.dispose();
    super.dispose();
  }

  @override
  void didChangeMetrics() => _settleSoon();

  @override
  void didChangeTextScaleFactor() => _settleSoon();

  // Targets.

  void _register(_TourTargetState t) {
    (_targets[t.widget.id] ??= []).add(t);
    _settleSoon();
  }

  void _unregister(_TourTargetState t, {String? id}) {
    final key = id ?? t.widget.id;
    _targets[key]?.remove(t);
    if (_targets[key]?.isEmpty ?? false) _targets.remove(key);
    _settleSoon();
  }

  RenderBox? get _box {
    final box = context.findRenderObject();
    return box is RenderBox && box.hasSize ? box : null;
  }

  /// Where [t] is, or null when it isn't showing: not laid out, under a
  /// hidden tab or a covered page, offstage, see-through, or off screen
  /// with no scroll view to bring it in.
  Rect? _rectOf(_TourTargetState t) {
    final host = _box;
    if (!t.mounted || !t._ticking || host == null) return null;
    final box = t.context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    if (box.size.isEmpty) return null;
    RenderObject? o = box.parent;
    for (; o != null && o != host; o = o.parent) {
      if (o is RenderOffstage && o.offstage) return null;
      if (o is RenderOpacity && o.opacity == 0) return null;
      if (o is RenderAnimatedOpacity && o.opacity.value == 0) return null;
    }
    if (o == null) return null;
    final rect = MatrixUtils.transformRect(
      box.getTransformTo(host),
      Offset.zero & box.size,
    );
    if (!rect.overlaps(Offset.zero & host.size) &&
        Scrollable.maybeOf(t.context) == null) {
      return null;
    }
    return rect;
  }

  /// The scroll views around [t], the nearest first: each with what it
  /// scrolls to bring [t] in, and where in the host it shows its content.
  /// That leaves out what's drawn over it: a phone's pinned tab row over
  /// what's under the row, and the dock ([TourCover]).
  List<
    ({
      ScrollableState scroll,
      RenderObject inner,
      double top,
      double bottom,
      Rect area,
    })
  >
  _viewsOf(_TourTargetState t, RenderBox host) {
    final cover = t.context
        .getElementForInheritedWidgetOfExactType<TourCover>();
    final under = cover?.findRenderObject();
    final dock = under is RenderBox && under.hasSize
        ? MatrixUtils.transformRect(
                under.getTransformTo(host),
                Offset.zero & under.size,
              ).bottom -
              (cover!.widget as TourCover).bottom
        : double.infinity;
    final views =
        <
          ({
            ScrollableState scroll,
            RenderObject inner,
            double top,
            double bottom,
            Rect area,
          })
        >[];
    var at = t.context;
    for (
      var scroll = Scrollable.maybeOf(at);
      scroll != null;
      scroll = Scrollable.maybeOf(at)
    ) {
      final view = scroll.context.findRenderObject();
      final inner = at.findRenderObject();
      if (view is! RenderBox || !view.hasSize || inner == null) break;
      final box = MatrixUtils.transformRect(
        view.getTransformTo(host),
        Offset.zero & view.size,
      );
      var top = 0.0, bottom = 0.0;
      if (axisDirectionToAxis(scroll.axisDirection) == Axis.vertical) {
        for (RenderObject? o = inner; o != null && o != view; o = o.parent) {
          if (o.parent case final RenderPinnedTabs tabs) top += tabs.covers(o);
        }
        bottom = math.max(0, box.bottom - dock);
      }
      views.add((
        scroll: scroll,
        inner: inner,
        top: top,
        bottom: bottom,
        area: Rect.fromLTRB(
          box.left,
          box.top + top,
          box.right,
          box.bottom - bottom,
        ),
      ));
      at = scroll.context;
    }
    return views;
  }

  static const _slack = 0.5;

  /// How far the light reaches past what it's on.
  static const _reach = Space.sm;

  /// Between the light and the card.
  static const _gap = Space.md;

  final _cardKey = GlobalKey(debugLabel: 'Tour card');

  EdgeInsets _cardMargin(BuildContext context) =>
      MediaQuery.paddingOf(context) +
      EdgeInsets.all(Space.pageGutter(WidthClass.of(context)));

  /// What of [rect], [t]'s own, is lit: only the part its scroll views show,
  /// so a card taller than the page never lights the app bar, the pinned
  /// tabs or the dock over it.
  Rect _litOf(_TourTargetState t, Rect rect) {
    final host = _box;
    if (host == null) return rect;
    final views = _viewsOf(t, host);
    if (views.isEmpty) return rect;
    var area = Offset.zero & host.size;
    for (final view in views) {
      area = area.intersect(view.area);
    }
    // The cut side stops short by as far as the light reaches past it.
    const reach = _reach;
    final lit = Rect.fromLTRB(
      rect.left < area.left - _slack ? area.left + reach : rect.left,
      rect.top < area.top - _slack ? area.top + reach : rect.top,
      rect.right > area.right + _slack ? area.right - reach : rect.right,
      rect.bottom > area.bottom + _slack ? area.bottom - reach : rect.bottom,
    );
    // Still on its way in.
    return lit.width <= 0 || lit.height <= 0 ? rect : lit;
  }

  Rect? _litFor(int i) {
    final t = _stateFor(i);
    final rect = t == null ? null : _rectOf(t);
    return rect == null ? null : _litOf(t!, rect);
  }

  _TourTargetState? _stateFor(int i) {
    final tour = _tour;
    if (tour == null || i < 0 || i >= tour.steps.length) return null;
    for (final t in _targets[tour.steps[i].target] ?? const []) {
      if (_rectOf(t) != null) return t;
    }
    return null;
  }

  Rect? _rectFor(int i) {
    final t = _stateFor(i);
    return t == null ? null : _rectOf(t);
  }

  int? _nextShown(int from, int direction) {
    final steps = _tour?.steps.length ?? 0;
    for (var i = from + direction; i >= 0 && i < steps; i += direction) {
      if (_rectFor(i) != null) return i;
    }
    return null;
  }

  /// Recounts the steps on screen: a narrow window can leave some out.
  bool _recount() {
    final tour = _tour;
    if (tour == null) return false;
    var position = 0, count = 0;
    // A step counts among its own chapter's steps only; a tour with no
    // chapters counts them all.
    final chapter = tour.steps[_index].chapter;
    for (var i = 0; i < tour.steps.length; i++) {
      if (tour.steps[i].chapter != chapter) continue;
      if (i == _index || _counted(i)) {
        count++;
        if (i <= _index) position++;
      }
    }
    // On the first step inside a page, Back closes it.
    final back = _nextShown(_index, -1) != null || _popups.isNotEmpty;
    // Done on the tour's last step, not a chapter's. Steps under the pages
    // it opened come after them (a chapter after a plan's report).
    final last =
        _nextShown(_index, 1) == null &&
        (_popups.isEmpty || _index == tour.steps.length - 1);
    final changed =
        position != _position ||
        count != _count ||
        back != _canGoBack ||
        last != _last;
    _last = last;
    _position = position;
    _count = count;
    _canGoBack = back;
    return changed;
  }

  /// Whether step [i] counts toward "2 of 6": its target is on screen; or
  /// it points into a menu, sheet or tab that an earlier tap-through step on
  /// screen opens; or it counted before a tap-through hid it. So the count
  /// doesn't change as a menu opens and closes or a tab changes.
  bool _counted(int i) {
    if (_rectFor(i) != null || _carried.contains(i)) return true;
    final steps = _tour!.steps;
    // A chapter that opens with a tap-through (a section's tab): on that
    // step, the rest of the chapter counts, even past a step on screen
    // before it opens (the header's actions); once it's open, what shows.
    final chapter = steps[i].chapter;
    final first = chapter == null
        ? -1
        : steps.indexWhere((s) => s.chapter == chapter);
    final opening = first >= 0 && first < i && steps[first].tapThrough;
    // A tap-through counts only when what it taps is there (a phone's
    // Debts has no Payments tab), or when it's in a page or menu an earlier
    // counted step opens (a plan's report button, before the plan opens).
    if (steps[i].tapThrough) {
      return (opening && first == _index) || _inOpened(i);
    }
    if (opening && first == _index) return true;
    // Otherwise the nearest tap-through before it decides: one on screen
    // that opens what it's in (a plan's card, before its page opens). The
    // chapter's own tab doesn't: once it's open, what shows counts.
    for (var j = i - 1; j >= 0; j--) {
      if (steps[j].tapThrough) {
        if (opening && j == first) return false;
        return j == _index ||
            _rectFor(j) != null ||
            (steps[j].opens && _inOpened(j));
      }
      final t = _stateFor(j);
      if (t != null && !_inPopup(t)) return false;
    }
    return false;
  }

  /// Whether step [i] is inside what an earlier tap-through with `opens`
  /// opens, and that step counts.
  bool _inOpened(int i) {
    final steps = _tour!.steps;
    for (var j = i - 1; j >= 0; j--) {
      if (steps[j].tapThrough) {
        return steps[j].opens && (j == _index || _counted(j));
      }
      final t = _stateFor(j);
      if (t != null && !_inPopup(t)) return false;
    }
    return false;
  }

  bool _inPopup(_TourTargetState t) =>
      _popups.contains(ModalRoute.of(t.context)) ||
      AppMenuAnchor.contains(t.context);

  // Measuring.

  void _settleSoon() {
    if (_tour == null || !mounted) return;
    if (_settle.isActive) {
      _settleUntil = _elapsed + _settleSpan;
    } else {
      _elapsed = Duration.zero;
      _settleUntil = _settleSpan;
      _settle.start();
    }
  }

  void _tick(Duration elapsed) {
    _elapsed = elapsed;
    _measure();
    if (elapsed >= _settleUntil) _settle.stop();
  }

  void _measure() {
    if (_tour == null || _advancing) return;
    final rect = _litFor(_index);
    if (rect == null) {
      _lost();
      return;
    }
    final counted = _recount();
    if (rect == _target && !counted) return;
    setState(() {
      _target = rect;
      if (_move.isAnimating) {
        _to = rect;
      } else {
        _from = _to = rect;
      }
    });
  }

  /// The step's target went (a resize, a rotation): on to the next step on
  /// screen, or back, or the tour ends.
  void _lost() {
    final next = _nextShown(_index, 1) ?? _nextShown(_index, -1);
    if (next == null) {
      _end(TourEnd.empty);
    } else {
      _enter(next);
    }
  }

  // Steps.

  Future<TourEnd> _start(
    BuildContext from,
    GuidedTour tour,
    TourMarks? marks,
  ) async {
    _theme = Theme.of(from);
    _navigator = Navigator.maybeOf(from, rootNavigator: true);
    _tour = tour;
    _marks = marks;
    _index = -1;
    _carried.clear();
    final done = _done = Completer<TourEnd>();
    // A lead whose target isn't there (the section has records): what it
    // does happens first, and the tour starts after it.
    final lead = tour.steps.firstOrNull;
    if (lead != null && lead.lead && _rectFor(0) == null) {
      _advancing = true;
      lead.onAction!();
      await _frames();
      await _until(tour, () => _nextShown(0, 1) != null);
      _advancing = false;
      if (_tour != tour || !mounted) return done.future;
    }
    final first = _nextShown(-1, 1);
    if (first == null) {
      _tour = null;
      _done = null;
      return TourEnd.empty;
    }
    AppMenuAnchor.closeAll();
    _before = FocusManager.instance.primaryFocus;
    _active = this;
    TourGate.set(true);
    // Back and Esc reach the tour through a route of its own on top. Back
    // on the first step inside a page closes the page instead.
    final route = _route = _TourRoute(() {
      if (!_leavePage()) _end(TourEnd.skipped);
    });
    _navigator?.push(route);
    _appear.duration = Motion.of(context, Motion.short);
    _appear.forward(from: 0);
    final rect = _litFor(first)!;
    _from = _to = rect;
    _enter(first, move: false);
    return done.future;
  }

  void _enter(int i, {bool move = true}) {
    final t = _stateFor(i);
    if (t == null) return;
    setState(() => _index = i);
    _keepOrClosePopups(t, i);
    final rect = _litFor(i);
    if (rect != null) {
      final now = Rect.lerp(_from, _to, _moveCurve.value) ?? rect;
      setState(() {
        _target = rect;
        _from = move ? now : rect;
        _to = rect;
      });
    }
    _recount();
    _move.duration = Motion.of(context, Motion.medium);
    _move.forward(from: move ? 0 : 1);
    _card.duration = Motion.of(context, Motion.short);
    _card.forward(from: 0);
    unawaited(_reveal(t));
    _announce();
    _settleSoon();
  }

  /// Scrolls the target into view when part of it is hidden, by any of the
  /// scroll views around it (a tab's own row, then the page) or by what's
  /// drawn over them: to the middle of what they show. When the step's card
  /// doesn't fit beside it there, its top goes to the top instead, so the
  /// card covers its end and never its title (picked 24 Dec).
  Future<void> _reveal(_TourTargetState t) async {
    final step = _index;
    // The step's card, laid out.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || _tour == null || _index != step || !t.mounted) return;
    final host = _box;
    final target = t.context.findRenderObject();
    final rect = _rectOf(t);
    if (host == null || target == null || rect == null) return;
    final views = _viewsOf(t, host);
    var area = Offset.zero & host.size;
    for (final view in views) {
      area = area.intersect(view.area);
    }
    if (views.isEmpty) return;
    final shown =
        rect.left >= area.left - _slack &&
        rect.top >= area.top - _slack &&
        rect.right <= area.right + _slack &&
        rect.bottom <= area.bottom + _slack;
    final card = switch (_cardKey.currentContext?.findRenderObject()) {
      final RenderBox box when box.hasSize => box.size,
      _ => Size.zero,
    };
    final room = _cardMargin(context).deflateRect(Offset.zero & host.size);
    bool fits(double top) => TourPlacement.fits(
      Rect.fromLTWH(
        rect.left,
        top,
        rect.width,
        rect.height,
      ).inflate(_reach),
      card,
      room,
      gap: _gap,
      desktop: Density.of(context),
    );
    if (shown && fits(rect.top)) return;
    final middle = area.center.dy - rect.height / 2;
    final atTop = !fits(middle) || rect.height > area.height;
    final duration = Motion.of(context, Motion.medium);
    await Future.wait([
      for (final view in views)
        view.scroll.position.ensureVisible(
          view.inner,
          // The top, or the middle, of what isn't covered, not of the whole
          // view. A tab's row always goes to its middle.
          alignment: switch (view.scroll.position.viewportDimension -
              rect.height) {
            _ when view.scroll.position.axis == Axis.horizontal => .5,
            final spare when spare.abs() <= _slack => .5,
            final spare when atTop => (view.top + _reach) / spare,
            final spare => .5 + (view.top - view.bottom) / 2 / spare,
          },
          duration: duration,
          curve: Motion.move,
          targetRenderObject: target,
        ),
    ]);
    _settleSoon();
  }

  void _announce() {
    final step = _tour?.steps[_index];
    if (step == null || !mounted) return;
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        [
          if (!step.lead) ?_tour?.label,
          ?step.chapter,
          step.lead
              ? '${step.title}. ${step.body}'
              : 'Step $_position of $_count. ${step.title}. ${step.body}',
        ].join('. '),
        Directionality.of(context),
      ),
    );
  }

  /// Before a tap-through's tap: what counts now keeps counting.
  void _carry() {
    final tour = _tour;
    if (tour == null) return;
    for (var i = 0; i <= _index && i < tour.steps.length; i++) {
      if (i == _index || _counted(i)) _carried.add(i);
    }
  }

  void _next() {
    final tour = _tour;
    if (tour == null || _advancing) return;
    final step = tour.steps[_index];
    if (step.lead) {
      unawaited(_leadOn());
      return;
    }
    if (step.tapThrough) {
      _carry();
      _expectPopup = step.opens;
      _stateFor(_index)?.widget.onActivate?.call();
      unawaited(_afterTap());
      return;
    }
    final next = _nextShown(_index, 1);
    if (next != null) {
      _enter(next);
    } else if (_popups.isNotEmpty && _index < tour.steps.length - 1) {
      unawaited(_pastPages());
    } else {
      _end(TourEnd.finished);
    }
  }

  /// Past the last step inside the pages the tour opened: they close, and
  /// the tour goes on with the next step under them, or ends.
  Future<void> _pastPages() async {
    final tour = _tour;
    if (tour == null || _advancing) return;
    final index = _index;
    _advancing = true;
    _closePopups();
    await _frames();
    await _until(tour, () => _nextShown(index, 1) != null);
    _advancing = false;
    if (_tour != tour || _index != index) return;
    final next = _nextShown(index, 1);
    if (next == null) {
      _end(TourEnd.finished);
    } else {
      _enter(next);
    }
  }

  void _back() {
    if (_tour == null || _advancing) return;
    final previous = _nextShown(_index, -1);
    if (previous != null) {
      _enter(previous);
    } else {
      _leavePage();
    }
  }

  /// A few frames, for what a tap or a lead changed to build.
  Future<void> _frames([int count = 2]) async {
    for (var i = 0; i < count; i++) {
      SchedulerBinding.instance.scheduleFrame();
      await SchedulerBinding.instance.endOfFrame;
    }
  }

  /// How long a page a step opened may take to draw what the next step
  /// points at (a phone's monthly report draws once it has opened).
  static const _waitSpan = Duration(seconds: 5);

  /// Frames until [done], [tour] ends, or [span] passes.
  Future<void> _until(
    GuidedTour tour,
    bool Function() done, {
    Duration span = _waitSpan,
  }) async {
    Duration? from;
    while (_tour == tour && mounted && !done()) {
      await _frames(1);
      final now = SchedulerBinding.instance.currentSystemFrameTimeStamp;
      from ??= now;
      if (now - from > span) return;
    }
  }

  /// The lead's button: what it does, then the first step after it once
  /// that's on screen.
  Future<void> _leadOn() async {
    final tour = _tour;
    if (tour == null || _advancing) return;
    final index = _index;
    _advancing = true;
    tour.steps[index].onAction!();
    await _frames();
    await _until(tour, () => _nextShown(index, 1) != null);
    _advancing = false;
    if (_tour != tour || _index != index) return;
    final next = _nextShown(index, 1);
    if (next == null) {
      _end(TourEnd.empty);
    } else {
      _enter(next);
    }
  }

  /// A tap-through step's target was tapped (or its button pressed): let
  /// what it does build, then carry on.
  Future<void> _afterTap() async {
    final tour = _tour;
    if (tour == null || _advancing) return;
    final index = _index;
    _advancing = true;
    await _frames();
    // A page takes a moment to open and draw: wait for a step inside it.
    if (_popups.isNotEmpty) {
      await _until(tour, () {
        final next = _nextShown(index, 1);
        return next != null && _inPopup(_stateFor(next)!);
      });
      await _pastEmpty(tour, index);
    }
    _advancing = false;
    if (_tour != tour || _index != index) {
      _expectPopup = false;
      return;
    }
    final next = _nextShown(index, 1);
    if (next == null) {
      _end(TourEnd.finished);
    } else {
      _enter(next);
    }
    _expectPopup = false;
  }

  /// What the step at [index] opened has no step to show (1.0, milestone 5):
  /// it closes, then the pages under it, until a later step is on screen, so
  /// a tap-through never leaves the tour stuck or drops what comes after it.
  Future<void> _pastEmpty(GuidedTour tour, int index) async {
    while (_tour == tour &&
        _index == index &&
        _popups.isNotEmpty &&
        _nextShown(index, 1) == null) {
      _closePopups(from: _popups.length - 1);
      await _frames();
      await _until(tour, () => _nextShown(index, 1) != null, span: _settleSpan);
    }
  }

  Future<void> _end(TourEnd how) async {
    final tour = _tour;
    if (tour == null) return;
    // Going away with the app: its navigator is going too.
    if (!_disposing) _closePopups();
    // Still under the gate, so the marks are all that's saved.
    if (how == TourEnd.finished || how == TourEnd.skipped) {
      _marks?.markTourSeen(tour.id);
    }
    final route = _route;
    final navigator = _navigator;
    if (!_disposing && route != null && route.isActive) {
      navigator?.removeRoute(route);
    }
    _route = null;
    _navigator = null;
    _tour = null;
    _marks = null;
    _index = -1;
    _carried.clear();
    _target = null;
    _advancing = _expectPopup = false;
    _settle.stop();
    if (_active == this) _active = null;
    TourGate.set(false);
    final before = _before;
    _before = null;
    if (mounted && !_disposing) {
      setState(() {});
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (before != null &&
            before.context != null &&
            before.canRequestFocus) {
          before.requestFocus();
        }
      });
    }
    final done = _done;
    _done = null;
    done?.complete(how);
  }

  // Menus, sheets and other routes.

  void _routePushed(Route<dynamic> route, NavigatorState? navigator) {
    if (_tour == null || route == _route) return;
    // A menu or sheet over the app, or a page in its sections (a plan, its
    // monthly report: 1.0, milestone 4), that the step opens.
    final asked = route is PopupRoute
        ? navigator == _navigator
        : route is PageRoute;
    if (_expectPopup && asked) {
      _popups.add(route);
      _openers[route] = _index;
      return;
    }
    // Not this step's: a form or page never opens during a tour.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (route.isActive) route.navigator?.removeRoute(route);
    });
  }

  void _routeGone(Route<dynamic> route) {
    if (_closing || !_popups.remove(route)) return;
    // Closed by Back while its steps showed: back to the step that opened
    // it, once it shows again.
    final opener = _openers.remove(route);
    if (opener != null) unawaited(_returnTo(opener));
  }

  /// Back on the first step inside a page a step opened: the page closes
  /// and the step that opened it shows again. False with none open.
  bool _leavePage() {
    if (_popups.isEmpty || _advancing) return false;
    final opener = _openers[_popups.last]!;
    _closePopups(from: _popups.length - 1);
    unawaited(_returnTo(opener));
    return true;
  }

  Future<void> _returnTo(int opener) async {
    final tour = _tour;
    if (tour == null) return;
    _advancing = true;
    await _until(tour, () => _stateFor(opener) != null);
    _advancing = false;
    if (_tour == tour && mounted && _stateFor(opener) != null) {
      _enter(opener);
    }
  }

  /// Closes what's open past the step's target: the routes above the one
  /// it's in, and those its own step or a later one opened. A menu the
  /// target isn't in closes too: a press on Next closes one by itself, an
  /// arrow key doesn't.
  void _keepOrClosePopups(_TourTargetState t, int i) {
    final inMenu = AppMenuAnchor.contains(t.context);
    if (!inMenu) AppMenuAnchor.closeAll();
    if (_popups.isEmpty) return;
    final own = ModalRoute.of(t.context);
    var inside = own == null ? -1 : _popups.indexOf(own);
    if (inside < 0 && inMenu) {
      inside = _popups.length - 1;
    }
    var keep = 0;
    while (keep < _popups.length &&
        keep <= inside &&
        _openers[_popups[keep]]! < i) {
      keep++;
    }
    if (keep < _popups.length) _closePopups(from: keep);
  }

  /// Closes the routes from [from] up, the top first.
  void _closePopups({int from = 0}) {
    _closing = true;
    final closing = _popups.sublist(from).reversed.toList();
    _popups.removeRange(from, _popups.length);
    for (final route in closing) {
      _openers.remove(route);
      if (route.isCurrent) {
        route.navigator?.pop();
      } else if (route.isActive) {
        route.navigator?.removeRoute(route);
      }
    }
    if (from == 0) AppMenuAnchor.closeAll();
    _closing = false;
  }

  // Input.

  Offset? _local(Offset global) => _box?.globalToLocal(global);

  bool _tapThroughAt(Offset global) {
    final tour = _tour;
    final target = _target;
    final local = _local(global);
    return tour != null &&
        !_advancing &&
        _index >= 0 &&
        tour.steps[_index].tapThrough &&
        target != null &&
        local != null &&
        target.contains(local);
  }

  void _pointerDown(PointerDownEvent e) {
    final hit = _tapThroughAt(e.position);
    _down = hit ? e.position : null;
    _pointer = hit ? e.pointer : null;
    // The target's own tap runs before the tour hears of it, so a menu or
    // sheet it opens is expected from the press.
    if (hit) {
      _carry();
      _expectPopup = _tour!.steps[_index].opens;
    }
  }

  void _pointerUp(PointerUpEvent e) {
    final down = _down;
    _down = null;
    if (down == null || e.pointer != _pointer) return;
    if ((e.position - down).distance > kTouchSlop ||
        !_tapThroughAt(e.position)) {
      _expectPopup = false;
      return;
    }
    // After the target's own tap has run.
    scheduleMicrotask(() => unawaited(_afterTap()));
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    if (key == LogicalKeyboardKey.escape) {
      _end(TourEnd.skipped);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      rtl ? _back() : _next();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      rtl ? _next() : _back();
      return KeyEventResult.handled;
    }
    // Tab moves between the card's buttons, Enter and Space press them;
    // nothing else (Ctrl+N, Ctrl+K, Alt+←) reaches the app behind.
    final passes =
        key == LogicalKeyboardKey.tab ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.space;
    return passes ? KeyEventResult.ignored : KeyEventResult.handled;
  }

  // Build.

  @override
  Widget build(BuildContext context) {
    final tour = _tour;
    final running = tour != null && _index >= 0;
    return _TourScope(
      host: this,
      child: Listener(
        onPointerDown: _tour == null ? null : _pointerDown,
        onPointerUp: _tour == null ? null : _pointerUp,
        onPointerCancel: (_) {
          _down = null;
          if (!_advancing) _expectPopup = false;
        },
        child: NotificationListener<ScrollNotification>(
          onNotification: (_) {
            _settleSoon();
            return false;
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              ExcludeFocus(
                excluding: running,
                child: ExcludeSemantics(
                  excluding: running,
                  child: widget.child,
                ),
              ),
              if (running)
                Positioned.fill(
                  child: Theme(
                    data: _theme ?? Theme.of(context),
                    child: FadeTransition(
                      opacity: _appear,
                      child: FocusScope(
                        autofocus: true,
                        onKeyEvent: _key,
                        // Its own overlay: the card's tooltips sit above
                        // the app's navigator.
                        child: Overlay.wrap(child: _layer(tour.steps[_index])),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _layer(TourStep step) => Builder(
    builder: (context) {
      final c = CraftTheme.of(context);
      const lit = _reach;
      final radius = Radii.controlOf(context) + lit;
      return Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: AnimatedBuilder(
              animation: _moveCurve,
              builder: (context, _) {
                final hole = Rect.lerp(_from, _to, _moveCurve.value);
                return CustomPaint(
                  painter: TourDimPainter(
                    hole: hole == null
                        ? null
                        : RRect.fromRectAndRadius(
                            hole.inflate(lit),
                            Radius.circular(radius),
                          ),
                    scrim: c.modalScrim,
                    ring: c.highContrast ? c.text : c.focus,
                    ringWidth: Space.xxs,
                  ),
                );
              },
            ),
          ),
          TourBarrier(passThrough: step.tapThrough ? _target : null),
          CustomSingleChildLayout(
            delegate: TourPlacement(
              lit: _to.inflate(lit),
              margin: _cardMargin(context),
              gap: _gap,
              maxWidth: Space.popoverMaxWidth,
              desktop: Density.of(context),
            ),
            child: FadeTransition(
              key: _cardKey,
              opacity: _card,
              child: TourCard(
                key: ValueKey(_index),
                step: step,
                label: step.lead ? null : _tour?.label,
                position: _position,
                count: _count,
                last: _last,
                canGoBack: _canGoBack,
                onNext: _next,
                onBack: _back,
                onSkip: () => _end(TourEnd.skipped),
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// The tour's own route, on top of the root navigator while it runs: Back
/// and the app's Esc ask it to pop, which ends the tour. It draws nothing
/// and takes no focus: its one overlay entry is empty, so taps pass it.
class _TourRoute extends OverlayRoute<void> {
  _TourRoute(this.onBack)
    : super(
        requestFocus: false,
        settings: const RouteSettings(name: 'guided-tour'),
      );
  final VoidCallback onBack;

  @override
  Iterable<OverlayEntry> createOverlayEntries() => [
    OverlayEntry(builder: (_) => const SizedBox.shrink()),
  ];

  @override
  RoutePopDisposition get popDisposition => RoutePopDisposition.doNotPop;

  @override
  void onPopInvokedWithResult(bool didPop, void result) {
    super.onPopInvokedWithResult(didPop, result);
    if (!didPop) onBack();
  }
}
