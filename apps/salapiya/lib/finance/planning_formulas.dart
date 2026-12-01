import '../design_system/kit/kit.dart' show FormulaLine, percentLabel;
import '../local/finance_domain.dart' show FinanceForecast, sumMinor;
import '../shared/formula_words.dart';
import 'planning_data.dart' show lowestDay;

export '../shared/formula_words.dart' show Money;

// "How it's worked out" for Planning (14.5): budgets, goals and the cash
// forecast. Every builder takes the values its card already shows (each
// budget's spent and limit, each goal's set-aside, the forecast's own
// result); nothing is worked out a second way.

/// One budget's row: spent against its limit.
FormulaLine budgetFormula(
  Money a, {
  required String title,
  required BigInt spent,
  required BigInt limit,
  required int? basisPoints,
  required BigInt over,
  required String Function(int) percent,
}) => basisPoints == null
    ? FormulaLine(
        name: title,
        formula: 'What you spent in its period',
        worked: 'a zero-limit budget',
        result: a(spent),
        why: 'A zero-limit budget has nothing to measure against, so it shows what you spent.',
      )
    : over > BigInt.zero
    ? FormulaLine(
        name: title,
        formula: 'Spent − limit',
        worked: '${a(spent)} − ${a(limit)}',
        result: '${a(over)} over',
        why: 'What you spent in its categories during its period, refunds taken off, against what you meant to spend.',
      )
    : FormulaLine(
        name: title,
        formula: 'Spent ÷ limit',
        worked: '${a(spent)} ÷ ${a(limit)}',
        result: '${percent(basisPoints)} used',
        why: 'What you spent in its categories during its period, refunds taken off, against what you meant to spend.',
      );

/// Budgets: each row, then the gauge across the ones with a limit.
List<FormulaLine> budgetsFormulas(
  Money a, {
  required List<
    (String title, BigInt spent, BigInt limit, int? basisPoints, BigInt over)
  >
  budgets,
  required String Function(int) percent,
  ({BigInt spent, BigInt limit, int basisPoints})? gauge,
}) => [
  for (final (title, spent, limit, bp, over) in budgets.take(6))
    budgetFormula(
      a,
      title: title,
      spent: spent,
      limit: limit,
      basisPoints: bp,
      over: over,
      percent: percent,
    ),
  if (gauge != null)
    FormulaLine(
      name: 'All budgets with a limit',
      formula: 'Their spending ÷ their limits, each added up first',
      worked: '${a(gauge.spent)} ÷ ${a(gauge.limit)}',
      result: percent(gauge.basisPoints),
      why: 'One share of everything you meant to spend, never an average of the budgets’ own. It shows only when every budget covers the same period.',
    ),
];

/// Planning's Budgets tile: how many are within their limit.
FormulaLine withinFormula({required int limited, required int over}) =>
    FormulaLine(
      name: 'Within limit',
      formula: 'Budgets with a limit − budgets over it',
      worked: '$limited − $over',
      result: '${limited - over} of $limited',
      why:
          'A zero-limit budget has no limit to be within, so it isn’t counted.',
    );

/// Set aside: what's reserved for goals, all together.
FormulaLine asideFormula(Money a, BigInt total, int goals) => FormulaLine(
  name: 'Set aside',
  formula: 'Everything set aside for your goals, less what you moved back',
  worked: '$goals ${goals == 1 ? 'goal' : 'goals'} on the go',
  result: a(total),
  why: 'Setting money aside doesn’t move it. It’s still part of your balance, marked for a goal.',
);

/// A goal's row: set aside against its target.
FormulaLine goalFormula(
  Money a, {
  required String title,
  required BigInt reserved,
  required BigInt target,
  required int? basisPoints,
  required BigInt excess,
}) => FormulaLine(
  name: title,
  formula: excess > BigInt.zero ? 'Set aside − target' : 'Set aside ÷ target',
  worked: excess > BigInt.zero
      ? '${a(reserved)} − ${a(target)}'
      : '${a(reserved)} ÷ ${a(target)}',
  result: excess > BigInt.zero
      ? '${a(excess)} above the target'
      : basisPoints == null
      ? a(reserved)
      : percentLabel(basisPoints),
  why: 'Whether your accounts still hold it is the pill beside it: goals that share an account that’s short share the shortfall.',
);

/// The cash forecast: today, the last day, the lowest day, set aside and
/// what-ifs, from the forecast's own result.
List<FormulaLine> forecastFormulas(
  Money a, {
  required FinanceForecast forecast,
  required String Function(String) day,
  bool reserved = false,
}) {
  final f = forecast;
  final days = f.daily.entries.toList();
  if (days.isEmpty) return const [];
  final last = days.last;
  // The same day the card names.
  final low = lowestDay(f)!;
  final counted = [
    for (final c in f.contributions)
      if (c.date.compareTo(last.key) <= 0) c.amount,
  ];
  final into = sumMinor(counted.where((v) => v > BigInt.zero));
  final out = -sumMinor(counted.where((v) => v < BigInt.zero));
  // The forecast adds each day's items to the day before; when that's the
  // same as today + in − out, the numbers say so.
  final adds = f.opening + into - out == last.value;
  final whatIfs = [
    for (final c in f.contributions)
      if (c.basis.startsWith('Hypothetical')) c.amount,
  ];
  return [
    FormulaLine(
      name: 'Today',
      formula: 'Your cash and bank balances today',
      worked: 'every account',
      result: a(f.opening),
      why: 'The forecast starts from what your wallets and accounts hold. Card balances aren’t cash.',
    ),
    FormulaLine(
      name: 'Last day',
      formula:
          'Today + what’s expected to come in − what’s expected to go out, through ${day(last.key)}',
      worked: adds
          ? '${a(f.opening)} + ${a(into)} − ${a(out)}'
          : 'each day’s expected items in turn',
      result: a(last.value),
      why: 'What’s expected is your recurring income and bills, the card statements and installments you count, and any what-ifs. It’s an estimate, not money you have.',
    ),
    FormulaLine(
      name: 'Lowest day',
      formula: 'The lowest closing balance of any day in the forecast',
      worked: day(low.$1),
      result: a(low.$2),
      why: 'Each day closes on the day before plus that day’s expected items. The lowest is the one to watch.',
    ),
    if (whatIfs.isNotEmpty)
      FormulaLine(
        name: 'What-ifs',
        formula: 'The sum of the what-ifs you added',
        worked: sumWords(a, whatIfs),
        result: signedWords(a, sumMinor(whatIfs)),
        why: 'They’re counted like expected items, so you can see what they’d do. Nothing is recorded.',
      ),
    if (reserved && f.reserved > BigInt.zero)
      FormulaLine(
        name: 'Set aside for goals',
        formula: 'Everything set aside for your goals',
        worked: 'included in Today',
        result: a(f.reserved),
        why: 'Setting money aside doesn’t move it, so it’s still in your balance and in the forecast.',
      ),
  ];
}
