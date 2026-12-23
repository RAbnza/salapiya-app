import 'package:flutter/material.dart';

import '../theme.dart';
import 'dashboard.dart' show RowEnd;
import 'detail_text.dart';
import 'focus_ring.dart';
import 'motion_transitions.dart' show AnimatedEntries;

/// A list row. One line is at least 48 tall (36 on Windows); two lines are
/// at least 56 (48 on Windows). The leading icon, the text block,
/// [trailing] (usually a `MoneyAmount` or `StatusPill`) and the chevron are
/// all centered vertically on the row.
class ListRow extends StatelessWidget {
  const ListRow({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.leadingColor,
    this.avatar,
    this.trailing,
    this.onTap,
    this.stackTrailing = false,
    this.trailingStart = false,
    this.titleEnd,
    this.status,
    this.statusColor,
    this.chevron = true,
  });
  final String title;
  final String? subtitle;

  /// A status in words that starts the second line ("Overdue 3 days"),
  /// in [statusColor] (`secondary` if null), before [subtitle]. A phone's
  /// two-line row says its status this way instead of with a pill.
  final String? status;
  final Color? statusColor;
  final IconData? leading;

  /// The leading icon's color, such as a status tone; `secondary` if null.
  final Color? leadingColor;

  /// A person's picture in place of [leading] (0.8, the profile picture).
  final Widget? avatar;
  final Widget? trailing;

  /// Puts [trailing] under the text, end-aligned, for rows too narrow to
  /// hold both side by side (e.g. at 200% text). Amounts are never cut.
  final bool stackTrailing;

  /// With [stackTrailing], the trailing sits at the text's start rather
  /// than its end: a third line under the details (16.5 review).
  final bool trailingStart;

  /// At the end of the title's first line, so the subtitle keeps the row's
  /// width. For a status pill in a narrow row.
  final Widget? titleEnd;

  /// Adds a chevron and makes the row one target.
  final VoidCallback? onTap;

  /// False for a choice in a picker: it chooses, it doesn't open anything,
  /// so it has no chevron (0.9, 9.7).
  final bool chevron;

  static const horizontalPadding = Space.md, leadingGap = Space.md;

  /// The space a row keeps above its text: what a card whose content
  /// starts with rows takes out of its header gap (`OverviewCard.rowsFirst`).
  static double verticalPadding(BuildContext context) =>
      isDesktop(context) ? Space.xs + Space.xxs : Space.sm;

  /// The leading icon and chevron: 24, or 16 on Windows.
  static double leadingSize(BuildContext context) =>
      isDesktop(context) ? Space.compactControlIcon : Space.xl;

  /// Where row text starts when rows have a leading icon; dividers inset here.
  static double textInset(BuildContext context) =>
      horizontalPadding + leadingSize(context) + leadingGap;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final twoLine = subtitle != null || status != null;
    final compact = isDesktop(context);
    final muted = text.bodySmall?.copyWith(color: c.secondary);
    final iconSize = leadingSize(context);
    // A phone row's ⋯ sits where the chevron would (16.5 review), its
    // touch area reaching into the row's end padding.
    final end = RowEnd.of(context);
    return MergeSemantics(
      child: Semantics(
        button: onTap != null,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: switch ((twoLine, compact)) {
              (true, true) => Space.compactTwoLineRow,
              (true, false) => Space.target + Space.sm,
              (false, true) => Space.compactRow,
              (false, false) => Space.target,
            },
          ),
          child: Pressable(
            onTap: onTap,
            // Windows' two-line rows fit 48 with a tighter inset.
            padding: EdgeInsets.symmetric(
              horizontal: horizontalPadding,
              vertical: compact ? Space.xs + Space.xxs : Space.sm,
            ),
            child: Row(
              children: [
                if (avatar != null) ...[
                  avatar!,
                  const SizedBox(width: leadingGap),
                ] else if (leading != null) ...[
                  Icon(
                    leading,
                    size: iconSize,
                    color: leadingColor ?? c.secondary,
                  ),
                  const SizedBox(width: leadingGap),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (titleEnd != null)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Expanded(
                              child: Text(title, style: text.titleSmall),
                            ),
                            const SizedBox(width: Space.sm),
                            titleEnd!,
                          ],
                        )
                      else
                        Text(title, style: text.titleSmall),
                      if (status != null)
                        DetailText.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: status,
                                style: muted?.copyWith(
                                  color: statusColor ?? c.secondary,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              if (subtitle?.isNotEmpty ?? false)
                                TextSpan(text: ' · $subtitle'),
                            ],
                          ),
                          style: muted,
                        )
                      else if (twoLine)
                        DetailText(subtitle!, style: muted),
                      if (stackTrailing && trailing != null) ...[
                        const SizedBox(height: Space.xs),
                        Align(
                          alignment: trailingStart
                              ? AlignmentDirectional.centerStart
                              : AlignmentDirectional.centerEnd,
                          child: trailing,
                        ),
                      ],
                    ],
                  ),
                ),
                if (trailing != null && !stackTrailing) ...[
                  const SizedBox(width: Space.lg),
                  trailing!,
                ],
                if (end != null) ...[
                  const SizedBox(width: Space.sm),
                  SizedBox(
                    width: iconSize,
                    height: iconSize,
                    child: OverflowBox(
                      maxWidth: Space.target,
                      maxHeight: Space.target,
                      child: end,
                    ),
                  ),
                ] else if (onTap != null && chevron) ...[
                  const SizedBox(width: Space.sm),
                  Icon(Icons.chevron_right, size: iconSize, color: c.secondary),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Rows separated by hairlines inset to the text start; none after the last.
class ListGroup extends StatelessWidget {
  const ListGroup({
    super.key,
    required this.children,
    this.leading = false,
    this.endIndent = 0,
    this.animate = false,
  });
  final List<Widget> children;

  /// List insert and remove (0.9, §10): after my own change, a row that
  /// arrives grows in and one that goes shrinks out ([AnimatedEntries]).
  /// Each child needs its own key; without them the rows just swap.
  final bool animate;

  /// True when the rows have leading icons, so dividers start at the text.
  final bool leading;

  /// Where the dividers stop short of the right edge: the New sheet's rows
  /// reach into its gutter, so their lines end where the gutter starts.
  final double endIndent;
  @override
  Widget build(BuildContext context) {
    Widget divider() => Divider(
      height: 1,
      thickness: 1,
      indent: leading ? ListRow.textInset(context) : ListRow.horizontalPadding,
      endIndent: endIndent,
    );
    if (animate && AnimatedEntries.keyed(children)) {
      // Each row carries the hairline above it, so the two move together.
      return AnimatedEntries(
        children: [
          for (final (i, row) in children.indexed)
            KeyedSubtree(
              key: row.key,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [if (i > 0) divider(), row],
              ),
            ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, row) in children.indexed) ...[if (i > 0) divider(), row],
      ],
    );
  }
}

/// The line between groups of rows in a sheet (24 November): full width and
/// thicker than a row's hairline, so it reads as a different thing, not a
/// row divider that's the wrong length.
class SectionRule extends StatelessWidget {
  const SectionRule({super.key});
  @override
  Widget build(BuildContext context) => Divider(
    height: Space.lg + Space.xs,
    // 2.5: 2 read the same as a row's 1 on a phone, 3 and 4 too heavy.
    thickness: Space.xxs * 1.25,
    color: CraftTheme.of(context).divider,
  );
}
