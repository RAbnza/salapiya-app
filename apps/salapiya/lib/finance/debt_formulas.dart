import '../app/overview_data.dart' show changeBasisPoints;
import '../design_system/kit/kit.dart' show FormulaLine;
import '../local/finance_domain.dart' show sumMinor;
import '../shared/formula_words.dart';

export '../shared/formula_words.dart' show Money;

// "How it's worked out" for Debts (14.5): each card's figures as a formula
// in words, the same with the card's numbers, the result and why. Every
// builder takes the values its card already shows (DebtsSummary,
// DebtProgress, the month lists); nothing is worked out a second way.
// Salapiya keeps the record of a debt; it never lends or pays.

/// What you owe: each debt's balance through today, and the change since
/// last month's end as the tile's line shows it.
List<FormulaLine> owedFormulas(
  Money a, {
  required List<BigInt> debts,
  required BigInt total,
  List<BigInt> credit = const [],
  BigInt? now,
  BigInt? before,
  String? since,
  BigInt? openings,
}) => [
  FormulaLine(
    name: 'What you owe',
    formula: credit.isEmpty
        ? 'The sum of each debt’s balance through today; cards are separate'
        : 'Each debt’s balance, plus what you owe on each card and pay-later account',
    worked: sumWords(a, [...debts, ...credit]),
    result: a(total),
    why: credit.isEmpty
        ? 'A debt’s balance is what you borrowed and any charges you logged, less what your payments took off it, through today. Credit debt is on Credit & Installments, not here.'
        : 'A debt’s balance is what you borrowed and any charges you logged, less your payments. A card’s or pay-later account’s is its purchases, interest and fees less its payments, as Credit & Installments shows it; it counts once.',
  ),
  if (openings != null && openings > BigInt.zero && before != null)
    FormulaLine(
      name: 'Not counted as added',
      formula: 'What you already owed on each debt you added since then',
      worked: a(openings),
      result: a(openings),
      why: 'A debt you add is one you already had when you started tracking it, not new borrowing, so the change below counts it as owed at the month’s end too.',
    ),
  if (now != null &&
      before != null &&
      before + (openings ?? BigInt.zero) != BigInt.zero)
    changeFormula(
      a,
      name: since == null ? 'Since last month' : 'Since $since',
      now: now,
      before: before + (openings ?? BigInt.zero),
      basisPoints: changeBasisPoints(now, before + (openings ?? BigInt.zero)),
      why: openings != null && openings > BigInt.zero
          ? 'Every debt’s balance at the month’s end, from what you logged through then, plus what you already owed on the debts you added since.'
          : 'Every debt’s balance at the month’s end, from what you logged through then.',
    ),
];

/// One of Summary's due tiles: what's left on each scheduled payment it
/// counts.
FormulaLine duesTileFormula(
  Money a, {
  required String name,
  required String which,
  required List<BigInt> left,
  required String why,
}) => FormulaLine(
  name: name,
  formula: 'The sum of what’s left on $which',
  worked: sumWords(a, left),
  result: a(sumMinor(left)),
  why: why,
);

/// Summary's three due tiles: Overdue, Next payment and Due this month.
List<FormulaLine> overdueFormulas(Money a, List<BigInt> left) => [
  duesTileFormula(
    a,
    name: 'Overdue',
    which: 'each scheduled payment already past its date',
    left: left,
    why: 'A payment you logged comes off the earliest due date first. What it didn’t cover stays overdue until you log the rest.',
  ),
];

List<FormulaLine> nextFormulas(Money a, List<BigInt> left, String date) => [
  duesTileFormula(
    a,
    name: 'Next payment',
    which: 'each payment due on $date',
    left: left,
    why: 'The earliest date from today with something still to pay. Overdue payments are never "next"; they have their own tile.',
  ),
];

List<FormulaLine> thisMonthFormulas(Money a, List<BigInt> left) => [
  duesTileFormula(
    a,
    name: 'Due this month',
    which: 'each payment due from today to the month’s end',
    left: left,
    why: 'Overdue payments aren’t counted again here.',
  ),
];

/// A chart of months: their total and the largest. [what] says what each
/// month adds up ("what's due", "the payments you logged").
List<FormulaLine> monthBarsFormulas(
  Money a, {
  required List<(String month, BigInt value)> months,
  required String what,
  required String totalName,
  required String Function(String) monthName,
}) {
  final values = [for (final m in months) m.$2];
  final busiest = months.isEmpty
      ? null
      : months.reduce((x, y) => y.$2 > x.$2 ? y : x);
  return [
    FormulaLine(
      name: totalName,
      formula: 'The sum of $what in each month',
      worked: sumWords(a, values),
      result: a(sumMinor(values)),
      why: 'Each month counts its own dates, so nothing counts twice.',
    ),
    if (busiest != null)
      FormulaLine(
        name: 'Busiest month',
        formula: 'The month with the most',
        worked: monthName(busiest.$1),
        result: a(busiest.$2),
        why: 'Picked from the same months the chart draws.',
      ),
  ];
}

/// Paid over time: this month and last from the chart, and what payments
/// took off what you owe.
List<FormulaLine> paidFormulas(
  Money a, {
  required BigInt month,
  required BigInt last,
  required BigInt paidDown,
}) => [
  FormulaLine(
    name: 'This month',
    formula: 'The sum of the payments and payoffs you logged this month',
    worked: 'payments dated this month',
    result: a(month),
    why: 'Every payment you logged on a debt, whatever it covered.',
  ),
  FormulaLine(
    name: 'Last month',
    formula: 'The same, for last month',
    worked: 'payments dated last month',
    result: a(last),
    why: 'Each payment counts in the month of its own date.',
  ),
  FormulaLine(
    name: 'Paid down this month',
    formula: 'What this month’s payments took off what you owe',
    worked: 'payments, breakdowns and payoffs this month',
    result: a(paidDown),
    why: 'A payment can cover interest or fees as well as the debt itself. Only the part that lowered a balance counts here.',
  ),
];

/// A debt's Payoff: what's scheduled, what's logged, what's left and what's
/// overdue, from its own schedule.
List<FormulaLine> payoffFormulas(
  Money a, {
  required BigInt outstanding,
  required List<BigInt> scheduled,
  required List<BigInt> left,
  required List<BigInt> overdue,
  required bool onePayment,
  BigInt? clearing,
}) {
  final total = sumMinor(scheduled), still = sumMinor(left);
  return [
    FormulaLine(
      name: 'What you owe',
      formula: 'This debt’s balance through today',
      worked: clearing != null && clearing > BigInt.zero
          ? 'its balance, ${a(clearing)} of payments not broken down yet'
          : 'its balance',
      result: a(outstanding),
      why: 'What you borrowed and any charges you logged, less what your payments took off it. It isn’t the schedule: a lender’s charge raises it even when every payment is logged.',
    ),
    if (scheduled.isNotEmpty) ...[
      FormulaLine(
        name: onePayment ? 'The payment' : 'Scheduled',
        formula: onePayment
            ? 'One payment of the whole debt'
            : 'The sum of every scheduled payment',
        worked: sumWords(a, scheduled),
        result: a(total),
        why: onePayment
            ? 'Paid back in one go, so the only payment is the whole debt.'
            : 'The amounts on the schedule you set, which add up to what it covers.',
      ),
      FormulaLine(
        name: 'Left on the schedule',
        formula: 'The sum of what’s left on each payment not fully logged',
        worked: sumWords(a, left),
        result: a(still),
        why: 'A payment you log comes off the earliest one first.',
      ),
      FormulaLine(
        name: 'Logged so far',
        formula: 'Scheduled − Left on the schedule',
        worked: '${a(total)} − ${a(still)}',
        result: a(total - still),
        why: 'How far the bar has come.',
      ),
      if (overdue.isNotEmpty)
        FormulaLine(
          name: 'Overdue',
          formula: 'The sum of what’s left on payments already past their date',
          worked: sumWords(a, overdue),
          result: a(sumMinor(overdue)),
          why: 'They stay overdue until you log what’s left.',
        ),
    ],
  ];
}

/// Payments still without a breakdown.
FormulaLine breakdownsFormula(Money a, List<BigInt> left) => FormulaLine(
  name: 'Without a breakdown',
  formula: 'The sum of what each payment hasn’t had broken down yet',
  worked: sumWords(a, left),
  result: a(sumMinor(left)),
  why: 'Until you say what a payment covered, Salapiya can’t tell how much lowered the debt and how much was interest or fees.',
);
