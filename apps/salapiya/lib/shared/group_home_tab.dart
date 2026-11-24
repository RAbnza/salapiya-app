import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../finance/debt_cards.dart' show civilDay;
import 'group_plan_data.dart';
import 'group_templates.dart';
import 'group_tool_forms.dart';
import 'group_tools.dart';
import 'shared_balances_tab.dart' show WhoOwesCard;
import 'shared_bills_tab.dart' show standingTile;
import 'shared_data.dart';
import 'shared_domain.dart';
import 'shared_people_data.dart' show HistoryRow, historyRows;

/// A group's Home (0.8, Groups as a shared space): "Where do I stand in this
/// group, and what needs me?" It shows only while a tool is on, and leads
/// with where I stand, then what needs me, then who owes whom.
class GroupHomeTab extends StatelessWidget {
  const GroupHomeTab({
    super.key,
    required this.source,
    required this.group,
    required this.flows,
    required this.onSelect,
    required this.onPair,
    required this.onLog,
    required this.onPeople,
    required this.onWhoOwes,
    required this.onPayment,
    required this.onManage,
    required this.onRow,
  });
  final SharedSource source;
  final SharedGroup group;
  final GroupToolFlows flows;

  /// Another of the group's tabs.
  final ValueChanged<String> onSelect;
  final void Function(String a, String b) onPair;
  final void Function(String sender, String recipient)? onLog;
  final VoidCallback onPeople, onWhoOwes;

  /// A payment waiting for me, to confirm.
  final ValueChanged<String> onPayment;

  /// Manage Group's Tools card.
  final VoidCallback onManage;

  /// A Recent row: its bill or payment.
  final ValueChanged<HistoryRow> onRow;

  static const labels = [
    'Where you stand',
    'Your part this month',
    'Needs you',
    'Plan',
  ];

  @override
  Widget build(BuildContext context) {
    final android = !isDesktop(context);
    final g = group, today = source.today, amount = source.amount;
    final tools = flows.tools;
    final me = g.participant(source.actor ?? '');
    final loaded = source.complete, whole = loaded && g.complete;
    final on = groupTools(g);
    final rows = loaded
        ? sharedBillRows(g, me, intents: source.intents)
        : const <SharedBillRow>[];
    final month = monthOf(today);
    final where = standingTile(
      source,
      g,
      labels,
      line: android && whole && !source.hidden
          ? 'Your part this month ${amount(monthPart(rows, month))} of '
                '${amount(monthTotal(rows, month))}'
          : null,
    );

    // What needs me: payments to confirm, my tasks due within a week or
    // late, and repeating bills ready to add.
    final confirm = !loaded
        ? const <SharedPaymentRow>[]
        : [
            for (final e in g.settlements.entries)
              if (e.value['state'] == 'pending' && e.value['recipient'] == me)
                sharedPaymentRow(g, e.key, me, today),
          ];
    final week = DateTime.parse(today).add(const Duration(days: 7));
    final mine = [
      if (on.contains(GroupTool.tasks))
        for (final t in tools.tasks)
          if (!t.done &&
              t.assignee == me &&
              t.due.isNotEmpty &&
              !DateTime.parse(t.due).isAfter(week))
            t,
    ]..sort((a, b) => a.due.compareTo(b.due));
    final waitingTags = [
      for (final i in source.intents)
        if (i['group_id'] == g.id && i['payload'] is String)
          ?RegExp(r'"template":"([^"]+)"')
              .firstMatch(i['payload'] as String)
              ?.group(1),
    ];
    final ready = loaded && g.active(me) && !g.archived
        ? readyToAdd(tools.docs('billTemplate'), g, today, waiting: waitingTags)
        : const <ReadyBill>[];
    final needs = confirm.length + mine.length + ready.length;
    final needsCard = OverviewCard(
      key: const ValueKey('home-needs'),
      title: 'Needs you',
      caption: needs == 0 ? null : '$needs ${needs == 1 ? 'thing' : 'things'}',
      child: needs == 0
          ? const EmptyState(
              icon: Icons.check_circle_outline,
              title: 'Nothing needs you',
              message: 'Payments to confirm, your tasks and bills ready to add show here.',
            )
          : ListGroup(
              leading: true,
              children: [
                for (final p in confirm)
                  AdaptiveRow(
                    key: ValueKey('home-confirm-${p.id}'),
                    leading: Icons.how_to_reg_outlined,
                    title: source.hidden
                        ? 'Confirm a payment from ${p.from}'
                        : 'Confirm ${amount(p.amount)} from ${p.from}',
                    subtitle: civilDay(p.date),
                    onTap: () => onPayment(p.id),
                  ),
                for (final t in mine)
                  AdaptiveRow(
                    key: ValueKey('home-task-${t.id}'),
                    leading: Icons.task_alt_outlined,
                    title: t.title,
                    status: taskStatus(t, today),
                    statusColor: t.due.compareTo(today) < 0
                        ? CraftTheme.of(context).tone(NoticeTone.warning).$1
                        : null,
                    subtitle: 'Yours · ${civilDay(t.due)}',
                    onTap: () => flows.task(context, t: t),
                  ),
                for (final r in ready)
                  AdaptiveRow(
                    key: ValueKey('home-ready-${r.template.id}-${r.due}'),
                    leading: Icons.event_repeat_outlined,
                    title: '${r.template.periodTitle(r.due)} is ready to add',
                    subtitle: 'Due ${civilDay(r.due)} · nothing adds itself',
                    onTap: () => flows.addReady(context, r),
                  ),
              ],
            ),
    );

    final who = WhoOwesCard(
      key: const ValueKey('home-who-owes'),
      source: source,
      group: g,
      me: me,
      onPair: onPair,
      onLog: onLog,
      onPeople: onPeople,
      onPage: onWhoOwes,
      limit: 3,
      onAll: () => onSelect('Balances'),
    );

    // The plan, while Plan is on and there is one.
    final plans = on.contains(GroupTool.plan)
        ? [
            for (final d in tools.docs('groupPlan'))
              GroupPlan(d, tools.items(d.id)),
          ]
        : const <GroupPlan>[];
    final plan = plans.firstOrNull;
    final figures = plan == null || !whole
        ? null
        : planFigures(g, plan, tools.things);
    final planCard = plan == null
        ? null
        : PlanProgressCard(
            key: const ValueKey('home-plan'),
            plan: plan,
            figures: figures,
            amount: amount,
            hidden: source.hidden,
            more: plans.length - 1,
            onOpen: () => onSelect('Plan'),
          );

    // The tools, as a card of rows into their tabs; an admin also reaches
    // the ones that are off from here (never More).
    final things = tools.things.where((l) => !l.archived).toList();
    final shops = tools.shopping.where((l) => !l.done && !l.archived).toList();
    final toBuy = things.fold(0, (n, l) => n + l.toBuy.length);
    final open = tools.tasks.where((t) => !t.done).toList();
    final notes = tools.notes;
    final off = [
      for (final t in GroupTool.values)
        if (!on.contains(t)) t,
    ];
    final places = PlacesCard(
      key: const ValueKey('home-tools'),
      places: [
        for (final t in on)
          (
            key: ValueKey('home-tool-${t.name}'),
            icon: t.icon,
            title: t.label,
            line: switch (t) {
              GroupTool.lists =>
                things.isEmpty && shops.isEmpty
                    ? 'No lists yet'
                    : [
                        '${things.length + shops.length} ${things.length + shops.length == 1 ? 'list' : 'lists'}',
                        if (toBuy > 0) '$toBuy to buy',
                      ].join(' · '),
              GroupTool.tasks =>
                open.isEmpty
                    ? 'Nothing to do'
                    : [
                        '${open.length} open',
                        if (open.any((x) => x.assignee == me))
                          '${open.where((x) => x.assignee == me).length} ${open.where((x) => x.assignee == me).length == 1 ? 'is' : 'are'} yours',
                      ].join(' · '),
              GroupTool.plan =>
                plan == null
                    ? 'No plan yet'
                    : figures == null || plan.target == null || source.hidden
                    ? plan.name
                    : '${plan.name} · ${amount(figures.spent)} of ${amount(plan.target!)}',
              GroupTool.notes =>
                notes.isEmpty
                    ? 'No notes yet'
                    : [
                        '${notes.length} ${notes.length == 1 ? 'note' : 'notes'}',
                        if (notes.any((n) => n.fields['pinned'] == 'true'))
                          '${notes.where((n) => n.fields['pinned'] == 'true').length} pinned',
                      ].join(' · '),
            },
            onTap: () => onSelect(t.label),
          ),
        if (off.isNotEmpty && canChangeTools(g, me))
          (
            key: const ValueKey('home-add-tool'),
            icon: Icons.add_circle_outline,
            title: 'Add a tool',
            line:
                '${off.map((t) => t.label).join(', ')} ${off.length == 1 ? 'is' : 'are'} off',
            onTap: onManage,
          ),
      ],
    );

    final recentRows = loaded
        ? historyRows(g, me, today).take(5).toList()
        : const <HistoryRow>[];
    final recent = OverviewCard(
      key: const ValueKey('home-recent'),
      title: 'Recent',
      trailing: CardLink(
        'See all in History',
        key: const ValueKey('home-history'),
        onPressed: () => onSelect('History'),
      ),
      child: !loaded
          ? const NotAvailable('This shows once your records are complete.')
          : recentRows.isEmpty
          ? const EmptyState(
              icon: Icons.history,
              title: 'Nothing here yet',
              message: 'What happens in this group shows here.',
            )
          : ListGroup(
              children: [
                for (final r in recentRows)
                  AdaptiveRow(
                    key: ValueKey('home-recent-${r.id}'),
                    title: r.title,
                    subtitle: civilDay(r.date ?? today),
                    trailing: r.amount == null
                        ? null
                        : MoneyAmount(source.hidden ? null : amount(r.amount!)),
                    onTap: r.bill == null && r.payment == null
                        ? null
                        : () => onRow(r),
                  ),
              ],
            ),
    );

    // Windows: four tiles, then what needs me beside who owes whom, the plan
    // beside the tools, and Recent.
    Widget figure(String? text) =>
        MoneyAmount(text, size: MoneySize.tile, textAlign: TextAlign.start);
    final part = KpiTile(
      key: const ValueKey('home-part'),
      labels: labels,
      icon: Icons.pie_chart_outline,
      label: 'Your part this month',
      value: figure(whole ? amount(monthPart(rows, month)) : null),
      caption: whole ? 'Of ${amount(monthTotal(rows, month))} shared' : null,
    );
    final needing = KpiTile(
      key: const ValueKey('home-needs-tile'),
      labels: labels,
      icon: Icons.notifications_none,
      label: 'Needs you',
      value: figure(
        !loaded
            ? null
            : needs == 0
            ? 'All clear'
            : '$needs',
      ),
      caption: needs == 0
          ? null
          : [
              if (confirm.isNotEmpty) '${confirm.length} to confirm',
              if (mine.isNotEmpty)
                '${mine.length} ${mine.length == 1 ? 'task' : 'tasks'}',
              if (ready.isNotEmpty) '${ready.length} ready to add',
            ].join(' · '),
    );
    final fourth = KpiTile(
      key: const ValueKey('home-fourth'),
      labels: labels,
      icon: plan != null ? Icons.flag_outlined : Icons.task_alt_outlined,
      label: plan != null ? 'Plan' : 'To do',
      onTap: () => onSelect(plan != null ? 'Plan' : on.first.label),
      value: figure(
        plan != null
            ? (figures == null ? null : planPercent(plan, figures))
            : '${open.length}',
      ),
      caption: plan != null
          ? (figures == null || plan.target == null
                ? plan.name
                : '${plan.name} · ${amount(figures.spent)} spent')
          : 'Open tasks',
    );
    return DashboardGrid(
      key: const ValueKey('group-home-grid'),
      cards: android
          ? null
          : [
              (where, 3, 6),
              (part, 3, 6),
              (needing, 3, 6),
              (fourth, 3, 6),
              (needsCard, 8, 12),
              (who, 4, 12),
              if (planCard != null) ...[
                (planCard, 8, 12),
                (places, 4, 12),
                (recent, 12, 12),
              ] else ...[
                (recent, 8, 12),
                (places, 4, 12),
              ],
            ],
      // A phone's order, from its question: where I stand, what needs me,
      // who owes whom, the plan, the tools, then Recent. A narrow Windows
      // window keeps its own column.
      stacked: android
          ? [
              KeyedSubtree(child: where),
              if (needs > 0) needsCard,
              who,
              ?planCard,
              places,
              recent,
            ]
          : [where, part, needing, needsCard, who, ?planCard, places, recent],
    );
  }
}

/// A plan's progress in one card: its target, a bar of what's spent and
/// still planned, and what's recorded. Home and the Plan tab share it.
class PlanProgressCard extends StatelessWidget {
  const PlanProgressCard({
    super.key,
    required this.plan,
    required this.figures,
    required this.amount,
    required this.hidden,
    this.more = 0,
    this.onOpen,
    this.accent = false,
  });
  final GroupPlan plan;

  /// Null while the group's records aren't complete.
  final PlanFigures? figures;
  final String Function(BigInt) amount;
  final bool hidden, accent;

  /// Other open plans, named in the caption.
  final int more;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final f = figures, t = plan.target;
    final (spent, committed) = f == null ? (0.0, 0.0) : planProgress(plan, f);
    Widget line(String label, String value, {Key? key}) => Padding(
      padding: const EdgeInsets.only(top: Space.xs),
      child: Row(
        children: [
          Expanded(child: Text(label, style: text.bodyMedium)),
          Text(value, key: key, style: text.bodyMedium),
        ],
      ),
    );
    return OverviewCard(
      title: plan.name,
      accent: accent,
      caption: [
        if (t != null) hidden ? 'Target hidden' : '${amount(t)} target',
        if (more > 0) '$more more ${more == 1 ? 'plan' : 'plans'}',
      ].join(' · '),
      trailing: onOpen == null
          ? null
          : CardLink(
              'Open plan',
              key: const ValueKey('plan-open'),
              onPressed: onOpen!,
            ),
      child: f == null
          ? const NotAvailable('This shows once your records are complete.')
          : hidden
          ? const EmptyState(
              icon: Icons.visibility_off_outlined,
              title: 'Amounts hidden',
              message: 'Show amounts to see the plan’s figures.',
            )
          : Semantics(
              label:
                  '${amount(f.spent)} spent and ${amount(f.still.centavos)} still planned'
                  '${t == null ? '' : ' of ${amount(t)}'}',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ExcludeSemantics(
                    child: Stack(
                      children: [
                        SlimBar(fraction: committed, color: c.selection),
                        SlimBar(fraction: spent, track: Colors.transparent),
                      ],
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                  line(
                    'Spent on the plan',
                    amount(f.spent),
                    key: const ValueKey('plan-spent'),
                  ),
                  line(
                    'Still planned',
                    [
                      '${f.still.rounded ? 'about ' : ''}${amount(f.still.centavos)}',
                      if (f.still.unpriced > 0)
                        '· ${f.still.unpriced} with no price',
                    ].join(' '),
                    key: const ValueKey('plan-still'),
                  ),
                  line(
                    'Recorded contributions',
                    amount(f.recordedTotal),
                    key: const ValueKey('plan-recorded'),
                  ),
                ],
              ),
            ),
    );
  }
}
