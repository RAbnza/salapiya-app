import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/app/overview_formulas.dart';
import 'package:salapiya/finance/debt_formulas.dart';
import 'package:salapiya/prototype/fixtures.dart' show DemoMoney;

// "How it's worked out" for Debts (14.5): each card's lines end on the
// figure the card shows, from the values it already holds.
String a(BigInt v) => DemoMoney.format(v);
BigInt p(int pesos) => BigInt.from(pesos * 100);

void main() {
  test('What you owe adds up each debt; cards are separate', () {
    final lines = owedFormulas(
      a,
      debts: [p(12000), p(3000)],
      total: p(15000),
      now: p(15000),
      before: p(16500),
      since: 'Sat, 31 Oct',
    );
    expect(lines.first.formula, endsWith('cards are separate'));
    expect(lines.first.worked, '₱12,000.00 + ₱3,000.00');
    expect(lines.first.result, '₱15,000.00');
    expect(lines.last.result, 'down 9.0%');
  });

  test('the due tiles add up what’s left on each payment', () {
    expect(overdueFormulas(a, [p(500), p(250)]).single.result, '₱750.00');
    final next = nextFormulas(a, [p(1000)], 'Thu, 3 Dec').single;
    expect(next.formula, contains('Thu, 3 Dec'));
    expect(next.result, '₱1,000.00');
    expect(thisMonthFormulas(a, const []).single.result, '₱0.00');
  });

  test('a month chart: the total and the busiest month', () {
    final lines = monthBarsFormulas(
      a,
      months: [('2026-11-01', p(500)), ('2026-12-01', p(1500))],
      what: 'what’s due',
      totalName: 'Next six months',
      monthName: (m) => m.substring(0, 7),
    );
    expect(lines.first.result, '₱2,000.00');
    expect(lines.last.worked, '2026-12');
    expect(lines.last.result, '₱1,500.00');
  });

  test('Payoff: scheduled − left = logged; overdue apart', () {
    final lines = payoffFormulas(
      a,
      outstanding: p(4100),
      scheduled: [p(1000), p(1000), p(1000), p(1000)],
      left: [p(500), p(1000), p(1000)],
      overdue: [p(500)],
      onePayment: false,
      clearing: p(200),
    );
    expect(lines.first.result, '₱4,100.00');
    expect(lines.first.worked, contains('₱200.00 of payments'));
    expect(lines[1].result, '₱4,000.00');
    expect(lines[2].result, '₱2,500.00');
    expect(lines[3].worked, '₱4,000.00 − ₱2,500.00');
    expect(lines[3].result, '₱1,500.00');
    expect(lines.last.result, '₱500.00');
  });

  test('one payment says so; no schedule leaves only the balance', () {
    final one = payoffFormulas(
      a,
      outstanding: p(5000),
      scheduled: [p(5000)],
      left: [p(5000)],
      overdue: const [],
      onePayment: true,
    );
    expect(one[1].name, 'The payment');
    expect(one[1].formula, 'One payment of the whole debt');
    final none = payoffFormulas(
      a,
      outstanding: p(5000),
      scheduled: const [],
      left: const [],
      overdue: const [],
      onePayment: false,
    );
    expect(none, hasLength(1));
  });

  test('breakdowns, Paid over time and the shared debt cards', () {
    expect(breakdownsFormula(a, [p(300), p(200)]).result, '₱500.00');
    final paid = paidFormulas(
      a,
      month: p(2000),
      last: p(1500),
      paidDown: p(1800),
    );
    expect(paid.last.result, '₱1,800.00');
    final payoff = debtPayoffFormulas(a, [
      ('Phone', p(6000), p(4000), false),
    ]).single;
    expect(payoff.worked, '₱6,000.00 − ₱2,000.00');
    expect(payoff.result, '₱4,000.00 left');
    final owed = owedChartFormulas(
      a,
      now: p(15000),
      before: p(16500),
      beforeLabel: 'Oct',
      peak: p(20000),
      peakLabel: 'Jun',
    );
    expect(owed[1].result, '₱1,500.00 paid down');
    expect(owed.last.result, '₱20,000.00');
  });

  test('Due and overdue: total due only in the list', () {
    final lines = duesFormulas(
      a,
      label: 'Due this week',
      upcoming: [p(100), p(200)],
      overdue: [p(50)],
      expected: [p(999)],
      total: true,
    );
    expect(lines[0].result, '₱300.00');
    expect(lines[1].result, '₱50.00');
    expect(lines[2].worked, '₱50.00 + ₱300.00');
    expect(lines[2].result, '₱350.00');
    expect(lines.last.name, 'Expected');
  });
}
