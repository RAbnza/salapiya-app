import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/demo_routes.dart' show openDemoPage;
import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import 'group_formulas.dart';
import 'group_page.dart';
import 'group_plan_accounts.dart';
import 'group_plan_data.dart';
import 'group_plan_money.dart';
import 'group_tool_forms.dart';
import 'shared_data.dart' show SharedSource;
import 'shared_domain.dart';
import 'shared_hub.dart';

/// Opens a plan's monthly report.
void openPlanReport(
  BuildContext context,
  SharedHub hub,
  SharedGroup g,
  GroupPlan plan,
) => openDemoPage<void>(
  context,
  PlanReportPage(hub: hub, group: g, plan: plan.id),
  'shared/plan-report',
  title: 'Monthly report',
);

/// A phone's wide view of the report (16.5 review): the Windows table,
/// zoomed with a pinch and moved with a drag.
void openPlanReportWide(
  BuildContext context,
  SharedHub hub,
  SharedGroup g,
  String plan,
) => openDemoPage<void>(
  context,
  PlanReportPage(hub: hub, group: g, plan: plan, wide: true),
  'shared/plan-report-wide',
  title: 'Monthly report',
);

/// A plan's monthly report (R17, picked 27 November), as the family's sheet
/// has it: spending by how it's paid, Total expense and Total expense less
/// the loan, Money in, each member's part, the Remaining balance each month
/// on its own (in all and per member), then the Running balance with
/// "Keeper covering" under a month below zero. All of it is the plan's
/// schedules; nothing here is a balance.
///
/// Windows: one wide table, the first columns fixed and the months scrolling
/// sideways. A phone: a month at a time, with a switcher and a Whole plan
/// choice for the totals.
class PlanReportPage extends StatefulWidget {
  const PlanReportPage({
    super.key,
    required this.hub,
    required this.group,
    required this.plan,
    this.wide = false,
  });
  final SharedHub hub;
  final SharedGroup group;
  final String plan;

  /// The Windows table on a phone, in a zoomable view.
  final bool wide;
  @override
  State<PlanReportPage> createState() => _PlanReportPageState();
}

class _PlanReportPageState extends State<PlanReportPage> {
  final open = <String>{};

  /// A phone's month, as a column; null is the whole plan.
  int? month;
  bool chose = false;

  // The report is worked out once per change in the group's data, not on
  // every fold or month switch (16.5 review: it lagged on each click).
  (PlanMoney, MonthlyReport, PlanFigures?)? _kept;
  bool _stale = true;

  /// Drawn once the page has finished opening, so the tap answers at once.
  bool _shown = false;
  Animation<double>? _route;

  /// The group's records as last read: the hub builds them on each call,
  /// so a fold or a month switch reuses them until something changes.
  SharedSource? _source;

  /// Windows (16.5 review): every figure, every fold's rows included, is
  /// laid out before the table shows, a slice per frame, with a progress
  /// card meanwhile; then a click only places rows that are ready.
  bool _ready = false, _preparing = false;
  double _progress = 0;
  String _step = '';

  Future<void> _prepare(List<WideRow> rows) async {
    _preparing = true;
    await WideTable.prepare(
      context,
      rows,
      onProgress: (done, step) {
        if (!mounted) return;
        setState(() {
          _progress = done;
          _step = step;
        });
      },
    );
    if (mounted) setState(() => _ready = true);
  }

  void _changed() => _stale = true;

  void _opened(AnimationStatus status) {
    if (status != AnimationStatus.completed || !mounted) return;
    _route?.removeStatusListener(_opened);
    setState(() => _shown = true);
  }

  @override
  void initState() {
    super.initState();
    widget.hub.addListener(_changed);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_shown || _route != null) return;
    final a = ModalRoute.of(context)?.animation;
    if (a == null || a.isCompleted) {
      _shown = true;
    } else {
      _route = a..addStatusListener(_opened);
    }
  }

  @override
  void dispose() {
    widget.hub.removeListener(_changed);
    _route?.removeStatusListener(_opened);
    // Leaving the wide view gives the phone back its own rotation (16.6).
    if (_turned) unawaited(SystemChrome.setPreferredOrientations(const []));
    super.dispose();
  }

  /// The wide view's orientation button (16.6, picked by default while I
  /// was away): portrait or landscape, whichever the phone isn't in now.
  bool _turned = false;
  void _turn(Orientation now) {
    _turned = true;
    unawaited(
      SystemChrome.setPreferredOrientations(
        now == Orientation.portrait
            ? const [
                DeviceOrientation.landscapeLeft,
                DeviceOrientation.landscapeRight,
              ]
            : const [DeviceOrientation.portraitUp],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.hub,
    builder: (context, _) {
      if (_stale || _source == null) _source = widget.hub.source();
      final s = _source!;
      _amount = s.amount;
      _hidden = s.hidden;
      final g = s.group(widget.group.id) ?? widget.group;
      final flows = GroupToolFlows(widget.hub, g);
      final tools = flows.tools;
      final doc = tools.doc(widget.plan);
      if (doc == null) {
        return const GroupPage(
          title: 'Monthly report',
          child: EmptyState(
            title: 'This plan is gone',
            message: 'It was deleted, here or on another device.',
          ),
        );
      }
      final desktop = isDesktop(context) || widget.wide;
      // Until the page has opened, a phone shows its skeleton and Windows
      // its progress card; nothing is worked out yet.
      if (!_shown) {
        return GroupPage(
          title: 'Monthly report',
          caption: doc.fields['name'] ?? '',
          child: desktop
              ? _preparingCard(context, null, 0, '')
              : const LoadingSkeleton.card(label: 'monthly report'),
        );
      }
      if (_stale || _kept == null) {
        final p = GroupPlan(doc, tools.items(doc.id));
        final me = g.participant(s.actor ?? '');
        final whole = s.complete && g.complete;
        final own = ownContributions(
          g,
          p,
          tools.docs('groupPlanOwn'),
          tools.items,
        );
        final f = whole ? planFigures(g, p, tools.things, own: own) : null;
        final m = PlanMoney.of(
          tools: tools,
          group: g,
          plan: p,
          me: me,
          today: s.today,
          figures: f,
        );
        _kept = (m, m.report, f);
        _stale = false;
      }
      final (m, r, f) = _kept!;
      final p = m.plan;
      final now = r.columns.indexOf(m.today);
      if (!chose) month = now >= 0 ? now : 0;
      final caption =
          '${p.name} · ${r.columns.first.label} to ${r.columns.last.label}';
      final Widget body;
      if (f == null) {
        body = const NotAvailable('This shows once your records are complete.');
      } else if (desktop && !_ready && !s.hidden) {
        // Hidden, every figure is the same words: nothing to lay out ahead.
        if (!_preparing) {
          final all = _rows(r, all: true);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && !_preparing) _prepare(all);
          });
        }
        body = _preparingCard(context, r, _progress, _step);
      } else if (desktop) {
        body = _wide(context, m, r, now);
      } else {
        body = _phone(context, m, r, now);
      }
      final orientation = MediaQuery.orientationOf(context);
      return GroupPage(
        title: 'Monthly report',
        caption: caption,
        scroll: !(widget.wide && (_ready || s.hidden) && f != null),
        actions: [
          if (widget.wide)
            AppIconButton(
              key: const ValueKey('report-turn'),
              icon: Icons.screen_rotation_outlined,
              tooltip: orientation == Orientation.portrait
                  ? 'Turn to landscape'
                  : 'Turn to portrait',
              onPressed: () => _turn(orientation),
            ),
        ],
        child: body,
      );
    },
  );

  /// The amount formatter, taken once per draw: the hub's source is built
  /// on each call (in the demo it replays every record), so asking it per
  /// figure took seconds on a big plan (16.5 review).
  String Function(BigInt) _amount = (v) => '$v';
  String _a(BigInt v) => _amount(v);

  /// With amounts hidden (1.0, milestone 5) every figure reads "Amount
  /// hidden", and what a balance would give away is left out: "Keeper
  /// covering" and the months below zero.
  bool _hidden = false;

  void Function() _info(BuildContext context, MonthlyReport r, int i) {
    final s = widget.hub.source();
    return () => showFormulas(
      context,
      title: 'Monthly report',
      hidden: s.hidden,
      lines: reportFormulas(
        s.amount,
        month: r.columns[i].label,
        moneyIn: r.moneyIn.at(i),
        expense: r.totalExpense.at(i),
        before: i == 0 ? BigInt.zero : r.running.at(i - 1),
        running: r.running.at(i),
      ),
    );
  }

  /// Windows' progress card while the report prepares (16.5 review): what
  /// it's doing, a real bar, and the row it's on.
  Widget _preparingCard(
    BuildContext context,
    MonthlyReport? r,
    double progress,
    String step,
  ) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final pct = (progress * 100).floor();
    final rows = r == null
        ? 0
        : r.spending.length +
              r.spending.fold(
                0,
                (n, x) =>
                    n +
                    x.children.length +
                    x.children.fold(0, (m, y) => m + y.children.length),
              ) +
              r.moneyIn.children.length +
              r.parts.length +
              r.remainingEach.length +
              6;
    return OverviewCard(
      key: const ValueKey('plan-report-preparing'),
      title: 'Monthly report',
      child: Semantics(
        liveRegion: true,
        label: 'Preparing the monthly report, $pct percent',
        child: ExcludeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Preparing the monthly report', style: text.titleSmall),
              const SizedBox(height: Space.xs),
              Text(
                r == null
                    ? 'Working out the months\u2026'
                    : '${r.columns.length} months \u00b7 $rows rows, every account\u2019s items too',
                style: text.bodySmall?.copyWith(color: c.secondary),
              ),
              const SizedBox(height: Space.md),
              SlimBar(fraction: progress.clamp(0.0, 1.0)),
              const SizedBox(height: Space.xs),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      step,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodySmall?.copyWith(color: c.secondary),
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  Text('$pct%', style: text.labelMedium),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The report's rows, its folds open as chosen, or all of them [all].
  List<WideRow> _rows(MonthlyReport r, {bool all = false}) {
    List<String?> cells(ReportRow x) => [
      for (final v in x.months) v == null ? null : _a(v),
    ];
    WideRow row(
      ReportRow x, {
      WideRowKind kind = WideRowKind.normal,
      bool fold = false,
      bool lead = true,
      int? depth,
    }) => WideRow(
      id: x.id,
      label: x.label,
      sub: x.sub,
      kind: kind,
      depth: depth,
      lead: lead && x.price != null ? _a(x.price!) : null,
      trail: _a(x.total),
      cells: cells(x),
      expanded: fold && x.children.isNotEmpty ? open.contains(x.id) : null,
      onToggle: fold && x.children.isNotEmpty
          ? () => setState(
              () => open.contains(x.id) ? open.remove(x.id) : open.add(x.id),
            )
          : null,
    );
    WideRow section(String id, String label) => WideRow(
      id: id,
      label: label,
      kind: WideRowKind.section,
      cells: const [],
    );
    List<WideRow> folded(
      ReportRow x, {
      WideRowKind kind = WideRowKind.normal,
      bool lead = true,
    }) => [
      row(x, kind: kind, fold: true, lead: lead),
      if (all || open.contains(x.id))
        for (final ch in x.children) ...[
          // An account's terms fold again to their items (16.7 review).
          row(ch, kind: WideRowKind.child, fold: true, depth: 1),
          if (all || open.contains(ch.id))
            for (final it in ch.children)
              row(it, kind: WideRowKind.child, depth: 2),
        ],
    ];
    final covering = {
      if (!_hidden)
        for (final i in r.covering) i: 'Keeper covering',
    };
    return [
      section('h-spending', 'Spending by how it\u2019s paid'),
      for (final x in r.spending) ...folded(x),
      row(r.totalExpense, kind: WideRowKind.total),
      if (r.lessLoan != null) row(r.lessLoan!, kind: WideRowKind.total),
      // One Money in row, folding to what it's made of; a price only means
      // something for spending (16.5 review).
      ...folded(r.moneyIn, kind: WideRowKind.total, lead: false),
      section('h-parts', 'Each member\u2019s part'),
      for (final x in r.parts) row(x, lead: false),
      section('h-remaining', 'Remaining balance, each month on its own'),
      row(r.remaining, kind: WideRowKind.total, lead: false),
      for (final x in r.remainingEach)
        row(x, kind: WideRowKind.child, lead: false),
      WideRow(
        id: r.running.id,
        label: r.running.label,
        sub: 'each month added to the last',
        kind: WideRowKind.quiet,
        cells: cells(r.running),
        trail: _a(r.running.total),
        notes: covering,
      ),
    ];
  }

  Widget _wide(BuildContext context, PlanMoney m, MonthlyReport r, int now) {
    final rows = _rows(r);
    final every = _rows(r, all: true);
    if (widget.wide) {
      // The whole table at its own size; a pinch zooms, a drag moves it,
      // and a fold still opens with a tap.
      final c = CraftTheme.of(context);
      return DecoratedBox(
        decoration: BoxDecoration(
          color: c.surface,
          border: Border.all(color: c.divider),
          borderRadius: BorderRadius.circular(Radii.card),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(Radii.card),
          child: InteractiveViewer(
            key: const ValueKey('plan-report-zoom'),
            constrained: false,
            minScale: 0.3,
            maxScale: 2.5,
            boundaryMargin: const EdgeInsets.all(Space.xxl),
            child: Padding(
              padding: const EdgeInsets.all(Space.md),
              child: WideTable(
                key: const ValueKey('plan-report-table'),
                scroll: false,
                columns: [
                  for (final (i, col) in r.columns.indexed)
                    WideColumn(
                      col.label,
                      sub: monthNumber(col, r.start),
                      tint: i == now,
                    ),
                ],
                rows: rows,
                measure: [
                  for (final x in every)
                    if (!rows.any((y) => y.id == x.id)) x,
                ],
              ),
            ),
          ),
        ),
      );
    }
    // The Plan tour's step (1.0, milestone 4).
    return TourTarget(
      id: 'plan-report',
      child: OverviewCard(
        key: const ValueKey('plan-report'),
        title: 'Monthly report',
        info: _info(context, r, now >= 0 ? now : r.columns.length - 1),
        caption: _hidden
            ? null
            : r.covering.isEmpty
            ? 'Everything is paid for as planned'
            : 'The keeper covers ${r.covering.length} ${r.covering.length == 1 ? 'month' : 'months'} below zero',
        child: WideTable(
          key: const ValueKey('plan-report-table'),
          columns: [
            for (final (i, c) in r.columns.indexed)
              WideColumn(c.label, sub: monthNumber(c, r.start), tint: i == now),
          ],
          rows: rows,
          // Every fold's rows, so opening one doesn't move the columns.
          measure: [
            for (final x in every)
              if (!rows.any((y) => y.id == x.id)) x,
          ],
          scrollTo: now >= 0 ? now : null,
        ),
      ),
    );
  }

  Widget _phone(BuildContext context, PlanMoney m, MonthlyReport r, int now) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final i = month;
    BigInt at(ReportRow x) => i == null ? x.total : x.at(i);
    void go(int? next) => setState(() {
      chose = true;
      month = next;
    });
    final label = i == null
        ? 'Whole plan'
        : '${r.columns[i].label} · ${monthNumber(r.columns[i], r.start)}';
    final switcher = Row(
      children: [
        AppIconButton(
          key: const ValueKey('report-month-back'),
          icon: Icons.chevron_left,
          tooltip: 'Previous month',
          onPressed: i == null || i == 0 ? null : () => go(i - 1),
        ),
        Expanded(
          child: Text(
            label,
            key: const ValueKey('report-month'),
            style: text.labelLarge,
            textAlign: TextAlign.center,
          ),
        ),
        AppIconButton(
          key: const ValueKey('report-month-next'),
          icon: Icons.chevron_right,
          tooltip: 'Next month',
          onPressed: i == null || i >= r.columns.length - 1
              ? null
              : () => go(i + 1),
        ),
        if (now >= 0 && i != now)
          AppIconButton(
            key: const ValueKey('report-month-now'),
            icon: Icons.today_outlined,
            tooltip: 'Go to the current month',
            onPressed: () => go(now),
          ),
        AppIconButton(
          key: const ValueKey('report-whole'),
          icon: i == null ? Icons.calendar_view_month : Icons.functions,
          tooltip: i == null ? 'One month at a time' : 'Whole plan',
          onPressed: () => go(i == null ? (now >= 0 ? now : 0) : null),
        ),
      ],
    );

    Widget line(ReportRow x, {VoidCallback? onTap, String? status}) =>
        AdaptiveRow(
          key: ValueKey('report-${x.id}'),
          title: x.label,
          amountUp: true,
          subtitle: x.sub.isEmpty ? null : x.sub,
          status: status,
          statusColor: status == null ? null : c.tone(NoticeTone.error).$1,
          trailing: MoneyAmount(_a(at(x))),
          onTap: onTap,
        );
    Future<void> items(ReportRow x) => showAdaptiveModal<void>(
      context,
      title: x.label,
      purpose: ModalPurpose.choice,
      body: ListGroup(
        children: [
          for (final ch in x.children)
            if (at(ch) != BigInt.zero || ch.months.every((v) => v == null)) ...[
              AdaptiveRow(
                key: ValueKey('report-${ch.id}'),
                title: ch.label,
                amountUp: true,
                trailing: MoneyAmount(_a(at(ch))),
              ),
              // A term's items that month, under it (16.7 review).
              for (final it in ch.children)
                if (at(it) != BigInt.zero)
                  AdaptiveRow(
                    title: '  ${it.label}',
                    amountUp: true,
                    trailing: MoneyAmount(_a(at(it))),
                  ),
            ],
        ],
      ),
      primary: null,
      secondary: const ModalAction.cancel(label: 'Close'),
    );
    final covering = !_hidden && i != null && r.running.at(i).isNegative;
    // The Plan tour's steps (1.0, milestone 4): the switcher, Wide view and
    // each part.
    Widget part(
      String id,
      String title,
      List<Widget> rows, {
      VoidCallback? info,
    }) => TourTarget(
      id: id,
      child: OverviewCard(
        title: title,
        info: info,
        child: ListGroup(children: rows),
      ),
    );
    // A swipe changes the month (16.5 review), as Due and overdue's does:
    // by how far, not only how fast, the month sliding, stopping at the ends.
    final cards = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        part('report-spending', 'Spending by how it’s paid', [
          for (final x in r.spending)
            line(x, onTap: x.children.isEmpty ? null : () => items(x)),
          line(r.totalExpense),
          if (r.lessLoan != null) line(r.lessLoan!),
        ]),
        SizedBox(height: Space.cardGapOf(context)),
        part('report-money-in', 'Money in', [
          line(r.moneyIn, onTap: () => items(r.moneyIn)),
          for (final x in r.parts) line(x),
        ]),
        SizedBox(height: Space.cardGapOf(context)),
        part('report-remaining', 'Remaining balance', [
          line(r.remaining),
          for (final x in r.remainingEach) line(x),
          if (i != null)
            line(r.running, status: covering ? 'Keeper covering' : null),
        ], info: i == null ? null : _info(context, r, i)),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TourTarget(id: 'report-switcher', child: switcher),
        const SizedBox(height: Space.sm),
        // The Windows table, zoomed and moved by hand (16.5 review).
        TourTarget(
          id: 'report-wide',
          child: AppButton.secondary(
            'Wide view',
            key: const ValueKey('report-wide'),
            icon: Icons.open_in_full,
            expand: true,
            onPressed: () => openPlanReportWide(
              context,
              widget.hub,
              widget.group,
              widget.plan,
            ),
          ),
        ),
        SizedBox(height: Space.cardGapOf(context)),
        if (i == null)
          cards
        else
          SwipeChoices<int>(
            key: const ValueKey('report-month-swipe'),
            choices: [for (var x = 0; x < r.columns.length; x++) x],
            selected: i,
            onSelected: go,
            child: cards,
          ),
      ],
    );
  }
}
