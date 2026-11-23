import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/life/meals_math.dart';

Exact x(String s) => Exact.parse(s)!;

const chicken = {
  'name': 'Chicken thighs',
  'basis': '100g',
  'calories': '209',
  'protein': '26',
  'carbs': '0',
  'fat': '10.9',
};
const egg = {
  'name': 'Egg',
  'basis': 'piece',
  'calories': '72',
  'protein': '6.3',
  'carbs': '0.4',
  'fat': '4.8',
};
const milk = {
  'name': 'Milk',
  'basis': '100ml',
  'calories': '61',
  'protein': '3.2',
  'carbs': '4.8',
  'fat': '3.3',
};

({String name, String amount, String unit, Map<String, String>? food}) ing(
  String name,
  String amount,
  String unit,
  Map<String, String>? food,
) => (name: name, amount: amount, unit: unit, food: food);

Need need(String name, String? amount, String unit, {String dish = 'Adobo'}) =>
    Need(
      name: name,
      food: '',
      amount: amount == null ? null : x(amount),
      unit: unit,
      dish: dish,
    );

ListLine line(
  String name,
  String amount,
  String unit, {
  bool done = false,
  String price = '',
}) => ListLine(
  id: name,
  name: name,
  food: '',
  amount: amount,
  unit: unit,
  price: price,
  done: done,
);

bool samePrice(String a, String b) {
  String per(String u) => switch (u) {
    'g' || 'kg' => 'kg',
    'ml' || 'L' => 'L',
    _ => u,
  };
  return per(a) == per(b);
}

void main() {
  group('exact numbers', () {
    test('parse only the kind\'s formats', () {
      expect(Exact.qty('1.25'), x('1.25'));
      expect(Exact.qty('1.2345'), isNull);
      expect(Exact.qty('01'), isNull);
      expect(Exact.nutri('209.5'), x('209.5'));
      expect(Exact.nutri('209.55'), isNull);
      expect(Exact.nutri('1000000'), isNull);
    });

    test('a third stays a third until it is shown', () {
      final third = Exact.whole(100) / Exact.whole(3);
      expect(third * Exact.whole(3), Exact.whole(100));
      expect(kcalText(third), '33');
      expect(gramsText(third), '33.3');
      expect(gramsText(Exact.whole(200) / Exact.whole(3)), '66.7');
    });

    test('half up, only at display', () {
      expect(kcalText(x('2.5')), '3');
      expect(kcalText(x('2.49')), '2');
      expect(gramsText(x('0.05')), '0.1');
      expect(gramsText(x('38')), '38');
      expect(kcalText(x('1240')), '1,240');
      expect(kcalText(x('1234567.5')), '1,234,568');
    });

    test('big amounts stay exact', () {
      final big = Exact.qty('999999999.999')! * Exact.whole(1000);
      expect(big, x('999999999999'));
      expect(amountIn(big, 'g'), isNull, reason: 'over nine digits');
      expect(amountIn(big, 'kg'), '999999999.999');
    });
  });

  group('numbers per any amount', () {
    test('the old bases still read as before', () {
      expect(basisCount('100g', x('1'), 'kg'), Exact.whole(10));
      expect(basisCount('piece', x('3'), ''), Exact.whole(3));
      expect(basisWords('100g'), 'per 100 g');
      expect(basisWords('piece'), 'each');
    });

    test('a typed amount converts within its kind', () {
      // Per 30 g: a kilogram is 1000/30 of it, kept exact.
      expect(
        basisCount('30 g', x('1'), 'kg'),
        Exact.whole(1000) / Exact.whole(30),
      );
      expect(basisCount('250 ml', x('1'), 'L'), Exact.whole(4));
      expect(basisCount('2 pc', x('1'), 'dozen'), Exact.whole(6));
      expect(basisWords('30 g'), 'per 30 g');
      expect(basisText('30', 'g'), '30 g');
      expect(basisText('100', 'g'), '100g');
    });

    test('my own word only matches the same word', () {
      expect(basisCount('1 cup', x('2'), 'cup'), Exact.whole(2));
      expect(basisCount('1 cup', x('2'), 'Cup'), Exact.whole(2));
      expect(basisCount('1 cup', x('300'), 'g'), isNull);
      expect(basisCount('0 cup', x('1'), 'cup'), isNull);
      final n = partNutrition(
        'Rice',
        {'basis': '1 cup', 'calories': '205', 'protein': '4.3'},
        '1.5',
        'cup',
      );
      expect(n['calories'].value, x('307.5'));
    });

    test('a recipe with no ingredients adds up to nothing, not zero', () {
      final d = dishNutrition(const [], 4, name: 'Sample');
      expect(d.perServing['calories'].value, isNull);
      expect(d.perServing['calories'].gaps.single.$1, 'Sample');
    });
  });

  group('units', () {
    test('families convert; other words only match themselves', () {
      expect(unitsAdd('g', 'kg'), isTrue);
      expect(unitsAdd('ml', 'L'), isTrue);
      expect(unitsAdd('pc', 'dozen'), isTrue);
      expect(unitsAdd('', 'pc'), isTrue);
      expect(unitsAdd('g', 'ml'), isFalse);
      expect(unitsAdd('pack', 'pack'), isTrue);
      expect(unitsAdd('pack', 'cup'), isFalse);
      expect(amountIn(x('1500'), 'kg'), '1.5');
      expect(amountIn(x('0.5'), 'kg'), isNull, reason: 'four decimals');
      expect(amountIn(x('18'), 'dozen'), '1.5');
      expect(amountIn(x('13'), 'dozen'), isNull);
    });

    test('a food\'s basis converts only its own family', () {
      expect(basisCount('100g', x('1'), 'kg'), Exact.whole(10));
      expect(basisCount('100g', x('250'), 'g'), x('2.5'));
      expect(basisCount('100ml', x('1'), 'L'), Exact.whole(10));
      expect(basisCount('piece', x('1'), 'dozen'), Exact.whole(12));
      expect(basisCount('piece', x('3'), ''), Exact.whole(3));
      expect(basisCount('100g', x('2'), 'pc'), isNull);
      expect(basisCount('100ml', x('100'), 'g'), isNull);
      expect(basisCount('piece', x('1'), 'cup'), isNull);
    });
  });

  group('dishes', () {
    test('per serving from four ingredients, kg and pc included', () {
      final d = dishNutrition([
        ing('Chicken thighs', '1', 'kg', chicken),
        ing('Egg', '4', 'pc', egg),
        ing('Milk', '250', 'ml', milk),
        ing('Chicken thighs', '250', 'g', chicken),
      ], 4);
      // 2090 + 288 + 152.5 + 522.5 = 3053
      expect(d.whole['calories'].value, Exact.whole(3053));
      expect(kcalText(d.perServing['calories'].value!), '763');
      // 260 + 25.2 + 8 + 65 = 358.2 → 89.55 a serving
      expect(d.perServing['protein'].value, x('89.55'));
      expect(gramsText(d.perServing['protein'].value!), '89.6');
    });

    test('servings divide exactly', () {
      final d = dishNutrition([ing('Egg', '1', 'pc', egg)], 3);
      expect(d.perServing['calories'].value, Exact.whole(24));
      expect(d.perServing['protein'].value, x('6.3') / Exact.whole(3));
    });

    test('an ingredient with no numbers makes only its figures incomplete', () {
      final d = dishNutrition([
        ing('Chicken thighs', '1', 'kg', chicken),
        ing('Vinegar', '100', 'ml', null),
        ing('Garlic', '2', 'pc', {
          'name': 'Garlic',
          'basis': 'piece',
          'calories': '4.5',
          'protein': '',
          'carbs': '1',
          'fat': '0',
        }),
      ], 4);
      final kcal = d.perServing['calories'];
      expect(kcal.complete, isFalse);
      expect(kcal.value, isNull, reason: 'never a total that is too low');
      expect(
        incompleteWords('calories', kcal),
        'Incomplete: 1 ingredient has no calories',
      );
      final protein = d.perServing['protein'];
      expect(
        incompleteWords('protein', protein),
        'Incomplete: 2 ingredients have no protein',
      );
    });

    test('no amount, and a unit that does not convert, say why', () {
      final d = dishNutrition([
        ing('Chicken thighs', '', 'kg', chicken),
        ing('Egg', '100', 'g', egg),
      ], 1);
      expect(
        incompleteWords('calories', d.whole['calories']),
        'Incomplete: 2 ingredients can’t be added up',
      );
      expect(d.whole['calories'].gaps, [
        ('Chicken thighs', Gap.amount),
        ('Egg', Gap.unit),
      ]);
    });

    test('scaling by batches', () {
      final d = dishNutrition([
        ing('Chicken thighs', '0.75', 'kg', chicken),
      ], 4);
      expect(d.whole.times(Exact.whole(3))['calories'].value, x('4702.5'));
      expect(servingsWords(12, 10), '12 made · 10 needed · 2 to spare');
      expect(servingsWords(4, 5), '4 made · 5 needed · 1 short');
      expect(servingsWords(6, 6), '6 made · 6 needed');
    });
  });

  group('food log', () {
    test('an entry keeps one decimal, half up', () {
      final n = partNutrition('Chicken thighs', chicken, '155', 'g');
      // 209 × 1.55 = 323.95; 10.9 × 1.55 = 16.895
      expect(storedFigures(n), {
        'calories': '324',
        'protein': '40.3',
        'carbs': '0',
        'fat': '16.9',
      });
    });

    test('a day adds up only what it can', () {
      final day = Nutrition.sum([
        entryNutrition('Turon', {'calories': '240.5', 'protein': ''}),
        entryNutrition('Adobo', {'calories': '520', 'protein': '38'}),
      ]);
      expect(day['calories'].value, x('760.5'));
      expect(day['protein'].value, isNull);
      expect(
        incompleteWords('protein', day['protein'], part: 'entry'),
        'Incomplete: 1 entry has no protein',
      );
    });

    test('the average leaves out incomplete days and empty ones', () {
      final a = averageOf([
        FigureTotal(Exact.whole(1240)),
        FigureTotal(Exact.whole(1810)),
        FigureTotal(Exact.zero, const [('Turon', Gap.numbers)]),
        null,
        FigureTotal(Exact.whole(1700)),
      ]);
      expect(a.counted, 3);
      expect(a.leftOut, 1);
      expect(kcalText(a.average!), '1,583');
      expect(a.average, Exact.whole(4750) / Exact.whole(3));
    });

    test('target words', () {
      expect(targetWords(x('1240'), x('1800')), (
        used: '1,240 of 1,800 kcal',
        left: '560 left',
      ));
      expect(targetWords(x('1920'), x('1800')).left, '120 over');
      expect(monthOf('2026-11-23'), '2026-11-01');
    });
  });

  group('adding to a grocery list', () {
    test('g merges with kg into an item still to get', () {
      final r = mergeReview(
        [need('Chicken thighs', '1', 'kg')],
        [line('Chicken thighs', '500', 'g', price: '220')],
        priced: samePrice,
      );
      expect(r.single.kind, MergeKind.merged);
      expect(r.single.amount, '1.5');
      expect(r.single.unit, 'kg');
      expect(r.single.added, '1 kg');
    });

    test('the same unit stays as it is', () {
      final r = mergeReview(
        [need('Garlic', '6', 'pc')],
        [line('Garlic', '2', 'pc')],
        priced: samePrice,
      );
      expect((r.single.amount, r.single.unit), ('8', 'pc'));
    });

    test('a priced item keeps a unit priced the same way', () {
      final r = mergeReview(
        [need('Eggs', '1', 'dozen')],
        [line('Eggs', '6', 'pc', price: '8')],
        priced: samePrice,
      );
      expect((r.single.amount, r.single.unit), ('18', 'pc'));
    });

    test('plan lines add up before they merge, scaled by batches', () {
      final r = mergeReview(
        [
          need('Chicken thighs', '1.5', 'kg'),
          need('chicken thighs', '500', 'g', dish: 'Tinola'),
          need('Soy sauce', '360', 'ml'),
        ],
        const [],
        priced: samePrice,
      );
      expect(r.map((l) => (l.kind, l.name, l.amount, l.unit)), [
        (MergeKind.added, 'Chicken thighs', '2', 'kg'),
        (MergeKind.added, 'Soy sauce', '360', 'ml'),
      ]);
      expect(r.first.dishes, 'Adobo, Tinola');
    });

    test('units that do not add up stay separate', () {
      final r = mergeReview(
        [
          need('Chicken thighs', '3', 'kg'),
          need('Chicken thighs', '2', 'pc', dish: 'Tinola'),
        ],
        const [],
        priced: samePrice,
      );
      expect(r.map((l) => l.kind), [MergeKind.added, MergeKind.separate]);
      expect(r.last.dishes, 'Tinola');
    });

    test('a food on the list in another unit keeps the new line separate', () {
      final r = mergeReview(
        [need('Chicken thighs', '1', 'kg')],
        [line('Chicken thighs', '2', 'pc')],
        priced: samePrice,
      );
      expect(r.single.kind, MergeKind.separate);
    });

    test('an item in the cart is never merged into', () {
      final r = mergeReview(
        [need('Rice', '1', 'kg')],
        [line('Rice', '5', 'kg', done: true)],
        priced: samePrice,
      );
      expect(r.single.kind, MergeKind.added);
      expect(r.single.note, 'Rice is in the cart already');
    });

    test('no amount joins its name and adds nothing', () {
      final r = mergeReview(
        [need('Salt', null, ''), need('Salt', '10', 'g', dish: 'Tinola')],
        const [],
        priced: samePrice,
      );
      expect((r.single.amount, r.single.unit), ('10', 'g'));
      expect(r.single.needs.length, 2);
    });
  });
}
