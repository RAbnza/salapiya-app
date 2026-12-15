import '../design_system/kit/kit.dart' show FormulaLine, percentLabel;
import '../local/finance_domain.dart' show sumMinor;
import '../shared/formula_words.dart';
import 'overview_data.dart' show changeBasisPoints, shareBasisPoints;

export '../shared/formula_words.dart' show Money;

// "How it's worked out" for the Overview's tiles and cards, and the cards
// Debts, Money and Reports share with it (14.5). Every builder takes the
// values its card already shows; nothing is worked out a second way.

/// Due and overdue: what's due in the period, what's overdue, and what's
/// expected outside the total. [label] is the card's own ("Due this week").
List<FormulaLine> duesFormulas(
  Money a, {
  required String label,
  required List<BigInt> upcoming,
  List<BigInt> overdue = const [],
  List<BigInt> expected = const [],
  List<BigInt> paid = const [],
  bool total = false,
  bool past = false,
}) {
  final due = sumMinor(upcoming), late = sumMinor(overdue);
  return [
    if (!past)
      FormulaLine(
        name: label,
        formula: 'The sum of what’s left to pay on each due date in the period',
        worked: sumWords(a, upcoming),
        result: a(due),
        why: 'Every due date you track that isn’t logged as paid yet. Overdue ones are counted on their own, so nothing counts twice.',
      ),
    if (overdue.isNotEmpty)
      past
          ? FormulaLine(
              name: 'Missed',
              formula: 'The sum of what’s left on each date in the month',
              worked: sumWords(a, overdue),
              result: a(late),
              why: 'Payments due that month that aren’t logged as paid yet. They stay overdue until you log them.',
            )
          : FormulaLine(
              name: 'Overdue',
              formula: 'The sum of what’s left on each date already past',
              worked: sumWords(a, overdue),
              result: a(late),
              why: 'However old, a due date stays overdue until you log it as paid.',
            ),
    if (paid.isNotEmpty || past)
      FormulaLine(
        name: 'Paid',
        formula:
            'The sum of what you logged on each payment paid in the period',
        worked: sumWords(a, paid),
        result: a(sumMinor(paid)),
        why: 'Payments you logged as paid, on their due dates. One logged without a due date counts on the day you logged it.',
      ),
    if (total && overdue.isNotEmpty)
      FormulaLine(
        name: 'Total due',
        formula: 'Overdue + $label',
        worked: '${a(late)} + ${a(due)}',
        result: a(late + due),
        why: 'Everything still to pay, through the period’s end.',
      ),
    if (expected.isNotEmpty)
      FormulaLine(
        name: 'Expected',
        formula:
            'The sum of recurring dates not added yet, at their planned amount',
        worked: sumWords(a, expected),
        result: a(sumMinor(expected)),
        why: 'They aren’t records yet, so they stay outside the total. They show so a month ahead doesn’t look lighter than it will be.',
      ),
  ];
}

/// Debt payoff: for each debt with a schedule, what's left of it.
List<FormulaLine> debtPayoffFormulas(
  Money a,
  List<(String title, BigInt scheduled, BigInt left, bool once)> debts,
) => [
  for (final (title, scheduled, left, once) in debts)
    FormulaLine(
      name: title,
      formula: once
          ? 'The one payment, until it’s logged'
          : 'Scheduled − logged so far',
      worked: '${a(scheduled)} − ${a(scheduled - left)}',
      result: '${a(left)} left',
      why: 'The bar counts the schedule, one step per payment. The amount beside it is the debt’s balance, which a lender’s charge can raise even when every payment is logged.',
    ),
];

/// What you owe over time: today, the change since last month's end and the
/// highest point, from the same month ends the chart draws.
List<FormulaLine> owedChartFormulas(
  Money a, {
  required BigInt now,
  required BigInt before,
  required String beforeLabel,
  required BigInt peak,
  required String peakLabel,
  BigInt? openings,
}) {
  final opened = openings ?? BigInt.zero;
  final change = now - before - opened;
  return [
    FormulaLine(
      name: 'Today',
      formula: 'Every debt’s balance through today, added up',
      worked: 'each debt’s balance',
      result: a(now),
      why: 'Each point on the line is the same sum at a month’s end. Under the chart, By debt shows each debt’s part of it.',
    ),
    if (opened > BigInt.zero)
      FormulaLine(
        name: 'Not counted as added',
        formula:
            'What you already owed on each debt you added since the end of $beforeLabel',
        worked: a(opened),
        result: a(opened),
        why: 'A debt you add is one you already had when you started tracking it, not new borrowing. The line shows it where it was recorded; the change leaves it out.',
      ),
    FormulaLine(
      name: 'Since end of $beforeLabel',
      formula: opened > BigInt.zero
          ? 'Today − at the end of last month − not counted as added'
          : 'Today − at the end of last month',
      worked: opened > BigInt.zero
          ? '${a(now)} − ${a(before)} − ${a(opened)}'
          : '${a(now)} − ${a(before)}',
      result: change < BigInt.zero
          ? '${a(-change)} paid down'
          : change > BigInt.zero
          ? '${a(change)} added'
          : 'no change',
      why: 'Payments take a balance down; a new debt or a lender’s charge adds to it.',
    ),
    FormulaLine(
      name: 'Highest',
      formula: 'The highest point on the line',
      worked: peakLabel,
      result: a(peak),
      why: 'Picked from the same month ends the chart draws.',
    ),
  ];
}

/// Spending by category: each share of the categories shown, the rest as
/// Other. [shares] are the card's own (`categoryShares`).
List<FormulaLine> categoryFormulas(
  Money a,
  List<(String name, BigInt amount)> shares,
) {
  final total = sumMinor(shares.map((s) => s.$2));
  final first = shares.firstOrNull;
  final bp = first == null ? null : shareBasisPoints(first.$2, total);
  return [
    FormulaLine(
      name: 'All the categories shown',
      formula: 'The sum of each category’s spending',
      worked: sumWords(a, shares.map((s) => s.$2)),
      result: a(total),
      why: 'Each category’s expenses in the period, refunds taken off. A category whose refunds were larger than its spending is left out, so the shares never pass 100%.',
    ),
    if (first != null && bp != null)
      FormulaLine(
        name: '${first.$1}’s share',
        formula: 'Its spending ÷ all the categories shown',
        worked: '${a(first.$2)} ÷ ${a(total)}',
        result: percentLabel(bp),
        why: 'Every share works the same way.',
      ),
    if (shares.length > 1 && shares.last.$1 == 'Other')
      FormulaLine(
        name: 'Other',
        formula: 'Everything after the five largest, added up',
        worked: 'the smaller categories',
        result: a(shares.last.$2),
        why: 'So the chart keeps to six slices.',
      ),
  ];
}

/// Spending over a period, day by day: what's been spent, the highest day
/// or month, and the period before.
List<FormulaLine> spendingChartFormulas(
  Money a, {
  required List<BigInt> days,
  (String label, BigInt value)? peak,
  String peakName = 'Highest day',
  BigInt? before,
  String beforeName = 'Before',
}) => [
  FormulaLine(
    name: 'Spent in the period',
    formula: 'The sum of each day’s spending',
    worked: sumWords(a, days.where((d) => d != BigInt.zero)),
    result: a(sumMinor(days)),
    why: 'Each day’s expenses, refunds taken off, by the date of each record.',
  ),
  if (peak != null)
    FormulaLine(
      name: peakName,
      formula: 'The bar that’s highest',
      worked: peak.$1,
      result: a(peak.$2),
      why: 'Picked from the same bars the chart draws.',
    ),
  if (before != null)
    FormulaLine(
      name: beforeName,
      formula: 'The same sum over the period before',
      worked: 'each day before',
      result: a(before),
      why: 'The same days of the period before, so the two can be compared.',
    ),
];

/// A summary tile: its total (with its parts when they add up to it), then
/// its change line as the tile shows it: none without an earlier figure.
List<FormulaLine> tileFormulas(
  Money a, {
  required String name,
  required String formula,
  required String why,
  required BigInt total,
  List<BigInt>? parts,
  String words = 'the records this month',
  BigInt? now,
  BigInt? before,
  String? since,
}) => [
  FormulaLine(
    name: name,
    formula: formula,
    worked: parts != null && parts.isNotEmpty && sumMinor(parts) == total
        ? sumWords(a, parts)
        : words,
    result: a(total),
    why: why,
  ),
  if (before != null && before != BigInt.zero)
    changeFormula(
      a,
      name: since == null ? 'Against before' : 'Since $since',
      now: now ?? total,
      before: before,
      basisPoints: changeBasisPoints(now ?? total, before),
      why: 'The same figure then, so the two can be compared.',
    ),
];

/// A group plan in a row: what's spent of its target, as its row says.
/// The plan's own page explains every part.
FormulaLine planGlanceFormula(
  Money a, {
  required String name,
  required BigInt spent,
  required BigInt? target,
  required String percent,
}) => target == null || percent.isEmpty
    ? FormulaLine(
        name: name,
        formula: 'The sum of the expenses tagged to the plan',
        worked: 'no target yet',
        result: '${a(spent)} spent',
        why: 'Every expense marked "Part of a plan" counts here once, whoever paid it, refunds taken off.',
      )
    : FormulaLine(
        name: name,
        formula: 'Spent on the plan ÷ its target',
        worked: '${a(spent)} ÷ ${a(target)}',
        result: percent,
        why: 'Spent is every expense tagged to the plan, refunds taken off, whoever paid. The bar’s lighter part is what’s still planned. Each group’s money stays its own.',
      );

/// A group's standing, as its Home says it.
FormulaLine standingGlanceFormula(String group, String standing) => FormulaLine(
  name: group,
  formula: 'Owed to you − you owe, in this group',
  worked: 'every pair you’re in',
  result: standing,
  why: 'The group’s Home shows each pair, and its ⓘ how they add up. One group’s money is never added to another’s, or to yours.',
);
