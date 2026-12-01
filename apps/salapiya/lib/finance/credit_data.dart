import '../app/overview_data.dart'
    show DebtProgress, civilDaysBetween, monthEnd, overviewDebtProgress;
import '../local/finance_domain.dart';
import '../p0/exact_money.dart' show parsePhp;
import '../shared/group_plan_money.dart' show PlanMonth;
import 'card_data.dart';

/// Credit & Installments (0.8, 16.7, rule R20): pay-later accounts beside
/// credit cards, purchases paid over months, Pay ‹month› and the monthly
/// report. Pure and display-only, like `card_data.dart`: it reads values the
/// records already hold and adds them up. No money rule lives here; a
/// purchase is spending once through the card rules, and nothing here posts.
///
/// What the records hold (no new record type):
/// - a pay-later account is a `creditCard` with `cardKind` `later`;
/// - an account's `terms` are the months it offers ("1,3,6,12,24") and
///   `billDay` the day of the month its bills are due;
/// - a purchase over months is a `cardPurchase` with `months`, `monthly` (as
///   the provider shows it) and `first` (its first payment month);
/// - its interest and fees are a `cardInterest` dated the purchase day, with
///   `chargeFor` naming the purchase;
/// - Pay ‹month› is a `cardPayment` with `month` ("2026-12").

/// Pay-later providers Add a pay-later account suggests. Any name can be
/// typed.
const payLaterProviders = [
  'SPayLater',
  'Lazada PayLater',
  'TikTok PayLater',
  'GGives',
  'Home Credit',
  'Atome',
  'BillEase',
];

/// The quick choices for a purchase's months; Custom takes 1 to 120.
const quickTerms = [1, 3, 6, 12, 24];

/// Whether [card] is a pay-later account rather than a credit card.
bool isPayLater(LocalRevision? card) => card?.values['cardKind'] == 'later';

/// Months as saved: distinct, 1 to 120, in order, up to 12 of them. Null
/// for empty; throws [FormatException] for anything else.
List<int>? parseTerms(String? raw) {
  final text = (raw ?? '').trim();
  if (text.isEmpty) return null;
  final out = <int>{};
  for (final part in text.split(',')) {
    final n = int.tryParse(part.trim());
    if (n == null || n < 1 || n > 120) {
      throw const FormatException('Months are whole numbers from 1 to 120.');
    }
    out.add(n);
  }
  if (out.length > 12) {
    throw const FormatException('Choose up to 12 lengths.');
  }
  return out.toList()..sort();
}

/// [parseTerms], or null for anything it can't read.
List<int>? parseTermsOrNull(String? raw) {
  try {
    return parseTerms(raw);
  } on FormatException {
    return null;
  }
}

/// What `terms` saves.
String writeTerms(Iterable<int> terms) =>
    (terms.toSet().toList()..sort()).join(',');

/// The months an account offers; every quick choice when it names none.
List<int> offeredTerms(LocalRevision? card) {
  try {
    return parseTerms(card?.values['terms']) ?? quickTerms;
  } on FormatException {
    return quickTerms;
  }
}

/// The day of the month an account's bills are due, if it was given.
int? billDay(LocalRevision? card) {
  final n = int.tryParse(card?.values['billDay'] ?? '');
  return n != null && n >= 1 && n <= 31 ? n : null;
}

/// "3 months", "1 month".
String termLabel(int months) => months == 1 ? '1 month' : '$months months';

const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// "December", or "January 2027" outside this year.
String monthName(PlanMonth m, String today) {
  final now = PlanMonth.parse(today);
  final name = _monthNames[m.month - 1];
  return now != null && now.year == m.year ? name : '$name ${m.year}';
}

/// The month a civil date is in.
PlanMonth monthOf(String date) => PlanMonth.parse(date)!;

/// When a month's bill is due: its bill day (the month's last day when the
/// month is shorter), or the month's last day without one.
String monthDue(PlanMonth m, LocalRevision? card) => cardMonthDue(card, m.key);

BigInt? _peso(String? raw) {
  final text = (raw ?? '').trim();
  if (text.isEmpty) return null;
  try {
    final v = parsePhp(text);
    return v > BigInt.zero ? v : null;
  } on FormatException {
    return null;
  }
}

/// A purchase paid over months (R20): its months, the monthly payment as the
/// provider shows it, and the month it starts. The schedule is the domain's
/// (`purchaseSchedule`), the one reminders read too.
class OverMonths {
  OverMonths._(this.purchase, this.schedule);

  /// Reads a `cardPurchase`'s months; null for an ordinary purchase.
  static OverMonths? of(LocalRevision r) {
    final rows = purchaseSchedule(r);
    if (rows == null) return null;
    return OverMonths._(r, [
      for (final (m, v) in rows) (PlanMonth.parse(m)!, v),
    ]);
  }

  final LocalRevision purchase;

  /// Each month's payment: the monthly as typed, any shortfall against the
  /// price on the last month.
  final List<(PlanMonth, BigInt)> schedule;

  int get months => schedule.length;
  BigInt get monthly => schedule.first.$2;
  PlanMonth get first => schedule.first.$1;
  PlanMonth get last => schedule.last.$1;
  String get id => purchase.actionId;
  String get title => purchase.title;
  String get card => purchase.values['card'] ?? '';
  BigInt get price => purchase.amount;
  BigInt get total => sumMinor(schedule.map((e) => e.$2));

  /// Interest and fees: the total less the price. Never below zero.
  BigInt get extra => total - price;
}

/// What months × monthly comes to for a form's answers, and the interest and
/// fees in it; null until all three make sense.
({BigInt total, BigInt extra})? monthsTotal(
  String price,
  String months,
  String monthly,
) {
  final p = _peso(price), m = _peso(monthly), n = int.tryParse(months);
  if (p == null || m == null || n == null || n < 1 || n > 120) return null;
  final short = p - m * BigInt.from(n);
  final total =
      m * BigInt.from(n) + (short > BigInt.zero ? short : BigInt.zero);
  return (total: total, extra: total - p);
}

/// The interest-and-fees charge logged with [purchase], if any.
LocalRevision? interestFor(LocalSnapshot s, String purchase) => s.current
    .where(
      (r) =>
          financeType(r) == 'cardInterest' &&
          r.change != 'reverse' &&
          r.values['chargeFor'] == purchase,
    )
    .firstOrNull;

/// One payment in a month, from a purchase over months or an older
/// installment plan.
class MonthItem {
  const MonthItem({
    required this.id,
    required this.title,
    required this.term,
    required this.number,
    required this.amount,
    this.plan = false,
  });

  /// The purchase's or the plan's action id.
  final String id, title;

  /// How many months it runs, and which one this is (1 based).
  final int term, number;
  final BigInt amount;

  /// From an older installment plan (`installment`), not a purchase.
  final bool plan;
}

/// One account's month: what's due, what's paid toward it, and why.
class AccountMonth {
  AccountMonth(this.month, this.items, this.statements, this.paid, this.due);
  final PlanMonth month;

  /// Its payments, statements or not.
  final List<MonthItem> items;

  /// Statements due this month. With one, it's what the month counts; its
  /// installments are on it, so they aren't added again (R20).
  final List<StatementRow> statements;

  /// Paid toward this month: Pay ‹month› payments, and for a statement what
  /// was matched to it, whichever is more, so one payment counts once.
  final BigInt paid;

  /// The date it's due.
  final String due;

  bool get byStatement => statements.isNotEmpty;
  BigInt get itemsTotal => sumMinor(items.map((i) => i.amount));

  /// What the month comes to.
  BigInt get total => byStatement
      ? sumMinor(
          statements.map(
            (r) => r.balance > BigInt.zero ? r.balance : BigInt.zero,
          ),
        )
      : itemsTotal;
  BigInt get left {
    final l = total - paid;
    return l > BigInt.zero ? l : BigInt.zero;
  }

  bool get done => left == BigInt.zero;
}

/// A card or a pay-later account, with its months.
class CreditAccount {
  CreditAccount(this.row, this.purchases, this.months);
  final CardRow row;

  /// Purchases over months on it.
  final List<OverMonths> purchases;

  /// Its months in order.
  final List<AccountMonth> months;

  LocalRevision get card => row.card;
  String get id => row.id;
  String get name => row.name;
  bool get later => isPayLater(card);
  String get kind => later ? 'Pay later' : 'Card';

  /// The earliest month with something left: what Pay ‹month› pays.
  AccountMonth? get next => months.where((m) => !m.done).firstOrNull;

  /// The month [m], or null when nothing falls in it.
  AccountMonth? at(PlanMonth m) =>
      months.where((x) => x.month == m).firstOrNull;

  /// What's left on purchases over months and plans, from [from] on.
  BigInt leftFrom(PlanMonth from) =>
      sumMinor(months.where((m) => m.month >= from).map((m) => m.left));
}

/// What Pay ‹month› payments on [card] for [month] add up to, through today.
BigInt paidForMonth(
  LocalSnapshot s,
  String card,
  PlanMonth month,
  String today,
) => sumMinor(
  s.current
      .where(
        (r) =>
            financeType(r) == 'cardPayment' &&
            r.change != 'reverse' &&
            r.values['card'] == card &&
            r.values['month'] == month.key &&
            r.date.compareTo(today) <= 0,
      )
      .map((r) => r.amount),
);

/// Every card and pay-later account with its months.
List<CreditAccount> creditAccounts(LocalSnapshot s, String today) => [
  for (final row in cardRows(s, today)) _account(s, row, today),
];

CreditAccount _account(LocalSnapshot s, CardRow row, String today) {
  final purchases = [
    for (final r in s.current)
      if (r.values['card'] == row.id) ?OverMonths.of(r),
  ]..sort((a, b) => a.purchase.date.compareTo(b.purchase.date));
  final items = <PlanMonth, List<MonthItem>>{};
  // Applications matched to an older plan's rows, by month.
  final applied = <PlanMonth, BigInt>{};
  for (final p in purchases) {
    for (final (i, (m, amount)) in p.schedule.indexed) {
      (items[m] ??= []).add(
        MonthItem(
          id: p.id,
          title: p.title,
          term: p.months,
          number: i + 1,
          amount: amount,
        ),
      );
    }
  }
  for (final plan in row.plans) {
    for (final (i, pay) in plan.payments.indexed) {
      final m = monthOf(pay.row.date);
      (items[m] ??= []).add(
        MonthItem(
          id: plan.plan.actionId,
          title: plan.plan.title,
          term: plan.total,
          number: i + 1,
          amount: pay.row.amount,
          plan: true,
        ),
      );
      applied[m] = (applied[m] ?? BigInt.zero) + pay.paid;
    }
  }
  final statements = <PlanMonth, List<StatementRow>>{};
  for (final st in row.statements) {
    (statements[monthOf(st.due)] ??= []).add(st);
  }
  final months = {...items.keys, ...statements.keys}.toList()..sort();
  return CreditAccount(row, purchases, [
    for (final m in months)
      () {
        final sts = statements[m] ?? const <StatementRow>[];
        final tagged = paidForMonth(s, row.id, m, today);
        final matched = sts.isEmpty
            ? applied[m] ?? BigInt.zero
            : sumMinor(sts.map((x) => x.paid));
        final paid = tagged > matched ? tagged : matched;
        return AccountMonth(
          m,
          items[m] ?? const [],
          sts,
          paid,
          sts.isEmpty
              ? monthDue(m, row.card)
              : (sts.map((x) => x.due).toList()..sort()).first,
        );
      }(),
  ]);
}

// The monthly report.

enum CreditRowKind { section, account, term, item, debt, total, quiet }

/// One row of the report: a figure for each month (null where nothing
/// falls), a first figure (what's owed now) and the row's total.
class CreditReportRow {
  CreditReportRow({
    required this.id,
    required this.label,
    required this.kind,
    required this.months,
    this.sub = '',
    this.owed,
    this.children = const [],
  });
  final String id, label, sub;
  final CreditRowKind kind;
  final List<BigInt?> months;
  final BigInt? owed;
  final List<CreditReportRow> children;

  BigInt at(int i) => months[i] ?? BigInt.zero;
  BigInt get total => sumMinor(months.map((v) => v ?? BigInt.zero));
}

/// The monthly report (R20, picked 29 November): cards, then pay-later
/// accounts, each folding to a row per term and each term to its items, then
/// Debts' scheduled payments; a column per month from the oldest month with
/// something left (or this month) to the last payment. It adds what's due;
/// it posts nothing.
class CreditReport {
  CreditReport({
    required this.columns,
    required this.cards,
    required this.later,
    required this.debts,
    required this.total,
    required this.paid,
    required this.left,
    required this.unscheduled,
  });
  final List<PlanMonth> columns;
  final List<CreditReportRow> cards, later, debts;
  final CreditReportRow total, paid, left;

  /// Debts with no schedule, which have no months to show.
  final int unscheduled;

  bool get empty => cards.isEmpty && later.isEmpty && debts.isEmpty;
}

CreditReport creditReport(LocalSnapshot s, String today) {
  final now = monthOf(today);
  final accounts = creditAccounts(s, today);
  final debts = [
    for (final d in overviewDebtProgress(s, today))
      if (!d.paidOff) d,
  ];

  // Where the months start and end.
  var from = now, to = now;
  void reach(PlanMonth m, {required bool open}) {
    if (open && m < from) from = m;
    if (m > to) to = m;
  }

  for (final a in accounts) {
    for (final m in a.months) {
      reach(m.month, open: !m.done);
    }
  }
  for (final d in debts) {
    final open = {for (final o in d.due.open) o.$1.id};
    for (final r in d.rows) {
      reach(monthOf(r.date), open: open.contains(r.id));
    }
  }
  final columns = [for (var m = from; m <= to; m = m.plus(1)) m];
  int? col(PlanMonth m) {
    final i = m - from;
    return i < 0 || i >= columns.length ? null : i;
  }

  List<BigInt?> blank() => List<BigInt?>.filled(columns.length, null);
  void add(List<BigInt?> row, int i, BigInt v) =>
      row[i] = (row[i] ?? BigInt.zero) + v;

  final paid = List<BigInt>.filled(columns.length, BigInt.zero);
  final left = List<BigInt>.filled(columns.length, BigInt.zero);

  CreditReportRow account(CreditAccount a) {
    final shown = a.months.where((m) => col(m.month) != null).toList();
    final values = blank();
    for (final m in shown) {
      final i = col(m.month)!;
      add(values, i, m.total);
      paid[i] += m.paid > m.total ? m.total : m.paid;
      left[i] += m.left;
    }
    // A row per term, each with its items (picked 29 November).
    final terms = <int, Map<String, CreditReportRow>>{};
    final termValues = <int, List<BigInt?>>{};
    for (final m in shown) {
      final i = col(m.month)!;
      for (final it in m.items) {
        final t = termValues[it.term] ??= blank();
        add(t, i, it.amount);
        final byItem = terms[it.term] ??= {};
        final row = byItem[it.id] ??= CreditReportRow(
          id: '${a.id}-${it.id}',
          label: it.title,
          sub: it.plan ? 'Installment plan' : '',
          kind: CreditRowKind.item,
          months: blank(),
        );
        add(row.months, i, it.amount);
      }
    }
    final statementValues = blank();
    for (final m in shown.where((m) => m.byStatement)) {
      add(statementValues, col(m.month)!, m.total);
    }
    final children = [
      if (shown.any((m) => m.byStatement))
        CreditReportRow(
          id: '${a.id}-statements',
          label: 'Statements',
          sub: 'its installments are on them',
          kind: CreditRowKind.term,
          months: statementValues,
        ),
      for (final t in termValues.keys.toList()..sort())
        CreditReportRow(
          id: '${a.id}-term-$t',
          label: termLabel(t),
          kind: CreditRowKind.term,
          months: termValues[t]!,
          children: terms[t]!.values.toList(),
        ),
    ];
    return CreditReportRow(
      id: 'account-${a.id}',
      label: a.name,
      sub: a.kind,
      kind: CreditRowKind.account,
      months: values,
      owed: a.row.owed,
      children: children,
    );
  }

  CreditReportRow debt(DebtProgress d) {
    final values = blank();
    final open = {for (final o in d.due.open) o.$1.id: o.$2};
    for (final r in d.rows) {
      final i = col(monthOf(r.date));
      if (i == null) continue;
      add(values, i, r.amount);
      final l = open[r.id] ?? BigInt.zero;
      left[i] += l;
      paid[i] += r.amount - l;
    }
    return CreditReportRow(
      id: 'debt-${d.debt.actionId}',
      label: d.debt.title,
      sub: 'From Debts',
      kind: CreditRowKind.debt,
      months: values,
      owed: d.outstanding > BigInt.zero ? d.outstanding : BigInt.zero,
    );
  }

  bool shows(CreditReportRow r) => r.months.any((v) => v != null);
  final cardRowsOut = [
    for (final a in accounts.where((a) => !a.later)) account(a),
  ].where(shows).toList();
  final laterRows = [for (final a in accounts.where((a) => a.later)) account(a)]
      .where(shows)
      .toList();
  final debtRows = [for (final d in debts.where((d) => d.scheduled)) debt(d)]
      .where(shows)
      .toList();
  final everything = [...cardRowsOut, ...laterRows, ...debtRows];
  final total = blank();
  for (final r in everything) {
    for (var i = 0; i < columns.length; i++) {
      if (r.months[i] case final v?) add(total, i, v);
    }
  }
  return CreditReport(
    columns: columns,
    cards: cardRowsOut,
    later: laterRows,
    debts: debtRows,
    total: CreditReportRow(
      id: 'total',
      label: 'Total each month',
      kind: CreditRowKind.total,
      months: total,
      owed: sumMinor(everything.map((r) => r.owed ?? BigInt.zero)),
    ),
    paid: CreditReportRow(
      id: 'paid',
      label: 'Paid so far',
      kind: CreditRowKind.quiet,
      months: [for (final v in paid) v == BigInt.zero ? null : v],
    ),
    left: CreditReportRow(
      id: 'left',
      label: 'Left to pay',
      kind: CreditRowKind.total,
      months: [for (final v in left) v],
    ),
    unscheduled: debts.where((d) => !d.scheduled).length,
  );
}

// In Debts (16.7 review, picked 30 November).

/// One card's or pay-later account's month still to pay, as Debts lists it
/// beside the debts' payments. Read from the same records as Credit &
/// Installments, so paying it on either side shows on both.
class CreditDue {
  CreditDue(this.account, this.month, String today)
    : status = debtDueStatus(month.due, today),
      days = civilDaysBetween(today, month.due);
  final CreditAccount account;
  final AccountMonth month;
  final DebtDueStatus status;

  /// Calendar days from today to its due date; negative when overdue.
  final int days;
  String get date => month.due;
  BigInt get left => month.left;
  String get name => account.name;

  /// "3 and 6 months": the lengths that fall in this month.
  String get terms {
    final ts = {for (final i in month.items) i.term}.toList()..sort();
    if (ts.isEmpty) return month.byStatement ? 'Statement' : '';
    final labels = [for (final t in ts) '$t'];
    final words = labels.length == 1
        ? labels.single
        : '${labels.take(labels.length - 1).join(', ')} and ${labels.last}';
    return '$words ${ts.length == 1 && ts.single == 1 ? 'month' : 'months'}';
  }
}

/// Every card and pay-later month still to pay, earliest first.
List<CreditDue> creditDues(List<CreditAccount> accounts, String today) => [
  for (final a in accounts)
    for (final m in a.months)
      if (!m.done) CreditDue(a, m, today),
]..sort((a, b) => a.date.compareTo(b.date));

/// What Debts adds from Credit & Installments: what's owed on cards and pay
/// later, and their months still to pay.
class CreditInDebts {
  CreditInDebts(this.accounts, this.today) : dues = creditDues(accounts, today);
  final List<CreditAccount> accounts;
  final String today;
  final List<CreditDue> dues;

  BigInt get owed => sumMinor(accounts.map((a) => a.row.owed));
  List<CreditDue> get overdue => dues.where((d) => d.days < 0).toList();
  List<CreditDue> get upcoming => dues.where((d) => d.days >= 0).toList();
  List<CreditDue> get thisMonth {
    final end = monthEnd(today);
    return upcoming.where((d) => d.date.compareTo(end) <= 0).toList();
  }

  /// Each account's own row in Your debts: its earliest month still to pay.
  List<CreditDue> get rows => [
    for (final a in accounts)
      ?dues.where((d) => d.account.id == a.id).firstOrNull,
  ];
}
