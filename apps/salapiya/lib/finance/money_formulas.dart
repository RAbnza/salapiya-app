import '../app/overview_data.dart' show changeBasisPoints;
import '../design_system/kit/kit.dart' show FormulaLine, percentLabel;
import '../local/finance_domain.dart' show sumMinor;
import '../shared/formula_words.dart';

export '../shared/formula_words.dart' show Money;

// "How it's worked out" for Money, its Cards and its Reports (14.5): each
// card's figures as a formula in words, the same with the card's numbers,
// the result and why. Every builder takes the values its card already
// shows; nothing is worked out a second way.

/// Available money: what each account holds, added up. [balances] is every
/// account's balance (archived too) when the card has them; [before] is the
/// figure at last month's end, [since] its date in words.
List<FormulaLine> availableFormulas(
  Money a, {
  required BigInt total,
  List<BigInt>? balances,
  BigInt? before,
  String? since,
}) => [
  FormulaLine(
    name: 'Available money',
    formula: 'Every cash and bank balance added up; card credit isn’t counted',
    worked: balances == null
        ? 'every account’s balance'
        : sumWords(a, balances),
    result: a(total),
    why: 'What your wallets and accounts hold today, archived ones too. A card’s balance isn’t money you have, so card debt and card credit stay out.',
  ),
  // The tile has no change line without an earlier figure.
  if (before != null && before != BigInt.zero)
    changeFormula(
      a,
      name: since == null ? 'Since last month' : 'Since $since',
      now: total,
      before: before,
      basisPoints: changeBasisPoints(total, before),
      why: 'How much your balances moved since last month’s end, as a share of what they were then.',
    ),
];

/// Money in or Money out this period, against the same days before.
List<FormulaLine> flowFormulas(
  Money a, {
  required bool into,
  required BigInt now,
  BigInt? last,
  String? versus,
  bool betweenOnly = true,
}) => [
  FormulaLine(
    name: into ? 'Money in' : 'Money out',
    formula: into
        ? 'The sum of what came into your accounts, record by record'
        : 'The sum of what left your accounts, record by record',
    worked: 'records in this period',
    result: a(now),
    why: into
        ? 'Each record’s effect on your accounts is netted first, so a transfer between two of your accounts doesn’t count, and a starting balance isn’t money coming in.'
        : 'Each record’s effect on your accounts is netted first, so a transfer between two of your accounts counts only its fee. A card purchase isn’t cash; paying the card is.',
  ),
  if (last != null && (!betweenOnly || last != BigInt.zero))
    changeFormula(
      a,
      name: versus == null
          ? 'Against before'
          : 'Against ${versus.replaceFirst('vs ', '')}',
      now: now,
      before: last,
      basisPoints: changeBasisPoints(now, last),
      why: 'The same days of the period before, so a month that’s only half over isn’t compared with a whole one.',
    ),
];

/// Where your money is: the active accounts, the archived ones and their
/// total; each account's share; card debt beside them.
List<FormulaLine> accountsFormulas(
  Money a, {
  required List<(String name, BigInt balance, int? share)> active,
  required List<BigInt> archived,
  required BigInt total,
  (BigInt debt, BigInt credit)? cards,
}) {
  final positive = [
    for (final r in active)
      if (r.$2 > BigInt.zero) r.$2,
  ];
  final first = active.where((r) => r.$3 != null).firstOrNull;
  final heldActive = sumMinor(active.map((r) => r.$2));
  final held = sumMinor(archived);
  return [
    FormulaLine(
      name: 'Your accounts',
      formula: 'The sum of each active account’s balance',
      worked: sumWords(a, active.map((r) => r.$2)),
      result: a(heldActive),
      why: 'Each balance is its starting amount plus everything logged in it through today.',
    ),
    if (archived.isNotEmpty)
      FormulaLine(
        name: 'Archived accounts',
        formula: 'The sum of each archived account’s balance',
        worked: sumWords(a, archived),
        result: a(held),
        why: 'An archived account keeps its history, and what it still holds counts.',
      ),
    FormulaLine(
      name: 'Available money',
      formula: archived.isEmpty
          ? 'Your accounts'
          : 'Your accounts + archived accounts',
      worked: archived.isEmpty
          ? a(heldActive)
          : '${a(heldActive)} + ${a(held)}',
      result: a(total),
      why: 'Cash and bank only. Card credit isn’t counted.',
    ),
    if (first != null)
      FormulaLine(
        name: '${first.$1}’s share',
        formula: 'Its balance ÷ the active balances above zero',
        worked: '${a(first.$2)} ÷ ${a(sumMinor(positive))}',
        result: percentLabel(first.$3!),
        why: 'Every share works the same way. An account at or below zero has no share, so the shares never add past 100%.',
      ),
    if (cards case (final debt, final credit)?)
      FormulaLine(
        name: 'Credit debt',
        formula: 'What you owe on your cards, kept apart',
        worked: credit > BigInt.zero
            ? '${a(credit)} of card credit left out'
            : 'every card’s balance',
        result: a(debt),
        why: 'It isn’t where your money is, so it isn’t taken off Available money. Card credit isn’t money you have either.',
      ),
  ];
}

/// Balance over time: the change across the period, and its high and low.
List<FormulaLine> balanceChartFormulas(
  Money a, {
  required List<BigInt> values,
  required String period,
}) {
  final first = values.isEmpty ? BigInt.zero : values.first;
  final last = values.isEmpty ? BigInt.zero : values.last;
  final high = values.isEmpty
      ? BigInt.zero
      : values.reduce((x, y) => y > x ? y : x);
  final low = values.isEmpty
      ? BigInt.zero
      : values.reduce((x, y) => y < x ? y : x);
  return [
    FormulaLine(
      name: 'Change',
      formula: 'The last balance − the first, over $period',
      worked: '${a(last)} − ${a(first)}',
      result: signedWords(a, last - first),
      why: 'Each point is the closing balance of that day or month, from everything logged through it.',
    ),
    FormulaLine(
      name: 'Highest and lowest',
      formula: 'The highest and lowest closing balance in the period',
      worked: '${values.length} balances',
      result: '${a(high)} and ${a(low)}',
      why: 'Picked from the same points the chart draws.',
    ),
  ];
}

/// Money in, out and the change for the records listed; with an account,
/// how its starting balance becomes its closing one.
List<FormulaLine> activityFormulas(
  Money a, {
  required BigInt moneyIn,
  required BigInt moneyOut,
  BigInt? starting,
  BigInt? closing,
  List<BigInt> balances = const [],
}) {
  final change = moneyIn - moneyOut;
  // A closing balance counts every row listed, a later one too; when that
  // isn't the same as in − out, its steps are the rows themselves.
  final steps = <BigInt>[
    for (final (i, b) in balances.indexed)
      b - (i == 0 ? starting ?? BigInt.zero : balances[i - 1]),
  ];
  return [
    FormulaLine(
      name: 'Money in',
      formula: 'The sum of what came in, record by record, through today',
      worked: 'the records listed',
      result: a(moneyIn),
      why: 'Records dated later aren’t in a balance yet, so they wait.',
    ),
    FormulaLine(
      name: 'Money out',
      formula: 'The sum of what went out, record by record, through today',
      worked: 'the records listed',
      result: a(moneyOut),
      why: 'A transfer between two of your accounts counts only its fee when no account is chosen.',
    ),
    FormulaLine(
      name: 'Change',
      formula: 'Money in − Money out',
      worked: '${a(moneyIn)} − ${a(moneyOut)}',
      result: signedWords(a, change),
      why: 'What these records did to your balances, together.',
    ),
    if (starting != null && closing != null)
      starting + change == closing
          ? FormulaLine(
              name: 'Closing balance',
              formula: 'Starting balance + Money in − Money out',
              worked: '${a(starting)} + ${a(moneyIn)} − ${a(moneyOut)}',
              result: a(closing),
              why:
                  'The balance before the first day, then each record in turn.',
            )
          : FormulaLine(
              name: 'Closing balance',
              formula: 'Starting balance + each record listed',
              worked: '${a(starting)} + ${sumWords(a, steps)}',
              result: a(closing),
              why: 'The balance before the first day, then each record in turn, later ones too.',
            ),
  ];
}

/// A balance check: what you counted against what Salapiya had.
FormulaLine checkFormula(
  Money a, {
  required BigInt actual,
  required BigInt calculated,
  required BigInt difference,
}) => FormulaLine(
  name: 'Difference',
  formula: 'Actual balance − Balance in Salapiya',
  worked: '${a(actual)} − ${a(calculated)}',
  result: a(difference),
  why: 'Balance in Salapiya is every record through that day. The difference is what your records were missing when you checked.',
);

/// An account's page: its balance from the opening one, and this month.
List<FormulaLine> accountFormulas(
  Money a, {
  required BigInt balance,
  required BigInt opening,
  required BigInt moneyIn,
  required BigInt moneyOut,
}) => [
  FormulaLine(
    name: 'Balance',
    formula: 'Opening balance + everything logged in it since',
    worked: sumWords(a, [opening, balance - opening]),
    result: a(balance),
    why: 'The opening balance is what it held the day you started tracking it. Every record since moves it up or down, through today.',
  ),
  ...flowFormulas(a, into: true, now: moneyIn),
  ...flowFormulas(a, into: false, now: moneyOut),
];

/// Card debt: what you owe on each card, card credit left out.
List<FormulaLine> cardDebtFormulas(
  Money a, {
  required List<BigInt> owed,
  required BigInt total,
  BigInt? credit,
  BigInt? before,
  String? since,
}) => [
  FormulaLine(
    name: 'Credit debt',
    formula: 'The sum of what you owe on each card',
    worked: sumWords(a, owed),
    result: a(total),
    why: (credit ?? BigInt.zero) > BigInt.zero
        ? 'A card’s purchases and charges, less its payments and refunds, through today. A card in credit owes nothing, so its credit isn’t taken off another card’s debt. It isn’t counted in Available money.'
        : 'A card’s purchases and charges, less its payments and refunds, through today. It isn’t counted in Available money.',
  ),
  if (before != null && before != BigInt.zero)
    changeFormula(
      a,
      name: since == null ? 'Since last month' : 'Since $since',
      now: total,
      before: before,
      basisPoints: changeBasisPoints(total, before),
      why: 'From every card’s balance at the month’s end.',
    ),
];

/// Still due on statements: each card's newest statement, less what's paid
/// toward it.
List<FormulaLine> stillDueFormulas(
  Money a,
  List<(String card, BigInt balance, BigInt paid, BigInt still)> newest,
) => [
  FormulaLine(
    name: 'Still due on statements',
    formula: 'The sum of what’s still due on each card’s newest statement',
    worked: sumWords(a, newest.map((s) => s.$4)),
    result: a(sumMinor(newest.map((s) => s.$4))),
    why: 'An older unpaid statement stays listed but isn’t added in, because a newer one usually includes it.',
  ),
  for (final (card, balance, paid, still) in newest.take(3))
    statementFormula(
      a,
      name: '$card’s statement',
      balance: balance,
      paid: paid,
      still: still,
    ),
];

/// One statement: its balance less the payments matched to it.
FormulaLine statementFormula(
  Money a, {
  String name = 'Still due',
  required BigInt balance,
  required BigInt paid,
  required BigInt still,
}) => FormulaLine(
  name: name,
  formula: 'Statement balance − paid toward it, never below zero',
  worked: '${a(balance)} − ${a(paid)}',
  result: a(still),
  why: 'Payments and credits matched to the statement through today come off it. A statement in credit has nothing due.',
);

/// A statement against your records.
FormulaLine compareFormula(
  Money a, {
  required BigInt balance,
  required BigInt recorded,
  required BigInt difference,
}) => FormulaLine(
  name: 'Difference',
  formula: 'Statement balance − your records through its last day',
  worked: '${a(balance)} − ${a(recorded)}',
  result: a(difference),
  why: 'Your records count each card record by the date it posted. A difference stays visible until something explains it, such as a charge you haven’t logged.',
);

/// Available credit and credit used, across cards with a limit.
List<FormulaLine> creditFormulas(
  Money a, {
  required List<(String card, BigInt limit, BigInt owed, BigInt available)>
  limited,
  required BigInt available,
  int? usedBasisPoints,
  BigInt? credit,
}) => [
  FormulaLine(
    name: 'Available credit',
    formula:
        'The sum of each card’s limit − what you owe on it, never below zero',
    worked: sumWords(a, limited.map((c) => c.$4)),
    result: a(available),
    why: 'It isn’t money you have: it’s how much more a card would take. A card with no limit recorded is left out.',
  ),
  for (final (card, limit, owed, open) in limited.take(3))
    FormulaLine(
      name: card,
      formula: 'Limit − what you owe',
      worked: '${a(limit)} − ${a(owed)}',
      result: a(open),
      why: 'It stops at zero when you owe more than the limit.',
    ),
  if (usedBasisPoints != null)
    FormulaLine(
      name: 'Credit used',
      formula: 'What you owe on them ÷ their limits, added up first',
      worked:
          '${a(sumMinor(limited.map((c) => c.$3)))} ÷ ${a(sumMinor(limited.map((c) => c.$2)))}',
      result: percentLabel(usedBasisPoints),
      why: 'One share of all your limits, never an average of each card’s. Card credit isn’t counted as used.',
    ),
  if (credit != null && credit > BigInt.zero)
    FormulaLine(
      name: 'Card credit',
      formula: 'The sum of what each card in credit holds',
      worked: 'cards below zero',
      result: a(credit),
      why: 'A refund or overpayment left a card owing you. It isn’t money you have until you spend it on that card.',
    ),
];

/// An installment plan's payments: what's left of what's scheduled.
FormulaLine planLeftFormula(
  Money a, {
  required List<BigInt> left,
  required BigInt total,
}) => FormulaLine(
  name: 'Left',
  formula: 'The sum of what’s left on each payment',
  worked: sumWords(a, left),
  result: '${a(sumMinor(left))} of ${a(total)}',
  why: 'A payment matched to the plan comes off the payment it’s for.',
);

/// A debt line over months: today, since last month's end, the highest.
List<FormulaLine> monthLineFormulas(
  Money a, {
  required String what,
  required BigInt now,
  required BigInt before,
  required String beforeLabel,
  required BigInt high,
}) => [
  FormulaLine(
    name: 'Since end of $beforeLabel',
    formula: 'Today − at the end of last month',
    worked: '${a(now)} − ${a(before)}',
    result: signedWords(a, now - before),
    why: 'Each point is $what at a month’s end, then today.',
  ),
  FormulaLine(
    name: 'Highest',
    formula: 'The highest point on the line',
    worked: 'the month ends and today',
    result: a(high),
    why: 'Picked from the same points the chart draws.',
  ),
];

/// A report tile: its total, and against the period before as its change
/// line says it. [parts] add up to the total when the card has them.
List<FormulaLine> reportTotalFormulas(
  Money a, {
  required String name,
  required String formula,
  required String why,
  required BigInt current,
  required BigInt previous,
  required String versus,
  List<BigInt>? parts,
}) => [
  FormulaLine(
    name: name,
    formula: formula,
    worked: parts != null && parts.isNotEmpty && sumMinor(parts) == current
        ? sumWords(a, parts)
        : 'the records in this period',
    result: a(current),
    why: why,
  ),
  if (current != BigInt.zero || previous != BigInt.zero)
    changeFormula(
      a,
      name: 'Against ${versus.replaceFirst('vs ', '')}',
      now: current,
      before: previous,
      basisPoints: changeBasisPoints(current, previous),
      why: 'The period before, the same length, so the two can be compared.',
    ),
];

/// By category: each category this period against the one before.
List<FormulaLine> categoryChangeFormulas(
  Money a,
  List<(String name, BigInt current, BigInt previous)> changes,
) => [
  for (final (name, current, previous) in changes.take(6))
    FormulaLine(
      name: name,
      formula: 'This period − the period before',
      worked: '${a(current)} − ${a(previous)}',
      result: signedWords(a, current - previous),
      why: 'Each category’s expenses, refunds taken off, in each period.',
    ),
];

/// Debts and cards: each figure is a sum of one kind of record.
List<FormulaLine> cardSummaryFormulas(
  Money a, {
  required BigInt purchases,
  required BigInt payments,
  required BigInt charges,
  required BigInt refunds,
  required BigInt paidDown,
}) => [
  FormulaLine(
    name: 'Card purchases',
    formula: 'The sum of what you bought on your cards',
    worked: 'purchases in the period',
    result: a(purchases),
    why: 'A shared purchase paid by card counts here too.',
  ),
  FormulaLine(
    name: 'Card payments',
    formula: 'The sum of what you paid toward your cards',
    worked: 'payments in the period',
    result: a(payments),
    why: 'Salapiya keeps the record; the payment happened at your bank or wallet.',
  ),
  FormulaLine(
    name: 'Fees and interest',
    formula: 'The sum of the card charges you logged',
    worked: 'charges in the period',
    result: a(charges),
    why: 'What a card added on top of purchases.',
  ),
  FormulaLine(
    name: 'Card refunds',
    formula: 'The sum of refunds back on your cards',
    worked: 'refunds in the period',
    result: a(refunds),
    why: 'A refund lowers what you owe on the card.',
  ),
  FormulaLine(
    name: 'Debt paid down',
    formula: 'What your debt payments took off what you owe',
    worked: 'payments, breakdowns and payoffs in the period',
    result: a(paidDown),
    why: 'Only the part of a payment that lowered a balance; interest and fees don’t.',
  ),
];
