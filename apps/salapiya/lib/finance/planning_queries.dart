part of '../local/finance_domain.dart';

class RecurringOccurrence {
  const RecurringOccurrence(
    this.id,
    this.rule,
    this.logicalDate,
    this.due,
    this.expected,
    this.linked,
    this.state,
    this.persisted,
  );
  final String id, logicalDate, due, state;
  final LocalRevision rule;
  final BigInt expected, linked;
  final bool persisted;
  BigInt get remaining => expected - linked;
}

List<RecurringOccurrence> recurringOccurrences(
  LocalSnapshot s,
  String from,
  String through, {
  bool previews = false,
}) {
  planningDate(from);
  planningDate(through);
  final rules = s.revisions
      .where((r) => financeType(r) == 'recurrence')
      .toList();
  if (rules.length > 1000 ||
      rules.map((r) => r.actionId).toSet().length > 500) {
    reject('You have more recurring items than Salapiya can work out (500).');
  }
  final candidates = <String, (LocalRevision, String, bool)>{};
  String? boundary(LocalRevision rule) {
    final next =
        rules
            .where((r) => r.actionId == rule.actionId && r.number > rule.number)
            .toList()
          ..sort((a, b) => a.number.compareTo(b.number));
    return next.isEmpty
        ? null
        : next.first.values['status'] == 'archived'
        ? next.first.date
        : next.first.values['start'];
  }

  for (final generation in s.current.where(
    (r) => financeType(r) == 'recurrenceGenerate',
  )) {
    final rule = recurrenceRule(s, generation.values['rule']!);
    for (final logical
        in (jsonDecode(generation.values['dates']!) as List).cast<String>()) {
      candidates[occurrenceIdentity(rule, logical)] = (rule, logical, true);
      if (candidates.length > 10000) {
        reject(
          'There are more than 10,000 dates on record, so this can’t be shown in full.',
        );
      }
    }
  }
  if (previews) {
    for (final rule in rules.where((r) => r.values['status'] == 'active')) {
      final end = boundary(rule);
      var windowEnd = through;
      if (end != null && end.compareTo(windowEnd) <= 0) {
        windowEnd = DateTime.parse('${end}T00:00:00Z')
            .subtract(const Duration(days: 1))
            .toIso8601String()
            .substring(0, 10);
      }
      if (windowEnd.compareTo(from) < 0) continue;
      for (final logical in recurringDates(rule.values, from, windowEnd)) {
        final id = occurrenceIdentity(rule, logical);
        candidates.putIfAbsent(id, () => (rule, logical, false));
      }
    }
  }
  final result = <RecurringOccurrence>[];
  for (final entry in candidates.entries) {
    final (rule, logical, persisted) = entry.value;
    final override = s.current
        .where(
          (r) =>
              financeType(r) == 'occurrenceOverride' &&
              r.values['occurrence'] == entry.key,
        )
        .lastOrNull;
    final due = override?.values['due'] ?? logical;
    if (due.compareTo(from) < 0 || due.compareTo(through) > 0) continue;
    final expected = override?.amount ?? rule.amount,
        linked = sumMinor(
          effectiveRecurringLinks(s, entry.key).map((r) => r.amount),
        );
    var state = override?.values['state'] ?? 'planned';
    final end = boundary(rule);
    if (state == 'planned' &&
        linked == BigInt.zero &&
        end != null &&
        logical.compareTo(end) >= 0 &&
        due.compareTo(end) >= 0) {
      state = 'cancelled';
    }
    if (state == 'planned') {
      state = linked == expected
          ? 'completed'
          : linked > BigInt.zero
          ? 'linked'
          : 'planned';
    }
    result.add(
      RecurringOccurrence(
        entry.key,
        rule,
        logical,
        due,
        expected,
        linked,
        state,
        persisted,
      ),
    );
    if (result.length > 5000) {
      reject('There are more than 5,000 dates here. Choose a shorter period.');
    }
  }
  result.sort((a, b) {
    final d = a.due.compareTo(b.due);
    return d != 0 ? d : a.id.compareTo(b.id);
  });
  return result;
}

/// Provider-date comparison only. Membership and settlement remain explicit.
BigInt statementRecordedBalance(LocalSnapshot s, LocalRevision statement) =>
    -sumMinor(
      s.current
          .where((r) => r.values['card'] == statement.values['card'])
          .expand(
            (r) => r.postings.where(
              (p) =>
                  p.ledger == 'card_liability' &&
                  (r.values['postingDate'] ?? p.date).compareTo(
                        statement.values['end']!,
                      ) <=
                      0,
            ),
          )
          .map((p) => p.amount),
    );

class FinancialReminderSource {
  const FinancialReminderSource(
    this.id,
    this.version,
    this.source,
    this.title,
    this.date,
    this.amount,
    this.kind,
  );
  final String id, version, source, title, date, kind;
  final BigInt amount;
}

/// Every unpaid scheduled debt payment, on its date, whatever the range: a
/// debt closed by a payoff, or reversed, has none. [financialReminderSources]
/// keeps the ones in its range; the forecast's debt line keeps those up to
/// its last day (0.9, §8).
List<FinancialReminderSource> debtDueSources(LocalSnapshot s, String today) {
  final result = <FinancialReminderSource>[];
  for (final r in s.current) {
    if (financeType(r) == 'debtSchedule' &&
        !s.current.any(
          (p) =>
              financeType(p) == 'debtPayoff' &&
              p.date.compareTo(today) <= 0 &&
              p.values['debt'] == r.values['debt'],
        )) {
      for (final row in financeSchedule(r.values['schedule']!)) {
        final paid =
            row.paid +
            sumMinor(
              s.current
                  .where(
                    (p) =>
                        financeType(p) == 'debtPayment' &&
                        p.date.compareTo(today) <= 0 &&
                        (p.values['scheduleSource'] ?? '').isNotEmpty &&
                        s.revision(p.values['scheduleSource']!).actionId ==
                            r.actionId,
                  )
                  .map(
                    (p) =>
                        debtAllocations(
                          p.values['allocations'] ?? '',
                        )[row.id] ??
                        BigInt.zero,
                  ),
            );
        if (row.amount > paid) {
          result.add(
            FinancialReminderSource(
              'debt:${r.actionId}:${row.id}',
              '${r.number}:${row.date}:$paid',
              r.id,
              r.title,
              row.date,
              row.amount - paid,
              'Debt due',
            ),
          );
        }
      }
    }
  }
  return result;
}

List<FinancialReminderSource> financialReminderSources(
  LocalSnapshot s,
  String from,
  String through, {
  String? asOf,
}) {
  final today = asOf ?? civilToday();
  planningDate(today);
  final result = <FinancialReminderSource>[...debtDueSources(s, today)];
  for (final r in s.current) {
    if (financeType(r) == 'statement' && r.values['verified'] == 'true') {
      final allocated = sumMinor(
        s.current
            .where(
              (p) =>
                  financeType(p) == 'cardAllocation' &&
                  p.date.compareTo(today) <= 0 &&
                  p.values['statement'] == r.id,
            )
            .map((p) => p.amount),
      );
      if (r.amount > allocated) {
        result.add(
          FinancialReminderSource(
            'statement:${r.actionId}',
            '${r.number}:${r.values['due']}:$allocated',
            r.id,
            r.title,
            r.values['due']!,
            r.amount - allocated,
            'Card statement due',
          ),
        );
      }
    }
    if (financeType(r) == 'installment' &&
        r.values['verified'] == 'true' &&
        r.values['status'] != 'suspended') {
      for (final row in financeSchedule(r.values['schedule']!)) {
        final applied = sumMinor(
          s.current
              .where(
                (p) =>
                    financeType(p) == 'installmentApplication' &&
                    p.values['plan'] == r.id &&
                    p.values['row'] == row.id &&
                    p.date.compareTo(today) <= 0,
              )
              .map((p) => p.amount),
        );
        final remaining = row.amount - row.paid - applied;
        if (remaining > BigInt.zero) {
          result.add(
            FinancialReminderSource(
              'installment:${r.actionId}:${row.id}',
              '${r.number}:${row.date}:${row.paid}:$applied',
              r.id,
              r.title,
              row.date,
              remaining,
              'Card installment due',
            ),
          );
        }
      }
    }
  }
  result.addAll(purchaseMonthSources(s, today));
  for (final o in recurringOccurrences(s, from, through, previews: false)) {
    if (['planned', 'linked'].contains(o.state) && o.remaining > BigInt.zero) {
      result.add(
        FinancialReminderSource(
          'recurring:${o.id}',
          '${o.rule.number}:${o.due}:${o.expected}:${o.linked}',
          o.rule.id,
          o.rule.title,
          o.due,
          o.remaining,
          'Recurring expectation',
        ),
      );
    }
  }
  return result
      .where(
        (r) => r.date.compareTo(from) >= 0 && r.date.compareTo(through) <= 0,
      )
      .toList()
    ..sort((a, b) => a.date.compareTo(b.date));
}

/// Debt payments still unpaid and due on or before [through], overdue ones
/// included (0.9, §8). Forecasts leave debt installments out (the rule
/// stays); the forecast says how much that is. A debt closed by a payoff
/// counts nothing, as in Coming up.
BigInt debtDueThrough(LocalSnapshot s, String through, {String? today}) =>
    sumMinor(
      debtDueSources(
        s,
        planningDate(today ?? civilToday()),
      ).where((r) => r.date.compareTo(through) <= 0).map((r) => r.amount),
    );

/// The forecast's line about them, or null when nothing's due.
String? debtNotIncluded(BigInt due, String Function(BigInt) amount) =>
    due <= BigInt.zero
    ? null
    : 'Debt payments not included · ${amount(due)} due';

class ForecastContribution {
  const ForecastContribution(
    this.source,
    this.label,
    this.date,
    this.amount,
    this.basis,
  );
  final String source, label, date, basis;
  final BigInt amount;
}

/// Ends the note for an item the user left out; its page lists those apart.
const forecastLeftOutByYou = 'you left this out.';

class FinanceForecast {
  const FinanceForecast(
    this.opening,
    this.windowOpening,
    this.daily,
    this.contributions,
    this.exclusions,
    this.reserved,
  );
  final BigInt opening, windowOpening, reserved;
  final Map<String, BigInt> daily;
  final List<ForecastContribution> contributions;
  final List<String> exclusions;
}

FinanceForecast financialForecast(
  LocalSnapshot s, {
  required String today,
  required String from,
  required String through,
  bool independentRecurring = false,
  List<String> cardStatements = const [],
  List<String> cardInstallments = const [],
  Set<String> excludedSources = const {},
  List<ForecastContribution> adjustments = const [],
}) {
  planningDate(today);
  planningDate(from);
  planningDate(through);
  final clock = DateTime.parse('${today}T00:00:00Z'),
      end = DateTime.parse('${through}T00:00:00Z');
  if (from.compareTo(today) <= 0 ||
      through.compareTo(from) < 0 ||
      end.difference(clock).inDays > 366) {
    reject('A forecast starts tomorrow or later and ends within 366 days.');
  }
  if (adjustments.length > 20 ||
      cardStatements.length + cardInstallments.length > 100 ||
      excludedSources.length > 100 ||
      s.current.where((r) => financeType(r) == 'creditCard').length > 100) {
    reject(
      'That’s too many choices for one forecast: up to 20 what-ifs, 100 card choices and 100 left-out items.',
    );
  }
  final posts = s.current
      .expand((r) => r.postings)
      .where((p) => p.ledger == 'cash')
      .toList();
  final opening = sumMinor(
    posts.where((p) => p.date.compareTo(today) <= 0).map((p) => p.amount),
  );
  final contributions = <ForecastContribution>[],
      excluded = <String>[
        'Debt schedules, future living costs and your card issuer’s rules aren’t included.',
      ];
  for (final r in s.current) {
    for (final p in r.postings.where(
      (p) =>
          p.ledger == 'cash' &&
          p.date.compareTo(today) > 0 &&
          p.date.compareTo(through) <= 0,
    )) {
      contributions.add(
        ForecastContribution(
          r.id,
          r.title,
          p.date,
          p.amount,
          'Recorded future cash',
        ),
      );
    }
  }
  final selectedCards = <String>{};
  bool unresolvedCard(String card, {bool applications = false}) {
    if (financeBalance(s, 'card_liability', 'card', card, through: today) >=
        BigInt.zero) {
      return true;
    }
    for (final credit in s.current.where(
      (r) =>
          r.values['card'] == card &&
          ['cardPayment', 'cardRefund'].contains(financeType(r)),
    )) {
      final credited = sumMinor(
        credit.postings
            .where((p) => p.ledger == 'card_liability')
            .map((p) => p.amount),
      );
      final allocations = s.current.where(
        (r) =>
            financeType(r) == 'cardAllocation' &&
            r.values['payment'] == credit.id,
      );
      if (credited != sumMinor(allocations.map((r) => r.amount))) return true;
      if (applications &&
          allocations.any(
            (allocation) =>
                allocation.amount !=
                sumMinor(
                  s.current
                      .where(
                        (r) =>
                            financeType(r) == 'installmentApplication' &&
                            r.values['payment'] == allocation.id,
                      )
                      .map((r) => r.amount),
                ),
          )) {
        return true;
      }
    }
    return false;
  }

  for (final id in cardStatements) {
    final statement = financeSource(s, id, {'statement'}),
        card = statement.values['card']!;
    if (!selectedCards.add(card)) {
      reject('Choose one statement for each card.');
    }
    final credits = s.current.where(
      (r) =>
          r.values['card'] == card &&
          ['cardPayment', 'cardRefund'].contains(financeType(r)),
    );
    final unapplied = sumMinor(
      credits.map(
        (r) =>
            sumMinor(
              r.postings
                  .where((p) => p.ledger == 'card_liability')
                  .map((p) => p.amount),
            ) -
            sumMinor(
              s.current
                  .where(
                    (a) =>
                        financeType(a) == 'cardAllocation' &&
                        a.values['payment'] == r.id,
                  )
                  .map((a) => a.amount),
            ),
      ),
    );
    final allocated = sumMinor(
      s.current
          .where(
            (a) =>
                financeType(a) == 'cardAllocation' &&
                a.values['statement'] == statement.id,
          )
          .map((a) => a.amount),
    );
    final amount = statement.amount - allocated, due = statement.values['due']!;
    if (unapplied != BigInt.zero ||
        unresolvedCard(card) ||
        statement.values['verified'] != 'true' ||
        amount <= BigInt.zero ||
        due.compareTo(today) <= 0) {
      excluded.add(
        '${statement.title}: needs a confirmed due date and matched payments, so no payment is assumed.',
      );
      continue;
    }
    if (due.compareTo(through) <= 0) {
      contributions.add(
        ForecastContribution(
          statement.id,
          statement.title,
          due,
          -amount,
          'Explicit card payment assumption',
        ),
      );
    }
  }
  for (final cardId in cardInstallments) {
    final card = financeSource(s, cardId, {'creditCard'});
    if (!selectedCards.add(card.actionId)) {
      reject(
        'For each card, choose a statement or its installment plans, not both.',
      );
    }
    final plans = s.current
        .where(
          (r) =>
              financeType(r) == 'installment' &&
              r.values['card'] == card.actionId,
        )
        .toList();
    if (plans.isEmpty || unresolvedCard(card.actionId, applications: true)) {
      excluded.add(
        '${card.title}: its installment plans need a balance owed and every payment matched, so no payment is assumed.',
      );
      continue;
    }
    for (final plan in plans) {
      if (plan.values['verified'] != 'true' ||
          plan.values['status'] == 'suspended') {
        excluded.add(
          '${plan.title}: this plan isn’t confirmed, or it’s suspended.',
        );
        continue;
      }
      for (final row in financeSchedule(plan.values['schedule']!)) {
        final applied = sumMinor(
          s.current
              .where(
                (r) =>
                    financeType(r) == 'installmentApplication' &&
                    r.values['plan'] == plan.id &&
                    r.values['row'] == row.id,
              )
              .map((r) => r.amount),
        );
        final remaining = row.amount - row.paid - applied;
        if (remaining > BigInt.zero &&
            row.date.compareTo(today) > 0 &&
            row.date.compareTo(through) <= 0) {
          contributions.add(
            ForecastContribution(
              'installment:${plan.id}:${row.id}',
              plan.title,
              row.date,
              -remaining,
              'Explicit installment payment assumption',
            ),
          );
        } else if (remaining > BigInt.zero && row.date.compareTo(today) <= 0) {
          excluded.add(
            '${plan.title}, ${row.id}: this payment is overdue, so no date is guessed for it.',
          );
        }
      }
    }
  }
  final tomorrow = clock
      .add(const Duration(days: 1))
      .toIso8601String()
      .substring(0, 10);
  for (final o in recurringOccurrences(s, tomorrow, through, previews: true)) {
    if (!['planned', 'linked'].contains(o.state) ||
        o.remaining == BigInt.zero) {
      continue;
    }
    final inflow = o.rule.values['recurringKind'] == 'income';
    final account = s.accounts
        .where((a) => a.id == o.rule.values['account'] && !a.archived)
        .firstOrNull;
    final overlap =
        contributions.any(
          (c) =>
              c.basis == 'Recorded future cash' &&
              (inflow ? c.amount > BigInt.zero : c.amount < BigInt.zero),
        ) ||
        (!inflow && selectedCards.isNotEmpty);
    if (account == null ||
        o.rule.values['timezone'] != 'Asia/Manila' ||
        overlap && !independentRecurring) {
      excluded.add(
        '${o.rule.title}: ${account == null
            ? 'it has no active account'
            : o.rule.values['timezone'] != 'Asia/Manila'
            ? 'it uses another time zone'
            : 'it may be the same money as something already included'}.',
      );
      continue;
    }
    contributions.add(
      ForecastContribution(
        o.id,
        o.rule.title,
        o.due,
        inflow ? o.remaining : -o.remaining,
        'Recurring expected cash',
      ),
    );
  }
  for (final id in excludedSources) {
    if (contributions.any(
      (r) => r.source == id && r.basis == 'Recorded future cash',
    )) {
      reject(
        'This is a record you logged, so it stays in. Correct the record to change it.',
      );
    }
    final matches = contributions
        .where((r) => r.source == id && r.basis != 'Recorded future cash')
        .toList();
    if (matches.isEmpty) {
      excluded.add('Something you left out isn’t in this forecast any more.');
    }
    for (final r in matches) {
      excluded.add('${r.label}: $forecastLeftOutByYou');
    }
    contributions.removeWhere(
      (r) => r.source == id && r.basis != 'Recorded future cash',
    );
  }
  for (final adjustment in adjustments) {
    planningDate(adjustment.date);
    if (adjustment.date.compareTo(today) <= 0 ||
        adjustment.date.compareTo(through) > 0 ||
        adjustment.label.trim().isEmpty) {
      reject(
        'Each what-if needs a date in this forecast, a name and an amount.',
      );
    }
    component(adjustment.amount);
    contributions.add(
      ForecastContribution(
        adjustment.source,
        adjustment.label,
        adjustment.date,
        adjustment.amount,
        'Hypothetical; not actual money',
      ),
    );
  }
  if (contributions.length > 5000) {
    reject('There’s too much for one forecast. Choose a shorter period.');
  }
  var closing = opening, windowOpening = opening;
  final daily = <String, BigInt>{};
  for (
    var day = clock.add(const Duration(days: 1));
    !day.isAfter(end);
    day = day.add(const Duration(days: 1))
  ) {
    final label = day.toIso8601String().substring(0, 10);
    if (label == from) windowOpening = closing;
    closing += sumMinor(
      contributions.where((c) => c.date == label).map((c) => c.amount),
    );
    if (label.compareTo(from) >= 0) daily[label] = closing;
  }
  return FinanceForecast(
    opening,
    windowOpening,
    daily,
    contributions,
    excluded,
    savingsReserved(s),
  );
}

/// "2026-12" [months] after [month].
String addCivilMonths(String month, int months) {
  final y = int.parse(month.substring(0, 4)),
      m = int.parse(month.substring(5, 7));
  final n = y * 12 + m - 1 + months;
  return '${(n ~/ 12).toString().padLeft(4, '0')}-${(n % 12 + 1).toString().padLeft(2, '0')}';
}

/// A purchase paid over months (0.8, 16.7, rule R20): its payments by month
/// ("2026-12"), the monthly as typed. Typed amounts that come to less than
/// the price leave the rest on the last month. Null for an ordinary
/// purchase. Display only: nothing here posts.
List<(String, BigInt)>? purchaseSchedule(LocalRevision r) {
  if (financeType(r) != 'cardPurchase' || r.change == 'reverse') return null;
  final n = int.tryParse(r.values['months'] ?? '');
  BigInt? monthly;
  try {
    monthly = parsePhp((r.values['monthly'] ?? '').trim());
  } on FormatException {
    monthly = null;
  }
  if (n == null || n < 1 || n > 120 || monthly == null) return null;
  if (monthly <= BigInt.zero) return null;
  final given = r.values['first'] ?? '';
  final first = RegExp(r'^[0-9]{4}-(0[1-9]|1[0-2])').hasMatch(given)
      ? given.substring(0, 7)
      : addCivilMonths(r.date.substring(0, 7), 1);
  final short = r.amount - monthly * BigInt.from(n);
  return [
    for (var i = 0; i < n; i++)
      (
        addCivilMonths(first, i),
        i == n - 1 && short > BigInt.zero ? monthly + short : monthly,
      ),
  ];
}

/// The day a card's month is due: its `billDay` (or the month's last day
/// when the month is shorter, or has none).
String cardMonthDue(LocalRevision? card, String month) {
  final y = int.parse(month.substring(0, 4)),
      m = int.parse(month.substring(5, 7));
  final last = DateTime.utc(y, m + 1, 0).day;
  final day = int.tryParse(card?.values['billDay'] ?? '');
  final d = day == null || day < 1 || day > last ? last : day;
  return '$month-${d.toString().padLeft(2, '0')}';
}

/// Each card's months from purchases over months, less what Pay ‹month›
/// paid toward them: one reminder per account and month. A card month with a
/// statement due is the statement's own reminder, so it isn't added again.
List<FinancialReminderSource> purchaseMonthSources(
  LocalSnapshot s,
  String today,
) {
  final out = <FinancialReminderSource>[];
  for (final (card, month, amount, account) in _purchaseMonths(s)) {
    final paid = sumMinor(
      s.current
          .where(
            (p) =>
                financeType(p) == 'cardPayment' &&
                p.change != 'reverse' &&
                p.values['card'] == card &&
                p.values['month'] == month &&
                p.date.compareTo(today) <= 0,
          )
          .map((p) => p.amount),
    );
    if (amount > paid) {
      out.add(
        FinancialReminderSource(
          'months:$card:$month',
          '${account.number}:$amount:$paid',
          account.id,
          account.title,
          cardMonthDue(account, month),
          amount - paid,
          'Card installment due',
        ),
      );
    }
  }
  return out;
}

/// Each card's months from purchases over months: the card, the month
/// ("2026-12"), what's due in it and the card's account. A month with a
/// statement due is the statement's own, so it's left out.
List<(String, String, BigInt, LocalRevision)> _purchaseMonths(
  LocalSnapshot s, [
  List<LocalRevision>? current,
]) {
  final records = current ?? s.current;
  final due = <(String, String), BigInt>{};
  for (final r in records) {
    final schedule = purchaseSchedule(r);
    final card = r.values['card'];
    if (schedule == null || card == null) continue;
    for (final (m, v) in schedule) {
      due[(card, m)] = (due[(card, m)] ?? BigInt.zero) + v;
    }
  }
  return [
    for (final MapEntry(key: (card, month), value: amount) in due.entries)
      if (records
              .where(
                (r) => financeType(r) == 'creditCard' && r.actionId == card,
              )
              .firstOrNull
          case final account?)
        if (!records.any(
          (r) =>
              financeType(r) == 'statement' &&
              r.values['card'] == card &&
              (r.values['due'] ?? '').startsWith(month),
        ))
          (card, month, amount, account),
  ];
}

/// A scheduled payment the payments I logged finished, or a debt payment I
/// logged without one (0.9, §9). Salapiya tracks payments made elsewhere:
/// this is what I logged, never something the app paid.
class PaidReminder {
  const PaidReminder(
    this.id,
    this.source,
    this.record,
    this.title,
    this.due,
    this.paidOn,
    this.amount,
    this.kind,
  );

  /// The same id the open row has (`debt:…`, `statement:…`), so a row keeps
  /// its id from due to paid; a payment without a row is `paid:‹record›`.
  final String id;

  /// The schedule, statement, plan or card the row belongs to.
  final String source;

  /// The payment that finished it, opened when the row is tapped.
  final String record;
  final String title, paidOn, kind;

  /// Null for a debt payment logged without a scheduled payment.
  final String? due;

  /// What I logged toward this payment.
  final BigInt amount;

  /// Where it sits: its due date, or the day it was logged.
  String get date => due ?? paidOn;
  bool get late => due != null && paidOn.compareTo(due!) > 0;
}

/// Every scheduled payment finished by payments logged through today:
/// debts, card statements, installment plan rows and pay-later months, each
/// on its due date with the date of the payment that finished it. Debt
/// payments logged without a scheduled payment sit on their own date. A row
/// with no dated payment behind it (a historical paid amount, payments before
/// tracking) isn't listed. Recurring bills aren't here (0.9, §9).
List<PaidReminder> paidReminderSources(LocalSnapshot s, {String? asOf}) {
  final today = asOf ?? civilToday();
  final records = s.current;
  LocalRevision? find(String? id) =>
      id == null ? null : s.revisions.where((r) => r.id == id).firstOrNull;
  final out = <PaidReminder>[];
  for (final r in records) {
    if (financeType(r) == 'debtSchedule') {
      for (final p in debtRowsPaid(s, r, today, current: records)) {
        out.add(
          PaidReminder(
            'debt:${r.actionId}:${p.row!.id}',
            r.id,
            p.record,
            r.title,
            p.row!.date,
            p.paidOn,
            p.amount,
            'Debt due',
          ),
        );
      }
    }
    if (financeType(r) == 'statement' && r.values['verified'] == 'true') {
      final allocations =
          records
              .where(
                (a) =>
                    financeType(a) == 'cardAllocation' &&
                    a.date.compareTo(today) <= 0 &&
                    a.values['statement'] == r.id,
              )
              .toList()
            ..sort(_byDayThenNumber);
      var applied = BigInt.zero;
      for (final a in allocations) {
        applied += a.amount;
        if (applied < r.amount) continue;
        final payment = find(a.values['payment']);
        out.add(
          PaidReminder(
            'statement:${r.actionId}',
            r.id,
            payment?.id ?? a.id,
            r.title,
            r.values['due']!,
            payment?.date ?? a.date,
            applied,
            'Card statement due',
          ),
        );
        break;
      }
    }
    if (financeType(r) == 'installment' && r.values['verified'] == 'true') {
      final applications =
          records
              .where(
                (a) =>
                    financeType(a) == 'installmentApplication' &&
                    a.values['plan'] == r.id &&
                    a.date.compareTo(today) <= 0,
              )
              .toList()
            ..sort(_byDayThenNumber);
      for (final row in financeSchedule(r.values['schedule']!)) {
        final need = row.amount - row.paid;
        if (need <= BigInt.zero) continue;
        var applied = BigInt.zero;
        for (final a in applications.where((a) => a.values['row'] == row.id)) {
          applied += a.amount;
          if (applied < need) continue;
          // The application names a matched payment; that names the
          // card payment I logged.
          final payment = find(find(a.values['payment'])?.values['payment']);
          out.add(
            PaidReminder(
              'installment:${r.actionId}:${row.id}',
              r.id,
              payment?.id ?? a.id,
              r.title,
              row.date,
              payment?.date ?? a.date,
              applied,
              'Card installment due',
            ),
          );
          break;
        }
      }
    }
  }
  for (final (p, left) in debtPaymentsWithoutRow(s, today, current: records)) {
    out.add(
      PaidReminder(
        'paid:${p.id}',
        p.values['debt'] ?? '',
        p.id,
        find(p.values['debt'])?.title ?? p.title,
        null,
        p.date,
        left,
        'Debt due',
      ),
    );
  }
  for (final (card, month, amount, account) in _purchaseMonths(s, records)) {
    final payments =
        records
            .where(
              (p) =>
                  financeType(p) == 'cardPayment' &&
                  p.values['card'] == card &&
                  p.values['month'] == month &&
                  p.date.compareTo(today) <= 0,
            )
            .toList()
          ..sort(_byDayThenNumber);
    var applied = BigInt.zero;
    for (final p in payments) {
      applied += p.amount;
      if (applied < amount) continue;
      out.add(
        PaidReminder(
          'months:$card:$month',
          account.id,
          p.id,
          account.title,
          cardMonthDue(account, month),
          p.date,
          applied,
          'Card installment due',
        ),
      );
      break;
    }
  }
  return out;
}

int _byDayThenNumber(LocalRevision a, LocalRevision b) => a.date != b.date
    ? a.date.compareTo(b.date)
    : a.number.compareTo(b.number);

/// The oldest scheduled payment on record, paid or not (0.9, §9): debt
/// schedule rows and debt payments logged without one, and unless
/// [debtsOnly], card statements, installment plan rows and pay-later months.
/// Due and overdue goes back to its month, and no further than twelve.
String? oldestReminderDate(LocalSnapshot s, {bool debtsOnly = false}) {
  final records = s.current;
  String? oldest;
  void see(String? date) {
    if (date == null || date.isEmpty) return;
    if (oldest == null || date.compareTo(oldest!) < 0) oldest = date;
  }

  for (final r in records) {
    switch (financeType(r)) {
      case 'debtSchedule':
        see(financeSchedule(r.values['schedule']!).first.date);
      case 'debtPayment'
          when debtAllocations(r.values['allocations'] ?? '').isEmpty &&
              _unapplied(r) > BigInt.zero:
        see(r.date);
      case 'statement' when !debtsOnly && r.values['verified'] == 'true':
        see(r.values['due']);
      case 'installment' when !debtsOnly && r.values['verified'] == 'true':
        see(financeSchedule(r.values['schedule']!).first.date);
    }
  }
  if (!debtsOnly) {
    for (final (_, month, _, account) in _purchaseMonths(s, records)) {
      see(cardMonthDue(account, month));
    }
  }
  return oldest;
}
