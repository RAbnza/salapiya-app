import 'package:flutter/material.dart';

import '../app/app_tour.dart' show PlanTourButton, PlanTourOffer;
import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../finance/debt_cards.dart' show civilDay;
import '../life/groceries_data.dart' show Estimate, lineEstimate, priceCentavos;
import '../lists/list_model.dart';
import '../local/finance_domain.dart' show sumMinor;
import 'group_home_tab.dart' show PlanProgressCard;
import 'group_lists_tab.dart' show estimateText, openPlanPage, openThingsList;
import 'group_plan_accounts.dart';
import 'group_plan_data.dart';
import 'group_plan_money.dart';
import 'group_plan_pledge.dart';
import 'group_plan_report.dart';
import 'group_tool_forms.dart';
import 'group_tools.dart';
import 'shared_data.dart';
import 'shared_domain.dart';
import 'shared_hub.dart';
import 'shared_pages.dart' show SharedFlows;
import 'group_page.dart';
import 'group_formulas.dart';

/// One plan, on its own page (Simpler groups, picked 25 November): "how far
/// along is it, what's it made of, and has everyone put in their share?" A
/// plan is planned shares and the group's own tagged records; it never holds
/// money. Admins add and change it; everyone reads.
///
/// Windows: Progress (8, the accent) beside Planned shares (4); its lists (6)
/// beside Planned spending (6); Everything in this plan (12). A phone:
/// Progress, Planned shares, its lists, the table, Planned spending.
class GroupPlanPage extends StatelessWidget {
  const GroupPlanPage({
    super.key,
    required this.hub,
    required this.group,
    required this.id,
  });
  final SharedHub hub;
  final SharedGroup group;
  final String id;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: hub,
    builder: (context, _) {
      final s = hub.source();
      final g = s.group(group.id) ?? group;
      final flows = GroupToolFlows(hub, g);
      final tools = flows.tools, rights = flows.rights;
      final doc = tools.doc(id);
      if (doc == null) {
        return const GroupPage(
          title: 'Plan',
          child: EmptyState(
            title: 'This plan is gone',
            message: 'It was deleted, here or on another device.',
          ),
        );
      }
      final plan = GroupPlan(doc, tools.items(doc.id));
      final me = g.participant(s.actor ?? '');
      final amount = s.amount;
      final c = CraftTheme.of(context);
      final text = Theme.of(context).textTheme;
      final whole = s.complete && g.complete;
      // Keepers' own contributions (review 4, R16) count as received and
      // recorded.
      final ownLists = tools.docs('groupPlanOwn');
      final own = ownContributions(g, plan, ownLists, tools.items);
      final f = whole ? planFigures(g, plan, tools.things, own: own) : null;
      final shares = plan.shares;
      final description = doc.fields['notes'] ?? '';
      final edit = rights.admin && !plan.archived;
      // Plans paid over time (R17): accounts, the loan and pledges.
      final over = PlanMoney.of(
        tools: tools,
        group: g,
        plan: plan,
        me: me,
        today: s.today,
        figures: f,
      );
      final loans = [for (final a in over.loans) ?LoanFigures.of(a)];
      final coming = moneyInWithLoans(plan.target, over.accounts);
      final loanParts = over.loanParts;
      BigInt loanOf(String p) =>
          sumMinor((loanParts[p] ?? const <PlanMonth, BigInt>{}).values);
      // Who keeps the money counts a loan as received by its keeper.
      final kept = {...own};
      for (final e in over.loanKept.entries) {
        kept[e.key] = (kept[e.key] ?? BigInt.zero) + e.value;
      }

      final progress = PlanProgressCard(
        key: const ValueKey('plan-progress'),
        plan: plan,
        figures: f,
        amount: amount,
        hidden: s.hidden,
        accent: true,
        title: 'Progress',
        whole: coming,
        wholeNote: coming == null || s.hidden
            ? null
            : 'With the loan: ${amount(plan.target ?? BigInt.zero)} in shares + ${amount(sumMinor(loans.map((l) => l.amount)))} borrowed + ${amount(sumMinor(loans.map((l) => l.total)))} of its payments, which members put in month by month.',
        info: () => showFormulas(
          context,
          title: 'Progress',
          hidden: s.hidden,
          unavailable: f == null,
          lines: f == null
              ? progressFormulas(
                  amount,
                  spent: BigInt.zero,
                  bills: const [],
                  still: BigInt.zero,
                  unpriced: 0,
                  recorded: BigInt.zero,
                  target: plan.target,
                )
              : progressFormulas(
                  amount,
                  spent: f.spent,
                  bills: spentAmounts(g, f),
                  still: f.still.centavos,
                  unpriced: f.still.unpriced,
                  recorded: f.recordedTotal,
                  target: plan.target,
                ),
        ),
        // Buying something with the plan's money (review 4), and Set a
        // target while there's none.
        action: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (rights.add && !plan.archived)
              AppButton(
                'Spend from the plan',
                key: const ValueKey('plan-spend'),
                icon: Icons.shopping_bag_outlined,
                expand: true,
                onPressed: () =>
                    flows.spendFromPlan(context, plan, asItem: true),
              ),
            if (plan.target == null && edit) ...[
              const SizedBox(height: Space.sm),
              AppButton.secondary(
                'Set a target',
                key: const ValueKey('plan-set-target'),
                icon: Icons.flag_outlined,
                expand: true,
                onPressed: () => flows.plan(context, p: plan, figures: f),
              ),
            ],
          ],
        ),
      );

      // Keepers (R13): contributions go to them. A lone keeper doesn't pay
      // themselves.
      final keepers = [
        for (final k in plan.keepers)
          if (g.active(k)) k,
      ];
      final canContribute =
          rights.add &&
          !plan.archived &&
          s.connected &&
          (keepers.isEmpty || keepers.any((k) => k != me));
      String name(String p) => keepers.contains(p)
          ? '${personLabel(g, p, me)} \u00b7 keeps the money'
          : personLabel(g, p, me);
      final contribute = canContribute
          ? [
              const SizedBox(height: Space.sm),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: AppButton(
                  'Log a contribution',
                  key: const ValueKey('plan-contribution'),
                  variant: AppButtonVariant.secondary,
                  expand: true,
                  onPressed: () => flows.contribution(context, plan),
                ),
              ),
            ]
          : const <Widget>[];
      // Not decided yet: what each person has put in, nothing to measure it
      // against.
      final undecided = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Shares aren\u2019t decided yet. What each person puts in is still recorded.',
            style: text.bodyMedium?.copyWith(color: c.secondary),
          ),
          const SizedBox(height: Space.sm),
          for (final p in g.people.keys)
            if (g.active(p)) ...[
              _ShareRow(
                key: ValueKey('plan-share-$p'),
                name: name(p),
                planned: null,
                recorded: f?.recorded[p],
                waiting: f?.waiting[p],
                amount: amount,
                hidden: s.hidden,
                onTap: () => openPledgePage(context, hub, g, plan, p),
              ),
              const SizedBox(height: Space.sm),
            ],
          if (edit)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppButton(
                'Decide shares',
                key: const ValueKey('plan-decide-shares'),
                expand: true,
                onPressed: () => flows.plan(context, p: plan, figures: f),
              ),
            ),
          ...contribute,
        ],
      );

      // Each person's planned share against what's recorded.
      final people = OverviewCard(
        key: const ValueKey('plan-shares'),
        title: 'Planned shares',
        info: () => showFormulas(
          context,
          title: 'Planned shares',
          hidden: s.hidden,
          unavailable: f == null,
          lines: sharesFormulas(
            amount,
            target: plan.undecided ? null : plan.target,
            mode: plan.mode.name,
            people: [
              for (final e in (shares ?? const <String, BigInt>{}).entries)
                (
                  personLabel(g, e.key, me),
                  e.value,
                  f?.recorded[e.key] ?? BigInt.zero,
                ),
            ],
          ),
        ),
        caption: plan.undecided
            ? 'Not decided yet'
            : plan.target == null
            ? null
            : plan.mode.label,
        child: plan.undecided
            ? undecided
            : plan.target == null
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Planned shares come once the plan has a target.',
                    style: text.bodyMedium?.copyWith(color: c.secondary),
                  ),
                  ...contribute,
                ],
              )
            : shares == null
            ? Text(
                plan.mode == ShareMode.percent
                    ? 'The percentages don’t add up to 100. An admin can fix them in Edit plan.'
                    : 'The shares don’t add up to the target. An admin can fix them in Edit plan.',
                style: text.bodyMedium?.copyWith(color: c.secondary),
              )
            : shares.isEmpty
            ? Text(
                'Nobody has a planned share yet.',
                style: text.bodyMedium?.copyWith(color: c.secondary),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final e in shares.entries) ...[
                    _ShareRow(
                      key: ValueKey('plan-share-${e.key}'),
                      name: name(e.key),
                      planned: e.value + loanOf(e.key),
                      recorded: f?.recorded[e.key],
                      waiting: f?.waiting[e.key],
                      amount: amount,
                      hidden: s.hidden,
                      detail: loans.isEmpty || s.hidden
                          ? null
                          : '${amount(e.value)} share + ${amount(loanOf(e.key))} for the loan',
                      onTap: () => openPledgePage(context, hub, g, plan, e.key),
                    ),
                    const SizedBox(height: Space.sm),
                  ],
                  if (plan.extra.isNotEmpty)
                    Text(
                      'The extra ${plan.extra.length == 1 ? 'centavo goes' : 'centavos go'} to ${plan.extra.map((p) => personLabel(g, p, me)).join(' and ')}.',
                      style: text.bodySmall?.copyWith(color: c.secondary),
                    ),
                  ...contribute,
                ],
              ),
      );

      // Who keeps the money (R13; review 4): what each keeper should end up
      // holding, what they've received (their own too), what's still to
      // come, what they've spent on the plan and what they have now.
      final holds = whole ? keeperHolds(g, plan, own: kept) : null;
      final should = keeperShould(plan, whole: coming);
      // Each keeper's share of the money, from the plan's split.
      String share(String k) {
        final w = plan.keeperWeights[k] ?? '';
        if (keepers.length == 1) return 'All of it';
        switch (plan.keeperMode) {
          case ShareMode.percent:
            return '$w%';
          case ShareMode.exact:
            final v = priceCentavos(w);
            final t = plan.target;
            if (v == null || t == null || t == BigInt.zero) return '—';
            return percentOf(v, t);
          default:
            return percentOf(BigInt.one, BigInt.from(keepers.length));
        }
      }

      final keeperNames = [for (final k in keepers) personLabel(g, k, me)];
      // With amounts hidden this reads "Amount hidden"; null is unknown.
      String? money(BigInt? v) => v == null ? null : amount(v);
      BigInt still(String k) {
        final want = should?[k];
        if (want == null) return BigInt.zero;
        final left = want - holds![k]!.received;
        return left > BigInt.zero ? left : BigInt.zero;
      }

      final together = holds == null
          ? null
          : (
              should: should == null ? null : sumMinor(should.values),
              received: sumMinor([for (final k in keepers) holds[k]!.received]),
              still: sumMinor([for (final k in keepers) still(k)]),
              paid: sumMinor([for (final k in keepers) holds[k]!.paid]),
              has: sumMinor([
                for (final k in keepers)
                  if (holds[k]!.holds > BigInt.zero) holds[k]!.holds,
              ]),
            );
      // My own contributions on this plan, to change or delete.
      final mine = [
        for (final l in ownLists)
          if (l.fields['plan'] == plan.id)
            for (final i in tools.items(l.id))
              if (!i.deleted && rights.mine(i.createdBy)) i,
      ];
      final amKeeper = me != null && keepers.contains(me);
      final keepersCard = OverviewCard(
        key: const ValueKey('plan-keepers'),
        title: 'Who keeps the money',
        info: keepers.isEmpty
            ? null
            : () => showFormulas(
                context,
                title: 'Who keeps the money',
                hidden: s.hidden,
                unavailable: holds == null,
                lines: keeperFormulas(
                  amount,
                  target: plan.target,
                  split: plan.keeperMode == ShareMode.equal
                      ? 'equally'
                      : plan.keeperMode.label.toLowerCase(),
                  keepers: [
                    for (final k in keepers)
                      (
                        personLabel(g, k, me),
                        share(k),
                        should?[k],
                        holds?[k]?.received ?? BigInt.zero,
                        holds?[k]?.paid ?? BigInt.zero,
                      ),
                  ],
                ),
              ),
        caption: keepers.isEmpty
            ? null
            : keepers.length == 1
            ? '${keeperNames.single} keeps it all'
            : '${joinNames(keeperNames)} · split ${plan.keeperMode == ShareMode.equal
                  ? 'equally (${percentOf(BigInt.one, BigInt.from(keepers.length))} each)'
                  : plan.keeperMode == ShareMode.exact
                  ? 'by exact amounts'
                  : 'by percentages'}',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (keepers.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.sm),
                child: Text(
                  over.loans.isEmpty
                      ? 'The plan\u2019s cash: what members gave for it and the keepers\u2019 own, less what the keepers spent on it.'
                      : 'The plan\u2019s cash: what members gave for it, the keepers\u2019 own and the loan, less what the keepers spent on it.',
                  key: const ValueKey('plan-keepers-what'),
                  style: text.bodyMedium,
                ),
              ),
            if (keepers.isEmpty)
              Text(
                'Nobody yet. Contributions go to whoever each person chooses. Choose a keeper in Edit plan.',
                style: text.bodyMedium?.copyWith(color: c.secondary),
              )
            else if (holds == null)
              const NotAvailable('This shows once your records are complete.')
            else
              AppTable(
                key: const ValueKey('plan-keepers-table'),
                columns: const [
                  (label: 'Keeper', flex: 3, width: null),
                  (label: 'Share', flex: 1, width: null),
                ],
                moneyColumns: const [
                  'Should hold',
                  'Received',
                  'Still to come',
                  'Spent on the plan',
                  'Has now',
                ],
                ruleBefore: 4,
                rows: [
                  for (final k in keepers)
                    () {
                      final h = holds[k]!;
                      final who = personLabel(g, k, me);
                      final ownMoney = h.holds < BigInt.zero
                          ? -h.holds
                          : BigInt.zero;
                      final has = h.holds < BigInt.zero ? BigInt.zero : h.holds;
                      // What Received is made of (16.5 review): from
                      // members, their own, and the loan.
                      final ownPart = own[k] ?? BigInt.zero;
                      final loanPart = over.loanKept[k] ?? BigInt.zero;
                      final fromMembers = h.received - ownPart - loanPart;
                      final notes = [
                        if ((ownPart > BigInt.zero || loanPart > BigInt.zero) &&
                            !s.hidden)
                          'Received: ${['${amount(fromMembers)} from members', if (ownPart > BigInt.zero) '${amount(ownPart)} their own', if (loanPart > BigInt.zero) '${amount(loanPart)} the loan'].join(' \u00b7 ')}',
                        if (ownMoney > BigInt.zero && !s.hidden)
                          'spent ${amount(ownMoney)} more than received',
                        if (h.waiting > BigInt.zero && !s.hidden)
                          '${amount(h.waiting)} waiting to be confirmed',
                      ];
                      return AppTableRow(
                        id: 'keeper-$k',
                        money: [
                          should == null ? '—' : money(should[k]),
                          money(h.received),
                          should == null ? '—' : money(still(k)),
                          money(h.paid),
                          money(has),
                        ],
                        spoken: [
                          '$who, keeper, share ${share(k)}',
                          if (should != null)
                            'should hold ${money(should[k]) ?? 'not available yet'}',
                          'received ${money(h.received) ?? 'not available yet'}',
                          if (should != null)
                            'still to come ${money(still(k)) ?? 'not available yet'}',
                          'spent ${money(h.paid) ?? 'not available yet'} on the plan',
                          'has ${money(has) ?? 'not available yet'} now',
                          ...notes,
                        ].join(', '),
                        cells: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(who, style: text.titleSmall),
                              for (final n in notes)
                                Text(
                                  n,
                                  style: text.bodySmall?.copyWith(
                                    color: c.secondary,
                                  ),
                                ),
                            ],
                          ),
                          Text(share(k), style: text.bodyMedium),
                        ],
                        narrow: AdaptiveRow(
                          key: ValueKey('plan-keeper-$k'),
                          title: '$who · ${share(k)}',
                          subtitle: s.hidden
                              ? null
                              : detailLine([
                                  if (should != null)
                                    'Should hold ${amount(should[k]!)}',
                                  'received ${amount(h.received)}',
                                  if (should != null)
                                    '${amount(still(k))} still to come',
                                  'spent ${amount(h.paid)}',
                                  ...notes,
                                ]),
                          trailing: MoneyAmount(money(has)),
                        ),
                      );
                    }(),
                  if (keepers.length > 1 && together != null)
                    AppTableRow(
                      id: 'keepers-together',
                      money: [
                        together.should == null ? '—' : money(together.should),
                        money(together.received),
                        together.should == null ? '—' : money(together.still),
                        money(together.paid),
                        money(together.has),
                      ],
                      spoken:
                          'Together: received ${money(together.received) ?? 'not available yet'}, spent ${money(together.paid) ?? 'not available yet'}, have ${money(together.has) ?? 'not available yet'} now',
                      cells: [
                        Text('Together', style: text.titleSmall),
                        const SizedBox.shrink(),
                      ],
                      narrow: AdaptiveRow(
                        key: const ValueKey('plan-keepers-together'),
                        title: 'Together',
                        subtitle: s.hidden
                            ? null
                            : detailLine([
                                if (together.should != null)
                                  'should hold ${amount(together.should!)}',
                                'received ${amount(together.received)}',
                                'spent ${amount(together.paid)}',
                              ]),
                        trailing: MoneyAmount(money(together.has)),
                      ),
                    ),
                ],
              ),
            if (keepers.isNotEmpty && holds != null)
              Padding(
                padding: const EdgeInsets.only(top: Space.xs),
                child: Text(
                  should == null
                      ? 'Set a target to see what each keeper should hold. Has now is the plan’s cash on hand: what they received less what they spent on the plan.'
                      : over.loans.isEmpty
                      ? 'Should hold is each keeper’s part of the target. Received counts what members gave them and their own. Has now is the plan’s cash on hand: what they received less what they spent on the plan.'
                      : 'Should hold is each keeper’s part of what comes in, the loan included. Received counts what members gave them, their own and the loan. Has now is the plan’s cash on hand: what they received less what they spent on the plan.',
                  style: text.bodySmall?.copyWith(color: c.secondary),
                ),
              ),
            if (mine.isNotEmpty) ...[
              const SizedBox(height: Space.sm),
              ListGroup(
                children: [
                  for (final i in mine)
                    AdaptiveRow(
                      key: ValueKey('plan-own-${i.id}'),
                      title: 'Your own contribution',
                      subtitle: detailLine([
                        civilDay(i.fields['date'] ?? ''),
                        if ((i.fields['notes'] ?? '').isNotEmpty)
                          i.fields['notes']!,
                      ]),
                      trailing: MoneyAmount(
                        money(priceCentavos(i.fields['amount'] ?? '')),
                      ),
                      onTap: plan.archived
                          ? null
                          : () => flows.ownContribution(context, plan, item: i),
                    ),
                ],
              ),
            ],
            if (amKeeper && !plan.archived && rights.add) ...[
              const SizedBox(height: Space.sm),
              AppButton.secondary(
                'Log my own contribution',
                key: const ValueKey('plan-own-add'),
                icon: Icons.savings_outlined,
                expand: true,
                onPressed: () => flows.ownContribution(context, plan),
              ),
            ],
            if (keepers.isEmpty && edit) ...[
              const SizedBox(height: Space.sm),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: AppButton.secondary(
                  'Choose who keeps it',
                  key: const ValueKey('plan-choose-keepers'),
                  expand: true,
                  onPressed: () => flows.plan(context, p: plan, figures: f),
                ),
              ),
            ],
          ],
        ),
      );

      // Its lists: things to buy that count toward it.
      final lists = [
        for (final l in tools.things)
          if (l.plan == plan.id) l,
      ];
      final listsCard = OverviewCard(
        key: const ValueKey('plan-lists'),
        title: 'Its lists',
        caption: lists.isEmpty
            ? null
            : '${lists.length} ${lists.length == 1 ? 'list' : 'lists'}',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (lists.isEmpty)
              Text(
                'No lists yet. Things to buy on a list in this plan count as still planned.',
                style: text.bodyMedium?.copyWith(color: c.secondary),
              )
            else
              ListGroup(
                leading: true,
                children: [
                  for (final l in lists)
                    AdaptiveRow(
                      key: ValueKey('plan-list-${l.id}'),
                      leading: Icons.checklist_outlined,
                      title: l.name,
                      subtitle: detailLine([
                        if (l.archived) 'Finished',
                        '${l.bought.length} of ${l.counted} bought',
                        if (l.still.any) '${estimateText(s, l.still)} to buy',
                      ]),
                      onTap: () => openThingsList(context, hub, g, l),
                    ),
                ],
              ),
            if (rights.add && !plan.archived) ...[
              const SizedBox(height: Space.sm),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: AppButton.secondary(
                  'New list in this plan',
                  key: const ValueKey('plan-new-list'),
                  icon: Icons.add,
                  expand: true,
                  onPressed: () => flows.newList(context, plan: plan.id),
                ),
              ),
            ],
          ],
        ),
      );

      // Each line against the chosen items on it (16.5 review).
      final billed = {for (final i in over.items) i.bill};
      final lineSpent = {
        for (final b in budgetsByLine(
          [
            for (final l in plan.lines)
              (
                id: l.id,
                name: l.title,
                amount: priceCentavos(l.fields['amount'] ?? '') ?? BigInt.zero,
              ),
          ],
          over.items,
          unlinked: sumMinor([
            for (final b in over.bills)
              if (!billed.contains(b.id)) b.amount,
          ]),
        ))
          b.id: b,
      };
      final spending = OverviewCard(
        key: const ValueKey('plan-lines'),
        title: 'Planned spending',
        info: () => showFormulas(
          context,
          title: 'Planned spending',
          hidden: s.hidden,
          lines: [
            linesFormula(amount, [
              for (final l in plan.lines)
                priceCentavos(l.fields['amount'] ?? '') ?? BigInt.zero,
            ], plan.target),
          ],
        ),
        caption: plan.lines.isEmpty || s.hidden
            ? null
            : '${amount(plan.linesTotal)} of ${plan.target == null ? 'no target yet' : amount(plan.target!)}',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (plan.lines.isEmpty)
              Text(
                'Nothing yet. A plan can be split into what it’s for, like food and venue.',
                style: text.bodyMedium?.copyWith(color: c.secondary),
              )
            else
              ListGroup(
                children: [
                  for (final l in plan.lines)
                    AdaptiveRow(
                      key: ValueKey('plan-line-${l.id}'),
                      title: l.title,
                      status:
                          (lineSpent[l.id]?.left?.isNegative ?? false) &&
                              !s.hidden
                          ? 'Over by ${amount(-lineSpent[l.id]!.left!)}'
                          : null,
                      statusColor: c.tone(NoticeTone.error).$1,
                      subtitle: s.hidden || lineSpent[l.id] == null
                          ? null
                          : (lineSpent[l.id]!.left?.isNegative ?? false)
                          ? '${amount(lineSpent[l.id]!.spent)} spent'
                          : '${amount(lineSpent[l.id]!.spent)} spent · ${amount(lineSpent[l.id]!.left!)} left',
                      trailing: MoneyAmount(
                        s.hidden
                            ? null
                            : amount(
                                priceCentavos(l.fields['amount'] ?? '') ??
                                    BigInt.zero,
                              ),
                      ),
                      onTap: edit
                          ? () => flows.line(context, plan, line: l)
                          : null,
                    ),
                ],
              ),
            if (edit) ...[
              const SizedBox(height: Space.sm),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: AppButton.secondary(
                  'Add to planned spending',
                  key: const ValueKey('plan-line-add'),
                  icon: Icons.add,
                  expand: true,
                  onPressed: () => flows.line(context, plan),
                ),
              ),
            ],
          ],
        ),
      );

      final table = PlanTable(
        key: const ValueKey('plan-table'),
        source: s,
        group: g,
        plan: plan,
        lists: lists,
        figures: f,
        money: over,
        onBill: (bill) => SharedFlows(hub).openBill(context, g, bill),
      );
      final accounts = PlanAccountsCard(flows: flows, money: over, source: s);
      final budgets = PlanBudgetsCard(
        key: const ValueKey('plan-budgets-card'),
        flows: flows,
        money: over,
        source: s,
      );

      final notice = plan.archived
          ? const InlineNotice(
              'This plan is finished. Its figures stay; nothing new can be tagged to it.',
            )
          : null;
      // The Plan tour's steps (1.0, milestone 4), named as the cards' keys.
      Widget lit(String id, Widget card) => TourTarget(id: id, child: card);
      // The tour closes this page to start, and opens it again as it ends.
      void reopen(BuildContext c) => openPlanPage(c, hub, g, plan);
      final offer = PlanTourOffer.of(context, reopen: reopen);
      return GroupPage(
        title: plan.name,
        caption: plan.archived ? 'Finished plan · ${g.name}' : g.name,
        actions: [
          TourTarget(
            id: 'plan-report-open',
            onActivate: () => openPlanReport(context, hub, g, plan),
            child: AppButton.secondary(
              'Monthly report',
              key: const ValueKey('plan-report-open'),
              icon: Icons.table_chart_outlined,
              onPressed: () => openPlanReport(context, hub, g, plan),
            ),
          ),
          if (rights.admin)
            lit(
              'plan-edit',
              AppButton.secondary(
                'Edit plan',
                key: const ValueKey('plan-edit'),
                icon: Icons.edit_outlined,
                onPressed: () => flows.plan(context, p: plan, figures: f),
              ),
            ),
          ...PlanTourButton.of(context, reopen: reopen),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (offer != null) ...[
              offer,
              SizedBox(height: Space.cardGapOf(context)),
            ],
            if (description.isNotEmpty) ...[
              Text(
                description,
                key: const ValueKey('plan-description'),
                style: text.bodyLarge,
              ),
              SizedBox(height: Space.cardGapOf(context)),
            ],
            if (notice != null) ...[
              notice,
              SizedBox(height: Space.cardGapOf(context)),
            ],

            DashboardGrid(
              key: const ValueKey('group-plan-grid'),
              cards: isDesktop(context)
                  ? [
                      (lit('plan-progress', progress), 8, 12),
                      (lit('plan-shares', people), 4, 12),
                      (lit('plan-accounts', accounts), 12, 12),
                      (lit('plan-keepers', keepersCard), 12, 12),
                      (lit('plan-budgets', budgets), 12, 12),
                      (lit('plan-lists', listsCard), 6, 12),
                      (lit('plan-lines', spending), 6, 12),
                      (lit('plan-table', table), 12, 12),
                    ]
                  : null,
              stacked: [
                lit('plan-progress', progress),
                lit('plan-shares', people),
                lit('plan-accounts', accounts),
                lit('plan-keepers', keepersCard),
                lit('plan-budgets', budgets),
                lit('plan-lists', listsCard),
                lit('plan-table', table),
                lit('plan-lines', spending),
              ],
            ),
          ],
        ),
      );
    },
  );
}

enum PlanTableView {
  split('To buy & spent'),
  all('Every item');

  const PlanTableView(this.label);
  final String label;
}

/// Everything in a plan, as one table (Simpler groups): what's still to buy
/// on its lists, at their estimates, and the expenses tagged to it. The two
/// totals are the plan's own figures (`planFigures`): Still planned and
/// Spent on the plan. Bought and Not doing items are listed with no amount,
/// because only tagged expenses count as spent.
class PlanTable extends StatefulWidget {
  const PlanTable({
    super.key,
    required this.source,
    required this.group,
    required this.plan,
    required this.lists,
    required this.figures,
    required this.onBill,
    this.money,
  });
  final SharedSource source;
  final SharedGroup group;
  final GroupPlan plan;
  final List<ThingsList> lists;
  final PlanFigures? figures;
  final ValueChanged<String> onBill;

  /// The plan's accounts (R17), to say how each item is paid.
  final PlanMoney? money;
  @override
  State<PlanTable> createState() => _PlanTableState();
}

class _PlanTableState extends State<PlanTable> {
  var view = PlanTableView.split;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final s = widget.source, g = widget.group, f = widget.figures;
    final me = g.participant(s.actor ?? '');
    final open = [
      for (final l in widget.lists)
        if (!l.archived) l,
    ];
    final items = <(ThingsList, ListItem)>[
      for (final l in widget.lists)
        for (final i in l.items) (l, i),
    ];
    String est(ListItem i) {
      final e = lineEstimate(i.fields);
      return e == null ? 'no price' : estimateText(s, Estimate(e));
    }

    String handler(ListItem i) {
      final h = i.fields['handler'] ?? '';
      return h.isEmpty ? 'Nobody yet' : personLabel(g, h, me);
    }

    BigInt billTotal(String id) =>
        sharedMinor(g.revision(id)['total']) -
        sumMinor(
          (g.bills[id]['refunds'] as List).map((x) => sharedMinor(x['total'])),
        );

    Widget heading(String label) =>
        Text(label, style: text.labelMedium?.copyWith(color: c.text));
    // How it's paid, where it's from, its phase, who it's for and whether
    // it's the chosen option (R17).
    List<String> extras(ListItem i) {
      final pi = PlanItem(i);
      final m = widget.money;
      final acct = m?.account(pi.account);
      return [
        if (acct != null && pi.overTime)
          s.hidden
              ? m!.title(acct)
              : '${m!.title(acct)} · ${paidOverTimeLine(pi, s.amount)}',
        if (pi.store.isNotEmpty) pi.store,
        if (pi.phase.isNotEmpty) pi.phase,
        if (!pi.everyone) 'For ${personLabel(g, pi.person, me)}',
        if (pi.options.isNotEmpty)
          pi.isFinal ? 'Chosen option' : 'Option, not chosen',
      ];
    }

    AppTableRow itemRow((ThingsList, ListItem) x, {bool status = false}) {
      final (l, i) = x;
      final st = thingStatus(i.fields['status'] ?? 'toBuy');
      final counted =
          (i.fields['status'] ?? 'toBuy') == 'toBuy' &&
          !l.archived &&
          thingCounts(i.fields);
      final more = extras(i);
      return AppTableRow(
        id: i.id,
        // Already bought: no estimate, not an unknown one.
        money: [counted ? est(i) : '—'],
        spoken: [i.title, l.name, handler(i), st, ...more].join(', '),
        cells: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(i.title, style: text.titleSmall),
              if (more.isNotEmpty)
                Text(
                  more.join(' · '),
                  style: text.bodySmall?.copyWith(color: c.secondary),
                ),
            ],
          ),
          Text(
            status ? '${l.name} · $st' : l.name,
            style: text.bodySmall?.copyWith(color: c.secondary),
          ),
          Text(handler(i), style: text.bodyMedium),
        ],
        narrow: AdaptiveRow(
          key: ValueKey('plan-item-${i.id}'),
          title: i.title,
          amountUp: true,
          status: status || !counted ? st : null,
          subtitle: detailLine([l.name, handler(i), ...more]),
          trailing: counted ? MoneyAmount(est(i)) : null,
        ),
      );
    }

    AppTableRow billRow(String id) {
      final r = g.revision(id);
      return AppTableRow(
        id: id,
        money: [s.amount(billTotal(id))],
        spoken: '${r['name']}, ${civilDay(r['date'] as String)}',
        onTap: () => widget.onBill(id),
        cells: [
          Text(r['name'] as String, style: text.titleSmall),
          Text(
            civilDay(r['date'] as String),
            style: text.bodySmall?.copyWith(color: c.secondary),
          ),
          Text(paidBy(g, object(r['paid']), me), style: text.bodyMedium),
        ],
        narrow: AdaptiveRow(
          key: ValueKey('plan-bill-$id'),
          title: r['name'] as String,
          amountUp: true,
          subtitle: detailLine([
            civilDay(r['date'] as String),
            paidBy(g, object(r['paid']), me),
          ]),
          trailing: MoneyAmount(s.amount(billTotal(id))),
          onTap: () => widget.onBill(id),
        ),
      );
    }

    AppTableRow total(String id, String label, String value) => AppTableRow(
      id: id,
      money: [value],
      spoken: '$label $value',
      cells: [
        Text(label, style: text.titleSmall),
        const SizedBox.shrink(),
        const SizedBox.shrink(),
      ],
      narrow: AdaptiveRow(
        key: ValueKey(id),
        title: label,
        amountUp: true,
        trailing: MoneyAmount(value),
      ),
    );

    final toBuy = [
      for (final x in items)
        if ((x.$2.fields['status'] ?? 'toBuy') == 'toBuy' &&
            open.contains(x.$1))
          x,
    ];
    final others = [
      for (final x in items)
        if (!toBuy.contains(x)) x,
    ];
    final bills = f?.spentBills ?? const <String>[];
    final rows = <AppTableRow>[
      if (view == PlanTableView.split) ...[
        AppTableRow.header('h-buy', heading('Still to buy')),
        for (final x in toBuy) itemRow(x),
        if (f != null)
          total(
            'plan-table-still',
            'Still planned',
            [
              estimateText(s, f.still),
              if (f.still.unpriced > 0) '· ${f.still.unpriced} with no price',
            ].join(' '),
          ),
        AppTableRow.header('h-spent', heading('Spent')),
        for (final id in bills) billRow(id),
        if (f != null)
          total('plan-table-spent', 'Spent on the plan', s.amount(f.spent)),
        if (others.isNotEmpty) ...[
          AppTableRow.header('h-other', heading('Bought · not doing')),
          for (final x in others) itemRow(x, status: true),
        ],
      ] else ...[
        for (final x in items) itemRow(x, status: true),
        for (final id in bills) billRow(id),
      ],
    ];
    return OverviewCard(
      title: 'Everything in this plan',
      info: () => showFormulas(
        context,
        title: 'Everything in this plan',
        hidden: s.hidden,
        unavailable: f == null,
        lines: f == null
            ? const []
            : progressFormulas(
                s.amount,
                spent: f.spent,
                bills: spentAmounts(g, f),
                still: f.still.centavos,
                unpriced: f.still.unpriced,
                recorded: f.recordedTotal,
                target: null,
              ).take(2).toList(),
      ),
      caption: view == PlanTableView.split
          ? 'What’s still to buy, and what’s been spent'
          : 'Every item on its lists, and its expenses',
      // Under the title unless there's room beside it (review 1).
      stackBelow: rowBase * 2,
      trailing: MiniSegmented<PlanTableView>(
        key: const ValueKey('plan-table-view'),
        label: 'Show',
        options: [for (final v in PlanTableView.values) (v, v.label)],
        selected: view,
        onSelected: (v) => setState(() => view = v),
      ),
      // A swipe on the rows changes the view, as other filters do (review 5).
      child: SwipeChoices<PlanTableView>(
        choices: PlanTableView.values,
        selected: view,
        onSelected: (v) => setState(() => view = v),
        child: f == null
            ? const NotAvailable('This shows once your records are complete.')
            : s.hidden
            ? const EmptyState(
                icon: Icons.visibility_off_outlined,
                title: 'Amounts hidden',
                message: 'Show amounts to see the plan’s figures.',
              )
            : items.isEmpty && bills.isEmpty
            ? const EmptyState(
                icon: Icons.flag_outlined,
                title: 'Nothing in it yet',
                message: 'Add a list to this plan, or choose it under More details when you add a shared expense.',
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppTable(
                    columns: const [
                      (label: 'What', flex: 3, width: null),
                      (label: 'From', flex: 2, width: null),
                      (label: 'Who', flex: 2, width: null),
                    ],
                    moneyColumns: const ['Amount'],
                    rows: rows,
                  ),
                  const ListEnd(),
                ],
              ),
      ),
    );
  }
}

/// One person: what's recorded of their planned share, with a bar.
class _ShareRow extends StatelessWidget {
  const _ShareRow({
    super.key,
    required this.name,
    required this.planned,
    required this.recorded,
    required this.waiting,
    required this.amount,
    required this.hidden,
    this.detail,
    this.onTap,
  });
  final String name;

  /// With a loan (R17): what the part is made of.
  final String? detail;

  /// Opens the person's pledge (R17).
  final VoidCallback? onTap;

  /// Null while shares aren't decided: no bar, what's recorded only.
  final BigInt? planned;
  final BigInt? recorded, waiting;
  final String Function(BigInt) amount;
  final bool hidden;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final got = recorded ?? BigInt.zero;
    final planned = this.planned;
    final words = hidden
        ? 'Amounts hidden'
        : planned == null
        ? '${amount(got)} recorded'
        : '${amount(got)} recorded of ${amount(planned)}';
    final body = Semantics(
      label:
          '$name, $words${detail == null ? '' : ', $detail'}${waiting == null || hidden ? '' : ', ${amount(waiting!)} waiting'}',
      button: onTap != null,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(name, style: text.titleSmall)),
              Flexible(
                child: Text(
                  words,
                  style: text.bodySmall,
                  textAlign: TextAlign.end,
                ),
              ),
              if (onTap != null) ...[
                const SizedBox(width: Space.xs),
                Icon(Icons.chevron_right, size: Space.lg, color: c.secondary),
              ],
            ],
          ),
          if (detail != null)
            Text(detail!, style: text.bodySmall?.copyWith(color: c.secondary)),
          if (planned != null) ...[
            const SizedBox(height: Space.xxs),
            SlimBar(
              fraction: planned == BigInt.zero || hidden
                  ? 0
                  : (got * BigInt.from(1000) ~/ planned).toInt() / 1000,
            ),
          ],
          if (waiting != null && !hidden)
            Text(
              '${amount(waiting!)} waiting to be confirmed',
              style: text.bodySmall?.copyWith(color: c.secondary),
            ),
        ],
      ),
    );
    return onTap == null
        ? body
        : InkWell(
            key: key == null
                ? null
                : ValueKey('${(key as ValueKey).value}-open'),
            onTap: onTap,
            borderRadius: BorderRadius.circular(Radii.control),
            child: body,
          );
  }
}

/// "Ana", "Ana and Ben", "Ana, Ben and Cy".
String joinNames(List<String> names) => names.length <= 1
    ? names.join()
    : '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';

/// [part] of [whole] as a percentage to two decimals at most: "50%",
/// "33.33%". Only to be read; nothing is worked out from it.
String percentOf(BigInt part, BigInt whole) {
  if (whole == BigInt.zero) return '—';
  final hundredths = part * BigInt.from(10000) ~/ whole;
  final whole0 = hundredths ~/ BigInt.from(100);
  final rest = (hundredths % BigInt.from(100)).toInt();
  return rest == 0
      ? '$whole0%'
      : '$whole0.${rest.toString().padLeft(2, '0').replaceFirst(RegExp(r'0$'), '')}%';
}
