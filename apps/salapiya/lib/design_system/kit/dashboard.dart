import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'menus.dart';

import 'package:flutter/gestures.dart' show GestureBinding, PointerScrollEvent;
import 'package:flutter/rendering.dart';

import '../cue.dart';
import '../theme.dart';
import 'buttons.dart';
import 'charts.dart';
import 'fields.dart' show InfoControl;
import 'focus_ring.dart';
import 'formula.dart';
import 'money.dart';
import 'motion_patterns.dart';
import 'motion_transitions.dart'
    show HideFade, ProgressFill, ProgressTween, Reveal;
import 'rows.dart';
import 'states.dart';
import 'status.dart';
import 'surfaces.dart';

/// The compact dashboard kit, moved from the Overview unchanged (§2 Section
/// screen standard). Controls look 32 tall on both platforms; on touch,
/// [TouchArea] grows each hit area to 48 with transparent space (§1 targets).

/// On touch, extends [child]'s hit area to 48 × 48 around it. Taps on the
/// child itself go to the child; taps on the extra space call [onTap].
class TouchArea extends StatelessWidget {
  const TouchArea({
    super.key,
    required this.onTap,
    required this.child,
    this.alignment = Alignment.center,
    this.readAsArea = false,
  });
  final VoidCallback? onTap;
  final Widget child;
  final AlignmentGeometry alignment;

  /// Reads the child's one action out over the whole 48 area (Releasing
  /// 0.8): merged here, its node is as big as what takes the tap, so
  /// TalkBack's outline and Android's 48 × 48 check match it. Off where the
  /// area sits inside a control that merges its own parts (`SwitchRow`).
  final bool readAsArea;
  @override
  Widget build(BuildContext context) {
    if (isDesktop(context)) return child;
    final area = GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: Space.target,
          minWidth: Space.target,
        ),
        child: Align(
          alignment: alignment,
          widthFactor: 1,
          heightFactor: 1,
          child: child,
        ),
      ),
    );
    return readAsArea ? MergeSemantics(child: area) : area;
  }
}

/// An amount with a small link under it, at a row's end (16.7 review): on a
/// phone the link's 48 touch area leaves spare height below its words, so
/// the same height goes above the amount and the pair sits centred on the
/// row, not high. [between] goes under the amount (a pill, say).
class AmountWithLink extends StatelessWidget {
  const AmountWithLink({
    super.key,
    required this.amount,
    required this.link,
    this.between,
  });
  final Widget amount, link;
  final Widget? between;
  @override
  Widget build(BuildContext context) {
    var spare = 0.0;
    if (!isDesktop(context)) {
      final painter = TextPainter(
        text: TextSpan(
          text: 'Log',
          style: Theme.of(context).textTheme.labelMedium,
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      spare = (Space.target - painter.height - Space.xs * 2) / 2;
      painter.dispose();
      if (spare < 0) spare = 0;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(height: spare),
        amount,
        ?between,
        link,
      ],
    );
  }
}

/// An amount with its link's words right under it, both ending on one
/// right edge, and the pair one target (0.9, §7; picked 12 December): on a
/// phone the 48 touch area takes in the amount, so the row needn't grow for
/// a separate link. For a row whose only action is the link (a debt's
/// payments); [AmountWithLink] keeps the link apart where the row opens too.
class AmountOverLink extends StatelessWidget {
  const AmountOverLink({
    super.key,
    required this.amount,
    required this.label,
    required this.onPressed,
  });
  final Widget amount;
  final String label;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    return TouchArea(
      onTap: onPressed,
      readAsArea: true,
      alignment: AlignmentDirectional.centerEnd,
      child: MergeSemantics(
        child: Semantics(
          button: true,
          onTap: onPressed,
          child: Pressable(
            onTap: onPressed,
            padding: const EdgeInsetsDirectional.only(
              start: Space.xs,
              top: Space.xxs,
              bottom: Space.xxs,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                amount,
                Text(
                  label,
                  style: Theme.of(context).textTheme.labelMedium
                      ?.copyWith(color: c.primary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A switch at the compact scale: 20 tall on Windows and 24 on Android, in
/// step with the fields and buttons around it. On Android it keeps a 48 hit
/// area. Give it a [label] when no text beside it says what it does.
class AppSwitch extends StatelessWidget {
  const AppSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.label,
  });
  final bool value;

  /// Null disables it.
  final ValueChanged<bool>? onChanged;
  final String? label;
  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    // A toggle ticks (0.9, §10).
    final change = onChanged == null
        ? null
        : (bool v) {
            Cue.selection(context);
            onChanged(v);
          };
    return Semantics(
      label: label,
      child: TouchArea(
        onTap: change == null ? null : () => change(!value),
        // Flush with the content above and below it, not inset by the area.
        alignment: AlignmentDirectional.centerEnd,
        child: SizedBox(
          height: isDesktop(context) ? Space.xl - Space.xs : Space.xl,
          child: FittedBox(
            child: Switch(
              value: value,
              onChanged: change,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        ),
      ),
    );
  }
}

/// A label and its switch, read as one control. It keeps a row's height, so a
/// list of them doesn't crowd.
class SwitchRow extends StatelessWidget {
  const SwitchRow({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.switchKey,
    this.note,
  });
  final String label;

  /// A few quiet words under the label, such as why the switch is locked.
  final String? note;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Key? switchKey;
  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: isDesktop(context) ? Space.pointerTarget : Space.target,
      ),
      child: Row(
        children: [
          Expanded(
            child: note == null
                ? Text(label, style: Theme.of(context).textTheme.bodyMedium)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      Text(
                        note!,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: CraftTheme.of(context).secondary),
                      ),
                    ],
                  ),
          ),
          const SizedBox(width: Space.md),
          AppSwitch(key: switchKey, value: value, onChanged: onChanged),
        ],
      ),
    ),
  );
}

/// A small text action in a card header, e.g. "View all ›".
class CardLink extends StatelessWidget {
  const CardLink(
    this.label, {
    super.key,
    required this.onPressed,
    this.icon,
    this.chevron = true,
    this.destructive = false,
    this.alignment,
  });
  final String label;
  final VoidCallback onPressed;
  final IconData? icon;

  /// Where the link sits in its 48 touch area on a phone. A link under a
  /// row passes `AlignmentDirectional.topEnd`, so the area's spare height
  /// falls below it, not between it and the row.
  final AlignmentGeometry? alignment;

  /// Deletes, removes or lets go of something: the error color, like every
  /// destructive action (0.8).
  final bool destructive;

  /// Off inside a row that already ends in its own chevron. The link then
  /// ends flush with its text, so it lines up with an amount above it.
  final bool chevron;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final ink = destructive ? Theme.of(context).colorScheme.error : c.primary;
    return TouchArea(
      onTap: onPressed,
      readAsArea: true,
      alignment:
          alignment ??
          (chevron ? Alignment.center : AlignmentDirectional.centerEnd),
      child: Semantics(
        container: true,
        onTap: onPressed,
        button: true,
        label: label,
        excludeSemantics: true,
        child: Pressable(
          onTap: onPressed,
          padding: EdgeInsetsDirectional.only(
            start: Space.xs,
            top: Space.xs,
            end: chevron ? Space.xs : 0,
            bottom: Space.xs,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: Space.lg, color: ink),
                const SizedBox(width: Space.xxs),
              ],
              Flexible(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.labelMedium
                      ?.copyWith(color: ink),
                ),
              ),
              if (icon == null && chevron)
                Icon(Icons.chevron_right, size: Space.lg, color: ink),
            ],
          ),
        ),
      ),
    );
  }
}

/// A compact segmented control for 2–3 view options (§5 option picker):
/// a `subtle` track with the selected segment raised on it.
class MiniSegmented<T> extends StatefulWidget {
  const MiniSegmented({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
    required this.label,
  });
  final List<(T, String)> options;

  /// The option shown chosen. A value none of the options has shows none
  /// chosen (Your setup's Start from, once a switch is changed by hand).
  final T selected;
  final ValueChanged<T> onSelected;

  /// What the options choose, for screen readers ("Period").
  final String label;
  @override
  State<MiniSegmented<T>> createState() => _MiniSegmentedState<T>();
}

/// The chosen option's white pill slides to the next choice (24 November),
/// and a row that scrolls brings it into view, so a swipe on what the
/// filter shows is followed here without the row itself moving.
class _MiniSegmentedState<T> extends State<MiniSegmented<T>> {
  final _stack = GlobalKey();
  final _keys = <Object?, GlobalKey>{};
  final _scroll = ScrollController();
  Rect? _thumb;

  GlobalKey _keyOf(T value) => _keys.putIfAbsent(value, GlobalKey.new);

  /// A new choice ticks (0.9, §10); the chosen one again doesn't.
  void select(T value) {
    if (value != widget.selected) Cue.selection(context);
    widget.onSelected(value);
  }

  /// Where the chosen option sits, once laid out.
  void _measure({bool reveal = false}) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (!widget.options.any((o) => o.$1 == widget.selected)) {
          if (_thumb != null) setState(() => _thumb = null);
          return;
        }
        final option = _keyOf(widget.selected).currentContext
            ?.findRenderObject();
        final stack = _stack.currentContext?.findRenderObject();
        if (option is! RenderBox || stack is! RenderBox || !option.hasSize) {
          return;
        }
        final rect =
            option.localToGlobal(Offset.zero, ancestor: stack) & option.size;
        if (rect != _thumb) setState(() => _thumb = rect);
        if (reveal && _scroll.hasClients) {
          _scroll.position.ensureVisible(
            option,
            alignment: .5,
            duration: Motion.of(context, Motion.short),
            curve: Motion.enter,
          );
        }
      });

  @override
  void didUpdateWidget(MiniSegmented<T> old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected) _measure(reveal: true);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme.labelMedium;
    final radius = Radii.controlOf(context);
    final selected = widget.selected;
    // Sizes can change with the text or the options: measure every build;
    // it only rebuilds when the pill moved.
    _measure();
    final thumb = _thumb;
    // Scrolls sideways rather than shrink its text when it can't fit.
    return Semantics(
      label: widget.label,
      container: true,
      child: SingleChildScrollView(
        controller: _scroll,
        scrollDirection: Axis.horizontal,
        child: Stack(
          key: _stack,
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: Center(
                child: Container(
                  height: Space.pointerTarget,
                  decoration: BoxDecoration(
                    color: c.subtle,
                    borderRadius: BorderRadius.circular(radius),
                  ),
                ),
              ),
            ),
            if (thumb != null)
              AnimatedPositioned.fromRect(
                rect: thumb,
                duration: Motion.of(context, Motion.short),
                curve: Motion.enter,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: c.surface,
                    border: Border.all(color: c.divider),
                    borderRadius: BorderRadius.circular(radius - Space.xxs),
                  ),
                ),
              ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (value, name) in widget.options)
                  TouchArea(
                    onTap: () => select(value),
                    readAsArea: true,
                    child: Padding(
                      padding: const EdgeInsets.all(Space.xxs),
                      child: Semantics(
                        container: true,
                        onTap: () => select(value),
                        button: true,
                        selected: value == selected,
                        inMutuallyExclusiveGroup: true,
                        label: name,
                        excludeSemantics: true,
                        child: KeyedSubtree(
                          key: _keyOf(value),
                          child: Pressable(
                            press: false,
                            key: ValueKey(value),
                            onTap: () => select(value),
                            radius: radius - Space.xxs,
                            // Until the sliding pill is measured, the chosen
                            // option draws its own.
                            color: value == selected && thumb == null
                                ? c.surface
                                : null,
                            border: value == selected && thumb == null
                                ? Border.all(color: c.divider)
                                : null,
                            child: Container(
                              height: Space.pointerTarget - Space.xs,
                              padding: const EdgeInsets.symmetric(
                                horizontal: Space.md,
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                name,
                                style: text?.copyWith(
                                  color: value == selected
                                      ? c.text
                                      : c.secondary,
                                  fontWeight: value == selected
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A quick action: a small outlined button with an icon.
class ChipButton extends StatelessWidget {
  const ChipButton(
    this.label, {
    super.key,
    required this.icon,
    required this.onPressed,
    this.spoken,
  });
  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  /// What screen readers hear, when the label alone doesn't say what the
  /// chip does (a removable filter).
  final String? spoken;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    return TouchArea(
      onTap: onPressed,
      child: Semantics(
        container: true,
        onTap: onPressed,
        button: true,
        label: spoken ?? label,
        excludeSemantics: true,
        child: Pressable(
          onTap: onPressed,
          color: c.surface,
          border: Border.all(color: c.divider),
          // A minimum height, so large text wraps instead of overflowing.
          child: Container(
            constraints: const BoxConstraints(minHeight: Space.pointerTarget),
            padding: const EdgeInsets.symmetric(
              horizontal: Space.md,
              vertical: Space.xs,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: Space.lg, color: c.primary),
                const SizedBox(width: Space.xs + Space.xxs),
                Flexible(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One quick action: its label, icon and what it opens.
typedef QuickAction = ({String label, IconData icon, VoidCallback onSelected});

/// The Overview header's quick actions (Windows only; Android uses the +
/// button above the dock). They wrap when the space runs out.
class QuickActions extends StatelessWidget {
  const QuickActions({
    super.key,
    required this.actions,
    this.alignment = WrapAlignment.start,
  });
  final List<QuickAction> actions;
  final WrapAlignment alignment;
  @override
  Widget build(BuildContext context) {
    final chips = [
      for (final a in actions)
        ChipButton(a.label, icon: a.icon, onPressed: a.onSelected),
    ];
    return Wrap(
      alignment: alignment,
      spacing: Space.sm,
      runSpacing: Space.sm,
      children: chips,
    );
  }
}

/// A small icon on a tinted square, leading a tile's label.
class IconBadge extends StatelessWidget {
  const IconBadge(this.icon, {super.key, this.onAccent = false});
  final IconData icon;

  /// On the tinted focal card, the badge uses `surface` instead.
  final bool onAccent;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    return Container(
      width: Space.xxl - Space.xs,
      height: Space.xxl - Space.xs,
      decoration: BoxDecoration(
        color: onAccent ? c.surface : c.selection,
        borderRadius: BorderRadius.circular(Radii.controlOf(context)),
      ),
      child: Icon(icon, size: Space.lg, color: c.primary),
    );
  }
}

/// Whether a rise is good news for this value.
enum ChangeMeaning { riseIsGood, riseIsBad }

/// The change from last month: an arrow and a percentage on a tinted pill,
/// then what it compares with. The arrow and words carry the direction, so
/// color is never the only cue.
class ChangeLine extends StatelessWidget {
  const ChangeLine({
    super.key,
    required this.basisPoints,
    required this.versus,
    required this.meaning,
  });

  /// The change from [previous] to [current], or nothing when there was no
  /// earlier amount: a profile with nothing to compare shows no "0.0%" and
  /// no "New".
  static ChangeLine? between(
    BigInt current,
    BigInt previous, {
    required String versus,
    required ChangeMeaning meaning,
  }) => previous == BigInt.zero
      ? null
      : ChangeLine(
          basisPoints:
              ((current - previous) * BigInt.from(10000) ~/ previous.abs())
                  .toInt(),
          versus: versus,
          meaning: meaning,
        );

  /// Null when the earlier value was zero and the current one isn't.
  final int? basisPoints;
  final String versus;
  final ChangeMeaning meaning;

  /// The words a screen reader hears.
  static String spoken(int? basisPoints, String versus) {
    final bp = basisPoints;
    return bp == null
        ? 'No earlier amount $versus'
        : bp == 0
        ? 'No change $versus'
        : '${bp > 0 ? 'Up' : 'Down'} ${percentLabel(bp)} $versus';
  }

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final bp = basisPoints;
    final good =
        bp != null &&
        bp != 0 &&
        (bp > 0) == (meaning == ChangeMeaning.riseIsGood);
    final (fg, bg) = bp == null || bp == 0
        ? c.tone(NoticeTone.neutral)
        : c.tone(good ? NoticeTone.success : NoticeTone.warning);
    return Semantics(
      label: spoken(bp, versus),
      excludeSemantics: true,
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: Space.xs + Space.xxs,
        runSpacing: Space.xxs,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.xs + Space.xxs,
              vertical: Space.xxs,
            ),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(Radii.pill),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  bp == null || bp == 0
                      ? Icons.remove
                      : bp > 0
                      ? Icons.arrow_upward
                      : Icons.arrow_downward,
                  size: Space.md,
                  color: fg,
                ),
                const SizedBox(width: Space.xxs),
                Text(
                  bp == null ? 'New' : percentLabel(bp),
                  style: text.labelMedium?.copyWith(
                    color: fg,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          Text(versus, style: text.bodySmall?.copyWith(color: c.secondary)),
        ],
      ),
    );
  }
}

/// Marks a card that pairs with the next one of its kind in a stacked
/// column (phones), like the KPI tiles and account cards.
mixin PairCard on Widget {}

/// A KPI tile: an icon and label, the value, the change from last month and
/// a sparkline beside the value, centred on the value, change and caption
/// together (under the value and change when narrow).
class KpiTile extends StatelessWidget with PairCard {
  const KpiTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.change,
    this.spark = const [],
    this.caption,
    this.onTap,
    this.accent = false,
    this.labels = const [],
    this.compactSpark = false,
    this.footer,
    this.info,
    this.formulas,
  });
  final IconData icon;
  final String label;

  /// "How it's worked out" (14.5): an ⓘ beside the label, out of the label
  /// line's height, as on a card's title. It replaces [info]'s footnote where
  /// the figure is worked out; the footnote's words go into the popup.
  final VoidCallback? formulas;

  /// A footnote behind ⓘ beside the label, in place of [caption]'s line: a
  /// phone keeps what a figure counts one tap away (F29).
  final String? info;

  /// A link under the caption, such as Money's "You owe" on a phone.
  final Widget? footer;

  /// Keeps the sparkline beside the value down to a narrower tile, so a tile
  /// with one isn't much taller than its neighbours without.
  final bool compactSpark;

  /// Every label in the tile's set. Each tile reserves the height of the
  /// tallest of them at its width, so values line up across a row even when
  /// one label wraps and another doesn't.
  final List<String> labels;
  final Widget value;
  final Widget? change;
  final List<BigInt> spark;
  final String? caption;
  final VoidCallback? onTap;
  final bool accent;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    return SurfaceCard(
      onTap: onTap,
      accent: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, box) {
              final style = text.labelLarge?.copyWith(color: c.secondary);
              // Measured as if every tile had the chevron and the ⓘ, so all
              // tiles in the set reserve the same height.
              final mark =
                  Theme.of(context).iconButtonTheme.style?.iconSize
                      ?.resolve(const {}) ??
                  Space.lg + Space.sm;
              final width =
                  box.maxWidth -
                  (Space.xxl - Space.xs) -
                  Space.sm -
                  Space.lg -
                  Space.sm -
                  mark;
              var reserve = 0.0;
              for (final l in labels) {
                final painter = TextPainter(
                  text: TextSpan(text: l, style: style),
                  textDirection: Directionality.of(context),
                  textScaler: MediaQuery.textScalerOf(context),
                )..layout(maxWidth: width > 0 ? width : 0);
                if (painter.height > reserve) reserve = painter.height;
                painter.dispose();
              }
              return Row(
                children: [
                  IconBadge(icon, onAccent: accent),
                  const SizedBox(width: Space.sm),
                  Expanded(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: reserve),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: formulas == null
                            ? Text(label, style: style)
                            : InfoBeside(
                                title: label,
                                style: style,
                                onInfo: formulas!,
                                builder: (slot) => Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(child: Text(label, style: style)),
                                    SizedBox(width: slot),
                                  ],
                                ),
                              ),
                      ),
                    ),
                  ),
                  if (info != null) InfoControl(label: label, message: info!),
                  if (onTap != null)
                    Icon(
                      Icons.chevron_right,
                      size: Space.lg,
                      color: c.secondary,
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: Space.md),
          LayoutBuilder(
            builder: (context, box) {
              // A line of nothing but zeros has nothing to show yet.
              final drawn =
                  spark.length > 1 && spark.any((v) => v != BigInt.zero);
              final beside =
                  drawn &&
                  box.maxWidth >=
                      ((compactSpark
                                  ? Space.xxxl * 2 + Space.xl
                                  : Space.xxxl * 4) +
                              sparkWidth) *
                          scale;
              final figures = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  value,
                  if (change != null) ...[
                    const SizedBox(height: Space.xs),
                    change!,
                  ],
                ],
              );
              // The figures keep one place in the tree whether the line is
              // beside them, under them or gone (Hide amounts drops it), so
              // the amount cross-fades and rolls instead of being rebuilt.
              // Beside them, the line's middle is level with the middle of
              // the amount, its change line and the caption together, and
              // the caption sits right under the figures (0.9, 9.5).
              final note = caption == null
                  ? null
                  : Text(
                      caption!,
                      key: const ValueKey('kpi-caption'),
                      style: text.bodySmall?.copyWith(color: c.secondary),
                    );
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        figures,
                        if (drawn && !beside) ...[
                          const SizedBox(height: Space.sm),
                          SizedBox(
                            height: sparkHeight,
                            child: Sparkline(values: spark),
                          ),
                        ],
                        if (note != null) ...[
                          const SizedBox(height: Space.xs),
                          note,
                        ],
                      ],
                    ),
                  ),
                  if (beside) ...[
                    const SizedBox(width: Space.md),
                    SizedBox(
                      width: sparkWidth,
                      height: sparkHeight,
                      child: Sparkline(values: spark),
                    ),
                  ],
                ],
              );
            },
          ),
          if (footer != null) ...[const SizedBox(height: Space.sm), footer!],
        ],
      ),
    );
  }
}

/// A slim bar: [fraction] filled in [color] (default `primary`) on a
/// `subtle` track. Decorative; its row says the same in words.
class SlimBar extends StatelessWidget {
  const SlimBar({super.key, required this.fraction, this.color, this.track});
  final double fraction;
  final Color? color;

  /// Defaults to `subtle`; use `surface` on the tinted focal card.
  final Color? track;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    return ExcludeSemantics(
      child: DecoratedBox(
        // High contrast outlines the track, so it reads on any fill (0.9).
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: c.highContrast ? Border.all(color: c.border) : null,
          borderRadius: BorderRadius.circular(Radii.pill),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(Radii.pill),
          child: SizedBox(
            height: Space.xs + Space.xxs,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: track ?? c.subtle),
                // Progress change (0.9, §10): the fill slides to its new
                // value over `long` on `move`; the first build starts there.
                ProgressTween(
                  value: fraction.clamp(0, 1).toDouble(),
                  builder: (context, value) =>
                      ProgressFill(fraction: value, color: color ?? c.primary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The width of a table's amount column: its widest amount as `MoneyAmount`
/// draws it (row size) at the current text size, so every row's columns
/// line up whatever each amount's length.
double moneyColumnWidth(BuildContext context, Iterable<String?> amounts) {
  final theme = Theme.of(context).textTheme;
  var widest = 0.0;
  for (final text in amounts) {
    final painter = TextPainter(
      text: TextSpan(
        text: text ?? MoneyAmount.unknown,
        style: text == null
            ? theme.bodyMedium
            : theme.titleSmall?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    if (painter.width > widest) widest = painter.width;
    painter.dispose();
  }
  return widest.ceilToDouble() + Space.xxs;
}

/// Closes a list that may sit in a taller card, so the space below reads as
/// the end of the list rather than as rows that didn't load (§2).
class ListEnd extends StatelessWidget {
  const ListEnd({super.key, this.label = 'That’s everything', this.onPressed});
  final String label;

  /// For a list cut short: the words become a link to the whole list.
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final style = Theme.of(context).textTheme.bodySmall;
    final open = onPressed;
    // The hairline runs the card's width, broken by the words. It's two
    // hairlines, not one under a painted patch, so a tinted card shows no
    // patch behind the words (review 6).
    Widget line() => Expanded(child: Divider(height: 1, color: c.divider));
    return Padding(
      padding: const EdgeInsets.only(top: Space.md),
      child: LayoutBuilder(
        builder: (context, box) => Row(
          children: [
            line(),
            // Long words wrap, leaving a little hairline either side.
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: (box.maxWidth - Space.lg * 2).clamp(
                  0,
                  double.infinity,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.sm),
                child: open == null
                    ? Text(
                        label,
                        textAlign: TextAlign.center,
                        style: style?.copyWith(color: c.secondary),
                      )
                    : CardLink(label, onPressed: open),
              ),
            ),
            line(),
          ],
        ),
      ),
    );
  }
}

/// A row's details, joined with dots. Each detail stays whole, so a long line
/// breaks between details and never inside one, as in "in 72 days". A word
/// joiner keeps a sign on its amount ("−₱3,444.50"), where the text engine
/// would otherwise break.
String detailLine(Iterable<String> details) => details
    .map(
      (d) => d
          .replaceAll(' ', '\u00A0')
          .replaceAllMapped(RegExp('[−+](?=₱)'), (m) => '${m[0]}\u2060'),
    )
    .join('\u00A0· ');

/// One figure in a [StatStrip]: a label, its value and an optional detail.
typedef Stat = ({String label, String value, String? detail});

/// A row of small figures on a `subtle` panel, under a card's chart. Four
/// across when they fit, otherwise two.
class StatStrip extends StatelessWidget {
  const StatStrip({super.key, required this.stats, this.roll = false});
  final List<Stat> stats;

  /// The figures roll after my own change ([RollingAmount], 0.9).
  final bool roll;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    Widget stat(Stat s) => Semantics(
      label: [s.label, s.value, ?s.detail].join(', '),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.label, style: text.bodySmall?.copyWith(color: c.secondary)),
          const SizedBox(height: Space.xxs),
          // Hide amounts cross-fades (0.9, §10).
          HideFade(
            text: s.value,
            alignment: AlignmentDirectional.centerStart,
            child: roll
                ? RollingAmount(
                    s.value,
                    softWrap: true,
                    style: text.titleSmall!.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  )
                : Text(
                    s.value,
                    style: text.titleSmall?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
          ),
          if (s.detail != null)
            Text(
              s.detail!,
              style: text.bodySmall?.copyWith(color: c.secondary),
            ),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: c.subtle,
        borderRadius: BorderRadius.circular(Radii.controlOf(context)),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final across = box.maxWidth >= stats.length * Space.xxxl * 3 * scale
              ? stats.length
              : 2;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var r = 0; r < stats.length; r += across) ...[
                if (r > 0) const SizedBox(height: Space.md),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = r; i < r + across; i++) ...[
                      if (i > r) const SizedBox(width: Space.md),
                      Expanded(
                        child: i < stats.length
                            ? stat(stats[i])
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// A bar of [total] segments with the first [done] filled, one per
/// scheduled payment. Above [maxSegments] it is one continuous bar.
class SegmentBar extends StatelessWidget {
  const SegmentBar({
    super.key,
    required this.done,
    required this.total,
    this.fraction,
    this.track,
    this.before = 0,
  });
  final int done, total;

  /// The first [before] of [done] steps: payments made before tracking
  /// (0.9, §3), in `priorStep`, outlined in `primary` in high contrast.
  final int before;

  /// Used for the continuous bar; defaults to [done] of [total].
  final double? fraction;

  /// Defaults to `subtle`; use `surface` on the tinted focal card.
  final Color? track;

  static const maxSegments = 24;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    if (total <= 0 || total > maxSegments) {
      return SlimBar(
        fraction: fraction ?? (total <= 0 ? 0 : done / total),
        track: track,
      );
    }
    // Progress change (0.9, §10): "5 of 12" to "6 of 12" fills the new
    // step from its start over `long` on `move`. At rest each step is one
    // box, as before.
    return ExcludeSemantics(
      child: SizedBox(
        height: Space.sm,
        child: ProgressTween(
          value: done.toDouble(),
          builder: (context, value) => Row(
            // Stretch: a childless box would otherwise lay out 0 tall.
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < total; i++) ...[
                if (i > 0) const SizedBox(width: Space.xxs),
                Expanded(child: step(c, i, (value - i).clamp(0, 1))),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// One step, [fill] of it done: whole steps are one box; a step filling
  /// draws its done colour over the track, scaled from its start.
  Widget step(CraftTheme c, int i, double fill) {
    final empty = track ?? c.subtle;
    final ink = i < before ? c.priorStep : c.primary;
    final radius = BorderRadius.circular(Space.xxs);
    // High contrast outlines the steps that aren't solid primary, so they
    // read on any fill, a hovered row's included (0.9, §7).
    final border = !c.highContrast || (i >= before && i < done)
        ? null
        : Border.all(color: i < before ? c.primary : c.border);
    final box = DecoratedBox(
      decoration: BoxDecoration(
        color: fill >= 1 ? ink : empty,
        border: border,
        borderRadius: radius,
      ),
    );
    if (fill <= 0 || fill >= 1) return box;
    return Stack(
      fit: StackFit.expand,
      children: [
        box,
        ClipRRect(
          borderRadius: radius,
          child: ProgressFill(fraction: fill, color: ink),
        ),
      ],
    );
  }
}

/// "4.2%": basis points with one decimal, rounded toward zero, no sign.
String percentLabel(int basisPoints) {
  final bp = basisPoints.abs();
  return '${bp ~/ 100}.${bp % 100 ~/ 10}%';
}

/// True when [width] can't hold text and a trailing item side by side at
/// the current text size; [base] is the width needed at 100%.
bool narrowAt(BuildContext context, double width, [double base = rowBase]) =>
    width < base * MediaQuery.textScalerOf(context).scale(1);

/// Widths, at 100% text, below which trailing items move under the text,
/// a card's header control moves above its content, and a table or a
/// side-by-side card layout turns into a list.
const rowBase = Space.xxxl * 7,
    titleBase = Space.xxxl + Space.xxl,
    periodBase = Space.xxxl * 6 + Space.lg,
    tableBase = Space.xxxl * 11;

/// A `ListRow` whose trailing item moves under the text when the row is
/// narrow, so amounts are never cut (§4).
class AdaptiveRow extends StatelessWidget {
  const AdaptiveRow({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.avatar,
    this.trailing,
    this.pill,
    this.onTap,
    this.narrowBelow = rowBase,
    this.amountUp = false,
    this.amountBelow = false,
    this.status,
    this.statusColor,
  });
  final String title;
  final String? subtitle;
  final IconData? leading;

  /// See `ListRow.avatar`.
  final Widget? avatar;
  final Widget? trailing;

  /// A phone's two-line row (§5 List rows): the amount ([trailing], a
  /// `MoneyAmount`) in its own column at the row's end, centred on the row
  /// beside the chevron (since 26 November; it sat on the title's line), so
  /// amounts line up and the text wraps in its own column, never under the
  /// amount. The status in words ([status]) starts the second line. [pill]
  /// isn't shown. The amount drops under the text only when the title would
  /// be left too narrow beside it (large text).
  final bool amountUp;

  /// A phone's three-line row (16.5 review): the title, the details, then
  /// the amount on its own line at the text's start, so it never runs
  /// under the text or squeezes it.
  final bool amountBelow;

  /// See `ListRow.status`.
  final String? status;
  final Color? statusColor;

  /// The width, at 100% text, below which [trailing] moves under the text. A
  /// short link can stay beside it in a narrower row than an amount can.
  final double narrowBelow;

  /// A status pill. It sits under [trailing], or on the title's line in a
  /// narrow row, so only an amount ever moves under the text. A [trailing]
  /// that is itself a pill is treated the same way.
  final Widget? pill;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      if (amountBelow && trailing != null) {
        return ListRow(
          title: title,
          subtitle: subtitle,
          status: this.status,
          statusColor: statusColor,
          leading: leading,
          avatar: avatar,
          trailing: trailing,
          stackTrailing: true,
          trailingStart: true,
          onTap: onTap,
        );
      }
      if (amountUp) return _amountUp(context, box.maxWidth);
      final status = pill ?? (trailing is StatusPill ? trailing : null);
      final rest = identical(status, trailing) ? null : trailing;
      // A person's picture takes more room than an icon (0.8).
      final narrow = narrowAt(
        context,
        box.maxWidth - (avatar == null ? 0 : Space.xxl + ListRow.leadingGap),
        narrowBelow,
      );
      // A pill with no amount beside it sits in the row's middle, as the
      // chevron does, while the title keeps a readable width (24
      // November); otherwise on the title's line.
      final fits = narrow && _fits(context, box.maxWidth, status);
      final middle = fits && rest == null;
      final onTitle = fits && !middle;
      return ListRow(
        title: title,
        subtitle: subtitle,
        leading: leading,
        avatar: avatar,
        titleEnd: onTitle ? status : null,
        trailing: onTitle || status == null
            ? rest
            : rest == null
            ? status
            : Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  rest,
                  const SizedBox(height: Space.captionGap),
                  status,
                ],
              ),
        onTap: onTap,
        stackTrailing: narrow && !middle,
      );
    },
  );

  Widget _amountUp(BuildContext context, double width) {
    final amount = trailing;
    final icons = ListRow.leadingSize(context);
    final room =
        width -
        ListRow.horizontalPadding * 2 -
        (leading == null && avatar == null ? 0 : icons + ListRow.leadingGap) -
        (onTap == null ? 0 : icons + Space.sm) -
        Space.sm -
        (amount is MoneyAmount ? moneyColumnWidth(context, [amount.text]) : 0);
    final beside = amount == null || !narrowAt(context, room, titleBase);
    return ListRow(
      title: title,
      subtitle: subtitle,
      status: status,
      statusColor: statusColor,
      leading: leading,
      avatar: avatar,
      trailing: amount,
      stackTrailing: !beside,
      onTap: onTap,
    );
  }

  /// Whether the title keeps a readable width with a pill on its line.
  bool _fits(BuildContext context, double width, Widget? status) {
    if (status is! StatusPill) return false;
    final icons = ListRow.leadingSize(context);
    final room =
        width -
        ListRow.horizontalPadding * 2 -
        (leading == null && avatar == null ? 0 : icons + ListRow.leadingGap) -
        (onTap == null ? 0 : icons + Space.sm) -
        Space.sm -
        status.widthIn(context);
    return !narrowAt(context, room, titleBase);
  }
}

/// One way into a section's own pages: its icon, name, what's there in a
/// line ("3 recipes", the current plan) and where it goes.
typedef Place = ({
  Key? key,
  IconData icon,
  String title,
  String line,
  VoidCallback onTap,
});

/// A card of rows (§2 Section screen standard, approved 24 November): on a
/// phone, the ways into a section's own pages, each a full-width row at
/// least 48 tall with a chevron, never loose text links under the content.
class PlacesCard extends StatelessWidget {
  const PlacesCard({super.key, required this.places});
  final List<Place> places;
  @override
  Widget build(BuildContext context) => SurfaceCard(
    child: ListGroup(
      children: [
        for (final p in places)
          AdaptiveRow(
            key: p.key,
            leading: p.icon,
            title: p.title,
            subtitle: p.line,
            onTap: p.onTap,
          ),
      ],
    ),
  );
}

/// Cards folded behind one row (§2 Section screen standard): "Charts" on a
/// phone's section screen, "Details" on a phone's page. Closed, it's a card
/// with the icon, the title, a line saying what's inside and ⌄; a tap opens
/// [children] under it, each its own card, so nothing nests.
class FoldCard extends StatefulWidget {
  const FoldCard({
    super.key,
    required this.icon,
    required this.title,
    required this.children,
    this.summary,
    this.open = false,
  });
  final IconData icon;
  final String title;

  /// What's inside, in a line ("Balance over time").
  final String? summary;
  final List<Widget> children;

  /// Starts open.
  final bool open;
  @override
  State<FoldCard> createState() => _FoldCardState();
}

class _FoldCardState extends State<FoldCard> {
  late bool open = widget.open;

  void toggle() => setState(() => open = !open);

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          button: true,
          expanded: open,
          label: [widget.title, ?widget.summary].join('. '),
          onTap: toggle,
          excludeSemantics: true,
          child: SurfaceCard(
            onTap: toggle,
            child: ListRow(
              leading: widget.icon,
              title: widget.title,
              subtitle: widget.summary,
              trailing: Icon(
                open ? Icons.expand_less : Icons.expand_more,
                size: ListRow.leadingSize(context),
                color: c.secondary,
              ),
            ),
          ),
        ),
        // Card expand (0.9, §10): the cards grow open under the row.
        Reveal(
          open: open,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final child in widget.children) ...[
                SizedBox(height: Space.cardGapOf(context)),
                child,
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// A dashboard card: a compact `titleSmall` header with an optional caption
/// and a small trailing control, which moves above the content when the card
/// is narrower than [stackBelow] at the current text size. [corner] (an icon
/// button) always stays at the header's end. Use [toggle] for an [AppSwitch]
/// that belongs to the whole card, instead of [corner].
class OverviewCard extends StatelessWidget {
  const OverviewCard({
    super.key,
    required this.title,
    required this.child,
    this.caption,
    this.trailing,
    this.corner,
    this.toggle,
    this.stackBelow = rowBase,
    this.accent = false,
    this.centered = false,
    this.middle = false,
    this.fill = false,
    this.rowsFirst = false,
    this.onTap,
    this.info,
  });

  /// "How it's worked out" (review 5): an ⓘ beside the title.
  final VoidCallback? info;
  final String title;
  final String? caption;
  final Widget? trailing, corner;

  /// Makes the whole card one target (a plan's card opens the plan), with
  /// hover, pressed and focus states, and button semantics.
  final VoidCallback? onTap;

  /// Level with the title. On Android its touch target lies over the card's
  /// padding, so the target doesn't push the content down.
  final Widget? toggle;
  final Widget child;
  final double stackBelow;
  final bool accent;

  /// Gives [child] the height left under the header as its minimum, so it can
  /// place things in a card the grid row made taller.
  final bool fill;

  /// The content starts with list rows, which keep their own space above
  /// their text: the header's gap shrinks by it, so the first row's text
  /// sits as far under the caption as any other card's content (Meals).
  final bool rowsFirst;

  /// When the grid row makes the card taller than its content, center the
  /// content in the space under the header instead of leaving a gap below.
  final bool centered;

  /// When the grid row makes the card taller than its content, center the
  /// header and content together, so the space is shared above and below.
  final bool middle;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final toggle = this.toggle;
    final floating = toggle != null && !isDesktop(context);
    final corner = floating ? this.corner : this.corner ?? toggle;
    Widget titles({double slot = 0}) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Semantics(
                header: true,
                child: Text(title, style: text.titleSmall),
              ),
            ),
            // Room for the info button's icon, at no height (review 6).
            if (slot > 0) SizedBox(width: slot),
          ],
        ),
        if (caption != null) ...[
          const SizedBox(height: Space.xxs),
          Text(caption!, style: text.bodySmall?.copyWith(color: c.secondary)),
        ],
      ],
    );
    // The info button keeps its full touch area without making the title's
    // line taller (review 6): see [InfoBeside].
    final heading = info == null
        ? titles()
        : InfoBeside(
            title: title,
            style: text.titleSmall,
            onInfo: info!,
            builder: (slot) => titles(slot: slot),
          );
    return LayoutBuilder(
      builder: (context, box) {
        final stack =
            trailing != null && narrowAt(context, box.maxWidth, stackBelow);
        final header = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              // On a phone the corner's 48 touch area is taller than the
              // title: centre them, so the icon sits level with it (24
              // November). Windows' 32 controls start with the title.
              crossAxisAlignment: isDesktop(context)
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.center,
              children: [
                Expanded(child: heading),
                if (floating) const SizedBox(width: Space.target),
                // Centered on each other: a link is shorter than an icon
                // button.
                if ((trailing != null && !stack) || corner != null) ...[
                  const SizedBox(width: Space.sm),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (trailing != null && !stack) trailing!,
                      if (trailing != null && !stack && corner != null)
                        const SizedBox(width: Space.xs),
                      ?corner,
                    ],
                  ),
                ],
              ],
            ),
            if (stack) ...[
              const SizedBox(height: Space.sm),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: trailing,
              ),
            ],
            SizedBox(
              height: rowsFirst
                  ? Space.md - ListRow.verticalPadding(context)
                  : Space.md,
            ),
          ],
        );
        // The row's height reaches the card as a minimum; pass it on, less
        // the card's padding and hairline, so the column can use the space.
        final inset =
            EdgeInsets.all(Space.cardPaddingOf(context)).vertical +
            Border.all(color: c.divider).dimensions.vertical;
        final minimum = (centered || middle || fill) && box.minHeight > inset
            ? box.minHeight - inset
            : 0.0;
        final card = SurfaceCard(
          accent: accent,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minimum),
            // Header at the top, content centered in the rest: spaceBetween
            // with an empty last child puts equal space above and below it.
            child: fill
                ? _HeaderOverRest(children: [header, child])
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: middle
                        ? MainAxisAlignment.center
                        : centered
                        ? MainAxisAlignment.spaceBetween
                        : MainAxisAlignment.start,
                    children: [
                      header,
                      child,
                      if (centered) const SizedBox.shrink(),
                    ],
                  ),
          ),
        );
        if (!floating) return card;
        final style = text.titleSmall!;
        final line = MediaQuery.textScalerOf(context)
            .scale(style.fontSize! * (style.height ?? 1));
        return Stack(
          fit: StackFit.passthrough,
          children: [
            card,
            PositionedDirectional(
              top: math.max(0, (inset + line - Space.target) / 2),
              end: inset / 2,
              child: toggle,
            ),
          ],
        );
      },
    );
  }
}

/// Two cards in one grid cell, beside a taller card: the second takes the
/// height left, so nothing empty sits under them.
class SideStack extends StatelessWidget {
  const SideStack({super.key, required this.top, required this.rest});
  final Widget top, rest;
  @override
  Widget build(BuildContext context) => _HeaderOverRest(
    children: [
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          top,
          SizedBox(height: Space.cardGapOf(context)),
        ],
      ),
      rest,
    ],
  );
}

/// A header over one child, which takes the height left as its minimum. A
/// Column can't: a card's height reaches it only as a minimum, so it has
/// nothing to share out.
class _HeaderOverRest extends MultiChildRenderObjectWidget {
  const _HeaderOverRest({required super.children});
  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderHeaderOverRest();
}

class _RestParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderHeaderOverRest extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _RestParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _RestParentData> {
  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _RestParentData) {
      child.parentData = _RestParentData();
    }
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final header = firstChild!, rest = childAfter(header)!;
    header.layout(BoxConstraints.tightFor(width: width), parentUsesSize: true);
    final top = header.size.height;
    final left = constraints.minHeight - top;
    rest.layout(
      BoxConstraints(
        minWidth: width,
        maxWidth: width,
        minHeight: left > 0 ? left : 0,
      ),
      parentUsesSize: true,
    );
    (rest.parentData! as _RestParentData).offset = Offset(0, top);
    size = constraints.constrain(Size(width, top + rest.size.height));
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

/// A label with its amount at the end, or the amount under it when narrow.
class LabelAmount extends StatelessWidget {
  const LabelAmount({
    super.key,
    required this.label,
    required this.amount,
    this.stackBelow = rowBase,
  });
  final Widget label, amount;

  /// The width, at 100% text, below which the amount moves under the label.
  final double stackBelow;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => narrowAt(context, box.maxWidth, stackBelow)
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              label,
              Align(alignment: AlignmentDirectional.centerEnd, child: amount),
            ],
          )
        : Row(
            children: [
              Expanded(child: label),
              const SizedBox(width: Space.md),
              amount,
            ],
          ),
  );
}

/// What a card shows when its source isn't complete yet.
class NotAvailable extends StatelessWidget {
  const NotAvailable(this.message, {super.key});
  final String message;
  @override
  Widget build(BuildContext context) => EmptyState(
    icon: Icons.hourglass_empty,
    title: MoneyAmount.unknown,
    message: message,
  );
}

/// Shown instead of a chart while amounts are hidden.
class AmountsHidden extends StatelessWidget {
  const AmountsHidden({super.key});
  @override
  Widget build(BuildContext context) => const EmptyState(
    icon: Icons.visibility_off_outlined,
    title: 'Amounts hidden',
    message: 'Show amounts to see this chart.',
  );
}

/// A small menu in a card's corner.
class CardMenu extends StatelessWidget {
  const CardMenu({
    super.key,
    required this.tooltip,
    required this.items,
    this.icon = Icons.more_horiz,
  });
  final String tooltip;
  final IconData icon;
  final List<Widget> items;
  @override
  Widget build(BuildContext context) => AppMenuAnchor(
    alignmentOffset: const Offset(0, Space.xs),
    // The app's own overlay, not the shell's content navigator's: Android's
    // dock is painted above that one, so a menu opened low on a page fell
    // behind it.
    useRootOverlay: true,
    menuChildren: items,
    builder: (context, controller, _) => AppIconButton(
      icon: icon,
      tooltip: tooltip,
      onPressed: () =>
          controller.isOpen ? controller.close() : controller.open(),
    ),
  );
}

/// A row's own ⋯ at its end (0.8, Log again), outside the row's tap target.
/// Rows without one keep [slot] empty, so every amount lines up.
class RowMenu extends StatelessWidget {
  const RowMenu({
    super.key,
    required this.items,
    this.tooltip = 'More actions',
  });

  /// The width a row's ⋯ takes, used or not.
  static const double slot = Space.target;
  final List<Widget> items;
  final String tooltip;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: slot,
    child: Center(
      child: CardMenu(tooltip: tooltip, items: items),
    ),
  );
}

/// A narrow row with a [RowMenu] after it, or the same space empty. On a
/// phone (16.5 review) the menu takes the chevron's place instead, through
/// [RowEnd], and a row without one keeps its chevron there: one end slot, so
/// every amount lines up and keeps its room beside the text.
class RowWithMenu extends StatelessWidget {
  const RowWithMenu({super.key, required this.row, this.menu});
  final Widget row;
  final Widget? menu;
  @override
  Widget build(BuildContext context) {
    if (!isDesktop(context)) {
      return menu == null ? row : RowEnd(end: menu!, child: row);
    }
    return Row(
      children: [
        Expanded(child: row),
        menu ?? const SizedBox(width: RowMenu.slot),
      ],
    );
  }
}

/// What a [ListRow] below shows in its chevron's place: a phone row's ⋯.
class RowEnd extends InheritedWidget {
  const RowEnd({super.key, required this.end, required super.child});
  final Widget end;
  static Widget? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RowEnd>()?.end;
  @override
  bool updateShouldNotify(RowEnd old) => old.end != end;
}

/// One fact on a details card: its label, then its value on the same line,
/// or under it when the card is narrow.
class FactRow extends StatelessWidget {
  const FactRow(this.label, this.value, {super.key});
  final String label, value;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    return Semantics(
      label: '$label: $value',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.xs),
        child: LayoutBuilder(
          builder: (context, box) {
            final name = Text(
              label,
              style: text.bodySmall?.copyWith(color: c.secondary),
            );
            final shown = Text(value, style: text.bodyMedium);
            return narrowAt(context, box.maxWidth, Space.xxxl * 5)
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [name, shown],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 2, child: name),
                      const SizedBox(width: Space.md),
                      Expanded(flex: 3, child: shown),
                    ],
                  );
          },
        ),
      ),
    );
  }
}

/// One line of chips or small buttons that scrolls sideways when it doesn't
/// fit (review 1 of Simpler groups: New list's presets). Its edges fade
/// where there's more. Windows has no swipe, so there a ‹ and › appear at
/// the ends while there's more that way, and the mouse wheel scrolls it
/// sideways.
class ScrollRow extends StatefulWidget {
  const ScrollRow({super.key, required this.children});
  final List<Widget> children;
  @override
  State<ScrollRow> createState() => _ScrollRowState();
}

class _ScrollRowState extends State<ScrollRow> {
  final controller = ScrollController();
  bool before = false, after = false;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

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

  /// Most of a view's width that way, so the next chips come into view.
  void page(int direction) {
    if (!controller.hasClients) return;
    final p = controller.position;
    final to = (p.pixels + direction * p.viewportDimension * .8).clamp(
      p.minScrollExtent,
      p.maxScrollExtent,
    );
    controller.animateTo(
      to,
      duration: Motion.of(context, Motion.medium),
      curve: Motion.enter,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final desktop = isDesktop(context);
    final row = NotificationListener<ScrollMetricsNotification>(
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
          child: Listener(
            // A mouse wheel moves the row sideways (Windows).
            onPointerSignal: (e) {
              if (e is! PointerScrollEvent || !controller.hasClients) return;
              final p = controller.position;
              final delta = e.scrollDelta.dx != 0
                  ? e.scrollDelta.dx
                  : e.scrollDelta.dy;
              if (p.maxScrollExtent <= 0) return;
              GestureBinding.instance.pointerSignalResolver.register(e, (_) {
                controller.jumpTo(
                  (p.pixels + delta).clamp(
                    p.minScrollExtent,
                    p.maxScrollExtent,
                  ),
                );
              });
            },
            child: SingleChildScrollView(
              controller: controller,
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final (i, child) in widget.children.indexed) ...[
                    if (i > 0) const SizedBox(width: Space.sm),
                    child,
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (!desktop) return row;
    return Row(
      children: [
        if (before)
          AppIconButton(
            key: const ValueKey('scroll-row-back'),
            icon: Icons.chevron_left,
            tooltip: 'Show earlier',
            onPressed: () => page(-1),
          ),
        Expanded(child: row),
        if (after)
          AppIconButton(
            key: const ValueKey('scroll-row-next'),
            icon: Icons.chevron_right,
            tooltip: 'Show more',
            onPressed: () => page(1),
          ),
      ],
    );
  }
}

/// Gives its child a minimum height that reaches the window's bottom, less
/// [bottom], from wherever it sits (review 3 of Simpler groups: Notes and
/// Polls & Questions reach the bottom). Content taller than that scrolls as
/// before. It measures after each layout.
class FillDown extends StatefulWidget {
  const FillDown({super.key, required this.builder, this.bottom = Space.xl});
  final Widget Function(BuildContext context, double minHeight) builder;
  final double bottom;
  @override
  State<FillDown> createState() => _FillDownState();
}

class _FillDownState extends State<FillDown> {
  double minHeight = 0;

  void measure() {
    if (!mounted) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    final top = box.localToGlobal(Offset.zero).dy;
    final next = math.max(
      0.0,
      MediaQuery.sizeOf(context).height - top - widget.bottom,
    );
    if ((next - minHeight).abs() > 1) setState(() => minHeight = next);
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => measure());
    return widget.builder(context, minHeight);
  }
}
