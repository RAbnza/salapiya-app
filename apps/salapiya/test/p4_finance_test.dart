import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/local/finance_domain.dart';
import 'package:salapiya/local/local_profiles.dart';
import 'package:salapiya/connected/financial_contract.dart';

import 'local_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late LocalFixture f;
  setUp(() async {
    f = await LocalFixture.open(owner: '40000000-0000-4000-8000-000000000000');
  });
  tearDown(() => f.close());
  Future<String> card() => f.post('creditCard', {
    'name': 'Synthetic card',
    'issuer': 'Synthetic issuer',
    'amount': '0.00',
    'limit': '10000.00',
  });
  Future<String> purchase(String card, [String amount = '1200.00']) =>
      f.post('cardPurchase', {
        'name': 'Shared dinner',
        'card': card,
        'amount': amount,
        'postingDate': '2026-10-22',
        'category': 'category-food',
      });
  test('card spending, repayments, refund and credit remain separate from liquid cash', () async {
    final account = await f.account('Wallet', '5000.00'), id = await card();
    final buy = await purchase(id);
    var s = await f.store.snapshot();
    expect(s.balance(account), BigInt.from(500000));
    expect(
      financeBalance(s, 'card_liability', 'card', id),
      BigInt.from(-120000),
    );
    final payment = await f.command('cardPayment', {
      'name': 'Payment',
      'card': id,
      'account': account,
      'amount': '1500.00',
    });
    await f.store.commit(payment);
    await f.store.commit(payment);
    await f.post('cardRefund', {
      'name': 'Partial refund',
      'card': id,
      'purchase': buy,
      'amount': '100.00',
      'category': 'category-food',
      'reason': 'Provider refund',
    });
    s = await f.store.snapshot();
    expect(s.balance(account), BigInt.from(350000));
    expect(financeBalance(s, 'card_liability', 'card', id), BigInt.from(40000));
    expect(
      sumMinor(
        s.current
            .expand((r) => r.postings)
            .where((p) => p.ledger == 'expense')
            .map((p) => p.amount),
      ),
      BigInt.from(110000),
    );
    await f.store.integrity();
  });
  test('provider statements and allocations never post and enforce shared capacities', () async {
    final account = await f.account('Wallet', '5000.00'), id = await card();
    await purchase(id);
    final statement = await f.post('statement', {
      'name': 'October',
      'card': id,
      'start': '2026-10-01',
      'end': '2026-10-21',
      'issued': '2026-10-21',
      'due': '2026-11-10',
      'amount': '1200.00',
      'minimum': '100.00',
      'reference': 'Synthetic statement',
      'verified': 'true',
    });
    final payment = await f.post('cardPayment', {
      'name': 'Partial',
      'card': id,
      'account': account,
      'amount': '500.00',
    });
    final allocation = {
      'name': 'Confirmed coverage',
      'card': id,
      'statement': statement,
      'payment': payment,
      'amount': '300.00',
      'verified': 'true',
    };
    await f.post('cardAllocation', allocation);
    await expectLater(
      f.post('cardAllocation', allocation),
      throwsA(isA<LocalRuleException>()),
    );
    expect((await f.store.snapshot()).revision(statement).postings, isEmpty);
    final correction = await f.command('financeCorrection', {
      'replace': statement,
      'replaceVersion': '1',
      'reason': 'Provider correction',
      'amount': '1300.00',
    });
    await expectLater(
      f.store.commit(correction),
      throwsA(isA<LocalRuleException>()),
    );
    await f.store.integrity();
  });
  test(
    'installments retain explicit schedule evidence without another expense',
    () async {
      final id = await card(), buy = await purchase(id);
      final plan = await f.post('installment', {
        'name': 'Three installments',
        'card': id,
        'purchase': buy,
        'schedule': 'one,2026-11-01,400.00\ntwo,2026-12-01,400.00\nthree,2027-01-01,400.00',
        'principal': '1200.00',
        'interest': '0.00',
        'fee': '0.00',
        'reference': 'Confirmed plan',
        'verified': 'true',
      });
      expect((await f.store.snapshot()).revision(plan).postings, isEmpty);
      expect(
        financeSchedule('leap,2028-02-29,1.01').single.amount,
        BigInt.from(101),
      );
      expect(
        () => financeSchedule('bad,2026-02-30,1.00'),
        throwsFormatException,
      );
      await expectLater(
        f.post('financeReversal', {
          'replace': buy,
          'replaceVersion': '1',
          'reason': 'Dependent plan',
        }),
        throwsA(isA<LocalRuleException>()),
      );
    },
  );
  test('failed card write rolls back all evidence; authorization and stale/foreign sources fail closed', () async {
    final id = await card();
    final command = await f.command('cardPurchase', {
      'name': 'Interrupted',
      'card': id,
      'amount': '1.00',
      'postingDate': '2026-10-21',
      'category': 'category-food',
    });
    await expectLater(
      f.store.commit(command, interrupt: true),
      throwsStateError,
    );
    expect(await f.store.hasReceipt(command.id), false);
    await f.store.commit(command);
    await expectLater(
      f.post('cardRefund', {
        'name': 'Foreign',
        'card': newLocalId(),
        'purchase': command.id,
        'amount': '0.01',
        'category': 'category-food',
        'reason': 'Invalid',
      }),
      throwsA(isA<LocalRuleException>()),
    );
    final auth = await f.post('cardAuthorization', {
      'name': 'Pending',
      'card': id,
      'amount': '100.00',
      'reference': 'auth-1',
    });
    expect((await f.store.snapshot()).revision(auth).postings, isEmpty);
  });
  test('export the same canonical card command plans for independent PostgreSQL parity', () async {
    final commands = <Map<String, dynamic>>[];
    Future<String> post(String kind, Map<String, String> values) async {
      final c = await f.command(
            kind,
            {'date': '2026-10-21', ...values},
            id: '40000000-0000-4000-8000-${(commands.length + 1).toString().padLeft(12, '0')}',
          ),
          snap = await f.store.snapshot();
      final plan = planLocal(snap, c);
      commands.add({
        'id': c.id,
        'payload': c.payload,
        'plan': financialPlanJson(plan),
      });
      await f.store.commit(c, recordedAt: '2026-10-26T00:00:00.000Z');
      return c.id;
    }

    final account = await post('account', {
      'name': 'Parity wallet',
      'kind': 'Cash',
      'cutoff': '2026-10-01',
      'amount': '10000.00',
    });
    final id = await post('creditCard', {
      'name': 'Parity card',
      'issuer': 'Test',
      'amount': '200.00',
      'limit': '10000.00',
    });
    final buy = await post('expense', {
      'name': 'Card through expense',
      'funding': 'card',
      'card': id,
      'amount': '1200.00',
      'postingDate': '2026-10-23',
      'category': 'category-food',
    });
    final statement = await post('statement', {
      'name': 'October',
      'card': id,
      'start': '2026-10-01',
      'end': '2026-10-21',
      'issued': '2026-10-21',
      'due': '2026-11-10',
      'amount': '1400.00',
      'minimum': '100.00',
      'reference': 'fixture',
      'verified': 'true',
    });
    final payment = await post('cardPayment', {
      'name': 'Repayment',
      'card': id,
      'account': account,
      'amount': '500.00',
    });
    final allocation = await post('cardAllocation', {
      'name': 'Allocated',
      'card': id,
      'payment': payment,
      'statement': statement,
      'amount': '500.00',
      'verified': 'true',
    });
    final plan = await post('installment', {
      'name': 'Plan',
      'card': id,
      'purchase': buy,
      'schedule': 'one,2026-11-10,400.00\ntwo,2026-12-10,800.00',
      'reference': 'provider',
      'verified': 'true',
    });
    await post('installmentApplication', {
      'name': 'Applied',
      'card': id,
      'plan': plan,
      'row': 'one',
      'payment': allocation,
      'amount': '400.00',
      'verified': 'true',
    });
    await post('cardFee', {
      'name': 'Fee',
      'card': id,
      'amount': '10.01',
      'postingDate': '2026-10-22',
      'category': 'category-fees',
    });
    await post('cardInterest', {
      'name': 'Interest',
      'card': id,
      'amount': '20.02',
      'postingDate': '2026-10-22',
      'category': 'category-fees',
    });
    await post('cardRefund', {
      'name': 'Refund',
      'card': id,
      'purchase': buy,
      'amount': '100.01',
      'category': 'category-food',
      'reason': 'Partial return',
    });
    await post('cardAuthorization', {
      'name': 'Pending',
      'card': id,
      'amount': '200.00',
      'reference': 'auth-1',
    });
    final imported = await post('debtImport', {
      'name': 'Imported provider debt',
      'lender': 'Synthetic lender',
      'debtType': 'installment_loan',
      'amount': '6400.00',
      'principal': '',
    });
    final schedule = await post('debtSchedule', {
      'name': 'Known provider schedule',
      'debt': imported,
      'schedule': 'first,2026-11-01,3200.00,1000.00\nsecond,2026-12-01,3200.00',
      'verified': 'true',
      'reference': 'schedule',
    });
    final unresolved = await post('debtPayment', {
      'name': 'Unknown breakdown',
      'debt': imported,
      'account': account,
      'amount': '1000.00',
      'externalFee': '0.00',
      'reduction': '0.00',
      'interest': '0.00',
      'fee': '0.00',
      'clearing': '1000.00',
      'certainty': 'unresolved',
      'allocations': '',
      'unapplied': '1000.00',
    });
    await post('debtClassification', {
      'name': 'Provider classified payment',
      'debt': imported,
      'payment': unresolved,
      'reduction': '900.00',
      'interest': '100.00',
      'fee': '0.00',
      'interestCategory': 'category-fees',
      'reason': 'Provider breakdown received',
    });
    await post('debtPayment', {
      'name': 'Partial installment',
      'debt': imported,
      'account': account,
      'amount': '100.00',
      'externalFee': '0.00',
      'reduction': '100.00',
      'interest': '0.00',
      'fee': '0.00',
      'clearing': '0.00',
      'certainty': 'confirmed_total',
      'scheduleSource': schedule,
      'allocations': 'first,100.00',
      'unapplied': '0.00',
    });
    await post('financeCorrection', {
      'replace': schedule,
      'replaceVersion': '1',
      'reason': 'Retain allocation mapping under revised due dates',
      'schedule': 'first,2026-11-05,3200.00,1000.00\nsecond,2026-12-05,3200.00',
    });
    await post('debtPayoff', {
      'name': 'Confirmed early payoff',
      'debt': imported,
      'account': account,
      'amount': '5000.00',
      'providerPayoff': '5000.00',
      'reduction': '5000.00',
      'interest': '0.00',
      'fee': '0.00',
      'waiver': '400.00',
      'waiverBasis': 'imported_unknown',
      'avoided': '200.00',
      'verified': 'true',
      'reference': 'payoff',
      'reason': 'Provider closes obligation',
    });
    await post('borrowing', {
      'name': 'Net proceeds',
      'lender': 'Synthetic lender',
      'debtType': 'personal_loan',
      'amount': '10000.00',
      'principal': '10000.00',
      'fundingUse': 'cash',
      'account': account,
      'withheld': '200.00',
      'financedFee': '0.00',
      'feeCategory': 'category-fees',
    });
    await post('budget', {
      'name': 'October food allowance',
      'amount': '0.00',
      'category': 'category-food',
      'start': '2026-10-01',
      'endExclusive': '2026-11-01',
      'basis': 'net',
      'status': 'active',
    });
    final goalA = await post('savingsGoal', {
      'name': 'Safety buffer',
      'amount': '6000.00',
      'status': 'active',
    });
    final goalB = await post('savingsGoal', {
      'name': 'Equipment',
      'amount': '4000.00',
      'status': 'active',
    });
    await post('reservation', {
      'name': 'Reserve buffer',
      'goal': goalA,
      'account': account,
      'amount': '6000.00',
    });
    await post('reservation', {
      'name': 'Reserve equipment',
      'goal': goalB,
      'account': account,
      'amount': '4000.00',
    });
    await post('savingsReallocation', {
      'name': 'Explicit reallocation',
      'fromGoal': goalA,
      'fromAccount': account,
      'goal': goalB,
      'account': account,
      'amount': '1000.00',
    });
    await post('financeCorrection', {
      'replace': goalA,
      'replaceVersion': '1',
      'reason': 'Explicit management completion',
      'status': 'completed',
    });
    await post('reservation', {
      'name': 'Release part of completed goal',
      'goal': goalA,
      'account': account,
      'amount': '4000.00',
    });
    final recurring = await post('recurrence', {
      'name': 'Monthly utility',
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
    });
    await post('recurrenceGenerate', {
      'name': 'Explicit two-month window',
      'rule': recurring,
      'from': '2026-10-21',
      'through': '2026-11-21',
    });
    final recurringLink = await post('recurrenceLink', {
      'name': 'Partial actual purchase evidence',
      'rule': recurring,
      'logicalDate': '2026-10-21',
      'actual': buy,
      'amount': '50.00',
    });
    await post('recurrenceUnlink', {
      'name': 'Reverse exact actual link',
      'link': recurringLink,
      'reason': 'Wrong occurrence',
    });
    await post('occurrenceOverride', {
      'name': 'One due-date change',
      'rule': recurring,
      'logicalDate': '2026-11-21',
      'amount': '200.00',
      'due': '2026-11-22',
      'state': 'planned',
      'reason': 'Provider changed this due only',
    });
    final file = File('../../contracts/salapiya/p4_finance.json');
    final fixture = {'profile': f.store.owner, 'commands': commands};
    if (const bool.fromEnvironment('P4_WRITE_FIXTURES')) {
      await file.writeAsString(
        '${const JsonEncoder.withIndent('  ').convert(fixture)}\n',
      );
    } else {
      expect(jsonDecode(await file.readAsString()), fixture);
    }
  });

  test('details changes: labels only, names stay unique, screens read the latest, history keeps the earlier ones, and the PostgreSQL parity fixture', () async {
    final g = await LocalFixture.open(
      owner: '70000000-0000-4000-8000-000000000000',
    );
    addTearDown(g.close);
    final commands = <Map<String, dynamic>>[];
    final refused = <Map<String, dynamic>>[];
    var serial = 0;
    String nextId() =>
        '70000000-0000-4000-8000-${(++serial).toString().padLeft(12, '0')}';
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

    // recordDetails takes its labels and nothing else, so no acknowledge.
    Future<LocalCommand> details(
      String kind,
      String record,
      String version,
      Map<String, String> labels, {
      String? reason,
    }) async => LocalCommand(
      id: nextId(),
      owner: g.store.owner,
      expectedVersion: (await g.store.snapshot()).version,
      kind: 'recordDetails',
      values: {
        'date': '2026-10-21',
        'recordKind': kind,
        'record': record,
        'version': version,
        'reason': ?reason,
        ...labels,
      },
    );
    Future<String> change(
      String kind,
      String record,
      String version,
      Map<String, String> labels, {
      String? reason,
    }) async {
      final c = await details(kind, record, version, labels, reason: reason),
          snap = await g.store.snapshot();
      commands.add({
        'id': c.id,
        'payload': c.payload,
        'plan': financialPlanJson(planLocal(snap, c)),
      });
      await g.store.commit(c, recordedAt: '2026-10-26T00:00:00.000Z');
      return c.id;
    }

    final wallet = await post('account', {
      'name': 'Wallet',
      'kind': 'Cash',
      'cutoff': '2026-10-01',
      'amount': '5000.00',
      'institution': 'At home',
      'notes': '',
    });
    final jar = await post('account', {
      'name': 'Savings jar',
      'kind': 'Cash',
      'cutoff': '2026-10-01',
      'amount': '0.00',
    });
    final pets = await post('category', {
      'name': 'Pets',
      'classification': 'expense',
    });
    final hobbies = await post('category', {
      'name': 'Hobbies',
      'classification': 'expense',
    });
    final blue = await post('creditCard', {
      'name': 'Blue card',
      'issuer': 'Bank A',
      'amount': '0.00',
      'limit': '10000.00',
    });
    final red = await post('creditCard', {
      'name': 'Red card',
      'issuer': 'Bank B',
      'amount': '0.00',
      'limit': '5000.00',
    });
    final debt = await post('debtImport', {
      'debtComponentContract': '1',
      'name': 'Home Credit loan',
      'lender': 'Home Credit',
      'debtType': 'personal_loan',
      'amount': '1000.00',
      'outstandingPrincipal': '800.00',
    });
    final payment = await post('debtPayment', {
      'debtComponentContract': '1',
      'name': 'First payment',
      'debt': debt,
      'account': wallet,
      'amount': '200.00',
      'reduction': '200.00',
      'interest': '0.00',
      'fee': '0.00',
      'externalFee': '0.00',
      'clearing': '0.00',
      'certainty': 'confirmed_total',
      'unapplied': '200.00',
    });

    // A debt with a payment can't be corrected, but its labels can change.
    await expectLater(
      g.post('financeCorrection', {
        'debtComponentContract': '1',
        'replace': debt,
        'replaceVersion': '1',
        'reason': 'Rename it',
        'name': 'HC phone loan',
      }),
      throwsA(isA<LocalRuleException>()),
    );
    final first = await change('debt', debt, '0', {
      'name': 'HC phone loan',
      'lender': 'Home Credit',
      'debtType': 'installment_loan',
      'notes': '',
    }, reason: 'The lender shortened it');
    final second = await change('debt', debt, '1', {
      'name': 'HC phone loan',
      'lender': 'Home Credit',
      'debtType': 'installment_loan',
      'notes': 'Paid on the 5th',
    });
    await change('card', blue, '0', {
      'name': 'Everyday card',
      'issuer': 'Bank A',
      'notes': '',
    });
    // Credit & Installments (16.7, R20): a pay-later account is a card with
    // values the planners pass through; so are a purchase's months, its
    // interest and fees, and Pay <month>.
    final later = await post('creditCard', {
      'name': 'SPayLater',
      'issuer': 'SPayLater',
      'amount': '0.00',
      'limit': '25000.00',
      'cardKind': 'later',
      'terms': '1,3,6,12',
      'billDay': '5',
    });
    final fryer = await post('expense', {
      'name': 'Air fryer',
      'amount': '3000.00',
      'funding': 'card',
      'card': later,
      'category': hobbies,
      'postingDate': '2026-10-21',
      'months': '3',
      'monthly': '1100.00',
      'first': '2026-11-01',
    });
    await post('cardInterest', {
      'name': 'Interest and fees · Air fryer',
      'amount': '300.00',
      'card': later,
      'category': 'category-fees',
      'postingDate': '2026-10-21',
      'chargeFor': fryer,
    });
    await post('cardPayment', {
      'name': 'Pay November · SPayLater',
      'amount': '1100.00',
      'card': later,
      'account': wallet,
      'month': '2026-11',
    });
    await change('card', later, '0', {
      'name': 'SPayLater',
      'issuer': 'SPayLater',
      'notes': '',
      'terms': '3,6,12',
      'billDay': '15',
    });
    // A change that leaves them out, as an earlier 0.8 build sends it,
    // keeps the months offered and the bill day.
    await change('card', later, '1', {
      'name': 'SPayLater',
      'issuer': 'SPayLater',
      'notes': 'Shopee',
    });
    await change('account', wallet, '0', {
      'name': 'Cash wallet',
      'institution': 'At home',
      'notes': 'Coins too',
    });
    await change('category', pets, '0', {'name': 'Pet care'});
    await change('category', 'category-food', '0', {'name': 'Food and drinks'});
    // Records on a renamed account and category plan exactly as before.
    await post('expense', {
      'name': 'Kibble',
      'amount': '300.00',
      'account': wallet,
      'category': pets,
    });
    // A balance check's title is part of the record, so it keeps the name
    // the account was created with, here and on the service.
    final check = await post('reconcile', {
      'account': wallet,
      'mode': 'compare',
      'amount': '4500.00',
    });
    await post('category', {'name': 'Games', 'classification': 'expense'});

    final stored = await g.store.snapshot();
    final s = stored.labelled;
    // Nothing underneath changed.
    expect(stored.accounts.map((a) => a.name), ['Wallet', 'Savings jar']);
    expect(stored.revision(debt).title, 'Home Credit loan');
    expect(stored.revision(debt).values['debtType'], 'personal_loan');
    expect(stored.revision(check).title, 'Reconciliation · Wallet');
    expect(
      stored.categories.map((c) => c.name),
      containsAll(['Pets', 'Food & drink']),
    );
    // Screens read the latest labels.
    expect(s.account(wallet).name, 'Cash wallet');
    expect(s.account(wallet).notes, 'Coins too');
    expect(s.category(pets, 'expense').name, 'Pet care');
    expect(s.category('category-food', 'expense').name, 'Food and drinks');
    expect(s.revision(debt).title, 'HC phone loan');
    expect(s.revision(debt).values['debtType'], 'installment_loan');
    expect(s.revision(debt).values['notes'], 'Paid on the 5th');
    expect(s.revision(blue).title, 'Everyday card');
    expect(s.revision(red).title, 'Red card');
    // The months offered and the bill day stay through a change that
    // doesn't name them; the card underneath keeps its own.
    expect(s.revision(later).values['terms'], '3,6,12');
    expect(s.revision(later).values['billDay'], '15');
    expect(s.revision(later).values['notes'], 'Shopee');
    expect(stored.revision(later).values['terms'], '1,3,6,12');
    expect(recordLabels(stored, 'card', later)!['terms'], '3,6,12');
    // Amounts, dates and everything on the debt are as they were.
    expect(s.revision(debt).amount, stored.revision(debt).amount);
    expect(s.revision(debt).postings, stored.revision(debt).postings);
    expect(s.revision(payment).values['debt'], debt);
    expect(s.balance(wallet), stored.balance(wallet));
    expect(s.labelled, same(s));
    expect(s.stored, same(stored));
    // Each change keeps the one before it: that's the Edit history.
    final latest = recordDetailsOf(stored, 'debt', debt)!;
    expect(latest.id, second);
    expect((latest.number, latest.previous), (2, first));
    expect(stored.revision(first).values['reason'], 'The lender shortened it');
    expect(
      storedRecordLabels(stored, 'debt', debt)!['name'],
      'Home Credit loan',
    );
    expect(recordLabels(stored, 'debt', debt)!['notes'], 'Paid on the 5th');
    // A details change moves no money and isn't activity.
    expect(stored.revision(second).postings, isEmpty);
    expect(stored.revision(second).amount, BigInt.zero);

    Future<void> refuse(String why, LocalCommand c, String says) async {
      await expectLater(
        g.store.commit(c),
        throwsA(
          isA<LocalRuleException>().having(
            (e) => e.message,
            'message',
            contains(says),
          ),
        ),
        reason: why,
      );
      refused.add({'why': why, 'id': c.id, 'payload': c.payload});
    }

    const debtNow = {
      'name': 'HC phone loan',
      'lender': 'Home Credit',
      'debtType': 'installment_loan',
      'notes': 'Paid on the 5th',
    };
    await refuse(
      'a category name another category shows',
      await details('category', hobbies, '0', {'name': 'pet care'}),
      'already have a category',
    );
    await refuse(
      'a category name another was created with',
      await details('category', hobbies, '0', {'name': 'Pets'}),
      'already have a category',
    );
    await refuse(
      'an account name another account shows',
      await details('account', jar, '0', {
        'name': 'cash wallet',
        'institution': '',
        'notes': '',
      }),
      'already have an account',
    );
    await refuse(
      'a card name another card shows',
      await details('card', red, '0', {
        'name': 'Everyday card',
        'issuer': 'Bank B',
        'notes': '',
      }),
      'already have a card',
    );
    await refuse(
      'a new category under a name one shows after a rename',
      await g.command('category', {
        'name': 'Pet care',
        'classification': 'expense',
      }, id: nextId()),
      'already have a category',
    );
    await refuse(
      'a new category under a name one was created with',
      await g.command('category', {
        'name': 'Pets',
        'classification': 'expense',
      }, id: nextId()),
      'already have a category',
    );
    await refuse(
      'a new account under a name one shows after a rename',
      await g.command('account', {
        'name': 'Cash wallet',
        'kind': 'Cash',
        'cutoff': '2026-10-01',
        'amount': '0.00',
      }, id: nextId()),
      'already have an account',
    );
    await refuse(
      'a new card under a name one shows after a rename',
      await g.command('creditCard', {
        'name': 'Everyday card',
        'issuer': 'Bank C',
        'amount': '0.00',
        'limit': '1000.00',
      }, id: nextId()),
      'already have a card',
    );
    await refuse(
      'a stale version',
      await details('debt', debt, '1', {...debtNow, 'notes': 'Later'}),
      'details changed',
    );
    await refuse(
      'nothing changed',
      await details('debt', debt, '2', debtNow),
      'Nothing changed',
    );
    await refuse(
      'an amount is not a label',
      await details('debt', debt, '2', {...debtNow, 'amount': '1.00'}),
      'Only a record’s name and details',
    );
    await refuse(
      'a missing label',
      await details('card', red, '0', {'name': 'Red', 'issuer': 'Bank B'}),
      'Only a record’s name and details',
    );
    await refuse(
      'an empty name',
      await details('account', jar, '0', {
        'name': ' ',
        'institution': '',
        'notes': '',
      }),
      'Enter a name',
    );
    await refuse(
      'an unknown debt type',
      await details('debt', debt, '2', {...debtNow, 'debtType': 'mortgage'}),
      'Choose a debt type',
    );
    await refuse(
      'a debt without a lender',
      await details('debt', debt, '2', {...debtNow, 'lender': ' '}),
      'Enter the lender',
    );
    await refuse(
      'months offered past 120',
      await details('card', later, '2', {
        'name': 'SPayLater',
        'issuer': 'SPayLater',
        'notes': 'Shopee',
        'terms': '3,121',
      }),
      'Choose the months it offers',
    );
    await refuse(
      'a record that is not there',
      await details('category', 'category-nope', '0', {'name': 'Nope'}),
      'isn’t available any more',
    );
    await refuse(
      'an unknown kind of record',
      await details('goal', debt, '0', {'name': 'Nope'}),
      'can’t be changed here',
    );
    await refuse(
      'a details change can’t be corrected',
      await g.command('financeCorrection', {
        'replace': second,
        'replaceVersion': '2',
        'reason': 'Fix it',
        'name': 'Other',
      }, id: nextId()),
      'Use Edit details again',
    );
    await refuse(
      'a details change can’t be reversed',
      await g.command('financeReversal', {
        'replace': second,
        'replaceVersion': '2',
        'reason': 'Undo it',
      }, id: nextId()),
      'Use Edit details again',
    );

    // A backup carries the commands, and restoring replays them.
    final recovery = await Directory.systemTemp.createTemp('salapiya-p8-');
    addTearDown(() => recovery.delete(recursive: true));
    final restored = await LocalProfiles(
      recovery,
      MemoryProfileVault(),
    ).restore(await LocalBackup.capture(g.store));
    addTearDown(restored.close);
    final again = (await restored.snapshot()).labelled;
    expect(again.revisions.map((r) => r.id), s.revisions.map((r) => r.id));
    expect(again.account(wallet).name, 'Cash wallet');
    expect(again.revision(debt).title, 'HC phone loan');
    await g.store.integrity();

    final fixture = {
      'profile': g.store.owner,
      'commands': commands,
      'refused': refused,
      'stored': {
        'accounts': [
          for (final a in stored.accounts) {'id': a.id, 'name': a.name},
        ],
        'categories': [
          for (final c in stored.categories) {'id': c.id, 'name': c.name},
        ],
      },
    };
    final file = File('../../contracts/salapiya/p8_record_details.json');
    if (const bool.fromEnvironment('P4_WRITE_FIXTURES')) {
      await file.writeAsString(
        '${const JsonEncoder.withIndent('  ').convert(fixture)}\n',
      );
    } else {
      expect(jsonDecode(await file.readAsString()), fixture);
    }
  });
}
