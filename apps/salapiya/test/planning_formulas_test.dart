import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/finance/planning_cards.dart' show BudgetsCard;
import 'package:salapiya/finance/planning_data.dart' show lowestDay;
import 'package:salapiya/finance/planning_formulas.dart';
import 'package:salapiya/local/finance_domain.dart';
import 'package:salapiya/prototype/fixtures.dart' show DemoMoney;

// "How it's worked out" for Planning (14.5): each card's lines end on the
// figure the card shows, from the values it already holds.
String a(BigInt v) => DemoMoney.format(v);
BigInt p(int pesos) => BigInt.from(pesos * 100);

void main() {
  test('a budget: spent ÷ limit, or what it’s over by', () {
    final lines = budgetsFormulas(
      a,
      budgets: [
        ('Food', p(2500), p(5000), 5000, BigInt.zero),
        ('Fun', p(1200), p(1000), 12000, p(200)),
        ('Gifts', p(300), BigInt.zero, null, BigInt.zero),
      ],
      percent: BudgetsCard.percent,
      gauge: (spent: p(3700), limit: p(6000), basisPoints: 6166),
    );
    expect(lines[0].worked, '₱2,500.00 ÷ ₱5,000.00');
    expect(lines[0].result, '50.00% used');
    expect(lines[1].result, '₱200.00 over');
    expect(lines[2].result, '₱300.00');
    expect(lines.last.worked, '₱3,700.00 ÷ ₱6,000.00');
    expect(lines.last.result, '61.66%');
  });

  test('the Budgets tile, Set aside and a goal', () {
    expect(withinFormula(limited: 4, over: 1).result, '3 of 4');
    expect(asideFormula(a, p(9000), 2).result, '₱9,000.00');
    final goal = goalFormula(
      a,
      title: 'Laptop',
      reserved: p(15000),
      target: p(60000),
      basisPoints: 2500,
      excess: BigInt.zero,
    );
    expect(goal.worked, '₱15,000.00 ÷ ₱60,000.00');
    expect(goal.result, '25.0%');
  });

  FinanceForecast forecast({List<ForecastContribution> extra = const []}) =>
      FinanceForecast(
        p(10000),
        p(10000),
        {
          '2026-11-27': p(10000),
          '2026-11-28': p(4000),
          '2026-11-29': p(19000),
        },
        [
          ForecastContribution('rent', 'Rent', '2026-11-28', -p(6000), 'Bill'),
          ForecastContribution('pay', 'Pay', '2026-11-29', p(15000), 'Income'),
          ...extra,
        ],
        const ['note'],
        p(2000),
      );

  test('the forecast ends on its last day and names its lowest', () {
    final f = forecast();
    final lines = forecastFormulas(
      a,
      forecast: f,
      day: (d) => d,
      reserved: true,
    );
    expect(lines[0].result, '₱10,000.00');
    expect(lines[1].worked, '₱10,000.00 + ₱15,000.00 − ₱6,000.00');
    expect(lines[1].result, a(f.daily.values.last));
    expect(lines[2].worked, lowestDay(f)!.$1);
    expect(lines[2].result, '₱4,000.00');
    expect(lines.last.result, '₱2,000.00');
  });

  test('a what-if is its own line; a sum that differs keeps to words', () {
    final f = forecast(
      extra: [
        ForecastContribution(
          'w',
          'Bonus',
          '2026-11-29',
          p(1000),
          'Hypothetical; not actual money',
        ),
      ],
    );
    final lines = forecastFormulas(a, forecast: f, day: (d) => d);
    // The daily figures above leave the bonus out, so in − out doesn't
    // reach the last day: the line says how it's done instead.
    expect(lines[1].worked, 'each day’s expected items in turn');
    expect(lines[1].result, '₱19,000.00');
    expect(lines.last.name, 'What-ifs');
    expect(lines.last.result, '+₱1,000.00');
  });
}
