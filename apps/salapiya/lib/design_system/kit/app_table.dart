import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'dashboard.dart';
import 'focus_ring.dart';
import 'money.dart';
import 'motion_transitions.dart' show AnimatedEntries;
import 'rows.dart';
import 'status.dart';

/// One column of an [AppTable]: a fixed [width], or a [flex] share of what's
/// left.
typedef AppTableColumn = ({String label, int flex, double? width});

/// The date column's width.
const dateColumn = Space.xxxl * 2 + Space.lg;

class AppTableRow {
  const AppTableRow({
    required this.id,
    required this.cells,
    required this.money,
    required this.spoken,
    required this.narrow,
    this.onTap,
    this.action,
    this.lead,
  }) : header = null;

  /// Starts a group of rows, e.g. one day of a dated list. It takes no part
  /// in the columns, so every day's rows share one set of widths. Space sets
  /// it apart: there's no hairline around it, and `groupGap` above it.
  const AppTableRow.header(this.id, Widget this.header)
    : cells = const [],
      money = const [],
      spoken = '',
      narrow = header,
      onTap = null,
      action = null,
      lead = null;

  final String id;
  final Widget? header;

  /// One widget per [AppTable.columns].
  final List<Widget> cells;

  /// One amount per [AppTable.moneyColumns].
  final List<String?> money;

  /// What a screen reader hears for the row.
  final String spoken;

  /// The same row in a narrow card.
  final Widget narrow;
  final VoidCallback? onTap;

  /// Sits outside the row's own target, so it stays its own control.
  final Widget? action;

  /// The same, before the row: a checkbox, say.
  final Widget? lead;
}

/// The width of a small action column: [label] and its chevron.
double _actionWidth(BuildContext context, String label) {
  final painter = TextPainter(
    text: TextSpan(text: label, style: Theme.of(context).textTheme.labelMedium),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return (width + Space.lg + Space.sm + Space.xxs).ceilToDouble();
}

/// A table (§2 Data display): columns at 528 × the text scale and wider, rows
/// below that. Each amount column has one measured width, so every column
/// starts at the same x on every row.
class AppTable extends StatelessWidget {
  const AppTable({
    super.key,
    required this.columns,
    required this.rows,
    this.moneyColumns = const [],
    this.actionLabel,
    this.actionSlot,
    this.dense = false,
    this.leadWidth,
    this.measure,
    this.equalMoney = false,
    this.ruleBefore,
    this.animate = false,
  });
  final List<AppTableColumn> columns;

  /// List insert and remove (0.9, §10), by each row's [AppTableRow.id]: see
  /// `ListGroup.animate`.
  final bool animate;
  final List<String> moneyColumns;
  final List<AppTableRow> rows;

  /// More amounts to measure each money column by, beyond the rows shown:
  /// a filtered table passes every row's, so its columns don't move when
  /// the filter changes (review 1 of Simpler groups).
  final List<List<String?>>? measure;

  /// The money columns share one width (the widest), so the space between
  /// them is even. The column after [ruleBefore] keeps its own.
  final bool equalMoney;

  /// The money column with a hairline rule before it, setting it apart: a
  /// Total at the end, say.
  final int? ruleBefore;

  /// Reserves a column as wide as this label for each row's action.
  final String? actionLabel;

  /// Reserves a column this wide for an action with no label, a row's ⋯
  /// (`RowMenu.slot`). Ignored when [actionLabel] is set.
  final double? actionSlot;

  /// Rows of one line, for long lists.
  final bool dense;

  /// Reserves a column this wide for each row's [AppTableRow.lead].
  final double? leadWidth;

  /// The narrow table: rows under their group headers, with hairlines only
  /// between the rows of a group.
  Widget _groupedList(BuildContext context) {
    Widget keyed(AppTableRow r) =>
        animate ? KeyedSubtree(key: ValueKey(r.id), child: r.narrow) : r.narrow;
    if (rows.every((r) => r.header == null)) {
      return ListGroup(
        animate: animate,
        children: [for (final r in rows) keyed(r)],
      );
    }
    final children = <Widget>[];
    var group = <Widget>[];
    void close() {
      if (group.isEmpty) return;
      children.add(ListGroup(animate: animate, children: group));
      group = [];
    }

    for (final r in rows) {
      if (r.header == null) {
        group.add(keyed(r));
      } else {
        close();
        children.add(
          _GroupHeader(
            first: children.isEmpty,
            inset: ListRow.horizontalPadding,
            child: r.header!,
          ),
        );
      }
    }
    close();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }

  /// Each column's width, null for one that shares [room] by its flex. A
  /// share too narrow for its status pills' longest word is given that much
  /// instead, so "Upcoming" never breaks (1.0).
  List<double?> _sizes(
    BuildContext context,
    Iterable<AppTableRow> data,
    double room,
    double scale,
  ) {
    final sizes = [
      for (final column in columns)
        column.width == null ? null : column.width! * scale,
    ];
    final needs = [
      for (final i in sizes.indexed)
        {
          for (final r in data)
            if (i.$2 == null && i.$1 < r.cells.length)
              if (_pillIn(r.cells[i.$1]) case final StatusPill pill)
                pill.label: pill,
        }.values.fold<double>(
          0,
          (w, pill) => math.max(w, pill.minWidthIn(context)),
        ),
    ];
    var shares = columns.fold(0, (n, column) => n + column.flex);
    for (var again = true; again;) {
      again = false;
      for (final (i, column) in columns.indexed) {
        if (sizes[i] != null || needs[i] <= room * column.flex / shares) {
          continue;
        }
        sizes[i] = needs[i];
        room -= needs[i];
        shares -= column.flex;
        again = shares > 0;
      }
    }
    return sizes;
  }

  static StatusPill? _pillIn(Widget? cell) {
    while (cell is SingleChildRenderObjectWidget) {
      cell = cell.child;
    }
    return cell is StatusPill ? cell : null;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scale = MediaQuery.textScalerOf(context).scale(1);
      final data = rows.where((r) => r.header == null);
      final widths = [
        for (final (i, label) in moneyColumns.indexed)
          moneyColumnWidth(context, [
            label,
            for (final r in data) r.money[i],
            ...?(measure != null && i < measure!.length ? measure![i] : null),
          ]),
      ];
      if (equalMoney) {
        final shared = [
          for (final (i, w) in widths.indexed)
            if (i != ruleBefore) w,
        ].fold<double>(0, math.max);
        for (var i = 0; i < widths.length; i++) {
          if (i != ruleBefore) widths[i] = shared;
        }
      }
      // A rule is a hairline with a gap on each side of it.
      const ruleGap = Space.md + 1;
      final actionWidth = actionLabel == null
          ? actionSlot
          : _actionWidth(context, actionLabel!);
      // Fixed widths grow with the text; what's left must still hold the
      // flexible columns, or the table turns into rows.
      final fixed =
          [
            for (final column in columns) (column.width ?? 0) * scale,
            ...widths,
          ].fold<double>(0, (a, b) => a + b) +
          Space.md * (columns.length + moneyColumns.length - 1) +
          (ruleBefore == null ? 0 : ruleGap) +
          Space.sm * 2 +
          (leadWidth ?? 0) +
          (actionWidth == null ? 0 : actionWidth + Space.sm);
      final shares = columns.fold(0, (n, column) => n + column.flex);
      if (narrowAt(context, box.maxWidth, tableBase) ||
          box.maxWidth - fixed < shares * Space.xxxl * scale) {
        return _groupedList(context);
      }
      final sizes = _sizes(context, data, box.maxWidth - fixed, scale);
      final c = CraftTheme.of(context);
      final text = Theme.of(context).textTheme;
      final head = text.labelMedium?.copyWith(color: c.secondary);
      final minHeight = isDesktop(context)
          ? (dense ? Space.compactRow : Space.compactTwoLineRow)
          : (dense ? Space.target : Space.target + Space.sm);
      Widget cells(
        List<Widget> children,
        List<Widget> money, {
        double rule = Space.lg,
      }) => Row(
        children: [
          for (final (i, column) in columns.indexed) ...[
            if (i > 0) const SizedBox(width: Space.md),
            if (sizes[i] != null)
              SizedBox(width: sizes[i], child: children[i])
            else
              Expanded(flex: column.flex, child: children[i]),
          ],
          for (final (i, m) in money.indexed) ...[
            const SizedBox(width: Space.md),
            if (i == ruleBefore) ...[
              SizedBox(
                width: 1,
                height: rule,
                child: ColoredBox(color: c.divider),
              ),
              const SizedBox(width: Space.md),
            ],
            SizedBox(
              width: widths[i],
              child: Align(alignment: AlignmentDirectional.centerEnd, child: m),
            ),
          ],
        ],
      );
      Widget action(Widget? child) => actionWidth == null
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsetsDirectional.only(start: Space.sm),
              child: SizedBox(
                width: actionWidth,
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: child,
                ),
              ),
            );
      const padding = EdgeInsets.symmetric(
        horizontal: Space.sm,
        vertical: Space.xs,
      );
      // A row and the hairline above it, as one piece that can move.
      List<Widget> rowParts(int n, AppTableRow r) => [
        if (n > 0 && r.header == null && rows[n - 1].header == null)
          Divider(height: 1, color: c.divider),
        if (r.header != null)
          _GroupHeader(first: n == 0, inset: Space.sm, child: r.header!)
        else
          _HoverRow(
            key: ValueKey('hover-${r.id}'),
            enabled: r.onTap != null,
            child: Row(
              children: [
                if (leadWidth != null)
                  SizedBox(width: leadWidth, child: r.lead),
                Expanded(
                  child: Semantics(
                    container: true,
                    onTap: r.onTap,
                    button: r.onTap != null,
                    label: r.spoken,
                    excludeSemantics: true,
                    child: Pressable(
                      press: false,
                      key: ValueKey('row-${r.id}'),
                      onTap: r.onTap,
                      // The row's own hover fill spans the action too.
                      hoverColor: Colors.transparent,
                      padding: padding,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: minHeight),
                        child: cells(r.cells, [
                          for (final m in r.money) MoneyAmount(m),
                        ], rule: minHeight),
                      ),
                    ),
                  ),
                ),
                action(r.action),
              ],
            ),
          ),
      ];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ExcludeSemantics(
            child: Row(
              children: [
                if (leadWidth != null) SizedBox(width: leadWidth),
                Expanded(
                  child: Padding(
                    padding: padding,
                    child: cells(
                      [for (final col in columns) Text(col.label, style: head)],
                      [for (final m in moneyColumns) Text(m, style: head)],
                    ),
                  ),
                ),
                action(null),
              ],
            ),
          ),
          Divider(height: 1, color: c.divider),
          if (animate && {for (final r in rows) r.id}.length == rows.length)
            AnimatedEntries(
              children: [
                for (final (n, r) in rows.indexed)
                  KeyedSubtree(
                    key: ValueKey(r.id),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: rowParts(n, r),
                    ),
                  ),
              ],
            )
          else
            for (final (n, r) in rows.indexed) ...rowParts(n, r),
        ],
      );
    },
  );
}

/// A table row's hover fill on Windows, across the whole row, its action
/// column included (0.9, §7: it stopped short of Log payment). The action
/// keeps its own target; this only paints.
class _HoverRow extends StatefulWidget {
  const _HoverRow({super.key, required this.enabled, required this.child});
  final bool enabled;
  final Widget child;
  @override
  State<_HoverRow> createState() => _HoverRowState();
}

class _HoverRowState extends State<_HoverRow> {
  bool hovered = false;
  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || !isDesktop(context)) return widget.child;
    final c = CraftTheme.of(context);
    return MouseRegion(
      onEnter: (_) => setState(() => hovered = true),
      onExit: (_) => setState(() => hovered = false),
      child: AnimatedContainer(
        duration: Motion.of(context, Motion.quick),
        curve: Motion.enter,
        decoration: BoxDecoration(
          color: hovered ? c.subtle : null,
          borderRadius: BorderRadius.circular(Radii.controlOf(context)),
        ),
        child: widget.child,
      ),
    );
  }
}

/// Where a group starts: `groupGap` above it, or `md` under the table's own
/// header, and close to the rows it belongs to.
class _GroupHeader extends StatelessWidget {
  const _GroupHeader({
    required this.first,
    required this.inset,
    required this.child,
  });
  final bool first;
  final double inset;
  final Widget child;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      inset,
      first ? Space.md : Space.groupGap,
      inset,
      Space.xs,
    ),
    child: child,
  );
}

/// "Show more": lists grow by a page rather than paging (§2 Tables).
class ShowMore extends StatelessWidget {
  const ShowMore({super.key, required this.left, required this.onPressed});
  final int left;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: CardLink(
      'Show more · $left left',
      icon: Icons.expand_more,
      onPressed: onPressed,
    ),
  );
}
