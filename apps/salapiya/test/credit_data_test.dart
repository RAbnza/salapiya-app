import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/connected/financial_contract.dart';
import 'package:salapiya/finance/card_data.dart';
import 'package:salapiya/finance/change_months.dart';
import 'package:salapiya/finance/credit_data.dart';
import 'package:salapiya/local/finance_domain.dart';
import 'package:salapiya/local/local_store.dart' show defaultLocalCategories;
import 'package:salapiya/shared/group_plan_money.dart' show PlanMonth;

/// Credit & Installments (0.8, 16.7, R20): a purchase's months, each
/// account's monthly totals, Pay ‹month› and the monthly report, replayed
/// through the real rules.
const today = '2026-11-29';

BigInt php(String v) => parsePhpForTest(v);
BigInt parsePhpForTest(String v) {
  final parts = v.split('.');
  return BigInt.parse(parts[0]) * BigInt.from(100) +
      BigInt.parse((parts.length > 1 ? parts[1] : '0').padRight(2, '0'));
}

PlanMonth month(String key) => PlanMonth.parse(key)!;

class Book {
  Book() {
    gcash = post('account', {
      'name': 'GCash',
      'kind': 'Bank',
      'amount': '20000.00',
      'cutoff': '2026-01-01',
    });
  }
  LocalSnapshot s = LocalSnapshot(
    owner: 'credit-data',
    version: 0,
    accounts: const [],
    categories: [
      for (final c in defaultLocalCategories)
        LocalCategory('category-${c.$1}', c.$2, c.$3),
    ],
    revisions: const [],
  );
  var n = 0;
  late final String gcash;

  String post(String kind, Map<String, String> values) {
    final id =
        '00000000-0000-4000-8000-${(++n).toRadixString(16).padLeft(12, '0')}';
    s = applyFinancialPlan(
      s,
      planLocal(
        s,
        LocalCommand(
          id: id,
          owner: 'credit-data',
          expectedVersion: s.version,
          kind: kind,
          values: {'acknowledge': 'false', ...values},
        ),
      ),
    );
    return id;
  }

  String later(String name, {String terms = '1,3,6,12,24', String day = '5'}) =>
      post('creditCard', {
        'date': '2026-10-01',
        'name': name,
        'issuer': name,
        'amount': '0.00',
        'limit': '30000.00',
        'cardKind': 'later',
        'terms': terms,
        'billDay': day,
      });

  String card(String name) => post('creditCard', {
    'date': '2026-10-01',
    'name': name,
    'issuer': 'BPI',
    'amount': '0.00',
    'limit': '50000.00',
  });

  /// A purchase over months, as Log expense sends it.
  String buy(
    String card,
    String name,
    String price,
    int months,
    String monthly, {
    String date = '2026-11-10',
    String first = '',
  }) => post('expense', {
    'date': date,
    'name': name,
    'funding': 'card',
    'card': card,
    'amount': price,
    'postingDate': date,
    'category': 'category-other',
    'months': '$months',
    'monthly': monthly,
    'first': first,
  });

  String payMonth(String card, String month, String amount, {String? date}) =>
      post('cardPayment', {
        'date': date ?? '2026-11-29',
        'name': 'Pay $month',
        'card': card,
        'account': gcash,
        'amount': amount,
        'month': month,
      });

  String debt(String name, String amount, String rows) {
    final d = post('debtImport', {
      'date': '2026-10-01',
      'name': name,
      'lender': 'SPayLater',
      'debtType': 'bnpl',
      'amount': amount,
      'principal': '',
    });
    post('debtSchedule', {
      'date': '2026-10-01',
      'name': 'Schedule',
      'debt': d,
      'schedule': rows,
      'verified': 'true',
      'reference': 'Agreement',
    });
    return d;
  }

  BigInt owed(String card) =>
      -financeBalance(s, 'card_liability', 'card', card, through: today);
  BigInt cash() => s.balance(gcash);
  BigInt spent() => sumMinor(
    s.current
        .expand((r) => r.postings)
        .where((p) => p.ledger == 'expense')
        .map((p) => p.amount),
  );
}

void main() {
  group('a purchase over months', () {
    test('the monthly as typed, from the month after, months × monthly', () {
      final b = Book();
      final sp = b.later('SPayLater');
      final fryer = b.buy(sp, 'Air fryer', '3000.00', 3, '1100.00');
      final o = OverMonths.of(b.s.revision(fryer))!;
      expect(o.months, 3);
      expect(o.first, month('2026-12'));
      expect(o.last, month('2027-02'));
      expect(
        [for (final e in o.schedule) e.$2],
        [php('1100.00'), php('1100.00'), php('1100.00')],
      );
      expect(o.total, php('3300.00'));
      expect(o.extra, php('300.00'));
    });

    test('a first month can be set; typed amounts short of the price leave '
        'the rest on the last month, so it never adds up to less', () {
      final b = Book();
      final sp = b.later('SPayLater');
      final shoes = b.buy(
        sp,
        'Shoes',
        '2999.00',
        3,
        '999.66',
        first: '2027-01-01',
      );
      final o = OverMonths.of(b.s.revision(shoes))!;
      expect(o.first, month('2027-01'));
      expect(
        [for (final e in o.schedule) e.$2],
        [php('999.66'), php('999.66'), php('999.68')],
      );
      expect(o.total, php('2999.00'));
      expect(o.extra, BigInt.zero);
    });

    test('an ordinary card purchase has no months', () {
      final b = Book();
      final visa = b.card('BPI Visa');
      final r = b.post('cardPurchase', {
        'date': '2026-11-10',
        'name': 'Groceries',
        'card': visa,
        'amount': '1500.00',
        'postingDate': '2026-11-10',
        'category': 'category-other',
      });
      expect(OverMonths.of(b.s.revision(r)), isNull);
    });

    test('monthsTotal says what a form\'s answers come to', () {
      expect(monthsTotal('3000.00', '3', '1100.00'), (
        total: php('3300.00'),
        extra: php('300.00'),
      ));
      expect(monthsTotal('3000.00', '0', '1100.00'), isNull);
      expect(monthsTotal('3000.00', '3', ''), isNull);
    });
  });

  group('counting', () {
    test('a purchase is spending once on the day and raises what I owe; '
        'Pay ‹month› moves GCash and what I owe once, and is not spending', () {
      final b = Book();
      final sp = b.later('SPayLater');
      final fryer = b.buy(sp, 'Air fryer', '3000.00', 3, '1100.00');
      // Its interest and fees, as Log expense saves them with it.
      b.post('cardInterest', {
        'date': '2026-11-10',
        'name': 'Interest and fees · Air fryer',
        'card': sp,
        'amount': '300.00',
        'category': 'category-fees',
        'postingDate': '2026-11-10',
        'chargeFor': fryer,
      });
      expect(b.spent(), php('3300.00'));
      expect(b.owed(sp), php('3300.00'));
      final cash = b.cash();
      b.payMonth(sp, '2026-12', '1100.00');
      expect(b.cash(), cash - php('1100.00'));
      expect(b.owed(sp), php('2200.00'));
      // Not new spending.
      expect(b.spent(), php('3300.00'));
      // What I owe is what the months have left.
      final a = creditAccounts(b.s, today).single;
      expect(a.at(month('2026-12'))!.done, isTrue);
      expect(a.next!.month, month('2027-01'));
      expect(a.leftFrom(month('2026-12')), b.owed(sp));
    });

    test(
      'a purchase with interest and fees can\'t be reversed before them',
      () {
        final b = Book();
        final sp = b.later('SPayLater');
        final fryer = b.buy(sp, 'Air fryer', '3000.00', 3, '1100.00');
        b.post('cardInterest', {
          'date': '2026-11-10',
          'name': 'Interest and fees · Air fryer',
          'card': sp,
          'amount': '300.00',
          'category': 'category-fees',
          'postingDate': '2026-11-10',
          'chargeFor': fryer,
        });
        expect(interestFor(b.s, fryer), isNotNull);
        expect(
          () => b.post('financeReversal', {
            'replace': fryer,
            'replaceVersion': '1',
            'reason': 'Returned it',
          }),
          throwsA(isA<LocalRuleException>()),
        );
      },
    );
  });

  group('an account\'s months', () {
    test('three purchases over 3, 6 and 12 months add up month by month, '
        'a short payment leaves the rest, and the bill day dates it', () {
      final b = Book();
      final sp = b.later('SPayLater', day: '5');
      b.buy(sp, 'Air fryer', '3000.00', 3, '1100.00');
      b.buy(sp, 'Shoes', '5100.00', 6, '850.00');
      b.buy(sp, 'Desk', '13500.00', 12, '1350.00');
      final a = creditAccounts(b.s, today).single;
      expect(a.later, isTrue);
      expect(a.at(month('2026-12'))!.total, php('3300.00'));
      expect(a.at(month('2026-12'))!.due, '2026-12-05');
      expect(a.at(month('2027-02'))!.total, php('3300.00'));
      expect(a.at(month('2027-03'))!.total, php('2200.00'));
      expect(a.at(month('2027-06'))!.total, php('1350.00'));
      expect(a.months.length, 12);
      b.payMonth(sp, '2026-12', '3000.00');
      final after = creditAccounts(b.s, today).single;
      expect(after.at(month('2026-12'))!.left, php('300.00'));
      expect(after.next!.month, month('2026-12'));
    });

    test('a card month with a statement counts the statement, its '
        'installments on it and not added again', () {
      final b = Book();
      final visa = b.card('BPI Visa');
      b.buy(visa, 'Laptop', '24000.00', 12, '2000.00');
      b.post('statement', {
        'date': '2026-11-30',
        'name': 'November statement',
        'card': visa,
        'start': '2026-11-01',
        'end': '2026-11-30',
        'issued': '2026-11-30',
        'due': '2026-12-20',
        'amount': '12400.00',
        'minimum': '',
        'reference': 'Ref',
        'verified': 'true',
      });
      final a = creditAccounts(b.s, '2026-11-30').single;
      final dec = a.at(month('2026-12'))!;
      expect(dec.byStatement, isTrue);
      expect(dec.total, php('12400.00'));
      expect(dec.itemsTotal, php('2000.00'));
      expect(dec.due, '2026-12-20');
      expect(a.at(month('2027-01'))!.total, php('2000.00'));
    });
  });

  group('the monthly report', () {
    test('accounts by term and item, Debts\' scheduled payments as their own '
        'rows, totals, paid and left; a debt\'s short final payment', () {
      final b = Book();
      final sp = b.later('SPayLater');
      final lz = b.later('Lazada PayLater');
      b.buy(sp, 'Air fryer', '3000.00', 3, '1100.00');
      b.buy(sp, 'Desk', '13500.00', 12, '1350.00');
      b.buy(lz, 'Blender', '3750.00', 3, '1250.00');
      // An SPayLater purchase logged as a debt before 16.7: it stays a debt,
      // its last payment a little smaller.
      b.debt(
        'SPayLater phone',
        '2999.98',
        'one,2026-12-15,1000.00\ntwo,2027-01-15,1000.00\nthree,2027-02-15,999.98',
      );
      b.payMonth(sp, '2026-12', '2450.00');
      final r = creditReport(b.s, today);
      expect(r.columns.first, month('2026-11'));
      expect(r.columns.last, month('2027-11'));
      expect(r.cards, isEmpty);
      expect(
        [for (final x in r.later) x.label],
        ['SPayLater', 'Lazada PayLater'],
      );
      final spRow = r.later.first;
      expect(
        [for (final t in spRow.children) t.label],
        ['3 months', '12 months'],
      );
      expect(spRow.children.first.children.single.label, 'Air fryer');
      final dec = r.columns.indexOf(month('2026-12'));
      final feb = r.columns.indexOf(month('2027-02'));
      final mar = r.columns.indexOf(month('2027-03'));
      expect(spRow.at(dec), php('2450.00'));
      expect(spRow.owed, b.owed(sp));
      final debt = r.debts.single;
      expect(debt.sub, 'From Debts');
      expect(debt.at(feb), php('999.98'));
      expect(r.total.at(dec), php('2450.00') + php('1250.00') + php('1000.00'));
      expect(r.paid.at(dec), php('2450.00'));
      expect(r.left.at(dec), php('2250.00'));
      expect(r.total.at(mar), php('1350.00'));
      // Every row's months add up to the total each month.
      for (var i = 0; i < r.columns.length; i++) {
        expect(
          sumMinor([
            for (final x in [...r.later, ...r.debts]) x.at(i),
          ]),
          r.total.at(i),
        );
      }
      expect(r.unscheduled, 0);
    });

    test('nothing over months: an empty report on this month', () {
      final b = Book();
      b.card('BPI Visa');
      final r = creditReport(b.s, today);
      expect(r.empty, isTrue);
      expect(r.columns, [month('2026-11')]);
    });
  });

  group('terms', () {
    test('read and written in order, 1 to 120, up to 12', () {
      expect(parseTerms('12,3,6'), [3, 6, 12]);
      expect(parseTerms(''), isNull);
      expect(() => parseTerms('0'), throwsFormatException);
      expect(() => parseTerms('3,121'), throwsFormatException);
      expect(writeTerms([12, 3, 3]), '3,12');
      expect(termLabel(1), '1 month');
      expect(monthName(month('2026-12'), today), 'December');
      expect(monthName(month('2027-01'), today), 'January 2027');
    });

    test('an account offers its terms, every quick one when it names none', () {
      final b = Book();
      final sp = b.later('SPayLater', terms: '3,6');
      final visa = b.card('BPI Visa');
      expect(offeredTerms(cardRecord(b.s, sp)), [3, 6]);
      expect(offeredTerms(cardRecord(b.s, visa)), quickTerms);
      expect(isPayLater(cardRecord(b.s, sp)), isTrue);
      expect(billDay(cardRecord(b.s, sp)), 5);
      expect(billDay(cardRecord(b.s, visa)), isNull);
    });
  });

  group('in Debts (16.7 review)', () {
    test('what\'s owed on cards and pay later, each account\'s months still '
        'to pay, and a row each at its earliest month', () {
      final b = Book();
      final sp = b.later('SPayLater');
      b.buy(sp, 'Air fryer', '3000.00', 3, '1100.00');
      b.buy(sp, 'Shoes', '5100.00', 6, '850.00');
      final credit = CreditInDebts(creditAccounts(b.s, today), today);
      expect(credit.owed, php('8100.00'));
      expect(credit.rows.single.month.month, month('2026-12'));
      expect(credit.rows.single.left, php('1950.00'));
      expect(credit.rows.single.terms, '3 and 6 months');
      expect(credit.overdue, isEmpty);
      expect(credit.dues.length, 6);
      // Paying the month on either side is the same record: it's gone here.
      b.payMonth(sp, '2026-12', '1950.00');
      final after = CreditInDebts(creditAccounts(b.s, today), today);
      expect(after.rows.single.month.month, month('2027-01'));
      expect(after.owed, php('6150.00'));
    });
  });

  group('Change months (Releasing 0.8)', () {
    /// A purchase over months with its interest, as Log expense saves them.
    (String, String) withInterest(Book b, String card) {
      final fryer = b.buy(card, 'Air fryer', '3000.00', 6, '550.00');
      b.post('cardInterest', {
        'date': '2026-11-10',
        'name': 'Interest and fees · Air fryer',
        'card': card,
        'amount': '300.00',
        'category': 'category-fees',
        'postingDate': '2026-11-10',
        'chargeFor': fryer,
      });
      return (fryer, card);
    }

    /// Saves what's left, one step at a time, as `saveMonthsChange` does.
    List<String> change(
      Book b,
      String purchase,
      MonthsChangeIds ids, {
      required String months,
      String monthly = '',
      String first = '',
      int? stopAfter,
    }) {
      final kinds = <String>[];
      for (var step = 0; step < 4; step++) {
        final left = monthsChangeCommands(
          b.s,
          purchase,
          months: months,
          monthly: monthly,
          first: first,
          reason: 'Picked other months at checkout',
          ids: ids,
        );
        if (left.isEmpty || stopAfter == kinds.length) break;
        b.s = applyFinancialPlan(b.s, planLocal(b.s, left.first));
        kinds.add(left.first.kind);
      }
      return kinds;
    }

    test('6 to 12 months: the old charge is reversed, the purchase corrected '
        'and the new charge logged; only the interest difference moves what '
        'I owe and spending', () {
      final b = Book();
      final sp = b.later('SPayLater');
      final (fryer, _) = withInterest(b, sp);
      expect(b.owed(sp), php('3300.00'));
      expect(b.spent(), php('3300.00'));
      final kinds = change(
        b,
        fryer,
        newMonthsChangeIds(),
        months: '12',
        monthly: '300.00',
      );
      expect(kinds, ['financeReversal', 'financeCorrection', 'cardInterest']);
      final o = OverMonths.of(currentPurchase(b.s, fryer))!;
      expect(o.months, 12);
      expect(o.extra, php('600.00'));
      expect(interestFor(b.s, fryer)!.amount, php('600.00'));
      expect(b.owed(sp), php('3600.00'));
      expect(b.spent(), php('3600.00'));
      // The purchase keeps its price, date and account.
      final p = currentPurchase(b.s, fryer);
      expect(p.amount, php('3000.00'));
      expect(p.date, '2026-11-10');
      expect(p.values['card'], sp);
    });

    test('12 months with no interest leaves no charge', () {
      final b = Book();
      final sp = b.later('SPayLater');
      final (fryer, _) = withInterest(b, sp);
      final kinds = change(
        b,
        fryer,
        newMonthsChangeIds(),
        months: '12',
        monthly: '250.00',
      );
      expect(kinds, ['financeReversal', 'financeCorrection']);
      expect(interestFor(b.s, fryer), isNull);
      expect(b.owed(sp), php('3000.00'));
      expect(b.spent(), php('3000.00'));
    });

    test(
      'a retry after the first step carries on and never reverses twice',
      () {
        final b = Book();
        final sp = b.later('SPayLater');
        final (fryer, _) = withInterest(b, sp);
        final ids = newMonthsChangeIds();
        expect(
          change(b, fryer, ids, months: '3', monthly: '1100.00', stopAfter: 1),
          ['financeReversal'],
        );
        expect(change(b, fryer, ids, months: '3', monthly: '1100.00'), [
          'financeCorrection',
          'cardInterest',
        ]);
        expect(change(b, fryer, ids, months: '3', monthly: '1100.00'), isEmpty);
        expect(b.owed(sp), php('3300.00'));
      },
    );

    test('a month already paid stays paid when it stays in the schedule', () {
      final b = Book();
      final sp = b.later('SPayLater');
      final (fryer, _) = withInterest(b, sp);
      b.payMonth(sp, '2026-12', '550.00');
      change(b, fryer, newMonthsChangeIds(), months: '3', monthly: '1100.00');
      final a = creditAccounts(b.s, today).single;
      expect(a.at(month('2026-12'))!.paid, php('550.00'));
      expect(b.owed(sp), php('2750.00'));
    });

    test('a credit card purchase can go In full; a refused step saves '
        'nothing', () {
      final b = Book();
      final visa = b.card('BPI Visa');
      final (tv, _) = withInterest(b, visa);
      change(b, tv, newMonthsChangeIds(), months: '');
      expect(OverMonths.of(currentPurchase(b.s, tv)), isNull);
      expect(interestFor(b.s, tv), isNull);
      // No monthly payment: refused before anything is planned.
      final c = Book();
      final sp = c.later('SPayLater');
      final (fryer, _) = withInterest(c, sp);
      final before = c.s.version;
      expect(
        () => monthsChangeCommands(
          c.s,
          fryer,
          months: '12',
          monthly: '',
          first: '',
          reason: 'x',
          ids: newMonthsChangeIds(),
        ),
        throwsA(isA<LocalRuleException>()),
      );
      expect(c.s.version, before);
    });

    test('offered only on the latest version of a purchase over months', () {
      final b = Book();
      final sp = b.later('SPayLater');
      final (fryer, _) = withInterest(b, sp);
      final visa = b.card('BPI Visa');
      final plain = b.post('expense', {
        'date': '2026-11-10',
        'name': 'Lunch',
        'funding': 'card',
        'card': visa,
        'amount': '300.00',
        'postingDate': '2026-11-10',
        'category': 'category-other',
      });
      expect(offersChangeMonths(b.s, b.s.revision(fryer)), isTrue);
      expect(offersChangeMonths(b.s, b.s.revision(plain)), isFalse);
      change(b, fryer, newMonthsChangeIds(), months: '12', monthly: '300.00');
      expect(offersChangeMonths(b.s, b.s.revision(fryer)), isFalse);
      expect(offersChangeMonths(b.s, currentPurchase(b.s, fryer)), isTrue);
    });
  });
}
