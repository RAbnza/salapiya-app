import 'package:flutter/material.dart';

import '../app/demo_routes.dart' show openDemoPage;
import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../local/finance_domain.dart' show LocalRuleException, sumMinor;
import 'group_formulas.dart';
import 'group_page.dart';
import 'group_plan_accounts.dart';
import 'group_plan_data.dart';
import 'group_plan_money.dart';
import 'group_tool_forms.dart';
import 'shared_data.dart';
import 'shared_domain.dart';
import 'shared_hub.dart';

/// Opens someone's pledge on a plan.
void openPledgePage(
  BuildContext context,
  SharedHub hub,
  SharedGroup g,
  GroupPlan plan,
  String person,
) => openDemoPage<void>(
  context,
  PledgePage(hub: hub, group: g, plan: plan.id, person: person),
  'shared/pledge',
  title: 'Share',
);

/// One person's pledge on a plan (R17, picked 27 November): its month
/// table, each month's part of the loan, and what's logged filling the
/// oldest month first. The person and admins set the months: Spread evenly,
/// or a month at a time.
///
/// Windows: the months (8) beside Spread evenly (4). A phone: Spread evenly
/// folded on top, then a row per month.
class PledgePage extends StatelessWidget {
  const PledgePage({
    super.key,
    required this.hub,
    required this.group,
    required this.plan,
    required this.person,
  });
  final SharedHub hub;
  final SharedGroup group;
  final String plan, person;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: hub,
    builder: (context, _) {
      final s = hub.source();
      final g = s.group(group.id) ?? group;
      final flows = GroupToolFlows(hub, g);
      final tools = flows.tools;
      final doc = tools.doc(plan);
      if (doc == null) {
        return const GroupPage(
          title: 'Share',
          child: EmptyState(
            title: 'This plan is gone',
            message: 'It was deleted, here or on another device.',
          ),
        );
      }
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
      final who = personLabel(g, person, me);
      final share = p.undecided ? null : p.shares?[person];
      final schedule = m.pledges[person] ?? const <PlanMonth, BigInt>{};
      final loan = m.loanParts[person] ?? const <PlanMonth, BigInt>{};
      final logged = f?.recorded[person];
      final fill = fillMonths(schedule, loan, [?logged], m.today);
      final may =
          flows.rights.pledge(person) && !p.archived && g.active(person);
      final amount = s.amount;
      // With amounts hidden this reads "Amount hidden"; null is unknown.
      String? shown(BigInt? v) => v == null ? null : amount(v);
      final placed = sumMinor(schedule.values);
      final loanTotal = sumMinor(loan.values);
      final left = share == null ? null : share - placed;

      Future<void> save(Map<PlanMonth, BigInt> next) =>
          tools.savePledge(p.id, person, writeSchedule(next));

      Future<void> editMonth(PlanMonth? at) => showToolForm(
        context,
        title: at == null ? 'Add a month' : at.label,
        values: {
          if (at != null) 'month': at.day,
          'amount': at == null || schedule[at] == null
              ? ''
              : '${schedule[at]! ~/ BigInt.from(100)}.${(schedule[at]! % BigInt.from(100)).toString().padLeft(2, '0')}',
        },
        fields: [
          if (at == null) MonthSpec('month', 'Month', start: m.start),
          const AmountSpec(
            'amount',
            'Planned',
            helper: 'Empty or 0 takes the month off.',
          ),
        ],
        onSave: (v) async {
          final month = PlanMonth.parse(v['month'] ?? '') ?? at;
          if (month == null) {
            throw const LocalRuleException('Choose a month.');
          }
          final value = typedAmount(v['amount']) ?? BigInt.zero;
          final next = {...schedule}..remove(month);
          if (value > BigInt.zero) next[month] = value;
          await save(next);
        },
      );

      final c = CraftTheme.of(context);
      final text = Theme.of(context).textTheme;
      StatusPill pill(MonthStatus st) => switch (st) {
        MonthStatus.paid => const StatusPill(
          'Paid',
          icon: Icons.check_circle_outline,
          tone: PillTone.success,
        ),
        MonthStatus.part => const StatusPill(
          'Part paid',
          icon: Icons.timelapse,
          tone: PillTone.warning,
        ),
        MonthStatus.due => const StatusPill(
          'Due',
          icon: Icons.event_outlined,
          tone: PillTone.warning,
        ),
        MonthStatus.late => const StatusPill(
          'Late',
          icon: Icons.error_outline,
          tone: PillTone.error,
        ),
        MonthStatus.coming => const StatusPill('Coming', icon: Icons.schedule),
      };

      final hasLoan = loan.isNotEmpty;
      final months = OverviewCard(
        key: const ValueKey('pledge-months'),
        title: 'Months',
        info: () => showFormulas(
          context,
          title: 'Months',
          hidden: s.hidden,
          unavailable: f == null,
          lines: [
            pledgeFormula(
              amount,
              logged: logged ?? BigInt.zero,
              due: sumMinor([
                for (final x in fill.months)
                  if (x.month <= m.today) x.due,
              ]),
              paid: fill.months
                  .where((x) => x.status == MonthStatus.paid)
                  .length,
              months: fill.months.length,
            ),
          ],
        ),
        caption: f == null
            ? null
            : '${fill.months.where((x) => x.status == MonthStatus.paid).length} of ${fill.months.length} paid',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (fill.months.isEmpty)
              Text(
                may
                    ? 'No months yet. Spread the share evenly, or add a month.'
                    : 'No months yet.',
                style: text.bodyMedium?.copyWith(color: c.secondary),
              )
            else if (f == null)
              const NotAvailable('This shows once your records are complete.')
            else
              AppTable(
                key: const ValueKey('pledge-table'),
                columns: const [
                  (label: 'Month', flex: 2, width: null),
                  (label: 'Status', flex: 2, width: null),
                ],
                moneyColumns: [
                  'Planned',
                  if (hasLoan) 'For the loan',
                  'Logged',
                ],
                rows: [
                  for (final x in fill.months)
                    AppTableRow(
                      id: 'pledge-${x.month.key}',
                      money: [
                        shown(x.pledged),
                        if (hasLoan) shown(x.loan),
                        shown(x.filled),
                      ],
                      spoken: [
                        x.month.label,
                        x.status.label,
                        'planned ${shown(x.pledged) ?? 'not available yet'}',
                        if (hasLoan)
                          'for the loan ${shown(x.loan) ?? 'not available yet'}',
                        'logged ${shown(x.filled) ?? 'not available yet'}',
                      ].join(', '),
                      onTap: may ? () => editMonth(x.month) : null,
                      cells: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(x.month.label, style: text.titleSmall),
                            Text(
                              monthNumber(x.month, m.start),
                              style: text.bodySmall?.copyWith(
                                color: c.secondary,
                              ),
                            ),
                          ],
                        ),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: pill(x.status),
                        ),
                      ],
                      narrow: AdaptiveRow(
                        key: ValueKey('pledge-month-${x.month.key}'),
                        title: x.month.label,
                        amountUp: true,
                        status: x.status.label,
                        statusColor: x.status == MonthStatus.late
                            ? c.tone(NoticeTone.error).$1
                            : null,
                        subtitle: s.hidden
                            ? null
                            : detailLine([
                                'planned ${amount(x.pledged)}',
                                if (hasLoan) '${amount(x.loan)} for the loan',
                                '${amount(x.filled)} logged',
                              ]),
                        trailing: MoneyAmount(shown(x.due)),
                        onTap: may ? () => editMonth(x.month) : null,
                      ),
                    ),
                ],
              ),
            if (f != null && fill.ahead > BigInt.zero && !s.hidden)
              Padding(
                padding: const EdgeInsets.only(top: Space.xs),
                child: Text(
                  '${amount(fill.ahead)} logged beyond the last month: ahead.',
                  style: text.bodySmall?.copyWith(color: c.secondary),
                ),
              ),
            if ((f?.waiting[person] ?? BigInt.zero) > BigInt.zero && !s.hidden)
              Padding(
                padding: const EdgeInsets.only(top: Space.xs),
                child: Text(
                  '${amount(f!.waiting[person]!)} waiting to be confirmed, not counted yet.',
                  style: text.bodySmall?.copyWith(color: c.secondary),
                ),
              ),
            if (may) ...[
              const SizedBox(height: Space.sm),
              AppButton.secondary(
                'Add a month',
                key: const ValueKey('pledge-add-month'),
                icon: Icons.add,
                expand: true,
                onPressed: () => editMonth(null),
              ),
            ],
          ],
        ),
      );

      final spread = may
          ? _SpreadCard(
              key: const ValueKey('pledge-spread'),
              money: m,
              share: share,
              schedule: schedule,
              amount: amount,
              hidden: s.hidden,
              onFill: save,
            )
          : null;

      final summary = s.hidden
          ? null
          : [
              if (share != null) '${amount(share)} share',
              if (share == null && placed > BigInt.zero)
                '${amount(placed)} in its months',
              if (hasLoan) '${amount(loanTotal)} for the loan',
              if (logged != null) '${amount(logged)} logged',
              if (left != null && left != BigInt.zero)
                left > BigInt.zero
                    ? '${amount(left)} left to place'
                    : '${amount(-left)} more placed than the share',
            ].join(' · ');
      return GroupPage(
        title: person == me ? 'Your share' : '$who’s share',
        caption: p.name,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (summary != null && summary.isNotEmpty) ...[
              Text(
                summary,
                key: const ValueKey('pledge-summary'),
                style: text.bodyLarge,
              ),
              SizedBox(height: Space.cardGapOf(context)),
            ],
            DashboardGrid(
              cards: isDesktop(context)
                  ? [
                      (months, spread == null ? 12 : 8, 12),
                      if (spread != null) (spread, 4, 12),
                    ]
                  : null,
              stacked: [
                if (spread != null)
                  FoldCard(
                    icon: Icons.calendar_view_month_outlined,
                    title: 'Spread evenly',
                    summary: 'Fill months from one month on',
                    children: [spread],
                  ),
                months,
              ],
            ),
          ],
        ),
      );
    },
  );
}

/// Spread evenly (R17): an amount over N months from a month, the centavos
/// left on the last months. Months before it stay as they are; months from
/// it on are replaced.
class _SpreadCard extends StatefulWidget {
  const _SpreadCard({
    super.key,
    required this.money,
    required this.share,
    required this.schedule,
    required this.amount,
    required this.hidden,
    required this.onFill,
  });
  final PlanMoney money;
  final BigInt? share;
  final Map<PlanMonth, BigInt> schedule;
  final String Function(BigInt) amount;
  final bool hidden;
  final Future<void> Function(Map<PlanMonth, BigInt>) onFill;
  @override
  State<_SpreadCard> createState() => _SpreadCardState();
}

class _SpreadCardState extends State<_SpreadCard> {
  late String from = widget.money.start.day;
  final months = TextEditingController(text: '12');
  final total = TextEditingController();
  String? error;
  bool busy = false;

  /// What's left to place from [from] on: the pledge less the months
  /// before it.
  BigInt? get suggested {
    final share = widget.share, start = PlanMonth.parse(from);
    if (share == null || start == null) return null;
    final before = sumMinor([
      for (final e in widget.schedule.entries)
        if (e.key < start) e.value,
    ]);
    return share - before;
  }

  @override
  void dispose() {
    months.dispose();
    total.dispose();
    super.dispose();
  }

  Future<void> fill() async {
    final n = int.tryParse(months.text.trim());
    final start = PlanMonth.parse(from);
    final value = total.text.trim().isEmpty
        ? suggested
        : typedAmount(total.text);
    setState(() {
      error = n == null || n < 1 || n > 120
          ? 'Enter a number of months from 1 to 120.'
          : value == null || value <= BigInt.zero
          ? 'Enter the amount to spread.'
          : null;
    });
    if (error != null || start == null) return;
    setState(() => busy = true);
    try {
      await widget.onFill({
        for (final e in widget.schedule.entries)
          if (e.key < start) e.key: e.value,
        ...spreadEvenly(value!, start, n!),
      });
    } on LocalRuleException catch (e) {
      setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = suggested;
    final gap = SizedBox(height: CompactForm.fieldGap(context));
    return OverviewCard(
      title: 'Spread evenly',
      caption: 'Months from it on are replaced',
      child: CompactForm(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (error != null) ...[
              InlineNotice(error!, tone: NoticeTone.error, live: true),
              gap,
            ],
            MonthYearField(
              helper: 'The first month to fill.',
              key: const ValueKey('pledge-spread-from'),
              label: 'From',
              value: from,
              start: widget.money.start,
              onChanged: (v) => setState(() => from = v),
            ),
            gap,
            HelpTextField(
              helper: 'How many months to spread it over.',
              key: const ValueKey('pledge-spread-months'),
              label: 'Months',
              controller: months,
              keyboardType: TextInputType.number,
            ),
            gap,
            AmountField(
              key: const ValueKey('pledge-spread-amount'),
              label: 'Amount',
              controller: total,
              helper: s == null || widget.hidden
                  ? 'What to spread over the months.'
                  : 'Empty spreads what’s left to place: ${widget.amount(s)}.',
            ),
            gap,
            AppButton(
              'Fill the months',
              key: const ValueKey('pledge-spread-fill'),
              icon: Icons.calendar_month_outlined,
              expand: true,
              busy: busy,
              onPressed: busy ? null : fill,
            ),
          ],
        ),
      ),
    );
  }
}
