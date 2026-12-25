import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../theme.dart';
import 'buttons.dart';
import 'focus_ring.dart';
import 'status.dart';
import 'tour.dart' show TourStep;

/// The tour's dim: `modalScrim` over everything but [hole], with a ring of
/// [ring] around it so the lit part reads on dark and in high contrast.
class TourDimPainter extends CustomPainter {
  const TourDimPainter({
    required this.hole,
    required this.scrim,
    required this.ring,
    required this.ringWidth,
  });
  final RRect? hole;
  final Color scrim, ring;
  final double ringWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Path()..addRect(Offset.zero & size);
    final hole = this.hole;
    if (hole == null) {
      canvas.drawPath(all, Paint()..color = scrim);
      return;
    }
    final dim = Path()
      ..fillType = PathFillType.evenOdd
      ..addPath(all, Offset.zero)
      ..addRRect(hole);
    canvas.drawPath(dim, Paint()..color = scrim);
    canvas.drawRRect(
      hole.inflate(ringWidth / 2),
      Paint()
        ..color = ring
        ..style = PaintingStyle.stroke
        ..strokeWidth = ringWidth,
    );
  }

  @override
  bool shouldRepaint(TourDimPainter old) =>
      old.hole != hole ||
      old.scrim != scrim ||
      old.ring != ring ||
      old.ringWidth != ringWidth;
}

/// Takes every pointer event (taps, scrolls, hover) except inside
/// [passThrough], which a tap-through step leaves to the real target.
class TourBarrier extends LeafRenderObjectWidget {
  const TourBarrier({super.key, this.passThrough});
  final Rect? passThrough;
  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderTourBarrier(passThrough);
  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderTourBarrier).passThrough = passThrough;
}

class _RenderTourBarrier extends RenderBox {
  _RenderTourBarrier(this.passThrough);
  Rect? passThrough;

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!size.contains(position)) return false;
    if (passThrough?.contains(position) ?? false) return false;
    result.add(BoxHitTestEntry(this, position));
    return true;
  }
}

/// Puts the step card beside the lit part: below it, else above it, else
/// (Windows) to its side, else at the bottom over the lit part's end, so its
/// title shows. On Windows it's [maxWidth] wide and starts at the target's
/// left edge; on a phone it fills the width inside [margin].
class TourPlacement extends SingleChildLayoutDelegate {
  const TourPlacement({
    required this.lit,
    required this.margin,
    required this.gap,
    required this.maxWidth,
    required this.desktop,
  });
  final Rect lit;
  final EdgeInsets margin;
  final double gap, maxWidth;
  final bool desktop;

  /// How much of what's lit stays clear at its top when the card has to
  /// cover some of it: its title.
  static const _title = Space.xxl + Space.md;

  /// Whether a [card] fits in [area] under, over or (on Windows) beside
  /// [lit], without covering it.
  static bool fits(
    Rect lit,
    Size card,
    Rect area, {
    required double gap,
    required bool desktop,
  }) =>
      lit.bottom + gap + card.height <= area.bottom ||
      lit.top - gap - card.height >= area.top ||
      (desktop &&
          (lit.right + gap + card.width <= area.right ||
              lit.left - gap - card.width >= area.left));

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final room = math.max(0.0, constraints.maxWidth - margin.horizontal);
    final width = desktop ? math.min(maxWidth, room) : room;
    return BoxConstraints(
      minWidth: width,
      maxWidth: width,
      maxHeight: math.max(0.0, constraints.maxHeight - margin.vertical),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final child = childSize;
    final area = margin.deflateRect(Offset.zero & size);
    double x(double left) =>
        left.clamp(area.left, math.max(area.left, area.right - child.width));
    double y(double top) =>
        top.clamp(area.top, math.max(area.top, area.bottom - child.height));
    final start = x(desktop ? lit.left : area.left);
    final below = lit.bottom + gap;
    if (below + child.height <= area.bottom) return Offset(start, below);
    final above = lit.top - gap - child.height;
    if (above >= area.top) return Offset(start, above);
    if (desktop) {
      final right = lit.right + gap;
      if (right + child.width <= area.right) return Offset(right, y(lit.top));
      final left = lit.left - gap - child.width;
      if (left >= area.left) return Offset(left, y(lit.top));
    }
    // It has to cover some of it: its end, so its title shows (picked 24
    // Dec), unless the card is too tall for that.
    final bottom = area.bottom - child.height;
    final title = bottom >= lit.top + _title;
    final top = title || lit.center.dy <= area.center.dy ? bottom : area.top;
    return Offset(start, y(top));
  }

  @override
  bool shouldRelayout(TourPlacement old) =>
      old.lit != lit ||
      old.margin != margin ||
      old.gap != gap ||
      old.maxWidth != maxWidth ||
      old.desktop != desktop;
}

/// The step card (picked 21 Dec): "2 of 6" and Skip on top, the title and
/// what the part does, then Back and Next: right-aligned on Windows, equal
/// halves on a phone, stacked on a phone at large text. A tap-through
/// step's Next is named for what it does ("Open Debts").
class TourCard extends StatelessWidget {
  const TourCard({
    super.key,
    required this.step,
    required this.position,
    required this.count,
    required this.canGoBack,
    required this.onNext,
    required this.onBack,
    required this.onSkip,
    this.label,
    this.last,
  });
  final TourStep step;

  /// The tour's tag ("Sample data"), beside the count (1.0).
  final String? label;

  /// Whether Next ends the tour. Without it, the last counted step does.
  final bool? last;
  final int position, count;
  final bool canGoBack;
  final VoidCallback onNext, onBack, onSkip;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final desktop = isDesktop(context);
    final large = MediaQuery.textScalerOf(context).scale(1) >= 1.5;
    final nextLabel =
        step.action ?? ((last ?? position >= count) ? 'Done' : 'Next');
    final back = AppButton.secondary(
      'Back',
      onPressed: canGoBack ? onBack : null,
      disabledReason: canGoBack ? null : 'This is the first step.',
      expand: !desktop,
    );
    final next = AppButton(
      nextLabel,
      onPressed: onNext,
      autofocus: true,
      expand: !desktop,
    );
    final Widget actions = desktop
        ? Wrap(
            alignment: WrapAlignment.end,
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [back, next],
          )
        : large
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              next,
              const SizedBox(height: Space.sm),
              back,
            ],
          )
        : Row(
            children: [
              Expanded(child: back),
              const SizedBox(width: Space.sm),
              Expanded(child: next),
            ],
          );
    return Semantics(
      container: true,
      explicitChildNodes: true,
      scopesRoute: true,
      namesRoute: true,
      // A lead isn't counted: no "1 of 1" (1.0).
      label: [
        ?label,
        ?step.chapter,
        step.lead ? step.title : 'Step $position of $count: ${step.title}',
      ].join('. '),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: c.raised,
          borderRadius: BorderRadius.circular(Radii.overlayOf(context)),
          boxShadow: c.overlayShadow,
          border: c.highContrast ? Border.all(color: c.text) : null,
        ),
        child: Padding(
          padding: EdgeInsets.all(Space.cardPaddingOf(context)),
          child: FocusTraversalGroup(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    // The count, then the tag at the end by Skip; under the
                    // count when they don't both fit (a long chapter, large
                    // text), so neither breaks.
                    Expanded(
                      child: ExcludeSemantics(
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: Space.sm,
                          runSpacing: Space.xxs,
                          children: [
                            Text(
                              [
                                ?step.chapter,
                                // Kept together, so a long chapter breaks
                                // before it.
                                if (!step.lead) '$position\u00A0of\u00A0$count',
                              ].join(' · ').toUpperCase(),
                              style: text.labelSmall?.copyWith(
                                color: c.secondary,
                              ),
                            ),
                            if (label case final label?)
                              StatusPill(
                                label,
                                icon: Icons.science_outlined,
                                tone: PillTone.information,
                              ),
                          ],
                        ),
                      ),
                    ),
                    AppButton.tertiary('Skip', onPressed: onSkip),
                  ],
                ),
                const SizedBox(height: Space.xs),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            step.title,
                            style: text.titleMedium?.copyWith(color: c.text),
                          ),
                        ),
                        const SizedBox(height: Space.captionGap),
                        Text(
                          step.body,
                          style: text.bodyMedium?.copyWith(color: c.text),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: Space.lg),
                actions,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
