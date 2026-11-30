import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/demo_routes.dart' show openDemoPage;
import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../shared/group_plan_money.dart' show PlanMonth;
import 'credit_data.dart';
import 'money_data.dart';

/// Opens the monthly report of Credit & Installments (16.7, R20).
void openCreditReport(
  BuildContext context, {
  required Listenable listenable,
  required MoneySource Function(BuildContext context) source,
  bool wide = false,
}) => openDemoPage<void>(
  context,
  CreditReportPage(listenable: listenable, source: source, wide: wide),
  wide ? 'money/credit-report-wide' : 'money/credit-report',
  title: 'Monthly report',
);

/// What I pay each month (picked 29 November, like a plan's report): cards,
/// then pay-later accounts, each folding to a row per term and each term to
/// its items, then Debts' scheduled payments; a column per month from the
/// oldest month with something left to the last payment; Total each month,
/// Paid so far and Left to pay. A card month with a statement counts the
/// statement, its installments under it and not added again. It adds what's
/// due and posts nothing.
///
/// Windows: one wide table, What and Owed now fixed, Total at the end. A
/// phone: a month at a time with a switcher, an account opening its terms,
/// and Wide view for the table.
class CreditReportPage extends StatefulWidget {
  const CreditReportPage({
    super.key,
    required this.listenable,
    required this.source,
    this.wide = false,
  });
  final Listenable listenable;
  final MoneySource Function(BuildContext context) source;

  /// The Windows table on a phone, in a zoomable view.
  final bool wide;
  @override
  State<CreditReportPage> createState() => _CreditReportPageState();
}

class _CreditReportPageState extends State<CreditReportPage> {
  final open = <String>{};

  /// A phone's month, as a column.
  int? month;
  bool chose = false;
  bool _ready = false, _preparing = false;
  double _progress = 0;
  String _step = '';

  // Worked out once per change in the records, not on every fold.
  CreditReport? _kept;
  Object? _keptFor;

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
  void dispose() {
    if (_turned) unawaited(SystemChrome.setPreferredOrientations(const []));
    super.dispose();
  }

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

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.listenable,
    builder: (context, _) {
      final source = widget.source(context);
      final s = source.snapshot;
      if (_kept == null || !identical(_keptFor, s)) {
        _kept = creditReport(s, source.today);
        _keptFor = s;
      }
      final r = _kept!;
      final now = r.columns.indexOf(PlanMonth.parse(source.today)!);
      if (!chose) month = now >= 0 ? now : 0;
      final desktop = isDesktop(context) || widget.wide;
      final Widget body;
      if (source.hidden) {
        body = const SurfaceCard(
          child: EmptyState(
            icon: Icons.visibility_off_outlined,
            title: 'Amounts hidden',
            message: 'Show amounts to see the monthly report.',
          ),
        );
      } else if (!source.complete) {
        body = const SurfaceCard(
          child: NotAvailable('This shows once your records are complete.'),
        );
      } else if (r.empty) {
        body = const SurfaceCard(
          key: ValueKey('credit-report-empty'),
          child: EmptyState(
            icon: Icons.table_chart_outlined,
            title: 'Nothing to pay over months yet',
            message: 'Purchases over months, statements and debts with a schedule show here, a column per month.',
          ),
        );
      } else if (desktop && !_ready) {
        if (!_preparing) {
          final all = _rows(r, source.amount, all: true);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && !_preparing) _prepare(all);
          });
        }
        body = _preparingCard(context, r);
      } else if (desktop) {
        body = _wide(context, r, source, now);
      } else {
        body = _phone(context, r, source, now);
      }
      final orientation = MediaQuery.orientationOf(context);
      return SectionPage(
        title: 'Monthly report',
        caption: r.columns.isEmpty
            ? 'Credit & Installments'
            : 'Credit & Installments · ${r.columns.first.label} to ${r.columns.last.label}',
        scroll: !(widget.wide && _ready && source.complete && !source.hidden),
        actions: [
          if (widget.wide)
            AppIconButton(
              key: const ValueKey('credit-report-turn'),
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

  Widget _preparingCard(BuildContext context, CreditReport r) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final pct = (_progress * 100).floor();
    return OverviewCard(
      key: const ValueKey('credit-report-preparing'),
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
                '${r.columns.length} months, every account’s terms and items too',
                style: text.bodySmall?.copyWith(color: c.secondary),
              ),
              const SizedBox(height: Space.md),
              SlimBar(fraction: _progress.clamp(0.0, 1.0)),
              const SizedBox(height: Space.xs),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _step,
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

  void _toggle(String id) =>
      setState(() => open.contains(id) ? open.remove(id) : open.add(id));

  /// The report's rows, its folds open as chosen, or all of them [all].
  List<WideRow> _rows(
    CreditReport r,
    String Function(BigInt) a, {
    bool all = false,
  }) {
    WideRow row(
      CreditReportRow x, {
      WideRowKind kind = WideRowKind.normal,
      int? depth,
    }) => WideRow(
      id: x.id,
      label: x.label,
      sub: x.sub,
      kind: kind,
      depth: depth,
      lead: x.owed == null ? null : a(x.owed!),
      trail: a(x.total),
      cells: [for (final v in x.months) v == null ? null : a(v)],
      expanded: x.children.isEmpty ? null : all || open.contains(x.id),
      onToggle: x.children.isEmpty ? null : () => _toggle(x.id),
    );
    WideRow section(String id, String label) => WideRow(
      id: id,
      label: label,
      kind: WideRowKind.section,
      cells: const [],
    );
    List<WideRow> account(CreditReportRow x) => [
      row(x),
      if (all || open.contains(x.id))
        for (final t in x.children) ...[
          row(t, kind: WideRowKind.child, depth: 1),
          if (all || open.contains(t.id))
            for (final i in t.children)
              row(i, kind: WideRowKind.child, depth: 2),
        ],
    ];
    return [
      if (r.cards.isNotEmpty) ...[
        section('h-cards', 'Credit cards'),
        for (final x in r.cards) ...account(x),
      ],
      if (r.later.isNotEmpty) ...[
        section('h-later', 'Pay later'),
        for (final x in r.later) ...account(x),
      ],
      if (r.debts.isNotEmpty) ...[
        section('h-debts', 'Debts'),
        for (final x in r.debts) row(x),
      ],
      row(r.total, kind: WideRowKind.total),
      row(r.paid, kind: WideRowKind.quiet),
      row(r.left, kind: WideRowKind.total),
    ];
  }

  Widget _wide(BuildContext context, CreditReport r, MoneySource s, int now) {
    final rows = _rows(r, s.amount);
    final every = _rows(r, s.amount, all: true);
    final measure = [
      for (final x in every)
        if (!rows.any((y) => y.id == x.id)) x,
    ];
    final columns = [
      for (final (i, col) in r.columns.indexed)
        WideColumn(
          col.label,
          sub: i == now ? 'This month' : '',
          tint: i == now,
        ),
    ];
    final note = r.unscheduled == 0
        ? null
        : Padding(
            padding: const EdgeInsets.only(top: Space.sm),
            child: Text(
              r.unscheduled == 1
                  ? '1 debt has no schedule, so it has no months here.'
                  : '${r.unscheduled} debts have no schedule, so they have no months here.',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: CraftTheme.of(context).secondary),
            ),
          );
    if (widget.wide) {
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
            key: const ValueKey('credit-report-zoom'),
            constrained: false,
            minScale: 0.3,
            maxScale: 2.5,
            boundaryMargin: const EdgeInsets.all(Space.xxl),
            child: Padding(
              padding: const EdgeInsets.all(Space.md),
              child: WideTable(
                key: const ValueKey('credit-report-table'),
                scroll: false,
                leadLabel: 'Owed now',
                columns: columns,
                rows: rows,
                measure: measure,
              ),
            ),
          ),
        ),
      );
    }
    return OverviewCard(
      key: const ValueKey('credit-report'),
      title: 'Monthly report',
      caption: 'What’s due each month on your cards, pay later and debts',
      info: () => _info(context, r, s, now >= 0 ? now : 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          WideTable(
            key: const ValueKey('credit-report-table'),
            leadLabel: 'Owed now',
            columns: columns,
            rows: rows,
            measure: measure,
            scrollTo: now >= 0 ? now : null,
          ),
          ?note,
        ],
      ),
    );
  }

  void _info(BuildContext context, CreditReport r, MoneySource s, int i) {
    final a = s.amount;
    showFormulas(
      context,
      title: 'Monthly report',
      hidden: s.hidden,
      unavailable: !s.complete,
      lines: [
        FormulaLine(
          name: 'Total in ${r.columns[i].label}',
          formula: 'Each card + each pay-later account + each debt',
          worked: [
            for (final x in [...r.cards, ...r.later, ...r.debts])
              if (x.at(i) != BigInt.zero) a(x.at(i)),
          ].join(' + '),
          result: a(r.total.at(i)),
          why: 'Each account’s payments that month, a statement where there is one, and each debt’s scheduled payment. Nothing here is new spending.',
        ),
        FormulaLine(
          name: 'Left to pay in ${r.columns[i].label}',
          formula: 'Total − Paid so far',
          worked: '${a(r.total.at(i))} − ${a(r.paid.at(i))}',
          result: a(r.left.at(i)),
          why: 'A month’s logged payments count toward it; a debt’s toward its scheduled payment.',
        ),
      ],
    );
  }

  Widget _phone(BuildContext context, CreditReport r, MoneySource s, int now) {
    final text = Theme.of(context).textTheme;
    final i = month ?? 0;
    final a = s.amount;
    void go(int next) => setState(() {
      chose = true;
      month = next;
    });
    final switcher = Row(
      children: [
        AppIconButton(
          key: const ValueKey('credit-report-back'),
          icon: Icons.chevron_left,
          tooltip: 'Previous month',
          onPressed: i == 0 ? null : () => go(i - 1),
        ),
        Expanded(
          child: Text(
            r.columns[i].label,
            key: const ValueKey('credit-report-month'),
            style: text.labelLarge,
            textAlign: TextAlign.center,
          ),
        ),
        AppIconButton(
          key: const ValueKey('credit-report-next'),
          icon: Icons.chevron_right,
          tooltip: 'Next month',
          onPressed: i >= r.columns.length - 1 ? null : () => go(i + 1),
        ),
        if (now >= 0 && i != now)
          AppIconButton(
            key: const ValueKey('credit-report-now'),
            icon: Icons.today_outlined,
            tooltip: 'Go to the current month',
            onPressed: () => go(now),
          ),
      ],
    );
    Future<void> terms(CreditReportRow x) => showAdaptiveModal<void>(
      context,
      title: '${x.label} · ${r.columns[i].label}',
      purpose: ModalPurpose.choice,
      body: ListGroup(
        children: [
          for (final t in x.children)
            if (t.at(i) != BigInt.zero) ...[
              AdaptiveRow(
                key: ValueKey('credit-report-${t.id}'),
                title: t.label,
                subtitle: t.sub.isEmpty ? null : t.sub,
                amountUp: true,
                trailing: MoneyAmount(a(t.at(i))),
              ),
              for (final it in t.children)
                if (it.at(i) != BigInt.zero)
                  AdaptiveRow(
                    title: '  ${it.label}',
                    subtitle: it.sub.isEmpty ? null : it.sub,
                    amountUp: true,
                    trailing: MoneyAmount(a(it.at(i))),
                  ),
            ],
        ],
      ),
      primary: null,
      secondary: const ModalAction.cancel(label: 'Close'),
    );
    Widget line(CreditReportRow x) => AdaptiveRow(
      key: ValueKey('credit-report-${x.id}'),
      title: x.label,
      subtitle: x.sub.isEmpty ? null : x.sub,
      amountUp: true,
      trailing: MoneyAmount(a(x.at(i))),
      onTap: x.children.isEmpty ? null : () => terms(x),
    );
    OverviewCard part(String title, List<CreditReportRow> rows) => OverviewCard(
      title: title,
      child: ListGroup(
        children: [
          for (final x in rows)
            if (x.months[i] != null) line(x),
        ],
      ),
    );
    bool any(List<CreditReportRow> rows) =>
        rows.any((x) => x.months[i] != null);
    final cards = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OverviewCard(
          key: const ValueKey('credit-report-month-total'),
          title: r.columns[i].label,
          info: () => _info(context, r, s, i),
          child: StatStrip(
            stats: [
              (label: 'Total', value: a(r.total.at(i)), detail: null),
              (label: 'Paid', value: a(r.paid.at(i)), detail: null),
              (label: 'Left', value: a(r.left.at(i)), detail: null),
            ],
          ),
        ),
        for (final (title, rows) in [
          ('Credit cards', r.cards),
          ('Pay later', r.later),
          ('Debts', r.debts),
        ])
          if (any(rows)) ...[
            SizedBox(height: Space.cardGapOf(context)),
            part(title, rows),
          ],
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        switcher,
        const SizedBox(height: Space.sm),
        AppButton.secondary(
          'Wide view',
          key: const ValueKey('credit-report-wide'),
          icon: Icons.open_in_full,
          expand: true,
          onPressed: () => openCreditReport(
            context,
            listenable: widget.listenable,
            source: widget.source,
            wide: true,
          ),
        ),
        SizedBox(height: Space.cardGapOf(context)),
        SwipeChoices<int>(
          key: const ValueKey('credit-report-swipe'),
          choices: [for (var x = 0; x < r.columns.length; x++) x],
          selected: i,
          onSelected: go,
          child: cards,
        ),
      ],
    );
  }
}
