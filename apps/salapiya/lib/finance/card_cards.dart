import 'package:flutter/material.dart';

import '../app/overview_cards.dart' show Amount, civilLabel, duePill;
import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../local/finance_domain.dart';
import 'card_data.dart';
import 'credit_data.dart';
import 'debt_cards.dart' show civilMonth, dueWhen;
import '../shared/group_plan_money.dart' show PlanMonth;
import 'finance_screen.dart' show formTitles;
import 'money_data.dart';
import 'money_formulas.dart';

/// Cards cards (Chat 9). Each shows values it is given; the screens read the
/// source and `card_data.dart` derives the rest.

/// What a card's table row says about its credit, in words.
String creditLine(CardRow c, Amount amount, {required bool hidden}) =>
    c.limit == null
    ? 'No limit recorded'
    : c.over > BigInt.zero
    ? (hidden ? 'Over the limit' : 'Over the limit by ${amount(c.over)}')
    : c.usedBasisPoints == null
    ? 'No limit recorded'
    : '${percentLabel(c.usedBasisPoints!)} used';

/// A due row's details. How far off it is only matters when it's close, so
/// later rows stay on one line.
String dueDetail(CardDue d) => detailLine([
  d.kind,
  civilLabel(d.item.date),
  if (d.item.days <= debtDueSoonDays) dueWhen(d.item.days),
]);

/// Pay ‹month› (16.7, R20): Log a card payment filled in with the month's
/// account, what's left of it and the month it pays, under its own title.
void payMonth(MoneyActions actions, CreditAccount a, String today) {
  final m = a.next;
  if (m == null) {
    return actions.form(
      'cardPayment',
      formTitles['cardPayment']!,
      initial: {'card': a.card.id},
    );
  }
  // The form says what it records: the month's payment (§7).
  final title = '${monthName(m.month, today)}’s payment · ${a.name}';
  actions.form(
    'cardPayment',
    title,
    initial: {
      'card': a.card.id,
      'amount': phpDecimal(m.left),
      'month': m.month.key,
      'name': title,
    },
  );
}

/// A row's button (16.7 review, picked 30 November): "Pay", the month in its
/// row. An exception to §7's no-Pay-on-buttons rule; the form it opens says
/// it logs the month's payment.
String payShort(PlanMonth m) => 'Pay';

/// "Pay December": the account page's button.
String payLabel(PlanMonth m, String today) => 'Pay ${monthName(m, today)}';

/// Opens Log a card payment, with what's left when it's known.
void logCardPayment(
  MoneyActions actions,
  LocalSnapshot s,
  String card, {
  BigInt? left,
}) => actions.form(
  'cardPayment',
  formTitles['cardPayment']!,
  initial: {
    'card': cardRecord(s, card)?.id ?? card,
    if (left != null) 'amount': phpDecimal(left),
  },
);

/// Every card and pay-later account as one table (16.7, picked 29
/// November): its kind, the month it's working through, how much credit is
/// used and what's owed, with Pay ‹month› on each row with a month due,
/// closing with the total.
class YourCardsCard extends StatelessWidget {
  const YourCardsCard({
    super.key,
    required this.summary,
    required this.accounts,
    required this.today,
    required this.amount,
    required this.available,
    required this.hidden,
    required this.onOpen,
    required this.onAdd,
    required this.onPay,
    this.corner,
  });
  final CardsSummary summary;

  /// Each card's and pay-later account's months.
  final List<CreditAccount> accounts;
  final String today;
  final Amount amount;
  final bool available, hidden;
  final ValueChanged<String> onOpen;
  final VoidCallback onAdd;
  final ValueChanged<CreditAccount> onPay;
  final Widget? corner;

  AppTableRow row(BuildContext context, CardRow card) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: c.secondary);
    final account = accounts.where((a) => a.id == card.id).firstOrNull;
    final next = account?.next;
    final later = isPayLater(card.card);
    final kind = later ? 'Pay later' : 'Card';
    final owed = amount(card.owed);
    final open = card.available == null ? '—' : amount(card.available!);
    final credit = creditLine(card, amount, hidden: hidden);
    final over = card.over > BigInt.zero;
    final status = next == null ? null : debtDueStatus(next.due, today);
    final when = next == null
        ? 'Nothing due'
        : '${monthName(next.month, today)} · due ${civilLabel(next.due)}';
    final pay = next == null || account == null
        ? null
        : CompactForm(
            child: AppButton.secondary(
              payShort(next.month),
              key: ValueKey('card-pay-${card.id}'),
              onPressed: () => onPay(account),
            ),
          );
    return AppTableRow(
      id: 'card-${card.id}',
      spoken: [
        card.name,
        kind,
        card.issuer,
        when,
        if (!hidden && next != null) 'Due ${amount(next.left)}',
        if (!hidden) credit,
        'You owe $owed',
      ].join(', '),
      onTap: () => onOpen(card.id),
      // Centred in its own column (my review, 30 November); the table puts
      // an action at the column's end, so it fills the column.
      action: pay == null
          ? const SizedBox.shrink()
          : SizedBox(
              width: dateColumn * MediaQuery.textScalerOf(context).scale(1),
              child: Center(child: pay),
            ),
      cells: [
        Row(
          children: [
            Icon(
              later ? Icons.shopping_bag_outlined : Icons.credit_card_outlined,
              size: Space.lg,
              color: c.secondary,
            ),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(card.name, style: text.titleSmall),
                  if (card.issuer.isNotEmpty && card.issuer != card.name)
                    Text(card.issuer, style: muted),
                ],
              ),
            ),
          ],
        ),
        Text(kind, style: text.bodySmall),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(when, style: text.bodySmall),
            if (status != null) ...[
              const SizedBox(height: Space.xxs),
              duePill(status),
            ],
          ],
        ),
        if (!hidden)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (card.usedBasisPoints != null) ...[
                SlimBar(
                  fraction: card.usedBasisPoints! / 10000,
                  color: over ? c.tone(NoticeTone.warning).$1 : null,
                ),
                const SizedBox(height: Space.xxs),
              ],
              Text(credit, style: muted),
              if (card.available != null) Text('Available $open', style: muted),
              if (card.credit > BigInt.zero)
                Text(
                  'Card credit ${amount(card.credit)}',
                  key: ValueKey('card-credit-${card.id}'),
                  style: muted,
                ),
            ],
          ),
      ],
      money: [next == null ? '—' : amount(next.left), owed],
      // A phone's row (my review, 30 November): Pay in its ⋯, where the
      // chevron was, so the row stays one block.
      narrow: KeyedSubtree(
        key: ValueKey('row-card-${card.id}'),
        child: RowWithMenu(
          row: AdaptiveRow(
            leading: later
                ? Icons.shopping_bag_outlined
                : Icons.credit_card_outlined,
            title: '${card.name} · $kind',
            subtitle: detailLine([
              if (next == null)
                'Nothing due'
              else if (hidden)
                '${monthName(next.month, today)} due ${civilLabel(next.due)}'
              else
                '${next.month.label.substring(0, 3)} ${amount(next.left)} due ${civilLabel(next.due)}',
              if (!hidden && card.hasLimit) credit,
              if (!hidden && card.credit > BigInt.zero)
                'Card credit ${amount(card.credit)}',
            ]),
            trailing: MoneyAmount(owed),
            onTap: () => onOpen(card.id),
          ),
          menu: next == null || account == null
              ? null
              : RowMenu(
                  key: ValueKey('card-menu-narrow-${card.id}'),
                  items: [
                    MenuItemButton(
                      key: ValueKey('card-pay-narrow-${card.id}'),
                      leadingIcon: const Icon(Icons.payments_outlined),
                      onPressed: () => onPay(account),
                      child: Text(payLabel(next.month, today)),
                    ),
                    MenuItemButton(
                      leadingIcon: const Icon(Icons.open_in_new),
                      onPressed: () => onOpen(card.id),
                      child: const Text('Open'),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  /// Credit debt under the table. On a phone it lines up with the rows, as
  /// Money's totals do: the label with the names, the amount with the
  /// amounts, clear of the ⋯ (Releasing 0.9's spacing pass).
  Widget total(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final figures = LabelAmount(
      // One line wherever "Credit debt" fits beside its amount, as Money's
      // Credit debt row; it stacks only when large text leaves the label no
      // room (0.9).
      stackBelow:
          titleBase +
          Space.md +
          moneyColumnWidth(context, [amount(summary.owed)]) /
              MediaQuery.textScalerOf(context).scale(1),
      label: Text('Credit debt', style: text.titleSmall),
      amount: MoneyAmount(amount(summary.owed)),
    );
    if (isDesktop(context)) {
      return Padding(
        key: const ValueKey('cards-total'),
        padding: const EdgeInsets.symmetric(
          horizontal: Space.sm,
          vertical: Space.xs,
        ),
        child: figures,
      );
    }
    final size = ListRow.leadingSize(context);
    return Padding(
      key: const ValueKey('cards-total'),
      padding: const EdgeInsets.symmetric(
        horizontal: ListRow.horizontalPadding,
        vertical: Space.sm,
      ),
      child: Row(
        children: [
          SizedBox(width: size),
          const SizedBox(width: ListRow.leadingGap),
          Expanded(child: figures),
          const SizedBox(width: Space.sm),
          SizedBox(width: size),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final used = summary.usedBasisPoints;
    return OverviewCard(
      title: 'Your credit',
      caption: 'Cards and pay later · not counted in Available money',
      info: () => showFormulas(
        context,
        title: 'Your credit',
        hidden: hidden,
        unavailable: !available,
        lines: [
          ...cardDebtFormulas(
            amount,
            owed: [for (final c in summary.cards) c.owed],
            total: summary.owed,
            credit: summary.credit,
          ),
          if (summary.limited.isNotEmpty) ...cardCreditLines(amount, summary),
        ],
      ),
      stackBelow: Space.xxxl * 10,
      corner: corner,
      trailing: available
          ? CardLink(
              'Add a card',
              key: const ValueKey('cards-add'),
              icon: Icons.add,
              onPressed: onAdd,
            )
          : null,
      child: !available
          ? const NotAvailable('Cards show once your records are complete.')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppTable(
                  key: const ValueKey('cards-table'),
                  columns: [
                    (label: 'Account', flex: 3, width: null),
                    (label: 'Kind', flex: 1, width: null),
                    (label: 'Next month', flex: 2, width: null),
                    if (!hidden) (label: 'Credit used', flex: 2, width: null),
                  ],
                  moneyColumns: const ['Due', 'What you owe'],
                  actionSlot:
                      dateColumn * MediaQuery.textScalerOf(context).scale(1),
                  rows: [for (final card in summary.cards) row(context, card)],
                ),
                Divider(height: 1, color: c.divider),
                total(context),
                if (!hidden) ...[
                  const SizedBox(height: Space.sm),
                  StatStrip(
                    key: const ValueKey('cards-stats'),
                    stats: [
                      (
                        label: 'Credit used',
                        value: used == null ? '—' : percentLabel(used),
                        detail: 'Of your limits',
                      ),
                      (
                        label: 'Available credit',
                        value: summary.limited.isEmpty
                            ? '—'
                            : amount(summary.available),
                        detail: 'Not money you have',
                      ),
                      (
                        label: 'Card credit',
                        value: amount(summary.credit),
                        detail: 'Not money you have',
                      ),
                    ],
                  ),
                ],
              ],
            ),
    );
  }
}

/// Open statements and installments, overdue first, each with Log payment.
/// Their amounts are never added up: they can overlap.
class CardDuesCard extends StatelessWidget {
  const CardDuesCard({
    super.key,
    required this.dues,
    required this.amount,
    required this.available,
    required this.onLog,
    required this.onOpen,
    required this.onAll,
    this.shown = 5,
  });
  final List<CardDue> dues;
  final Amount amount;
  final bool available;
  final ValueChanged<CardDue> onLog, onOpen;

  /// Opens every row, when they don't all fit.
  final VoidCallback onAll;
  final int shown;

  @override
  Widget build(BuildContext context) {
    final rows = dues.take(shown).toList();
    final left = dues.length - rows.length;
    return OverviewCard(
      title: 'Due next',
      caption: 'Statements and installments can overlap',
      child: !available
          ? const NotAvailable('Dues show once your records are complete.')
          : rows.isEmpty
          ? const EmptyState(
              icon: Icons.event_available_outlined,
              title: 'Nothing due on your cards',
              message: 'Statements you add show here until they’re paid.',
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListGroup(
                  leading: true,
                  children: [
                    for (final d in rows)
                      AdaptiveRow(
                        key: ValueKey('card-due-${d.id}'),
                        leading: d.statement
                            ? Icons.credit_card_outlined
                            : Icons.credit_score_outlined,
                        title: d.name,
                        subtitle: dueDetail(d),
                        // The amount over Log payment, the pair one target,
                        // as a debt's payments (Releasing 0.9's spacing
                        // pass); the overdue pill goes where a row's pill
                        // goes.
                        trailing: AmountOverLink(
                          key: ValueKey('card-log-${d.id}'),
                          amount: MoneyAmount(amount(d.item.amount)),
                          label: 'Log payment',
                          onPressed: () => onLog(d),
                        ),
                        pill: d.item.days < 0 ? duePill(d.item.status) : null,
                        onTap: () => onOpen(d),
                      ),
                  ],
                ),
                ListEnd(
                  key: const ValueKey('card-dues-end'),
                  label: left > 0
                      ? '$left more on your cards'
                      : 'That’s everything',
                  onPressed: left > 0 ? onAll : null,
                ),
              ],
            ),
    );
  }
}

/// Card debt as a filled line, with where it stands and has been.
class CardDebtCard extends StatelessWidget {
  const CardDebtCard({
    super.key,
    required this.months,
    required this.amount,
    required this.available,
    required this.hidden,
  });
  final List<(String, BigInt)> months;
  final Amount amount;
  final bool available, hidden;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final values = [for (final m in months) m.$2];
    final high = values.reduce((a, b) => b > a ? b : a);
    final before = months.length > 1 ? months[months.length - 2] : months.last;
    final change = months.last.$2 - before.$2;
    String label(String date) =>
        date == months.last.$1 ? 'Today' : civilMonth(date);
    return OverviewCard(
      title: 'Credit debt over time',
      caption: 'Month ends, then today',
      info: () => showFormulas(
        context,
        title: 'Credit debt over time',
        hidden: hidden,
        unavailable: !available,
        lines: monthLineFormulas(
          amount,
          what: 'every card’s debt',
          now: months.last.$2,
          before: before.$2,
          beforeLabel: civilMonth(before.$1),
          high: high,
        ),
      ),
      centered: true,
      child: !available
          ? const NotAvailable('Charts show once your records are complete.')
          : hidden
          ? const AmountsHidden()
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OverviewLineChart(
                  lines: [
                    (
                      values: values,
                      color: c.chartSeries.first,
                      dashed: false,
                      fill: true,
                    ),
                  ],
                  label: (i) => i < months.length ? label(months[i].$1) : null,
                  tooltip: (_, i) =>
                      '${label(months[i].$1)}\n${amount(months[i].$2)}',
                  semanticsLabel:
                      'Credit debt over ${months.length} points. From ${amount(values.first)} to ${amount(values.last)}. Highest ${amount(high)}.',
                ),
                const SizedBox(height: Space.md),
                StatStrip(
                  stats: [
                    (
                      label: 'Today',
                      value: amount(months.last.$2),
                      detail: null,
                    ),
                    (
                      label: 'Since end of ${civilMonth(before.$1)}',
                      value: change > BigInt.zero
                          ? '+${amount(change)}'
                          : amount(change),
                      detail: change > BigInt.zero
                          ? 'Added'
                          : change < BigInt.zero
                          ? 'Paid down'
                          : 'No change',
                    ),
                    (label: 'Highest', value: amount(high), detail: null),
                  ],
                ),
                const SizedBox(height: Space.lg),
                ChartValues(
                  rows: [for (final m in months) (label(m.$1), amount(m.$2))],
                ),
              ],
            ),
    );
  }
}

/// How it's worked out for the cards' totals (14.5), from [summary]'s rows.
List<FormulaLine> cardCreditLines(Amount amount, CardsSummary summary) =>
    creditFormulas(
      amount,
      limited: [
        for (final c in summary.limited)
          (c.name, c.limit!, c.owed, c.available!),
      ],
      available: summary.available,
      usedBasisPoints: summary.usedBasisPoints,
      credit: summary.credit,
    );

List<FormulaLine> cardStillDueLines(Amount amount, CardsSummary summary) =>
    stillDueFormulas(amount, [
      for (final c in summary.cards)
        if (c.newest case final n?) (c.name, n.balance, n.paid, n.stillDue),
    ]);

/// What needs the user on the cards. The screen leaves it out when empty.
class CardTasksCard extends StatelessWidget {
  const CardTasksCard({super.key, required this.tasks, required this.onOpen});
  final List<CardTask> tasks;
  final ValueChanged<CardTask> onOpen;
  @override
  Widget build(BuildContext context) => OverviewCard(
    title: 'Needs your attention',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListGroup(
          leading: true,
          children: [
            for (final t in tasks)
              AdaptiveRow(
                key: ValueKey('card-task-${t.need.name}-${t.id}'),
                leading: switch (t.need) {
                  CardNeed.difference => Icons.rule,
                  CardNeed.unmatched => Icons.link_off,
                  CardNeed.overLimit => Icons.warning_amber_rounded,
                  CardNeed.cardCredit => Icons.savings_outlined,
                  CardNeed.pending => Icons.hourglass_empty,
                },
                title: t.title,
                subtitle: t.subtitle,
                onTap: () => onOpen(t),
              ),
          ],
        ),
        const ListEnd(key: ValueKey('card-tasks-end')),
      ],
    ),
  );
}
