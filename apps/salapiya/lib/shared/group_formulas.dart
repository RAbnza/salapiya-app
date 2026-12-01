import '../design_system/kit/kit.dart' show FormulaLine;
import '../local/finance_domain.dart' show sumMinor;
import 'formula_words.dart';

export 'formula_words.dart' show Money;

// "How it's worked out" for Groups' cards (review 5 of Simpler groups):
// each card's figures as a formula in words, the same with the real
// numbers, the result and why. Every builder takes the values its card
// already shows; nothing is worked out a second way.

/// Where you stand on Home.
List<FormulaLine> standingFormulas(
  Money a, {
  required List<(String name, BigInt signed)> pairs,
  required BigInt owe,
  required BigInt owed,
  required BigInt part,
  required BigInt spending,
  required BigInt paid,
  required BigInt month,
}) {
  final net = owed - owe;
  return [
    FormulaLine(
      name: 'Overall',
      formula: 'Owed to you − You owe',
      worked: '${a(owed)} − ${a(owe)}',
      result: net >= BigInt.zero
          ? '${a(net)} owed to you'
          : 'you owe ${a(-net)}',
      why: 'Everything others owe you, less everything you owe them. It’s the same as adding up every pair you’re in.',
    ),
    FormulaLine(
      name: 'You owe',
      formula: 'The sum of what you owe each person',
      worked: sumWords(a, [
        for (final (_, s) in pairs)
          if (s < BigInt.zero) -s,
      ]),
      result: a(owe),
      why: 'For each person, the expenses that left you owing them, less what you’ve paid them. Only the pairs where you’re the one owing.',
    ),
    FormulaLine(
      name: 'Owed to you',
      formula: 'The sum of what each person owes you',
      worked: sumWords(a, [
        for (final (_, s) in pairs)
          if (s > BigInt.zero) s,
      ]),
      result: a(owed),
      why: 'For each person, the expenses that left them owing you, less what they’ve paid you.',
    ),
    FormulaLine(
      name: 'Your part of what the group spent',
      formula: 'The sum of your part of every expense, refunds taken off',
      worked: 'your part of ${a(spending)} spent',
      result: a(part),
      why: 'Each expense is split between the people in it. Your part of each is added up; a refund lowers the part it was for.',
    ),
    FormulaLine(
      name: 'This month',
      formula: 'Your part of this month’s expenses',
      worked: 'expenses dated this month',
      result: a(month),
      why: 'The same as your part, counting only expenses with this month’s date.',
    ),
    FormulaLine(
      name: 'You paid',
      formula: 'The sum of what you paid on every expense, refunds you got back taken off',
      worked: 'what you paid',
      result: a(paid),
      why: 'What you paid for the group. It’s more than your part when others owe you for it.',
    ),
  ];
}

/// The Totals row of Shared expenses.
List<FormulaLine> totalsFormulas(
  Money a, {
  required List<BigInt> totals,
  required List<(String name, BigInt part)> people,
  required int waiting,
}) => [
  FormulaLine(
    name: 'Total',
    formula: 'The sum of every counted expense’s total, refunds taken off',
    worked: sumWords(a, totals),
    result: a(sumMinor(totals)),
    why: waiting > 0
        ? 'What the group spent. $waiting waiting to reach the group ${waiting == 1 ? 'isn’t' : 'aren’t'} counted yet.'
        : 'What the group spent. Each expense counts once, whoever paid it.',
  ),
  for (final (name, part) in people)
    FormulaLine(
      name: '$name’s column',
      formula: 'The sum of $name’s part of each expense',
      worked: '$name’s parts',
      result: a(part),
      why: 'An expense split equally gives each person the same, the extra centavo going one each in a fixed order; an exact split uses the amounts entered.',
    ),
  FormulaLine(
    name: 'The columns add up',
    formula: 'The sum of everyone’s parts = Total',
    worked: sumWords(a, [for (final (_, p) in people) p]),
    result: a(sumMinor([for (final (_, p) in people) p])),
    why: 'Every centavo of an expense is someone’s part, so the parts always add up to what was spent.',
  ),
];

/// A pair's figure: what the expenses left each way and the payments.
FormulaLine pairFormula(
  Money a, {
  required String first,
  required String second,
  required BigInt firstOwes,
  required BigInt secondOwes,
  required BigInt payments,
  required BigInt net,
}) => FormulaLine(
  name: '$first and $second',
  formula:
      'What $first owes on expenses − what $second owes on expenses − payments between them',
  worked: '${a(firstOwes)} − ${a(secondOwes)} − ${a(payments)}',
  result: net == BigInt.zero
      ? 'all square'
      : net > BigInt.zero
      ? '$first owes $second ${a(net)}'
      : '$second owes $first ${a(-net)}',
  why: 'Each expense leaves the people in it owing whoever paid their part. Between two people the amounts each way cancel out, and payments between them come off. What’s left is what one owes the other.',
);

/// A person's standing, both ways it adds up.
List<FormulaLine> personFormulas(
  Money a, {
  required String name,
  required BigInt paid,
  required BigInt part,
  required BigInt sent,
  required BigInt received,
  required BigInt position,
  required List<BigInt> pairs,
}) => [
  FormulaLine(
    name: '$name’s standing',
    formula: 'Paid − Part + Payments made − Payments received',
    worked: '${a(paid)} − ${a(part)} + ${a(sent)} − ${a(received)}',
    result: position >= BigInt.zero
        ? 'is owed ${a(position)}'
        : 'owes ${a(-position)}',
    why: 'What they paid for others is owed back to them; their part of each expense is theirs to cover. A payment they made counts for them; one they received counts against.',
  ),
  FormulaLine(
    name: 'The same, by people',
    formula:
        'The sum of what each person owes them − what they owe each person',
    worked: sumWords(a, pairs),
    result: a(position.abs()),
    why: 'Adding up every pair they’re in gives the same figure.',
  ),
];

/// How the group adds up.
FormulaLine groupSumFormula(Money a, List<BigInt> standings) => FormulaLine(
  name: 'Everyone together',
  formula: 'The sum of everyone’s standing',
  worked: sumWords(a, standings),
  result: a(sumMinor(standings)),
  why: 'Whatever one person is owed, someone else owes. So the standings always add up to ₱0.00.',
);

/// An expense's split.
List<FormulaLine> splitFormulas(
  Money a, {
  required BigInt total,
  required List<(String name, BigInt part)> parts,
  required bool equal,
}) => [
  FormulaLine(
    name: 'Each part',
    formula: equal
        ? 'Total ÷ the number of people, the extra centavos one each'
        : 'The amounts entered for each person',
    worked: equal
        ? '${a(total)} ÷ ${parts.length}'
        : parts.map((p) => '${p.$1} ${a(p.$2)}').join(', '),
    result: parts.map((p) => a(p.$2)).toSet().join(' or '),
    why: equal
        ? 'An equal split gives everyone the same to the centavo. When it doesn’t divide exactly, the centavos left go one each to the first people in a fixed order.'
        : 'Whoever added it entered each person’s part; they had to add up to the total.',
  ),
  FormulaLine(
    name: 'The parts add up',
    formula: 'The sum of the parts = Total',
    worked: sumWords(a, [for (final p in parts) p.$2]),
    result: a(total),
    why: 'Every centavo of the expense is someone’s part.',
  ),
];

/// What one expense left between people.
FormulaLine leftFormula(
  Money a, {
  required String debtor,
  required String creditor,
  required BigInt left0,
  required BigInt paid,
  required BigInt left,
}) => FormulaLine(
  name: '$debtor to $creditor',
  formula: 'What this expense left − paid against it since = still left',
  worked: '${a(left0)} − ${a(paid)}',
  result: a(left),
  why:
      '$debtor’s part was paid by $creditor, so it was left owing. Payments $debtor made against this expense come off it.',
);

/// A payment's effect.
FormulaLine paymentFormula(
  Money a, {
  required BigInt now,
  required BigInt amount,
  required BigInt after,
}) => FormulaLine(
  name: 'Once it’s confirmed',
  formula: 'Owed now − this payment',
  worked: '${a(now)} − ${a(amount)}',
  result: after >= BigInt.zero ? a(after) : '${a(-after)} paid ahead',
  why: 'A payment counts once the person who got it confirms it. Then it comes off what’s owed between the two of them; anything over is paid ahead.',
);

/// A plan's progress.
List<FormulaLine> progressFormulas(
  Money a, {
  required BigInt spent,
  required List<BigInt> bills,
  required BigInt still,
  required int unpriced,
  required BigInt recorded,
  required BigInt? target,
}) => [
  FormulaLine(
    name: 'Spent on the plan',
    formula: 'The sum of the expenses tagged to the plan, refunds taken off',
    worked: sumWords(a, bills),
    result: a(spent),
    why: 'Every expense marked "Part of a plan" counts here once, whoever paid it.',
  ),
  FormulaLine(
    name: 'Still planned',
    formula: 'The sum of price × amount for everything still to buy on the plan’s lists',
    worked: unpriced > 0
        ? 'priced items ($unpriced with no price left out)'
        : 'every item still to buy',
    result: a(still),
    why: 'An estimate of what’s left to buy. An item with no price isn’t guessed, so it’s left out and counted apart.',
  ),
  FormulaLine(
    name: 'Recorded contributions',
    formula: 'Confirmed contributions + keepers’ own',
    worked: 'contributions to the plan',
    result: a(recorded),
    why: 'Payments tagged as contributions count once they’re confirmed. A keeper’s own contribution counts as soon as they log it.',
  ),
  if (target != null)
    FormulaLine(
      name: 'Against the target',
      formula: 'Spent + Still planned, against the target',
      worked: '${a(spent)} + ${a(still)} of ${a(target)}',
      result: a(spent + still),
      why: 'How much of the target is spent or expected to be. It’s an estimate until everything is bought.',
    ),
];

/// Planned shares.
List<FormulaLine> sharesFormulas(
  Money a, {
  required BigInt? target,
  required String mode,
  required List<(String name, BigInt planned, BigInt recorded)> people,
}) => [
  if (target != null)
    FormulaLine(
      name: 'Each planned share',
      formula: switch (mode) {
        'equal' => 'Target ÷ the number of people, the extra centavos one each',
        'percent' => 'Target × each person’s percentage',
        _ => 'The amounts entered for each person',
      },
      worked: mode == 'equal'
          ? '${a(target)} ÷ ${people.length}'
          : people.map((p) => '${p.$1} ${a(p.$2)}').join(', '),
      result: people.map((p) => a(p.$2)).toSet().join(' or '),
      why: 'Planned shares say who is expected to put in what. They add up to the target exactly.',
    ),
  for (final (name, planned, recorded) in people)
    FormulaLine(
      name: name,
      formula: 'Recorded of planned',
      worked: '${a(recorded)} of ${a(planned)}',
      result: planned > recorded ? '${a(planned - recorded)} to go' : 'all in',
      why: 'Recorded is their confirmed contributions, and their own if they keep the money.',
    ),
];

/// Who keeps the money.
List<FormulaLine> keeperFormulas(
  Money a, {
  required BigInt? target,
  required String split,
  required List<
    (String name, String share, BigInt? should, BigInt received, BigInt spent)
  >
  keepers,
}) => [
  for (final (name, share, should, received, spent) in keepers) ...[
    if (should != null && target != null)
      FormulaLine(
        name: '$name should hold',
        formula: 'Target × $name’s part of the keepers’ split ($split)',
        worked: '${a(target)} × $share',
        result: a(should),
        why:
            'The keepers share the target by their split, so this is what $name should end up holding.',
      ),
    if (should != null)
      FormulaLine(
        name: '$name still to come',
        formula: 'Should hold − Received',
        worked: '${a(should)} − ${a(received)}',
        result: a(should > received ? should - received : BigInt.zero),
        why: 'What hasn’t reached $name yet. It never goes below ₱0.00.',
      ),
    FormulaLine(
      name: '$name has now',
      formula: 'Received − Spent on the plan',
      worked: '${a(received)} − ${a(spent)}',
      result: received >= spent
          ? a(received - spent)
          : '${a(BigInt.zero)} (${a(spent - received)} of their own)',
      why:
          'Received is what members gave $name for the plan and $name’s own. Spent is what $name paid on the plan’s expenses, refunds taken off. Salapiya only keeps the record.',
    ),
  ],
];

/// Planned spending.
FormulaLine linesFormula(Money a, List<BigInt> lines, BigInt? target) =>
    FormulaLine(
      name: 'Planned spending',
      formula: target == null
          ? 'The sum of the lines'
          : 'The sum of the lines, against the target',
      worked: sumWords(a, lines),
      result: target == null
          ? a(sumMinor(lines))
          : '${a(sumMinor(lines))} of ${a(target)}',
      why: 'What the plan expects to spend on each thing. It’s a guide: it doesn’t have to match the target.',
    );

/// A list's This list.
FormulaLine listFormula(
  Money a,
  BigInt still,
  int toBuy,
  int unpriced,
) => FormulaLine(
  name: 'Still to buy',
  formula: 'The sum of price × amount for each item to buy',
  worked:
      '$toBuy to buy${unpriced > 0 ? ', $unpriced with no price left out' : ''}',
  result: a(still),
  why: 'An estimate from the prices entered. An item with no price isn’t guessed.',
);

/// A month on Shared over time.
FormulaLine monthFormula(Money a, String month, BigInt total) => FormulaLine(
  name: month,
  formula: 'The sum of that month’s expenses, refunds taken off',
  worked: 'expenses dated in $month',
  result: a(total),
  why: 'Each expense counts in the month of its own date, whoever paid it.',
);

/// Counts: a poll's results, This week's tasks.
FormulaLine countFormula({
  required String name,
  required String formula,
  required String worked,
  required int result,
  required String why,
}) => FormulaLine(
  name: name,
  formula: formula,
  worked: worked,
  result: '$result',
  why: why,
);

// Plans paid over time (R17).

/// Payment accounts: each account's month is its items' monthly payments
/// added up; a loan's is its monthly payment.
List<FormulaLine> accountFormulas(
  Money a,
  String month,
  List<(String name, List<BigInt> parts, BigInt total)> accounts,
) => [
  for (final (name, parts, total) in accounts)
    FormulaLine(
      name: '$name in $month',
      formula: 'The monthly payments of its items, as the provider shows each',
      worked: sumWords(a, parts),
      result: a(total),
      why: 'Typed as the app shows them, so the sum can be checked against the provider’s own total for the month. Nothing is worked out from a rate.',
    ),
];

/// Budgets: what's left is the budget less the chosen items' prices.
List<FormulaLine> budgetFormulas(
  Money a,
  List<(String name, BigInt? budget, BigInt spent)> lines,
) => [
  for (final (name, budget, spent) in lines)
    if (budget != null)
      FormulaLine(
        name: '$name left',
        formula: 'Budget − the prices of the chosen items',
        worked: '${a(budget)} − ${a(spent)}',
        result: a(budget - spent),
        why: 'Only the chosen option of each thing counts, at its price. Interest and fees aren’t part of a budget.',
      ),
];

/// A pledge's months: contributions fill the oldest month first.
FormulaLine pledgeFormula(
  Money a, {
  required BigInt logged,
  required BigInt due,
  required int paid,
  required int months,
}) => FormulaLine(
  name: 'Logged',
  formula: 'Confirmed contributions, filling the oldest month first',
  worked: '${a(logged)} logged · ${a(due)} due to this month',
  result: '$paid of $months months paid',
  why: 'Each peso goes to the oldest month still open, so paying late or ahead lands where you’d expect.',
);

/// The monthly report's last rows for one month.
List<FormulaLine> reportFormulas(
  Money a, {
  required String month,
  required BigInt moneyIn,
  required BigInt expense,
  required BigInt before,
  required BigInt running,
}) => [
  FormulaLine(
    name: 'Remaining balance, $month',
    formula: 'Money in − Total expense, this month on its own',
    worked: '${a(moneyIn)} − ${a(expense)}',
    result: a(moneyIn - expense),
    why: 'What the month adds or takes, before any month before it.',
  ),
  FormulaLine(
    name: 'Running balance, $month',
    formula: 'Last month’s running balance + this month’s remaining balance',
    worked: '${a(before)} ${signedWords(a, moneyIn - expense)}',
    result: a(running),
    why: 'Below zero, the keeper is covering the difference until more comes in.',
  ),
];
