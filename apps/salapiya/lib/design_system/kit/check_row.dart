import 'package:flutter/material.dart';

import '../theme.dart';
import 'dashboard.dart' show detailLine, narrowAt, rowBase, tableBase;
import 'detail_text.dart';
import 'focus_ring.dart';
import 'rows.dart';

/// Whether a [CheckRow] this wide shows its details as columns.
bool checkRowColumns(BuildContext context, double width) =>
    !narrowAt(context, width, tableBase);

/// A row I tick off (§5, since 0.8): the checkbox at the start ticks, and the
/// rest of the row opens the item. At least 48 tall on both platforms,
/// because a shopping list is used on the move. A ticked row is struck
/// through and muted; where it moves (Groceries' In the cart) is the
/// caller's. The trailing figure moves under the text when the row is
/// narrow, so it's never cut. [details] sit in columns beside the title
/// where the row is as wide as a table (Windows has the room), under a
/// [CheckRowHeader], and as one line under the title otherwise.
class CheckRow extends StatelessWidget {
  const CheckRow({
    super.key,
    required this.title,
    required this.checked,
    required this.onChanged,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.onLongPress,
    this.checkKey,
    this.checkLabel,
    this.struck,
    this.details = const [],
    this.trailingWidth,
  });
  final String title;
  final String? subtitle;

  /// One entry per column, empty for a blank cell, so every row of a list
  /// passes the same number and the columns line up.
  final List<String> details;

  /// The trailing column's width in a wide row, the same on every row of a
  /// list (`moneyColumnWidth`), so the columns before it line up. A row with
  /// no trailing figure keeps the space.
  final double? trailingWidth;
  final bool checked;

  /// Null disables the tick (an archived list, say).
  final ValueChanged<bool>? onChanged;

  /// Usually an amount, already formatted.
  final Widget? trailing;

  /// Opens the item. Null: the row only ticks.
  final VoidCallback? onTap;

  /// Starts choosing several (Groceries' Select items).
  final VoidCallback? onLongPress;
  final Key? checkKey;

  /// What a screen reader hears for the checkbox; the title by default.
  final String? checkLabel;

  /// Struck through and muted; [checked] by default. A row being selected
  /// is checked without being struck.
  final bool? struck;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final strike = (struck ?? checked)
        ? TextStyle(
            color: c.secondary,
            decoration: TextDecoration.lineThrough,
            decorationColor: c.secondary,
          )
        : null;
    final change = onChanged;
    return LayoutBuilder(
      builder: (context, box) {
        final narrow = narrowAt(context, box.maxWidth, rowBase);
        final columns =
            details.isNotEmpty && checkRowColumns(context, box.maxWidth);
        final filled = [
          for (final d in details)
            if (d.isNotEmpty) d,
        ];
        final under =
            subtitle ?? (columns || filled.isEmpty ? null : detailLine(filled));
        final muted = text.bodySmall?.copyWith(color: c.secondary);
        final words = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: text.titleSmall?.merge(strike)),
            if (under != null) DetailText(under, style: muted),
            if (narrow && trailing != null) ...[
              const SizedBox(height: Space.xs),
              Align(alignment: AlignmentDirectional.centerEnd, child: trailing),
            ],
          ],
        );
        final keepColumn = columns && trailingWidth != null;
        return ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Space.target),
          child: Row(
            children: [
              Semantics(
                label: checkLabel ?? title,
                checked: checked,
                child: SizedBox.square(
                  dimension: Space.target,
                  child: Center(
                    child: Checkbox(
                      key: checkKey,
                      value: checked,
                      materialTapTargetSize: MaterialTapTargetSize.padded,
                      onChanged: change == null
                          ? null
                          : (v) => change(v ?? !checked),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: MergeSemantics(
                  child: Semantics(
                    button: onTap != null,
                    onLongPress: onLongPress,
                    child: GestureDetector(
                      onLongPress: onLongPress,
                      child: Pressable(
                        onTap: onTap,
                        padding: CheckRowHeader.padding,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minHeight: Space.target - Space.sm,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                flex: columns ? CheckRowHeader.titleFlex : 1,
                                child: words,
                              ),
                              if (columns)
                                for (final d in details) ...[
                                  const SizedBox(width: Space.md),
                                  Expanded(
                                    flex: CheckRowHeader.detailFlex,
                                    child: Text(
                                      d,
                                      style: text.bodyMedium?.merge(strike),
                                    ),
                                  ),
                                ],
                              if (!narrow &&
                                  (trailing != null || keepColumn)) ...[
                                const SizedBox(width: Space.lg),
                                if (keepColumn)
                                  SizedBox(
                                    width: trailingWidth,
                                    child: Align(
                                      alignment: AlignmentDirectional.centerEnd,
                                      child: trailing,
                                    ),
                                  )
                                else
                                  trailing!,
                              ],
                              if (onTap != null) ...[
                                const SizedBox(width: Space.sm),
                                Icon(
                                  Icons.chevron_right,
                                  size: ListRow.leadingSize(context),
                                  color: c.secondary,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// The column names over wide [CheckRow]s, lined up with them: the title's,
/// one per detail, and the trailing column's. Screen readers skip it; each
/// row already reads whole.
class CheckRowHeader extends StatelessWidget {
  const CheckRowHeader({
    super.key,
    required this.title,
    required this.details,
    this.trailing,
    this.trailingWidth,
    this.chevron = true,
  });
  final String title;
  final List<String> details;
  final String? trailing;
  final double? trailingWidth;

  /// Whether the rows under it end in a chevron.
  final bool chevron;

  static const padding = EdgeInsets.symmetric(
    horizontal: Space.sm,
    vertical: Space.xs,
  );
  static const titleFlex = 3, detailFlex = 2;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final style = Theme.of(context).textTheme.labelMedium
        ?.copyWith(color: c.secondary);
    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.only(top: Space.sm),
        child: Row(
          children: [
            const SizedBox(width: Space.target),
            Expanded(
              child: Padding(
                padding: padding,
                child: Row(
                  children: [
                    Expanded(
                      flex: titleFlex,
                      child: Text(title, style: style),
                    ),
                    for (final d in details) ...[
                      const SizedBox(width: Space.md),
                      Expanded(
                        flex: detailFlex,
                        child: Text(d, style: style),
                      ),
                    ],
                    if (trailingWidth != null) ...[
                      const SizedBox(width: Space.lg),
                      SizedBox(
                        width: trailingWidth,
                        child: Text(
                          trailing ?? '',
                          style: style,
                          textAlign: TextAlign.end,
                        ),
                      ),
                    ],
                    if (chevron) ...[
                      const SizedBox(width: Space.sm),
                      SizedBox(width: ListRow.leadingSize(context)),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
