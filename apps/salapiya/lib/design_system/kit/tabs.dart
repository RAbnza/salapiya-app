import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../theme.dart';
import 'focus_ring.dart';
import 'modals.dart';
import 'rows.dart';

/// Underline tabs that switch between views of one page. The selected tab
/// is `primary` with a 2 px underline on the row's divider hairline; the row
/// scrolls sideways when it doesn't fit. Each tab is `hitTarget` tall (32 on
/// Windows, 48 on Android). Each tab's key is `ValueKey(value)`.
///
/// On a phone a row of more than [phoneMax] tabs shows the first three, then
/// More, which opens a sheet listing the rest. While one of those is open
/// the fourth tab reads its name, so the row always says where you are.
/// Windows shows every tab.
class AppTabs<T> extends StatelessWidget {
  const AppTabs({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onSelected,
  });
  final List<(T, String)> tabs;
  final T selected;
  final ValueChanged<T> onSelected;

  /// The most tabs a phone's row shows; with more, the last place is More.
  static const phoneMax = 4;

  /// More's key, whatever it reads.
  static const moreKey = ValueKey('tabs-more');

  Future<void> _more(BuildContext context, List<(T, String)> rest) async {
    final chosen = await showAppSheet<(T,)>(
      context,
      title: 'More',
      primary: null,
      secondary: const ModalAction.cancel(label: 'Close'),
      body: Builder(
        builder: (sheet) => ListGroup(
          children: [
            for (final (value, label) in rest)
              ListRow(
                key: ValueKey('tabs-more-$label'),
                title: label,
                trailing: value == selected
                    ? Icon(Icons.check, color: CraftTheme.of(sheet).primary)
                    : null,
                onTap: () => Navigator.pop(sheet, (value,)),
              ),
          ],
        ),
      ),
    );
    if (chosen != null) onSelected(chosen.$1);
  }

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final style = Theme.of(context).textTheme.labelLarge;
    final folds = !isDesktop(context) && tabs.length > phoneMax;
    final row = folds ? tabs.take(phoneMax - 1).toList() : tabs;
    final rest = folds ? tabs.skip(phoneMax - 1).toList() : <(T, String)>[];
    final inRest = rest.where((t) => t.$1 == selected).firstOrNull;

    Widget tab({
      required Key key,
      required String label,
      required String spoken,
      required bool on,
      required VoidCallback onTap,
      bool opens = false,
    }) => Semantics(
      container: true,
      onTap: onTap,
      button: true,
      selected: on,
      inMutuallyExclusiveGroup: true,
      label: spoken,
      excludeSemantics: true,
      child: _Reveal(
        selected: on,
        child: Pressable(
          key: key,
          onTap: onTap,
          child: Container(
            constraints: BoxConstraints(minHeight: hitTarget(context)),
            padding: const EdgeInsets.symmetric(horizontal: Space.xs),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  width: Space.xxs,
                  color: on ? c.primary : Colors.transparent,
                ),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: style?.copyWith(
                    color: on ? c.primary : c.secondary,
                    fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
                if (opens)
                  Icon(
                    Icons.expand_more,
                    size: Space.lg,
                    color: on ? c.primary : c.secondary,
                  ),
              ],
            ),
          ),
        ),
      ),
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.divider)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final (i, (value, label)) in row.indexed) ...[
              if (i > 0) const SizedBox(width: Space.md),
              tab(
                key: ValueKey(value),
                label: label,
                spoken: label,
                on: value == selected,
                onTap: () => onSelected(value),
              ),
            ],
            if (folds) ...[
              const SizedBox(width: Space.md),
              tab(
                key: moreKey,
                label: inRest?.$2 ?? 'More',
                spoken: inRest == null
                    ? 'More tabs'
                    : '${inRest.$2}. More tabs',
                on: inRest != null,
                onTap: () => _more(context, rest),
                opens: true,
              ),
            ],
          ],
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

  ScrollPosition? _position(BuildContext context) =>
      (pinned ?? !isDesktop(context))
      ? Scrollable.maybeOf(context, axis: Axis.vertical)?.position
      : null;

  @override
  RenderObject createRenderObject(BuildContext context) => RenderPinnedTabs(
    gap,
    _position(context),
    CraftTheme.of(context).canvas,
  );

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
