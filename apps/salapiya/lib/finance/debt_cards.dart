import 'package:flutter/material.dart';

import '../app/overview_cards.dart';
import '../app/overview_data.dart';
import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../local/finance_domain.dart';
import '../p0/exact_money.dart';
import 'credit_data.dart';
import 'debt_data.dart';
import 'debt_formulas.dart';

/// Debts cards (Chat 7). Each card shows values it is given; the screens read
/// the source and `debt_data.dart` derives the rest.

String _plural(int n, String one, [String? many]) =>
    '$n ${n == 1 ? one : many ?? '${one}s'}';

/// "30 Oct 2026", for lists that can span years.
String civilDay(String date) => DateField.format(DateTime.parse(date));

/// "Oct".
String civilMonth(String date) =>
    DateField.monthName(DateTime.parse(date).month);

/// "in 7 days", "today" or "3 days overdue".
String dueWhen(int days) => days < 0
    ? '${_plural(-days, 'day')} overdue'
    : days == 0
    ? 'today'
    : 'in ${_plural(days, 'day')}';

String frequencyLabel(LocalRevision? schedule) {
  final v = schedule?.values ?? const <String, String>{};
  return switch (v['frequency']) {
    'once' => 'One payment',
    'weekly' => 'Weekly',
    'monthly' => 'Monthly',
    'yearly' => 'Yearly',
    'custom' =>
      'Every ${_plural(int.tryParse(v['intervalDays'] ?? '') ?? 0, 'day')}',
    _ => 'Not set',
  };
}

/// When a debt's payments fall, from its schedule (0.9, §3): "Due every
/// 25th", "Due every Monday", "Due every 25 Dec" or "Due every 14 days".
/// Null for one payment, a schedule without a cadence, or nothing left.
String? dueEvery(DebtProgress d) {
  final v = d.due.schedule?.values ?? const <String, String>{};
  final first = DateTime.tryParse(v['firstDue'] ?? '');
  if (first == null || d.paidOff || d.finished) return null;
  String ordinal(int n) {
    final tens = n % 100;
    return '$n${tens >= 11 && tens <= 13 ? 'th' : const {1: 'st', 2: 'nd', 3: 'rd'}[n % 10] ?? 'th'}';
  }

  const weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  final days = int.tryParse(v['intervalDays'] ?? '') ?? 0;
  return switch (v['frequency']) {
    'weekly' => 'Due every ${weekdays[first.weekday - 1]}',
    'monthly' => 'Due every ${ordinal(first.day)}',
    'yearly' => 'Due every ${first.day} ${DateField.monthName(first.month)}',
    'custom' when days > 0 => 'Due every ${_plural(days, 'day')}',
    _ => null,
  };
}

/// The line under a debt's name in Your debts (0.9, §3, picked 11 December
/// 2026): "GCash · Due every 25th · 7 left".
String debtUnderName(DebtProgress d) => debtUnderNameParts(d).join(' · ');

/// [debtUnderName]'s parts, for a phone's `detailLine`, which wraps between
/// them and never inside one.
List<String> debtUnderNameParts(DebtProgress d) => [
  if ((d.debt.values['lender'] ?? '').isNotEmpty) d.debt.values['lender']!,
  ?dueEvery(d),
  if (d.scheduled && !d.paidOff && !d.finished && !d.onePayment)
    '${d.left} left',
];

String debtTypeLabel(String? type) => switch (type) {
  'personal_loan' => 'Personal loan',
  'installment_loan' => 'Installment loan',
  'bnpl' => 'Buy now pay later',
  'flexible_manual' => 'Flexible credit',
  _ => 'Debt',
};

/// The next payment in a line, without an amount while amounts are hidden.
String nextLine(DebtProgress d, Amount amount, {bool hidden = false}) {
  final next = d.due.next;
  if (next == null) return '';
  final days = d.due.daysUntilNext!;
  return [
    'Next: ${civilLabel(next.$1.date)}',
    if (!hidden) amount(next.$2),
    dueWhen(days),
  ].join(' · ');
}

/// Log payment, kept small: a card link.
Widget logPaymentLink(String id, VoidCallback onPressed) => CardLink(
  'Log payment',
  key: ValueKey('debt-log-$id'),
  onPressed: onPressed,
);

const _logLabel = 'Log payment';

/// Every debt, most urgent first, with its payoff progress.
class YourDebtsCard extends StatefulWidget {
  const YourDebtsCard({
    super.key,
    required this.debts,
    required this.amount,
    required this.onOpen,
    required this.onLog,
    required this.onAdd,
    this.available = true,
    this.hidden = false,
    this.corner,
    this.credit = const [],
    this.onOpenCredit,
    this.onPayCredit,
  });
  final List<DebtProgress> debts;
  final Amount amount;
  final ValueChanged<DebtProgress> onOpen, onLog;
  final VoidCallback onAdd;
  final bool available, hidden;

  /// Credit & Installments' accounts with a month to pay (16.7 review): a
  /// row each, its earliest month, read from the same records as Credit.
  final List<CreditDue> credit;
  final ValueChanged<String>? onOpenCredit;
  final ValueChanged<CreditAccount>? onPayCredit;

  /// The card's menu: History, which opens History on Debts.
  final Widget? corner;
  @override
  State<YourDebtsCard> createState() => _YourDebtsCardState();
}

class _YourDebtsCardState extends State<YourDebtsCard> {
  DebtFilter filter = DebtFilter.all;

  /// On Windows a hovered row fills with `subtle`, the bar's usual track,
  /// so the track there is `divider` and the bar stays whole (0.9, §7).
  /// High contrast outlines the steps instead.
  Widget bar(DebtProgress d) {
    final c = CraftTheme.of(context);
    return d.fraction == null
        ? const SizedBox.shrink()
        : SegmentBar(
            done: d.finished ? d.total : d.done,
            total: d.total,
            fraction: d.fraction,
            before: d.before,
            track: isDesktop(context) && !c.highContrast ? c.divider : null,
          );
  }

  List<Widget> progress(DebtProgress d) {
    final style = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: CraftTheme.of(context).secondary);
    final next = nextLine(d, widget.amount, hidden: widget.hidden);
    return [
      if (d.fraction != null) ...[
        bar(d),
        const SizedBox(height: Space.xs + Space.xxs),
      ],
      Text(
        _whole(
          DebtProgressCard.progressLine(
            d,
            widget.amount,
            hidden: widget.hidden,
          ),
        ),
        style: style,
      ),
      if (next.isNotEmpty) Text(_whole(next), style: style),
    ];
  }

  /// A count kept with its unit, so a narrow column never leaves "days"
  /// alone under "1", and each " · " kept with the part before it, so a
  /// wrapped line never starts with one (0.9, 9.7).
  static String _whole(String line) => line
      .replaceAllMapped(
        RegExp(r'(\d) (?=(days?|weeks?|months?|years?|payments?)\b)'),
        (m) => '${m[1]}\u00A0',
      )
      .replaceAll(' · ', '\u00A0· ');

  String spoken(DebtProgress d) => [
    d.debt.title,
    d.statusLabel,
    DebtProgressCard.progressLine(d, widget.amount, hidden: widget.hidden),
    nextLine(d, widget.amount, hidden: widget.hidden),
    'What you owe ${widget.amount(d.outstanding)}',
  ].where((s) => s.isNotEmpty).join(', ');

  AppTableRow row(DebtProgress d) {
    final text = Theme.of(context).textTheme;
    final c = CraftTheme.of(context);
    final lender = debtUnderName(d);
    final name = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        DebtProgressCard.titleLine(d, text.titleSmall),
        if (lender.isNotEmpty)
          Text(lender, style: text.bodySmall?.copyWith(color: c.secondary)),
      ],
    );
    final log = d.paidOff
        ? null
        : logPaymentLink(d.debt.actionId, () => widget.onLog(d));
    final owed = MoneyAmount(
      widget.amount(d.outstanding),
      kind: MoneyKind.owed,
    );
    return AppTableRow(
      id: 'debt-${d.debt.actionId}',
      spoken: spoken(d),
      onTap: () => widget.onOpen(d),
      money: [widget.amount(d.outstanding)],
      action: log,
      cells: [
        // The name and lender, then the pill in its own Status column, so
        // every pill starts at one x (0.9, §7; it sat wherever the name
        // ended). Narrow rows keep `name`.
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(d.debt.title, style: text.titleSmall),
            if (lender.isNotEmpty)
              Text(lender, style: text.bodySmall?.copyWith(color: c.secondary)),
          ],
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: DebtProgressCard.pill(d),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: progress(d),
        ),
      ],
      // A phone's row opens the debt, whose page logs a payment, so it
      // has no Log payment link of its own (24 November).
      narrow: !isDesktop(context)
          ? phoneRow(d, null)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  container: true,
                  onTap: () => widget.onOpen(d),
                  button: true,
                  label: spoken(d),
                  excludeSemantics: true,
                  child: Pressable(
                    key: ValueKey('row-debt-${d.debt.actionId}'),
                    onTap: () => widget.onOpen(d),
                    padding: const EdgeInsets.symmetric(
                      horizontal: ListRow.horizontalPadding,
                      vertical: Space.md,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        LabelAmount(label: name, amount: owed),
                        const SizedBox(height: Space.sm),
                        ...progress(d),
                      ],
                    ),
                  ),
                ),
                if (log != null)
                  Align(alignment: AlignmentDirectional.centerEnd, child: log),
              ],
            ),
    );
  }

  /// A phone's row (picked 24 November): the name and what you owe, then
  /// the status in words, the lender, the next date and the count logged,
  /// then the bar (0.9). Log payment stays at its end.
  Widget phoneRow(DebtProgress d, Widget? log) {
    final c = CraftTheme.of(context);
    final lender = debtUnderNameParts(d);
    final next = d.due.next;
    final days = d.due.daysUntilNext;
    final late = !d.paidOff && d.due.status == DebtDueStatus.overdue;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        KeyedSubtree(
          key: ValueKey('row-debt-${d.debt.actionId}'),
          child: AdaptiveRow(
            amountUp: true,
            title: d.debt.title,
            status: late && days != null && days < 0
                ? 'Overdue ${_plural(-days, 'day')}'
                : d.statusLabel,
            statusColor: late ? c.overdue.$1 : null,
            // The status and lender, then when and how far along, each on
            // its own line, so neither wraps mid-way (24 November).
            subtitle: [
              detailLine(lender),
              detailLine([
                if (d.onePayment && !d.paidOff && !d.finished)
                  'One payment on ${civilLabel(d.rows.single.date)}'
                else ...[
                  if (!late && !d.paidOff && next != null)
                    'Next ${civilLabel(next.$1.date)}',
                  if (d.scheduled && !d.paidOff)
                    d.before > 0
                        ? '${d.done} of ${d.total}'
                        : '${d.done} of ${d.total} logged',
                ],
              ]),
            ].where((l) => l.isNotEmpty).join('\n'),
            trailing: MoneyAmount(
              widget.amount(d.outstanding),
              kind: MoneyKind.owed,
            ),
            onTap: () => widget.onOpen(d),
          ),
        ),
        // The bar under the lines, in line with the row's text, as the
        // caption says (0.9, §7; picked 12 December). The row already
        // reads its progress aloud, so the bar is only drawn.
        if (d.fraction != null)
          Padding(
            key: ValueKey('row-debt-bar-${d.debt.actionId}'),
            padding: const EdgeInsets.only(
              left: ListRow.horizontalPadding,
              right: ListRow.horizontalPadding,
              bottom: Space.sm,
            ),
            child: ExcludeSemantics(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => widget.onOpen(d),
                child: bar(d),
              ),
            ),
          ),
        if (log != null)
          Align(alignment: AlignmentDirectional.centerEnd, child: log),
      ],
    );
  }

  bool showsCredit(CreditDue d) => switch (filter) {
    DebtFilter.all => true,
    DebtFilter.overdue => d.days < 0,
    DebtFilter.upcoming => d.days >= 0,
    _ => false,
  };

  /// A card's or pay-later account's row: its earliest month to pay, its
  /// lengths, what's owed on it, and Pay, which logs that month's payment.
  AppTableRow creditRow(CreditDue d) {
    final text = Theme.of(context).textTheme;
    final c = CraftTheme.of(context);
    final a = d.account;
    final muted = text.bodySmall?.copyWith(color: c.secondary);
    final late = d.days < 0;
    final when = widget.hidden
        ? '${d.month.month.label} · due ${civilLabel(d.date)}'
        : '${d.month.month.label} ${widget.amount(d.left)} · due ${civilLabel(d.date)}';
    final open = widget.onOpenCredit == null
        ? null
        : () => widget.onOpenCredit!(a.id);
    final pay = widget.onPayCredit == null
        ? null
        : () => widget.onPayCredit!(a);
    final spoken = [
      a.name,
      'From Credit',
      d.status.label,
      when,
      d.terms,
      'What you owe ${widget.amount(a.row.owed)}',
    ].where((s) => s.isNotEmpty).join(', ');
    return AppTableRow(
      id: 'credit-${a.id}',
      spoken: spoken,
      onTap: open,
      money: [widget.amount(a.row.owed)],
      action: pay == null
          ? null
          : CardLink(
              'Pay',
              key: ValueKey('debts-credit-pay-${a.id}'),
              onPressed: pay,
            ),
      cells: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(a.name, style: text.titleSmall),
            Text('From Credit · ${a.kind}', style: muted),
          ],
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: duePill(d.status),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(when, style: text.bodySmall),
            if (d.terms.isNotEmpty) Text(d.terms, style: muted),
          ],
        ),
      ],
      narrow: KeyedSubtree(
        key: ValueKey('row-credit-${a.id}'),
        child: RowWithMenu(
          row: AdaptiveRow(
            amountUp: true,
            title: a.name,
            status: late
                ? 'Overdue ${_plural(-d.days, 'day')}'
                : d.status.label,
            statusColor: late ? c.overdue.$1 : null,
            // The months on their own line, as in the table: joined to the
            // due date they wrapped with a "·" first on a phone.
            subtitle: [
              'From Credit · ${a.kind}',
              when.replaceAll(' · ', '\u00A0· '),
              if (d.terms.isNotEmpty) d.terms,
            ].join('\n'),
            trailing: MoneyAmount(
              widget.amount(a.row.owed),
              kind: MoneyKind.owed,
            ),
            onTap: open,
          ),
          menu: pay == null
              ? null
              : RowMenu(
                  key: ValueKey('debts-credit-menu-${a.id}'),
                  items: [
                    MenuItemButton(
                      key: ValueKey('debts-credit-pay-menu-${a.id}'),
                      leadingIcon: const Icon(Icons.payments_outlined),
                      onPressed: pay,
                      child: Text('Pay ${d.month.month.label}'),
                    ),
                    if (open != null)
                      MenuItemButton(
                        leadingIcon: const Icon(Icons.open_in_new),
                        onPressed: open,
                        child: const Text('Open'),
                      ),
                  ],
                ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shown = widget.debts.where(filter.shows).toList();
    final shownCredit = widget.credit.where(showsCredit).toList();
    return OverviewCard(
      title: 'Your debts',
      caption: 'Most urgent first · one bar step per payment',
      stackBelow: Space.xxxl * 15,
      corner: widget.corner,
      trailing: widget.debts.isEmpty && widget.credit.isEmpty
          ? null
          : MiniSegmented<DebtFilter>(
              key: const ValueKey('debts-filter'),
              label: 'Filter debts',
              options: [for (final f in DebtFilter.values) (f, f.label)],
              selected: filter,
              onSelected: (f) => setState(() => filter = f),
            ),
      child: SwipeChoices<DebtFilter>(
        // A swipe here changes the filter (24 November).
        choices: DebtFilter.values,
        selected: filter,
        onSelected: (f) => setState(() => filter = f),
        child: !widget.available
            ? const NotAvailable(
                'Debts show once your first download is complete.',
              )
            : widget.debts.isEmpty && widget.credit.isEmpty
            ? EmptyState(
                icon: Icons.account_balance_outlined,
                title: 'No debts yet',
                message: 'Add a debt you already have to see what you owe and what’s next.',
                action: AppButton.secondary(
                  'Add a debt',
                  onPressed: widget.onAdd,
                ),
              )
            : shown.isEmpty && shownCredit.isEmpty
            ? const EmptyState(
                icon: Icons.filter_alt_off_outlined,
                title: 'No debts match this filter',
                message: 'Choose All to see every debt.',
              )
            : AppTable(
                key: const ValueKey('debts-table'),
                animate: true,
                columns: const [
                  (label: 'Debt', flex: 4, width: null),
                  (label: 'Status', flex: 2, width: null),
                  (label: 'Progress', flex: 4, width: null),
                ],
                moneyColumns: const ['What you owe'],
                actionLabel: _logLabel,
                rows: [
                  for (final d in shown) row(d),
                  for (final d in shownCredit) creditRow(d),
                ],
              ),
      ),
    );
  }
}

/// What is overdue, then what comes next, each one tap from being logged.
class DueNextCard extends StatelessWidget {
  const DueNextCard({
    super.key,
    required this.summary,
    required this.amount,
    required this.onLog,
    required this.onSchedule,
    this.available = true,
    this.shown = 5,
    this.credit,
    this.onPayCredit,
  });
  final DebtsSummary summary;

  /// Credit & Installments' months to pay (16.7 review), beside the debts'.
  final CreditInDebts? credit;
  final ValueChanged<CreditAccount>? onPayCredit;
  final Amount amount;
  final ValueChanged<OpenPayment> onLog;
  final VoidCallback onSchedule;
  final bool available;
  final int shown;

  /// The amount, then its link beside it, as in Your debts' table (0.9,
  /// §7: the link sat under the amount). Only when even a row's full width
  /// can't hold both does the link wrap under the amount.
  static Widget beside(Widget amount, Widget link) => Wrap(
    spacing: Space.sm,
    alignment: WrapAlignment.end,
    runAlignment: WrapAlignment.end,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [amount, link],
  );

  /// The pair is wider than an amount alone, so the row moves it under the
  /// title sooner than an amount would go (the title keeps its width).
  static const pairBase = rowBase + Space.xxxl * 2;

  Widget row(OpenPayment p) => AdaptiveRow(
    key: ValueKey('due-next-${p.debt.debt.actionId}-${p.row.id}'),
    narrowBelow: pairBase,
    title: p.debt.debt.title,
    subtitle: '${civilLabel(p.date)} · ${dueWhen(p.days)}',
    trailing: beside(
      MoneyAmount(amount(p.left)),
      logPaymentLink('${p.debt.debt.actionId}-${p.row.id}', () => onLog(p)),
    ),
  );

  Widget creditRow(CreditDue d) => AdaptiveRow(
    key: ValueKey('due-next-credit-${d.account.id}-${d.month.month.key}'),
    narrowBelow: pairBase,
    title: '${d.name} · From Credit',
    subtitle: '${civilLabel(d.date)} · ${dueWhen(d.days)}',
    trailing: onPayCredit == null
        ? MoneyAmount(amount(d.left))
        : beside(
            MoneyAmount(amount(d.left)),
            CardLink(
              'Pay',
              key: ValueKey('due-next-credit-pay-${d.account.id}'),
              onPressed: () => onPayCredit!(d.account),
            ),
          ),
  );

  /// Debts' payments and credit months in date order, [shown] at most.
  List<Widget> merged(List<OpenPayment> rows, List<CreditDue> credits) {
    final all = <(String, Widget)>[
      for (final p in rows) (p.date, row(p)),
      for (final d in credits) (d.date, creditRow(d)),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final e in all.take(shown)) e.$2];
  }

  Widget group(
    BuildContext context,
    String label,
    List<OpenPayment> rows, {
    bool overdue = false,
    List<CreditDue> credits = const [],
  }) {
    final c = CraftTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: ListRow.horizontalPadding,
            vertical: Space.xs,
          ),
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(color: overdue ? c.overdue.$1 : c.secondary),
          ),
        ),
        ListGroup(children: merged(rows, credits)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final overdue = summary.overdue, upcoming = summary.upcoming;
    final lateCredit = credit?.overdue ?? const <CreditDue>[];
    final nextCredit = credit?.upcoming ?? const <CreditDue>[];
    int beyond(int n) => n > shown ? n - shown : 0;
    final more =
        beyond(overdue.length + lateCredit.length) +
        beyond(upcoming.length + nextCredit.length);
    final none =
        overdue.isEmpty &&
        upcoming.isEmpty &&
        lateCredit.isEmpty &&
        nextCredit.isEmpty;
    return OverviewCard(
      title: 'Due next',
      caption: credit == null || credit!.accounts.isEmpty
          ? 'Your debts only'
          : 'Your debts and Credit & Installments',
      trailing: none ? null : CardLink('View schedule', onPressed: onSchedule),
      child: !available
          ? const NotAvailable(
              'Dues show once your first download is complete.',
            )
          : none
          ? const EmptyState(
              icon: Icons.event_available_outlined,
              title: 'Nothing due',
              message: 'Scheduled payments on your debts show here.',
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (overdue.isNotEmpty || lateCredit.isNotEmpty)
                  group(
                    context,
                    'Overdue',
                    overdue,
                    overdue: true,
                    credits: lateCredit,
                  ),
                if ((overdue.isNotEmpty || lateCredit.isNotEmpty) &&
                    (upcoming.isNotEmpty || nextCredit.isNotEmpty))
                  const SizedBox(height: Space.sm),
                if (upcoming.isNotEmpty || nextCredit.isNotEmpty)
                  group(context, 'Next', upcoming, credits: nextCredit),
                ListEnd(
                  key: const ValueKey('due-next-end'),
                  onPressed: more == 0 ? null : onSchedule,
                  label: more == 0
                      ? 'That’s everything'
                      : '$more more on Schedule',
                ),
              ],
            ),
    );
  }
}

/// What needs the user: a schedule, an amount to check, a breakdown. Each
/// row's action is a small button at its end, not a text link (0.9, §5).
class NeedsInputCard extends StatelessWidget {
  const NeedsInputCard({super.key, required this.tasks, required this.actions});
  final List<DebtTask> tasks;
  final DebtActions actions;
  @override
  Widget build(BuildContext context) {
    final card = OverviewCard(
      title: 'Needs your input',
      caption: 'Small things that keep these figures right',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListGroup(
            children: [
              for (final t in tasks)
                AdaptiveRow(
                  key: ValueKey('need-${t.need.name}-${t.debt.debt.actionId}'),
                  title: t.debt.debt.title,
                  subtitle: switch (t.need) {
                    DebtNeed.schedule => 'No payment schedule yet',
                    DebtNeed.confirmAmount => 'Each payment has its own amount',
                    DebtNeed.breakdown => 'A payment has no breakdown yet',
                  },
                  trailing: switch (t.need) {
                    DebtNeed.schedule => AppButton.secondary(
                      'Set schedule',
                      key: ValueKey('need-action-${t.debt.debt.actionId}'),
                      onPressed: () => actions.schedule(t.debt),
                    ),
                    DebtNeed.confirmAmount => AppButton.secondary(
                      'Check amounts',
                      key: ValueKey('need-action-${t.debt.debt.actionId}'),
                      onPressed: () => actions.updateAmounts(t.debt),
                    ),
                    DebtNeed.breakdown => AppButton.secondary(
                      'Break down',
                      key: ValueKey('need-action-${t.debt.debt.actionId}'),
                      onPressed: () => actions.breakDown(t.debt, null),
                    ),
                  },
                ),
            ],
          ),
          const ListEnd(key: ValueKey('needs-end')),
        ],
      ),
    );
    // A phone's buttons a step smaller, the touch target still 48.
    return isDesktop(context) ? card : CompactButtons(child: card);
  }
}

/// A bar per calendar month with its exact values, for the Schedule and
/// Payments tabs. No chart with hidden amounts (§5).
class MonthBarsCard extends StatelessWidget {
  const MonthBarsCard({
    super.key,
    required this.title,
    required this.caption,
    required this.months,
    required this.amount,
    required this.stats,
    required this.emptyTitle,
    required this.emptyMessage,
    required this.summary,
    this.available = true,
    this.hidden = false,
    this.formulas,
    this.seeAll,
  });
  final String title, caption, emptyTitle, emptyMessage;

  /// How it's worked out: the figures under the chart, and the page with
  /// every step where there is one.
  final List<FormulaLine>? formulas;
  final VoidCallback? seeAll;

  /// The word for the bars in the spoken summary ("Due", "Paid").
  final String summary;
  final List<(String, BigInt)> months;
  final Amount amount;
  final List<Stat> stats;
  final bool available, hidden;
  @override
  Widget build(BuildContext context) => OverviewCard(
    title: title,
    caption: caption,
    centered: true,
    info:
        formulas == null ||
            (available && !hidden && months.every((m) => m.$2 == BigInt.zero))
        ? null
        : () => showFormulas(
            context,
            title: title,
            hidden: hidden,
            unavailable: !available,
            lines: formulas!,
            seeAll: seeAll,
          ),
    child: !available
        ? const NotAvailable('Charts show once your records are complete.')
        : hidden
        ? const AmountsHidden()
        : months.every((m) => m.$2 == BigInt.zero)
        ? EmptyState(
            icon: Icons.bar_chart,
            title: emptyTitle,
            message: emptyMessage,
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              OverviewBarChart(
                values: [for (final m in months) m.$2],
                label: (i) =>
                    i < months.length ? civilMonth(months[i].$1) : null,
                tooltip: (i) =>
                    '${civilMonth(months[i].$1)}\n${amount(months[i].$2)}',
                semanticsLabel:
                    '$summary by month: ${[for (final m in months) '${civilMonth(m.$1)} ${amount(m.$2)}'].join(', ')}.',
              ),
              const SizedBox(height: Space.md),
              // They roll after my own payment (0.9, §10).
              StatStrip(stats: stats, roll: true),
              // Room between the figures above and the disclosure.
              const SizedBox(height: Space.lg),
              ChartValues(
                rows: [
                  for (final m in months) (civilMonth(m.$1), amount(m.$2)),
                ],
              ),
            ],
          ),
  );
}

/// Payments still without a breakdown.
class BreakdownsCard extends StatelessWidget {
  const BreakdownsCard({
    super.key,
    required this.rows,
    required this.debts,
    required this.amount,
    required this.onBreakDown,
    this.available = true,
    this.hidden = false,
  });
  final List<DebtPaymentRow> rows;
  final List<DebtProgress> debts;
  final Amount amount;
  final void Function(DebtProgress debt, String paymentId) onBreakDown;
  final bool available, hidden;
  @override
  Widget build(BuildContext context) => OverviewCard(
    title: 'Payments to break down',
    caption: 'Add what each one covered, once you know',
    info: available && rows.isEmpty
        ? null
        : () => showFormulas(
            context,
            title: 'Payments to break down',
            hidden: hidden,
            unavailable: !available,
            lines: [
              breakdownsFormula(amount, [for (final p in rows) p.left]),
            ],
          ),
    child: !available
        ? const NotAvailable(
            'Payments show once your first download is complete.',
          )
        : rows.isEmpty
        ? const EmptyState(
            icon: Icons.task_alt,
            title: 'Nothing to break down',
            message: 'Payments you log without a breakdown show here.',
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              StatStrip(
                stats: [
                  (
                    label: 'Without a breakdown',
                    value: amount(sumMinor(rows.map((p) => p.left))),
                    detail: null,
                  ),
                  (label: 'Payments', value: '${rows.length}', detail: null),
                ],
              ),
              const SizedBox(height: Space.sm),
              ListGroup(
                animate: true,
                children: [
                  for (final p in rows)
                    AdaptiveRow(
                      key: ValueKey('breakdown-${p.record.id}'),
                      title: p.debtTitle,
                      subtitle: civilDay(p.date),
                      trailing: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          MoneyAmount(amount(p.left)),
                          CardLink(
                            'Break down',
                            onPressed: () => onBreakDown(
                              debts.firstWhere(
                                (d) =>
                                    d.debt.actionId == p.record.values['debt'],
                              ),
                              p.record.id,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const ListEnd(),
            ],
          ),
  );
}

/// Logged payments, newest first; every debt's, or one debt's.
class PaymentHistoryCard extends StatefulWidget {
  const PaymentHistoryCard({
    super.key,
    required this.rows,
    required this.amount,
    required this.onOpen,
    this.showDebt = true,
    this.available = true,
    this.page = 25,
  });
  final List<DebtPaymentRow> rows;
  final Amount amount;
  final ValueChanged<String> onOpen;
  final bool showDebt, available;
  final int page;
  @override
  State<PaymentHistoryCard> createState() => _PaymentHistoryCardState();
}

class _PaymentHistoryCardState extends State<PaymentHistoryCard> {
  late int shown = widget.page;

  String applied(DebtPaymentRow p) =>
      p.appliedTo.isEmpty ? 'Not tied to a due date' : p.appliedTo.join(', ');

  AppTableRow row(DebtPaymentRow p) {
    final text = Theme.of(context).textTheme;
    final c = CraftTheme.of(context);
    final muted = text.bodySmall?.copyWith(color: c.secondary);
    final money = widget.amount(p.amount);
    return AppTableRow(
      id: 'payment-${p.record.id}',
      money: [money],
      spoken: [
        civilDay(p.date),
        if (widget.showDebt) p.debtTitle,
        'Paid from ${p.paidFrom}',
        applied(p),
        p.breakdown.label,
        money,
      ].join(', '),
      onTap: () => widget.onOpen(p.record.id),
      cells: [
        Text(civilDay(p.date), style: text.bodyMedium),
        if (widget.showDebt) Text(p.debtTitle, style: text.bodyMedium),
        Text(p.paidFrom, style: muted),
        Text(applied(p), style: muted),
        Text(p.breakdown.label, style: muted),
      ],
      narrow: AdaptiveRow(
        key: ValueKey('row-payment-${p.record.id}'),
        title: widget.showDebt ? p.debtTitle : civilDay(p.date),
        subtitle: [
          if (widget.showDebt) civilDay(p.date),
          p.paidFrom,
          applied(p),
          p.breakdown.label,
        ].join(' · '),
        trailing: MoneyAmount(money),
        onTap: () => widget.onOpen(p.record.id),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = widget.rows;
    return OverviewCard(
      title: 'Payments you logged',
      caption: 'Newest first',
      child: !widget.available
          ? const NotAvailable(
              'Payments show once your first download is complete.',
            )
          : rows.isEmpty
          ? const EmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'No payments yet',
              message: 'Payments you log on a debt show here.',
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppTable(
                  key: const ValueKey('payments-table'),
                  animate: true,
                  columns: [
                    (label: 'Date', flex: 0, width: dateColumn),
                    if (widget.showDebt) (label: 'Debt', flex: 3, width: null),
                    (label: 'Paid from', flex: 2, width: null),
                    (label: 'Applied to', flex: 2, width: null),
                    (label: 'Breakdown', flex: 2, width: null),
                  ],
                  moneyColumns: const ['Amount'],
                  rows: [for (final p in rows.take(shown)) row(p)],
                ),
                if (shown < rows.length)
                  ShowMore(
                    left: rows.length - shown,
                    onPressed: () => setState(() => shown += widget.page),
                  ),
              ],
            ),
    );
  }
}

/// Records as a table: every version on History, or one debt's activity.
class RecordsCard extends StatefulWidget {
  const RecordsCard({
    super.key,
    required this.title,
    required this.caption,
    required this.records,
    required this.snapshot,
    required this.amount,
    required this.onOpen,
    this.versions = true,
    this.detail,
    this.available = true,
    this.emptyTitle = 'No history yet',
    this.emptyMessage = 'Debts, payments and their earlier versions show here.',
    this.page = 25,
  });
  final String title, caption, emptyTitle, emptyMessage;
  final List<LocalRevision> records;
  final LocalSnapshot snapshot;
  final Amount amount;
  final ValueChanged<String> onOpen;

  /// Shows the version column; a debt's own activity has no use for it.
  final bool versions;

  /// The third column's text; defaults to the record's title.
  final String Function(LocalRevision record)? detail;
  final bool available;
  final int page;
  @override
  State<RecordsCard> createState() => _RecordsCardState();
}

class _RecordsCardState extends State<RecordsCard> {
  late int shown = widget.page;

  String detailOf(LocalRevision r) => widget.detail?.call(r) ?? r.title;

  String version(LocalRevision r) => [
    'Version ${r.number}',
    if (!widget.snapshot.current.contains(r)) 'earlier',
  ].join(', ');

  AppTableRow row(LocalRevision r) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(
      color: CraftTheme.of(context).secondary,
    );
    final money = widget.amount(r.amount);
    return AppTableRow(
      id: 'record-${r.id}',
      money: [money],
      spoken: [
        civilDay(r.date),
        recordLabel(r),
        detailOf(r),
        if (widget.versions) version(r),
        money,
      ].join(', '),
      onTap: () => widget.onOpen(r.id),
      cells: [
        Text(civilDay(r.date), style: text.bodyMedium),
        Text(recordLabel(r), style: text.bodyMedium),
        Text(detailOf(r), style: muted),
        if (widget.versions) Text(version(r), style: muted),
      ],
      narrow: AdaptiveRow(
        key: ValueKey('row-record-${r.id}'),
        title: recordLabel(r),
        subtitle: [
          civilDay(r.date),
          detailOf(r),
          if (widget.versions) version(r),
        ].join(' · '),
        trailing: MoneyAmount(money),
        onTap: () => widget.onOpen(r.id),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final records = widget.records;
    return OverviewCard(
      title: widget.title,
      caption: widget.caption,
      child: !widget.available
          ? const NotAvailable(
              'History shows once your first download is complete.',
            )
          : records.isEmpty
          ? EmptyState(
              icon: Icons.history,
              title: widget.emptyTitle,
              message: widget.emptyMessage,
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppTable(
                  key: const ValueKey('records-table'),
                  // A record I log or reverse grows in or shrinks out.
                  animate: true,
                  columns: [
                    (label: 'Date', flex: 0, width: dateColumn),
                    (label: 'What happened', flex: 3, width: null),
                    (label: 'Details', flex: 3, width: null),
                    if (widget.versions)
                      (label: 'Version', flex: 2, width: null),
                  ],
                  moneyColumns: const ['Amount'],
                  rows: [for (final r in records.take(shown)) row(r)],
                ),
                if (shown < records.length)
                  ShowMore(
                    left: records.length - shown,
                    onPressed: () => setState(() => shown += widget.page),
                  ),
              ],
            ),
    );
  }
}

/// One debt's focal card: what you owe, payoff progress and what's next.
class DebtPayoffCard extends StatelessWidget {
  const DebtPayoffCard({
    super.key,
    required this.debt,
    required this.amount,
    required this.onUpdateAmounts,
    this.hidden = false,
  });
  final DebtProgress debt;
  final Amount amount;
  final VoidCallback onUpdateAmounts;
  final bool hidden;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final d = debt, due = d.due;
    final next = due.next;
    final overdue = due.overdue.toList();
    final closeSoon = const {
      DebtDueStatus.overdue,
      DebtDueStatus.dueToday,
      DebtDueStatus.dueSoon,
    }.contains(due.status);
    return OverviewCard(
      key: const ValueKey('debt-payoff'),
      title: 'Payoff',
      caption: 'By payment schedule · one bar step per payment',
      accent: true,
      // The Payments card under it is every step, so no See every step.
      info: () => showFormulas(
        context,
        title: 'Payoff',
        hidden: hidden,
        lines: payoffFormulas(
          amount,
          outstanding: d.outstanding,
          scheduled: [for (final r in d.rows) r.amount],
          left: [for (final o in due.open) o.$2],
          overdue: [for (final o in overdue) o.$2],
          onePayment: d.onePayment,
          clearing: d.clearing,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'What you owe',
            style: text.bodySmall?.copyWith(color: c.secondary),
          ),
          const SizedBox(height: Space.xxs),
          MoneyAmount(
            amount(d.outstanding),
            kind: MoneyKind.owed,
            size: MoneySize.card,
            textAlign: TextAlign.start,
            roll: true,
          ),
          const SizedBox(height: Space.md),
          if (d.fraction != null) ...[
            SegmentBar(
              done: d.finished ? d.total : d.done,
              total: d.total,
              fraction: d.fraction,
              track: c.surface,
              before: d.before,
            ),
            const SizedBox(height: Space.xs + Space.xxs),
          ],
          Text(
            DebtProgressCard.progressLine(d, amount, hidden: hidden),
            style: text.bodySmall?.copyWith(color: c.secondary),
          ),
          // My statement, not payment records (0.9, §3).
          if (DebtProgressCard.beforeLine(d) case final line?)
            Text(
              line,
              key: const ValueKey('debt-before-tracking'),
              style: text.bodySmall?.copyWith(color: c.secondary),
            ),
          if (d.scheduled) ...[
            const SizedBox(height: Space.md),
            StatStrip(
              key: const ValueKey('debt-stats'),
              stats: [
                (
                  label: 'Next payment',
                  value: next == null ? 'None left' : amount(next.$2),
                  detail: next == null
                      ? null
                      : '${civilLabel(next.$1.date)} · ${dueWhen(due.daysUntilNext!)}',
                ),
                (
                  label: 'Overdue',
                  value: amount(due.overdueAmount),
                  detail: overdue.isEmpty
                      ? 'Nothing overdue'
                      : _plural(overdue.length, 'payment'),
                ),
                // When the schedule ends, said plainly (0.9, §8, picked 11
                // December 2026): a lender's payoff can come sooner.
                (
                  label: 'Last payment',
                  value: civilDay(due.finalScheduledDue!),
                  detail: 'If every payment is made as scheduled',
                ),
              ],
            ),
          ],
          if (due.amountsUnconfirmed && closeSoon && next != null) ...[
            const SizedBox(height: Space.md),
            InlineNotice(
              hidden
                  ? 'Each payment has its own amount. Check the next one, and update it if your lender changed it.'
                  : 'Each payment has its own amount. Check that ${amount(next.$2)} is right for ${civilLabel(next.$1.date)}, and update it if your lender changed it.',
              tone: NoticeTone.warning,
              action: CardLink('Update amounts', onPressed: onUpdateAmounts),
            ),
          ],
        ],
      ),
    );
  }
}

/// The debt's facts, with "Not available yet" for what isn't known.
class AboutDebtCard extends StatelessWidget {
  const AboutDebtCard({
    super.key,
    required this.debt,
    required this.principal,
    required this.amount,
  });
  final DebtProgress debt;

  /// The known principal range; null when it isn't known.
  final (BigInt, BigInt)? principal;
  final Amount amount;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final d = debt, values = d.debt.values, schedule = d.due.schedule;
    final each = schedule?.values['installmentAmount'] ?? '';
    final original = values['principal'] ?? '';
    final range = principal;
    Widget fact(String label, String? value) => Semantics(
      label: '$label: ${value ?? MoneyAmount.unknown}',
      excludeSemantics: true,
      child: LabelAmount(
        label: Text(label, style: text.bodySmall?.copyWith(color: c.secondary)),
        amount: Text(
          value ?? MoneyAmount.unknown,
          textAlign: TextAlign.end,
          style: text.bodyMedium?.copyWith(
            color: value == null ? c.secondary : c.text,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
    final facts = [
      fact(
        'Lender',
        (values['lender'] ?? '').isEmpty ? null : values['lender'],
      ),
      fact('Type', debtTypeLabel(values['debtType'])),
      if (d.onePayment)
        fact('How often', 'One payment on ${civilLabel(d.rows.single.date)}')
      else if (d.scheduled) ...[
        fact('How often', frequencyLabel(schedule)),
        fact('Payment amounts', switch (schedule!.values['splitMode']) {
          'varied' => 'Different each time',
          'divide' => 'A total divided evenly',
          _ => 'Same each time',
        }),
        if (each.isNotEmpty) fact('Each payment', amount(parsePhp(each))),
        // My statement on the debt, not payment records (0.9, §3).
        if (d.before > 0)
          fact('Paid before tracking', _plural(d.before, 'payment')),
      ],
      fact(
        'What you borrowed',
        original.isEmpty ? null : amount(parsePhp(original)),
      ),
      fact(
        'Principal left',
        range == null
            ? null
            : range.$1 == range.$2
            ? amount(range.$1)
            : '${amount(range.$1)} to ${amount(range.$2)}',
      ),
      if (d.clearing > BigInt.zero)
        fact('Without a breakdown', amount(d.clearing)),
    ];
    return OverviewCard(
      key: const ValueKey('debt-about'),
      title: 'About this debt',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, f) in facts.indexed) ...[
            if (i > 0) const SizedBox(height: Space.sm),
            f,
          ],
        ],
      ),
    );
  }
}

/// Every scheduled payment of one debt.
class InstallmentsCard extends StatelessWidget {
  const InstallmentsCard({
    super.key,
    required this.debt,
    required this.rows,
    required this.today,
    required this.amount,
    required this.onLog,
    required this.onSchedule,
  });
  final DebtProgress debt;
  final List<InstallmentRow> rows;
  final String today;
  final Amount amount;
  final ValueChanged<OpenPayment> onLog;
  final VoidCallback onSchedule;

  Widget pill(InstallmentRow r) => r.settled
      ? const StatusPill(
          'Paid',
          icon: Icons.check_circle_outline,
          tone: PillTone.success,
        )
      : r.cancelled
      ? const StatusPill('Cancelled by payoff', icon: Icons.block)
      : duePill(r.status);

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    AppTableRow row(InstallmentRow r) {
      final id = r.row.id;
      final late = r.open && r.days < 0;
      final log = r.open
          ? logPaymentLink(
              '${debt.debt.actionId}-$id',
              () => onLog(OpenPayment(debt, r.row, r.left, today)),
            )
          : null;
      final when = civilDay(r.row.date);
      final overdueBy = late ? dueWhen(r.days) : null;
      return AppTableRow(
        id: 'installment-$id',
        money: [amount(r.paid), amount(r.left)],
        spoken: [
          id,
          when,
          ?overdueBy,
          r.statusLabel,
          'Paid ${amount(r.paid)}',
          'Left ${amount(r.left)}',
        ].join(', '),
        action: log,
        cells: [
          Text(id, style: text.bodyMedium),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(when, style: text.bodyMedium),
              if (overdueBy != null)
                Text(
                  overdueBy,
                  style: text.bodySmall?.copyWith(color: c.overdue.$1),
                ),
            ],
          ),
          Align(alignment: AlignmentDirectional.centerStart, child: pill(r)),
        ],
        narrow: AdaptiveRow(
          key: ValueKey('row-installment-$id'),
          title: id,
          subtitle: [when, ?overdueBy, r.statusLabel].join(' · '),
          // The amount over Log payment, on one right edge, the pair one
          // target, so the row stays short (0.9, §7; picked 12 December).
          trailing: log == null
              ? MoneyAmount(amount(r.settled ? r.paid : r.left))
              : AmountOverLink(
                  key: ValueKey('debt-log-${debt.debt.actionId}-$id-row'),
                  amount: MoneyAmount(amount(r.settled ? r.paid : r.left)),
                  label: _logLabel,
                  onPressed: () =>
                      onLog(OpenPayment(debt, r.row, r.left, today)),
                ),
        ),
      );
    }

    return OverviewCard(
      key: const ValueKey('debt-installments'),
      title: 'Payments',
      caption: debt.scheduled
          ? 'A payment counts toward a due date only when you log it against that date'
          : null,
      child: !debt.scheduled
          ? EmptyState(
              icon: Icons.event_busy_outlined,
              title: 'No payment schedule yet',
              message: debt.paidOff
                  ? 'This debt has nothing left to pay.'
                  : 'Set a schedule to see each due date and what’s next.',
              action: debt.paidOff
                  ? null
                  : AppButton.secondary('Set schedule', onPressed: onSchedule),
            )
          : AppTable(
              key: const ValueKey('installments-table'),
              columns: const [
                (label: 'Payment', flex: 3, width: null),
                (label: 'Due date', flex: 0, width: dateColumn),
                (label: 'Status', flex: 3, width: null),
              ],
              moneyColumns: const ['Paid', 'Left'],
              actionLabel: _logLabel,
              rows: [for (final r in rows) row(r)],
            ),
    );
  }
}
