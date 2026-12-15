import 'package:flutter/material.dart';

import '../app/overview_cards.dart';
import '../app/overview_data.dart';
import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../local/finance_domain.dart';
import 'debt_cards.dart' show civilDay, civilMonth;
import 'money_data.dart';
import 'money_formulas.dart';

/// Money cards (Chat 8). Each card shows values it is given; the screens read
/// the source and `money_data.dart` derives the rest.

List<String> _accountParts(AccountRow a) => [
  a.account.kind,
  if (a.account.archived) 'Archived',
  if (a.checked != null) 'Checked ${civilLabel(a.checked!)}',
];

String _account(AccountRow a) => _accountParts(a).join(' · ');

/// A change in money: "+₱500.00", or "−₱185.50" as the formatter gives it.
String signedAmount(BigInt value, Amount amount, {required bool hidden}) =>
    !hidden && value > BigInt.zero ? '+${amount(value)}' : amount(value);

/// What the small "This month" figures read when nothing changed.
String _change(BigInt value, Amount amount, bool hidden) =>
    signedAmount(value, amount, hidden: hidden);

/// Accounts as a table: where the money is, how much of it each holds and
/// what changed this month. Active and archived accounts are separate views;
/// the total always adds up to what the rows and lines above it show.
class AccountsCard extends StatefulWidget {
  const AccountsCard({
    super.key,
    required this.rows,
    required this.archived,
    required this.total,
    required this.amount,
    required this.available,
    required this.hidden,
    required this.onOpen,
    required this.onAdd,
    this.cards,
    this.onCards,
    this.corner,
    this.after = const [],
  });
  final List<AccountRow> rows, archived;
  final BigInt total;
  final Amount amount;
  final bool available, hidden;
  final ValueChanged<String> onOpen;
  final VoidCallback onAdd;

  /// Card debt and available credit, when the profile has a card.
  final (BigInt, BigInt)? cards;
  final VoidCallback? onCards;
  final Widget? corner;

  /// Rows at the card's end, under the totals: a phone's Needs your
  /// attention, so it isn't a card between the headline and the list.
  final List<Widget> after;
  @override
  State<AccountsCard> createState() => _AccountsCardState();
}

class _AccountsCardState extends State<AccountsCard> {
  bool archived = false;

  AppTableRow row(AccountRow a) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: c.secondary);
    final hidden = widget.hidden, amount = widget.amount;
    final balance = amount(a.balance);
    final share = a.basisPoints;
    final change = _change(a.change, amount, hidden);
    return AppTableRow(
      id: 'account-${a.account.id}',
      spoken: [
        a.account.name,
        _account(a),
        if (!hidden && share != null) '${percentLabel(share)} of your money',
        if (!hidden) 'This month $change',
        balance,
      ].join(', '),
      onTap: () => widget.onOpen(a.account.id),
      cells: [
        Row(
          children: [
            Icon(
              accountIcon(a.account.kind),
              size: Space.lg,
              color: c.secondary,
            ),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(a.account.name, style: text.titleSmall),
                  Text(_account(a), style: muted),
                ],
              ),
            ),
          ],
        ),
        if (!hidden)
          share == null
              ? Text(a.balance.isNegative ? 'Below zero' : '—', style: muted)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SlimBar(fraction: share / 10000),
                    const SizedBox(height: Space.xxs),
                    Text(percentLabel(share), style: muted),
                  ],
                ),
      ],
      money: [if (!hidden) change, balance],
      // A phone's row is two lines: the name and balance, then the kind
      // (the share and this month are on the account's page).
      narrow: KeyedSubtree(
        key: ValueKey('row-account-${a.account.id}'),
        child: isDesktop(context)
            ? AdaptiveRow(
                leading: accountIcon(a.account.kind),
                title: a.account.name,
                subtitle: detailLine([
                  ..._accountParts(a),
                  if (!hidden && share != null) percentLabel(share),
                  if (!hidden) 'This month $change',
                ]),
                trailing: MoneyAmount(balance, roll: true),
                onTap: () => widget.onOpen(a.account.id),
              )
            : AdaptiveRow(
                amountUp: true,
                leading: accountIcon(a.account.kind),
                title: a.account.name,
                subtitle: _account(a),
                trailing: MoneyAmount(balance, roll: true),
                onTap: () => widget.onOpen(a.account.id),
              ),
      ),
    );
  }

  Widget line(
    String label,
    String value, {
    String? caption,
    Key? key,
    IconData? icon,
    bool opens = false,
  }) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final phone = !isDesktop(context);
    final size = ListRow.leadingSize(context);
    final figures = LayoutBuilder(
      builder: (context, box) => LabelAmount(
        // On a phone the amount stays beside the label while a readable
        // label fits next to it at its real width.
        stackBelow: !phone
            ? rowBase
            : box.maxWidth <
                  moneyColumnWidth(context, [value]) +
                      Space.md +
                      titleBase * MediaQuery.textScalerOf(context).scale(1)
            ? double.infinity
            : 0,
        label: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: text.titleSmall),
            if (caption != null)
              Text(
                caption,
                style: text.bodySmall?.copyWith(color: c.secondary),
              ),
          ],
        ),
        amount: MoneyAmount(value),
      ),
    );
    if (!phone) {
      return Padding(
        key: key,
        padding: const EdgeInsets.symmetric(
          horizontal: Space.sm,
          vertical: Space.xs,
        ),
        child: figures,
      );
    }
    // A phone's totals line up with its rows: the label with the account
    // names (an icon in the icons' column when it has one), the amount with
    // the balances, and a chevron where the line opens something.
    return Padding(
      key: key,
      padding: const EdgeInsets.symmetric(
        horizontal: ListRow.horizontalPadding,
        vertical: Space.sm,
      ),
      child: Row(
        children: [
          icon == null
              ? SizedBox(width: size)
              : Icon(icon, size: size, color: c.secondary),
          const SizedBox(width: ListRow.leadingGap),
          Expanded(child: figures),
          const SizedBox(width: Space.sm),
          opens
              ? Icon(Icons.chevron_right, size: size, color: c.secondary)
              : SizedBox(width: size),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final amount = widget.amount, hidden = widget.hidden;
    final showing = archived && widget.archived.isNotEmpty;
    final rows = showing ? widget.archived : widget.rows;
    final held = sumMinor(widget.archived.map((a) => a.balance));
    return OverviewCard(
      title: 'Where your money is',
      info: () => showFormulas(
        context,
        title: 'Where your money is',
        hidden: hidden,
        unavailable: !widget.available,
        lines: accountsFormulas(
          amount,
          active: [
            for (final r in widget.rows)
              (r.account.name, r.balance, r.basisPoints),
          ],
          archived: [for (final r in widget.archived) r.balance],
          total: widget.total,
          cards: widget.cards,
        ),
      ),
      caption: showing
          ? 'Archived accounts keep their history'
          : 'Balances today · largest first',
      // A phone keeps Add account beside the title, unless the archived
      // switch needs the room.
      stackBelow: !isDesktop(context) && widget.archived.isEmpty
          ? rowBase
          : Space.xxxl * 10,
      corner: widget.corner,
      trailing: widget.available
          ? Wrap(
              spacing: Space.sm,
              runSpacing: Space.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (widget.archived.isNotEmpty)
                  MiniSegmented<bool>(
                    key: const ValueKey('accounts-view'),
                    label: 'Accounts',
                    options: const [(false, 'Active'), (true, 'Archived')],
                    selected: showing,
                    onSelected: (v) => setState(() => archived = v),
                  ),
                CardLink(
                  'Add account',
                  key: const ValueKey('money-add-account'),
                  icon: Icons.add,
                  onPressed: widget.onAdd,
                ),
              ],
            )
          : null,
      child: SwipeChoices<bool>(
        choices: widget.archived.isEmpty ? [showing] : const [false, true],
        selected: showing,
        onSelected: (v) => setState(() => archived = v),
        child: !widget.available
            ? const NotAvailable(
                'Balances show once your records are complete.',
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppTable(
                    key: const ValueKey('accounts-table'),
                    columns: [
                      (label: 'Account', flex: 3, width: null),
                      if (!hidden) (label: 'Share', flex: 2, width: null),
                    ],
                    moneyColumns: [if (!hidden) 'This month', 'Balance'],
                    rows: [for (final a in rows) row(a)],
                  ),
                  Divider(height: 1, color: c.divider),
                  if (!showing) ...[
                    if (held != BigInt.zero)
                      line(
                        'Archived accounts',
                        amount(held),
                        caption: 'Counted in Available money',
                        key: const ValueKey('accounts-archived-line'),
                      ),
                    line(
                      'Available money',
                      amount(widget.total),
                      key: const ValueKey('accounts-total'),
                    ),
                    // A phone has Card debt as its own card under this one: it
                    // isn't where my money is (24 November).
                    if (widget.cards case (final debt, final credit)?
                        when isDesktop(context)) ...[
                      Semantics(
                        button: true,
                        child: Pressable(
                          key: const ValueKey('accounts-card-debt'),
                          onTap: widget.onCards,
                          child: line(
                            'Credit debt',
                            amount(debt),
                            caption: credit > BigInt.zero
                                ? 'Not counted · ${amount(credit)} of card credit isn’t money you have'
                                : 'Not counted in Available money',
                            icon: Icons.credit_card_outlined,
                            opens: widget.onCards != null,
                          ),
                        ),
                      ),
                    ],
                  ],
                  if (widget.after.isNotEmpty) ...[
                    Divider(height: 1, color: c.divider),
                    ListGroup(leading: true, children: widget.after),
                  ],
                ],
              ),
      ),
    );
  }
}

/// What needs the user, each row going where it's handled. The screen leaves
/// this card out when there's nothing to show.
class AttentionCard extends StatelessWidget {
  const AttentionCard({super.key, required this.tasks, required this.onOpen});
  final List<MoneyTask> tasks;
  final ValueChanged<MoneyTask> onOpen;

  /// Its rows, which a phone puts at the end of Where your money is.
  static List<Widget> rows(
    List<MoneyTask> tasks,
    ValueChanged<MoneyTask> onOpen,
  ) => [
    for (final t in tasks)
      AdaptiveRow(
        key: ValueKey('attention-${t.need.name}-${t.id}'),
        leading: switch (t.need) {
          MoneyNeed.belowZero => Icons.error_outline,
          MoneyNeed.balanceCheck => Icons.fact_check_outlined,
          MoneyNeed.drafts => Icons.drafts_outlined,
        },
        title: t.title,
        subtitle: t.subtitle,
        onTap: () => onOpen(t),
      ),
  ];

  @override
  Widget build(BuildContext context) => OverviewCard(
    title: 'Needs your attention',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListGroup(leading: true, children: rows(tasks, onOpen)),
        const ListEnd(key: ValueKey('attention-end')),
      ],
    ),
  );
}

enum BalanceView {
  days('30 days'),
  months('12 months');

  const BalanceView(this.label);
  final String label;
}

/// A balance as a line over 30 days or 12 months, with its high, low and
/// change, and the exact values under "Show values".
class BalanceCard extends StatefulWidget {
  const BalanceCard({
    super.key,
    required this.title,
    required this.caption,
    required this.days,
    required this.months,
    required this.amount,
    required this.available,
    required this.hidden,
    required this.empty,
    this.lead,
    this.stats = const [],
    this.formulas,
    this.accent = false,
  });
  final String title, caption;
  final List<(String, BigInt)> days, months;

  /// How it's worked out, for a card whose [stats] replace the chart's own
  /// figures; without them the change, high and low explain themselves.
  final List<FormulaLine>? formulas;
  final Amount amount;
  final bool available, hidden;

  /// No activity to draw yet.
  final bool empty;

  /// Above the chart, e.g. the balance on an account's page.
  final Widget? lead;

  /// The figures under the chart, in place of its high, low and change.
  final List<Stat> stats;
  final bool accent;
  @override
  State<BalanceCard> createState() => _BalanceCardState();
}

class _BalanceCardState extends State<BalanceCard> {
  BalanceView view = BalanceView.days;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final amount = widget.amount;
    final points = view == BalanceView.days ? widget.days : widget.months;
    final values = [for (final p in points) p.$2];
    final high = values.isEmpty
        ? BigInt.zero
        : values.reduce((a, b) => b > a ? b : a);
    final low = values.isEmpty
        ? BigInt.zero
        : values.reduce((a, b) => b < a ? b : a);
    final change = values.isEmpty ? BigInt.zero : values.last - values.first;
    final daily = view == BalanceView.days;
    String label(String date) => daily
        ? civilLabel(date).split(', ').last
        : date.endsWith(monthEnd(date).substring(8))
        ? civilMonth(date)
        : 'Today';
    final lines =
        widget.formulas ??
        (widget.stats.isEmpty
            ? balanceChartFormulas(amount, values: values, period: view.label)
            : null);
    return OverviewCard(
      title: widget.title,
      caption: widget.caption,
      accent: widget.accent,
      info: lines == null || (widget.available && widget.empty)
          ? null
          : () => showFormulas(
              context,
              title: widget.title,
              hidden: widget.hidden,
              unavailable: !widget.available,
              lines: lines,
            ),
      centered: true,
      stackBelow: periodBase,
      trailing: widget.available && !widget.hidden && !widget.empty
          ? MiniSegmented<BalanceView>(
              key: ValueKey('${widget.title}-view'),
              label: 'Period',
              options: [for (final v in BalanceView.values) (v, v.label)],
              selected: view,
              onSelected: (v) => setState(() => view = v),
            )
          : null,
      child: SwipeChoices<BalanceView>(
        choices: widget.available && !widget.hidden && !widget.empty
            ? BalanceView.values
            : [view],
        selected: view,
        onSelected: (v) => setState(() => view = v),
        child: !widget.available
            ? const NotAvailable('Charts show once your records are complete.')
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.lead != null) ...[
                    widget.lead!,
                    const SizedBox(height: Space.md),
                  ],
                  if (widget.hidden)
                    const AmountsHidden()
                  else if (widget.empty)
                    const EmptyState(
                      icon: Icons.show_chart,
                      title: 'Nothing to chart yet',
                      message: 'Shows after your first activity.',
                    )
                  else ...[
                    OverviewLineChart(
                      lines: [
                        (
                          values: values,
                          color: c.chartSeries.first,
                          dashed: false,
                          fill: true,
                        ),
                      ],
                      label: (i) =>
                          i % (daily ? 7 : 3) == 0 && i < points.length
                          ? label(points[i].$1)
                          : null,
                      tooltip: (_, i) =>
                          '${label(points[i].$1)}\n${amount(points[i].$2)}',
                      semanticsLabel:
                          '${widget.title}, ${view.label}. From ${amount(values.first)} to ${amount(values.last)}. Highest ${amount(high)}, lowest ${amount(low)}.',
                    ),
                    const SizedBox(height: Space.md),
                    StatStrip(
                      stats: widget.stats.isNotEmpty
                          ? widget.stats
                          : [
                              (
                                label: 'Highest',
                                value: amount(high),
                                detail: null,
                              ),
                              (
                                label: 'Lowest',
                                value: amount(low),
                                detail: null,
                              ),
                              (
                                label: 'Change',
                                value: signedAmount(
                                  change,
                                  amount,
                                  hidden: false,
                                ),
                                detail: view.label,
                              ),
                            ],
                    ),
                    const SizedBox(height: Space.lg),
                    ChartValues(
                      rows: [
                        for (final p in points)
                          (civilLabel(p.$1), amount(p.$2)),
                      ],
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}

Widget _pill(MoneyRow r) => Wrap(
  spacing: Space.xs,
  runSpacing: Space.xxs,
  children: [
    if (r.change == RecordChange.corrected)
      const StatusPill('Corrected', icon: Icons.edit_outlined),
    if (r.reversed) const StatusPill('Reversed', icon: Icons.undo),
    if (r.waiting)
      const StatusPill(
        'Waiting to sync',
        icon: Icons.cloud_upload_outlined,
        tone: PillTone.information,
      ),
  ],
);

String _states(MoneyRow r) => [
  if (r.change == RecordChange.corrected) 'Corrected',
  if (r.reversed) 'Reversed',
  if (r.waiting) 'Waiting to sync',
].join(' · ');

/// A money row's ⋯ (0.8, S1): Log again and Open, on what can be logged
/// again. Null for the rest, which keep the space empty.
RowMenu? logAgainMenu(MoneySource source, LocalRevision record) {
  final again = source.actions.logAgain;
  if (again == null ||
      !source.complete ||
      logAgainAction(source.snapshot, record) == null) {
    return null;
  }
  return RowMenu(
    key: ValueKey('log-again-menu-${record.id}'),
    items: [
      MenuItemButton(
        key: ValueKey('log-again-${record.id}'),
        leadingIcon: const Icon(Icons.replay),
        onPressed: () => again(record),
        child: const Text('Log again'),
      ),
      MenuItemButton(
        leadingIcon: const Icon(Icons.open_in_new),
        onPressed: () => source.actions.openRecord(record.id),
        child: const Text('Open'),
      ),
    ],
  );
}

/// One row of a dated list. With [menus], each row has a ⋯ slot at its end:
/// [menu], or the same space empty.
AppTableRow activityRow(
  BuildContext context,
  MoneyRow r, {
  required Amount amount,
  required bool hidden,
  required ValueChanged<String> onOpen,
  String? account,
  bool menus = false,
  Widget? menu,
}) {
  final c = CraftTheme.of(context);
  final text = Theme.of(context).textTheme;
  final muted = text.bodySmall?.copyWith(color: c.secondary);
  final shown = r.shown(amount, hidden: hidden, account: account);
  final states = _states(r);
  final where = account == null ? r.accountLabel : '';
  final kind = r.categoryLabel.isEmpty ? r.label : r.categoryLabel;
  return AppTableRow(
    id: r.id,
    spoken: [
      r.title,
      civilLabel(r.date),
      r.label,
      if (where.isNotEmpty) where,
      if (r.categoryLabel.isNotEmpty) r.categoryLabel,
      shown,
      if (states.isNotEmpty) states,
    ].join(', '),
    onTap: () => onOpen(r.id),
    cells: [
      Row(
        children: [
          Icon(moneyIcon(r), size: Space.lg, color: c.secondary),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(r.title, style: text.bodyMedium),
                if (states.isNotEmpty) ...[
                  const SizedBox(height: Space.xxs),
                  _pill(r),
                ],
              ],
            ),
          ),
        ],
      ),
      if (account == null) Text(where, style: muted),
      Text(kind, style: muted),
    ],
    money: [shown],
    action: menus ? menu : null,
    narrow: () {
      final row = KeyedSubtree(
        key: ValueKey('row-${r.id}'),
        child: AdaptiveRow(
          leading: moneyIcon(r),
          title: r.title,
          subtitle: [
            if (where.isNotEmpty) where,
            kind,
            if (states.isNotEmpty) states,
          ].join(' · '),
          trailing: MoneyAmount(shown),
          onTap: () => onOpen(r.id),
        ),
      );
      return menus ? RowWithMenu(row: row, menu: menu) : row;
    }(),
  );
}

/// Records grouped by day, newest first, under a card header.
class ActivityListCard extends StatefulWidget {
  const ActivityListCard({
    super.key,
    required this.title,
    required this.rows,
    required this.today,
    required this.amount,
    required this.hidden,
    required this.onOpen,
    required this.empty,
    this.caption,
    this.corner,
    this.account,
    this.pageSize = 50,
    this.menu,
    this.info,
  });
  final String title;
  final String? caption;
  final List<MoneyRow> rows;

  /// How it's worked out: the figures above the list.
  final VoidCallback? info;

  /// Each row's ⋯ (Log again); null keeps the rows without one.
  final Widget? Function(MoneyRow row)? menu;
  final String today;
  final Amount amount;
  final bool hidden;
  final ValueChanged<String> onOpen;
  final Widget empty;
  final Widget? corner;

  /// Shows this account's own effect, and drops the Account column.
  final String? account;
  final int pageSize;
  @override
  State<ActivityListCard> createState() => _ActivityListCardState();
}

class _ActivityListCardState extends State<ActivityListCard> {
  late int shown = widget.pageSize;

  @override
  void didUpdateWidget(ActivityListCard old) {
    super.didUpdateWidget(old);
    if (old.rows.length != widget.rows.length) shown = widget.pageSize;
  }

  /// The day a row is filed under; everything after today shares one band.
  String group(MoneyRow r) =>
      r.date.compareTo(widget.today) > 0 ? 'later' : r.date;

  Widget header(String date, BigInt change) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final later = date == 'later';
    final title = Text(
      dayLabel(later ? addCivilDays(widget.today, 1) : date, widget.today),
      style: text.labelMedium?.copyWith(color: c.text),
    );
    return Semantics(
      header: true,
      // Wraps rather than cut an amount at 200% text.
      child: later || widget.hidden || change == BigInt.zero
          ? title
          : Padding(
              // On a phone the day's total ends over the rows' amounts,
              // clear of their chevron or ⋯ (Releasing 0.9's spacing pass).
              padding: EdgeInsetsDirectional.only(
                end: isDesktop(context)
                    ? 0
                    : Space.sm + ListRow.leadingSize(context),
              ),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: Space.sm,
                children: [
                  title,
                  Text(
                    signedAmount(change, widget.amount, hidden: false),
                    style: text.labelMedium?.copyWith(
                      color: c.secondary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = widget.rows;
    final account = widget.account;
    final totals = <String, BigInt>{};
    for (final r in rows) {
      final day = group(r);
      totals[day] = (totals[day] ?? BigInt.zero) + r.cash(account);
    }
    final visible = rows.take(shown).toList();
    final entries = <AppTableRow>[];
    String? day;
    for (final r in visible) {
      final next = group(r);
      if (next != day) {
        day = next;
        entries.add(
          AppTableRow.header('day-$next', header(next, totals[next]!)),
        );
      }
      entries.add(
        activityRow(
          context,
          r,
          amount: widget.amount,
          hidden: widget.hidden,
          onOpen: widget.onOpen,
          account: account,
          menus: widget.menu != null,
          menu: widget.menu?.call(r),
        ),
      );
    }
    return OverviewCard(
      title: widget.title,
      caption: widget.caption,
      corner: widget.corner,
      info: rows.isEmpty ? null : widget.info,
      child: rows.isEmpty
          ? widget.empty
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppTable(
                  key: const ValueKey('activity-table'),
                  animate: true,
                  dense: true,
                  columns: [
                    (label: 'Description', flex: 3, width: null),
                    if (account == null)
                      (label: 'Account', flex: 2, width: null),
                    (label: 'Category', flex: 2, width: null),
                  ],
                  moneyColumns: const ['Amount'],
                  actionSlot: widget.menu == null ? null : RowMenu.slot,
                  rows: entries,
                ),
                if (rows.length > shown) ...[
                  const SizedBox(height: Space.sm),
                  ShowMore(
                    left: rows.length - shown,
                    onPressed: () => setState(() => shown += widget.pageSize),
                  ),
                ] else
                  const ListEnd(key: ValueKey('activity-end')),
              ],
            ),
    );
  }
}

/// Records in date order, one line each, for a page about one thing: a card
/// or a budget, where day headers and an account column would add nothing.
class RecordListCard extends StatefulWidget {
  const RecordListCard({
    super.key,
    required this.title,
    required this.rows,
    required this.amount,
    required this.hidden,
    required this.onOpen,
    required this.empty,
    this.caption,
    this.corner,
    this.pageSize = 25,
  });
  final String title;
  final String? caption;
  final List<MoneyRow> rows;
  final Amount amount;
  final bool hidden;
  final ValueChanged<String> onOpen;
  final Widget empty;
  final Widget? corner;
  final int pageSize;
  @override
  State<RecordListCard> createState() => _RecordListCardState();
}

class _RecordListCardState extends State<RecordListCard> {
  late int shown = widget.pageSize;

  @override
  void didUpdateWidget(RecordListCard old) {
    super.didUpdateWidget(old);
    if (old.rows.length != widget.rows.length) shown = widget.pageSize;
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final c = CraftTheme.of(context);
    final muted = text.bodySmall?.copyWith(color: c.secondary);
    final rows = widget.rows, amount = widget.amount;
    return OverviewCard(
      title: widget.title,
      caption: widget.caption,
      corner: widget.corner,
      child: rows.isEmpty
          ? widget.empty
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppTable(
                  key: const ValueKey('record-list-table'),
                  animate: true,
                  dense: true,
                  columns: const [
                    (label: 'Date', flex: 0, width: dateColumn),
                    (label: 'Description', flex: 3, width: null),
                    (label: 'Category', flex: 2, width: null),
                  ],
                  moneyColumns: const ['Amount'],
                  rows: [
                    for (final r in rows.take(shown))
                      () {
                        final money = r.shown(amount, hidden: widget.hidden);
                        final kind = r.categoryLabel.isEmpty
                            ? r.label
                            : r.categoryLabel;
                        // Corrected and Reversed, as Activity marks them
                        // (0.9, 9.7).
                        final states = _states(r);
                        return AppTableRow(
                          id: 'record-${r.id}',
                          spoken: [
                            civilLabel(r.date),
                            r.title,
                            kind,
                            money,
                            if (states.isNotEmpty) states,
                          ].join(', '),
                          onTap: () => widget.onOpen(r.id),
                          cells: [
                            Text(civilDay(r.date), style: text.bodyMedium),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(r.title, style: text.bodyMedium),
                                if (states.isNotEmpty) ...[
                                  const SizedBox(height: Space.xxs),
                                  _pill(r),
                                ],
                              ],
                            ),
                            Text(kind, style: muted),
                          ],
                          money: [money],
                          narrow: KeyedSubtree(
                            key: ValueKey('row-record-${r.id}'),
                            child: AdaptiveRow(
                              title: r.title,
                              subtitle: [
                                civilDay(r.date),
                                kind,
                                if (states.isNotEmpty) states,
                              ].join(' · '),
                              trailing: MoneyAmount(money),
                              onTap: () => widget.onOpen(r.id),
                            ),
                          ),
                        );
                      }(),
                  ],
                ),
                if (rows.length > shown) ...[
                  const SizedBox(height: Space.sm),
                  ShowMore(
                    left: rows.length - shown,
                    onPressed: () => setState(() => shown += widget.pageSize),
                  ),
                ] else
                  const ListEnd(key: ValueKey('record-list-end')),
              ],
            ),
    );
  }
}

/// The shareable list: the period, its totals and every item, with no row
/// limit, so one screenshot says it all (§2 Shareable views).
class StatementList extends StatelessWidget {
  const StatementList({
    super.key,
    required this.statement,
    required this.heading,
    required this.today,
    required this.amount,
    required this.hidden,
    required this.onOpen,
  });
  final Statement statement;
  final String heading, today;
  final Amount amount;
  final bool hidden;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: c.secondary);
    final rows = statement.rows;
    final account = statement.account;
    final totals = listedTotals(rows, today, account: account);
    final running = account != null;
    final lines = <AppTableRow>[
      for (final (i, r) in rows.indexed)
        () {
          final shown = r.shown(amount, hidden: hidden, account: account);
          final balance = running ? amount(statement.balances[i]) : null;
          return AppTableRow(
            id: r.id,
            spoken: [
              civilLabel(r.date),
              r.title,
              r.categoryLabel,
              shown,
              if (balance != null) 'Balance $balance',
            ].join(', '),
            onTap: () => onOpen(r.id),
            cells: [
              Text(civilDay(r.date), style: text.bodyMedium),
              Text(r.title, style: text.bodyMedium),
              Text(
                r.categoryLabel.isEmpty ? r.label : r.categoryLabel,
                style: muted,
              ),
            ],
            money: [shown, ?balance],
            narrow: KeyedSubtree(
              key: ValueKey('row-${r.id}'),
              child: AdaptiveRow(
                title: r.title,
                subtitle: [
                  civilDay(r.date),
                  if (r.categoryLabel.isNotEmpty) r.categoryLabel,
                ].join(' · '),
                trailing: MoneyAmount(
                  shown,
                  caption: balance == null ? null : 'Balance $balance',
                ),
                onTap: () => onOpen(r.id),
              ),
            ),
          );
        }(),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '$heading · as of ${civilLabel(today)}',
          key: const ValueKey('statement-heading'),
          style: text.bodySmall?.copyWith(color: c.secondary),
        ),
        const SizedBox(height: Space.sm),
        StatStrip(
          key: const ValueKey('statement-totals'),
          stats: [
            if (running)
              (
                label: 'Starting balance',
                value: amount(statement.starting!),
                detail: null,
              ),
            (label: 'Money in', value: amount(totals.moneyIn), detail: null),
            (label: 'Money out', value: amount(totals.moneyOut), detail: null),
            if (running)
              (
                label: 'Closing balance',
                value: amount(statement.closing!),
                detail: null,
              ),
          ],
        ),
        const SizedBox(height: Space.md),
        if (rows.isEmpty)
          const EmptyState(
            icon: Icons.receipt_long_outlined,
            title: 'Nothing in this period',
            message: 'Records in this period show here.',
          )
        else
          AppTable(
            key: const ValueKey('statement-table'),
            dense: true,
            columns: const [
              (label: 'Date', flex: 0, width: dateColumn),
              (label: 'Description', flex: 3, width: null),
              (label: 'Category', flex: 2, width: null),
            ],
            moneyColumns: ['Amount', if (running) 'Balance'],
            rows: lines,
          ),
      ],
    );
  }
}

/// The shareable list on its own page: on Android the app bar, dock and +
/// button are gone here, so a screenshot shows only the list.
class StatementPage extends StatelessWidget {
  const StatementPage({super.key, required this.title, required this.list});
  final String title;
  final StatementList list;
  @override
  Widget build(BuildContext context) => SectionPage(
    title: title,
    child: SurfaceCard(child: list),
  );
}
