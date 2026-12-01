import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/life/groceries_data.dart';
import 'package:salapiya/life/life_formulas.dart';
import 'package:salapiya/life/meals_math.dart';
import 'package:salapiya/prototype/fixtures.dart' show DemoMoney;

// "How it's worked out" for Life (14.5): each card's lines end on the
// figure the card shows, from the values it already holds.
String a(BigInt v) => DemoMoney.format(v);

void main() {
  test('a grocery list: about the exact sum, unpriced items left out', () {
    final items = [
      {'amount': '500', 'unit': 'g', 'price': '180'},
      {'amount': '2', 'unit': 'pc', 'price': '12.5', 'cart': 'true'},
      {'amount': '1', 'unit': 'kg', 'price': ''},
    ];
    final estimate = Estimate.of(items);
    final cart = Estimate.of([items[1]]);
    final lines = groceryFormulas(
      a,
      estimate: estimate,
      cart: cart,
      example: (
        'Pork',
        '500 g × ₱180.00 per kg',
        Estimate(lineEstimate(items[0])!).centavos,
      ),
    );
    expect(lines[0].worked, '2 items with a price, 1 with none left out');
    expect(lines[0].result, 'about ${a(estimate.centavos)}');
    expect(lines[0].result, 'about ₱115.00');
    expect(lines[1].result, 'about ₱25.00');
    expect(lines.last.result, 'about ₱90.00');
  });

  test('a day: entries added up, then left or over', () {
    final lines = dayFormulas(
      entries: [Exact.whole(320), Exact.whole(450)],
      total: Exact.whole(770),
      target: Exact.whole(2000),
    );
    expect(lines.first.worked, '320 + 450');
    expect(lines.first.result, '770 kcal');
    expect(lines.last.name, 'Left');
    expect(lines.last.result, '${kcalText(Exact.whole(1230))} left');
    final over = dayFormulas(
      entries: [Exact.whole(2100)],
      total: Exact.whole(2100),
      target: Exact.whole(2000),
    );
    expect(over.last.name, 'Over');
    expect(over.last.result, '100 over');
  });

  test('the week: the days that add up ÷ how many', () {
    final days = [
      FigureTotal(Exact.whole(1800)),
      FigureTotal(Exact.whole(2200)),
      null,
    ];
    final avg = averageOf(days);
    final lines = weekFormulas(
      counted: [Exact.whole(1800), Exact.whole(2200)],
      average: avg.average!,
      leftOut: avg.leftOut,
    );
    expect(
      lines.single.worked,
      '(${kcalText(Exact.whole(1800))} + ${kcalText(Exact.whole(2200))}) ÷ 2',
    );
    expect(lines.single.result, '${kcalText(avg.average!)} kcal');
  });

  test('a recipe and what to cook', () {
    final recipe = recipeFormulas(
      ingredients: 4,
      whole: '1,200 kcal',
      serving: '300 kcal',
      servings: 4,
    );
    expect(recipe.last.worked, '1,200 kcal ÷ 4');
    expect(recipe.last.result, '300 kcal');
    final cook = cookFormulas([('Adobo', 4, 3, 12, 10)]);
    expect(cook.single.worked, '4 × 3, 10 needed');
    expect(cook.single.result, '12 made');
  });
}
