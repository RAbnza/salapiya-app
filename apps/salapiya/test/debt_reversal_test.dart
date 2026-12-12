import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/connected/financial_contract.dart';
import 'package:salapiya/finance/debt_reversal.dart';
import 'package:salapiya/finance/money_data.dart' show recordActions;
import 'package:salapiya/local/finance_domain.dart';
import 'package:salapiya/p0/exact_money.dart' show parsePhp;

import 'debt_data_test.dart' show Book, today;

/// Removing a debt added by mistake (0.9, §8): what depends on it, in the
/// order it's reversed, all of it reversed together, and the forecast's
/// line for the debt payments it leaves out.

BigInt php(String v) => parsePhp(v);

BigInt cash(Book b) => sumMinor(
  b.s.current
      .expand((r) => r.postings)
      .where((p) => p.ledger == 'cash' && p.account == b.account)
      .map((p) => p.amount),
);

/// A debt with a schedule, two payments on it and a lender charge.
(Book, String debt, String schedule) phone() {
  final b = Book();
  final debt = b.debt('Phone', '6000.00');
  final schedule = b.schedule(
    debt,
    'P1,2026-08-30,2000.00\n'
    'P2,2026-09-30,2000.00\n'
    'P3,2026-11-30,2000.00',
  );
  b.pay(
    debt,
    '2000.00',
    date: '2026-08-30',
    schedule: schedule,
    allocations: 'P1,2000.00',
  );
  b.pay(
    debt,
    '2000.00',
    date: '2026-09-30',
    schedule: schedule,
    allocations: 'P2,2000.00',
  );
  b.charge(debt, '100.00');
  return (b, debt, schedule);
}

/// Saves what's left, one step at a time, as `saveDebtReversal` does.
List<String> reverse(
  Book b,
  String debt,
  Map<String, String> ids, {
  String reason = 'Added by mistake',
  int? stopAfter,
}) {
  final saved = <String>[];
  for (var step = 0; step < 32; step++) {
    final left = debtReversalCommands(b.s, debt, reason: reason, ids: ids);
    if (left.isEmpty || stopAfter == saved.length) break;
    b.s = applyFinancialPlan(b.s, planLocal(b.s, left.first));
    saved.add(left.first.id);
  }
  return saved;
}

void main() {
  test('a debt lists what depends on it, each before what it depends on', () {
    final (b, debt, schedule) = phone();
    final d = currentDebt(b.s, debt)!;
    final list = debtDependents(b.s, d);
    expect(
      [for (final r in list) financeType(r)],
      ['debtAdjustment', 'debtPayment', 'debtPayment', 'debtSchedule'],
    );
    // Payments newest first, then the schedule they're logged against.
    expect(list[1].date, '2026-09-30');
    expect(list[2].date, '2026-08-30');
    expect(list.last.actionId, schedule);
    expect(
      [for (final r in list) dependentKind(r)],
      ['Lender charge or waiver', 'Payment', 'Payment', 'Payment schedule'],
    );
    // Its record page says so, in place of "Reverse those first".
    final can = recordActions(b.s, d);
    expect(can.reverseWithDependents, isTrue);
    expect(can.blocked, isNull);
    expect(can.reverse, isFalse);
  });

  test('they are reversed together, the debt last, and the payments come '
      'back to the account in my records', () {
    final (b, debt, _) = phone();
    final before = cash(b);
    expect(b.of(debt).outstanding, php('2100.00'));
    final effect = debtReversalEffect(
      b.s,
      currentDebt(b.s, debt)!,
      debtDependents(b.s, currentDebt(b.s, debt)!),
    );
    expect(effect.owed, php('2100.00'));
    expect(effect.accounts, {b.account: php('4000.00')});

    final ids = <String, String>{};
    final saved = reverse(b, debt, ids);
    expect(saved, hasLength(5));
    expect(currentDebt(b.s, debt), isNull);
    expect(b.progress.where((d) => d.debt.actionId == debt), isEmpty);
    expect(cash(b), before + php('4000.00'));
    // Append-only: every record keeps its versions, the reversal on top.
    final reversals = b.s.revisions.where((r) => r.change == 'reverse');
    expect(reversals, hasLength(5));
    expect(
      reversals.every((r) => r.values['reason'] == 'Added by mistake'),
      isTrue,
    );
  });

  test('a retry carries on where it stopped and never reverses twice', () {
    final (b, debt, _) = phone();
    final ids = <String, String>{};
    final first = reverse(b, debt, ids, stopAfter: 2);
    expect(first, hasLength(2));
    final rest = reverse(b, debt, ids);
    expect(rest, hasLength(3));
    expect({...first, ...rest}, hasLength(5));
    expect(reverse(b, debt, ids), isEmpty);
    expect(b.s.revisions.where((r) => r.change == 'reverse'), hasLength(5));
  });

  test('a refused step saves nothing', () {
    final (b, debt, _) = phone();
    final version = b.s.version;
    // No reason: the rules refuse the first reversal, before any is saved.
    expect(
      () => debtReversalCommands(b.s, debt, reason: '', ids: {}),
      throwsA(isA<LocalRuleException>()),
    );
    expect(b.s.version, version);
    expect(currentDebt(b.s, debt), isNotNull);
  });

  test('a payoff is reversed first, so what is left still adds up', () {
    final b = Book();
    final debt = b.debt('Car', '3000.00');
    b.pay(debt, '1000.00', date: '2026-09-10');
    b.payoff(debt, '2000.00');
    final list = debtDependents(b.s, currentDebt(b.s, debt)!);
    expect(financeType(list.first), 'debtPayoff');
    reverse(b, debt, {});
    expect(currentDebt(b.s, debt), isNull);
  });

  test('a debt nothing names is reversed on its own, as before', () {
    final b = Book();
    final debt = b.debt('Loan', '500.00');
    final d = currentDebt(b.s, debt)!;
    expect(debtDependents(b.s, d), isEmpty);
    final can = recordActions(b.s, d);
    expect(can.reverseWithDependents, isFalse);
    expect(can.reverse, isTrue);
  });

  group('the forecast leaves debt payments out and says how much', () {
    test('unpaid payments due by its last day, overdue included', () {
      final (b, debt, _) = phone();
      // P3 is due 30 Nov; on 30 Oct a 30-day forecast ends 29 Nov.
      expect(debtDueThrough(b.s, '2026-11-29', today: today), BigInt.zero);
      expect(debtDueThrough(b.s, '2026-11-30', today: today), php('2000.00'));
      // An overdue payment on another debt counts too.
      final late = b.debt('Late', '500.00');
      b.schedule(late, 'L1,2026-10-01,500.00');
      expect(debtDueThrough(b.s, '2026-11-29', today: today), php('500.00'));
      expect(
        debtNotIncluded(php('500.00'), (v) => '₱${phpDecimal(v)}'),
        'Debt payments not included · ₱500.00 due',
      );
      expect(debtNotIncluded(BigInt.zero, (v) => '$v'), isNull);
      // Reversed with its debt, it counts nothing.
      reverse(b, debt, {});
      expect(debtDueThrough(b.s, '2026-11-30', today: today), php('500.00'));
    });

    test('a debt closed by a payoff counts nothing', () {
      final b = Book();
      final debt = b.debt('Car', '3000.00');
      b.schedule(debt, 'C1,2026-11-05,3000.00');
      expect(debtDueThrough(b.s, '2026-11-29', today: today), php('3000.00'));
      b.payoff(debt, '3000.00');
      expect(debtDueThrough(b.s, '2026-11-29', today: today), BigInt.zero);
    });
  });
}
