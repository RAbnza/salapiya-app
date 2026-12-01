import '../design_system/kit/kit.dart' show FormulaLine;
import '../shared/formula_words.dart';
import 'groceries_data.dart' show Estimate;
import 'meals_math.dart' show Exact, kcalText;

export '../shared/formula_words.dart' show Money;

// "How it's worked out" for Life (14.5): Groceries' estimates and Meals'
// calories. Every builder takes the values its card already shows (the
// list's Estimate, each entry's figures, the week's day totals); nothing is
// worked out a second way. Estimates are plans, never money records.

/// "320 + 450 + 180": a sum of calories, the first [most] of them.
String _kcalParts(List<Exact> parts, {int most = 6}) {
  if (parts.isEmpty) return '0';
  final shown = [for (final p in parts.take(most)) kcalText(p)].join(' + ');
  return parts.length > most ? '$shown + … (${parts.length} in all)' : shown;
}

/// A grocery list's Estimate and In the cart, with one item as an example.
List<FormulaLine> groceryFormulas(
  Money a, {
  required Estimate estimate,
  required Estimate cart,
  (String name, String worked, BigInt centavos)? example,
}) => [
  FormulaLine(
    name: 'Estimate',
    formula: 'The sum of amount × price for each item with a price',
    worked:
        '${estimate.lines} ${estimate.lines == 1 ? 'item' : 'items'} with a price'
        '${estimate.unpriced > 0 ? ', ${estimate.unpriced} with none left out' : ''}',
    result: 'about ${a(estimate.centavos)}',
    why: 'Grams and millilitres are priced per kg and per L. Each item is worked out exactly; only the total is rounded to the centavo, to show. An item with no price isn’t guessed.',
  ),
  FormulaLine(
    name: 'In the cart',
    formula: 'The same, for the items in the cart',
    worked: '${cart.lines} ${cart.lines == 1 ? 'item' : 'items'} with a price',
    result: 'about ${a(cart.centavos)}',
    why: 'Ticking an item puts it in the cart. It’s still an estimate until you log what you paid.',
  ),
  if (example case (final name, final worked, final centavos)?)
    FormulaLine(
      name: name,
      formula: 'Amount × price',
      worked: worked,
      result: 'about ${a(centavos)}',
      why: 'Every item with a price works the same way.',
    ),
];

/// A day's calories: each entry added up, against the day's target.
List<FormulaLine> dayFormulas({
  required List<Exact> entries,
  required Exact total,
  Exact? target,
}) => [
  FormulaLine(
    name: 'Calories',
    formula: 'The sum of each entry’s calories',
    worked: _kcalParts(entries),
    result: '${kcalText(total)} kcal',
    why: 'Each entry’s calories come from its recipe or ingredient and how much you had. They’re worked out exactly and rounded to the calorie only to show, so the parts can be a calorie off.',
  ),
  if (target != null)
    FormulaLine(
      name: (target - total).isNegative ? 'Over' : 'Left',
      formula: (target - total).isNegative
          ? 'Eaten − daily target'
          : 'Daily target − eaten',
      worked: (target - total).isNegative
          ? '${kcalText(total)} − ${kcalText(target)}'
          : '${kcalText(target)} − ${kcalText(total)}',
      result: (target - total).isNegative
          ? '${kcalText(total - target)} over'
          : '${kcalText(target - total)} left',
      why: 'The target is the one in force that day: its month’s, else the latest month before it with one.',
    ),
];

/// A week's average: the days that add up, divided by how many.
List<FormulaLine> weekFormulas({
  required List<Exact> counted,
  required Exact average,
  required int leftOut,
}) => [
  FormulaLine(
    name: 'A day on average',
    formula: 'The days that add up ÷ how many',
    worked: '(${_kcalParts(counted)}) ÷ ${counted.length}',
    result: '${kcalText(average)} kcal',
    why: leftOut > 0
        ? 'A day with an entry that has no calories can’t be added up, so it’s left out ($leftOut this week). Days with nothing logged aren’t counted.'
        : 'Days with nothing logged aren’t counted, so a day you skipped doesn’t pull the average down.',
  ),
];

/// A recipe: the whole recipe from its ingredients, then a serving.
List<FormulaLine> recipeFormulas({
  required int ingredients,
  required String whole,
  required String serving,
  required int servings,
}) => [
  FormulaLine(
    name: 'Whole recipe',
    formula: 'The sum of each ingredient’s calories',
    worked: '$ingredients ${ingredients == 1 ? 'ingredient' : 'ingredients'}',
    result: whole,
    why: 'Each ingredient’s calories are how much the recipe uses × its numbers, from Your ingredients.',
  ),
  FormulaLine(
    name: 'A serving',
    formula: 'Whole recipe ÷ servings',
    worked: '$whole ÷ $servings',
    result: serving,
    why: 'Worked out exactly, then rounded to show.',
  ),
];

/// What to cook: each recipe's servings made against the meals it fills.
List<FormulaLine> cookFormulas(
  List<(String name, int servings, int batches, int made, int needed)> dishes,
) => [
  for (final (name, servings, batches, made, needed) in dishes.take(6))
    FormulaLine(
      name: name,
      formula: 'Servings × batches, against one serving per meal',
      worked: '$servings × $batches, $needed needed',
      result: '$made made',
      why: 'Each meal the recipe is planned for needs one serving. Change the batches to make more or fewer.',
    ),
];

/// Several lists, each with its estimate.
List<FormulaLine> listsFormulas(
  Money a,
  List<(String name, Estimate estimate)> lists,
) => [
  for (final (name, e) in lists)
    FormulaLine(
      name: name,
      formula: 'The sum of amount × price for each item with a price',
      worked:
          '${e.lines} ${e.lines == 1 ? 'item' : 'items'} with a price'
          '${e.unpriced > 0 ? ', ${e.unpriced} with none left out' : ''}',
      result: 'about ${a(e.centavos)}',
      why: 'Each item is worked out exactly; only the total is rounded to the centavo, to show. An item with no price isn’t guessed.',
    ),
];
