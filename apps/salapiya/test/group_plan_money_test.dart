import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/lists/list_model.dart';
import 'package:salapiya/local/finance_domain.dart' show sumMinor;
import 'package:salapiya/shared/group_plan_money.dart';

// Plans paid over time (0.8, rule R17): pure figures, exact centavos. The
// renovation sheet's "Pleasant Field Report" is the fixture: its month
// columns come out to the centavo, and where the sheet carries fractions
// the differences are named below.

const rency = '20000000-0000-4000-8000-000000000001';
const russel = '20000000-0000-4000-8000-000000000002';
const raymart = '20000000-0000-4000-8000-000000000003';
const rendel = '20000000-0000-4000-8000-000000000004';
const people = [rency, russel, raymart];
const names = {
  rency: 'Rency',
  russel: 'Russel',
  raymart: 'Raymart',
  rendel: 'Rendel',
};

BigInt c(String pesos) {
  final neg = pesos.startsWith('-');
  final p = (neg ? pesos.substring(1) : pesos).replaceAll(',', '');
  final parts = p.split('.');
  final v =
      BigInt.parse(parts[0]) * BigInt.from(100) +
      BigInt.parse((parts.length > 1 ? parts[1] : '').padRight(2, '0'));
  return neg ? -v : v;
}

ListDoc account(String id, Map<String, String> fields) => ListDoc(
  id: id,
  scope: 'group',
  groupId: 'g',
  kind: 'groupPlanAccount',
  version: 1,
  changeNo: 1,
  fields: accountFields({'plan': 'plan', ...fields}),
  archived: false,
  deleted: false,
  createdBy: null,
  createdAt: '2026-11-01T00:00:00Z',
  updatedBy: null,
  updatedAt: '2026-11-01T00:00:00Z',
  sync: 'synced',
);

var _n = 0;
ListItem thing(Map<String, String> fields, {String? id, bool done = false}) =>
    ListItem(
      id: id ?? 'item-${_n++}',
      listId: 'list',
      scope: 'group',
      groupId: 'g',
      kind: 'groupList',
      version: 1,
      changeNo: 1,
      fields: fields,
      done: done,
      doneBy: null,
      doneAt: null,
      archived: false,
      deleted: false,
      createdBy: null,
      createdAt: '2026-11-01T00:00:00Z',
      updatedBy: null,
      updatedAt: '2026-11-01T00:00:00Z',
      sync: 'synced',
    );

const start = PlanMonth(2026, 11);

PlanItem cash(String name, String price) => PlanItem(
  thing({'name': name, 'price': price, 'date': '2026-11-15'}),
  start: start,
);

PlanItem over(
  String acct,
  String name,
  String price,
  String monthly, {
  String months = '',
  String first = '',
}) => PlanItem(
  thing({
    'name': name,
    'price': price,
    'account': acct,
    'months': months,
    'monthly': monthly,
    'first': first,
    'date': '2026-11-15',
  }),
  start: start,
);

// The sheet's accounts: who holds each, and when its payments start.
final cc = account('cc', {
  'type': 'card',
  'name': 'CC (SB Wave)',
  'holder': rency,
});
final bnpl = account('bnpl', {
  'type': 'later',
  'name': 'CC (BNPL)',
  'holder': russel,
  'months': '3',
});
final tiktok = account('tiktok', {
  'type': 'later',
  'name': 'TikTok PayLater',
  'holder': raymart,
  'months': '3',
});
final spay3 = account('spay3', {
  'type': 'later',
  'name': 'SPayLater 3 months',
  'holder': rendel,
  'months': '3',
});
final spay3rency = account('spay3rency', {
  'type': 'later',
  'name': 'SPayLater 3 months',
  'holder': rency,
  'months': '3',
});
final spay12 = account('spay12', {
  'type': 'later',
  'name': 'SPayLater 12 months',
  'holder': rendel,
  'months': '12',
});
final loan = account('loan', {
  'type': 'loan',
  'name': 'SB Ready Cash Loan',
  'holder': rency,
  'amount': '80000',
  'received': '2026-11-01',
  'first': '2026-12-01',
  'months': '24',
  'monthly': '4133.32',
  'split': 'equal',
});

List<PlanItem> sheetItems() => [
  for (final (n, p) in const [
    ('(Association Dues)', '5785.31'),
    ('(Kitchen Renovation)', '90000'),
    ('(Meralco)', '10500'),
    ('Processing Fee', '2500'),
    ('Solignum', '700'),
    ('(Internet Connection)', '2800'),
    ('(Front Gate Renovation)', '50000'),
    ('Aircon Transfer', '14000'),
    ('(Door Hamba)', '3000'),
    ('Delivery Fee (Rosario 1)', '300'),
    ('Dining Set', '18000'),
    ('Miscellaneous', '7000'),
    ('Screen Door', '8500'),
    ('Trash Can', '780'),
    ('Wall Clock', '465'),
    ('(Kitchen Extension)', '20000'),
    ('Lalamove', '1198'),
    ('Rotating Toothbrush Rack', '218'),
    ('Christmas/New Year', ''),
  ])
    cash(n, p),
  // A card paid in full the month after: no months typed.
  for (final (n, p) in const [
    ('Address Plate Number', '1241'),
    ('Gate Lamp', '1152'),
    ('Door Bell', '742'),
    ('Portable Generator', '1555'),
    ('Bless this Home Wall Sign', '278'),
  ])
    over('cc', n, p, ''),
  for (final (n, p, m) in const [
    ('Cabinet (Living Room)', '8999', '2999.67'),
    ('Delivery Fee (IKEA)', '999', '333'),
    ('Dining Table Runner', '199', '66.33'),
    ('Mirror (Kitchen)', '1596', '532'),
    ('Sofa Bed', '14999', '4999.67'),
  ])
    over('bnpl', n, p, m, months: '3', first: '2027-02-01'),
  over('tiktok', 'Sink (Kitchen)', '2647.47', '882.49', months: '3'),
  for (final (n, p, m) in const [
    ('Cabinet (Bathroom)', '2215.93', '738.64'),
    ('Cabinet (Kitchen)', '3592.07', '1197.36'),
    ('CCTV SD Card', '2581', '860.33'),
    ('TV Holder', '1349', '449.67'),
  ])
    over('spay3', n, p, m, months: '3'),
  for (final (n, p, m) in const [
    ('Slim Rice Dispenser', '530.97', '176.99'),
    ('Toilet Brush Set', '522.96', '174.32'),
    ('Bathroom Rack', '390.63', '130.21'),
    ('Soap Rack', '295.62', '98.54'),
    ('Water Hose Reel Set', '1035.96', '345.32'),
  ])
    over('spay3rency', n, p, m, months: '3'),
  for (final (n, p, m) in const [
    ('BBQ Charcoal Grill', '1662', '187.43'),
    ('Bidet', '786.45', '88.69'),
    ('CCTV', '2072.88', '233.76'),
    ('Dish Rack', '2426.93', '273.69'),
    ('Faucet (Bathroom)', '373.44', '42.11'),
    ('Fluted Panel', '1169.70', '131.91'),
    ('Lamp Stand', '1699', '191.60'),
    ('Last Supper', '770.28', '86.87'),
    ('LED Lights (Bedroom)', '2271.84', '256.20'),
    ('LED Lights (TV)', '655.04', '73.87'),
    ('Light Bulbs (Living Room)', '759', '85.59'),
    ('Light Bulbs (Dining Room)', '639', '72.06'),
    ('Light Bulb (Other Rooms)', '2676', '301.77'),
    ('Shower Heater', '4541.61', '512.16'),
    ('Stove', '3150.55', '355.29'),
    ('Welcome Mat', '111.77', '12.60'),
    ('Vacuum', '1447', '163.18'),
    ('Ladder', '1301', '146.71'),
  ])
    over('spay12', n, p, m, months: '12'),
  // The refunded SD card on the 12-month plan: Not doing, so it counts for
  // nothing.
  PlanItem(
    thing({
      'name': 'CCTV SD Card (Refunded)',
      'account': 'spay12',
      'months': '12',
      'monthly': '0',
      'status': 'notDoing',
    }),
    start: start,
  ),
];

Map<String, Map<PlanMonth, BigInt>> sheetPledges() => {
  rency: parseSchedule('2026-11=58000,2026-12=20000,2027-02=12000'),
  russel: {
    start: c('40000'),
    ...spreadEvenly(c('40000'), const PlanMonth(2027, 1), 10),
    ...spreadEvenly(c('10000'), const PlanMonth(2027, 11), 5),
  },
  raymart: parseSchedule('2026-11=50000,2027-01=30000,2027-05=10000'),
};

PlanMoneyInput sheet() => PlanMoneyInput(
  start: start,
  people: people,
  shares: {for (final p in people) p: c('90000')},
  accounts: [
    for (final d in [cc, bnpl, tiktok, spay3, spay3rency, spay12, loan])
      PlanAccount(d, const []),
  ],
  items: sheetItems(),
  pledges: sheetPledges(),
  names: names,
);

List<BigInt> months(ReportRow r) => [
  for (var i = 0; i < r.months.length; i++) r.at(i),
];
List<BigInt> repeat(String v, int n) => List.filled(n, c(v));

void main() {
  group('the renovation sheet, month by month', () {
    final r = monthlyReport(sheet());

    test('25 columns, Nov 2026 (Month 0) to Nov 2028 (Month 24)', () {
      expect(r.columns.length, 25);
      expect(r.columns.first.label, 'Nov 2026');
      expect(r.columns.last.label, 'Nov 2028');
      expect(monthNumber(r.columns[24], r.start), 'Month 24');
    });

    test('Total expense matches every month, and its first column', () {
      expect(months(r.totalExpense), [
        c('235746.31'),
        c('17370.68'),
        c('12402.68'),
        c('21333.35'),
        c('16279.48'),
        c('16279.48'),
        ...repeat('7348.81', 7),
        ...repeat('4133.32', 12),
      ]);
      expect(r.totalExpense.price, c('410381.09'));
      // The sheet shows 420,453.48 from its hidden fractions; its own month
      // columns add up to 420,453.49, which is what's here.
      expect(r.totalExpense.total, c('420453.49'));
    });

    test('each account adds up its items, checkable against the app', () {
      ReportRow acct(String id) =>
          r.spending.firstWhere((x) => x.id == 'account-$id');
      expect(acct('cash').at(0), c('235746.31'));
      expect(acct('cash').price, c('235746.31'));
      expect(months(acct('cc')).sublist(0, 3), [
        BigInt.zero,
        c('4968'),
        BigInt.zero,
      ]);
      expect(acct('bnpl').at(3), c('8930.67'));
      expect(acct('bnpl').at(5), c('8930.67'));
      expect(acct('bnpl').price, c('26792'));
      // Three typed months of 8,930.67: one centavo over the sheet's
      // 26,792.00, which divides without rounding.
      expect(acct('bnpl').total, c('26792.01'));
      expect(acct('tiktok').at(1), c('882.49'));
      expect(acct('spay3').at(1), c('3246'));
      expect(acct('spay3').total, c('9738'));
      expect(acct('spay3rency').at(2), c('925.38'));
      expect(acct('spay12').at(1), c('3215.49'));
      expect(acct('spay12').at(13), BigInt.zero);
      expect(acct('spay12').price, c('28513.49'));
      expect(acct('spay12').total, c('38585.88'));
      expect(acct('loan').at(1), c('4133.32'));
      expect(acct('loan').price, c('99199.68'));
    });

    test('Total expense less the loan keeps its interest', () {
      final less = r.lessLoan!;
      expect(less.price, c('330381.09'));
      expect(less.at(0), c('235746.31'));
      expect(less.at(1), c('14037.35'));
      expect(less.at(2), c('9069.35'));
      // CC (BNPL)'s months are 8,930.666… in the sheet; typed as the app
      // shows them (8,930.67) they're a centavo over in months 3–5.
      expect(less.at(3), c('18000.02'));
      expect(less.at(4), c('12946.15'));
      expect(less.at(5), c('12946.15'));
      expect(less.at(6), c('4015.48'));
      expect(months(less).sublist(13, 17), repeat('799.99', 4));
      // ₱80,000.00 over 24 months is ₱3,333.33 with the 8 centavos left on
      // the last 8 months, so months 17–24 are a centavo under the sheet.
      expect(months(less).sublist(17), repeat('799.98', 8));
    });

    test('Money in matches every month: pledges, the loan, its payments', () {
      expect(months(r.moneyIn), [
        c('228000'),
        c('24133.32'),
        c('38133.32'),
        c('20133.32'),
        c('8133.32'),
        c('8133.32'),
        c('18133.32'),
        ...repeat('8133.32', 5),
        ...repeat('6133.32', 5),
        ...repeat('4133.32', 8),
      ]);
      expect(r.moneyIn.total, c('449199.68'));
    });

    test('each member\'s part: their pledge and their loan share', () {
      ReportRow part(String p) => r.parts.firstWhere((x) => x.id == 'part-$p');
      // ₱4,133.32 ÷ 3: Rency, first in canonical order, takes the extra
      // centavo (§49). The sheet shows ₱1,377.77 each, ₱4,133.31 in all.
      expect(part(rency).at(1), c('21377.78'));
      expect(part(russel).at(2), c('5377.77'));
      expect(part(raymart).at(2), c('31377.77'));
      expect(part(rency).total, c('123066.72'));
      expect(part(russel).total, c('123066.48'));
      expect(
        sumMinor(r.parts.map((p) => p.total)),
        c('449199.68') - c('80000'),
      );
    });

    test('Remaining balance matches every month, each month on its own', () {
      expect(months(r.remaining), [
        c('-7746.31'),
        c('6762.64'),
        c('25730.64'),
        c('-1200.03'),
        c('-8146.16'),
        c('-8146.16'),
        c('10784.51'),
        ...repeat('784.51', 5),
        c('-1215.49'),
        ...repeat('2000', 4),
        ...repeat('0', 8),
      ]);
      expect(r.remaining.price, c('38818.59'));
      // Per member it's the month split three ways, the extra centavo to
      // the first in canonical order; the sheet rounds total ÷ 3.
      expect(r.remainingEach.map((x) => x.at(0)), [
        c('-2582.11'),
        c('-2582.10'),
        c('-2582.10'),
      ]);
      expect(r.remainingEach.map((x) => x.at(1)), [
        c('2254.22'),
        c('2254.21'),
        c('2254.21'),
      ]);
      for (var i = 0; i < r.columns.length; i++) {
        expect(
          sumMinor(r.remainingEach.map((x) => x.at(i))),
          r.remaining.at(i),
        );
      }
    });

    test('Running balance, and the months the keeper covers', () {
      expect(r.running.at(0), c('-7746.31'));
      expect(r.running.at(1), c('-983.67'));
      expect(r.running.at(2), c('24746.97'));
      expect(r.running.at(12), c('20746.19'));
      expect(r.running.total, c('28746.19'));
      expect(r.covering, [0, 1]);
    });
  });

  group('an item paid over time', () {
    final items = sheetItems();
    PlanItem named(String n) => items.firstWhere((i) => i.name == n);

    test(
      'total is months × the typed monthly amount; interest is the rest',
      () {
        final bbq = named('BBQ Charcoal Grill');
        expect(bbq.total, c('2249.16'));
        expect(bbq.extra, c('587.16'));
        expect(bbq.rounding, isFalse);
        expect(bbq.first, const PlanMonth(2026, 12));
        expect(bbq.schedule.length, 12);
      },
    );

    test('a difference under a centavo a month reads as rounding', () {
      expect(named('Cabinet (Living Room)').extra, c('0.01'));
      expect(named('Cabinet (Living Room)').rounding, isTrue);
      expect(named('Cabinet (Bathroom)').extra, c('-0.01'));
      expect(named('Cabinet (Bathroom)').rounding, isTrue);
    });

    test('a card with no months is one payment of its price', () {
      final plate = named('Address Plate Number');
      expect(plate.schedule, {const PlanMonth(2026, 12): c('1241')});
      expect(plate.extra, BigInt.zero);
    });

    test(
      'only the final option counts, and only Everyone\'s in the totals',
      () {
        final a = PlanItem(
          thing({
            'name': 'Stove',
            'price': '4100',
            'options': 'o',
            'final': 'false',
          }),
          start: start,
        );
        final b = PlanItem(
          thing({
            'name': 'Stove',
            'price': '3990',
            'options': 'o',
            'final': 'true',
          }),
          start: start,
        );
        final mine = PlanItem(
          thing({'name': 'Bed Frame', 'price': '2000', 'person': rency}),
          start: start,
        );
        expect([a.counts, b.counts, mine.counts], [false, true, true]);
        expect(mine.everyone, isFalse);
        final r = monthlyReport(
          PlanMoneyInput(
            start: start,
            people: people,
            shares: const {},
            accounts: const [],
            items: [a, b, mine],
            pledges: const {},
          ),
        );
        expect(r.totalExpense.at(0), c('3990'));
        final byPerson = budgetsByPerson(
          people,
          [a, b, mine],
          everyone: c('150000'),
          budgets: {rency: c('50000')},
          names: names,
        );
        expect(byPerson.first.spent, c('3990'));
        expect(byPerson.first.left, c('146010'));
        expect(byPerson[1].spent, c('2000'));
        expect(byPerson[1].left, c('48000'));
      },
    );
  });

  group('the loan', () {
    test('its payments, total and interest, as typed', () {
      final l = LoanFigures.of(PlanAccount(loan, const []))!;
      expect(l.total, c('99199.68'));
      expect(l.interest, c('19199.68'));
      expect(l.last, const PlanMonth(2028, 11));
      expect(sumMinor(l.principal.values), c('80000'));
      expect(l.principal[const PlanMonth(2026, 12)], c('3333.33'));
      expect(l.principal[const PlanMonth(2028, 11)], c('3333.34'));
    });

    test('split by shares follows them, to the centavo', () {
      final input = PlanMoneyInput(
        start: start,
        people: people,
        shares: {rency: c('50'), russel: c('25'), raymart: c('25')},
        accounts: [
          PlanAccount(
            account('l', {
              'type': 'loan',
              'amount': '1000',
              'received': '2026-11-01',
              'months': '1',
              'monthly': '1000.01',
              'split': 'shares',
            }),
            const [],
          ),
        ],
        items: const [],
        pledges: const {},
      );
      final shares = loanShares(input);
      final m = const PlanMonth(2026, 12);
      expect(shares[rency]![m], c('500.01'));
      expect(shares[russel]![m], c('250'));
      expect(shares[raymart]![m], c('250'));
    });
  });

  group('splits and pledges', () {
    test('spread evenly puts the centavos left on the last months', () {
      final s = spreadEvenly(c('90000'), const PlanMonth(2027, 1), 7);
      expect(s.values.toList(), [
        ...repeat('12857.14', 5),
        ...repeat('12857.15', 2),
      ]);
      expect(sumMinor(s.values), c('90000'));
      expect(writeSchedule(s).split(',').first, '2027-01=12857.14');
    });

    test('a negative amount splits mirrored and adds up', () {
      final s = splitBetween(
        c('-10'),
        people,
        weights: {rency: c('1'), russel: c('1'), raymart: c('1')},
      );
      expect(sumMinor(s.values), c('-10'));
      expect(s[rency], c('-3.34'));
      expect(splitBetween(c('-0.02'), people).values.toList(), [
        c('-0.01'),
        c('-0.01'),
        BigInt.zero,
      ]);
    });

    test('a schedule reads and writes back the same', () {
      const raw = '2026-11=58000,2026-12=20000.5,2027-02=12000';
      expect(
        writeSchedule(parseSchedule(raw)),
        '2026-11=58000,2026-12=20000.50,2027-02=12000',
      );
    });

    test('contributions fill the oldest month first', () {
      final pledge = sheetPledges()[russel]!;
      final shares = loanShares(sheet())[russel]!;
      final f = fillMonths(pledge, shares, [
        c('40000'),
        c('5377.77'),
        c('2000'),
      ], const PlanMonth(2027, 2));
      final byMonth = {for (final m in f.months) m.month: m};
      expect(byMonth[start]!.status, MonthStatus.paid);
      expect(byMonth[const PlanMonth(2026, 12)]!.status, MonthStatus.paid);
      expect(byMonth[const PlanMonth(2027, 1)]!.status, MonthStatus.paid);
      expect(byMonth[const PlanMonth(2027, 2)]!.filled, c('622.23'));
      expect(byMonth[const PlanMonth(2027, 2)]!.status, MonthStatus.part);
      expect(byMonth[const PlanMonth(2027, 3)]!.status, MonthStatus.coming);
      expect(f.ahead, BigInt.zero);
      final late = fillMonths(
        pledge,
        shares,
        const [],
        const PlanMonth(2027, 2),
      );
      expect(late.months.first.status, MonthStatus.late);
      expect(
        late.months
            .firstWhere((m) => m.month == const PlanMonth(2027, 2))
            .status,
        MonthStatus.due,
      );
    });
  });

  group('budgets and money in', () {
    test('by line: each line against its chosen items, then Not on a line '
        'with the expenses that aren’t an item’s', () {
      PlanItem on(
        String name,
        String price,
        String line, {
        Map<String, String> more = const {},
      }) => PlanItem(
        thing({'name': name, 'price': price, 'line': line, ...more}),
      );
      final lines = budgetsByLine(
        [
          (id: 'food', name: 'Food', amount: c('6500')),
          (id: 'venue', name: 'Venue', amount: c('2000')),
        ],
        [
          on('Cake', '1200', 'food'),
          on('Lechon', '3500', 'food'),
          on('Chairs', '2450', 'venue'),
          on('Tent', '900', 'venue', more: {'status': 'notDoing'}),
          on('Her gift', '500', 'food', more: {'person': rency}),
          on('Balloons', '450', ''),
          on('Old line', '100', 'gone'),
        ],
        unlinked: c('300'),
      );
      expect(lines.map((l) => l.label), ['Food', 'Venue', 'Not on a line']);
      expect(lines[0].spent, c('4700'));
      expect(lines[0].left, c('1800'));
      expect(lines[1].left, c('-450'));
      expect(lines[2].budget, isNull);
      expect(lines[2].spent, c('850'));
    });

    test('by account: the final items\' prices, Cash included', () {
      final lines = budgetsByAccount(
        [
          PlanAccount(
            account('bnpl', {...bnpl.fields, 'budget': '50000'}),
            const [],
          ),
          PlanAccount(loan, const []),
        ],
        sheetItems(),
        names: names,
      );
      expect(lines.map((l) => l.label), ['Cash', 'CC (BNPL)']);
      expect(lines[0].budget, isNull);
      expect(lines[1].spent, c('26792'));
      expect(lines[1].left, c('23208'));
      expect(lines[1].sub, 'Russel');
    });

    test('with a loan, what comes in is the pledges, the loan and its '
        'payments', () {
      expect(
        moneyInWithLoans(c('270000'), [PlanAccount(loan, const [])]),
        c('449199.68'),
      );
      expect(moneyInWithLoans(c('270000'), const []), isNull);
    });
  });
}
