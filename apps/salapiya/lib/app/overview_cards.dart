import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../local/finance_domain.dart';
import 'overview_data.dart';
import 'overview_formulas.dart';
import 'title_bar_tools.dart';

/// Overview cards (Chat 6). Each card shows values it is given; the
/// dashboard reads the sources and `overview_data.dart` derives the rest.

typedef Amount = String Function(BigInt value);

/// "Fri, 30 Oct"; any other text is shown as given.
String civilLabel(String date) {
  final day = DateTime.tryParse(date);
  return day == null ? date : TitleBarClock.date(day);
}

String _plural(int n, String one, [String? many]) =>
    '$n ${n == 1 ? one : many ?? '${one}s'}';

/// The pill for a due status, matching `DebtDueStatus`.
Widget duePill(DebtDueStatus status) => switch (status) {
  DebtDueStatus.overdue => const StatusPill.overdue(),
  DebtDueStatus.dueToday => const StatusPill.dueToday(),
  DebtDueStatus.dueSoon => const StatusPill.dueSoon(),
  DebtDueStatus.upcoming => const StatusPill.upcoming(),
  DebtDueStatus.scheduleNotSet => const StatusPill.scheduleNotSet(),
};

/// Reminder kinds in everyday words, with an icon.
(String, IconData) dueKind(String kind) => switch (kind) {
  'Debt due' => ('Debt', Icons.account_balance_outlined),
  'Card statement due' => ('Card statement', Icons.credit_card_outlined),
  'Card installment due' => ('Card installment', Icons.credit_score_outlined),
  _ => ('Recurring bill', Icons.autorenew),
};

/// "December 2026".
String lifeMonthWords(String date) {
  const names = [
    'January', 'February', 'March', 'April', 'May', 'June', 'July', //
    'August', 'September', 'October', 'November', 'December',
  ];
  final d = DateTime.parse(date);
  return '${names[d.month - 1]} ${d.year}';
}

/// "Dec 2026", where the full name doesn't fit.
String shortMonthWords(String date) =>
    lifeMonthWords(date)
        .replaceFirstMapped(RegExp(r'^(\w{3})\w*'), (m) => m[1]!);

/// A small muted label over a compact amount.
class _Figure extends StatelessWidget {
  // Keyed by its label, so a figure that comes or goes never rolls from
  // another one's value; [id] keeps one figure whose label changes (Due
  // becoming Still due when something is paid), so it rolls.
  _Figure(this.label, this.value, {this.overdue = false, String? id})
    : super(key: ValueKey('figure-${id ?? label}'));
  final String label;
  final String value;
  final bool overdue;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (overdue) ...[
              Icon(
                Icons.error_outline,
                size: Space.md + Space.xxs,
                color: c.overdue.$1,
              ),
              const SizedBox(width: Space.xs),
            ],
            Flexible(
              child: Text(
                label,
                style: text.bodySmall?.copyWith(
                  color: overdue ? c.overdue.$1 : c.secondary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.xxs),
        // It rolls after my own payment (0.9, §10).
        MoneyAmount(
          value,
          size: MoneySize.tile,
          textAlign: TextAlign.start,
          roll: true,
        ),
      ],
    );
  }
}

/// How the dues card lays out its items.
enum DuesView {
  calendar('Calendar'),
  list('List');

  const DuesView(this.label);
  final String label;
}

/// A recurring date not added yet (since 0.8): listed, never counted.
const expectedPill = StatusPill('Expected', icon: Icons.schedule_outlined);

/// The pill for a row: Expected, or its due status.
Widget duePillFor(DueItem item) =>
    item.expected ? expectedPill : duePill(item.status);

/// One unpaid due item as a list row.
Widget dueRow(
  DueItem item,
  Amount amount,
  ValueChanged<FinancialReminderSource> onOpen,
) {
  final (kind, icon) = dueKind(item.source.kind);
  return AdaptiveRow(
    key: ValueKey('due-${item.source.id}'),
    leading: icon,
    title: item.source.title,
    subtitle: detailLine([
      kind,
      civilLabel(item.date),
      if (item.expected) 'not added yet',
      if (item.days < 0) '${_plural(-item.days, 'day')} overdue',
    ]),
    trailing: MoneyAmount(amount(item.amount)),
    pill: duePillFor(item),
    onTap: () => onOpen(item.source),
  );
}

/// "9 Dec", or "9 Dec 2025" outside [today]'s year.
String _dayMonth(String date, String today) {
  final d = DateTime.parse(date);
  final words = '${d.day} ${DateField.monthName(d.month)}';
  return d.year == DateTime.parse(today).year ? words : '$words ${d.year}';
}

/// When a paid row was paid (0.9, §9): "Paid 7 Dec", "Paid 9 Dec · due 7
/// Dec" when it was late, "Paid 3 Dec · no due date" when it had none.
List<String> paidWhen(PaidReminder p, String today) => [
  'Paid ${_dayMonth(p.paidOn, today)}',
  if (p.due == null)
    'no due date'
  else if (p.late)
    'due ${_dayMonth(p.due!, today)}',
];

/// One paid payment as a list row; it opens the payment I logged.
Widget paidRow(
  PaidReminder p,
  String today,
  Amount amount,
  ValueChanged<String>? onOpen,
) {
  final (kind, icon) = dueKind(p.kind);
  return AdaptiveRow(
    key: ValueKey('paid-${p.id}'),
    leading: icon,
    title: p.title,
    subtitle: detailLine([kind, ...paidWhen(p, today)]),
    trailing: MoneyAmount(amount(p.amount)),
    pill: const StatusPill.paid(),
    onTap: onOpen == null ? null : () => onOpen(p.record),
  );
}

/// A group's heading over its rows ("Overdue", "Due in December", "Paid").
class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.label, {this.overdue = false});
  final String label;
  final bool overdue;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: ListRow.horizontalPadding,
        vertical: Space.xs,
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium
            ?.copyWith(color: overdue ? c.overdue.$1 : c.secondary),
      ),
    );
  }
}

/// List view: the period heading with "as of", the totals, then every item
/// of the period in one table (a list of rows when narrow), with no limit,
/// for reading at a glance or a screenshot.
class DuesList extends StatelessWidget {
  const DuesList({
    super.key,
    required this.dues,
    required this.amount,
    required this.onOpen,
    this.onPaid,
  });
  final OverviewDues dues;
  final Amount amount;
  final ValueChanged<FinancialReminderSource> onOpen;

  /// Opens the payment a paid row stands for (0.9, §9).
  final ValueChanged<String>? onPaid;

  /// A card's statement usually includes its installments.
  bool get _overlap {
    final kinds = {
      for (final i in [...dues.overdue, ...dues.coming]) i.source.kind,
    };
    return kinds.contains('Card statement due') &&
        kinds.contains('Card installment due');
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        '${dues.month == null ? dues.period.label : monthWords(dues.month!, dues.today)} · ${overviewSpan(dues.start, dues.end)} · as of ${civilLabel(dues.today)}',
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: CraftTheme.of(context).secondary),
      ),
      const SizedBox(height: Space.sm),
      DueFigures(dues: dues, amount: amount, list: true),
      if (_overlap) ...[
        const SizedBox(height: Space.sm),
        Text(
          'Card statement and installment amounts can overlap.',
          key: const ValueKey('dues-overlap'),
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: CraftTheme.of(context).secondary),
        ),
      ],
      const SizedBox(height: Space.md),
      _table(context),
    ],
  );

  Widget _table(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final items = [...dues.overdue, ...dues.coming];
    final paid = dues.paid;
    final head = text.labelMedium?.copyWith(color: c.secondary);
    final amountWidth = moneyColumnWidth(context, [
      'Amount',
      for (final i in items) amount(i.amount),
      for (final p in paid) amount(p.amount),
    ]);
    final rowHeight = isDesktop(context)
        ? Space.compactTwoLineRow
        : Space.target + Space.sm;
    return LayoutBuilder(
      builder: (context, box) {
        if (narrowAt(context, box.maxWidth, tableBase)) {
          // Still due first, then the Paid group, newest first (0.9, §9).
          return Column(
            key: const ValueKey('dues-list'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Each group comes and goes as one entry (0.9, §10).
              AnimatedEntries(
                children: [
                  if (items.isNotEmpty)
                    ListGroup(
                      key: const ValueKey('dues-list-due'),
                      leading: true,
                      animate: true,
                      children: [
                        for (final i in items) dueRow(i, amount, onOpen),
                      ],
                    ),
                  if (paid.isNotEmpty)
                    Column(
                      key: const ValueKey('dues-list-paid-group'),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (items.isNotEmpty) const SizedBox(height: Space.sm),
                        const _GroupLabel('Paid'),
                        ListGroup(
                          key: const ValueKey('dues-list-paid-rows'),
                          leading: true,
                          animate: true,
                          children: [
                            for (final p in paid)
                              paidRow(p, dues.today, amount, onPaid),
                          ],
                        ),
                      ],
                    ),
                ],
              ),
            ],
          );
        }
        Widget cells(List<Widget> children) => Row(
          children: [
            SizedBox(width: Space.xxxl * 2 + Space.lg, child: children[0]),
            Expanded(flex: 3, child: children[1]),
            const SizedBox(width: Space.md),
            Expanded(flex: 2, child: children[2]),
            const SizedBox(width: Space.md),
            Expanded(flex: 2, child: children[3]),
            const SizedBox(width: Space.md),
            SizedBox(
              width: amountWidth,
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: children[4],
              ),
            ),
          ],
        );
        return Column(
          key: const ValueKey('dues-list'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Space.sm,
                  vertical: Space.xs,
                ),
                child: cells([
                  Text('Due date', style: head),
                  Text('Item', style: head),
                  Text('Type', style: head),
                  Text('Status', style: head),
                  Text('Amount', style: head),
                ]),
              ),
            ),
            Divider(height: 1, color: c.divider),
            // List insert and remove (0.9, §10): a row I log leaves here
            // and grows into Paid below.
            AnimatedEntries(
              children: [
                for (final (n, i) in items.indexed)
                  KeyedSubtree(
                    key: ValueKey('due-entry-${i.source.id}'),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (n > 0) Divider(height: 1, color: c.divider),
                        Semantics(
                          container: true,
                          onTap: () => onOpen(i.source),
                          button: true,
                          label: [
                            i.source.title,
                            dueKind(i.source.kind).$1,
                            civilLabel(i.date),
                            if (i.days < 0)
                              '${_plural(-i.days, 'day')} overdue',
                            i.expected
                                ? 'Expected, not added yet'
                                : i.status.label,
                            amount(i.amount),
                          ].join(', '),
                          excludeSemantics: true,
                          child: Pressable(
                            key: ValueKey('due-${i.source.id}'),
                            onTap: () => onOpen(i.source),
                            padding: const EdgeInsets.symmetric(
                              horizontal: Space.sm,
                              vertical: Space.xs,
                            ),
                            child: ConstrainedBox(
                              constraints: BoxConstraints(minHeight: rowHeight),
                              child: cells([
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      civilLabel(i.date),
                                      style: text.bodyMedium,
                                    ),
                                    if (i.days < 0)
                                      Text(
                                        '${_plural(-i.days, 'day')} overdue',
                                        style: text.bodySmall?.copyWith(
                                          color: c.overdue.$1,
                                        ),
                                      ),
                                  ],
                                ),
                                Text(i.source.title, style: text.bodyMedium),
                                Text(
                                  dueKind(i.source.kind).$1,
                                  style: text.bodySmall?.copyWith(
                                    color: c.secondary,
                                  ),
                                ),
                                Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: duePillFor(i),
                                ),
                                MoneyAmount(amount(i.amount)),
                              ]),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            // Paid, newest first, under its own heading row (0.9, §9); the
            // heading comes and goes with its first row.
            AnimatedEntries(
              children: [
                if (paid.isNotEmpty)
                  Column(
                    key: const ValueKey('dues-list-paid'),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (items.isNotEmpty)
                        Divider(height: 1, color: c.divider),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Space.sm,
                          vertical: Space.xs,
                        ),
                        child: Text('Paid', style: head),
                      ),
                    ],
                  ),
                for (final p in paid)
                  KeyedSubtree(
                    key: ValueKey('paid-entry-${p.id}'),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Divider(height: 1, color: c.divider),
                        Semantics(
                          container: true,
                          onTap: onPaid == null
                              ? null
                              : () => onPaid!(p.record),
                          button: onPaid != null,
                          label: [
                            p.title,
                            dueKind(p.kind).$1,
                            if (p.due != null) civilLabel(p.due!),
                            'Paid',
                            ...paidWhen(p, dues.today),
                            amount(p.amount),
                          ].join(', '),
                          excludeSemantics: true,
                          child: Pressable(
                            key: ValueKey('paid-${p.id}'),
                            onTap: onPaid == null
                                ? null
                                : () => onPaid!(p.record),
                            padding: const EdgeInsets.symmetric(
                              horizontal: Space.sm,
                              vertical: Space.xs,
                            ),
                            child: ConstrainedBox(
                              constraints: BoxConstraints(minHeight: rowHeight),
                              child: cells([
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      civilLabel(p.date),
                                      style: text.bodyMedium,
                                    ),
                                    Text(
                                      p.due == null
                                          ? 'No due date'
                                          : 'Paid ${_dayMonth(p.paidOn, dues.today)}',
                                      style: text.bodySmall?.copyWith(
                                        color: c.secondary,
                                      ),
                                    ),
                                  ],
                                ),
                                Text(p.title, style: text.bodyMedium),
                                Text(
                                  dueKind(p.kind).$1,
                                  style: text.bodySmall?.copyWith(
                                    color: c.secondary,
                                  ),
                                ),
                                const Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: StatusPill.paid(),
                                ),
                                MoneyAmount(amount(p.amount)),
                              ]),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// The period's totals. The list view adds the total with what is overdue.
class DueFigures extends StatelessWidget {
  const DueFigures({
    super.key,
    required this.dues,
    required this.amount,
    this.list = false,
  });
  final OverviewDues dues;
  final Amount amount;
  final bool list;
  @override
  Widget build(BuildContext context) {
    // Still due, Overdue, then Paid; a past month reads Paid and, while one
    // of its payments is still open, Missed (0.9, §9).
    final figures = Wrap(
      key: const ValueKey('dues-figures'),
      spacing: Space.xl,
      runSpacing: Space.md,
      children: dues.past
          ? [
              _Figure('Paid', amount(dues.paidTotal)),
              if (dues.overdue.isNotEmpty)
                _Figure('Missed', amount(dues.missedTotal), overdue: true),
            ]
          : [
              _Figure(dues.dueLabel, amount(dues.upcomingTotal), id: 'due'),
              if (dues.overdue.isNotEmpty)
                _Figure('Overdue', amount(dues.overdueTotal), overdue: true),
              if (list && dues.overdue.isNotEmpty)
                _Figure(
                  'Total due',
                  amount(dues.overdueTotal + dues.upcomingTotal),
                ),
              if (dues.paid.isNotEmpty) _Figure('Paid', amount(dues.paidTotal)),
            ],
    );
    if (dues.expected.isEmpty) return figures;
    // Expected dates stay out of the total; the line says what they add.
    final n = dues.expected.length;
    final shown = amount(dues.expectedTotal);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        figures,
        const SizedBox(height: Space.xs),
        Text(
          shown.startsWith('\u20b1')
              ? 'Plus $shown expected from ${_plural(n, 'recurring bill')} not added yet'
              : 'Plus ${_plural(n, 'recurring bill')} expected, not added yet',
          key: const ValueKey('dues-expected'),
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: CraftTheme.of(context).secondary),
        ),
      ],
    );
  }
}

/// R1–R3: what is due this week or month, a calendar strip, and the overdue
/// rows pinned on top; or, in list view, every item in one table.
class DuesCard extends StatefulWidget {
  const DuesCard({
    super.key,
    required this.week,
    required this.month,
    required this.amount,
    required this.onOpen,
    this.available = true,
    this.hidden = false,
    this.seeAll,
    this.shown = 6,
    this.caption = 'Debts, card statements and recurring bills',
    this.period,
    this.onPeriod,
    this.view,
    this.onView,
    this.menu = const [],
    this.monthAhead,
    this.ahead,
    this.onAhead,
    this.behind = 0,
    this.onPaid,
  });
  final OverviewDues week, month;

  /// Due and overdue for another month, from its first day (since 0.8, A
  /// fuller Overview's review). With it, This month steps up to
  /// [duesMonthsAhead] months forward with ‹ ›, and since 0.9 (§9) [behind]
  /// months back.
  final OverviewDues Function(String month)? monthAhead;

  /// Set these to keep the month on show outside the card, as [period]:
  /// months from this one, negative for months behind.
  final int? ahead;
  final ValueChanged<int>? onAhead;

  /// How many months back ‹ goes (0.9, §9): to the oldest scheduled payment,
  /// never more than [duesMonthsBackMost].
  final int behind;

  /// Opens the payment a paid row stands for, by its record id.
  final ValueChanged<String>? onPaid;
  final Amount amount;
  final ValueChanged<FinancialReminderSource> onOpen;
  final bool available, hidden;

  /// How it's worked out's See every step: the period's list as a page.
  final VoidCallback? seeAll;

  /// Rows shown in each group before "Show all".
  final int shown;
  final String caption;

  /// Set these to keep the period or layout outside the card, e.g. when the
  /// card's width depends on them; otherwise the card keeps its own.
  final DuePeriod? period;
  final ValueChanged<DuePeriod>? onPeriod;
  final DuesView? view;
  final ValueChanged<DuesView>? onView;

  /// More items for the corner menu, after the layouts.
  final List<Widget> menu;
  @override
  State<DuesCard> createState() => _DuesCardState();
}

class _DuesCardState extends State<DuesCard> {
  DuePeriod _period = DuePeriod.week;
  DuesView _view = DuesView.calendar;
  int _ahead = 0;
  DuePeriod get period => widget.period ?? _period;
  DuesView get view => widget.view ?? _view;
  int get ahead => period == DuePeriod.month ? widget.ahead ?? _ahead : 0;

  void moveMonth(int to) {
    widget.onAhead?.call(to);
    setState(() {
      _ahead = to;
      day = null;
      all = false;
    });
  }

  String? day;
  bool all = false;

  Widget row(DueItem item) => dueRow(item, widget.amount, widget.onOpen);

  Widget group<T>(
    String label,
    List<T> items,
    Widget Function(T) row, {
    bool overdue = false,
    required String id,
  }) {
    final shownItems = all ? items : items.take(widget.shown).toList();
    return Column(
      // Keyed by what it holds, not its heading (Due becomes Still due), so
      // a group that comes or goes leaves the others' rows alone.
      key: ValueKey('due-group-$id'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _GroupLabel(label, overdue: overdue),
        ListGroup(
          leading: true,
          animate: true,
          children: [for (final i in shownItems) row(i)],
        ),
        if (shownItems.length < items.length)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: CardLink(
              'Show all ${items.length}',
              onPressed: () => setState(() => all = true),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final monthOf = widget.monthAhead;
    final dues = period == DuePeriod.week
        ? widget.week
        : ahead == 0 || monthOf == null
        ? widget.month
        : monthOf(addMonths(widget.month.today, ahead));
    final list = view == DuesView.list;
    final overdue = day == null || list
        ? dues.overdue
        : dues.overdue.where((i) => i.date == day).toList();
    final upcoming = day == null || list
        ? dues.coming
        : dues.coming.where((i) => i.date == day).toList();
    final paid = day == null || list
        ? dues.paid
        : dues.paid.where((p) => p.date == day).toList();
    void pickPeriod(DuePeriod p) {
      widget.onPeriod?.call(p);
      widget.onAhead?.call(0);
      setState(() {
        _period = p;
        _ahead = 0;
        day = null;
        all = false;
      });
    }

    // "in the next 7 days", "this month", "in December".
    final span = dues.month == null
        ? period == DuePeriod.week
              ? 'in the next 7 days'
              : 'this month'
        : 'in ${monthWords(dues.month!, dues.today)}';
    // On This month: ‹ month › to step back to the oldest scheduled payment
    // (at most twelve) and forward through the next twelve.
    final months = period == DuePeriod.month && monthOf != null
        ? Padding(
            padding: const EdgeInsets.only(bottom: Space.sm),
            // One row: ‹ month ›, and Today at its end once I've moved
            // (picked 26 November; a text link wrapped on a phone). It
            // measures itself: the month's full name with a labelled Today
            // when they fit, then "Dec 2026", then Today as an icon, so the
            // month stays on one line on a narrow phone too.
            child: LayoutBuilder(
              builder: (context, box) {
                final text = Theme.of(context).textTheme;
                double width(String words, TextStyle? style) {
                  final painter = TextPainter(
                    text: TextSpan(text: words, style: style),
                    textDirection: Directionality.of(context),
                    textScaler: MediaQuery.textScalerOf(context),
                    maxLines: 1,
                  )..layout();
                  final w = painter.width;
                  painter.dispose();
                  return w;
                }

                final full = lifeMonthWords(dues.start);
                final short = shortMonthWords(dues.start);
                final target = hitTarget(context);
                final room = box.maxWidth - target * 2;
                // ChipButton: its padding, icon, gap and label.
                final chip = ahead == 0
                    ? 0.0
                    : Space.md * 2 +
                          Space.lg +
                          Space.xs +
                          Space.xxs +
                          width('Today', text.labelMedium) +
                          Space.xs;
                final icon = ahead == 0 ? 0.0 : target;
                bool fits(String words, double end) =>
                    width(words, text.labelLarge) + end <= room;
                final (words, labelled) = fits(full, chip)
                    ? (full, true)
                    : fits(short, chip)
                    ? (short, true)
                    : fits(full, icon)
                    ? (full, false)
                    : (short, false);
                return Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          AppIconButton(
                            key: const ValueKey('dues-month-back'),
                            icon: Icons.chevron_left,
                            tooltip: 'Previous month',
                            onPressed: ahead <= -widget.behind
                                ? null
                                : () => moveMonth(ahead - 1),
                          ),
                          // Wraps only at text sizes nothing else fits.
                          Flexible(
                            child: Text(
                              words,
                              key: const ValueKey('dues-month'),
                              semanticsLabel: full,
                              style: text.labelLarge,
                            ),
                          ),
                          AppIconButton(
                            key: const ValueKey('dues-month-next'),
                            icon: Icons.chevron_right,
                            tooltip: 'Next month',
                            onPressed: ahead >= duesMonthsAhead
                                ? null
                                : () => moveMonth(ahead + 1),
                          ),
                        ],
                      ),
                    ),
                    if (ahead != 0)
                      labelled
                          ? Tooltip(
                              message: 'Go to the current month',
                              child: ChipButton(
                                'Today',
                                key: const ValueKey('dues-month-now'),
                                icon: Icons.today_outlined,
                                spoken: 'Go to the current month',
                                onPressed: () => moveMonth(0),
                              ),
                            )
                          : AppIconButton(
                              key: const ValueKey('dues-month-now'),
                              icon: Icons.today_outlined,
                              tooltip: 'Go to the current month',
                              onPressed: () => moveMonth(0),
                            ),
                  ],
                );
              },
            ),
          )
        : null;
    return OverviewCard(
      title: 'Due and overdue',
      caption: widget.caption,
      // The figures for the period on show, whichever day is picked.
      info: () => showFormulas(
        context,
        title: 'Due and overdue',
        hidden: widget.hidden,
        unavailable: !widget.available,
        seeAll: widget.seeAll,
        lines: duesFormulas(
          widget.amount,
          label: dues.dueLabel,
          upcoming: [for (final i in dues.upcoming) i.amount],
          overdue: [for (final i in dues.overdue) i.amount],
          expected: [for (final i in dues.expected) i.amount],
          paid: [for (final p in dues.paid) p.amount],
          total: list,
          past: dues.past,
        ),
      ),
      stackBelow: periodBase + rowBase + Space.xxxl,
      trailing: MiniSegmented<DuePeriod>(
        key: const ValueKey('dues-period'),
        label: 'Period',
        options: [for (final p in DuePeriod.values) (p, p.label)],
        selected: period,
        onSelected: pickPeriod,
      ),
      // How the card lays out its items, from a menu in the corner.
      corner: AppMenuAnchor(
        useRootOverlay: true,
        alignmentOffset: const Offset(0, Space.xs),
        menuChildren: [
          for (final (v, icon) in [
            (DuesView.calendar, Icons.calendar_month_outlined),
            (DuesView.list, Icons.view_list_outlined),
          ])
            MenuItemButton(
              key: ValueKey(v),
              leadingIcon: Icon(icon),
              trailingIcon: v == view ? const Icon(Icons.check) : null,
              onPressed: () {
                widget.onView?.call(v);
                setState(() {
                  _view = v;
                  day = null;
                  all = false;
                });
              },
              child: Text(v.label),
            ),
          ...widget.menu,
        ],
        builder: (context, controller, _) => AppIconButton(
          key: const ValueKey('dues-view'),
          icon: Icons.settings_outlined,
          tooltip: 'Layout: ${view.label}',
          onPressed: () =>
              controller.isOpen ? controller.close() : controller.open(),
        ),
      ),
      child: SwipeChoices<DuePeriod>(
        choices: DuePeriod.values,
        selected: period,
        onSelected: pickPeriod,
        child: !widget.available
            ? const NotAvailable(
                'Dues show once your first download is complete.',
              )
            : dues.isEmpty
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ?months,
                  EmptyState(
                    icon: Icons.event_available_outlined,
                    title: 'Nothing ${dues.past ? 'paid or due' : 'due'} $span',
                    message: 'Debts, card statements and recurring bills you track show here when they are due.',
                  ),
                ],
              )
            : list
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ?months,
                  DuesList(
                    dues: dues,
                    amount: widget.amount,
                    onOpen: widget.onOpen,
                    onPaid: widget.onPaid,
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ?months,
                  DueFigures(dues: dues, amount: widget.amount),
                  const SizedBox(height: Space.md),
                  // A swipe on the month's calendar changes the month; one
                  // anywhere else on the card still changes week and month.
                  // This sits deeper, so it wins only on the calendar.
                  if (months != null)
                    SwipeChoices<int>(
                      key: const ValueKey('dues-month-swipe'),
                      choices: [
                        for (var i = -widget.behind; i <= duesMonthsAhead; i++)
                          i,
                      ],
                      selected: ahead,
                      onSelected: moveMonth,
                      child: DueCalendar(
                        dues: dues,
                        selected: day,
                        onSelected: (d) => setState(() {
                          day = day == d ? null : d;
                          all = false;
                        }),
                      ),
                    )
                  else
                    DueCalendar(
                      dues: dues,
                      selected: day,
                      onSelected: (d) => setState(() {
                        day = day == d ? null : d;
                        all = false;
                      }),
                    ),
                  const SizedBox(height: Space.sm),
                  if (day != null)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: CardLink(
                        period == DuePeriod.week && dues.month == null
                            ? 'Show all 7 days'
                            : 'Show the whole month',
                        icon: Icons.close,
                        onPressed: () => setState(() => day = null),
                      ),
                    ),
                  // A whole group comes and goes as one entry (0.9, §10): a
                  // payment I log that empties Still due, or starts Paid,
                  // still moves.
                  AnimatedEntries(
                    children: [
                      for (final (n, g) in <Widget>[
                        if (overdue.isNotEmpty)
                          group(
                            'Overdue',
                            overdue,
                            row,
                            overdue: true,
                            id: 'overdue',
                          ),
                        if (upcoming.isNotEmpty)
                          group(
                            day == null ? dues.dueLabel : civilLabel(day!),
                            upcoming,
                            row,
                            id: 'due',
                          ),
                        // What I logged as paid, newest first, under what's
                        // still due (0.9, §9).
                        if (paid.isNotEmpty)
                          group(
                            'Paid',
                            paid,
                            (p) => paidRow(
                              p,
                              dues.today,
                              widget.amount,
                              widget.onPaid,
                            ),
                            id: 'paid',
                          ),
                      ].indexed)
                        Padding(
                          key: g.key,
                          padding: EdgeInsets.only(
                            top: n > 0 ? Space.sm : 0,
                          ),
                          child: g,
                        ),
                    ],
                  ),
                  if (overdue.isEmpty && upcoming.isEmpty && paid.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(Space.md),
                      child: Text(
                        'Nothing due on ${civilLabel(day!)}.',
                        style: Theme.of(context).textTheme.bodyMedium
                            ?.copyWith(color: CraftTheme.of(context).secondary),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

/// The period's days as a `MonthGrid`, each with its dues. Tapping a day
/// filters the rows.
class DueCalendar extends StatelessWidget {
  const DueCalendar({
    super.key,
    required this.dues,
    required this.selected,
    required this.onSelected,
  });
  final OverviewDues dues;
  final String? selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) => MonthGrid(
    days: [
      for (final (date, items) in dues.days)
        (date: date, count: items.length, late: items.any((i) => i.days < 0)),
    ],
    today: dues.today,
    selected: selected,
    onSelected: onSelected,
    strip: dues.period == DuePeriod.week,
    // A check marks a day with something paid (0.9, §9).
    paid: {for (final p in dues.paid) p.date},
    spoken: (day) {
      final paid = dues.paidOn(day.date);
      return [
        civilLabel(day.date),
        if (day.date == dues.today) 'today',
        if (paid > 0) '$paid paid',
        if (day.count == 0 && paid == 0)
          'nothing due'
        else if (day.count > 0)
          day.late
              ? '${_plural(day.count, 'item')}, overdue'
              : '${_plural(day.count, 'item')} due',
      ].join(', ');
    },
  );
}

/// R4: payoff progress per debt, by its payment schedule, most urgent first:
/// one bar segment per scheduled payment. Wide cards lay each debt out as a
/// table row.
class DebtProgressCard extends StatelessWidget {
  const DebtProgressCard({
    super.key,
    required this.debts,
    required this.amount,
    required this.onOpen,
    this.available = true,
    this.hidden = false,
  });
  final List<DebtProgress> debts;
  final Amount amount;
  final VoidCallback onOpen;
  final bool available, hidden;

  static const shown = 6;

  static Widget pill(DebtProgress d) => d.closed
      ? const StatusPill(
          'Closed',
          icon: Icons.check_circle_outline,
          tone: PillTone.success,
        )
      : d.settled
      ? const StatusPill.settled()
      : d.scheduleFinished
      ? const StatusPill(
          'Schedule finished',
          icon: Icons.event_available_outlined,
          tone: PillTone.warning,
        )
      : duePill(d.due.status!);

  /// The debt's name with its [pill] at the end of the same line. When
  /// both don't fit, the pill moves under the name, never into it.
  static Widget titleLine(DebtProgress d, TextStyle? style) => Wrap(
    spacing: Space.sm,
    runSpacing: Space.xs,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text(d.debt.title, style: style),
      pill(d),
    ],
  );

  /// The line under the bar. With amounts hidden it keeps to the count.
  /// A debt with payments before tracking (0.9, §3) counts the lender's
  /// way, "5 of 12 · 7 left · ₱13,892.66 to pay", since not all of them
  /// were logged; every other debt reads as before.
  static String progressLine(
    DebtProgress d,
    Amount amount, {
    bool hidden = false,
  }) {
    final all = d.before > 0
        ? 'All ${_plural(d.total, 'payment')} made'
        : 'All ${_plural(d.total, 'payment')} logged';
    return d.closed
        ? 'Closed with a payoff'
        : d.settled
        ? d.onePayment
              ? 'Payment logged'
              : d.scheduled
              ? all
              : 'Nothing left to pay'
        : d.scheduleFinished
        ? hidden
              ? d.onePayment
                    ? 'Payment logged'
                    : all
              : '${d.onePayment ? 'Payment logged' : all} · ${amount(d.outstanding)} still owed'
        : !d.scheduled
        ? 'No payment schedule yet'
        : d.onePayment
        ? hidden
              ? 'One payment on ${civilLabel(d.rows.single.date)}'
              : 'One payment on ${civilLabel(d.rows.single.date)} · ${amount(d.scheduledLeft)} left'
        : d.before > 0
        ? hidden
              ? '${d.done} of ${d.total} · ${d.left} left'
              : '${d.done} of ${d.total} · ${d.left} left · ${amount(d.scheduledLeft)} to pay'
        : hidden
        ? '${d.done} of ${_plural(d.total, 'payment')} logged'
        : '${d.done} of ${_plural(d.total, 'payment')} logged · ${amount(d.scheduledLeft)} of ${amount(d.scheduledTotal)} left';
  }

  /// The debt's statement of payments before tracking (0.9, §3): "5
  /// payments before you started tracking", or null with none.
  static String? beforeLine(DebtProgress d) => d.before == 0
      ? null
      : '${_plural(d.before, 'payment')} before you started tracking';

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    Widget bar(DebtProgress d) => d.fraction == null
        ? const SizedBox.shrink()
        : SegmentBar(
            done: d.finished ? d.total : d.done,
            total: d.total,
            fraction: d.fraction,
            before: d.before,
          );
    Widget line(DebtProgress d) => Text(
      progressLine(d, amount, hidden: hidden),
      style: text.bodySmall?.copyWith(color: c.secondary),
    );
    Widget owed(DebtProgress d) =>
        MoneyAmount(amount(d.outstanding), kind: MoneyKind.owed);
    // One width for every row's amount, so the columns line up.
    final amountWidth = moneyColumnWidth(context, [
      for (final d in debts.take(shown)) amount(d.outstanding),
    ]);
    Widget item(DebtProgress d, bool table) => Semantics(
      label:
          'Payoff progress for ${d.debt.title}: ${progressLine(d, amount, hidden: hidden)}',
      child: Pressable(
        key: ValueKey('debt-progress-${d.debt.actionId}'),
        onTap: onOpen,
        padding: const EdgeInsets.symmetric(
          horizontal: ListRow.horizontalPadding,
          vertical: Space.md,
        ),
        child: table
            ? Row(
                children: [
                  Expanded(flex: 4, child: titleLine(d, text.titleSmall)),
                  const SizedBox(width: Space.lg),
                  Expanded(
                    flex: 5,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        bar(d),
                        const SizedBox(height: Space.xs + Space.xxs),
                        line(d),
                      ],
                    ),
                  ),
                  const SizedBox(width: Space.lg),
                  SizedBox(
                    width: amountWidth,
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: owed(d),
                    ),
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LabelAmount(
                    label: titleLine(d, text.titleSmall),
                    amount: owed(d),
                  ),
                  if (d.fraction != null) ...[
                    const SizedBox(height: Space.sm),
                    bar(d),
                  ],
                  const SizedBox(height: Space.xs),
                  line(d),
                ],
              ),
      ),
    );
    final scheduled = [
      for (final d in debts.take(shown))
        if (d.scheduled && !d.closed && !d.settled)
          (d.debt.title, d.scheduledTotal, d.scheduledLeft, d.onePayment),
    ];
    return OverviewCard(
      title: 'Debt payoff',
      caption: 'Progress by payment schedule · one bar step per payment',
      // Nothing to explain until a debt with a schedule is there.
      info: scheduled.isEmpty
          ? null
          : () => showFormulas(
              context,
              title: 'Debt payoff',
              hidden: hidden,
              unavailable: !available,
              seeAll: onOpen,
              lines: debtPayoffFormulas(amount, scheduled),
            ),
      trailing: debts.isEmpty
          ? null
          : CardLink('View debts', onPressed: onOpen),
      child: !available
          ? const NotAvailable(
              'Debts show once your first download is complete.',
            )
          : debts.isEmpty
          ? EmptyState(
              icon: Icons.account_balance_outlined,
              title: 'No debts yet',
              message: 'Debts you add show their payments and progress here.',
              action: AppButton.secondary('Open Debts', onPressed: onOpen),
            )
          : LayoutBuilder(
              builder: (context, box) {
                final table = !narrowAt(context, box.maxWidth, tableBase);
                return ListGroup(
                  children: [for (final d in debts.take(shown)) item(d, table)],
                );
              },
            ),
    );
  }
}

/// O12: a few plain sentences about what stands out.
class InsightsCard extends StatelessWidget {
  const InsightsCard({super.key, required this.insights});
  final List<String> insights;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    return OverviewCard(
      title: 'At a glance',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, line) in insights.indexed) ...[
            if (i > 0) const SizedBox(height: Space.md),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: Space.xxs),
                  child: Icon(
                    Icons.auto_awesome_outlined,
                    size: Space.lg,
                    color: c.primary,
                  ),
                ),
                const SizedBox(width: Space.sm),
                Expanded(child: Text(line, style: text.bodyMedium)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// O3: this month's spending by category as a donut, with a legend of each
/// category's share and amount. Shares are of the positive spending total.
/// Hovering or tapping a section or legend row shows that category's name,
/// share and amount in the donut's hole and highlights its row.
class CategoryCard extends StatefulWidget {
  const CategoryCard({
    super.key,
    required this.categories,
    required this.amount,
    required this.caption,
    this.onOpen,
    this.available = true,
    this.hidden = false,
    this.title = 'Spending by category',
    this.emptyTitle = 'No spending this month',
    this.emptyMessage = 'Expenses you log this month show here by category.',
    this.unavailable,
  });
  final List<(String, BigInt)> categories;
  final Amount amount;
  final String caption, title, emptyTitle, emptyMessage;
  final VoidCallback? onOpen;
  final bool available, hidden;

  /// Replaces the chart, saying why it can't be drawn.
  final Widget? unavailable;

  @override
  State<CategoryCard> createState() => _CategoryCardState();
}

class _CategoryCardState extends State<CategoryCard> {
  int? selected;

  void select(int? index) {
    if (index != selected) setState(() => selected = index);
  }

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final amount = widget.amount;
    final shares = categoryShares(widget.categories);
    final total = sumMinor(shares.map((s) => s.$2));
    final colors = [
      ...c.chartSeries.take(shares.length > 5 ? 5 : shares.length),
      if (shares.length > 5) c.chartSeries.last,
    ];
    // A selection from earlier data that no longer exists shows nothing.
    final current = selected != null && selected! < shares.length
        ? selected
        : null;
    String share(int i) {
      final bp = shareBasisPoints(shares[i].$2, total);
      return bp == null ? '' : percentLabel(bp);
    }

    // One width for every row, so the shares line up whatever each amount's
    // length.
    final moneyWidth = moneyColumnWidth(context, [
      for (final s in shares) amount(s.$2),
    ]);

    Widget legendRow(int i) {
      final (name, value) = shares[i];
      final swatch = ExcludeSemantics(
        child: Container(
          width: Space.sm + Space.xxs,
          height: Space.sm + Space.xxs,
          decoration: BoxDecoration(
            color: colors[i],
            borderRadius: BorderRadius.circular(Space.xxs),
          ),
        ),
      );
      final title = Text(
        name,
        style: i == current
            ? text.bodyMedium?.copyWith(fontWeight: FontWeight.w600)
            : text.bodyMedium,
      );
      final percent = Text(
        share(i),
        style: text.bodySmall?.copyWith(
          color: c.secondary,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      );
      final money = MoneyAmount(amount(value));
      // Wide: name, share and amount on one line. Narrower: the share over
      // the amount, with the swatch and name centered beside them. Only a
      // very narrow legend puts the amount on a line of its own.
      final row = LayoutBuilder(
        builder: (context, box) {
          if (narrowAt(context, box.maxWidth, Space.xxxl * 4)) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    swatch,
                    const SizedBox(width: Space.sm),
                    Expanded(child: title),
                    percent,
                  ],
                ),
                Align(alignment: AlignmentDirectional.centerEnd, child: money),
              ],
            );
          }
          final wide = !narrowAt(context, box.maxWidth);
          return Row(
            children: [
              swatch,
              const SizedBox(width: Space.sm),
              Expanded(child: title),
              const SizedBox(width: Space.md),
              if (wide) ...[
                percent,
                const SizedBox(width: Space.md),
                SizedBox(
                  width: moneyWidth,
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: money,
                  ),
                ),
              ] else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [percent, money],
                ),
            ],
          );
        },
      );
      return MouseRegion(
        onEnter: (_) => select(i),
        onExit: (_) => select(null),
        child: Semantics(
          button: true,
          selected: i == current,
          child: Pressable(
            key: ValueKey('category-$i'),
            onTap: () => select(i),
            color: i == current ? c.selection : null,
            hoverColor: c.selection,
            padding: const EdgeInsets.symmetric(
              horizontal: Space.xs,
              vertical: Space.xxs,
            ),
            child: row,
          ),
        ),
      );
    }

    final center = current == null
        ? Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Top category',
                style: text.bodySmall?.copyWith(color: c.secondary),
              ),
              Text(
                shares.isEmpty ? '' : shares.first.$1,
                textAlign: TextAlign.center,
                style: text.titleSmall,
              ),
            ],
          )
        : Column(
            key: const ValueKey('category-selected'),
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                shares[current].$1,
                textAlign: TextAlign.center,
                style: text.bodySmall?.copyWith(color: c.secondary),
              ),
              Text(
                share(current),
                style: text.headlineSmall?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Text(
                amount(shares[current].$2),
                style: text.bodySmall?.copyWith(
                  color: c.secondary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          );

    final open = widget.onOpen;
    return OverviewCard(
      title: widget.title,
      centered: true,
      caption: widget.caption,
      // A filter the card can't answer, or nothing to share, explains
      // nothing.
      info:
          widget.unavailable != null ||
              (widget.available && !widget.hidden && shares.isEmpty)
          ? null
          : () => showFormulas(
              context,
              title: widget.title,
              hidden: widget.hidden,
              unavailable: !widget.available,
              seeAll: open,
              lines: categoryFormulas(amount, shares),
            ),
      trailing: open == null ? null : CardLink('View report', onPressed: open),
      child: !widget.available
          ? const NotAvailable('Spending shows once your records are complete.')
          : widget.unavailable != null
          ? widget.unavailable!
          : widget.hidden
          ? const AmountsHidden()
          : shares.isEmpty
          ? EmptyState(
              icon: Icons.pie_chart_outline,
              title: widget.emptyTitle,
              message: widget.emptyMessage,
            )
          : LayoutBuilder(
              builder: (context, box) {
                final donut = OverviewDonut(
                  values: [for (final s in shares) s.$2],
                  colors: colors,
                  selected: current,
                  onSelected: select,
                  semanticsLabel:
                      'Spending by category: ${[for (final s in shares) '${s.$1} ${amount(s.$2)}'].join(', ')}.',
                  center: center,
                );
                final legend = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < shares.length; i++) ...[
                      if (i > 0) const SizedBox(height: Space.xxs),
                      legendRow(i),
                    ],
                  ],
                );
                return narrowAt(context, box.maxWidth, tableBase - Space.xxxl)
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(child: donut),
                          const SizedBox(height: Space.lg),
                          legend,
                        ],
                      )
                    : Row(
                        children: [
                          donut,
                          const SizedBox(width: Space.xl),
                          Expanded(child: legend),
                        ],
                      );
              },
            ),
    );
  }
}

/// How the spending hero card draws the month.
enum SpendingView {
  daily('Daily'),
  running('Running');

  const SpendingView(this.label);
  final String label;
}

/// O4 + O5: this month's spending as the wide hero chart. "Daily" shows a
/// bar per day; "Running" shows the running total against the same days of
/// last month.
class SpendingCard extends StatefulWidget {
  const SpendingCard({
    super.key,
    required this.daily,
    required this.comparison,
    required this.amount,
    required this.caption,
    required this.range,
    this.top,
    this.available = true,
    this.hidden = false,
  });
  final List<(String, BigInt)> daily;
  final SpendingComparison? comparison;

  /// The largest spending category this month, when there is one.
  final (String, BigInt)? top;
  final Amount amount;
  final String caption, range;
  final bool available, hidden;
  @override
  State<SpendingCard> createState() => _SpendingCardState();
}

class _SpendingCardState extends State<SpendingCard> {
  SpendingView view = SpendingView.daily;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final amount = widget.amount, daily = widget.daily;
    final comparison = widget.comparison;
    final total = sumMinor(daily.map((d) => d.$2));
    final empty =
        daily.every((d) => d.$2 == BigInt.zero) &&
        (comparison == null || comparison.previousTotal == BigInt.zero);
    String? dayLabel(int i) => (i % 7 == 0) ? '${i + 1}' : null;
    final peak = daily.isEmpty
        ? null
        : daily.reduce((a, b) => b.$2 > a.$2 ? b : a);
    final current = c.chartSeries.first, previous = c.chartSeries.last;
    Widget chart() => switch (view) {
      SpendingView.daily => OverviewBarChart(
        height: heroChartHeight,
        values: [for (final d in daily) d.$2],
        label: dayLabel,
        tooltip: (i) => '${civilLabel(daily[i].$1)}\n${amount(daily[i].$2)}',
        semanticsLabel:
            'Daily spending, ${widget.range}. Highest on ${peak == null ? '' : civilLabel(peak.$1)}: ${peak == null ? '' : amount(peak.$2)}.',
      ),
      SpendingView.running => OverviewLineChart(
        height: heroChartHeight,
        lines: [
          (
            values: SpendingComparison.running(comparison!.current),
            color: current,
            dashed: false,
            fill: true,
          ),
          (
            values: SpendingComparison.running(comparison.previous),
            color: previous,
            dashed: true,
            fill: false,
          ),
        ],
        label: dayLabel,
        tooltip: (line, i) {
          final days = line == 0 ? comparison.current : comparison.previous;
          final running = SpendingComparison.running(days)[i];
          return '${line == 0 ? 'This month' : 'Last month'}, day ${i + 1}\n${amount(running)}';
        },
        semanticsLabel:
            'Spending so far this month ${amount(comparison.currentTotal)}; by the same day last month ${amount(comparison.previousTotal)}.',
      ),
    };
    return OverviewCard(
      title: 'Spending this month',
      caption: widget.caption,
      stackBelow: periodBase + rowBase,
      info: widget.available && !widget.hidden && empty
          ? null
          : () => showFormulas(
              context,
              title: 'Spending this month',
              hidden: widget.hidden,
              unavailable: !widget.available,
              lines: spendingChartFormulas(
                amount,
                days: [for (final d in daily) d.$2],
                peak: peak == null ? null : (civilLabel(peak.$1), peak.$2),
                before: comparison?.previousTotal,
                beforeName: 'Last month by now',
              ),
            ),
      trailing: comparison == null
          ? null
          : MiniSegmented<SpendingView>(
              key: const ValueKey('spending-view'),
              label: 'Chart',
              options: [for (final v in SpendingView.values) (v, v.label)],
              selected: view,
              onSelected: (v) => setState(() => view = v),
            ),
      child: SwipeChoices<SpendingView>(
        choices: comparison == null ? [view] : SpendingView.values,
        selected: view,
        onSelected: (v) => setState(() => view = v),
        child: !widget.available
            ? const NotAvailable('Charts show once your records are complete.')
            : widget.hidden
            ? const AmountsHidden()
            : empty
            ? const EmptyState(
                icon: Icons.bar_chart,
                title: 'No spending this month',
                message: 'Spending shows here as you log expenses.',
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: Space.md,
                    runSpacing: Space.xs,
                    children: [
                      MoneyAmount(
                        amount(total),
                        size: MoneySize.tile,
                        textAlign: TextAlign.start,
                      ),
                      if (comparison != null)
                        ChangeLine(
                          basisPoints: changeBasisPoints(
                            comparison.currentTotal,
                            comparison.previousTotal,
                          ),
                          versus:
                              'vs ${overviewSpan(comparison.previousStart, comparison.previousEnd)}',
                          meaning: ChangeMeaning.riseIsBad,
                        ),
                    ],
                  ),
                  const SizedBox(height: Space.lg),
                  chart(),
                  const SizedBox(height: Space.sm),
                  if (view == SpendingView.running)
                    ChartLegend(
                      entries: [
                        (label: 'This month', color: current, dashed: false),
                        (label: 'Last month', color: previous, dashed: true),
                      ],
                    ),
                  const SizedBox(height: Space.md),
                  StatStrip(
                    key: const ValueKey('spending-stats'),
                    stats: [
                      if (peak != null)
                        (
                          label: 'Highest day',
                          value: amount(peak.$2),
                          detail: peak.$2 == BigInt.zero
                              ? null
                              : civilLabel(peak.$1),
                        ),
                      (
                        label: 'Days with spending',
                        value:
                            '${daily.where((d) => d.$2 > BigInt.zero).length} of ${daily.length}',
                        detail: null,
                      ),
                      if (widget.top case final top?)
                        (
                          label: 'Top category',
                          value: top.$1,
                          detail: amount(top.$2),
                        ),
                      if (comparison != null)
                        (
                          label: 'Last month by now',
                          value: amount(comparison.previousTotal),
                          detail: 'By ${civilLabel(comparison.previousEnd)}',
                        ),
                    ],
                  ),
                  // Room between the figures above and the disclosure.
                  const SizedBox(height: Space.lg),
                  ChartValues(
                    rows: [
                      for (final d in daily)
                        if (d.$2 != BigInt.zero)
                          (civilLabel(d.$1), amount(d.$2)),
                    ],
                  ),
                ],
              ),
      ),
    );
  }
}

/// O6: what you owe at each month end, then today, with the figures that
/// matter most beside it and what each debt holds of the total.
class OwedCard extends StatelessWidget {
  OwedCard({
    super.key,
    required this.owed,
    required this.debts,
    required this.amount,
    required this.monthLabel,
    this.available = true,
    this.hidden = false,
    BigInt? openings,
    this.openingsCount = 0,
  }) : openings = openings ?? BigInt.zero;

  /// What Add a debt records put on what you owe since last month's end
  /// (`debtOpeningsBetween`, 0.9, §3): debts I already had, so "Since end
  /// of …" leaves them out of Added. The line still draws them as recorded.
  final BigInt openings;
  final int openingsCount;

  /// Month ends, then today (`debtBalanceByMonth`).
  final List<(String, BigInt)> owed;

  /// Each debt with what you owe on it today (the Debts screen's records).
  final List<DebtProgress> debts;
  final Amount amount;

  /// "Sep", or "Today" for today.
  final String Function(String date) monthLabel;
  final bool available, hidden;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    // The theme's first series, purple, as the other charts (24 November).
    final color = c.chartSeries.first;
    final now = owed.last.$2, before = owed[owed.length - 2];
    final change = now - before.$2 - openings;
    final peak = owed.reduce((a, b) => b.$2 > a.$2 ? b : a);
    final byDebt = debts.where((d) => d.outstanding > BigInt.zero).toList()
      ..sort((a, b) => b.outstanding.compareTo(a.outstanding));
    final total = sumMinor(byDebt.map((d) => d.outstanding));
    return OverviewCard(
      title: 'What you owe over time',
      caption: 'At each month end, then today',
      info: available && !hidden && owed.every((p) => p.$2 == BigInt.zero)
          ? null
          : () => showFormulas(
              context,
              title: 'What you owe over time',
              hidden: hidden,
              unavailable: !available,
              lines: owedChartFormulas(
                amount,
                now: now,
                before: before.$2,
                beforeLabel: monthLabel(before.$1),
                peak: peak.$2,
                peakLabel: monthLabel(peak.$1),
                openings: openings,
              ),
            ),
      child: !available
          ? const NotAvailable('Charts show once your records are complete.')
          : hidden
          ? const AmountsHidden()
          : owed.every((p) => p.$2 == BigInt.zero)
          ? const EmptyState(
              icon: Icons.show_chart,
              title: 'No debts to chart',
              message: 'What you owe at each month end shows here once you add a debt.',
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OverviewLineChart(
                  lines: [
                    (
                      values: [for (final p in owed) p.$2],
                      color: color,
                      dashed: false,
                      fill: true,
                    ),
                  ],
                  label: (i) => i < owed.length ? monthLabel(owed[i].$1) : null,
                  tooltip: (_, i) =>
                      '${civilLabel(owed[i].$1)}\n${amount(owed[i].$2)}',
                  semanticsLabel:
                      'What you owe: ${[for (final p in owed) '${monthLabel(p.$1)} ${amount(p.$2)}'].join(', ')}.',
                ),
                const SizedBox(height: Space.md),
                StatStrip(
                  key: const ValueKey('owed-stats'),
                  roll: true,
                  stats: [
                    (label: 'Today', value: amount(now), detail: null),
                    (
                      label: 'Since end of ${monthLabel(before.$1)}',
                      value: amount(change.abs()),
                      detail: change < BigInt.zero
                          ? 'Paid down'
                          : change > BigInt.zero
                          ? 'Added'
                          : 'No change',
                    ),
                    (
                      label: 'Highest',
                      value: amount(peak.$2),
                      detail: monthLabel(peak.$1),
                    ),
                  ],
                ),
                if (openings > BigInt.zero) ...[
                  const SizedBox(height: Space.sm),
                  Text(
                    'Not counted as added: ${amount(openings)} you already '
                    'owed when you added ${openingsCount == 1 ? '1 debt' : '$openingsCount debts'}.',
                    key: const ValueKey('owed-openings'),
                    style: text.bodySmall?.copyWith(color: c.secondary),
                  ),
                ],
                if (byDebt.isNotEmpty) ...[
                  const SizedBox(height: Space.lg),
                  Text(
                    'By debt',
                    style: text.labelMedium?.copyWith(color: c.secondary),
                  ),
                  const SizedBox(height: Space.sm),
                  for (final (i, d) in byDebt.indexed) ...[
                    if (i > 0) const SizedBox(height: Space.md),
                    LabelAmount(
                      label: Text(d.debt.title, style: text.bodyMedium),
                      amount: MoneyAmount(
                        amount(d.outstanding),
                        kind: MoneyKind.owed,
                      ),
                    ),
                    const SizedBox(height: Space.xs),
                    SlimBar(
                      fraction:
                          (shareBasisPoints(d.outstanding, total) ?? 0) / 10000,
                      color: color,
                    ),
                  ],
                ],
                // Room between the figures above and the disclosure.
                const SizedBox(height: Space.lg),
                ChartValues(
                  rows: [
                    for (final p in owed) (civilLabel(p.$1), amount(p.$2)),
                  ],
                ),
              ],
            ),
    );
  }
}

/// "1–30 Sep", or "28 Sep – 4 Oct" across months.
String overviewSpan(String from, String to) {
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  final a = DateTime.parse(from), b = DateTime.parse(to);
  return a.month == b.month && a.year == b.year
      ? '${a.day}–${b.day} ${months[b.month - 1]}'
      : '${a.day} ${months[a.month - 1]} – ${b.day} ${months[b.month - 1]}';
}

/// One activity row: what, when, its category and its amount.
typedef ActivityRow = ({
  IconData icon,
  String title,
  String date,
  String category,
  String? amount,
  VoidCallback onTap,
});

/// O11 and the largest expenses: a table with Date, Description, Category
/// and Amount columns when wide, a list of rows when narrow.
class ActivityCard extends StatelessWidget {
  const ActivityCard({
    super.key,
    required this.title,
    required this.rows,
    required this.empty,
    this.caption,
    this.action,
    this.footer,
    this.menus,
  });
  final String title;
  final String? caption;
  final List<ActivityRow> rows;
  final Widget empty;
  final Widget? action, footer;

  /// Each row's ⋯ (Log again), in the rows' order; a null keeps that row's
  /// space empty. Null leaves the rows without the space.
  final List<Widget?>? menus;

  Widget _withMenu(int i, Widget row) => menus == null
      ? row
      : RowWithMenu(row: row, menu: i < menus!.length ? menus![i] : null);

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final head = text.labelMedium?.copyWith(color: c.secondary);
    final rowHeight = isDesktop(context)
        ? Space.compactTwoLineRow
        : Space.target + Space.sm;
    // One width for every row's amount, so the columns line up.
    final amountWidth = moneyColumnWidth(context, [
      'Amount',
      for (final r in rows) r.amount,
    ]);
    Widget tableRow(ActivityRow r) => Semantics(
      container: true,
      onTap: r.onTap,
      button: true,
      label:
          '${r.title}, ${civilLabel(r.date)}, ${r.category}, ${r.amount ?? MoneyAmount.unknown}',
      excludeSemantics: true,
      child: Pressable(
        onTap: r.onTap,
        padding: const EdgeInsets.symmetric(horizontal: Space.sm),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: rowHeight),
          child: Row(
            children: [
              SizedBox(
                width: Space.xxxl * 2,
                child: Text(
                  civilLabel(r.date),
                  style: text.bodySmall?.copyWith(color: c.secondary),
                ),
              ),
              Expanded(
                flex: 3,
                child: Row(
                  children: [
                    Icon(r.icon, size: Space.lg, color: c.secondary),
                    const SizedBox(width: Space.sm),
                    Expanded(child: Text(r.title, style: text.bodyMedium)),
                  ],
                ),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                flex: 2,
                child: Text(
                  r.category,
                  style: text.bodySmall?.copyWith(color: c.secondary),
                ),
              ),
              const SizedBox(width: Space.md),
              SizedBox(
                width: amountWidth,
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: MoneyAmount(r.amount),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return OverviewCard(
      title: title,
      caption: caption,
      trailing: rows.isEmpty ? null : action,
      child: rows.isEmpty
          ? empty
          : LayoutBuilder(
              builder: (context, box) {
                if (narrowAt(context, box.maxWidth, tableBase)) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ListGroup(
                        leading: true,
                        children: [
                          for (final (i, r) in rows.indexed)
                            _withMenu(
                              i,
                              AdaptiveRow(
                                leading: r.icon,
                                title: r.title,
                                subtitle:
                                    '${civilLabel(r.date)} · ${r.category}',
                                trailing: MoneyAmount(r.amount),
                                onTap: r.onTap,
                              ),
                            ),
                        ],
                      ),
                      ?footer,
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ExcludeSemantics(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Space.sm,
                          vertical: Space.xs,
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: Space.xxxl * 2,
                              child: Text('Date', style: head),
                            ),
                            Expanded(
                              flex: 3,
                              child: Text('Description', style: head),
                            ),
                            const SizedBox(width: Space.md),
                            Expanded(
                              flex: 2,
                              child: Text('Category', style: head),
                            ),
                            const SizedBox(width: Space.md),
                            SizedBox(
                              width: amountWidth,
                              child: Text(
                                'Amount',
                                textAlign: TextAlign.end,
                                style: head,
                              ),
                            ),
                            if (menus != null)
                              const SizedBox(width: RowMenu.slot),
                          ],
                        ),
                      ),
                    ),
                    Divider(height: 1, color: c.divider),
                    for (final (i, r) in rows.indexed) ...[
                      if (i > 0) Divider(height: 1, color: c.divider),
                      _withMenu(i, tableRow(r)),
                    ],
                    ?footer,
                  ],
                );
              },
            ),
    );
  }
}
