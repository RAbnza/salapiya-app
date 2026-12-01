import '../life/groceries_data.dart' show Estimate, lineEstimate, priceCentavos;
import '../lists/list_model.dart';
import '../local/finance_domain.dart' show sumMinor;

/// Plans paid over time (0.8, rule R17): a plan's payment accounts, items
/// paid over months, a loan, each person's pledge month table, and the
/// monthly report that adds them up. Pure: every figure is exact centavos
/// from what the plan's rows hold. None of it posts money, changes a balance
/// or creates a bill; a ticked month becomes an expense only when someone
/// adds it as spent from the plan.

// Months.

/// A calendar month, Month 0 being a plan's start.
class PlanMonth implements Comparable<PlanMonth> {
  const PlanMonth(this.year, this.month);
  final int year, month;

  /// "2026-11" or "2026-11-01"; null when it isn't one.
  static PlanMonth? parse(String value) {
    final m = RegExp(r'^([0-9]{4})-([0-9]{2})').firstMatch(value);
    if (m == null) return null;
    final y = int.parse(m.group(1)!), mo = int.parse(m.group(2)!);
    return mo < 1 || mo > 12 ? null : PlanMonth(y, mo);
  }

  static PlanMonth of(DateTime d) => PlanMonth(d.year, d.month);

  int get _n => year * 12 + month - 1;
  PlanMonth plus(int months) {
    final n = _n + months;
    return PlanMonth(n ~/ 12, n % 12 + 1);
  }

  /// Months from [other] to this one.
  int operator -(PlanMonth other) => _n - other._n;

  /// "2026-11", as a schedule stores it.
  String get key =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}';

  /// "2026-11-01", as a `day` field stores it.
  String get day => '$key-01';

  static const _names = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  /// "Nov 2026".
  String get label => '${_names[month - 1]} $year';

  @override
  int compareTo(PlanMonth other) => _n.compareTo(other._n);
  bool operator <(PlanMonth o) => _n < o._n;
  bool operator >(PlanMonth o) => _n > o._n;
  bool operator <=(PlanMonth o) => _n <= o._n;
  bool operator >=(PlanMonth o) => _n >= o._n;
  @override
  bool operator ==(Object other) => other is PlanMonth && other._n == _n;
  @override
  int get hashCode => _n;
  @override
  String toString() => key;
}

/// "Month 0", "Month 12", "Month −1" from a plan's start.
String monthNumber(PlanMonth m, PlanMonth start) {
  final n = m - start;
  return n < 0 ? 'Month −${-n}' : 'Month $n';
}

// Splits.

/// [amount] over [n] months: the same each month, rounded down to the
/// centavo, and the centavos left one each on the last months (R17). Works
/// for negative amounts too, mirrored.
List<BigInt> spreadOverMonths(BigInt amount, int n) {
  if (n <= 0) return const [];
  if (amount.isNegative) {
    return [for (final v in spreadOverMonths(-amount, n)) -v];
  }
  final each = amount ~/ BigInt.from(n);
  final left = (amount - each * BigInt.from(n)).toInt();
  return [for (var i = 0; i < n; i++) i >= n - left ? each + BigInt.one : each];
}

/// [amount] between [people]: equally when [weights] is null or empty (the
/// extra centavos one each to the first in canonical order, §49), otherwise
/// in proportion, rounded down, the centavos left one each in canonical
/// order. Negative amounts split the same way, mirrored, so the parts always
/// add up to [amount].
Map<String, BigInt> splitBetween(
  BigInt amount,
  Iterable<String> people, {
  Map<String, BigInt>? weights,
}) {
  final ids = people.toSet().toList()..sort();
  if (ids.isEmpty) return const {};
  if (amount.isNegative) {
    return {
      for (final e in splitBetween(-amount, ids, weights: weights).entries)
        e.key: -e.value,
    };
  }
  final w = {
    for (final id in ids)
      if ((weights?[id] ?? BigInt.zero) > BigInt.zero) id: weights![id]!,
  };
  if (weights == null || weights.isEmpty || w.isEmpty) {
    final n = BigInt.from(ids.length);
    final each = amount ~/ n;
    var left = amount - each * n;
    final out = <String, BigInt>{};
    for (final id in ids) {
      out[id] = each + (left > BigInt.zero ? BigInt.one : BigInt.zero);
      if (left > BigInt.zero) left -= BigInt.one;
    }
    return out;
  }
  final whole = sumMinor(w.values);
  final out = {
    for (final id in ids) id: amount * (w[id] ?? BigInt.zero) ~/ whole,
  };
  var left = amount - sumMinor(out.values);
  for (final id in ids) {
    if (left <= BigInt.zero) break;
    if (!w.containsKey(id)) continue;
    out[id] = out[id]! + BigInt.one;
    left -= BigInt.one;
  }
  return out;
}

// Schedules.

/// A pledge's month table, "2026-11=58000,2026-12=20000", in month order.
Map<PlanMonth, BigInt> parseSchedule(String raw) {
  final out = <PlanMonth, BigInt>{};
  if (raw.isEmpty) return out;
  for (final part in raw.split(',')) {
    final at = part.indexOf('=');
    if (at < 0) continue;
    final m = PlanMonth.parse(part.substring(0, at));
    final v = priceCentavos(part.substring(at + 1));
    if (m == null || v == null || v <= BigInt.zero) continue;
    out[m] = v;
  }
  return Map.fromEntries(
    out.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
  );
}

/// What a schedule saves: months in order, amounts above zero only.
String writeSchedule(Map<PlanMonth, BigInt> months) {
  final entries = months.entries.where((e) => e.value > BigInt.zero).toList()
    ..sort((a, b) => a.key.compareTo(b.key));
  return [for (final e in entries) '${e.key.key}=${_peso(e.value)}'].join(',');
}

String _peso(BigInt centavos) {
  final whole = centavos ~/ BigInt.from(100);
  final cents = (centavos % BigInt.from(100)).toInt();
  return cents == 0 ? '$whole' : '$whole.${cents.toString().padLeft(2, '0')}';
}

/// Spread evenly (R17): [amount] over [months] months from [from], the
/// centavos left on the last months.
Map<PlanMonth, BigInt> spreadEvenly(BigInt amount, PlanMonth from, int months) {
  final parts = spreadOverMonths(amount, months);
  return {for (var i = 0; i < parts.length; i++) from.plus(i): parts[i]};
}

// Accounts.

/// How an account is paid.
enum AccountType {
  cash('Cash', 'The plan’s own money, kept by its keepers.'),
  card('Card', 'A credit card, often paid in full the month after.'),
  later('Buy now, pay later', 'SPayLater, Lazada PayLater, TikTok PayLater…'),
  installment('Installment plan', 'A card’s installment plan.'),
  loan('Loan', 'Money the group borrowed, paid back monthly.');

  const AccountType(this.label, this.line);
  final String label, line;
  static AccountType of(String? stored) =>
      values.where((t) => t.name == stored).firstOrNull ?? card;

  /// What Add an account offers (Cash and the loan have their own ways in).
  static const accounts = [card, later, installment];
}

/// One of a plan's payment accounts, or its loan (`groupPlanAccount`).
class PlanAccount {
  PlanAccount(this.doc, List<ListItem> items)
    : ticks = {
        for (final i in items)
          if (!i.deleted && PlanMonth.parse(i.fields['month'] ?? '') != null)
            PlanMonth.parse(i.fields['month']!)!: i,
      };
  final ListDoc doc;

  /// The months ticked or once ticked Paid, by month.
  final Map<PlanMonth, ListItem> ticks;

  String get id => doc.id;
  String get plan => doc.fields['plan'] ?? '';
  AccountType get type => AccountType.of(doc.fields['type']);
  bool get loan => type == AccountType.loan;
  bool get cash => type == AccountType.cash;
  String get name => doc.fields['name'] ?? '';
  String get holder => doc.fields['holder'] ?? '';

  /// Its items' months by default, or the loan's.
  int? get months => int.tryParse(doc.fields['months'] ?? '');
  BigInt? get budget => priceCentavos(doc.fields['budget'] ?? '');

  // The loan's.
  BigInt? get amount => priceCentavos(doc.fields['amount'] ?? '');
  PlanMonth? get received => PlanMonth.parse(doc.fields['received'] ?? '');
  PlanMonth? get first => PlanMonth.parse(doc.fields['first'] ?? '');
  BigInt? get monthly => priceCentavos(doc.fields['monthly'] ?? '');
  bool get byShares => doc.fields['split'] == 'shares';
  String get keeper => doc.fields['keeper'] ?? '';

  /// The months it offers (16.7, R20), each item picking its own; null
  /// when none were set.
  List<int>? get terms {
    final raw = doc.fields['terms'] ?? '';
    if (raw.isEmpty) return null;
    final out = {
      for (final p in raw.split(','))
        if (int.tryParse(p) case final n? when n >= 1 && n <= 120) n,
    }.toList()..sort();
    return out.isEmpty ? null : out;
  }

  /// The day of the month its installments are due (16.7 review), if set.
  int? get billDay {
    final n = int.tryParse(doc.fields['billDay'] ?? '');
    return n != null && n >= 1 && n <= 31 ? n : null;
  }

  /// When [m]'s installment is due: its bill day (the month's last day when
  /// the month is shorter), or the month's last day without one.
  String dueOn(PlanMonth m) {
    final last = DateTime.utc(m.year, m.month + 1, 0).day;
    final d = billDay == null || billDay! > last ? last : billDay!;
    return '${m.key}-${d.toString().padLeft(2, '0')}';
  }

  /// What an item's Months offers: its terms, or the quick ones, with the
  /// months an older per-term account gave its items.
  List<int> get choices => ({
    ...terms ?? const [1, 3, 6, 12, 24],
    ?months,
  }.toList()..sort());

  /// Whether [m] is ticked Paid.
  bool paid(PlanMonth m) => ticks[m]?.done ?? false;

  /// The expense a ticked month was added as, if any.
  String bill(PlanMonth m) => ticks[m]?.fields['bill'] ?? '';
}

/// An account's name without its months: "SPayLater" for "SPayLater 12
/// months", so two per-term accounts read as one provider (16.7, Merge).
String accountBase(String name) => name
    .replaceAll(
      RegExp(
        r'\s*[·,(-]?\s*\d+\s*(months?|mos?\.?|m)\)?\s*$',
        caseSensitive: false,
      ),
      '',
    )
    .trim();

/// Every field a `groupPlanAccount` list holds, from what a form gives.
Map<String, String> accountFields(Map<String, String> from) => {
  'plan': from['plan'] ?? '',
  'type': from['type'] ?? 'card',
  'name': from['name'] ?? '',
  'holder': from['holder'] ?? '',
  'months': from['months'] ?? '',
  'budget': from['budget'] ?? '',
  'amount': from['amount'] ?? '',
  'received': from['received'] ?? '',
  'first': from['first'] ?? '',
  'monthly': from['monthly'] ?? '',
  'split': from['split'] == 'shares' ? 'shares' : 'equal',
  'keeper': from['keeper'] ?? '',
  'terms': from['terms'] ?? '',
  'billDay': from['billDay'] ?? '',
};

/// A loan's figures (R17): its payments, their total and the interest and
/// fees, as typed; nothing is worked out from a rate.
class LoanFigures {
  const LoanFigures({
    required this.amount,
    required this.received,
    required this.first,
    required this.months,
    required this.monthly,
  });
  final BigInt amount, monthly;
  final PlanMonth received, first;
  final int months;

  static LoanFigures? of(PlanAccount a) {
    final amount = a.amount, monthly = a.monthly, months = a.months;
    final received = a.received;
    if (!a.loan || amount == null || monthly == null || months == null) {
      return null;
    }
    if (received == null) return null;
    return LoanFigures(
      amount: amount,
      received: received,
      first: a.first ?? received.plus(1),
      months: months,
      monthly: monthly,
    );
  }

  BigInt get total => monthly * BigInt.from(months);
  BigInt get interest => total - amount;
  PlanMonth get last => first.plus(months - 1);

  /// Each month's payment.
  Map<PlanMonth, BigInt> get payments => {
    for (var i = 0; i < months; i++) first.plus(i): monthly,
  };

  /// The amount borrowed by month, the centavos left on the last months:
  /// what "Total expense less the loan" takes off.
  Map<PlanMonth, BigInt> get principal {
    final parts = spreadOverMonths(amount, months);
    return {for (var i = 0; i < months; i++) first.plus(i): parts[i]};
  }
}

// Items paid over time.

/// A plan item (a `groupList` item on one of its lists) as the money side
/// reads it: its price, who it's for, and how it's paid.
class PlanItem {
  PlanItem(this.item, {this.start});

  /// An item from a form's fields, before it's saved.
  factory PlanItem.of(Map<String, String> fields, {PlanMonth? start}) =>
      PlanItem(
        ListItem(
          id: '',
          listId: '',
          scope: 'group',
          groupId: null,
          kind: 'groupList',
          version: 0,
          changeNo: 0,
          fields: fields,
          done: false,
          doneBy: null,
          doneAt: null,
          archived: false,
          deleted: false,
          createdBy: null,
          createdAt: '',
          updatedBy: null,
          updatedAt: '',
          sync: 'local',
        ),
        start: start,
      );
  final ListItem item;

  /// The plan's Month 0, for items with no date.
  final PlanMonth? start;

  Map<String, String> get f => item.fields;
  String get id => item.id;
  String get name => f['name'] ?? 'Item';
  String get status => f['status'] ?? 'toBuy';
  String get person => f['person'] ?? '';
  String get account => f['account'] ?? '';
  String get options => f['options'] ?? '';
  bool get isFinal => f['final'] == 'true';
  String get bill => f['bill'] ?? '';
  String get store => f['store'] ?? '';
  String get phase => f['phase'] ?? '';

  /// The Planned spending line it counts toward, or empty (16.5 review).
  String get line => f['line'] ?? '';

  /// Its price: the estimate (amount × price for one), to the centavo.
  BigInt? get price {
    final e = lineEstimate(f);
    return e == null ? null : Estimate(e).centavos;
  }

  /// Only the final option of several counts, and nothing that's Not doing
  /// (R17).
  bool get chosen => options.isEmpty || isFinal;
  bool get counts => chosen && status != 'notDoing';

  /// For Everyone: in the group's totals. An item for one person counts
  /// toward their budget only.
  bool get everyone => person.isEmpty;

  PlanMonth? get date => PlanMonth.parse(f['date'] ?? '');
  int? get months => int.tryParse(f['months'] ?? '');
  BigInt? get monthly => priceCentavos(f['monthly'] ?? '');

  /// How many months, and how much each: as typed, or one payment of its
  /// price when no months are given (a card paid in full).
  int get term => months ?? 1;
  BigInt? get each => monthly ?? (months == null ? price : null);

  /// Paid over time: on an account, with what each month comes to.
  bool get overTime => account.isNotEmpty && each != null;

  /// Its first payment: as set, or the month after it's bought.
  PlanMonth? get first =>
      PlanMonth.parse(f['first'] ?? '') ?? date?.plus(1) ?? start?.plus(1);

  /// What it comes to: months × monthly paid over time, its price in cash.
  BigInt? get total => overTime ? each! * BigInt.from(term) : price;

  /// The total less the price: interest and fees, or rounding while it's
  /// under one centavo a month.
  BigInt? get extra {
    final p = price, t = total;
    return p == null || t == null || !overTime ? null : t - p;
  }

  bool get rounding {
    final e = extra;
    return e != null && e.abs() < BigInt.from(term) && e != BigInt.zero;
  }

  /// Its payments by month, when paid over time.
  Map<PlanMonth, BigInt> get schedule {
    final v = each, from = first;
    if (!overTime || from == null) return const {};
    return {for (var i = 0; i < term; i++) from.plus(i): v!};
  }
}

/// What an item over time says about itself: "3 × ₱2,999.67 from Feb 2027".
String paidOverTimeLine(PlanItem i, String Function(BigInt) amount) {
  final from = i.first;
  return [
    '${i.term} × ${amount(i.each!)}',
    if (from != null) 'from ${from.label}',
  ].join(' ');
}

// Pledges and filling.

/// A month of someone's part: what's due, what's filled and its status.
enum MonthStatus {
  paid('Paid'),
  part('Part paid'),
  due('Due'),
  late('Late'),
  coming('Coming');

  const MonthStatus(this.label);
  final String label;
}

class MonthFill {
  const MonthFill(
    this.month,
    this.pledged,
    this.loan,
    this.filled,
    this.status,
  );
  final PlanMonth month;

  /// The pledge's month and the loan's share of it.
  final BigInt pledged, loan;
  final BigInt filled;
  final MonthStatus status;
  BigInt get due => pledged + loan;
}

/// [dues] filled oldest month first by [paid] (amounts in date order, R17),
/// each month's status as of [today]. Returns the months and what's beyond
/// the last month ("ahead").
({List<MonthFill> months, BigInt ahead}) fillMonths(
  Map<PlanMonth, BigInt> pledged,
  Map<PlanMonth, BigInt> loan,
  Iterable<BigInt> paid,
  PlanMonth today,
) {
  var left = sumMinor(paid);
  final months = {...pledged.keys, ...loan.keys}.toList()..sort();
  final out = <MonthFill>[];
  for (final m in months) {
    final p = pledged[m] ?? BigInt.zero, l = loan[m] ?? BigInt.zero;
    final due = p + l;
    final filled = left >= due
        ? due
        : (left > BigInt.zero ? left : BigInt.zero);
    left -= filled;
    final status = filled >= due && due > BigInt.zero
        ? MonthStatus.paid
        : filled > BigInt.zero
        ? MonthStatus.part
        : m < today
        ? MonthStatus.late
        : m == today
        ? MonthStatus.due
        : MonthStatus.coming;
    out.add(MonthFill(m, p, l, filled, status));
  }
  return (months: out, ahead: left > BigInt.zero ? left : BigInt.zero);
}

// The report.

enum ReportKind { section, account, item, total, person, quiet }

/// One row of the monthly report: a label, the first column (Price), a value
/// per month (null leaves the cell blank) and the last column (Total).
class ReportRow {
  const ReportRow({
    required this.id,
    required this.label,
    required this.kind,
    required this.months,
    this.sub = '',
    this.price,
    this.children = const [],
    this.given,
  });
  final String id, label, sub;
  final ReportKind kind;
  final BigInt? price;
  final List<BigInt?> months;
  final List<ReportRow> children;

  /// The last column when it isn't the months added up (the running
  /// balance's last month).
  final BigInt? given;

  /// The months added up, unless a total is given.
  BigInt get total => given ?? sumMinor(months.whereType<BigInt>());
  BigInt at(int i) => months[i] ?? BigInt.zero;
}

/// Everything the report reads, already parsed.
class PlanMoneyInput {
  const PlanMoneyInput({
    required this.start,
    required this.people,
    required this.shares,
    required this.accounts,
    required this.items,
    required this.pledges,
    this.cashBills = const [],
    this.names = const {},
    this.weights,
    this.logged = const {},
  });

  /// People whose months in [pledges] are what they've logged, not a pledge
  /// table (16.5 review): they have none.
  final Set<String> logged;
  final PlanMonth start;

  /// The plan's people, in the order they're shown.
  final List<String> people;

  /// Each person's planned share (their pledge), when decided.
  final Map<String, BigInt> shares;

  /// Shares to split by (null: equally), for a loan split by shares and for
  /// each person's part of the remaining balance.
  final Map<String, BigInt>? weights;
  final List<PlanAccount> accounts;
  final List<PlanItem> items;

  /// Each person's pledge month table.
  final Map<String, Map<PlanMonth, BigInt>> pledges;

  /// Tagged expenses that aren't an item's or a ticked month's: spent in
  /// cash, in their month.
  final List<({String id, String name, PlanMonth month, BigInt amount})>
  cashBills;
  final Map<String, String> names;
}

class MonthlyReport {
  const MonthlyReport({
    required this.start,
    required this.columns,
    required this.spending,
    required this.totalExpense,
    required this.lessLoan,
    required this.moneyIn,
    required this.parts,
    required this.remaining,
    required this.remainingEach,
    required this.running,
  });
  final PlanMonth start;
  final List<PlanMonth> columns;

  /// Cash, each account and each loan, with their items under them.
  final List<ReportRow> spending;
  final ReportRow totalExpense;

  /// Total expense less the loans' amounts but with their interest; null
  /// without a loan.
  final ReportRow? lessLoan;

  /// Money in, with each person's pledge, the loans received and the loans'
  /// payments under it.
  final ReportRow moneyIn;

  /// Each member's part: their pledge and their share of the loans'
  /// payments.
  final List<ReportRow> parts;
  final ReportRow remaining;
  final List<ReportRow> remainingEach;

  /// The remaining balance added up month by month.
  final ReportRow running;

  /// The months the keeper covers: the running balance below zero.
  List<int> get covering => [
    for (var i = 0; i < columns.length; i++)
      if (running.at(i).isNegative) i,
  ];
}

/// Each person's share of the loans' payments by month.
Map<String, Map<PlanMonth, BigInt>> loanShares(PlanMoneyInput input) {
  final out = {for (final p in input.people) p: <PlanMonth, BigInt>{}};
  for (final a in input.accounts) {
    final loan = LoanFigures.of(a);
    if (loan == null) continue;
    for (final e in loan.payments.entries) {
      final split = splitBetween(
        e.value,
        input.people,
        weights: a.byShares ? (input.weights ?? input.shares) : null,
      );
      for (final s in split.entries) {
        final row = out[s.key] ??= {};
        row[e.key] = (row[e.key] ?? BigInt.zero) + s.value;
      }
    }
  }
  return out;
}

MonthlyReport monthlyReport(PlanMoneyInput input) {
  final loans = [
    for (final a in input.accounts)
      if (LoanFigures.of(a) case final l?) (a, l),
  ];
  final accounts = [
    for (final a in input.accounts)
      if (!a.loan && !a.cash) a,
  ];
  final accountIds = {for (final a in accounts) a.id};
  final group = [
    for (final i in input.items)
      if (i.counts && i.everyone) i,
  ];
  final cashItems = [
    for (final i in group)
      if (!accountIds.contains(i.account) || !i.overTime) i,
  ];
  PlanMonth cashMonth(PlanItem i) => i.date ?? input.start;
  final shares = loanShares(input);

  // The columns: Month 0 to the last month anything lands in.
  final seen = <PlanMonth>{input.start};
  for (final i in cashItems) {
    seen.add(cashMonth(i));
  }
  for (final b in input.cashBills) {
    seen.add(b.month);
  }
  for (final i in group) {
    if (accountIds.contains(i.account)) seen.addAll(i.schedule.keys);
  }
  for (final (_, l) in loans) {
    seen
      ..add(l.received)
      ..addAll(l.payments.keys);
  }
  for (final p in input.pledges.values) {
    seen.addAll(p.keys);
  }
  final first = seen.reduce((a, b) => a < b ? a : b);
  final last = seen.reduce((a, b) => a > b ? a : b);
  final columns = [for (var m = first; m <= last; m = m.plus(1)) m];
  final at = {for (var i = 0; i < columns.length; i++) columns[i]: i};

  List<BigInt?> blank() => List<BigInt?>.filled(columns.length, null);
  List<BigInt?> zero() => List<BigInt?>.filled(columns.length, BigInt.zero);
  void add(List<BigInt?> row, PlanMonth m, BigInt v) {
    final i = at[m]!;
    row[i] = (row[i] ?? BigInt.zero) + v;
  }

  List<BigInt?> sumRows(Iterable<ReportRow> rows) {
    final out = zero();
    for (final r in rows) {
      for (var i = 0; i < columns.length; i++) {
        out[i] = out[i]! + r.at(i);
      }
    }
    return out;
  }

  BigInt? sumPrices(Iterable<ReportRow> rows) {
    final p = rows.map((r) => r.price).whereType<BigInt>();
    return p.isEmpty ? null : sumMinor(p);
  }

  // Cash: items in their month (a bought one's own expense instead), and
  // tagged expenses that aren't anything else's.
  final cashRows = <ReportRow>[
    for (final i in cashItems)
      () {
        final row = blank();
        final p = i.price;
        if (p != null) add(row, cashMonth(i), p);
        return ReportRow(
          id: 'item-${i.id}',
          label: i.name,
          kind: ReportKind.item,
          price: p,
          months: row,
        );
      }(),
    for (final b in input.cashBills)
      () {
        final row = blank();
        add(row, b.month, b.amount);
        return ReportRow(
          id: 'bill-${b.id}',
          label: b.name,
          kind: ReportKind.item,
          price: b.amount,
          months: row,
        );
      }(),
  ];
  final cashRow = ReportRow(
    id: 'account-cash',
    label: 'Cash',
    kind: ReportKind.account,
    price: sumPrices(cashRows) ?? BigInt.zero,
    months: sumRows(cashRows),
    children: cashRows,
  );

  String holderName(PlanAccount a) =>
      a.holder.isEmpty ? '' : (input.names[a.holder] ?? '');
  // Each account folds to a row per term, and each term to its items (16.7
  // review, as Credit & Installments' report does).
  final accountRows = <ReportRow>[
    for (final a in accounts)
      () {
        final byTerm = <int, List<ReportRow>>{};
        for (final i in group) {
          if (i.account != a.id || !i.overTime) continue;
          final row = blank();
          for (final e in i.schedule.entries) {
            add(row, e.key, e.value);
          }
          (byTerm[i.term] ??= []).add(
            ReportRow(
              id: 'item-${i.id}',
              label: i.name,
              kind: ReportKind.item,
              price: i.price,
              months: row,
            ),
          );
        }
        final items = [for (final rows in byTerm.values) ...rows];
        final terms = [
          for (final t in byTerm.keys.toList()..sort())
            ReportRow(
              id: 'term-${a.id}-$t',
              label: t == 1 ? '1 month' : '$t months',
              kind: ReportKind.item,
              price: sumPrices(byTerm[t]!) ?? BigInt.zero,
              months: sumRows(byTerm[t]!),
              children: byTerm[t]!,
            ),
        ];
        return ReportRow(
          id: 'account-${a.id}',
          label: a.name.isEmpty ? a.type.label : a.name,
          sub: [
            holderName(a),
            if (a.billDay != null) 'due on day ${a.billDay}',
          ].where((x) => x.isNotEmpty).join(' · '),
          kind: ReportKind.account,
          price: sumPrices(items) ?? BigInt.zero,
          months: sumRows(items),
          children: terms,
        );
      }(),
  ];
  final loanRows = <ReportRow>[
    for (final (a, l) in loans)
      () {
        final principal = blank(), interest = blank(), pay = blank();
        final p = l.principal;
        for (final e in l.payments.entries) {
          add(pay, e.key, e.value);
          add(principal, e.key, p[e.key]!);
          add(interest, e.key, e.value - p[e.key]!);
        }
        return ReportRow(
          id: 'account-${a.id}',
          label: a.name.isEmpty ? 'Loan' : a.name,
          sub: holderName(a),
          kind: ReportKind.account,
          // As the sheet does: a loan isn't bought, so its first column is
          // what's paid back in all.
          price: l.total,
          months: pay,
          children: [
            ReportRow(
              id: 'loan-${a.id}-amount',
              label: 'Amount borrowed',
              kind: ReportKind.item,
              price: l.amount,
              months: principal,
            ),
            ReportRow(
              id: 'loan-${a.id}-interest',
              label: 'Interest and fees',
              kind: ReportKind.item,
              price: l.interest,
              months: interest,
            ),
          ],
        );
      }(),
  ];
  final spending = [cashRow, ...accountRows, ...loanRows];
  final totalExpense = ReportRow(
    id: 'total-expense',
    label: 'Total expense',
    kind: ReportKind.total,
    price: sumPrices(spending),
    months: sumRows(spending),
  );
  ReportRow? lessLoan;
  if (loans.isNotEmpty) {
    final row = [...totalExpense.months];
    for (final (_, l) in loans) {
      for (final e in l.principal.entries) {
        final i = at[e.key]!;
        row[i] = row[i]! - e.value;
      }
    }
    lessLoan = ReportRow(
      id: 'total-less-loan',
      label: 'Total expense less the loan',
      sub: 'its interest and fees kept',
      kind: ReportKind.total,
      price:
          (totalExpense.price ?? BigInt.zero) -
          sumMinor(loans.map((x) => x.$2.amount)),
      months: row,
    );
  }

  // Money in: pledges, the loans when received, and the loans' payments
  // from each person.
  String name(String p) => input.names[p] ?? 'Someone';
  final pledgeRows = <ReportRow>[
    for (final p in input.people)
      () {
        final row = blank();
        for (final e in (input.pledges[p] ?? const {}).entries) {
          add(row, e.key, e.value);
        }
        return ReportRow(
          id: 'pledge-$p',
          label: name(p),
          sub: input.logged.contains(p) ? 'logged' : 'share',
          kind: ReportKind.item,
          months: row,
        );
      }(),
  ];
  final receivedRows = <ReportRow>[
    for (final (a, l) in loans)
      () {
        final row = blank();
        add(row, l.received, l.amount);
        return ReportRow(
          id: 'received-${a.id}',
          label: a.name.isEmpty ? 'Loan' : a.name,
          sub: 'received',
          kind: ReportKind.item,
          months: row,
        );
      }(),
  ];
  final shareRows = <ReportRow>[
    if (loans.isNotEmpty)
      for (final p in input.people)
        () {
          final row = blank();
          for (final e in (shares[p] ?? const {}).entries) {
            add(row, e.key, e.value);
          }
          return ReportRow(
            id: 'loanshare-$p',
            label: name(p),
            sub: 'for the loan',
            kind: ReportKind.item,
            months: row,
          );
        }(),
  ];
  final inRows = [...pledgeRows, ...receivedRows, ...shareRows];
  final moneyIn = ReportRow(
    id: 'money-in',
    label: 'Money in',
    kind: ReportKind.total,
    months: sumRows(inRows),
    children: inRows,
  );
  final moneyInWithPrice = ReportRow(
    id: moneyIn.id,
    label: moneyIn.label,
    kind: moneyIn.kind,
    months: moneyIn.months,
    children: moneyIn.children,
    price: moneyIn.total,
  );

  final parts = <ReportRow>[
    for (final p in input.people)
      () {
        final row = zero();
        for (final e in (input.pledges[p] ?? const {}).entries) {
          add(row, e.key, e.value);
        }
        for (final e in (shares[p] ?? const {}).entries) {
          add(row, e.key, e.value);
        }
        final r = ReportRow(
          id: 'part-$p',
          label: name(p),
          kind: ReportKind.person,
          months: row,
        );
        return ReportRow(
          id: r.id,
          label: r.label,
          kind: r.kind,
          months: r.months,
          price: r.total,
        );
      }(),
  ];

  final remainingMonths = [
    for (var i = 0; i < columns.length; i++) moneyIn.at(i) - totalExpense.at(i),
  ];
  final remaining = ReportRow(
    id: 'remaining',
    label: 'Remaining balance',
    kind: ReportKind.total,
    price: moneyIn.total - (totalExpense.price ?? BigInt.zero),
    months: remainingMonths,
  );
  final each = {for (final p in input.people) p: zero()};
  for (var i = 0; i < columns.length; i++) {
    final split = splitBetween(
      remainingMonths[i],
      input.people,
      weights: input.weights,
    );
    for (final e in split.entries) {
      each[e.key]![i] = e.value;
    }
  }
  final remainingEach = [
    for (final p in input.people)
      ReportRow(
        id: 'remaining-$p',
        label: name(p),
        kind: ReportKind.person,
        months: each[p]!,
      ),
  ];
  var run = BigInt.zero;
  final running = ReportRow(
    id: 'running',
    label: 'Running balance',
    kind: ReportKind.quiet,
    months: [for (final v in remainingMonths) run += v],
    given: run,
  );
  return MonthlyReport(
    start: input.start,
    columns: columns,
    spending: spending,
    totalExpense: totalExpense,
    lessLoan: lessLoan,
    moneyIn: moneyInWithPrice,
    parts: parts,
    remaining: remaining,
    remainingEach: remainingEach,
    running: running,
  );
}

// Budgets.

class BudgetLine {
  const BudgetLine(
    this.id,
    this.label,
    this.budget,
    this.spent, {
    this.sub = '',
  });
  final String id, label, sub;
  final BigInt? budget;
  final BigInt spent;
  BigInt? get left => budget == null ? null : budget! - spent;
}

/// Budgets by account (R17): what's been put on each, as its final items'
/// prices, Cash included; everyone's items and each person's alike.
List<BudgetLine> budgetsByAccount(
  List<PlanAccount> accounts,
  List<PlanItem> items, {
  Map<String, String> names = const {},
}) {
  final cash = accounts.where((a) => a.cash).firstOrNull;
  final real = [
    for (final a in accounts)
      if (!a.cash && !a.loan) a,
  ];
  final ids = {for (final a in real) a.id};
  BigInt spentOn(bool Function(PlanItem) where) => sumMinor([
    for (final i in items)
      if (i.counts && where(i)) i.price ?? BigInt.zero,
  ]);
  return [
    BudgetLine(
      'cash',
      'Cash',
      cash?.budget,
      spentOn((i) => !ids.contains(i.account)),
    ),
    for (final a in real)
      BudgetLine(
        a.id,
        a.name.isEmpty ? a.type.label : a.name,
        a.budget,
        spentOn((i) => i.account == a.id),
        sub: names[a.holder] ?? '',
      ),
  ];
}

/// Budgets by line (16.5 review): each Planned spending line's amount as its
/// budget, and the prices of the chosen, Everyone's items on it as spent.
/// Then Not on a line: Everyone's chosen items on no line (or a line that's
/// gone), and [unlinked], the plan's expenses that aren't an item's, so the
/// lines add up to what the plan spends.
List<BudgetLine> budgetsByLine(
  List<({String id, String name, BigInt amount})> lines,
  List<PlanItem> items, {
  BigInt? unlinked,
}) {
  final ids = {for (final l in lines) l.id};
  BigInt spentOn(bool Function(PlanItem) where) => sumMinor([
    for (final i in items)
      if (i.counts && i.everyone && where(i)) i.price ?? BigInt.zero,
  ]);
  return [
    for (final l in lines)
      BudgetLine(l.id, l.name, l.amount, spentOn((i) => i.line == l.id)),
    BudgetLine(
      'none',
      'Not on a line',
      null,
      spentOn((i) => !ids.contains(i.line)) + (unlinked ?? BigInt.zero),
    ),
  ];
}

/// Budgets by person (R17): Everyone's items, then each person's own.
List<BudgetLine> budgetsByPerson(
  List<String> people,
  List<PlanItem> items, {
  BigInt? everyone,
  Map<String, BigInt> budgets = const {},
  Map<String, String> names = const {},
}) {
  BigInt spentBy(String person) => sumMinor([
    for (final i in items)
      if (i.counts && i.person == person) i.price ?? BigInt.zero,
  ]);
  return [
    BudgetLine('everyone', 'Everyone', everyone, spentBy('')),
    for (final p in people)
      BudgetLine(p, names[p] ?? 'Someone', budgets[p], spentBy(p)),
  ];
}

/// The money a plan has coming in with its loans (R17): the pledges (the
/// target), the amounts borrowed and the loans' payments, which members put
/// in month by month. Null without a loan: the target is the whole then.
BigInt? moneyInWithLoans(BigInt? target, Iterable<PlanAccount> accounts) {
  final loans = [for (final a in accounts) ?LoanFigures.of(a)];
  if (loans.isEmpty) return null;
  return (target ?? BigInt.zero) +
      sumMinor(loans.map((l) => l.amount + l.total));
}
