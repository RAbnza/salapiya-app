import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../cue.dart';
import '../theme.dart';
import 'focus_ring.dart';
import 'dashboard.dart' show TouchArea;
import 'tour.dart' show TourTarget;

/// Tabs that switch between views of one page. Each tab's key is
/// `ValueKey(value)`.
///
/// Windows: underline tabs. The selected tab is `primary` with a 2 px
/// underline on the row's divider hairline; the row scrolls sideways when
/// it doesn't fit. Each tab is `hitTarget` tall (32).
///
/// A phone (since 24 November, replacing three tabs and More): every tab
/// as a pill in one line, the open one filled `primary`. The row scrolls
/// sideways, fades at an edge with more beyond it, and brings the open
/// pill into view. Each pill keeps a 48 touch area.
///
/// [breaks] (since 0.8, Simpler groups) are the indexes of tabs that start a
/// new group: a short divider stands before each, so a long row reads as a
/// few groups of tabs.
///
/// [tourIds] (since 1.0) names the tabs a guided tour can point at: each
/// becomes a `TourTarget` with that id, which a tap-through step selects.
class AppTabs<T> extends StatelessWidget {
  const AppTabs({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onSelected,
    this.breaks = const {},
    this.tourIds,
  });
  final List<(T, String)> tabs;
  final T selected;
  final ValueChanged<T> onSelected;
  final Set<int> breaks;
  final String Function(T value)? tourIds;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final style = Theme.of(context).textTheme.labelLarge;
    final phone = !isDesktop(context);
    // A tab change ticks (0.9, §10), only when it changes.
    void select(T value) {
      if (value != selected) Cue.selection(context);
      onSelected(value);
    }

    Widget semantics({
      required T value,
      required Key key,
      required String label,
      required bool on,
      required VoidCallback onTap,
      required Widget child,
    }) {
      final tab = Semantics(
        key: key,
        container: true,
        onTap: onTap,
        button: true,
        selected: on,
        inMutuallyExclusiveGroup: true,
        label: label,
        excludeSemantics: true,
        child: _Reveal(selected: on, child: child),
      );
      final id = tourIds?.call(value);
      return id == null
          ? tab
          : TourTarget(id: id, onActivate: onTap, child: tab);
    }

    if (phone) {
      return _PillRow(
        children: [
          for (final (i, (value, label)) in tabs.indexed) ...[
            if (i > 0)
              breaks.contains(i)
                  ? _TabBreak(height: Space.xl, gap: Space.sm)
                  : const SizedBox(width: Space.sm),
            semantics(
              value: value,
              key: ValueKey(value),
              label: label,
              on: value == selected,
              onTap: () => select(value),
              child: TouchArea(
                onTap: () => select(value),
                child: Pressable(
                  press: false,
                  onTap: () => select(value),
                  radius: Radii.pill,
                  color: value == selected ? c.primary : c.subtle,
                  hoverColor: value == selected ? c.primary : null,
                  border: c.highContrast ? Border.all(color: c.text) : null,
                  padding: const EdgeInsets.symmetric(
                    horizontal: Space.md,
                    vertical: Space.xs + Space.xxs,
                  ),
                  child: Text(
                    label,
                    style: style?.copyWith(
                      color: value == selected ? c.onPrimary : c.text,
                      fontWeight: value == selected
                          ? FontWeight.w600
                          : FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.divider)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final (i, (value, label)) in tabs.indexed) ...[
              if (i > 0)
                breaks.contains(i)
                    ? Padding(
                        padding: EdgeInsets.only(
                          bottom: (hitTarget(context) - Space.lg) / 2,
                        ),
                        child: _TabBreak(height: Space.lg, gap: Space.md),
                      )
                    : const SizedBox(width: Space.md),
              semantics(
                value: value,
                key: ValueKey(value),
                label: label,
                on: value == selected,
                onTap: () => select(value),
                child: Pressable(
                  press: false,
                  onTap: () => select(value),
                  child: Container(
                    constraints: BoxConstraints(minHeight: hitTarget(context)),
                    padding: const EdgeInsets.symmetric(horizontal: Space.xs),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          width: Space.xxs,
                          color: value == selected
                              ? c.primary
                              : Colors.transparent,
                        ),
                      ),
                    ),
                    child: Text(
                      label,
                      style: style?.copyWith(
                        color: value == selected ? c.primary : c.secondary,
                        fontWeight: value == selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The short line between two groups of tabs, [gap] each side of it.
class _TabBreak extends StatelessWidget {
  const _TabBreak({required this.height, required this.gap});
  final double height, gap;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    return ExcludeSemantics(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: gap),
        child: SizedBox(
          width: Space.xxs / 2,
          height: height,
          child: ColoredBox(color: c.highContrast ? c.text : c.divider),
        ),
      ),
    );
  }
}

/// A phone's pills in one line that scrolls sideways, fading at an edge
/// with more beyond it, so the row reads as one that goes on.
class _PillRow extends StatefulWidget {
  const _PillRow({required this.children});
  final List<Widget> children;
  @override
  State<_PillRow> createState() => _PillRowState();
}

class _PillRowState extends State<_PillRow> {
  bool before = false, after = false;

  bool update(ScrollMetrics m) {
    final b = m.extentBefore > 0, a = m.extentAfter > 0;
    if (b != before || a != after) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          before = b;
          after = a;
        });
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (n) => update(n.metrics),
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) => update(n.metrics),
        child: ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (rect) {
            final fade = rect.width <= 0
                ? 0.0
                : math.min(Space.xl / rect.width, .25);
            return LinearGradient(
              colors: [
                before ? Colors.transparent : c.text,
                c.text,
                c.text,
                after ? Colors.transparent : c.text,
              ],
              stops: [0, fade, 1 - fade, 1],
            ).createShader(rect);
          },
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: widget.children),
          ),
        ),
      ),
    );
  }
}

/// Brings the selected tab into view when the row doesn't fit. It moves only
/// the row, never the page around it.
class _Reveal extends StatefulWidget {
  const _Reveal({required this.selected, required this.child});
  final bool selected;
  final Widget child;
  @override
  State<_Reveal> createState() => _RevealState();
}

class _RevealState extends State<_Reveal> {
  void reveal() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted || !widget.selected) return;
    final tab = context.findRenderObject();
    final row = Scrollable.maybeOf(context)?.position;
    if (tab != null && row != null && row.hasContentDimensions) {
      row.ensureVisible(tab, alignment: .5);
    }
  });

  @override
  void initState() {
    super.initState();
    if (widget.selected) reveal();
  }

  @override
  void didUpdateWidget(_Reveal old) {
    super.didUpdateWidget(old);
    if (widget.selected && !old.selected) reveal();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// A section's tab row over what it switches, [gap] apart. On a phone the
/// row stays in view: once whatever is above it (the date row) has scrolled
/// away, it stops at the top of the page's scroller, under the app bar, and
/// the content moves under it. On Windows the row scrolls with the page,
/// because the sidebar already keeps the tabs in view.
///
/// It works inside the scroller that's already there: the row is painted
/// where the scroll leaves it, so nothing about the page's layout changes.
class PinnedTabs extends MultiChildRenderObjectWidget {
  PinnedTabs({
    super.key,
    required Widget tabs,
    required this.gap,
    required Widget child,
    this.pinned,
  }) : super(children: [tabs, child]);
  final double gap;

  /// Defaults to phones: Android, not Windows.
  final bool? pinned;

  /// Brings the tabs under [key] back to where they pin, when the page has
  /// scrolled past them, so a newly picked tab opens at its top.
  static void settle(GlobalKey key) {
    final box = key.currentContext?.findRenderObject();
    if (box is RenderPinnedTabs && box.attached) box.settle();
  }

  ScrollPosition? _position(BuildContext context) =>
      (pinned ?? !isDesktop(context))
      ? Scrollable.maybeOf(context, axis: Axis.vertical)?.position
      : null;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderPinnedTabs(gap, _position(context), CraftTheme.of(context).canvas);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderPinnedTabs renderObject,
  ) => renderObject
    ..gap = gap
    ..position = _position(context)
    ..background = CraftTheme.of(context).canvas;
}

class _PinnedData extends ContainerBoxParentData<RenderBox> {}

/// The tab row first, then the content. The content paints first and the
/// row over it, moved down by however far the page has scrolled past it.
class RenderPinnedTabs extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _PinnedData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _PinnedData> {
  RenderPinnedTabs(this._gap, this._position, this._background);

  double _gap;
  set gap(double value) {
    if (value == _gap) return;
    _gap = value;
    markNeedsLayout();
  }

  Color _background;
  set background(Color value) {
    if (value == _background) return;
    _background = value;
    markNeedsPaint();
  }

  ScrollPosition? _position;
  set position(ScrollPosition? value) {
    if (identical(value, _position)) return;
    if (attached) _position?.removeListener(markNeedsPaint);
    _position = value;
    if (attached) _position?.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  /// How far down the row is drawn from where it was laid out.
  double _shift = 0;

  RenderBox get _bar => firstChild!;
  RenderBox get _body => lastChild!;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _PinnedData) child.parentData = _PinnedData();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _position?.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _position?.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  double computeMinIntrinsicWidth(double height) => math.max(
    _bar.getMinIntrinsicWidth(double.infinity),
    _body.getMinIntrinsicWidth(double.infinity),
  );

  @override
  double computeMaxIntrinsicWidth(double height) => math.max(
    _bar.getMaxIntrinsicWidth(double.infinity),
    _body.getMaxIntrinsicWidth(double.infinity),
  );

  @override
  double computeMinIntrinsicHeight(double width) =>
      _bar.getMinIntrinsicHeight(width) +
      _gap +
      _body.getMinIntrinsicHeight(width);

  @override
  double computeMaxIntrinsicHeight(double width) =>
      _bar.getMaxIntrinsicHeight(width) +
      _gap +
      _body.getMaxIntrinsicHeight(width);

  BoxConstraints _inner(BoxConstraints constraints) => BoxConstraints(
    minWidth: constraints.minWidth,
    maxWidth: constraints.maxWidth,
  );

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final inner = _inner(constraints);
    final bar = _bar.getDryLayout(inner), body = _body.getDryLayout(inner);
    return constraints.constrain(
      Size(math.max(bar.width, body.width), bar.height + _gap + body.height),
    );
  }

  @override
  void performLayout() {
    final inner = _inner(constraints);
    _bar.layout(inner, parentUsesSize: true);
    _body.layout(inner, parentUsesSize: true);
    (_bar.parentData! as _PinnedData).offset = Offset.zero;
    (_body.parentData! as _PinnedData).offset = Offset(
      0,
      _bar.size.height + _gap,
    );
    size = constraints.constrain(
      Size(
        math.max(_bar.size.width, _body.size.width),
        _bar.size.height + _gap + _body.size.height,
      ),
    );
  }

  /// After a tab change (0.9, §7): when the page has scrolled past the row,
  /// scroll back to where it starts to pin, so the new tab opens at its top,
  /// right under the row, not at the old tab's offset. Nothing on Windows,
  /// where the row doesn't pin.
  void settle() {
    final position = _position;
    final viewport = RenderAbstractViewport.maybeOf(this);
    if (position == null || viewport == null || !position.hasPixels) return;
    final top = viewport.getOffsetToReveal(this, 0).offset;
    if (position.pixels > top) {
      position.jumpTo(math.max(top, position.minScrollExtent));
    }
  }

  /// How much of the top of the page the row covers over [child], once it
  /// pins: its height over the content, nothing over the row itself or
  /// where it doesn't pin (1.0, for a tour's light).
  double covers(RenderObject child) =>
      _position != null && child == _body ? _bar.size.height : 0;

  /// How far the page has scrolled past the row's own place, kept within
  /// this box so the row leaves with the last of its content.
  double _scrolledPast() {
    final position = _position;
    final viewport = RenderAbstractViewport.maybeOf(this);
    if (position == null || viewport == null || !position.hasPixels) return 0;
    final top = viewport.getOffsetToReveal(this, 0).offset;
    return (position.pixels - top).clamp(
      0.0,
      math.max(0.0, size.height - _bar.size.height),
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    context.paintChild(
      _body,
      offset + (_body.parentData! as _PinnedData).offset,
    );
    _shift = _scrolledPast();
    if (_shift > 0) {
      // The page's own colour behind the row, a gutter wider each side, so
      // nothing scrolling under it shows through.
      context.canvas.drawRect(
        Rect.fromLTWH(
          offset.dx - Space.lg,
          offset.dy + _shift,
          size.width + Space.lg * 2,
          _bar.size.height,
        ),
        Paint()..color = _background,
      );
    }
    context.paintChild(_bar, offset + Offset(0, _shift));
  }

  /// Something in the content asked to be brought into view: keyboard
  /// focus, or a screen reader. It asks for the row's height above it too,
  /// so it comes to rest under the pinned row and not behind it.
  @override
  void showOnScreen({
    RenderObject? descendant,
    Rect? rect,
    Duration duration = Duration.zero,
    Curve curve = Curves.ease,
  }) {
    var inBar = false;
    for (var o = descendant; o != null && o != this; o = o.parent) {
      if (o == _bar) inBar = true;
    }
    if (_position == null || descendant == null || inBar) {
      return super.showOnScreen(
        descendant: descendant,
        rect: rect,
        duration: duration,
        curve: curve,
      );
    }
    final bounds = rect ?? descendant.paintBounds;
    super.showOnScreen(
      descendant: descendant,
      rect: Rect.fromLTRB(
        bounds.left,
        bounds.top - _bar.size.height - _gap,
        bounds.right,
        bounds.bottom,
      ),
      duration: duration,
      curve: curve,
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    if (child == _bar) {
      transform.translateByDouble(0, _shift, 0, 1);
    } else {
      super.applyPaintTransform(child, transform);
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    // The row is on top, so it's asked first, where it's drawn.
    final onBar = result.addWithPaintOffset(
      offset: Offset(0, _shift),
      position: position,
      hitTest: (result, transformed) =>
          _bar.hitTest(result, position: transformed),
    );
    if (onBar) return true;
    // Under the pinned row the content is covered, so it takes no touch.
    if (_shift > 0 &&
        position.dy >= _shift &&
        position.dy < _shift + _bar.size.height) {
      return false;
    }
    final at = (_body.parentData! as _PinnedData).offset;
    return result.addWithPaintOffset(
      offset: at,
      position: position,
      hitTest: (result, transformed) =>
          _body.hitTest(result, position: transformed),
    );
  }
}
