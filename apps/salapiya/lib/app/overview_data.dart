import '../finance/planning_data.dart' show expectedOccurrences;
import '../local/finance_domain.dart';

/// Display-only derivations for the Overview (DESIGN_SYSTEM §8, Chat 6).
/// They group, count and add up exact values the domain already returns;
/// statuses come from `debtDueStatus`, and no money rule lives here. Dates
/// are civil `YYYY-MM-DD` strings, as `civilToday()` gives them.

DateTime _day(String date) => DateTime.parse('${date}T00:00:00Z');
String _iso(DateTime day) => day.toIso8601String().substring(0, 10);

String addCivilDays(String date, int days) =>
    _iso(_day(date).add(Duration(days: days)));

/// Calendar days from [from] to [to]; negative when [to] is earlier.
int civilDaysBetween(String from, String to) =>
    _day(to).difference(_day(from)).inDays;

String monthStart(String date) => '${date.substring(0, 7)}-01';

String monthEnd(String date) {
  final d = _day(date);
  return _iso(DateTime.utc(d.year, d.month + 1, 0));
}

/// The period toggle on the dues card. Since 0.9 (§7) the shorter one is the
/// next 7 days, not Monday to Sunday: on a Friday, Monday's payment is
/// already Due soon.
enum DuePeriod {
  week('Next 7 days'),
  month('This month');

  const DuePeriod(this.label);
  final String label;
}

/// W1: Monday to Sunday (ISO week). W2: the calendar month. Both inclusive.
/// Life's week; the dues use [duesRange].
(String, String) duePeriodRange(String today, DuePeriod period) =>
    switch (period) {
      DuePeriod.week => (
        addCivilDays(today, 1 - _day(today).weekday),
        addCivilDays(today, 7 - _day(today).weekday),
      ),
      DuePeriod.month => (monthStart(today), monthEnd(today)),
    };

/// The dues' periods (0.9, §7): today and the six days after, or the
/// calendar month. Both inclusive.
(String, String) duesRange(String today, DuePeriod period) => switch (period) {
  DuePeriod.week => (today, addCivilDays(today, 6)),
  DuePeriod.month => (monthStart(today), monthEnd(today)),
};

/// One unpaid due row with the existing status rule applied.
class DueItem {
  DueItem(this.source, String today, {this.expected = false})
    : status = debtDueStatus(source.date, today),
      days = civilDaysBetween(today, source.date);
  final FinancialReminderSource source;

  /// A recurring date not added yet: listed, never counted as due.
  final bool expected;
  final DebtDueStatus status;

  /// Calendar days from today; negative when overdue.
  final int days;
  String get date => source.date;
  BigInt get amount => source.amount;
}

/// What is due, split for the dues card. W3: the period list starts today;
/// anything earlier is only under [overdue], however old.
class OverviewDues {
  OverviewDues._(
    this.today,
    this.period,
    this.start,
    this.end,
    this.overdue,
    this.upcoming, {
    this.month,
    this.expected = const [],
    this.paid = const [],
    this.past = false,
  });

  /// A month ahead of this one (since 0.8, A fuller Overview's review):
  /// everything due in it, overdue rows still on top as for this month, and
  /// recurring dates not added yet as [expected], outside the totals. Since
  /// 0.9 (§9) its [paid] rows too: paid early, by due date.
  factory OverviewDues.ahead(
    Iterable<FinancialReminderSource> sources,
    String today,
    String month, {
    Iterable<FinancialReminderSource> expected = const [],
    Iterable<PaidReminder> paid = const [],
  }) {
    final start = monthStart(month), end = monthEnd(month);
    final sorted = sources.toList()..sort(_byDate);
    bool inMonth(String date) =>
        date.compareTo(start) >= 0 && date.compareTo(end) <= 0;
    return OverviewDues._(
      today,
      DuePeriod.month,
      start,
      end,
      [
        for (final s in sorted)
          if (s.date.compareTo(today) < 0) DueItem(s, today),
      ],
      [
        for (final s in sorted)
          if (s.date.compareTo(today) >= 0 && inMonth(s.date))
            DueItem(s, today),
      ],
      month: start,
      expected: [
        for (final s in expected.toList()..sort(_byDate))
          if (inMonth(s.date)) DueItem(s, today, expected: true),
      ],
      paid: _newestPaid([
        for (final p in paid)
          if (inMonth(p.date)) p,
      ]),
    );
  }

  /// A month before this one (0.9, §9): only its own rows. What's still open
  /// from it is overdue and counted as Missed; what was paid sits on its due
  /// date. Other months' overdue rows aren't pinned on top here.
  factory OverviewDues.behind(
    Iterable<FinancialReminderSource> sources,
    String today,
    String month, {
    Iterable<PaidReminder> paid = const [],
  }) {
    final start = monthStart(month), end = monthEnd(month);
    bool inMonth(String date) =>
        date.compareTo(start) >= 0 && date.compareTo(end) <= 0;
    return OverviewDues._(
      today,
      DuePeriod.month,
      start,
      end,
      [
        for (final s in sources.toList()..sort(_byDate))
          if (inMonth(s.date) && s.date.compareTo(today) < 0)
            DueItem(s, today),
      ],
      const [],
      month: start,
      past: true,
      paid: _newestPaid([
        for (final p in paid)
          if (inMonth(p.date)) p,
      ]),
    );
  }

  static int _byDate(FinancialReminderSource a, FinancialReminderSource b) {
    final byDate = a.date.compareTo(b.date);
    return byDate != 0 ? byDate : a.title.compareTo(b.title);
  }

  /// Newest paid first, then by name.
  static List<PaidReminder> _newestPaid(List<PaidReminder> paid) => paid
    ..sort((a, b) {
      final byDay = b.paidOn.compareTo(a.paidOn);
      return byDay != 0 ? byDay : a.title.compareTo(b.title);
    });

  /// This month or the next 7 days. Since 0.9 (§9) [paid] rows due in the
  /// period are listed too, and so is anything paid today, so paying a
  /// payment never makes it vanish.
  factory OverviewDues.from(
    Iterable<FinancialReminderSource> sources,
    String today,
    DuePeriod period, {
    Iterable<PaidReminder> paid = const [],
  }) {
    final (start, end) = duesRange(today, period);
    final sorted = sources.toList()
      ..sort((a, b) {
        final byDate = a.date.compareTo(b.date);
        return byDate != 0 ? byDate : a.title.compareTo(b.title);
      });
    return OverviewDues._(
      today,
      period,
      start,
      end,
      [
        for (final s in sorted)
          if (s.date.compareTo(today) < 0) DueItem(s, today),
      ],
      [
        for (final s in sorted)
          if (s.date.compareTo(today) >= 0 && s.date.compareTo(end) <= 0)
            DueItem(s, today),
      ],
      paid: _newestPaid([
        for (final p in paid)
          if (p.paidOn == today ||
              (p.date.compareTo(start) >= 0 && p.date.compareTo(end) <= 0))
            p,
      ]),
    );
  }

  final String today, start, end;
  final DuePeriod period;
  final List<DueItem> overdue, upcoming;

  /// The first day of a month ahead or behind; null for the next 7 days or
  /// this month.
  final String? month;

  /// A month before this one: its open rows are Missed.
  final bool past;

  /// Recurring dates not added yet, in a month ahead.
  final List<DueItem> expected;

  /// What I logged as paid in the period, newest paid first (0.9, §9).
  final List<PaidReminder> paid;

  BigInt get overdueTotal => sumMinor(overdue.map((i) => i.amount));
  BigInt get upcomingTotal => sumMinor(upcoming.map((i) => i.amount));
  BigInt get expectedTotal => sumMinor(expected.map((i) => i.amount));
  BigInt get paidTotal => sumMinor(paid.map((p) => p.amount));

  /// A past month's payments still open: its overdue rows.
  BigInt get missedTotal => past ? overdueTotal : BigInt.zero;
  bool get isEmpty =>
      overdue.isEmpty && upcoming.isEmpty && expected.isEmpty && paid.isEmpty;

  /// "Due in the next 7 days", "Due this month", "Due in December", "Due in
  /// January 2027"; "Still due …" once something in the period is paid.
  String get dueLabel {
    final when = month == null
        ? period == DuePeriod.week
              ? 'in the next 7 days'
              : 'this month'
        : 'in ${monthWords(month!, today)}';
    return '${paid.isEmpty ? 'Due' : 'Still due'} $when';
  }

  /// What's due in the period and what's expected, by date.
  List<DueItem> get coming =>
      [...upcoming, ...expected]..sort((a, b) => _byDate(a.source, b.source));

  /// Every day of the period, each with its rows (overdue ones included), for
  /// the calendar strip.
  List<(String, List<DueItem>)> get days => [
    for (var d = start; d.compareTo(end) <= 0; d = addCivilDays(d, 1))
      (d, [...overdue, ...coming].where((i) => i.date == d).toList()),
  ];

  /// How many paid rows sit on [date].
  int paidOn(String date) => paid.where((p) => p.date == date).length;
}

/// Everything unpaid due on or before the later of the two period ends, or
/// through [through] for a month ahead. Overdue rows have no lookback limit
/// (W3); 1900 is the planning minimum.
List<FinancialReminderSource> overviewDueSources(
  LocalSnapshot s,
  String today, {
  String? through,
}) {
  final week = duesRange(today, DuePeriod.week).$2;
  final month = monthEnd(today);
  return namedDueSources(
    s,
    financialReminderSources(
      s,
      '1900-01-01',
      through ?? (week.compareTo(month) > 0 ? week : month),
      asOf: today,
    ),
  );
}

/// How far ahead Due and overdue goes: this month and the next twelve.
const duesMonthsAhead = 12;

/// How far back it can go at most (0.9, §9): twelve months, so the row of
/// months can't grow forever.
const duesMonthsBackMost = 12;

/// How many months back Due and overdue goes: to the month of [oldest], the
/// oldest scheduled payment on record, and no more than twelve. None when
/// nothing is older than this month.
int duesMonthsBehind(String? oldest, String today) {
  if (oldest == null) return 0;
  int index(String d) =>
      int.parse(d.substring(0, 4)) * 12 + int.parse(d.substring(5, 7));
  final back = index(today) - index(oldest);
  return back < 0 ? 0 : (back > duesMonthsBackMost ? duesMonthsBackMost : back);
}

/// Paid rows for the dues card (0.9, §9), each under its debt's or card's
/// own name, as [namedDueSources] does for open rows.
List<PaidReminder> paidDueSources(
  LocalSnapshot s,
  String today, {
  bool debtsOnly = false,
}) => [
  for (final p in paidReminderSources(s, asOf: today))
    if (!debtsOnly || p.kind == 'Debt due')
      p.kind == 'Debt due'
          ? PaidReminder(
              p.id,
              p.source,
              p.record,
              _paidDebtName(s, p) ?? p.title,
              p.due,
              p.paidOn,
              p.amount,
              p.kind,
            )
          : p,
];

String? _paidDebtName(LocalSnapshot s, PaidReminder p) {
  final source = s.revisions.where((r) => r.id == p.source).firstOrNull;
  if (source == null) return null;
  // A scheduled payment names its schedule; one without names the debt.
  final debt = p.due == null ? source.actionId : source.values['debt'];
  return debtRecord(s, debt)?.title;
}

/// The first day of the month [months] after [date]'s.
String addMonths(String date, int months) {
  final d = DateTime.parse(monthStart(date));
  final m = DateTime.utc(d.year, d.month + months);
  return '${m.year.toString().padLeft(4, '0')}-${m.month.toString().padLeft(2, '0')}-01';
}

/// "December", or "January 2027" outside [today]'s year.
String monthWords(String month, String today) {
  const names = [
    'January', 'February', 'March', 'April', 'May', 'June', 'July', //
    'August', 'September', 'October', 'November', 'December',
  ];
  final d = DateTime.parse(month);
  final name = names[d.month - 1];
  return d.year == DateTime.parse(today).year ? name : '$name ${d.year}';
}

/// Due and overdue for a month ahead of [today]'s: what the records say is
/// due then, the same overdue rows, and recurring dates not added yet as
/// Expected. With [debtsOnly], only debts (Debts' scope). Since 0.9 (§9) a
/// month before this one too, with its own open rows as Missed, and either
/// way the payments paid in it.
OverviewDues dueMonth(
  LocalSnapshot s,
  String today,
  String month, {
  bool debtsOnly = false,
}) {
  final start = monthStart(month), end = monthEnd(month);
  final paid = paidDueSources(s, today, debtsOnly: debtsOnly);
  if (start.compareTo(monthStart(today)) < 0) {
    return OverviewDues.behind(
      [
        for (final r in overviewDueSources(s, today))
          if (!debtsOnly || r.kind == 'Debt due') r,
      ],
      today,
      start,
      paid: paid,
    );
  }
  return OverviewDues.ahead(
    paid: paid,
    [
      for (final r in overviewDueSources(s, today, through: end))
        if (!debtsOnly || r.kind == 'Debt due') r,
    ],
    today,
    start,
    expected: debtsOnly
        ? const []
        : [
            for (final o in expectedOccurrences(s, start, end))
              FinancialReminderSource(
                'preview:${o.id}',
                '${o.rule.number}:${o.due}',
                o.rule.id,
                o.rule.title,
                o.due,
                o.remaining,
                'Recurring expectation',
              ),
          ],
  );
}

/// The same rows with each debt's own name; the rows carry the title of its
/// schedule record ("‹debt› payment schedule").
List<FinancialReminderSource> namedDueSources(
  LocalSnapshot s,
  Iterable<FinancialReminderSource> sources,
) => [
  for (final r in sources)
    if (r.kind == 'Debt due')
      FinancialReminderSource(
        r.id,
        r.version,
        r.source,
        debtRecord(s, s.revision(r.source).values['debt'])?.title ?? r.title,
        r.date,
        r.amount,
        r.kind,
      )
    else
      r,
];

/// The current debt with this action id.
LocalRevision? debtRecord(LocalSnapshot s, String? actionId) => s.current
    .where(
      (r) =>
          ['debtImport', 'borrowing'].contains(financeType(r)) &&
          r.actionId == actionId,
    )
    .firstOrNull;

/// Payoff progress for one debt, by its payment schedule.
class DebtProgress {
  DebtProgress(
    this.debt,
    this.due,
    this.outstanding, {
    this._payoff = false,
    BigInt? clearing,
  }) : clearing = clearing ?? BigInt.zero,
       rows = due.schedule == null
           ? const []
           : financeSchedule(due.schedule!.values['schedule']!);
  final LocalRevision debt;
  final DebtDueSummary due;

  /// Recognized balance through today; not part of the schedule maths.
  final BigInt outstanding;

  /// Logged payments still without a breakdown.
  final BigInt clearing;
  final List<FinanceScheduleRow> rows;
  final bool _payoff;

  bool get scheduled => due.schedule != null;

  /// A payoff is on record, with or without a schedule (`debtDueSummary` only
  /// looks when there is one).
  bool get closed => due.closed || _payoff;

  /// Nothing left on the schedule: every payment logged, or closed by payoff.
  bool get finished => scheduled && due.open.isEmpty;

  /// Nothing owed and nothing left to log.
  bool get settled => !closed && due.open.isEmpty && outstanding <= BigInt.zero;

  /// Every scheduled payment is logged but money is still owed, for example
  /// after a later lender charge.
  bool get scheduleFinished => !closed && finished && outstanding > BigInt.zero;
  bool get paidOff => closed || settled;

  /// Payments made before tracking (0.9, §3): my statement on the debt,
  /// never payment records. They count in [total] and [done] as whole
  /// payments, so a loan 5 payments into 12 reads "5 of 12". 0 without a
  /// schedule, and for every debt added before 0.9.
  int get before => scheduled ? debtPaymentsBefore(debt) : 0;

  /// Payments in all: those before tracking and the schedule's.
  int get total => before + rows.length;
  int get done => total - due.open.length;

  /// Payments still to make.
  int get left => due.open.length;
  BigInt get scheduledTotal => sumMinor(rows.map((r) => r.amount));
  BigInt get scheduledLeft => sumMinor(due.open.map((o) => o.$2));

  /// Paid back in one payment (0.8, R6): "One payment on Thu, 3 Dec" stands
  /// in for "0 of 1 payment logged".
  bool get onePayment =>
      due.schedule?.values['frequency'] == 'once' && rows.length == 1;

  /// Share of the scheduled amount covered, for the bar only. Null without a
  /// schedule. A closed debt shows a full bar. Payments before tracking
  /// count as whole payments of the term.
  double? get fraction {
    if (!scheduled) return null;
    if (finished) return 1;
    final tracked = scheduledTotal == BigInt.zero
        ? 0.0
        : (scheduledTotal - scheduledLeft) / scheduledTotal;
    return before == 0 ? tracked : (before + tracked * rows.length) / total;
  }

  /// The pill label: the debt status, or a display label when there is no
  /// status to show. These are never stored (DOMAIN_RULES).
  String get statusLabel => closed
      ? 'Closed'
      : settled
      ? 'Settled'
      : scheduleFinished
      ? 'Schedule finished'
      : due.status!.label;

  /// As `DebtDueSummary.urgencyRank`, with finished debts after open ones.
  int get rank => paidOff
      ? 5
      : scheduleFinished
      ? 4
      : due.urgencyRank;
}

/// Most urgent first; debts with nothing left to do come last.
int compareDebtProgress(DebtProgress a, DebtProgress b) {
  final byRank = a.rank.compareTo(b.rank);
  if (byRank != 0) return byRank;
  final byDue = compareDebtUrgency(a.due, b.due);
  return byDue != 0 ? byDue : a.debt.title.compareTo(b.debt.title);
}

List<DebtProgress> overviewDebtProgress(LocalSnapshot s, String today) {
  final result = [
    for (final debt in s.current.where(
      (r) => ['debtImport', 'borrowing'].contains(financeType(r)),
    ))
      DebtProgress(
        debt,
        debtDueSummary(s, debt, today),
        -financeBalance(
          s,
          'debt_liability',
          'debt',
          debt.actionId,
          through: today,
        ),
        // The same test `debtDueSummary` applies to scheduled debts.
        payoff: s.current.any(
          (r) =>
              financeType(r) == 'debtPayoff' &&
              r.date.compareTo(today) <= 0 &&
              r.values['debt'] == debt.actionId,
        ),
        clearing: financeBalance(
          s,
          'debt_clearing',
          'debt',
          debt.actionId,
          through: today,
        ),
      ),
  ];
  return result..sort(compareDebtProgress);
}

Iterable<LocalPosting> _expenses(
  LocalSnapshot s,
  String from,
  String to, {
  String? category,
}) => s.current
    .expand((r) => r.postings)
    .where(
      (p) =>
          p.ledger == 'expense' &&
          p.date.compareTo(from) >= 0 &&
          p.date.compareTo(to) <= 0 &&
          (category == null || p.category == category),
    );

BigInt spendingBetween(
  LocalSnapshot s,
  String from,
  String to, {
  String? category,
}) => sumMinor(_expenses(s, from, to, category: category).map((p) => p.amount));

/// Income in the range; borrowed money posts to debt, so it isn't income.
BigInt incomeBetween(
  LocalSnapshot s,
  String from,
  String to, {
  String? category,
}) => -sumMinor(
  s.current
      .expand((r) => r.postings)
      .where(
        (p) =>
            p.ledger == 'income' &&
            p.date.compareTo(from) >= 0 &&
            p.date.compareTo(to) <= 0 &&
            (category == null || p.category == category),
      )
      .map((p) => p.amount),
);

/// Net spending per category, largest first, as today's Overview groups it.
List<(String, BigInt)> spendingByCategory(
  LocalSnapshot s,
  String from,
  String to,
  String Function(String?) name,
) {
  final totals = <String, BigInt>{};
  for (final p in _expenses(s, from, to)) {
    final label = name(p.category);
    totals[label] = (totals[label] ?? BigInt.zero) + p.amount;
  }
  return [for (final e in totals.entries) (e.key, e.value)]
    ..sort((a, b) => b.$2.compareTo(a.$2));
}

/// O4: each day's net spending from [from] to [to], every day present.
List<(String, BigInt)> dailySpending(
  LocalSnapshot s,
  String from,
  String to, {
  String? category,
}) {
  final totals = <String, BigInt>{};
  for (final p in _expenses(s, from, to, category: category)) {
    totals[p.date] = (totals[p.date] ?? BigInt.zero) + p.amount;
  }
  return [
    for (var d = from; d.compareTo(to) <= 0; d = addCivilDays(d, 1))
      (d, totals[d] ?? BigInt.zero),
  ];
}

/// O5: spending from the 1st through today against the same days of last
/// month. Last month's span stops at its last day when it is shorter.
class SpendingComparison {
  SpendingComparison(LocalSnapshot s, this.today)
    : previousStart = monthStart(addCivilDays(monthStart(today), -1)),
      previousEnd = _sameDayLastMonth(today) {
    current = dailySpending(s, monthStart(today), today);
    previous = dailySpending(s, previousStart, previousEnd);
  }
  final String today, previousStart, previousEnd;
  late final List<(String, BigInt)> current, previous;

  BigInt get currentTotal => sumMinor(current.map((d) => d.$2));
  BigInt get previousTotal => sumMinor(previous.map((d) => d.$2));
  BigInt get difference => currentTotal - previousTotal;

  /// Running totals by day of the month, for the two lines.
  static List<BigInt> running(List<(String, BigInt)> days) {
    var total = BigInt.zero;
    return [for (final d in days) total += d.$2];
  }

  static String _sameDayLastMonth(String today) {
    final end = addCivilDays(monthStart(today), -1);
    final day = today.substring(8);
    return day.compareTo(end.substring(8)) <= 0
        ? '${end.substring(0, 8)}$day'
        : end;
  }
}

/// O6: what you owe at the end of each of the last [months] − 1 months, then
/// through today. Same postings as `debtTotal`.
List<(String, BigInt)> debtBalanceByMonth(
  LocalSnapshot s,
  String today, {
  int months = 6,
}) {
  final postings = s.current
      .expand((r) => r.postings)
      .where((p) => p.ledger == 'debt_liability')
      .toList();
  BigInt owed(String through) => -sumMinor(
    postings.where((p) => p.date.compareTo(through) <= 0).map((p) => p.amount),
  );
  final ends = <String>[];
  var cursor = monthStart(today);
  for (var i = 1; i < months; i++) {
    final end = addCivilDays(cursor, -1);
    ends.insert(0, end);
    cursor = monthStart(end);
  }
  return [
    for (final d in [...ends, today]) (d, owed(d)),
  ];
}

/// Opening balances (0.9, §3): what Add a debt records put on what you owe
/// after [from], through [to]. Each is a debt I already had when I started
/// tracking it, not new borrowing, so "Since end of …" and the change badge
/// leave it out of Added. Log a new loan and lender charges still count.
/// Applies to every Add a debt record, those from before 0.9 too; no saved
/// record changes.
BigInt debtOpeningsBetween(LocalSnapshot s, String from, String to) =>
    -sumMinor(
      s.current
          .where((r) => financeType(r) == 'debtImport')
          .expand((r) => r.postings)
          .where(
            (p) =>
                p.ledger == 'debt_liability' &&
                p.amount < BigInt.zero &&
                p.date.compareTo(from) > 0 &&
                p.date.compareTo(to) <= 0,
          )
          .map((p) => p.amount),
    );

/// The Add a debt records whose opening balance falls after [from], through
/// [to]: how many debts "Not counted as added" speaks of.
int debtOpeningsCount(LocalSnapshot s, String from, String to) => s.current
    .where(
      (r) =>
          financeType(r) == 'debtImport' &&
          r.postings.any(
            (p) =>
                p.ledger == 'debt_liability' &&
                p.amount < BigInt.zero &&
                p.date.compareTo(from) > 0 &&
                p.date.compareTo(to) <= 0,
          ),
    )
    .length;

/// O8: an active budget covering today, with its spending.
class BudgetProgress {
  BudgetProgress(this.budget, this.spent) : period = null;

  /// One period of a repeating budget (0.8, rule R2).
  BudgetProgress.period(BudgetPeriod this.period, this.spent)
    : budget = period.series;

  /// The budget: a one-off one, or a repeating budget's current version.
  final LocalRevision budget;

  /// The period this is about, when the budget repeats.
  final BudgetPeriod? period;
  final BigInt spent;
  bool get repeats => period != null;
  String get start => period?.start ?? budget.values['start']!;
  String get endExclusive =>
      period?.endExclusive ?? budget.values['endExclusive']!;
  String get basis => period?.basis ?? budget.values['basis']!;
  BigInt get limit => period?.limit ?? budget.amount;
  BigInt get remaining => limit - spent;
  BigInt get over => spent > limit ? spent - limit : BigInt.zero;

  /// A zero-limit budget tracks spending with no limit to go over, so it reads
  /// as what it is, whatever [over] says.
  bool get overLimit => limit != BigInt.zero && over > BigInt.zero;

  /// Exact integer basis points (DOMAIN_RULES planning); null for a zero
  /// limit, which has no percentage denominator.
  int? get basisPoints => limit == BigInt.zero
      ? null
      : (spent * BigInt.from(10000) ~/ limit).toInt();
}

List<BudgetProgress> activeBudgets(LocalSnapshot s, String today) => [
  for (final b in s.current.where(
    (r) =>
        financeType(r) == 'budget' &&
        r.values['status'] == 'active' &&
        r.values['start']!.compareTo(today) <= 0 &&
        r.values['endExclusive']!.compareTo(today) > 0,
  ))
    BudgetProgress(b, budgetSpending(s, b)),
  for (final b in s.current.where(
    (r) => financeType(r) == 'budgetSeries' && r.values['status'] == 'active',
  ))
    if (budgetPeriodOn(s, b.actionId, today) case final p?)
      periodProgress(s, p),
];

/// The period of a repeating budget that holds [day], if it has one.
BudgetPeriod? budgetPeriodOn(LocalSnapshot s, String series, String day) =>
    budgetPeriods(
      s,
      series,
      day,
    ).where((p) => day.compareTo(p.endExclusive) < 0).firstOrNull;

/// One period against its own limit: nothing carries over from another.
BudgetProgress periodProgress(LocalSnapshot s, BudgetPeriod p) =>
    BudgetProgress.period(
      p,
      periodSpending(
        s,
        p.series.values['category']!,
        p.start,
        p.endExclusive,
        p.basis,
      ),
    );

/// Each day's closing balance of [accounts] from [from] to [to]: the same
/// postings as `LocalSnapshot.balance`, so the last value of all accounts is
/// the available money shown today.
List<(String, BigInt)> balanceByDay(
  LocalSnapshot s,
  Iterable<String> accounts,
  String from,
  String to,
) {
  final ids = accounts.toSet();
  final postings = s.current
      .expand((r) => r.postings)
      .where((p) => ids.contains(p.account))
      .toList();
  var total = sumMinor(
    postings.where((p) => p.date.compareTo(from) < 0).map((p) => p.amount),
  );
  final byDay = <String, BigInt>{};
  for (final p in postings.where((p) => p.date.compareTo(from) >= 0)) {
    byDay[p.date] = (byDay[p.date] ?? BigInt.zero) + p.amount;
  }
  return [
    for (var d = from; d.compareTo(to) <= 0; d = addCivilDays(d, 1))
      (d, total += byDay[d] ?? BigInt.zero),
  ];
}

/// Each day's income from [from] to [to], every day present.
List<(String, BigInt)> dailyIncome(LocalSnapshot s, String from, String to) => [
  for (var d = from; d.compareTo(to) <= 0; d = addCivilDays(d, 1))
    (d, incomeBetween(s, d, d)),
];

/// The change from [previous] to [current] in whole basis points of
/// [previous], rounded toward zero. Zero to zero is no change. Null when only
/// [previous] is zero, which has no percentage.
int? changeBasisPoints(BigInt current, BigInt previous) =>
    previous == BigInt.zero
    ? (current == BigInt.zero ? 0 : null)
    : ((current - previous) * BigInt.from(10000) ~/ previous.abs()).toInt();

/// [part] of [whole] in whole basis points, rounded down; null for a zero or
/// negative [whole].
int? shareBasisPoints(BigInt part, BigInt whole) =>
    whole <= BigInt.zero ? null : (part * BigInt.from(10000) ~/ whole).toInt();

/// Spending per category for the donut: the [top] largest positive ones,
/// then the rest as "Other". Net-negative categories (refunds larger than
/// spending) are left out of the shares.
List<(String, BigInt)> categoryShares(
  List<(String, BigInt)> categories, {
  int top = 5,
}) {
  final positive = categories.where((c) => c.$2 > BigInt.zero).toList();
  if (positive.length <= top + 1) return positive;
  return [
    ...positive.take(top),
    ('Other', sumMinor(positive.skip(top).map((c) => c.$2))),
  ];
}

/// Spending and limits of the active budgets that have a limit, for the
/// gauge. Basis points are null when there is no limit to measure against.
({BigInt spent, BigInt limit, int? basisPoints}) budgetTotals(
  List<BudgetProgress> budgets,
) {
  final limited = budgets.where((b) => b.limit > BigInt.zero);
  final spent = sumMinor(limited.map((b) => b.spent));
  final limit = sumMinor(limited.map((b) => b.limit));
  return (
    spent: spent,
    limit: limit,
    basisPoints: shareBasisPoints(spent, limit),
  );
}

/// The largest single expenses from [from] to [to], largest first, each
/// with its net spending in the range.
List<(LocalRevision, BigInt)> largestExpenses(
  LocalSnapshot s,
  String from,
  String to, {
  int count = 5,
}) {
  BigInt spent(LocalRevision r) => sumMinor(
    r.postings
        .where(
          (p) =>
              p.ledger == 'expense' &&
              p.date.compareTo(from) >= 0 &&
              p.date.compareTo(to) <= 0,
        )
        .map((p) => p.amount),
  );
  final list =
      [for (final r in s.current) (r, spent(r))]
          .where((e) => e.$2 > BigInt.zero)
          .toList()
        ..sort((a, b) => b.$2.compareTo(a.$2));
  return list.take(count).toList();
}

/// O12: short plain sentences from the values above. [amount] is the
/// session's formatter. With [hidden], the sentences leave their amounts out
/// rather than say "Amount hidden" in the middle of one.
List<String> overviewInsights({
  required OverviewDues week,
  required SpendingComparison? comparison,
  required List<(String, BigInt)> categories,
  required List<BudgetProgress> budgets,
  required String Function(BigInt) amount,
  bool hidden = false,
}) {
  String count(int n, String one, String many) => n == 1 ? one : many;
  String total(BigInt value) => hidden ? '' : ', ${amount(value)} in total';
  final overBudget = budgets.where((b) => b.overLimit).length;
  final top = categories.where((c) => c.$2 > BigInt.zero).firstOrNull;
  return [
    if (week.overdue.isNotEmpty)
      '${week.overdue.length} ${count(week.overdue.length, 'payment is', 'payments are')} overdue${total(week.overdueTotal)}.',
    if (week.upcoming.isNotEmpty)
      '${week.upcoming.length} ${count(week.upcoming.length, 'payment is', 'payments are')} due in the next 7 days${total(week.upcomingTotal)}.',
    if (comparison != null && comparison.difference != BigInt.zero)
      'You have spent ${hidden ? '' : '${amount(comparison.difference.abs())} '}${comparison.difference > BigInt.zero ? 'more' : 'less'} than by this day last month.',
    if (top != null) 'Your largest spending category this month is ${top.$1}.',
    if (overBudget > 0)
      '$overBudget ${count(overBudget, 'budget is', 'budgets are')} over the limit.',
  ];
}
