import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/semantics.dart' show SemanticsProperties;

import '../theme.dart';
import 'focus_ring.dart' show isDesktop;

/// A wide table (0.8, the monthly report of a plan paid over time): the
/// first columns fixed (what, and a first figure such as a price), a column
/// per month scrolling sideways with a visible scrollbar, and a last column
/// (a total) fixed at the end. Rows can be section headings, rows that fold
/// open to their children, totals and quieter rows; a cell can carry a short
/// note under its value ("Keeper covering"). Every month column has one
/// measured width, so nothing moves while scrolling. With few months the
/// table is only as wide as they need, Total right after the last one. No
/// package: three columns of rows that share each row's height.

enum WideRowKind { section, normal, child, total, quiet }

class WideColumn {
  const WideColumn(this.label, {this.sub = '', this.tint = false});
  final String label, sub;

  /// Tinted (`selection`): this month.
  final bool tint;
}

class WideRow {
  const WideRow({
    required this.id,
    required this.label,
    required this.cells,
    this.sub = '',
    this.lead,
    this.trail,
    this.kind = WideRowKind.normal,
    this.notes = const {},
    this.expanded,
    this.onToggle,
    this.depth,
  });
  final String id, label, sub;

  /// How far in its label sits, a step each: a child is one step in unless
  /// this says otherwise (16.7: an account, its terms, their items).
  final int? depth;

  double get indent =>
      (depth ?? (kind == WideRowKind.child ? 1 : 0)) * Space.lg;

  /// The first figure (fixed, after the label) and the last (the total).
  final String? lead, trail;

  /// One value per [WideTable.columns]; null leaves the cell blank.
  final List<String?> cells;

  /// A short note under a cell's value, by column, in the error tone.
  final Map<int, String> notes;
  final WideRowKind kind;

  /// Folds: non-null for a row with children, which [onToggle] shows or
  /// hides.
  final bool? expanded;
  final VoidCallback? onToggle;
}

class WideTable extends StatefulWidget {
  const WideTable({
    super.key,
    required this.columns,
    required this.rows,
    this.whatLabel = 'What',
    this.leadLabel = 'Price',
    this.trailLabel = 'Total',
    this.scrollTo,
    this.measure = const [],
    this.scroll = true,
  });

  /// False inside a zoomable view (a phone's wide view): the months take
  /// their full width and the view moves them.
  final bool scroll;
  final List<WideColumn> columns;
  final List<WideRow> rows;

  /// Rows the widths are measured by but that aren't shown, such as folded
  /// children, so opening one doesn't move the columns.
  final List<WideRow> measure;

  /// Lays out every figure in [rows] ahead of the table, a slice of about a
  /// frame's time at a time, so the table and each fold draw from what's
  /// ready (16.5 review). [onProgress] gets how far it is (0 to 1) and the
  /// row it's on. Reads [context] only before it starts.
  static Future<void> prepare(
    BuildContext context,
    List<WideRow> rows, {
    void Function(double done, String row)? onProgress,
  }) async {
    final look = _Look(context);
    if (_Figures.look != look.key) _Figures.clear(look.key);
    final clock = Stopwatch()..start();
    for (var i = 0; i < rows.length; i++) {
      final r = rows[i];
      for (final v in r.cells) {
        if (v != null) look.cell(r, v);
      }
      for (final n in r.notes.values) {
        look.noteOf(n);
      }
      if (clock.elapsedMilliseconds >= 8) {
        onProgress?.call((i + 1) / rows.length, r.label);
        await SchedulerBinding.instance.endOfFrame;
        clock.reset();
      }
    }
    onProgress?.call(1, '');
  }

  final String whatLabel, leadLabel, trailLabel;

  /// The column to bring into view first (this month).
  final int? scrollTo;

  @override
  State<WideTable> createState() => _WideTableState();
}

/// The figures' look and layout, shared by [WideTable] and
/// [WideTable.prepare], so both lay out the same keys the same way.
class _Look {
  _Look(BuildContext context)
    : c = CraftTheme.of(context),
      text = Theme.of(context).textTheme,
      dir = Directionality.of(context),
      scaler = MediaQuery.textScalerOf(context);
  final CraftTheme c;
  final TextTheme text;
  final TextDirection dir;
  final TextScaler scaler;
  static const figures = [FontFeature.tabularFigures()];

  String get key => '${c.dark}|${c.highContrast}|$scaler|$dir';
  Color get error => c.tone(NoticeTone.error).$1;
  TextStyle? value(WideRowKind k) => switch (k) {
    WideRowKind.total => text.titleSmall?.copyWith(fontFeatures: figures),
    WideRowKind.child || WideRowKind.quiet => text.bodySmall?.copyWith(
      color: c.secondary,
      fontFeatures: figures,
    ),
    _ => text.bodyMedium?.copyWith(fontFeatures: figures),
  };
  TextStyle? get note => text.labelSmall?.copyWith(color: error);
  TextPainter layout(String v, TextStyle? style) => TextPainter(
    text: TextSpan(text: v, style: style),
    textDirection: dir,
    textScaler: scaler,
    maxLines: 1,
  )..layout();

  /// A row's cell and note painters, from the shared figures.
  TextPainter cell(WideRow r, String v) =>
      _Figures.of('${r.kind.name}|$v', () => layout(v, value(r.kind)));
  TextPainter noteOf(String v) => _Figures.of('note|$v', () => layout(v, note));
}

class _WideTableState extends State<WideTable> {
  final scroll = ScrollController();
  double _column = 0;

  /// How far the months start from the table's left edge in the scroll:
  /// zero when only the months scroll, the label and first figure when the
  /// whole table does.
  double _start = 0;

  /// Each row's three parts as last built, kept while nothing they show has
  /// changed, so a fold rebuilds only the rows it adds (16.5 review: the
  /// report lagged on every click).
  final _built = <String, (String, Widget, Widget)>{};

  /// Each row's month cells, laid out once and painted (16.5 review: 1,500
  /// cell widgets took 50–150 ms a frame on Windows). Kept while the row
  /// shows the same.
  final _painted = <String, (String, List<_Cell?>)>{};
  int _version = 0;
  String _shown = '';
  TextPainter? _icon;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final at = widget.scrollTo;
      if (!mounted || at == null || !scroll.hasClients) return;
      scroll.jumpTo(
        math.min(
          scroll.position.maxScrollExtent,
          _start + math.max(0, (at - 1) * _column),
        ),
      );
    });
  }

  @override
  void dispose() {
    scroll.dispose();
    for (final (_, cells) in _painted.values) {
      _Cell.disposeAll(cells);
    }
    _icon?.dispose();
    super.dispose();
  }

  /// The few longest strings: with tabular figures the widest is among them.
  static List<String> _longest(List<String> xs, [int n = 4]) {
    if (xs.length <= n) return xs;
    final sorted = [...xs]..sort((a, b) => b.length.compareTo(a.length));
    return sorted.take(n).toList();
  }

  double _measure(BuildContext context, String text, TextStyle? style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final w = painter.width;
    painter.dispose();
    return w.ceilToDouble();
  }

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    const figures = [FontFeature.tabularFigures()];
    final error = c.tone(NoticeTone.error).$1;
    TextStyle? valueStyle(WideRowKind k) => switch (k) {
      WideRowKind.total => text.titleSmall?.copyWith(fontFeatures: figures),
      WideRowKind.child || WideRowKind.quiet => text.bodySmall?.copyWith(
        color: c.secondary,
        fontFeatures: figures,
      ),
      _ => text.bodyMedium?.copyWith(fontFeatures: figures),
    };
    TextStyle? labelStyle(WideRowKind k) => switch (k) {
      WideRowKind.section => text.labelMedium?.copyWith(color: c.secondary),
      WideRowKind.total || WideRowKind.normal => text.titleSmall,
      _ => text.bodySmall?.copyWith(color: c.secondary),
    };
    final head = text.labelMedium?.copyWith(color: c.secondary);
    final note = text.labelSmall?.copyWith(color: error);

    // One width for every month column, one for the first figure and one
    // for the total: the widest of what they hold. Figures are tabular, so
    // only the longest few of each style need measuring, not every cell.
    final cellText = <WideRowKind, List<String>>{};
    final leadText = <WideRowKind, List<String>>{};
    final trailText = <WideRowKind, List<String>>{};
    final notes = <String>[];
    var wanted = 0.0;
    final labels = <(WideRow, String)>[];
    for (final r in [...widget.rows, ...widget.measure]) {
      (cellText[r.kind] ??= []).addAll(r.cells.whereType<String>());
      if (r.lead != null) (leadText[r.kind] ??= []).add(r.lead!);
      if (r.trail != null) (trailText[r.kind] ??= []).add(r.trail!);
      notes.addAll(r.notes.values);
      labels.add((r, r.label.length >= r.sub.length ? r.label : r.sub));
    }
    double widest(Map<WideRowKind, List<String>> byKind, double start) {
      var w = start;
      for (final e in byKind.entries) {
        for (final v in _longest(e.value)) {
          w = math.max(w, _measure(context, v, valueStyle(e.key)));
        }
      }
      return w;
    }

    var column = 0.0;
    for (final v in _longest([
      for (final col in widget.columns) ...[col.label, col.sub],
    ])) {
      column = math.max(column, _measure(context, v, head));
    }
    column = widest(cellText, column);
    for (final n in _longest(notes)) {
      column = math.max(
        column,
        _measure(context, n, note) + Space.md + Space.xxs,
      );
    }
    var lead = widest(leadText, _measure(context, widget.leadLabel, head));
    var trail = widest(trailText, _measure(context, widget.trailLabel, head));
    labels.sort((a, b) => b.$2.length.compareTo(a.$2.length));
    for (final (r, _) in labels.take(8)) {
      wanted = math.max(
        wanted,
        math.max(
              _measure(context, r.label, labelStyle(r.kind)),
              _measure(context, r.sub, text.bodySmall),
            ) +
            r.indent +
            (r.expanded != null ? Space.lg + Space.xs : 0),
      );
    }
    column += Space.md * 2;
    lead += Space.md * 2;
    trail += Space.md * 2;
    wanted = math.min(wanted + Space.md, 280 * scale);
    _column = column;

    return LayoutBuilder(
      builder: (context, box) {
        // A narrow window first takes width from the labels (they end in
        // an ellipsis), so one month still shows between the fixed
        // columns. Narrower than that, the whole table scrolls sideways,
        // its labels whole again.
        final fixed = lead + trail + column;
        final room = widget.scroll && box.hasBoundedWidth
            ? box.maxWidth - fixed
            : double.infinity;
        final least = math.min(wanted, Space.target * 2 * scale);
        final whole = room < least;
        final label = whole ? wanted : math.min(wanted, room);
        final scrolls = widget.scroll && !whole;
        _start = whole ? label + lead : 0;

        final one =
            (isDesktop(context) ? Space.compactRow : Space.target) * scale;
        final two =
            (isDesktop(context)
                ? Space.compactTwoLineRow
                : Space.target + Space.sm) *
            scale;
        double height(WideRow r) =>
            r.sub.isNotEmpty || r.notes.isNotEmpty ? two : one;
        final headHeight = two;

        BoxDecoration? rule(WideRow r) =>
            r.kind == WideRowKind.section || r.kind == WideRowKind.total
            ? BoxDecoration(
                border: Border(top: BorderSide(color: c.divider)),
              )
            : null;

        // A plain value is one aligned Text; a column only when a note sits
        // under it, so a table of hundreds of cells stays light.
        Widget value(String? v, WideRowKind k, {String? n}) => n == null
            ? Align(
                alignment: AlignmentDirectional.centerEnd,
                child: v == null
                    ? null
                    : Text(v, style: valueStyle(k), maxLines: 1),
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (v != null) Text(v, style: valueStyle(k), maxLines: 1),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.error_outline, size: Space.md, color: error),
                      const SizedBox(width: Space.xxs),
                      Text(n, style: note, maxLines: 1),
                    ],
                  ),
                ],
              );

        Widget headCell(String a, String b, {bool end = true}) => Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: end
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            Text(a, style: head, maxLines: 1),
            if (b.isNotEmpty) Text(b, style: head, maxLines: 1),
          ],
        );

        Widget leftRow(WideRow r) {
          final indent = r.indent;
          final title = Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                r.label,
                style: labelStyle(r.kind),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (r.sub.isNotEmpty)
                Text(
                  r.sub,
                  style: text.bodySmall?.copyWith(color: c.secondary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          );
          final body = Row(
            children: [
              SizedBox(width: indent),
              if (r.expanded != null) ...[
                Icon(
                  r.expanded! ? Icons.expand_less : Icons.expand_more,
                  size: Space.lg,
                  color: c.secondary,
                ),
                const SizedBox(width: Space.xs),
              ],
              Expanded(child: title),
            ],
          );
          return Container(
            key: ValueKey('wide-label-${r.id}'),
            height: height(r),
            decoration: rule(r),
            child: Row(
              children: [
                SizedBox(
                  width: label,
                  child: r.onToggle == null
                      ? body
                      : Semantics(
                          button: true,
                          expanded: r.expanded,
                          child: InkWell(onTap: r.onToggle, child: body),
                        ),
                ),
                SizedBox(
                  width: lead,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.md),
                    child: value(r.lead, r.kind),
                  ),
                ),
              ],
            ),
          );
        }

        Widget rightRow(WideRow r) => Container(
          width: trail,
          height: height(r),
          decoration: rule(r),
          padding: const EdgeInsets.symmetric(horizontal: Space.md),
          child: value(r.trail, r.kind),
        );

        // Reuse a row's widgets while what it shows (and the table's widths
        // and theme) is the same; Flutter then skips rebuilding it.
        final shape =
            '$column|$lead|$trail|$label|${c.dark}|${c.highContrast}|'
            '${[for (final col in widget.columns) col.tint ? 1 : 0].join()}';
        final seen = <String>{};
        (Widget, Widget) parts(WideRow r) {
          seen.add(r.id);
          final sig = [
            shape,
            r.kind.name,
            r.label,
            r.sub,
            r.lead,
            r.trail,
            r.expanded,
            r.cells.join('\u0001'),
            r.notes.entries.map((e) => '${e.key}=${e.value}').join(','),
          ].join('\u0002');
          final had = _built[r.id];
          if (had != null && had.$1 == sig) return (had.$2, had.$3);
          final built = (leftRow(r), rightRow(r));
          _built[r.id] = (sig, built.$1, built.$2);
          return built;
        }

        final built = [for (final r in widget.rows) parts(r)];
        _built.removeWhere((id, _) => !seen.contains(id));

        // The month cells: laid out once per change and painted in one go.
        final dir = Directionality.of(context);
        final scaler = MediaQuery.textScalerOf(context);
        TextPainter layout(String v, TextStyle? style) => TextPainter(
          text: TextSpan(text: v, style: style),
          textDirection: dir,
          textScaler: scaler,
          maxLines: 1,
        )..layout();
        final iconSig = '${error.toARGB32()}|$scaler';
        if (_icon == null || _shown.split('\u0003').first != iconSig) {
          _icon?.dispose();
          _icon = layout(
            String.fromCharCode(Icons.error_outline.codePoint),
            TextStyle(
              fontFamily: Icons.error_outline.fontFamily,
              package: Icons.error_outline.fontPackage,
              fontSize: Space.md,
              color: error,
            ),
          );
        }
        // A report repeats its figures (₱0.00, a monthly amount over many
        // months), so each figure is laid out once per style, for every table.
        final look = '${c.dark}|${c.highContrast}|$scaler|$dir';
        if (_Figures.look != look) _Figures.clear(look);
        TextPainter shared(String key, String v, TextStyle? style) =>
            _Figures.of(key, () => layout(v, style));
        final cells = <List<_Cell?>>[];
        final sigs = <String>[];
        for (final r in widget.rows) {
          final sig = [
            shape,
            r.kind.name,
            r.cells.join('\u0001'),
            r.notes.entries.map((e) => '${e.key}=${e.value}').join(','),
          ].join('\u0002');
          sigs.add('${r.id}=$sig');
          final had = _painted[r.id];
          if (had != null && had.$1 == sig) {
            cells.add(had.$2);
            continue;
          }
          if (had != null) _Cell.disposeAll(had.$2);
          final row = [
            for (var i = 0; i < widget.columns.length; i++)
              (i < r.cells.length && r.cells[i] != null) || r.notes[i] != null
                  ? _Cell(
                      i < r.cells.length && r.cells[i] != null
                          ? shared(
                              '${r.kind.name}|${r.cells[i]}',
                              r.cells[i]!,
                              valueStyle(r.kind),
                            )
                          : null,
                      r.notes[i] == null
                          ? null
                          : shared('note|${r.notes[i]}', r.notes[i]!, note),
                    )
                  : null,
          ];
          _painted[r.id] = (sig, row);
          cells.add(row);
        }
        for (final id in [..._painted.keys]) {
          if (!seen.contains(id)) _Cell.disposeAll(_painted.remove(id)!.$2);
        }
        final shownNow = [iconSig, ...sigs].join('\u0003');
        if (shownNow != _shown) {
          _shown = shownNow;
          _version++;
        }
        final heights = [for (final r in widget.rows) height(r)];
        final months = RepaintBoundary(
          child: CustomPaint(
            key: const ValueKey('wide-months'),
            size: Size(
              column * widget.columns.length,
              heights.fold(0.0, (a, b) => a + b),
            ),
            painter: _MonthsPainter(
              version: _version,
              cells: cells,
              heights: heights,
              column: column,
              tints: [for (final col in widget.columns) col.tint],
              rules: [
                for (final r in widget.rows)
                  r.kind == WideRowKind.section || r.kind == WideRowKind.total,
              ],
              tint: c.selection,
              rule: c.divider,
              icon: _icon!,
              spoken: [
                for (final r in widget.rows)
                  [
                    r.label,
                    for (var i = 0; i < widget.columns.length; i++)
                      if (i < r.cells.length && r.cells[i] != null)
                        '${widget.columns[i].label} ${r.cells[i]}'
                            '${r.notes[i] == null ? '' : ', ${r.notes[i]}'}',
                  ].join(', '),
              ],
            ),
          ),
        );
        final headDivider = BoxDecoration(
          border: Border(bottom: BorderSide(color: c.divider)),
        );
        final table = Row(
          key: const ValueKey('wide-table'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: headHeight,
                  decoration: headDivider,
                  child: Row(
                    children: [
                      SizedBox(
                        width: label,
                        child: headCell(widget.whatLabel, '', end: false),
                      ),
                      Container(
                        width: lead,
                        padding: const EdgeInsets.symmetric(
                          horizontal: Space.md,
                        ),
                        child: headCell(widget.leadLabel, ''),
                      ),
                    ],
                  ),
                ),
                for (final b in built) b.$1,
              ],
            ),
            // Only as wide as the months need, so Total follows the last month;
            // it scrolls once they don't fit (16.5 review).
            if (!scrolls)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    height: headHeight,
                    decoration: headDivider,
                    child: Row(
                      children: [
                        for (final col in widget.columns)
                          Container(
                            width: column,
                            color: col.tint ? c.selection : null,
                            padding: const EdgeInsets.symmetric(
                              horizontal: Space.md,
                            ),
                            child: headCell(col.label, col.sub),
                          ),
                      ],
                    ),
                  ),
                  months,
                ],
              )
            else
              Flexible(
                child: Scrollbar(
                  controller: scroll,
                  thumbVisibility: isDesktop(context),
                  child: SingleChildScrollView(
                    controller: scroll,
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.only(bottom: Space.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          height: headHeight,
                          decoration: headDivider,
                          child: Row(
                            children: [
                              for (final col in widget.columns)
                                Container(
                                  width: column,
                                  color: col.tint ? c.selection : null,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: Space.md,
                                  ),
                                  child: headCell(col.label, col.sub),
                                ),
                            ],
                          ),
                        ),
                        months,
                      ],
                    ),
                  ),
                ),
              ),
            Column(
              children: [
                Container(
                  width: trail,
                  height: headHeight,
                  decoration: headDivider,
                  padding: const EdgeInsets.symmetric(horizontal: Space.md),
                  child: headCell(widget.trailLabel, ''),
                ),
                for (final b in built) b.$2,
              ],
            ),
          ],
        );
        if (!whole) return table;
        return Scrollbar(
          controller: scroll,
          thumbVisibility: isDesktop(context),
          child: SingleChildScrollView(
            controller: scroll,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(bottom: Space.md),
            child: table,
          ),
        );
      },
    );
  }
}

/// One month cell: its value and the note under it, from [_Figures].
class _Cell {
  _Cell(this.value, this.note);
  final TextPainter? value, note;

  /// The painters are shared, so a row lets go of them without disposing.
  static void disposeAll(List<_Cell?> cells) {}
}

/// Every figure laid out once per look (theme, text scale, direction) and
/// shared by every wide table. Cleared when the look changes or it grows
/// past [limit]; the painters are left to the collector, since a table may
/// still hold one until its next build.
abstract final class _Figures {
  static const limit = 8000;
  static String look = '';
  static final _all = <String, TextPainter>{};
  static void clear(String now) {
    look = now;
    _all.clear();
  }

  static TextPainter of(String key, TextPainter Function() make) {
    if (_all.length > limit) _all.clear();
    return _all[key] ??= make();
  }
}

/// Paints every month cell: the tinted column, a hairline above section and
/// total rows, and each value at its column's end, centred on its row, with
/// its note (an icon and words in the error tone) under it.
class _MonthsPainter extends CustomPainter {
  _MonthsPainter({
    required this.version,
    required this.cells,
    required this.heights,
    required this.column,
    required this.tints,
    required this.rules,
    required this.tint,
    required this.rule,
    required this.icon,
    required this.spoken,
  });
  final int version;
  final List<List<_Cell?>> cells;
  final List<double> heights;
  final double column;
  final List<bool> tints, rules;
  final Color tint, rule;
  final TextPainter icon;
  final List<String> spoken;

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = tint;
    for (var i = 0; i < tints.length; i++) {
      if (tints[i]) {
        canvas.drawRect(
          Rect.fromLTWH(i * column, 0, column, size.height),
          fill,
        );
      }
    }
    final line = Paint()
      ..color = rule
      ..strokeWidth = 1;
    var y = 0.0;
    for (var r = 0; r < cells.length; r++) {
      final h = heights[r];
      if (rules[r]) {
        canvas.drawLine(Offset(0, y + 0.5), Offset(size.width, y + 0.5), line);
      }
      for (var i = 0; i < cells[r].length; i++) {
        final cell = cells[r][i];
        if (cell == null) continue;
        final end = (i + 1) * column - Space.md;
        final v = cell.value, n = cell.note;
        final noteHeight = n == null ? 0.0 : math.max(n.height, icon.height);
        var top = y + (h - (v?.height ?? 0) - noteHeight) / 2;
        if (v != null) {
          v.paint(canvas, Offset(end - v.width, top));
          top += v.height;
        }
        if (n != null) {
          final left = end - icon.width - Space.xxs - n.width;
          icon.paint(
            canvas,
            Offset(left, top + (noteHeight - icon.height) / 2),
          );
          n.paint(
            canvas,
            Offset(
              left + icon.width + Space.xxs,
              top + (noteHeight - n.height) / 2,
            ),
          );
        }
      }
      y += h;
    }
  }

  @override
  SemanticsBuilderCallback get semanticsBuilder => (size) {
    var y = 0.0;
    return [
      for (var r = 0; r < cells.length; r++)
        () {
          final rect = Rect.fromLTWH(0, y, size.width, heights[r]);
          y += heights[r];
          return CustomPainterSemantics(
            rect: rect,
            properties: SemanticsProperties(
              label: spoken[r],
              textDirection: TextDirection.ltr,
            ),
          );
        }(),
    ];
  };

  @override
  bool shouldRepaint(_MonthsPainter old) =>
      old.version != version ||
      old.column != column ||
      old.tint != tint ||
      old.rule != rule;

  @override
  bool shouldRebuildSemantics(_MonthsPainter old) => old.version != version;
}
