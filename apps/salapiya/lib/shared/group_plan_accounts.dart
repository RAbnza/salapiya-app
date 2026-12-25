import 'package:flutter/material.dart';

import '../app/overview_cards.dart' show duePill;
import '../design_system/kit/kit.dart';
import '../finance/credit_data.dart' show payLaterProviders;
import '../finance/debt_cards.dart' show civilDay;
import '../design_system/theme.dart';
import '../life/groceries_data.dart' show priceCentavos;
import '../lists/list_model.dart';
import '../local/finance_domain.dart'
    show DebtDueStatus, LocalRuleException, debtDueStatus, phpDecimal, sumMinor;
import 'group_formulas.dart';
import 'group_plan_data.dart';
import 'group_plan_money.dart';
import 'group_tool_forms.dart';
import 'group_tools.dart';
import 'shared_data.dart';
import 'shared_domain.dart';

/// Plans paid over time (0.8, rule R17), on a plan's page: the payment
/// accounts and loans its purchases go on, each month's installment ticked
/// Paid, and the forms behind them. Admins set accounts up; an admin, a
/// keeper or the holder ticks a month. Nothing here posts money: a ticked
/// month becomes an expense only when it's added as spent from the plan.

/// What a plan's money side reads, gathered once for the page, the pledge
/// page and the report.
class PlanMoney {
  PlanMoney._({
    required this.plan,
    required this.start,
    required this.today,
    required this.accounts,
    required this.cash,
    required this.items,
    required this.pledgeItems,
    required this.people,
    required this.names,
    required this.bills,
    required this.logged,
  });

  factory PlanMoney.of({
    required GroupToolsSource tools,
    required SharedGroup group,
    required GroupPlan plan,
    required String? me,
    required String today,
    PlanFigures? figures,
  }) {
    final start = PlanMonth.parse(plan.start) ?? PlanMonth.of(DateTime.now());
    final docs = tools.planAccounts(plan.id);
    final all = [for (final d in docs) PlanAccount(d, tools.items(d.id))];
    final items = [
      for (final l in tools.things)
        if (l.plan == plan.id)
          for (final i in l.items) PlanItem(i, start: start),
    ];
    final pledgeItems = tools.pledges(plan.id);
    // The plan's people: those with a planned share, in their saved order;
    // with none decided, the people with a pledge, then everyone active.
    final stored = [
      for (final p in plan.stored.keys)
        if (group.people.containsKey(p)) p,
    ];
    final people = stored.isNotEmpty
        ? stored
        : [
            for (final p in group.people.keys)
              if (pledgeItems.containsKey(p) ||
                  (pledgeItems.isEmpty && group.active(p)))
                p,
          ];
    final names = {
      for (final p in group.people.keys) p: personLabel(group, p, me),
    };
    // Tagged expenses: a ticked month's is counted by its account, so it's
    // left out of Cash; the rest are spent in cash in their month.
    // An account merged into another (16.7) is archived with its ticks,
    // which still say their expenses are counted by an account.
    final ticked = {
      for (final d in tools.docs('groupPlanAccount', archived: true))
        if (d.fields['plan'] == plan.id)
          for (final t in tools.items(d.id))
            if (!t.deleted && (t.fields['bill'] ?? '').isNotEmpty)
              t.fields['bill']!,
    };
    final bills = <({String id, String name, PlanMonth month, BigInt amount})>[
      for (final id in figures?.spentBills ?? const <String>[])
        if (!ticked.contains(id))
          if (PlanMonth.parse(group.revision(id)['date'] as String? ?? '')
              case final m?)
            (
              id: id,
              name: group.revision(id)['name'] as String? ?? 'Expense',
              month: m,
              amount:
                  sharedMinor(group.revision(id)['total']) -
                  sumMinor(
                    (group.bills[id]['refunds'] as List).map(
                      (x) => sharedMinor(x['total']),
                    ),
                  ),
            ),
    ];
    // What each person has logged for the plan, by month (16.5 review):
    // confirmed contributions by their sender, and keepers' own.
    final logged = <String, Map<PlanMonth, BigInt>>{};
    void log(String who, String date, BigInt amount) {
      final m = PlanMonth.parse(date);
      if (m == null) return;
      final row = logged[who] ??= {};
      row[m] = (row[m] ?? BigInt.zero) + amount;
    }

    for (final s in group.settlements.values) {
      if (s['plan'] != plan.id || s['state'] != 'confirmed') continue;
      log(
        s['sender'] as String,
        s['date'] as String? ?? '',
        sharedMinor(s['amount']),
      );
    }
    for (final d in tools.docs('groupPlanOwn', archived: true)) {
      if (d.fields['plan'] != plan.id) continue;
      for (final i in tools.items(d.id)) {
        if (i.deleted) continue;
        final who = group.participant(i.createdBy ?? '');
        final v = priceCentavos(i.fields['amount'] ?? '');
        if (who == null || v == null || !plan.keepers.contains(who)) continue;
        log(who, i.fields['date'] ?? '', v);
      }
    }
    return PlanMoney._(
      plan: plan,
      start: start,
      today: PlanMonth.parse(today) ?? PlanMonth.of(DateTime.now()),
      accounts: [
        for (final a in all)
          if (!a.cash) a,
      ],
      cash: all.where((a) => a.cash).lastOrNull,
      items: items,
      pledgeItems: pledgeItems,
      people: people,
      names: names,
      bills: bills,
      logged: logged,
    );
  }

  final GroupPlan plan;
  final PlanMonth start, today;

  /// Cards, buy-now-pay-later and installment accounts, and loans.
  final List<PlanAccount> accounts;

  /// The Cash row, which only holds Cash's budget.
  final PlanAccount? cash;
  final List<PlanItem> items;
  final Map<String, ListItem> pledgeItems;
  final List<String> people;
  final Map<String, String> names;
  final List<({String id, String name, PlanMonth month, BigInt amount})> bills;

  /// What each person has logged, by month.
  final Map<String, Map<PlanMonth, BigInt>> logged;

  List<PlanAccount> get loans => [
    for (final a in accounts)
      if (a.loan) a,
  ];
  List<PlanAccount> get paying => [
    for (final a in accounts)
      if (!a.loan) a,
  ];
  PlanAccount? account(String id) =>
      accounts.where((a) => a.id == id).firstOrNull;

  /// Each person's pledge month table.
  Map<String, Map<PlanMonth, BigInt>> get pledges => {
    for (final e in pledgeItems.entries)
      e.key: parseSchedule(e.value.fields['schedule'] ?? ''),
  };

  /// Shares to split by: null while they're equal or not decided.
  Map<String, BigInt>? get weights =>
      plan.mode == ShareMode.equal || plan.undecided ? null : plan.shares;

  PlanMoneyInput get input {
    final billed = {for (final b in bills) b.id};
    return PlanMoneyInput(
      start: start,
      people: people,
      shares: plan.undecided ? const {} : (plan.shares ?? const {}),
      weights: weights,
      accounts: accounts,
      // A bought item that was added as an expense is counted by that
      // expense, in its month.
      items: [
        for (final i in items)
          if (!(i.account.isEmpty && billed.contains(i.bill))) i,
      ],
      // A pledge table where there is one; what's logged where there isn't.
      pledges: {
        for (final p in people)
          if (pledgeItems.containsKey(p))
            p: pledges[p]!
          else if (logged[p] != null)
            p: logged[p]!,
      },
      logged: {
        for (final p in people)
          if (!pledgeItems.containsKey(p) && logged[p] != null) p,
      },
      cashBills: bills,
      names: names,
    );
  }

  MonthlyReport get report => monthlyReport(input);

  /// Each person's share of the loans' payments, by month.
  Map<String, Map<PlanMonth, BigInt>> get loanParts => loanShares(input);

  /// Whether the plan has anything paid over time to report.
  bool get any =>
      accounts.isNotEmpty ||
      pledgeItems.isNotEmpty ||
      items.any((i) => i.account.isNotEmpty);

  /// What an account's items come to in [m], or a loan's payment.
  BigInt monthOf(PlanAccount a, PlanMonth m) {
    if (a.loan) return LoanFigures.of(a)?.payments[m] ?? BigInt.zero;
    return sumMinor([
      for (final i in items)
        if (i.account == a.id && i.counts && i.everyone)
          i.schedule[m] ?? BigInt.zero,
    ]);
  }

  /// The months an account has payments in, in order.
  List<PlanMonth> monthsOf(PlanAccount a) {
    if (a.loan) {
      return LoanFigures.of(a)?.payments.keys.toList() ?? const [];
    }
    return ({
      for (final i in items)
        if (i.account == a.id && i.counts && i.everyone) ...i.schedule.keys,
    }.toList()..sort());
  }

  int itemsOn(PlanAccount a) => [
    for (final i in items)
      if (i.account == a.id && i.chosen) i,
  ].length;

  /// The loans' amounts by the keeper who has the money: what Who keeps the
  /// money counts as received (R17).
  Map<String, BigInt> get loanKept {
    final out = <String, BigInt>{};
    for (final a in loans) {
      final amount = LoanFigures.of(a)?.amount;
      if (a.keeper.isEmpty || amount == null) continue;
      out[a.keeper] = (out[a.keeper] ?? BigInt.zero) + amount;
    }
    return out;
  }

  String title(PlanAccount a) =>
      a.name.isNotEmpty ? a.name : (a.loan ? 'Loan' : a.type.label);
  String holder(PlanAccount a) =>
      a.holder.isEmpty ? '' : (names[a.holder] ?? 'Someone');
}

/// Payment accounts (R17), on a plan's page: Cash and each account and loan
/// with what it comes to this month, and its Paid tick.
class PlanAccountsCard extends StatelessWidget {
  const PlanAccountsCard({
    super.key,
    required this.flows,
    required this.money,
    required this.source,
  });
  final GroupToolFlows flows;
  final PlanMoney money;
  final SharedSource source;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final s = source, m = money, plan = m.plan;
    final rights = flows.rights;
    final edit = rights.admin && !plan.archived;
    final now = m.today;
    // With amounts hidden this reads "Amount hidden", like every amount.
    String shown(BigInt v) => s.amount(v);
    final report = m.report;
    final cashNow = report.columns.contains(now)
        ? report.spending.first.at(report.columns.indexOf(now))
        : BigInt.zero;
    final cashItems = [
      for (final i in m.items)
        if (i.chosen && (i.account.isEmpty || m.account(i.account) == null)) i,
    ].length;

    Widget tick(PlanAccount a) {
      final due = m.monthOf(a, now);
      final may =
          rights.tick(plan.keepers, a.holder) &&
          !plan.archived &&
          due > BigInt.zero;
      return Tooltip(
        message: a.paid(now) ? 'Paid' : 'Not paid yet',
        child: Checkbox(
          key: ValueKey('plan-account-paid-${a.id}'),
          value: a.paid(now),
          semanticLabel: '${m.title(a)}, ${now.label}, paid',
          onChanged: may
              ? (v) => tickMonth(context, flows, m, a, now, v ?? false)
              : null,
        ),
      );
    }

    AppTableRow row(PlanAccount a) {
      final due = m.monthOf(a, now);
      final loan = LoanFigures.of(a);
      final detail = a.loan
          ? (loan == null
                ? 'Not set up yet'
                : '${loan.months} months from ${loan.first.label}')
          : '${m.itemsOn(a)} ${m.itemsOn(a) == 1 ? 'item' : 'items'}';
      // Late by its bill day (16.7 review), not only once the month is over.
      final late = [
        for (final x in m.monthsOf(a))
          if (x < now && !a.paid(x)) x,
      ];
      final notes = [
        if (late.isNotEmpty)
          '${late.length} earlier ${late.length == 1 ? 'month' : 'months'} not ticked',
      ];
      final dueNow = due > BigInt.zero && !a.paid(now) ? a.dueOn(now) : null;
      final dueLine = dueNow == null
          ? null
          : '${now.label.substring(0, 3)} · due ${civilDay(dueNow)}';
      final dueStatus = dueNow == null ? null : debtDueStatus(dueNow, s.today);
      void open() => showAccountMonths(context, flows, m, a);
      return AppTableRow(
        id: 'account-${a.id}',
        money: [shown(due)],
        spoken: [
          m.title(a),
          if (m.holder(a).isNotEmpty) m.holder(a),
          detail,
          '${now.label} ${shown(due)}',
          if (a.paid(now)) 'paid',
          ...notes,
        ].join(', '),
        onTap: open,
        action: tick(a),
        cells: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(m.title(a), style: text.titleSmall),
              for (final n in notes)
                Text(
                  n,
                  style: text.bodySmall?.copyWith(
                    color: c.tone(NoticeTone.error).$1,
                  ),
                ),
            ],
          ),
          Text(m.holder(a), style: text.bodyMedium),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(detail, style: text.bodySmall?.copyWith(color: c.secondary)),
              if (dueLine != null) Text(dueLine, style: text.bodySmall),
              if (dueStatus != null) ...[
                const SizedBox(height: Space.xxs),
                duePill(dueStatus),
              ],
            ],
          ),
        ],
        narrow: CheckRow(
          key: ValueKey('plan-account-${a.id}'),
          title: m.title(a),
          checked: a.paid(now),
          checkKey: ValueKey('plan-account-tick-${a.id}'),
          checkLabel: '${now.label} paid',
          onChanged:
              rights.tick(plan.keepers, a.holder) &&
                  !plan.archived &&
                  due > BigInt.zero
              ? (v) => tickMonth(context, flows, m, a, now, v)
              : null,
          subtitle: detailLine([
            if (m.holder(a).isNotEmpty) m.holder(a),
            detail,
            ?dueLine,
            if (dueStatus != null && dueStatus != DebtDueStatus.upcoming)
              dueStatus.label,
            ...notes,
          ]),
          trailing: MoneyAmount(shown(due)),
          onTap: open,
        ),
      );
    }

    final cashRow = AppTableRow(
      id: 'account-cash',
      money: [shown(cashNow)],
      spoken:
          'Cash, the plan’s own money, $cashItems items, ${now.label} ${shown(cashNow)}',
      onTap: edit ? () => cashBudgetForm(context, flows, m) : null,
      action: const SizedBox.shrink(),
      cells: [
        Text('Cash', style: text.titleSmall),
        Text('The plan’s money', style: text.bodyMedium),
        Text(
          '$cashItems ${cashItems == 1 ? 'item' : 'items'}',
          style: text.bodySmall?.copyWith(color: c.secondary),
        ),
      ],
      narrow: AdaptiveRow(
        key: const ValueKey('plan-account-cash'),
        title: 'Cash',
        amountUp: true,
        subtitle: detailLine([
          'The plan’s money',
          '$cashItems ${cashItems == 1 ? 'item' : 'items'}',
        ]),
        trailing: MoneyAmount(shown(cashNow)),
        onTap: edit ? () => cashBudgetForm(context, flows, m) : null,
      ),
    );
    return OverviewCard(
      key: const ValueKey('plan-accounts'),
      title: 'Payment accounts',
      info: m.accounts.isEmpty
          ? null
          : () => showFormulas(
              context,
              title: 'Payment accounts',
              hidden: s.hidden,
              lines: accountFormulas(s.amount, now.label, [
                for (final a in m.accounts)
                  (
                    m.title(a),
                    a.loan
                        ? [m.monthOf(a, now)]
                        : [
                            for (final i in m.items)
                              if (i.account == a.id &&
                                  i.counts &&
                                  i.everyone &&
                                  i.schedule[now] != null)
                                i.schedule[now]!,
                          ],
                    m.monthOf(a, now),
                  ),
              ]),
            ),
      caption:
          '${now.label} · ${monthNumber(now, m.start)} · from ${m.start.label}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTable(
            key: const ValueKey('plan-accounts-table'),
            columns: const [
              (label: 'Account', flex: 3, width: null),
              (label: 'Holder', flex: 2, width: null),
              (label: 'Items', flex: 2, width: null),
            ],
            moneyColumns: [now.label],
            actionLabel: 'Paid',
            rows: [cashRow, for (final a in m.accounts) row(a)],
          ),
          if (m.accounts.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: Space.xs),
              child: Text(
                'Everything is in cash so far. Add the cards, buy-now-pay-later and installment accounts the plan’s purchases go on, or a loan.',
                style: text.bodySmall?.copyWith(color: c.secondary),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(top: Space.xs),
              child: Text(
                'Tick a month once the keeper has handed its installment over. Tap a row for every month.',
                style: text.bodySmall?.copyWith(color: c.secondary),
              ),
            ),
          // Per-term accounts that look like one (16.7, picked 29 November).
          if (edit)
            for (final g in mergeGroups(m)) ...[
              const SizedBox(height: Space.sm),
              InlineNotice(
                key: ValueKey('plan-merge-${g.first.id}'),
                '${_names([for (final a in g) m.title(a)])} look like one account.',
                action: AppButton.secondary(
                  'Merge',
                  key: ValueKey('plan-merge-open-${g.first.id}'),
                  onPressed: () => mergeForm(context, flows, m, g),
                ),
              ),
            ],
          if (edit) ...[
            const SizedBox(height: Space.sm),
            AppButton.secondary(
              'Add an account',
              key: const ValueKey('plan-account-add'),
              icon: Icons.credit_card_outlined,
              expand: true,
              onPressed: () => accountForm(context, flows, m),
            ),
            const SizedBox(height: Space.sm),
            AppButton.secondary(
              'Add a loan',
              key: const ValueKey('plan-loan-add'),
              icon: Icons.account_balance_outlined,
              expand: true,
              onPressed: () => loanForm(context, flows, m),
            ),
          ],
        ],
      ),
    );
  }
}

/// The people a plan's forms name.
Map<String, String> planPeople(GroupToolFlows flows, String none) =>
    flows.people(none);

/// Add an account or change one (R17): admins only.
Future<void> accountForm(
  BuildContext context,
  GroupToolFlows flows,
  PlanMoney m, {
  PlanAccount? a,
}) => showToolForm(
  context,
  title: a == null ? 'Add an account' : 'Edit account',
  saveLabel: a == null ? 'Add account' : 'Save account',
  values: {
    'type': a?.type.name ?? AccountType.later.name,
    if (a == null) 'terms': '1,3,6,12,24',
    ...?a?.doc.fields,
  },
  fields: [
    PickSpec('type', 'Type', {
      for (final t in AccountType.accounts) t.name: t.label,
    }),
    TextSpec(
      'name',
      'Provider',
      required: true,
      hint: 'Example: SPayLater',
      // The same providers as Add a pay-later account, in a dropdown (my
      // review, 1 December), for a Buy now, pay later account.
      suggestions: (v) =>
          v['type'] == AccountType.later.name ? payLaterProviders : const [],
    ),
    PickSpec('holder', 'Who holds it', planPeople(flows, 'Nobody yet')),
    // When in the month it's due (16.7 review): SPayLater on the 5th.
    const TextSpec(
      'billDay',
      'Bills due on day',
      hint: 'Example: 5',
      helper: 'The day of the month. Leave it blank if it changes.',
    ),
    // Set up once with the months it offers; each item picks its own
    // (16.7, picked 29 November).
    const TermsSpec(
      'terms',
      'Months it offers',
      helper: 'Each item on it picks one. Custom adds another length.',
    ),
    // An account from before keeps its months as its items' default.
    if (a?.months != null)
      const TermSpec(
        'months',
        'Months for its items',
        helper: 'From before months were picked per item. Empty it, or merge.',
      ),
    const AmountSpec(
      'budget',
      'Budget',
      helper: 'Optional. A limit to plan within, such as its credit limit.',
    ),
  ],
  onSave: (v) async {
    final day = (v['billDay'] ?? '').trim();
    final n = int.tryParse(day);
    if (day.isNotEmpty && (n == null || n < 1 || n > 31 || '$n' != day)) {
      throw const LocalRuleException(
        'Enter a day from 1 to 31, or leave it blank.',
      );
    }
    await flows.tools.saveList(
      'groupPlanAccount',
      accountFields({...v, 'billDay': day, 'plan': m.plan.id}),
      was: a?.doc,
    );
  },
  onDelete: a == null ? null : () => flows.tools.deleteList(a.doc),
  deleteLabel: 'Delete account',
);

/// Add a loan or change one (R17): admins only. Its total and interest show
/// as it's typed; nothing is worked out from a rate.
Future<void> loanForm(
  BuildContext context,
  GroupToolFlows flows,
  PlanMoney m, {
  PlanAccount? a,
}) {
  final amount = flows.source.amount;
  final keepers = {
    '': 'Not with a keeper',
    for (final k in m.plan.keepers)
      if (flows.group.active(k)) k: personLabel(flows.group, k, flows.me),
  };
  return showToolForm(
    context,
    title: a == null ? 'Add a loan' : 'Edit loan',
    saveLabel: a == null ? 'Add loan' : 'Save loan',
    values: {
      'received': m.start.day,
      'split': 'equal',
      if (m.plan.keepers.length == 1) 'keeper': m.plan.keepers.single,
      ...?a?.doc.fields,
    },
    fields: [
      const TextSpec(
        'name',
        'Lender',
        required: true,
        hint: 'Example: SB Ready Cash Loan',
      ),
      PickSpec('holder', 'Who borrowed it', planPeople(flows, 'Nobody yet')),
      const AmountSpec('amount', 'Amount borrowed', required: true),
      MonthSpec(
        'received',
        'Received in',
        start: m.start,
        helper: 'It counts as money in that month.',
      ),
      MonthSpec(
        'first',
        'First payment',
        start: m.start,
        none: 'The month after it’s received',
      ),
      const TermSpec('months', 'Months', required: true),
      const AmountSpec(
        'monthly',
        'Monthly payment',
        required: true,
        helper: 'As the lender shows it.',
      ),
      LiveSpec(watch: const ['amount', 'months', 'monthly'], (v) {
        final borrowed = typedAmount(v['amount']);
        final months = int.tryParse(v['months'] ?? '');
        final each = typedAmount(v['monthly']);
        if (borrowed == null || months == null || each == null) return null;
        if (flows.source.hidden) return 'Total and interest show here.';
        final total = each * BigInt.from(months);
        return 'Total ${amount(total)} · Interest and fees ${amount(total - borrowed)}';
      }),
      const PickSpec('split', 'Each month’s payment is split', {
        'equal': 'Equally',
        'shares': 'By planned shares',
      }),
      PickSpec(
        'keeper',
        'Who has the money',
        keepers,
        helper: 'Counted as received by that keeper in Who keeps the money.',
      ),
    ],
    onSave: (v) async {
      for (final k in ['amount', 'monthly']) {
        final x = typedAmount(v[k]);
        if (x == null || x <= BigInt.zero) {
          throw const LocalRuleException(
            'Enter the amount borrowed and the monthly payment, both above zero.',
          );
        }
      }
      await flows.tools.saveList(
        'groupPlanAccount',
        accountFields({...v, 'plan': m.plan.id, 'type': 'loan', 'budget': ''}),
        was: a?.doc,
      );
    },
    onDelete: a == null ? null : () => flows.tools.deleteList(a.doc),
    deleteLabel: 'Delete loan',
  );
}

/// Cash's budget (R17): the Cash row only holds it.
Future<void> cashBudgetForm(
  BuildContext context,
  GroupToolFlows flows,
  PlanMoney m,
) => showToolForm(
  context,
  title: 'Cash budget',
  values: {'budget': m.cash?.doc.fields['budget'] ?? ''},
  fields: const [
    AmountSpec(
      'budget',
      'Budget',
      helper: 'Optional. What the plan means to spend in cash.',
    ),
  ],
  onSave: (v) => flows.tools.saveList(
    'groupPlanAccount',
    accountFields({
      ...?m.cash?.doc.fields,
      'plan': m.plan.id,
      'type': 'cash',
      'name': 'Cash',
      'budget': v['budget'] ?? '',
    }),
    was: m.cash?.doc,
  ),
);

/// Every month of an account or loan (R17): what it comes to and whether
/// it's Paid, ticked here by an admin, a keeper or the holder. Admins edit
/// the account from here.
Future<void> showAccountMonths(
  BuildContext context,
  GroupToolFlows flows,
  PlanMoney m,
  PlanAccount a,
) => showAdaptiveModal<void>(
  context,
  title: m.title(a),
  purpose: ModalPurpose.choice,
  body: ListenableBuilder(
    listenable: flows.tools,
    builder: (context, _) {
      // The account as it is now, after a tick.
      final doc = flows.tools.doc(a.id);
      if (doc == null) return const Text('This account is gone.');
      final fresh = PlanAccount(doc, flows.tools.items(a.id));
      final s = flows.source;
      final text = Theme.of(context).textTheme;
      final c = CraftTheme.of(context);
      final loan = LoanFigures.of(fresh);
      final may = flows.rights.tick(m.plan.keepers, fresh.holder);
      final months = m.monthsOf(fresh);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          DetailText(
            detailLine([
              if (m.holder(fresh).isNotEmpty) 'Held by ${m.holder(fresh)}',
              fresh.type.label,
              if (loan != null && !s.hidden)
                '${s.amount(loan.amount)} borrowed in ${loan.received.label}',
              if (loan != null && !s.hidden)
                'total ${s.amount(loan.total)}, interest and fees ${s.amount(loan.interest)}',
            ]),
            style: text.bodyMedium?.copyWith(color: c.secondary),
          ),
          const SizedBox(height: Space.sm),
          if (months.isEmpty)
            Text(
              'No payments yet. Items paid on this account show their months here.',
              style: text.bodyMedium?.copyWith(color: c.secondary),
            )
          else
            ListGroup(
              children: [
                for (final x in months)
                  CheckRow(
                    key: ValueKey('plan-month-${fresh.id}-${x.key}'),
                    title: x.label,
                    checked: fresh.paid(x),
                    checkLabel: '${x.label} paid',
                    subtitle: detailLine([
                      monthNumber(x, m.start),
                      if (!fresh.loan) 'due ${civilDay(fresh.dueOn(x))}',
                      if (fresh.paid(x)) 'Paid',
                      if (!fresh.paid(x) &&
                          fresh.dueOn(x).compareTo(s.today) < 0)
                        'Not ticked',
                      if (fresh.bill(x).isNotEmpty) 'added as spent',
                    ]),
                    trailing: MoneyAmount(s.amount(m.monthOf(fresh, x))),
                    onChanged: may && !m.plan.archived
                        ? (v) => tickMonth(context, flows, m, fresh, x, v)
                        : null,
                  ),
              ],
            ),
          if (flows.rights.admin &&
              !m.plan.archived &&
              mergeable(m, fresh).isNotEmpty) ...[
            const SizedBox(height: Space.sm),
            AppButton.secondary(
              'Merge with another account',
              key: const ValueKey('plan-account-merge'),
              icon: Icons.merge_type,
              expand: true,
              onPressed: () {
                Navigator.of(context).pop();
                mergeForm(context, flows, m, [fresh], pick: true);
              },
            ),
          ],
          if (flows.rights.admin && !m.plan.archived) ...[
            const SizedBox(height: Space.sm),
            AppButton.secondary(
              fresh.loan ? 'Edit loan' : 'Edit account',
              key: const ValueKey('plan-account-edit'),
              icon: Icons.edit_outlined,
              expand: true,
              onPressed: () {
                Navigator.of(context).pop();
                fresh.loan
                    ? loanForm(context, flows, m, a: fresh)
                    : accountForm(context, flows, m, a: fresh);
              },
            ),
          ],
        ],
      );
    },
  ),
  primary: null,
  secondary: const ModalAction.cancel(label: 'Close'),
);

String _names(List<String> names) => names.length < 2
    ? names.join()
    : '${names.take(names.length - 1).join(', ')} and ${names.last}';

/// Accounts that look like one (16.7, Merge): the same holder and type, and
/// the same provider once their months are left off ("SPayLater 3 months",
/// "SPayLater 12 months"). Loans don't merge.
List<List<PlanAccount>> mergeGroups(PlanMoney m) {
  final groups = <String, List<PlanAccount>>{};
  for (final a in m.paying) {
    final base = accountBase(m.title(a)).toLowerCase();
    if (base.isEmpty) continue;
    (groups['${a.type.name}|${a.holder}|$base'] ??= []).add(a);
  }
  return [
    for (final g in groups.values)
      if (g.length > 1) g,
  ];
}

/// What [a] can merge with: another account of the same holder and type.
List<PlanAccount> mergeable(PlanMoney m, PlanAccount a) => [
  for (final b in m.paying)
    if (b.id != a.id && b.type == a.type && b.holder == a.holder) b,
];

/// Merge (16.7, picked 29 November): one account kept under the name
/// typed, offering the months typed; the others' items move to it with their
/// own months, their ticked months with them, and they're archived, so the
/// report adds up the same. With [pick], the first account is merged with
/// one chosen in the form.
Future<void> mergeForm(
  BuildContext context,
  GroupToolFlows flows,
  PlanMoney m,
  List<PlanAccount> group, {
  bool pick = false,
}) {
  final first = group.first;
  final others = pick ? mergeable(m, first) : group.skip(1).toList();
  List<PlanAccount> chosen(Map<String, String> v) => pick
      ? [first, ?others.where((b) => b.id == v['with']).firstOrNull]
      : group;
  String months(List<PlanAccount> g) => ({
    for (final a in g) ...?a.terms,
    for (final a in g) ?a.months,
  }.toList()..sort()).join(',');
  return showToolForm(
    context,
    title: 'Merge accounts',
    saveLabel: 'Merge accounts',
    values: {
      'name': accountBase(m.title(first)),
      if (pick) 'with': others.first.id,
      'terms': months(pick ? [first, others.first] : group),
    },
    fields: [
      if (pick)
        PickSpec('with', 'Merge with', {
          for (final b in others) b.id: m.title(b),
        }),
      const TextSpec('name', 'Keep as', required: true),
      const TermsSpec(
        'terms',
        'Months it offers',
        helper: 'Each item keeps its own months.',
      ),
      LiveSpec(watch: const [], (v) {
        final g = chosen(v);
        final rest = g.skip(1).map((b) => b.id).toSet();
        final items = m.items.where((i) => rest.contains(i.account)).length;
        final ticked = [
          for (final b in g.skip(1))
            for (final t in b.ticks.values)
              if (t.done) t,
        ].length;
        return '${m.title(g.first)} stays. Moves ${g.length - 1 == 1 ? 'one account’s' : '${g.length - 1} accounts’'} $items ${items == 1 ? 'item' : 'items'} and $ticked ticked ${ticked == 1 ? 'month' : 'months'}. The report stays the same.';
      }),
    ],
    // A refusal shows in the form, so nothing closes on it.
    onSave: (v) => mergeAccounts(
      flows.tools,
      m,
      chosen(v),
      name: v['name']!.trim(),
      terms: v['terms'] ?? '',
    ),
  );
}

/// Merges [accounts] into the first (16.7): every write is one an admin
/// makes anyway, so a merge that stops halfway leaves accounts that still
/// work, and merging again finishes it. Refused while a month is ticked Paid
/// on one and not on another: one month can't be both.
Future<void> mergeAccounts(
  GroupToolsSource tools,
  PlanMoney m,
  List<PlanAccount> accounts, {
  required String name,
  required String terms,
}) async {
  if (accounts.length < 2) return;
  final keep = accounts.first, rest = accounts.skip(1).toList();
  if (rest.any((b) => b.type != keep.type || b.holder != keep.holder)) {
    throw const LocalRuleException(
      'Only accounts of the same kind, held by the same person, merge.',
    );
  }
  final months = {for (final a in accounts) ...a.ticks.keys};
  for (final mo in months) {
    final states = {
      for (final a in accounts)
        if (a.ticks[mo] case final t?) t.done,
    };
    if (states.length > 1) {
      throw LocalRuleException(
        '${mo.label} is ticked Paid on one of these accounts and not on another. Tick or untick it on each first.',
      );
    }
  }
  final taken = {...keep.ticks.keys};
  for (final b in rest) {
    // Each item keeps its own months; only the account it's on changes.
    for (final i in m.items.where((i) => i.account == b.id)) {
      await tools.saveItem(
        i.item.listId,
        thingFields({...i.f, 'account': keep.id}),
        was: i.item,
      );
    }
    for (final e in b.ticks.entries) {
      if (!taken.add(e.key)) continue;
      final bill = e.value.fields['bill'] ?? '';
      await tools.tickMonth(
        tools.doc(keep.id) ?? keep.doc,
        e.value.fields['month']!,
        paid: e.value.done,
        bill: bill.isEmpty ? null : bill,
      );
    }
  }
  final budgets = [for (final a in accounts) ?a.budget];
  await tools.saveList(
    'groupPlanAccount',
    accountFields({
      ...keep.doc.fields,
      'name': name,
      'terms': terms,
      'months': '',
      'budget': budgets.isEmpty ? '' : phpDecimal(sumMinor(budgets)),
    }),
    was: tools.doc(keep.id) ?? keep.doc,
  );
  // Archived, not deleted: their ticks still say which expenses an account
  // counts, so Cash doesn't count them again.
  for (final b in rest) {
    await tools.archive(tools.doc(b.id) ?? b.doc, true);
  }
}

/// Ticks a month Paid or not (R17). Ticking it Paid asks whether to add it
/// as spent from the plan too: one expense paid by a keeper, so Who keeps
/// the money and balances show it handed over; the tick keeps its id, so the
/// report counts it once.
Future<void> tickMonth(
  BuildContext context,
  GroupToolFlows flows,
  PlanMoney m,
  PlanAccount a,
  PlanMonth month,
  bool paid,
) async {
  if (!paid || a.bill(month).isNotEmpty) {
    return flows.run(
      context,
      () => flows.tools.tickMonth(a.doc, month.day, paid: paid),
    );
  }
  final due = m.monthOf(a, month);
  final s = flows.source;
  final spend =
      flows.rights.add && s.connected && due > BigInt.zero && !m.plan.archived;
  final answer = await showAdaptiveModal<String>(
    context,
    title: 'Mark ${month.label} paid?',
    body: Text(
      [
        '${m.title(a)}${m.holder(a).isEmpty ? '' : ' · ${m.holder(a)}'}: '
            '${s.hidden ? 'its installment' : s.amount(due)}.',
        if (spend) 'Add it as spent from the plan too, so Who keeps the money and balances show the keeper handed it over.',
      ].join(' '),
    ),
    primary: ModalAction(
      spend ? 'Mark paid and add as spent' : 'Mark it paid',
      value: spend ? 'spend' : 'tick',
    ),
    extra: spend ? const ModalAction('Only mark it paid', value: 'tick') : null,
  );
  if (!context.mounted || answer == null) return;
  if (answer == 'tick') {
    return flows.run(
      context,
      () => flows.tools.tickMonth(a.doc, month.day, paid: true),
    );
  }
  await flows.spendFromPlan(
    context,
    m.plan,
    name: [
      m.title(a),
      if (m.holder(a).isNotEmpty) m.holder(a),
      month.label,
    ].join(' · '),
    total: due,
    onSaved: (bill) =>
        flows.tools.tickMonth(a.doc, month.day, paid: true, bill: bill),
  );
}

enum BudgetView {
  account('By account'),
  person('By person'),
  line('By line');

  const BudgetView(this.label);
  final String label;
}

/// Budgets (R17, picked 27 November): one card with By account | By person,
/// each row its budget, what's spent (the chosen items' prices) and what's
/// left, below zero in the error tone with an icon. Admins set them.
class PlanBudgetsCard extends StatefulWidget {
  const PlanBudgetsCard({
    super.key,
    required this.flows,
    required this.money,
    required this.source,
  });
  final GroupToolFlows flows;
  final PlanMoney money;
  final SharedSource source;
  @override
  State<PlanBudgetsCard> createState() => _PlanBudgetsCardState();
}

class _PlanBudgetsCardState extends State<PlanBudgetsCard> {
  var view = BudgetView.account;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final s = widget.source, m = widget.money, flows = widget.flows;
    final edit = flows.rights.admin && !m.plan.archived;
    final byAccount = budgetsByAccount(
      [?m.cash, ...m.accounts],
      m.items,
      names: m.names,
    );
    final byPerson = budgetsByPerson(
      m.people,
      m.items,
      everyone: m.plan.budget,
      budgets: m.plan.budgets,
      names: m.names,
    );
    final billed = {for (final i in m.items) i.bill};
    final byLine = budgetsByLine(
      [
        for (final l in m.plan.lines)
          (
            id: l.id,
            name: l.title,
            amount: priceCentavos(l.fields['amount'] ?? '') ?? BigInt.zero,
          ),
      ],
      m.items,
      unlinked: sumMinor([
        for (final b in m.bills)
          if (!billed.contains(b.id)) b.amount,
      ]),
    );
    final lines = switch (view) {
      BudgetView.account => byAccount,
      BudgetView.person => byPerson,
      BudgetView.line => byLine,
    };
    final error = c.tone(NoticeTone.error).$1;
    String? shown(BigInt? v) => s.hidden || v == null ? null : s.amount(v);
    List<String?> figures(BudgetLine l) => [
      l.budget == null ? '—' : shown(l.budget),
      shown(l.spent),
      l.left == null ? '—' : shown(l.left),
    ];
    void open(BudgetLine l) {
      if (!edit) return;
      if (view == BudgetView.line) {
        if (m.plan.lines.where((x) => x.id == l.id).firstOrNull case final x?) {
          flows.line(context, m.plan, line: x);
        }
      } else if (view == BudgetView.person) {
        budgetsForm(context, flows, m);
      } else if (l.id == 'cash') {
        cashBudgetForm(context, flows, m);
      } else if (m.account(l.id) case final a?) {
        accountForm(context, flows, m, a: a);
      }
    }

    AppTableRow row(BudgetLine l) {
      final left = l.left;
      final over = left != null && left.isNegative;
      final fraction = l.budget == null || l.budget! <= BigInt.zero || s.hidden
          ? 0.0
          : ((l.spent * BigInt.from(1000) ~/ l.budget!).toInt() / 1000).clamp(
              0.0,
              1.0,
            );
      return AppTableRow(
        id: 'budget-${l.id}',
        money: figures(l),
        spoken: [
          l.label,
          if (l.sub.isNotEmpty) l.sub,
          'budget ${l.budget == null ? 'not set' : shown(l.budget) ?? 'hidden'}',
          'spent ${shown(l.spent) ?? 'hidden'}',
          if (left != null) 'left ${shown(left) ?? 'hidden'}',
          if (over) 'over budget',
        ].join(', '),
        onTap: edit ? () => open(l) : null,
        cells: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l.label, style: text.titleSmall),
              if (l.sub.isNotEmpty)
                Text(
                  l.sub,
                  style: text.bodySmall?.copyWith(color: c.secondary),
                ),
              if (l.budget != null) ...[
                const SizedBox(height: Space.xs),
                SlimBar(fraction: fraction, color: over ? error : null),
              ],
              if (over)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.error_outline, size: Space.md, color: error),
                    const SizedBox(width: Space.xxs),
                    Text(
                      'Over budget',
                      style: text.bodySmall?.copyWith(color: error),
                    ),
                  ],
                ),
            ],
          ),
        ],
        narrow: AdaptiveRow(
          key: ValueKey('plan-budget-${l.id}'),
          title: l.label,
          amountUp: true,
          status: over ? 'Over budget' : null,
          statusColor: over ? error : null,
          subtitle: s.hidden
              ? null
              : detailLine([
                  if (l.sub.isNotEmpty) l.sub,
                  l.budget == null
                      ? '${s.amount(l.spent)} spent, no budget'
                      : '${s.amount(l.spent)} of ${s.amount(l.budget!)}',
                ]),
          // No budget, so there's nothing left of one.
          trailing: left == null ? null : MoneyAmount(shown(left)),
          onTap: edit ? () => open(l) : null,
        ),
      );
    }

    return OverviewCard(
      key: const ValueKey('plan-budgets'),
      title: 'Budgets',
      info: () => showFormulas(
        context,
        title: 'Budgets',
        hidden: s.hidden,
        lines: budgetFormulas(s.amount, [
          for (final l in lines) (l.label, l.budget, l.spent),
        ]),
      ),
      caption: switch (view) {
        BudgetView.account =>
          'What’s been put on each, at the chosen items’ prices',
        BudgetView.person => 'Everyone’s items, and each person’s own',
        BudgetView.line => 'Planned spending against the chosen items’ prices',
      },
      stackBelow: rowBase * 2,
      trailing: MiniSegmented<BudgetView>(
        key: const ValueKey('plan-budgets-view'),
        label: 'Show',
        options: [for (final v in BudgetView.values) (v, v.label)],
        selected: view,
        onSelected: (v) => setState(() => view = v),
      ),
      child: SwipeChoices<BudgetView>(
        choices: BudgetView.values,
        selected: view,
        onSelected: (v) => setState(() => view = v),
        child: s.hidden
            ? const EmptyState(
                icon: Icons.visibility_off_outlined,
                title: 'Amounts hidden',
                message: 'Show amounts to see the budgets.',
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppTable(
                    key: const ValueKey('plan-budgets-table'),
                    columns: const [
                      (label: 'Budget for', flex: 3, width: null),
                    ],
                    moneyColumns: const ['Budget', 'Spent', 'Left'],
                    equalMoney: true,
                    measure: [
                      for (var i = 0; i < 3; i++)
                        [
                          for (final l in [
                            ...byAccount,
                            ...byPerson,
                            ...byLine,
                          ])
                            figures(l)[i],
                        ],
                    ],
                    rows: [for (final l in lines) row(l)],
                  ),
                  if (edit && view != BudgetView.line) ...[
                    const SizedBox(height: Space.sm),
                    AppButton.secondary(
                      view == BudgetView.account
                          ? 'Set the Cash budget'
                          : 'Set budgets',
                      key: const ValueKey('plan-budgets-set'),
                      icon: Icons.tune,
                      expand: true,
                      onPressed: () => view == BudgetView.person
                          ? budgetsForm(context, flows, m)
                          : cashBudgetForm(context, flows, m),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}

/// Everyone's budget and each person's (R17), on the plan: admins only.
Future<void> budgetsForm(
  BuildContext context,
  GroupToolFlows flows,
  PlanMoney m,
) {
  final plan = m.plan;
  final stored = plan.budgets;
  String text(BigInt? v) => v == null ? '' : _pesos(v);
  return showToolForm(
    context,
    title: 'Budgets',
    values: {
      'everyone': text(plan.budget),
      for (final p in m.people) 'p:$p': text(stored[p]),
    },
    fields: [
      const AmountSpec(
        'everyone',
        'Everyone',
        helper: 'Items for everyone, at their chosen prices.',
      ),
      for (final p in m.people)
        AmountSpec(
          'p:$p',
          m.names[p] ?? 'Someone',
          helper: 'Items for ${m.names[p] ?? 'them'} only.',
        ),
    ],
    onSave: (v) => flows.tools.saveList('groupPlan', {
      ...plan.doc.fields,
      'budget': v['everyone'] ?? '',
      'budgets': writeShares({
        for (final p in m.people)
          if ((v['p:$p'] ?? '').isNotEmpty) p: v['p:$p']!,
      }),
    }, was: plan.doc),
  );
}

String _pesos(BigInt v) {
  final cents = (v % BigInt.from(100)).toInt();
  return '${v ~/ BigInt.from(100)}.${cents.toString().padLeft(2, '0')}';
}
