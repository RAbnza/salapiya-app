import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/connected/financial_contract.dart';
import 'package:salapiya/local/finance_domain.dart';
import 'package:salapiya/local/local_profiles.dart';

import 'local_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late LocalFixture f;
  setUp(() async {
    f = await LocalFixture.open();
  });
  tearDown(() => f.close());
  test('monthly last-valid-day, skip, leap year, historical counts and selected weekdays are exact', () {
    final rule = {
      'start': '2024-01-31',
      'frequency': 'monthly',
      'interval': '1',
      'monthDay': '31',
      'monthPolicy': 'last_valid_day',
      'timezone': 'America/New_York',
      'count': '',
    };
    expect(recurringDates(rule, '2024-01-01', '2024-04-30'), [
      '2024-01-31',
      '2024-02-29',
      '2024-03-31',
      '2024-04-30',
    ]);
    expect(
      recurringDates(
        {...rule, 'monthPolicy': 'skip'},
        '2024-02-01',
        '2024-04-30',
      ),
      ['2024-03-31'],
    );
    expect(
      recurringDates({...rule, 'count': '2'}, '2024-03-01', '2024-04-30'),
      isEmpty,
    );
    expect(
      recurringDates(
        {
          ...rule,
          'start': '2024-01-03',
          'frequency': 'weekly',
          'weekdays': '1,5',
          'interval': '2',
        },
        '2024-01-01',
        '2024-01-31',
      ),
      ['2024-01-05', '2024-01-15', '2024-01-19', '2024-01-29'],
    );
    expect(
      () => recurringDates(
        {...rule, 'timezone': 'Invented/Zone'},
        '2024-01-01',
        '2024-02-01',
      ),
      throwsA(isA<LocalRuleException>()),
    );
  });
  test('partial actual links, exact reversal and correction dependencies never post planning money', () async {
    final account = await f.account('Wallet', '1000.00');
    final actual = await f.post('expense', {
      'name': 'Actual utility',
      'amount': '100.00',
      'account': account,
      'category': 'category-bills',
    });
    final rule = await f.post('recurrence', {
      'name': 'Utility',
      'amount': '200.00',
      'recurringKind': 'bill',
      'frequency': 'monthly',
      'interval': '1',
      'start': '2026-10-21',
      'monthDay': '21',
      'monthPolicy': 'last_valid_day',
      'timezone': 'Asia/Manila',
      'status': 'active',
      'account': account,
      'category': 'category-bills',
    });
    await f.post('recurrenceGenerate', {
      'name': 'Explicit generation',
      'rule': rule,
      'from': '2026-10-21',
      'through': '2026-11-21',
    });
    final link = await f.post('recurrenceLink', {
      'name': 'Partial evidence',
      'rule': rule,
      'logicalDate': '2026-10-21',
      'actual': actual,
      'amount': '100.00',
    });
    expect((await f.store.snapshot()).balance(account), BigInt.from(90000));
    await expectLater(
      f.post('reversal', {
        'source': actual,
        'sourceVersion': '1',
        'reason': 'Dependent link',
      }),
      throwsA(isA<LocalRuleException>()),
    );
    await f.post('recurrenceUnlink', {
      'name': 'Reverse exact link',
      'link': link,
      'reason': 'Wrong planned occurrence',
    });
    await f.post('reversal', {
      'source': actual,
      'sourceVersion': '1',
      'reason': 'Now unlinked',
    });
    expect((await f.store.snapshot()).balance(account), BigInt.from(100000));
    await f.store.integrity();
  });
  test('budget zero, adjacency, archived overlap, net/gross and refunds use economic dates', () async {
    final account = await f.account('Wallet', '1000.00');
    final budget = await f.post('budget', {
      'name': 'Food October',
      'amount': '0.00',
      'category': 'category-food',
      'start': '2026-10-01',
      'endExclusive': '2026-11-01',
      'basis': 'net',
      'status': 'active',
    });
    final expense = await f.post('expense', {
      'name': 'Food',
      'amount': '100.00',
      'account': account,
      'category': 'category-food',
    });
    await f.post('refund', {
      'source': expense,
      'sourceVersion': '1',
      'amount': '25.00',
      'account': account,
      'refundCategory': 'category-food',
      'reason': 'Returned',
    });
    var s = await f.store.snapshot();
    expect(budgetSpending(s, s.revision(budget)), BigInt.from(7500));
    final archived = await f.post('financeCorrection', {
      'replace': budget,
      'replaceVersion': '1',
      'reason': 'Retain old period',
      'status': 'archived',
      'basis': 'gross',
    });
    s = await f.store.snapshot();
    expect(budgetSpending(s, s.revision(archived)), BigInt.from(10000));
    await expectLater(
      f.post('budget', {
        'name': 'Overlap',
        'amount': '100.00',
        'category': 'category-food',
        'start': '2026-10-31',
        'endExclusive': '2026-11-30',
        'basis': 'net',
        'status': 'active',
      }),
      throwsA(isA<LocalRuleException>()),
    );
    await f.post('budget', {
      'name': 'Adjacent',
      'amount': '100.00',
      'category': 'category-food',
      'start': '2026-11-01',
      'endExclusive': '2026-12-01',
      'basis': 'net',
      'status': 'active',
    });
  });
  test('shared savings reservations show supported ranges after real spending; future cash is excluded', () async {
    final account = await f.account('Wallet', '1000.00');
    final a = await f.post('savingsGoal', {
          'name': 'A',
          'amount': '600.00',
          'status': 'active',
        }),
        b = await f.post('savingsGoal', {
          'name': 'B',
          'amount': '400.00',
          'status': 'active',
        });
    await f.post('reservation', {
      'name': 'Reserve A',
      'goal': a,
      'account': account,
      'amount': '600.00',
    });
    await f.post('reservation', {
      'name': 'Reserve B',
      'goal': b,
      'account': account,
      'amount': '400.00',
    });
    await f.post('expense', {
      'name': 'Actual spend',
      'account': account,
      'amount': '500.00',
      'category': 'category-food',
    });
    var s = await f.store.snapshot();
    expect(s.balance(account), BigInt.from(50000));
    expect(supportedSavings(s, a, '2026-10-21'), (
      BigInt.from(10000),
      BigInt.from(50000),
    ));
    expect(supportedSavings(s, b, '2026-10-21'), (
      BigInt.zero,
      BigInt.from(40000),
    ));
    await expectLater(
      f.post('reservation', {
        'name': 'Unsupported increase',
        'goal': a,
        'account': account,
        'amount': '700.00',
      }),
      throwsA(isA<LocalRuleException>()),
    );
    await f.post('reservation', {
      'name': 'Release while underfunded',
      'goal': a,
      'account': account,
      'amount': '0.00',
    });
    await f.post('income', {
      'name': 'Future income',
      'account': account,
      'amount': '10000.00',
      'date': '2027-01-01',
      'category': 'category-income',
      'incomeClass': 'earned',
    });
    s = await f.store.snapshot();
    expect(eligibleSavings(s, account, '2026-10-21'), BigInt.from(50000));
    expect(savingsReserved(s), BigInt.from(40000));
    await f.store.integrity();
  });
  test('repeating budgets: periods, spans, edits from a period, one period’s own limit, no rollover, and the PostgreSQL parity fixture', () async {
    final g = await LocalFixture.open(
      owner: '60000000-0000-4000-8000-000000000000',
    );
    addTearDown(g.close);
    final commands = <Map<String, dynamic>>[];
    final refused = <Map<String, dynamic>>[];
    var serial = 0;
    String nextId() =>
        '60000000-0000-4000-8000-${(++serial).toString().padLeft(12, '0')}';
    Future<String> post(String kind, Map<String, String> values) async {
      final c = await g.command(kind, values, id: nextId()),
          snap = await g.store.snapshot();
      commands.add({
        'id': c.id,
        'payload': c.payload,
        'plan': financialPlanJson(planLocal(snap, c)),
      });
      await g.store.commit(c, recordedAt: '2026-10-26T00:00:00.000Z');
      return c.id;
    }

    Map<String, String> series(
      String name,
      String category,
      String start, {
      String amount = '4500.00',
      String repeat = 'monthly',
      String day = '',
      String dayA = '',
      String dayB = '',
      String weekday = '',
      String days = '',
      String end = '',
      String? from,
    }) => {
      'name': name,
      'category': 'category-$category',
      'amount': amount,
      'basis': 'net',
      'status': 'active',
      'start': start,
      'from': from ?? start,
      'repeat': repeat,
      'day': day,
      'dayA': dayA,
      'dayB': dayB,
      'weekday': weekday,
      'days': days,
      'end': end,
    };
    List<(String, String, String)> periods(
      LocalSnapshot s,
      String id,
      String through,
    ) => [
      for (final p in budgetPeriods(s, id, through))
        (p.start, p.endExclusive, phpDecimal(p.limit)),
    ];

    final account = await post('account', {
      'name': 'Wallet',
      'kind': 'Cash',
      'cutoff': '2026-01-01',
      'amount': '20000.00',
    });
    final food = await post(
      'budgetSeries',
      series(
        'Food allowance',
        'food',
        '2026-01-31',
        repeat: 'twiceMonthly',
        dayA: '15',
        dayB: '31',
      ),
    );
    final transport = await post(
      'budgetSeries',
      series(
        'Transport',
        'transport',
        '2024-01-31',
        amount: '2000.00',
        day: '31',
      ),
    );
    final fees = await post(
      'budgetSeries',
      series(
        'Fees each week',
        'fees',
        '2026-10-14',
        amount: '100.00',
        repeat: 'weekly',
        weekday: '1',
      ),
    );
    final bills = await post(
      'budgetSeries',
      series(
        'Bills every ten days',
        'bills',
        '2026-10-01',
        amount: '0.00',
        repeat: 'everyDays',
        days: '10',
        end: '2026-11-15',
      ),
    );
    await post('budget', {
      'name': 'Groceries October',
      'amount': '7000.00',
      'category': 'category-groceries',
      'start': '2026-10-01',
      'endExclusive': '2026-11-01',
      'basis': 'net',
      'status': 'active',
    });
    var s = await g.store.snapshot();
    // Monthly on the 31st uses the last valid day, leap February included.
    expect(periods(s, transport, '2024-05-01'), [
      ('2024-01-31', '2024-02-29', '2000.00'),
      ('2024-02-29', '2024-03-31', '2000.00'),
      ('2024-03-31', '2024-04-30', '2000.00'),
      ('2024-04-30', '2024-05-31', '2000.00'),
    ]);
    // Twice a month, on the 15th and the last day.
    expect(periods(s, food, '2026-03-31'), [
      ('2026-01-31', '2026-02-15', '4500.00'),
      ('2026-02-15', '2026-02-28', '4500.00'),
      ('2026-02-28', '2026-03-15', '4500.00'),
      ('2026-03-15', '2026-03-31', '4500.00'),
      ('2026-03-31', '2026-04-15', '4500.00'),
    ]);
    // Weekly from Monday: a short first period, then whole weeks.
    expect(periods(s, fees, '2026-10-27'), [
      ('2026-10-14', '2026-10-19', '100.00'),
      ('2026-10-19', '2026-10-26', '100.00'),
      ('2026-10-26', '2026-11-02', '100.00'),
    ]);
    // Every ten days, cut at its last day.
    expect(periods(s, bills, '2027-01-01'), [
      ('2026-10-01', '2026-10-11', '0.00'),
      ('2026-10-11', '2026-10-21', '0.00'),
      ('2026-10-21', '2026-10-31', '0.00'),
      ('2026-10-31', '2026-11-10', '0.00'),
      ('2026-11-10', '2026-11-16', '0.00'),
    ]);

    // A new limit from this period: earlier periods keep the old one.
    final raised = await post('financeCorrection', {
      'replace': food,
      'replaceVersion': '1',
      'reason': 'Prices went up',
      'amount': '5000.00',
      'from': '2026-10-15',
    });
    // A new pattern from the next period.
    final monthly = await post('financeCorrection', {
      'replace': raised,
      'replaceVersion': '2',
      'reason': 'Paid monthly now',
      'repeat': 'monthly',
      'day': '1',
      'dayA': '',
      'dayB': '',
      'from': '2026-10-31',
    });
    // One period's own limit, then changed again.
    final own = await post('budgetPeriod', {
      'name': 'Food allowance · 15 Oct',
      'series': food,
      'periodStart': '2026-10-15',
      'amount': '4800.00',
      'reason': 'Birthday dinner',
    });
    await post('financeCorrection', {
      'replace': own,
      'replaceVersion': '1',
      'reason': 'A bit more',
      'amount': '4900.00',
    });
    // A period's own limit can be taken back; it returns to the budget's.
    final weekOwn = await post('budgetPeriod', {
      'name': 'Fees each week · 19 Oct',
      'series': fees,
      'periodStart': '2026-10-19',
      'amount': '250.00',
      'reason': 'Annual fee week',
    });
    await post('financeReversal', {
      'replace': weekOwn,
      'replaceVersion': '1',
      'reason': 'Not needed',
    });
    // Stop repeating: it ends with the current period.
    await post('financeCorrection', {
      'replace': fees,
      'replaceVersion': '1',
      'reason': 'No more weekly fees',
      'end': '2026-10-25',
    });
    final archived = await post('financeCorrection', {
      'replace': transport,
      'replaceVersion': '1',
      'reason': 'Not tracking this',
      'status': 'archived',
    });
    await post('expense', {
      'name': 'Lunch',
      'amount': '300.00',
      'account': account,
      'category': 'category-food',
    });
    await post('expense', {
      'name': 'Dinner last period',
      'amount': '4600.00',
      'account': account,
      'category': 'category-food',
      'date': '2026-10-10',
    });

    s = await g.store.snapshot();
    expect(periods(s, food, '2026-12-01').skip(16), [
      ('2026-09-30', '2026-10-15', '4500.00'),
      ('2026-10-15', '2026-10-31', '4900.00'),
      ('2026-10-31', '2026-11-01', '5000.00'),
      ('2026-11-01', '2026-12-01', '5000.00'),
      ('2026-12-01', '2027-01-01', '5000.00'),
    ]);
    expect(periods(s, fees, '2026-12-01'), [
      ('2026-10-14', '2026-10-19', '100.00'),
      ('2026-10-19', '2026-10-26', '100.00'),
    ]);
    // An archived budget keeps its periods and its version's `from`.
    expect(s.revision(archived).values['from'], '2024-01-31');
    expect(periods(s, transport, '2024-03-01'), hasLength(2));
    // No rollover: ₱4,600 against ₱4,500 last period leaves this one alone.
    final foodNow = budgetPeriods(s, food, '2026-10-21').last;
    final foodBefore = budgetPeriods(s, food, '2026-10-14').last;
    BigInt spent(BudgetPeriod p) =>
        periodSpending(s, 'category-food', p.start, p.endExclusive, p.basis);
    expect(spent(foodBefore), BigInt.from(460000));
    expect(foodBefore.limit, BigInt.from(450000));
    expect(spent(foodNow), BigInt.from(30000));
    expect(foodNow.limit, BigInt.from(490000));
    expect(foodNow.own, isNotNull);

    Future<void> refuse(
      String why,
      String kind,
      Map<String, String> values,
    ) async {
      // What the message has to say, so a refusal for another reason fails.
      const says = {
        'a one-off budget inside a repeating span': 'repeating budget, “Food',
        'a second repeating budget for the category': 'budget, “Food allow',
        'a repeating budget over a one-off one': 'budget, “Groceries Oct',
        'an archived repeating budget still holds its span':
            'budget, “Transport”',
        'twice a month needs the earlier day first': 'how this budget repeats',
        'a pattern keeps only its own fields': 'how this budget repeats',
        'every N days stops at 366': 'how this budget repeats',
        'a new one starts on its first day': 'starts on its first day',
        'a new pattern can’t start in this period': 'new repeat pattern',
        'a change starts with this period or the next':
            'this period or the next',
        'it can’t stop before the current period ends':
            'after the current period',
        'the category is fixed': 'keeps its category',
        'a stale version': 'Open its current version',
        'a repeating budget is archived, not reversed': 'its own actions',
        'a period that isn’t one': 'isn’t part of this budget',
        'a period that already has its own limit': 'already has its own limit',
        'one period’s limit needs a reason': 'required',
        'a stopped budget can’t be changed': 'stopped repeating',
      };
      final c = await g.command(kind, values, id: nextId());
      await expectLater(
        g.store.commit(c),
        throwsA(
          isA<LocalRuleException>().having(
            (e) => e.message,
            'message',
            contains(says[why]!),
          ),
        ),
        reason: why,
      );
      refused.add({'why': why, 'id': c.id, 'payload': c.payload});
    }

    await refuse('a one-off budget inside a repeating span', 'budget', {
      'name': 'Food November',
      'amount': '100.00',
      'category': 'category-food',
      'start': '2026-11-01',
      'endExclusive': '2026-12-01',
      'basis': 'net',
      'status': 'active',
    });
    await refuse(
      'a second repeating budget for the category',
      'budgetSeries',
      series('Food again', 'food', '2027-01-01', day: '1'),
    );
    await refuse(
      'a repeating budget over a one-off one',
      'budgetSeries',
      series('Groceries', 'groceries', '2026-10-15', day: '15'),
    );
    await refuse(
      'an archived repeating budget still holds its span',
      'budgetSeries',
      series('Transport again', 'transport', '2026-11-01', day: '1'),
    );
    await refuse(
      'twice a month needs the earlier day first',
      'budgetSeries',
      series(
        'Other',
        'other',
        '2026-11-01',
        repeat: 'twiceMonthly',
        dayA: '31',
        dayB: '15',
      ),
    );
    await refuse(
      'a pattern keeps only its own fields',
      'budgetSeries',
      series('Other', 'other', '2026-11-01', day: '1', dayA: '15'),
    );
    await refuse(
      'every N days stops at 366',
      'budgetSeries',
      series('Other', 'other', '2026-11-01', repeat: 'everyDays', days: '367'),
    );
    await refuse(
      'a new one starts on its first day',
      'budgetSeries',
      series('Other', 'other', '2026-11-01', day: '1', from: '2026-12-01'),
    );
    await refuse(
      'a new pattern can’t start in this period',
      'financeCorrection',
      {
        'replace': monthly,
        'replaceVersion': '3',
        'reason': 'Too early',
        'repeat': 'weekly',
        'day': '',
        'weekday': '5',
        'from': '2026-10-15',
      },
    );
    await refuse(
      'a change starts with this period or the next',
      'financeCorrection',
      {
        'replace': monthly,
        'replaceVersion': '3',
        'reason': 'Too late',
        'amount': '6000.00',
        'from': '2026-11-15',
      },
    );
    await refuse(
      'it can’t stop before the current period ends',
      'financeCorrection',
      {
        'replace': monthly,
        'replaceVersion': '3',
        'reason': 'Cut short',
        'end': '2026-10-20',
      },
    );
    await refuse('the category is fixed', 'financeCorrection', {
      'replace': monthly,
      'replaceVersion': '3',
      'reason': 'Other category',
      'category': 'category-other',
    });
    await refuse('a stale version', 'financeCorrection', {
      'replace': monthly,
      'replaceVersion': '2',
      'reason': 'Stale',
      'status': 'archived',
    });
    await refuse(
      'a repeating budget is archived, not reversed',
      'financeReversal',
      {'replace': monthly, 'replaceVersion': '3', 'reason': 'Remove it'},
    );
    await refuse('a period that isn’t one', 'budgetPeriod', {
      'name': 'Food allowance · 16 Oct',
      'series': food,
      'periodStart': '2026-10-16',
      'amount': '1.00',
      'reason': 'Wrong day',
    });
    await refuse('a period that already has its own limit', 'budgetPeriod', {
      'name': 'Food allowance · 15 Oct',
      'series': food,
      'periodStart': '2026-10-15',
      'amount': '1.00',
      'reason': 'Twice',
    });
    await refuse('one period’s limit needs a reason', 'budgetPeriod', {
      'name': 'Food allowance · 1 Nov',
      'series': food,
      'periodStart': '2026-11-01',
      'amount': '1.00',
      'reason': ' ',
    });
    await refuse('a stopped budget can’t be changed', 'financeCorrection', {
      'replace': bills,
      'replaceVersion': '1',
      'reason': 'After it ended',
      'amount': '50.00',
      'from': '2026-11-10',
      'date': '2026-12-01',
    });

    // A backup carries the commands, and restoring replays them.
    final recovery = await Directory.systemTemp.createTemp('salapiya-p8-');
    addTearDown(() => recovery.delete(recursive: true));
    final restored = await LocalProfiles(
      recovery,
      MemoryProfileVault(),
    ).restore(await LocalBackup.capture(g.store));
    addTearDown(restored.close);
    final again = await restored.snapshot();
    expect(again.revisions.map((r) => r.id), s.revisions.map((r) => r.id));
    expect(periods(again, food, '2026-12-01'), periods(s, food, '2026-12-01'));
    await g.store.integrity();

    final fixture = {
      'profile': g.store.owner,
      'commands': commands,
      'refused': refused,
      'periods': [
        for (final (id, through) in [
          (food, '2026-12-15'),
          (transport, '2024-05-01'),
          (fees, '2026-11-30'),
          (bills, '2027-01-01'),
        ])
          {
            'series': id,
            'through': through,
            'periods': [
              for (final p in budgetPeriods(s, id, through))
                {'start': p.start, 'end': p.endExclusive, 'terms': p.terms.id},
            ],
          },
      ],
    };
    final file = File('../../contracts/salapiya/p8_budget_series.json');
    if (const bool.fromEnvironment('P4_WRITE_FIXTURES')) {
      await file.writeAsString(
        '${const JsonEncoder.withIndent('  ').convert(fixture)}\n',
      );
    } else {
      expect(jsonDecode(await file.readAsString()), fixture);
    }
  });
}
