import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../theme.dart';
import 'dashboard.dart';
import 'money.dart';
import 'motion_transitions.dart' show ProgressTween, Reveal, shownNow;
import 'rows.dart';
import 'swipe_tabs.dart';

/// Charts on fl_chart, moved from the Overview. They grow in once when
/// first shown and then move when their data changes (0.9, §10: the chart
/// pattern), take every color from the theme, show no abbreviated money on
/// an axis, and give screen readers a summary; exact values sit beside
/// them.

/// Chart plot heights, from the spacing scale: cards and the wide hero chart.
const overviewChartHeight = Space.xxxl * 3, heroChartHeight = Space.xxxl * 4;

/// Sparkline heights: beside a tile's value, or under it when narrow.
const sparkHeight = Space.xxl + Space.sm, sparkWidth = Space.xxxl * 2;

double _value(BigInt minor) => minor.toDouble() / 100;

/// Charts (0.9, §10): which charts have grown in this run of the app, by
/// their motion id, so a revisit, a rebuilt section or a page closing over
/// it never grows one again. A new launch can grow each once more.
abstract final class ChartGrowth {
  static final _seen = <String>{};
  static bool seen(String id) => _seen.contains(id);

  @visibleForTesting
  static void reset() => _seen.clear();
}

/// What a chart draws this frame: its real data once [grown] (before that,
/// every value sits on the baseline), and the timing fl_chart moves to it.
typedef ChartFrame = ({bool grown, Duration duration, Curve curve});

/// The chart pattern: grows in over [Motion.long] on [Motion.enter] the
/// first time at least half of it is on screen in the tab showing, then
/// moves on [Motion.move] when its data changes. A change of [shape] (how
/// many bars or points) swaps, since fl_chart moves points by index.
/// Instant with reduced motion. [grow] off: no growing in (a sparkline).
class ChartMotion extends StatefulWidget {
  const ChartMotion({
    super.key,
    required this.id,
    required this.shape,
    required this.builder,
    this.grow = true,
  });
  final String id;
  final Object shape;
  final bool grow;
  final Widget Function(BuildContext context, ChartFrame frame) builder;

  @override
  State<ChartMotion> createState() => _ChartMotionState();
}

class _ChartMotionState extends State<ChartMotion> {
  late bool grown = !widget.grow || ChartGrowth.seen(widget.id);
  Duration duration = Duration.zero;
  Curve curve = Motion.move;
  ScrollPosition? watched;
  bool checking = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Depends on its tab showing, so it checks again when the tab opens.
    final shown = shownNow(context);
    if (Motion.reduced(context)) {
      duration = Duration.zero;
      if (!grown) {
        grown = true;
        ChartGrowth._seen.add(widget.id);
      }
    } else if (!grown && shown) {
      _schedule();
    }
  }

  @override
  void didUpdateWidget(ChartMotion old) {
    super.didUpdateWidget(old);
    if (!grown) return;
    duration = Motion.reduced(context) || old.shape != widget.shape
        ? Duration.zero
        : Motion.long;
    curve = Motion.move;
  }

  void _schedule() {
    if (checking) return;
    checking = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      checking = false;
      _check();
    });
  }

  void _check() {
    if (!mounted || grown || !shownNow(context)) return;
    if (!_halfOnScreen()) return _watch();
    _unwatch();
    ChartGrowth._seen.add(widget.id);
    setState(() {
      grown = true;
      duration = Motion.long;
      curve = Motion.enter;
    });
  }

  /// Listens to its scroll view until it's on screen.
  void _watch() {
    final position = Scrollable.maybeOf(context)?.position;
    if (position == watched) return;
    _unwatch();
    watched = position?..addListener(_schedule);
  }

  void _unwatch() {
    watched?.removeListener(_schedule);
    watched = null;
  }

  bool _halfOnScreen() {
    final box = context.findRenderObject();
    final view = Scrollable.maybeOf(context)?.context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || box.size.height == 0) return true;
    if (view is! RenderBox || !view.hasSize) return true;
    final top = box.localToGlobal(Offset.zero, ancestor: view).dy;
    final bottom = top + box.size.height;
    final seen = math.min(bottom, view.size.height) - math.max(top, 0.0);
    return seen >= box.size.height / 2;
  }

  @override
  void dispose() {
    _unwatch();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, (grown: grown, duration: duration, curve: curve));
}

/// The soft fill under a line: its color fading to nothing.
BarAreaData _area(Color color) => BarAreaData(
  show: true,
  gradient: LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [color.withValues(alpha: .24), color.withValues(alpha: 0)],
  ),
);

/// A decorative trend line with no axes or touch. The values it draws are
/// in its tile's text, so screen readers skip it.
class Sparkline extends StatelessWidget {
  const Sparkline({super.key, required this.values, this.color});
  final List<BigInt> values;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final line = color ?? CraftTheme.of(context).chartSeries.first;
    final ys = values.map(_value).toList();
    if (ys.length < 2) return const SizedBox.shrink();
    var low = ys.reduce((a, b) => a < b ? a : b);
    var high = ys.reduce((a, b) => a > b ? a : b);
    if (low == high) {
      low -= 1;
      high += 1;
    }
    return ExcludeSemantics(
      // Moves when its values change; it doesn't grow in (0.9, §10).
      child: ChartMotion(
        id: 'sparkline',
        grow: false,
        shape: ys.length,
        builder: (context, frame) => LineChart(
          duration: frame.duration,
          curve: frame.curve,
          LineChartData(
            minY: low,
            maxY: high + (high - low) * .1,
            minX: 0,
            maxX: (ys.length - 1).toDouble(),
            titlesData: const FlTitlesData(show: false),
            gridData: const FlGridData(show: false),
            borderData: FlBorderData(show: false),
            lineTouchData: const LineTouchData(enabled: false),
            lineBarsData: [
              LineChartBarData(
                spots: [
                  for (final (i, y) in ys.indexed) FlSpot(i.toDouble(), y),
                ],
                isCurved: true,
                preventCurveOverShooting: true,
                color: line,
                barWidth: Space.xxs * .75,
                dotData: const FlDotData(show: false),
                belowBarData: _area(line),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The x-axis labels. They never leave the plot or overlap: the edge ones
/// stay inside it, and when the labels don't all fit the width (a narrow
/// card, large text) every other one, or fewer, shows, counted back from
/// the last, so the latest point keeps its label (§1: nothing cut at 200%).
FlTitlesData _titles(
  BuildContext context,
  String? Function(int) label,
  int length,
) {
  final c = CraftTheme.of(context);
  final style = Theme.of(context).textTheme.bodySmall
      ?.copyWith(color: c.secondary);
  final labeled = [
    for (var i = 0; i < length; i++)
      if (label(i) != null) i,
  ];
  final widths = <int, double>{};
  var tallest = 0.0;
  for (final i in labeled) {
    final painter = TextPainter(
      text: TextSpan(text: label(i), style: style),
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: Directionality.of(context),
      maxLines: 1,
    )..layout();
    widths[i] = painter.width;
    tallest = math.max(tallest, painter.height);
    painter.dispose();
  }
  final widest = widths.values.fold<double>(0, math.max);
  return FlTitlesData(
    topTitles: const AxisTitles(),
    leftTitles: const AxisTitles(),
    rightTitles: const AxisTitles(),
    bottomTitles: AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        interval: 1,
        // Tall enough for the labels at any text size.
        reservedSize: math.max(Space.xl, tallest + Space.xs),
        getTitlesWidget: (value, meta) {
          final at = labeled.indexOf(value.toInt());
          if (value != value.roundToDouble() || at < 0) {
            return const SizedBox.shrink();
          }
          var step = 1;
          while (step < labeled.length &&
              (labeled.length / step).ceil() * (widest + Space.sm) >
                  meta.parentAxisSize) {
            step++;
          }
          if ((labeled.length - 1 - at) % step != 0) {
            return const SizedBox.shrink();
          }
          // fl_chart measures a label once, so a new width (another text
          // size) gets a new widget and is measured again.
          return SideTitleWidget(
            key: ValueKey((at, widths[labeled[at]])),
            meta: meta,
            space: Space.xs,
            fitInside: SideTitleFitInsideData.fromTitleMeta(
              meta,
              distanceFromEdge: 0,
            ),
            child: Text(label(value.toInt())!, style: style),
          );
        },
      ),
    ),
  );
}

FlGridData _grid(BuildContext context) => FlGridData(
  drawVerticalLine: false,
  getDrawingHorizontalLine: (_) =>
      FlLine(color: CraftTheme.of(context).divider, strokeWidth: 1),
);

TextStyle? _tooltipStyle(BuildContext context) =>
    Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: CraftTheme.of(context).text);

/// One bar per value, e.g. one per day. [label] names the bars that get an
/// axis label; [tooltip] gives the exact text shown on hover or tap. A
/// [target] draws a dashed line across at that value (Meals' daily target),
/// which [semanticsLabel] should also say.
class OverviewBarChart extends StatelessWidget {
  const OverviewBarChart({
    super.key,
    required this.values,
    required this.label,
    required this.tooltip,
    required this.semanticsLabel,
    this.height = overviewChartHeight,
    this.target,
    this.motionId,
  });
  final List<BigInt> values;
  final String? Function(int index) label;
  final String Function(int index) tooltip;
  final String semanticsLabel;
  final double height;
  final BigInt? target;

  /// Names the chart for growing once (0.9, §10); defaults to the first
  /// part of [semanticsLabel], before its colon.
  final String? motionId;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final ys = values.map(_value).toList();
    final low = ys.fold<double>(0, (a, b) => b < a ? b : a);
    final line = target == null ? null : _value(target!);
    final high = ys.fold<double>(line ?? 0, (a, b) => b > a ? b : a);
    return Semantics(
      label: semanticsLabel,
      excludeSemantics: true,
      // Dragging across the bars moves the tooltip; it never changes tab.
      child: NoTabSwipe(
        child: SizedBox(
          height: height,
          child: LayoutBuilder(
            builder: (context, box) {
              final slot = box.maxWidth / (values.isEmpty ? 1 : values.length);
              return ChartMotion(
                id: motionId ?? semanticsLabel.split(':').first,
                shape: values.length,
                builder: (context, frame) => BarChart(
                  duration: frame.duration,
                  curve: frame.curve,
                  BarChartData(
                    minY: low,
                    // Room above the target line, so it never sits on the edge.
                    // While the bars sit on the baseline, the top stays where
                    // the real bars put it, so the axis doesn't move.
                    maxY: line == null || high <= 0
                        ? (frame.grown || high <= 0 ? null : high)
                        : high * 1.1,
                    extraLinesData: line == null
                        ? null
                        : ExtraLinesData(
                            horizontalLines: [
                              HorizontalLine(
                                y: line,
                                color: c.secondary,
                                strokeWidth: 1,
                                dashArray: [Space.xs.toInt(), Space.xs.toInt()],
                              ),
                            ],
                          ),
                    alignment: BarChartAlignment.spaceAround,
                    gridData: _grid(context),
                    borderData: FlBorderData(show: false),
                    titlesData: _titles(context, label, values.length),
                    barTouchData: BarTouchData(
                      touchTooltipData: BarTouchTooltipData(
                        getTooltipColor: (_) => c.raised,
                        tooltipBorder: BorderSide(color: c.divider),
                        tooltipBorderRadius: BorderRadius.circular(
                          Radii.controlOf(context),
                        ),
                        fitInsideHorizontally: true,
                        fitInsideVertically: true,
                        getTooltipItem: (group, _, _, _) => BarTooltipItem(
                          tooltip(group.x),
                          _tooltipStyle(context) ?? const TextStyle(),
                        ),
                      ),
                    ),
                    barGroups: [
                      for (final (i, y) in ys.indexed)
                        BarChartGroupData(
                          x: i,
                          barRods: [
                            BarChartRodData(
                              toY: frame.grown ? y : 0,
                              width: slot * 0.6,
                              color: c.chartSeries.first,
                              borderRadius: BorderRadius.vertical(
                                top: Radius.circular(Space.xs),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// A line series: its values, its color, whether it is dashed (so the
/// series differ by more than color) and whether it has a soft fill below.
typedef OverviewLine = ({
  List<BigInt> values,
  Color color,
  bool dashed,
  bool fill,
});

class OverviewLineChart extends StatelessWidget {
  const OverviewLineChart({
    super.key,
    required this.lines,
    required this.label,
    required this.tooltip,
    required this.semanticsLabel,
    this.height = overviewChartHeight,
    this.motionId,
  });
  final List<OverviewLine> lines;
  final String? Function(int index) label;
  final String Function(int line, int index) tooltip;
  final String semanticsLabel;
  final double height;

  /// See `OverviewBarChart.motionId`.
  final String? motionId;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final all = [for (final l in lines) ...l.values.map(_value)];
    final low = all.fold<double>(0, (a, b) => b < a ? b : a);
    final length = lines.fold(
      0,
      (n, l) => l.values.length > n ? l.values.length : n,
    );
    return Semantics(
      label: semanticsLabel,
      excludeSemantics: true,
      // Dragging along the line moves the tooltip; it never changes tab.
      child: NoTabSwipe(
        child: SizedBox(
          height: height,
          child: ChartMotion(
            id: motionId ?? semanticsLabel.split(':').first,
            shape: [for (final l in lines) l.values.length].join(','),
            builder: (context, frame) => LineChart(
              duration: frame.duration,
              curve: frame.curve,
              LineChartData(
                minY: low,
                // While the lines sit on the baseline, the top stays where the
                // real lines put it.
                maxY: frame.grown || all.isEmpty ? null : all.reduce(math.max),
                minX: 0,
                maxX: length < 2 ? 1 : (length - 1).toDouble(),
                gridData: _grid(context),
                borderData: FlBorderData(show: false),
                titlesData: _titles(context, label, length),
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => c.raised,
                    tooltipBorder: BorderSide(color: c.divider),
                    tooltipBorderRadius: BorderRadius.circular(
                      Radii.controlOf(context),
                    ),
                    fitInsideHorizontally: true,
                    fitInsideVertically: true,
                    getTooltipItems: (spots) => [
                      for (final s in spots)
                        LineTooltipItem(
                          tooltip(s.barIndex, s.x.toInt()),
                          _tooltipStyle(context) ?? const TextStyle(),
                        ),
                    ],
                  ),
                ),
                lineBarsData: [
                  for (final line in lines)
                    LineChartBarData(
                      spots: [
                        for (final (i, v) in line.values.indexed)
                          FlSpot(i.toDouble(), frame.grown ? _value(v) : low),
                      ],
                      color: line.color,
                      barWidth: Space.xxs,
                      dashArray: line.dashed
                          ? [Space.sm.toInt(), Space.xs.toInt()]
                          : null,
                      isCurved: true,
                      preventCurveOverShooting: true,
                      dotData: FlDotData(show: line.values.length <= 12),
                      belowBarData: line.fill ? _area(line.color) : null,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A legend entry: a short line sample (solid or dashed) and its label.
class ChartLegend extends StatelessWidget {
  const ChartLegend({super.key, required this.entries});
  final List<({String label, Color color, bool dashed})> entries;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final style = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: c.secondary);
    return Wrap(
      spacing: Space.lg,
      runSpacing: Space.xs,
      children: [
        for (final e in entries)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(
                child: SizedBox(
                  width: Space.lg,
                  child: Row(
                    children: [
                      for (var i = 0; i < (e.dashed ? 2 : 1); i++) ...[
                        if (i > 0) const SizedBox(width: Space.xxs),
                        Expanded(
                          child: Container(height: Space.xxs, color: e.color),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(width: Space.xs),
              Flexible(child: Text(e.label, style: style)),
            ],
          ),
      ],
    );
  }
}

/// A quiet "Show values" disclosure under a chart: the exact amounts the
/// chart draws, as rows.
class ChartValues extends StatefulWidget {
  const ChartValues({super.key, required this.rows});
  final List<(String, String)> rows;
  @override
  State<ChartValues> createState() => _ChartValuesState();
}

class _ChartValuesState extends State<ChartValues> {
  bool open = false;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: CardLink(
          open ? 'Hide values' : 'Show values',
          icon: open ? Icons.expand_less : Icons.expand_more,
          onPressed: () => setState(() => open = !open),
        ),
      ),
      // Disclosure (0.9, §10).
      Reveal(
        open: open,
        child: ListGroup(
          children: [
            for (final (label, value) in widget.rows)
              AdaptiveRow(title: label, trailing: MoneyAmount(value)),
          ],
        ),
      ),
    ],
  );
}

/// Spending shares as a donut, with [center] in the hole. Colors follow the
/// chart series; the legend beside it carries the names and values.
/// Hovering or tapping a section selects it ([onSelected]); it grows
/// outward. Leaving the chart, or tapping its hole, clears the selection.
class OverviewDonut extends StatelessWidget {
  const OverviewDonut({
    super.key,
    required this.values,
    required this.colors,
    required this.center,
    required this.semanticsLabel,
    this.selected,
    this.onSelected,
    this.size = Space.xxxl * 3 + Space.lg,
  });
  final List<BigInt> values;
  final List<Color> colors;
  final Widget center;
  final String semanticsLabel;
  final int? selected;
  final ValueChanged<int?>? onSelected;
  final double size;

  /// The section index under the pointer, or null.
  static int? _hit(PieTouchResponse? response) {
    final index = response?.touchedSection?.touchedSectionIndex ?? -1;
    return index >= 0 ? index : null;
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: semanticsLabel,
    excludeSemantics: true,
    child: SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Grows in once (0.9, §10): the ring fades in and scales up from
          // 96%; the label in the hole shows at once. Its sections don't
          // move (a hover's grow stays instant).
          ChartMotion(
            id: semanticsLabel.split(':').first,
            shape: values.length,
            builder: (context, frame) => TweenAnimationBuilder<double>(
              tween: Tween(end: frame.grown ? 1 : 0),
              duration: Motion.of(context, Motion.long),
              curve: Motion.enter,
              child: PieChart(
                duration: Duration.zero,
                PieChartData(
                  startDegreeOffset: -90,
                  sectionsSpace: Space.xxs,
                  // Room for a selected section to grow by 4.
                  centerSpaceRadius: size / 2 - Space.lg - Space.xs - Space.xxs,
                  pieTouchData: PieTouchData(
                    enabled: onSelected != null,
                    mouseCursorResolver: (_, response) => _hit(response) == null
                        ? MouseCursor.defer
                        : SystemMouseCursors.click,
                    touchCallback: (event, response) {
                      final hit = _hit(response);
                      final next = switch (event) {
                        FlPointerHoverEvent() || FlTapUpEvent() => hit,
                        FlPointerExitEvent() => null,
                        _ => selected,
                      };
                      if (next != selected) onSelected?.call(next);
                    },
                  ),
                  sections: [
                    for (final (i, v) in values.indexed)
                      PieChartSectionData(
                        value: _value(v),
                        color: colors[i % colors.length],
                        radius: i == selected ? Space.lg + Space.xs : Space.lg,
                        showTitle: false,
                      ),
                  ],
                ),
              ),
              // The same widgets at rest and growing, so the chart isn't
              // built again when it lands.
              builder: (context, t, child) => Opacity(
                opacity: t,
                child: Transform.scale(
                  scale: Motion.enterScale + (1 - Motion.enterScale) * t,
                  child: child,
                ),
              ),
            ),
          ),
          // Taps in the hole reach the chart, which clears the selection.
          IgnorePointer(
            child: Padding(
              padding: const EdgeInsets.all(Space.xl + Space.xs),
              child: FittedBox(fit: BoxFit.scaleDown, child: center),
            ),
          ),
        ],
      ),
    ),
  );
}

/// A half-circle gauge: [fraction] of the arc filled (clamped to the arc),
/// with [child] under its middle. [over] paints the arc in the warning tone.
class BudgetGauge extends StatelessWidget {
  const BudgetGauge({
    super.key,
    required this.fraction,
    required this.over,
    required this.child,
    this.width = Space.xxxl * 4,
  });
  final double fraction;
  final bool over;
  final Widget child;
  final double width;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    return SizedBox(
      width: width,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          ExcludeSemantics(
            // Progress change (0.9, §10): the arc moves to its new value.
            child: ProgressTween(
              value: fraction.clamp(0, 1).toDouble(),
              builder: (context, value) => CustomPaint(
                size: Size(width, width / 2 + Space.sm),
                painter: _GaugePainter(
                  fraction: value,
                  track: c.subtle,
                  fill: over ? c.tone(NoticeTone.warning).$1 : c.primary,
                  stroke: Space.md,
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter({
    required this.fraction,
    required this.track,
    required this.fill,
    required this.stroke,
  });
  final double fraction, stroke;
  final Color track, fill;
  @override
  void paint(Canvas canvas, Size size) {
    final radius = size.width / 2 - stroke / 2;
    final rect = Rect.fromCircle(
      center: Offset(size.width / 2, size.width / 2),
      radius: radius,
    );
    Paint paint(Color color) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, math.pi, math.pi, false, paint(track));
    if (fraction > 0) {
      canvas.drawArc(rect, math.pi, math.pi * fraction, false, paint(fill));
    }
  }

  @override
  bool shouldRepaint(_GaugePainter old) =>
      old.fraction != fraction || old.track != track || old.fill != fill;
}
