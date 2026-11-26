import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/app/overview_data.dart' show categoryShares;
import 'package:salapiya/app/overview_formulas.dart';
import 'package:salapiya/prototype/fixtures.dart' show DemoMoney;

// "How it's worked out" for the Overview (14.5): each card's lines end on
// the figure the card shows. Due and overdue, Debt payoff and What you owe
// over time are in debt_formulas_test, with the Debts cards that share them.
String a(BigInt v) => DemoMoney.format(v);
BigInt p(int pesos) => BigInt.from(pesos * 100);

void main() {
  test('a tile: its parts when they add up, else words; then its change', () {
    final lines = tileFormulas(
      a,
      name: 'Spent this month',
      formula: 'The sum of each category’s spending, refunds taken off',
      why: '',
      total: p(900),
      parts: [p(500), p(400)],
      before: p(1000),
      since: '1–26 Oct',
    );
    expect(lines.first.worked, '₱500.00 + ₱400.00');
    expect(lines.first.result, '₱900.00');
    expect(lines.last.name, 'Since 1–26 Oct');
    expect(lines.last.result, 'down 10.0%');
    final words = tileFormulas(
      a,
      name: 'What you owe',
      formula: '',
      why: '',
      total: p(900),
      parts: [p(500)],
      words: 'each debt’s balance',
      before: BigInt.zero,
    );
    expect(words.first.worked, 'each debt’s balance');
    // No earlier figure, no change line, as the tile.
    expect(words, hasLength(1));
  });

  test('Spending by category: the shares shown, the first’s part, Other', () {
    final shares = categoryShares([
      ('Food', p(600)),
      ('Transport', p(200)),
      ('Bills', p(100)),
      ('Fun', p(50)),
      ('Gifts', p(30)),
      ('Health', p(10)),
      ('Books', p(10)),
      ('Refunded', -p(5)),
    ]);
    final lines = categoryFormulas(a, shares);
    expect(lines.first.result, '₱1,000.00');
    expect(lines[1].worked, '₱600.00 ÷ ₱1,000.00');
    expect(lines[1].result, '60.0%');
    expect(lines.last.name, 'Other');
    expect(lines.last.result, '₱20.00');
  });

  test('spending day by day, its highest day and the period before', () {
    final lines = spendingChartFormulas(
      a,
      days: [p(100), BigInt.zero, p(250)],
      peak: ('Tue, 3 Nov', p(250)),
      before: p(300),
      beforeName: 'Last month by now',
    );
    expect(lines.first.worked, '₱100.00 + ₱250.00');
    expect(lines.first.result, '₱350.00');
    expect(lines[1].result, '₱250.00');
    expect(lines.last.name, 'Last month by now');
  });

  test('a plan in a row and a group’s standing', () {
    final plan = planGlanceFormula(
      a,
      name: 'Trip',
      spent: p(3000),
      target: p(10000),
      percent: '30%',
    );
    expect(plan.worked, '₱3,000.00 ÷ ₱10,000.00');
    expect(plan.result, '30%');
    final open = planGlanceFormula(
      a,
      name: 'Party',
      spent: p(500),
      target: null,
      percent: '',
    );
    expect(open.result, '₱500.00 spent');
    expect(
      standingGlanceFormula('Flat', 'Owed to you ₱300.00').result,
      'Owed to you ₱300.00',
    );
  });
}
