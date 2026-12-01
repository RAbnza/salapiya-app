part of '../local/finance_domain.dart';

const nativePlanningCommands = {
  'budget',
  'budgetSeries',
  'budgetPeriod',
  'savingsGoal',
  'reservation',
  'savingsReallocation',
};
String planningDate(String input, {bool exclusive = false}) {
  final date = civilDate(input);
  if (date.compareTo(exclusive ? '2200-01-01' : '2199-12-31') > 0) {
    reject('Choose a date from 1900 to 2199.');
  }
  return date;
}

BigInt savingsReserved(
  LocalSnapshot s, {
  String? goal,
  String? account,
  String? excluding,
}) {
  var total = BigInt.zero;
  for (final r in s.current.where((r) => r.id != excluding)) {
    if (financeType(r) == 'reservation' &&
        (goal == null || r.values['goal'] == goal) &&
        (account == null || r.values['account'] == account)) {
      total += parseMinor(r.values['delta']!);
    }
    if (financeType(r) == 'savingsReallocation') {
      if ((goal == null || r.values['fromGoal'] == goal) &&
          (account == null || r.values['fromAccount'] == account)) {
        total -= r.amount;
      }
      if ((goal == null || r.values['goal'] == goal) &&
          (account == null || r.values['account'] == account)) {
        total += r.amount;
      }
    }
  }
  return total;
}

BigInt eligibleSavings(LocalSnapshot s, String account, String asOf) {
  final a = s.account(account);
  if (a.archived || a.cutoff.compareTo(asOf) > 0) return BigInt.zero;
  final value = s.balance(account, through: asOf);
  return value > BigInt.zero ? value : BigInt.zero;
}

(BigInt, BigInt) supportedSavings(LocalSnapshot s, String goal, String asOf) {
  var lower = BigInt.zero, upper = BigInt.zero;
  for (final account in s.accounts) {
    final reserved = savingsReserved(s, goal: goal, account: account.id);
    final all = savingsReserved(s, account: account.id),
        capacity = eligibleSavings(s, account.id, asOf);
    final min = capacity - (all - reserved),
        max = capacity < reserved ? capacity : reserved;
    lower += min < BigInt.zero
        ? BigInt.zero
        : min > reserved
        ? reserved
        : min;
    upper += max;
  }
  return (lower, upper);
}

void planPlanning(FinanceRuleContext c) {
  final s = c.s, v = c.v, op = c.operation;
  switch (op) {
    case 'budget':
      s.category(c.text('category'), 'expense');
      c.total = c.money('amount', zero: true, wide: true);
      final start = planningDate(c.text('start')),
          end = planningDate(c.text('endExclusive'), exclusive: true);
      final days = DateTime.parse('${end}T00:00:00Z')
          .difference(DateTime.parse('${start}T00:00:00Z'))
          .inDays;
      if (days < 1 || days > 366) {
        reject('A budget covers 1 to 366 days. Check its first and last day.');
      }
      if (!['net', 'gross'].contains(c.value('basis')) ||
          !['active', 'archived'].contains(c.value('status'))) {
        reject(
          'Choose what counts as spending and whether this budget is active.',
        );
      }
      if (s.current.any(
        (r) =>
            r.id != c.old?.id &&
            financeType(r) == op &&
            r.values['category'] == c.value('category') &&
            r.values['start']!.compareTo(end) < 0 &&
            start.compareTo(r.values['endExclusive']!) < 0,
      )) {
        reject(
          'This category already has a budget for some of these dates, maybe an archived one.',
        );
      }
      final repeating = s.current
          .where(
            (r) =>
                financeType(r) == 'budgetSeries' &&
                r.values['category'] == c.value('category') &&
                r.values['start']!.compareTo(end) < 0 &&
                ((r.values['end'] ?? '').isEmpty ||
                    start.compareTo(r.values['end']!) <= 0),
          )
          .firstOrNull;
      if (repeating != null) {
        reject(
          'This category already has a repeating budget, “${repeating.title}”, for some of these dates. Change that one instead.',
        );
      }
      c.effects.add(
        'A spending limit only. It compares the whole period, and no money moves.',
      );
    case 'budgetSeries':
      planBudgetSeries(c);
    case 'budgetPeriod':
      final series = c.ref('series', {'budgetSeries'});
      v['series'] = series.actionId;
      c.total = c.money('amount', zero: true, wide: true);
      final first = planningDate(v['periodStart'] ?? '');
      c.text('reason');
      final old = c.old;
      if (old != null &&
          (old.values['series'] != series.actionId ||
              old.values['periodStart'] != first)) {
        reject('This change belongs to one period. Open that period again.');
      }
      if (!budgetPeriods(
        s,
        series.actionId,
        first,
      ).any((p) => p.start == first)) {
        reject(
          'That period isn’t part of this budget any more. Open it again.',
        );
      }
      if (s.current.any(
        (r) =>
            r.id != old?.id &&
            financeType(r) == 'budgetPeriod' &&
            r.values['series'] == series.actionId &&
            r.values['periodStart'] == first,
      )) {
        reject('This period already has its own limit. Change that one.');
      }
      c.effects.add(
        'This period’s limit only. Other periods keep theirs, and no money moves.',
      );
    case 'savingsGoal':
      c.total = c.money('amount', wide: true);
      if (c.value('targetDate').isNotEmpty) planningDate(c.value('targetDate'));
      if (!['active', 'completed', 'archived'].contains(c.value('status'))) {
        reject('Choose this goal’s status.');
      }
      if (c.value('status') == 'archived' &&
          savingsReserved(s, goal: c.old?.actionId ?? c.command.id) !=
              BigInt.zero) {
        reject(
          'Release the money set aside for this goal before archiving it.',
        );
      }
      c.effects.add('A goal is a plan. It doesn’t hold or move money.');
    case 'reservation':
    case 'savingsReallocation':
      if (c.old != null) {
        reject(
          'To change this, set a new amount or move the money to another goal.',
        );
      }
      final goal = c.ref('goal', {'savingsGoal'});
      final account = s.account(c.text('account'));
      v['goal'] = goal.actionId;
      c.total = c.money('amount', zero: op == 'reservation', wide: true);
      final current = savingsReserved(
        s,
        goal: goal.actionId,
        account: account.id,
      );
      final total = savingsReserved(s, account: account.id);
      BigInt increase;
      if (op == 'reservation') {
        increase = c.total - current;
        v['delta'] = '$increase';
      } else {
        if (c.total == BigInt.zero) {
          reject('Enter an amount to move.');
        }
        final origin = c.ref('fromGoal', {'savingsGoal'});
        final fromAccount = s.account(c.text('fromAccount'));
        v['fromGoal'] = origin.actionId;
        if (origin.actionId == goal.actionId && fromAccount.id == account.id ||
            c.total >
                savingsReserved(
                  s,
                  goal: origin.actionId,
                  account: fromAccount.id,
                )) {
          reject(
            'Choose two different places, and no more than what’s set aside there.',
          );
        }
        increase = fromAccount.id == account.id ? BigInt.zero : c.total;
      }
      if (c.total > current && op == 'reservation' ||
          op == 'savingsReallocation') {
        if (goal.values['status'] != 'active' ||
            account.archived ||
            account.cutoff.compareTo(c.date) > 0 ||
            total + increase > eligibleSavings(s, account.id, c.date)) {
          reject(
            'You can set aside more only on an active goal, and only what this account holds that isn’t already set aside.',
          );
        }
      }
      c.effects.add(
        'Money set aside stays in your account. If you spend it, Salapiya shows the shortfall and doesn’t choose a goal for you.',
      );
    default:
      reject('Unsupported planning command.');
  }
}

BigInt budgetSpending(LocalSnapshot s, LocalRevision budget) => periodSpending(
  s,
  budget.values['category']!,
  budget.values['start']!,
  budget.values['endExclusive']!,
  budget.values['basis']!,
);

/// Spending in one category over `[start, endExclusive)`, from the postings.
BigInt periodSpending(
  LocalSnapshot s,
  String category,
  String start,
  String endExclusive,
  String basis,
) => sumMinor(
  s.current
      .expand((r) => r.postings)
      .where(
        (p) =>
            p.ledger == 'expense' &&
            p.category == category &&
            p.date.compareTo(start) >= 0 &&
            p.date.compareTo(endExclusive) < 0 &&
            (basis == 'net' || p.amount > BigInt.zero),
      )
      .map((p) => p.amount),
);

// Repeating budgets (0.8, rule R2). A series is one record; its periods are
// worked out from its versions and never stored. The server repeats all of
// this in 20261115004700_p8_budget_series.sql, against the same fixture.

/// What a version of a repeating budget fixes for the periods it covers. The
/// first two are the limit and what counts; the rest are the repeat pattern.
const budgetTermKeys = [
  'amount',
  'basis',
  'repeat',
  'day',
  'dayA',
  'dayB',
  'weekday',
  'days',
];

String _civilPlus(String day, int days) =>
    DateTime.parse('${day}T00:00:00Z')
        .add(Duration(days: days))
        .toIso8601String()
        .substring(0, 10);

/// The first day of the period after the one that starts on [day].
String budgetBoundaryAfter(Map<String, String> v, String day) {
  final d = DateTime.parse('${day}T00:00:00Z');
  String iso(DateTime x) => x.toIso8601String().substring(0, 10);
  switch (v['repeat']) {
    case 'weekly':
      final step = (int.parse(v['weekday']!) - d.weekday + 7) % 7;
      return iso(d.add(Duration(days: step == 0 ? 7 : step)));
    case 'everyDays':
      return iso(d.add(Duration(days: int.parse(v['days']!))));
    default:
      final days = v['repeat'] == 'monthly'
          ? [int.parse(v['day']!)]
          : [int.parse(v['dayA']!), int.parse(v['dayB']!)];
      for (var m = 0; m < 2; m++) {
        final first = DateTime.utc(d.year, d.month + m, 1);
        final last = DateTime.utc(first.year, first.month + 1, 0).day;
        for (final n in days) {
          // A day the month doesn't have means its last day.
          final c = DateTime.utc(first.year, first.month, n > last ? last : n);
          if (c.isAfter(d)) return iso(c);
        }
      }
      return reject('This budget’s repeat pattern can’t be worked out.');
  }
}

/// One period of a repeating budget.
class BudgetPeriod {
  const BudgetPeriod(
    this.series,
    this.terms,
    this.start,
    this.endExclusive,
    this.own,
  );

  /// The budget's current version: its name, category, status and last day.
  final LocalRevision series;

  /// The version in force on this period's first day.
  final LocalRevision terms;
  final String start, endExclusive;

  /// This period's own limit, when it was changed by itself.
  final LocalRevision? own;
  BigInt get limit => own?.amount ?? terms.amount;
  String get basis => terms.values['basis']!;
}

/// The periods of a repeating budget that start on or before [through],
/// oldest first. A version applies from its `from` day, and a later version
/// with the same or an earlier `from` replaces what came after it.
List<BudgetPeriod> budgetPeriods(
  LocalSnapshot s,
  String series,
  String through,
) {
  final versions =
      s.revisions
          .where(
            (r) => r.actionId == series && financeType(r) == 'budgetSeries',
          )
          .toList()
        ..sort((a, b) => a.number.compareTo(b.number));
  if (versions.isEmpty) return const [];
  final current = versions.last;
  final segments = <LocalRevision>[];
  for (final r in versions) {
    segments.removeWhere(
      (x) => x.values['from']!.compareTo(r.values['from']!) >= 0,
    );
    segments.add(r);
  }
  final end = current.values['end'] ?? '';
  final stop = end.isEmpty ? null : _civilPlus(end, 1);
  final own = {
    for (final r in s.current)
      if (financeType(r) == 'budgetPeriod' && r.values['series'] == series)
        r.values['periodStart']!: r,
  };
  final periods = <BudgetPeriod>[];
  for (var i = 0; i < segments.length; i++) {
    final terms = segments[i];
    final cut = i + 1 < segments.length
        ? segments[i + 1].values['from']!
        : null;
    var day = terms.values['from']!;
    while (cut == null || day.compareTo(cut) < 0) {
      if (day.compareTo(through) > 0 ||
          stop != null && day.compareTo(stop) >= 0) {
        return periods;
      }
      var next = budgetBoundaryAfter(terms.values, day);
      if (cut != null && next.compareTo(cut) > 0) next = cut;
      if (stop != null && next.compareTo(stop) > 0) next = stop;
      periods.add(BudgetPeriod(current, terms, day, next, own[day]));
      if (periods.length > 100000) {
        reject('This budget has more periods than Salapiya can work out.');
      }
      day = next;
    }
  }
  return periods;
}

void planBudgetSeries(FinanceRuleContext c) {
  final s = c.s, v = c.v, old = c.old;
  String raw(String key) => v[key] ?? '';
  s.category(c.text('category'), 'expense');
  c.total = c.money('amount', zero: true, wide: true);
  final start = planningDate(raw('start'));
  planningDate(raw('from'));
  final end = raw('end').isEmpty ? null : planningDate(raw('end'));
  if (end != null && end.compareTo(start) < 0) {
    reject('The last day can’t be before the first day.', field: 'end');
  }
  if (!['net', 'gross'].contains(raw('basis')) ||
      !['active', 'archived'].contains(raw('status'))) {
    reject('Choose what counts as spending and whether this budget is active.');
  }
  // Each pattern has its own fields; the others stay empty.
  bool filled(Set<String> keys) => [
    'day',
    'dayA',
    'dayB',
    'weekday',
    'days',
  ].every((k) => keys.contains(k) ? raw(k).isNotEmpty : raw(k).isEmpty);
  final monthDay = RegExp(r'^([1-9]|[12][0-9]|3[01])$');
  final valid = switch (raw('repeat')) {
    'monthly' => filled({'day'}) && monthDay.hasMatch(raw('day')),
    'twiceMonthly' =>
      filled({'dayA', 'dayB'}) &&
          monthDay.hasMatch(raw('dayA')) &&
          monthDay.hasMatch(raw('dayB')) &&
          int.parse(raw('dayA')) < int.parse(raw('dayB')),
    'weekly' =>
      filled({'weekday'}) && RegExp(r'^[1-7]$').hasMatch(raw('weekday')),
    'everyDays' =>
      filled({'days'}) &&
          RegExp(r'^[1-9][0-9]{0,2}$').hasMatch(raw('days')) &&
          int.parse(raw('days')) <= 366,
    _ => false,
  };
  if (!valid) {
    reject('Choose how this budget repeats.', field: 'repeat');
  }
  if (old == null) {
    if (raw('from') != start) {
      reject('A new repeating budget starts on its first day.');
    }
  } else {
    if (old.values['category'] != raw('category') ||
        old.values['start'] != start) {
      reject(
        'A repeating budget keeps its category and first day. Add a new budget for a different one.',
      );
    }
    bool same(Iterable<String> keys) =>
        keys.every((k) => (old.values[k] ?? '') == raw(k));
    final begun = c.date.compareTo(start) >= 0;
    final now = !begun
        ? null
        : budgetPeriods(
            s,
            old.actionId,
            c.date,
          ).where((p) => c.date.compareTo(p.endExclusive) < 0).firstOrNull;
    if (same(budgetTermKeys)) {
      // Nothing about the periods changed, so they keep their versions.
      v['from'] = old.values['from']!;
    } else if (!begun) {
      if (raw('from') != start) {
        reject(
          'This budget hasn’t started, so changes apply from its first day.',
        );
      }
    } else if (now == null) {
      reject('This budget has stopped repeating. Add a new one to change it.');
    } else if (raw('from') != now.endExclusive &&
        (raw('from') != now.start || !same(budgetTermKeys.skip(2)))) {
      reject(
        same(budgetTermKeys.skip(2))
            ? 'Choose whether this starts with this period or the next.'
            : 'A new repeat pattern starts with the next period.',
        field: 'from',
      );
    }
    if (begun && now == null && raw('end') != (old.values['end'] ?? '')) {
      reject('This budget has stopped repeating. Add a new one to change it.');
    }
    if (end != null &&
        now != null &&
        end.compareTo(_civilPlus(now.endExclusive, -1)) < 0) {
      reject(
        'A repeating budget can stop after the current period, not before it.',
        field: 'end',
      );
    }
  }
  final stop = end == null ? null : _civilPlus(end, 1);
  final clash = s.current
      .where(
        (r) =>
            r.id != old?.id &&
            r.values['category'] == raw('category') &&
            (financeType(r) == 'budget' &&
                    (stop == null || r.values['start']!.compareTo(stop) < 0) &&
                    start.compareTo(r.values['endExclusive']!) < 0 ||
                financeType(r) == 'budgetSeries' &&
                    (stop == null || r.values['start']!.compareTo(stop) < 0) &&
                    ((r.values['end'] ?? '').isEmpty ||
                        start.compareTo(r.values['end']!) <= 0)),
      )
      .firstOrNull;
  if (clash != null) {
    reject(
      'This category already has a budget, “${clash.title}”, for some of these dates, maybe an archived one.',
    );
  }
  c.effects.add(
    'A spending limit only. Each period is compared by itself, nothing carries over, and no money moves.',
  );
}
