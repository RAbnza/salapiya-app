import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../finance/debt_cards.dart' show civilDay;
import 'group_formulas.dart';
import 'group_plan_data.dart';
import 'group_polls_data.dart';
import 'group_polls_tab.dart' show GroupPollFlows;
import 'group_templates.dart';
import 'group_tool_forms.dart';
import 'group_tools.dart';
import 'shared_balances_tab.dart' show EveryoneCard;
import 'shared_bills_tab.dart' show SharedExpensesCard;
import 'shared_cards.dart'
    show SharedOverTimeCard, SharedTasksCard, refusedPill;
import 'shared_data.dart';
import 'shared_domain.dart';
import 'shared_hub.dart';
import 'shared_pages.dart' show SharedFlows, cantAdd, unopenedForMe;
import 'shared_people_data.dart';

/// A group's Home, the first tab of every group (Simpler groups, picked 25
/// November). Its five-second question: what do I owe, what am I owed, what's
/// my part, and why? It leads with a plain summary, then the master list of
/// shared expenses everyone's balance comes from, then everyone's standing,
/// then the tools.
///
/// A phone: Summary (the accent, with what needs me as its last line),
/// Shared expenses, Everyone, the tools, Charts folded. Windows: Summary (8)
/// beside Needs you and Everyone (4), Shared expenses (12), Charts (8) beside
/// the tools (4).
class GroupHomeTab extends StatelessWidget {
  const GroupHomeTab({
    super.key,
    required this.source,
    required this.group,
    required this.flows,
    required this.tools,
    required this.onSelect,
  });
  final SharedSource source;
  final SharedGroup group;
  final SharedFlows flows;
  final GroupToolFlows tools;

  /// Another of the group's tabs.
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final android = !isDesktop(context);
    final g = group, today = source.today;
    final me = g.participant(source.actor ?? '');
    final loaded = source.complete, whole = loaded && g.complete;
    final on = groupTools(g);
    final src = tools.tools;
    final canAdd = cantAdd(source, g) == null;
    final templates = src.docs('billTemplate');
    final ready = readyBills();
    final needs = homeNeeds(context, ready);
    final rows = loaded
        ? sharedBillRows(g, me, intents: source.intents)
        : const <SharedBillRow>[];

    final summary = GroupSummaryCard(
      source: source,
      group: g,
      onPair: (person) {
        if (me != null) flows.openPair(context, g, me, person);
      },
      onMine: me == null ? null : () => flows.openPerson(context, g, me),
      needs: android ? needs : const [],
      plans: [for (final d in src.docs('groupPlan')) GroupPlan(d, const [])],
    );
    // Beside the summary: four rows, then See all, which opens the same
    // sheet as a phone's Needs you line, so the two cards stay level
    // (review 1).
    const sideRows = 4;
    final needsCard = needs.isEmpty
        ? null
        : OverviewCard(
            key: const ValueKey('home-needs'),
            title: 'Needs you',
            caption:
                '${needs.length} ${needs.length == 1 ? 'thing' : 'things'}',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListGroup(
                  leading: true,
                  children: [for (final n in needs.take(sideRows)) n.row(null)],
                ),
                if (needs.length > sideRows)
                  ListEnd(
                    key: const ValueKey('home-needs-all'),
                    label: 'See all ${needs.length}',
                    onPressed: () => showNeeds(context, needs),
                  )
                else
                  const ListEnd(),
              ],
            ),
          );
    final expenses = SharedExpensesCard(
      key: ValueKey('bills-${g.id}'),
      source: source,
      group: g,
      onOpen: (r) => r.waiting
          ? flows.openWork(context, r.id)
          : flows.openBill(context, g, r.id),
      onPage: () => flows.openBillsList(context, g),
      onRepeating: templates.isEmpty
          ? null
          : () => tools.openRepeating(context),
      ready: ready,
      onReady: canAdd ? (r) => tools.addReady(context, r) : null,
      empty: g.people.length == 1
          ? EmptyState(
              icon: Icons.group_add_outlined,
              title: 'Just you so far',
              message: 'Add someone to this group to start sharing expenses.',
              action: AppButton(
                'Add someone',
                key: const ValueKey('shared-add-someone'),
                icon: Icons.person_add_alt_outlined,
                onPressed: () => onSelect('Manage Group'),
              ),
            )
          : EmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'No shared expenses yet',
              message: 'Add one and everyone’s part is worked out exactly.',
              action: !canAdd
                  ? null
                  : AppButton(
                      'Add shared expense',
                      key: const ValueKey('shared-add-first'),
                      icon: Icons.add,
                      onPressed: () => flows.addBill(context, group: g),
                    ),
            ),
    );
    // Beside the summary when nothing needs me, cut to four rows; otherwise
    // below the expenses, whole.
    final everyoneBeside = !android && needsCard == null;
    final everyone = EveryoneCard(
      key: const ValueKey('home-who-owes'),
      limit: everyoneBeside ? sideRows : null,
      source: source,
      group: g,
      onPair: (a, b) => flows.openPair(context, g, a, b),
      onPerson: (p) => flows.openPerson(context, g, p),
      onPeople: () => onSelect('Manage Group'),
      onGroupSum: () => flows.openGroupSum(context, g),
      onPage: () => flows.openWhoOwes(context, g),
    );

    // The tools, as a card of rows into their tabs; Repeating bills for any
    // group that has one; an admin reaches a tool that's off from here.
    final things = src.things.where((l) => !l.archived).toList();
    final shops = src.shopping.where((l) => !l.done && !l.archived).toList();
    final toBuy = things.fold(0, (n, l) => n + l.toBuy.length);
    final open = src.tasks.where((t) => !t.done).toList();
    final plans = src.docs('groupPlan');
    final openPolls = [
      ...src.docs('groupPoll'),
      ...src.docs('groupQuestion'),
    ].length;
    final off = [
      for (final t in GroupTool.values)
        if (!on.contains(t)) t,
    ];
    String count(int n, String one, String many) => '$n ${n == 1 ? one : many}';
    final places = <Place>[
      if (on.contains(GroupTool.lists) || on.contains(GroupTool.plan))
        (
          key: const ValueKey('home-tool-plans'),
          icon: on.contains(GroupTool.plan)
              ? Icons.flag_outlined
              : Icons.checklist_outlined,
          title: plansTab(on),
          line: [
            if (on.contains(GroupTool.plan))
              plans.isEmpty
                  ? 'No plans yet'
                  : count(plans.length, 'plan', 'plans'),
            if (on.contains(GroupTool.lists))
              things.isEmpty && shops.isEmpty
                  ? 'No lists yet'
                  : count(things.length + shops.length, 'list', 'lists'),
            if (toBuy > 0) '$toBuy to buy',
          ].join(' · '),
          onTap: () => onSelect(plansTab(on)),
        ),
      if (on.contains(GroupTool.tasks))
        (
          key: const ValueKey('home-tool-tasks'),
          icon: GroupTool.tasks.icon,
          title: 'Tasks',
          line: open.isEmpty
              ? 'Nothing to do'
              : [
                  '${open.length} open',
                  if (open.any((x) => x.assignee == me))
                    '${open.where((x) => x.assignee == me).length} assigned to you',
                ].join(' · '),
          onTap: () => onSelect('Tasks'),
        ),
      if (on.contains(GroupTool.polls))
        (
          key: const ValueKey('home-tool-polls'),
          icon: GroupTool.polls.icon,
          title: GroupTool.polls.label,
          line: openPolls == 0 ? 'Nothing open' : '$openPolls open',
          onTap: () => onSelect(GroupTool.polls.label),
        ),
      if (on.contains(GroupTool.notes))
        (
          key: const ValueKey('home-tool-notes'),
          icon: GroupTool.notes.icon,
          title: 'Notes',
          line: src.notes.isEmpty
              ? 'No notes yet'
              : count(src.notes.length, 'note', 'notes'),
          onTap: () => onSelect('Notes'),
        ),
      if (templates.isNotEmpty)
        (
          key: const ValueKey('home-repeating'),
          icon: Icons.event_repeat_outlined,
          title: 'Repeating bills',
          line: count(templates.length, 'bill repeats', 'bills repeat'),
          onTap: () => tools.openRepeating(context),
        ),
      if (off.isNotEmpty && on.isNotEmpty && canChangeTools(g, me))
        (
          key: const ValueKey('home-add-tool'),
          icon: Icons.add_circle_outline,
          title: 'Add a tool',
          line:
              '${off.map((t) => t.label).join(', ')} ${off.length == 1 ? 'is' : 'are'} off',
          onTap: () => onSelect('Manage Group'),
        ),
    ];
    final toolsCard = places.isEmpty
        ? null
        : PlacesCard(key: const ValueKey('home-tools'), places: places);
    final chart = SharedOverTimeCard(
      months: sharedByMonth(rows, today),
      amount: source.amount,
      available: whole,
      hidden: source.hidden,
    );

    // The Groups tour's steps (1.0), on the cards in this order.
    Widget target(String id, Widget card) => TourTarget(id: id, child: card);
    final standing = target('group-standing', summary);
    final needing = needsCard == null ? null : target('group-needs', needsCard);
    final spent = target('group-expenses', expenses);
    final people = target('group-everyone', everyone);
    final toolsTarget = toolsCard == null
        ? null
        : target('group-tools', toolsCard);
    final overTime = target('group-over-time', chart);

    return DashboardGrid(
      key: const ValueKey('group-home-grid'),
      cards: android
          ? null
          : [
              (standing, 8, 12),
              (needing ?? people, 4, 12),
              (spent, 12, 12),
              if (!everyoneBeside) ...[
                if (toolsTarget != null) ...[
                  (people, 8, 12),
                  (toolsTarget, 4, 12),
                  (overTime, 12, 12),
                ] else ...[
                  (people, 7, 12),
                  (overTime, 5, 12),
                ],
              ] else if (toolsTarget != null) ...[
                (overTime, 8, 12),
                (toolsTarget, 4, 12),
              ] else
                (overTime, 12, 12),
            ],
      // A phone's order, from its question (picked 25 November). A narrow
      // Windows window keeps its own column.
      stacked: android
          ? [
              KeyedSubtree(child: standing),
              spent,
              people,
              ?toolsTarget,
              target(
                'group-charts',
                FoldCard(
                  key: const ValueKey('bills-charts'),
                  icon: Icons.show_chart,
                  title: 'Charts',
                  summary: 'Shared over time',
                  children: [chart],
                ),
              ),
            ]
          : [standing, ?needing, people, spent, ?toolsTarget, overTime],
    );
  }

  /// Repeating bills whose period is ready to add, leaving out any already
  /// on their way to the group.
  List<ReadyBill> readyBills() {
    final g = group;
    final me = g.participant(source.actor ?? '');
    if (!source.complete || !g.active(me) || g.archived) return const [];
    final waitingTags = [
      for (final i in source.intents)
        if (i['group_id'] == g.id && i['payload'] is String)
          ?RegExp(r'"template":"([^"]+)"')
              .firstMatch(i['payload'] as String)
              ?.group(1),
    ];
    return readyToAdd(
      tools.tools.docs('billTemplate'),
      g,
      source.today,
      waiting: waitingTags,
    );
  }

  /// Everything that needs me in this group, most pressing first: payments
  /// to confirm and ones confirmed for me, my tasks due within a week or
  /// late, repeating bills ready to add, polls to vote on, and changes to
  /// look at. One place for all of it (Simpler groups).
  List<HomeNeed> homeNeeds(BuildContext context, List<ReadyBill> ready) {
    final g = group, today = source.today, amount = source.amount;
    final me = g.participant(source.actor ?? '');
    if (!source.complete) return const [];
    final on = groupTools(g);
    final src = tools.tools;
    final week = DateTime.parse(today).add(const Duration(days: 7));
    return [
      for (final e in g.settlements.entries)
        if (e.value['state'] == 'pending' && e.value['recipient'] == me)
          () {
            final p = sharedPaymentRow(g, e.key, me, today);
            return HomeNeed(
              key: ValueKey('home-confirm-${p.id}'),
              icon: Icons.how_to_reg_outlined,
              kind: 'to confirm',
              title: source.hidden
                  ? 'Confirm a payment from ${p.from}'
                  : 'Confirm ${amount(p.amount)} from ${p.from}',
              subtitle: civilDay(p.date),
              onTap: () => flows.openPayment(context, g, p.id),
            );
          }(),
      for (final (x, id, _) in unopenedForMe(flows.hub))
        if (x.id == g.id)
          () {
            final p = sharedPaymentRow(g, id, me, today);
            return HomeNeed(
              key: ValueKey('home-for-me-$id'),
              icon: Icons.assignment_turned_in_outlined,
              kind: 'to check',
              title: 'Confirmed for you: ${amount(p.amount)} from ${p.from}',
              subtitle: 'Check it, then confirm it yourself',
              onTap: () => flows.openPayment(context, g, id),
            );
          }(),
      if (on.contains(GroupTool.tasks))
        for (final t in [
          for (final t in src.tasks)
            if (!t.done &&
                t.assignee == me &&
                t.due.isNotEmpty &&
                !DateTime.parse(t.due).isAfter(week))
              t,
        ]..sort((a, b) => a.due.compareTo(b.due)))
          HomeNeed(
            key: ValueKey('home-task-${t.id}'),
            icon: Icons.task_alt_outlined,
            kind: 'task',
            title: t.title,
            subtitle: t.due.compareTo(today) < 0
                ? civilDay(t.due)
                : '${taskStatus(t, today)} · ${civilDay(t.due)}',
            pill: t.due.compareTo(today) < 0
                ? StatusPill(
                    taskStatus(t, today),
                    icon: Icons.error_outline,
                    tone: PillTone.error,
                  )
                : null,
            onTap: () => tools.task(context, t: t),
          ),
      for (final r in ready)
        HomeNeed(
          key: ValueKey('home-ready-${r.template.id}-${r.due}'),
          icon: Icons.event_repeat_outlined,
          kind: 'ready to add',
          title: '${r.template.periodTitle(r.due)} is ready to add',
          subtitle: 'Due ${civilDay(r.due)} · nothing adds itself',
          onTap: () => tools.addReady(context, r),
        ),
      if (on.contains(GroupTool.polls))
        for (final p in pollsForMe(
          [
            for (final d in src.docs('groupPoll'))
              GroupPoll(d, src.items(d.id)),
          ],
          g,
          source.actor,
        ))
          HomeNeed(
            key: ValueKey('home-poll-${p.id}'),
            icon: Icons.how_to_vote_outlined,
            kind: 'poll to vote on',
            title: p.votedBefore(source.actor)
                ? 'Vote again: ${p.question}'
                : 'Vote: ${p.question}',
            subtitle: p.votedBefore(source.actor)
                ? 'The poll changed since you voted'
                : votedWords(p, g),
            onTap: () => tools.openPoll(context, p.id),
          ),
      for (final scope in SharedTaskScope.values)
        for (final t in sharedTasks(source, g, scope: scope))
          HomeNeed(
            key: ValueKey('shared-task-${t.id}'),
            icon: SharedTasksCard.icon(t.kind),
            kind: 'to check',
            title: t.title,
            subtitle: t.detail,
            pill: t.kind == SharedTaskKind.refused ? refusedPill : null,
            onTap: () => flows.openTask(context, g, t),
          ),
    ];
  }
}

/// What needs me in [group], exactly as its Home lists it. The Windows
/// Overview's Needs you reads this too (milestone 13), so the two agree.
List<HomeNeed> groupNeeds(
  BuildContext context,
  SharedHub hub,
  SharedGroup group,
) {
  final home = GroupHomeTab(
    source: hub.source(),
    group: group,
    flows: SharedFlows(hub),
    tools: GroupToolFlows(hub, group),
    onSelect: (_) {},
  );
  return home.homeNeeds(context, home.readyBills());
}

/// One thing that needs me on Home.
class HomeNeed {
  const HomeNeed({
    required this.key,
    required this.icon,
    required this.kind,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.pill,
  });
  final Key key;
  final IconData icon;

  /// A state that's gone wrong (Overdue, Refused), in red (review 1).
  final StatusPill? pill;

  /// What it's counted as in the summary's line: "to confirm", "task".
  final String kind;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  /// The row; in a sheet, [close] closes it first.
  Widget row(VoidCallback? close) => AdaptiveRow(
    key: key,
    leading: icon,
    title: title,
    subtitle: subtitle,
    pill: pill,
    onTap: () {
      close?.call();
      onTap();
    },
  );
}

/// "1 to confirm · 2 ready to add · 1 task".
String needsLine(List<HomeNeed> needs) {
  final counts = <String, int>{};
  for (final n in needs) {
    counts[n.kind] = (counts[n.kind] ?? 0) + 1;
  }
  return [
    for (final MapEntry(key: kind, value: n) in counts.entries)
      switch (kind) {
        'task' => '$n ${n == 1 ? 'task' : 'tasks'}',
        'poll to vote on' => '$n ${n == 1 ? 'poll' : 'polls'} to vote on',
        _ => '$n $kind',
      },
  ].join(' · ');
}

/// Where I stand in a group, said plainly (Simpler groups): overall, what I
/// owe and what I'm owed, my part of what the group spent, then the people
/// between us, each opening why. Every figure is the rules' own:
/// `positions()`, my pairs after netting (which add up to it), and my shares
/// across expenses.
class GroupSummaryCard extends StatelessWidget {
  const GroupSummaryCard({
    super.key,
    required this.source,
    required this.group,
    required this.onPair,
    required this.onMine,
    this.needs = const [],
    this.plans = const [],
  });
  final SharedSource source;
  final SharedGroup group;

  /// The group's plans: a pair with a keeper says what I gave them (R13).
  final List<GroupPlan> plans;

  /// Between me and this person.
  final ValueChanged<String> onPair;

  /// How my figure adds up.
  final VoidCallback? onMine;

  /// What needs me, as the card's last line (a phone's).
  final List<HomeNeed> needs;

  static const pairsShown = 3;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final g = group, amount = source.amount;
    final me = g.participant(source.actor ?? '');
    final loaded = source.complete, whole = loaded && g.complete;
    final standing = sharedStanding(g, me);
    final pairs = whole ? pairsWithMe(g, me) : const <(String, BigInt)>[];
    final totals = pairTotals(pairs);
    final mine = whole
        ? peopleTotals(g, me).where((p) => p.person == me).firstOrNull
        : null;
    final rows = loaded
        ? sharedBillRows(g, me, intents: source.intents)
        : const <SharedBillRow>[];
    final month = monthOf(source.today);
    final hasAmount =
        standing.kind == StandingKind.owedToYou ||
        standing.kind == StandingKind.youOwe;
    final headline = switch (standing.kind) {
      StandingKind.owedToYou => 'Overall, you’re owed',
      StandingKind.youOwe => 'Overall, you owe',
      StandingKind.square => 'You’re all square',
      StandingKind.unknown => 'Where you stand',
    };
    Widget line(IconData icon, String label, BigInt value, MoneyKind kind) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.xxs),
          child: LabelAmount(
            label: Row(
              children: [
                Icon(icon, size: Space.lg, color: c.secondary),
                const SizedBox(width: Space.xs),
                Flexible(child: Text(label, style: text.bodyMedium)),
              ],
            ),
            // Balances roll after my own change (0.9, §10).
            amount: MoneyAmount(
              amount(value),
              kind: value == BigInt.zero ? MoneyKind.neutral : kind,
              roll: true,
            ),
          ),
        );
    final needsRow = needs.isEmpty
        ? null
        : AdaptiveRow(
            key: const ValueKey('home-needs-line'),
            leading: Icons.notifications_active_outlined,
            title: 'Needs you',
            subtitle: needsLine(needs),
            onTap: () => showNeeds(context, needs),
          );

    Widget body() {
      if (!loaded) {
        return const NotAvailable('This shows once your records are complete.');
      }
      if (!g.complete) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'You’ve left this group, so this is only your earlier records.',
              style: text.bodyMedium,
            ),
            if (needsRow != null) ...[
              const SizedBox(height: Space.sm),
              ListGroup(leading: true, children: [needsRow]),
            ],
          ],
        );
      }
      final shown = pairs.take(pairsShown).toList();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(headline, style: text.labelLarge?.copyWith(color: c.secondary)),
          if (hasAmount)
            MoneyAmount(
              amount(standing.amount),
              key: const ValueKey('home-overall'),
              kind: standing.kind == StandingKind.owedToYou
                  ? MoneyKind.owedToYou
                  : MoneyKind.owed,
              size: MoneySize.tile,
              textAlign: TextAlign.start,
              roll: true,
            ),
          const SizedBox(height: Space.sm),
          line(Icons.north_east, 'You owe', totals.owe, MoneyKind.owed),
          line(
            Icons.south_west,
            'Owed to you',
            totals.owed,
            MoneyKind.owedToYou,
          ),
          if (mine != null || g.bills.isNotEmpty) ...[
            const SizedBox(height: Space.xs),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.xxs),
              child: LabelAmount(
                key: const ValueKey('home-part'),
                label: Text(
                  source.hidden
                      ? 'Your part of what the group spent'
                      : 'Your part of the ${amount(g.spending)} the group spent',
                  style: text.bodyMedium,
                ),
                amount: MoneyAmount(
                  amount(mine?.part ?? BigInt.zero),
                  roll: true,
                ),
              ),
            ),
            DetailText(
              detailLine([
                'This month ${amount(monthPart(rows, month))}',
                'you paid ${amount(mine?.paid ?? BigInt.zero)}',
              ]),
              style: text.bodySmall?.copyWith(color: c.secondary),
            ),
          ],
          if (standing.projected != null) ...[
            const SizedBox(height: Space.xs),
            Text(
              'If waiting payments are confirmed: ${positionWords(standing.projected!, amount).replaceFirst('You’d', 'you’d')}',
              key: const ValueKey('home-projected'),
              style: text.bodySmall?.copyWith(color: c.secondary),
            ),
          ],
          const SizedBox(height: Space.sm),
          ListGroup(
            leading: true,
            children: [
              for (final (person, signed) in shown)
                () {
                  final w = me == null
                      ? (aToB: BigInt.zero, bToA: BigInt.zero)
                      : waitingBetween(g, me, person);
                  return AdaptiveRow(
                    key: ValueKey('home-pair-$person'),
                    leading: signed < BigInt.zero
                        ? Icons.north_east
                        : Icons.south_west,
                    title: signed < BigInt.zero
                        ? 'You owe ${g.personName(person)}'
                        : '${g.personName(person)} owes you',
                    subtitle: [
                      if (w.aToB > BigInt.zero)
                        '${amount(w.aToB)} waiting for ${g.personName(person)} to confirm',
                      if (w.bToA > BigInt.zero)
                        '${amount(w.bToA)} from ${g.personName(person)} for you to confirm',
                      // Money a keeper holds for a plan reads as them owing
                      // me until it's spent: say what it is (R13).
                      if (me != null)
                        for (final (plan, sum) in contributionsTo(
                          g,
                          plans,
                          me,
                          person,
                        ))
                          'Includes ${amount(sum)} you gave ${g.personName(person)} for $plan',
                    ].join(' \u00b7 ').emptyNull,
                    trailing: MoneyAmount(
                      amount(signed.abs()),
                      kind: signed < BigInt.zero
                          ? MoneyKind.owed
                          : MoneyKind.owedToYou,
                    ),
                    onTap: () => onPair(person),
                  );
                }(),
              if (pairs.length > shown.length)
                AdaptiveRow(
                  key: const ValueKey('home-pairs-more'),
                  leading: Icons.more_horiz,
                  title: '${pairs.length - shown.length} more',
                  subtitle: 'Everyone between you and others',
                  onTap: onMine,
                ),
              if (onMine != null && pairs.isNotEmpty)
                AdaptiveRow(
                  key: const ValueKey('home-adds-up'),
                  leading: Icons.calculate_outlined,
                  title: 'How this adds up',
                  subtitle: 'Step by step, from the expenses and payments',
                  onTap: onMine,
                ),
              ?needsRow,
            ],
          ),
        ],
      );
    }

    return OverviewCard(
      key: const ValueKey('shared-standing'),
      title: 'Where you stand',
      accent: true,
      // How it's worked out (review 5).
      info: () => showFormulas(
        context,
        title: 'Where you stand',
        hidden: source.hidden,
        unavailable: !whole,
        seeAll: onMine,
        lines: standingFormulas(
          amount,
          pairs: [for (final (p, v) in pairs) (g.personName(p), v)],
          owe: totals.owe,
          owed: totals.owed,
          part: mine?.part ?? BigInt.zero,
          spending: g.spending,
          paid: mine?.paid ?? BigInt.zero,
          month: monthPart(rows, month),
        ),
      ),
      child: body(),
    );
  }
}

extension on String {
  String? get emptyNull => isEmpty ? null : this;
}

/// A plan's progress in one card: its target, a bar of what's spent and
/// still planned, and what's recorded. The plan's page and its card on the
/// Plans tab share it. With no target yet, it says what the plan comes to so
/// far.
class PlanProgressCard extends StatelessWidget {
  const PlanProgressCard({
    super.key,
    required this.plan,
    required this.figures,
    required this.amount,
    required this.hidden,
    this.onOpen,
    this.accent = false,
    this.title,
    this.action,
    this.info,
    this.whole,
    this.wholeNote,
  });
  final GroupPlan plan;

  /// With a loan (R17): what comes in, the pledges, the loan and its
  /// payments, which Progress measures against instead of the target.
  final BigInt? whole;
  final String? wholeNote;

  /// How it's worked out (review 5).
  final VoidCallback? info;

  /// A button at the card's foot, full width (Set a target, review 2).
  final Widget? action;

  /// Null while the group's records aren't complete.
  final PlanFigures? figures;
  final String Function(BigInt) amount;
  final bool hidden, accent;
  final VoidCallback? onOpen;

  /// The card's title; the plan's name when null.
  final String? title;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final f = figures, t = whole ?? plan.target;
    final (spent, committed) = f == null ? (0.0, 0.0) : planProgressOf(t, f);
    Widget line(String label, String value, {Key? key}) => Padding(
      padding: const EdgeInsets.only(top: Space.xs),
      child: Row(
        children: [
          Expanded(child: Text(label, style: text.bodyMedium)),
          Text(value, key: key, style: text.bodyMedium),
        ],
      ),
    );
    final still = f == null
        ? ''
        : [
            '${f.still.rounded ? 'about ' : ''}${amount(f.still.centavos)}',
            if (f.still.unpriced > 0) '· ${f.still.unpriced} with no price',
          ].join(' ');
    return OverviewCard(
      title: title ?? plan.name,
      accent: accent,
      info: info,
      caption: t == null
          ? 'No target yet'
          : hidden
          ? 'Target hidden'
          : whole != null
          ? '${amount(t)} coming in, with the loan'
          : '${amount(t)} target',
      trailing: onOpen == null
          ? null
          : CardLink(
              'Open plan',
              key: const ValueKey('plan-open'),
              onPressed: onOpen!,
            ),
      child: withAction(
        f == null
            ? const NotAvailable('This shows once your records are complete.')
            : hidden
            ? const EmptyState(
                icon: Icons.visibility_off_outlined,
                title: 'Amounts hidden',
                message: 'Show amounts to see the plan’s figures.',
              )
            : Semantics(
                label: t == null
                    ? 'No target yet. ${amount(f.spent)} spent and $still still planned'
                    : '${amount(f.spent)} spent and ${amount(f.still.centavos)} still planned of ${amount(t)}',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      t == null
                          ? 'About ${amount(f.spent + f.still.centavos)} so far'
                          : '${amount(f.spent)} spent of ${amount(t)}',
                      key: const ValueKey('plan-headline'),
                      style: text.titleMedium,
                    ),
                    const SizedBox(height: Space.sm),
                    if (t != null)
                      ExcludeSemantics(
                        child: Stack(
                          children: [
                            SlimBar(fraction: committed, color: c.selection),
                            SlimBar(fraction: spent, track: Colors.transparent),
                          ],
                        ),
                      ),
                    const SizedBox(height: Space.xs),
                    line(
                      'Spent on the plan',
                      amount(f.spent),
                      key: const ValueKey('plan-spent'),
                    ),
                    line(
                      'Still planned',
                      still,
                      key: const ValueKey('plan-still'),
                    ),
                    line(
                      'Recorded contributions',
                      amount(f.recordedTotal),
                      key: const ValueKey('plan-recorded'),
                    ),
                    if (wholeNote != null)
                      Padding(
                        padding: const EdgeInsets.only(top: Space.xs),
                        child: Text(
                          wholeNote!,
                          key: const ValueKey('plan-whole-note'),
                          style: text.bodySmall?.copyWith(color: c.secondary),
                        ),
                      ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget withAction(Widget body) => action == null
      ? body
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            body,
            const SizedBox(height: Space.md),
            action!,
          ],
        );
}

/// Everything that needs me, in a sheet (a phone) or a dialog (Windows):
/// the summary's Needs you line and the side card's See all open it.
Future<void> showNeeds(BuildContext context, List<HomeNeed> needs) =>
    showAdaptiveModal<void>(
      context,
      title: 'Needs you',
      purpose: ModalPurpose.choice,
      primary: null,
      secondary: const ModalAction.cancel(label: 'Close'),
      body: Builder(
        builder: (sheet) => ListGroup(
          leading: true,
          children: [for (final n in needs) n.row(() => Navigator.pop(sheet))],
        ),
      ),
    );
