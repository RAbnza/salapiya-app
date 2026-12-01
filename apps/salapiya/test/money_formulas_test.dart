import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/finance/money_formulas.dart';
import 'package:salapiya/prototype/fixtures.dart' show DemoMoney;

// "How it's worked out" for Money (14.5): each card's lines end on the
// figure the card shows, from the values it already holds.
String a(BigInt v) => DemoMoney.format(v);
BigInt p(int pesos) => BigInt.from(pesos * 100);

void main() {
  test('Available money adds up every balance and says what it leaves out', () {
    final lines = availableFormulas(
      a,
      total: p(48210),
      balances: [p(30000), p(15210), p(3000)],
      before: p(45000),
      since: 'Sat, 31 Oct',
    );
    expect(lines.first.formula, contains('card credit isn’t counted'));
    expect(lines.first.worked, '₱30,000.00 + ₱15,210.00 + ₱3,000.00');
    expect(lines.first.result, '₱48,210.00');
    expect(lines.last.name, 'Since Sat, 31 Oct');
    expect(lines.last.worked, '(₱48,210.00 − ₱45,000.00) ÷ ₱45,000.00');
    expect(lines.last.result, 'up 7.1%');
  });

  test('Money in and out end on the tile and compare the same days', () {
    final lines = flowFormulas(
      a,
      into: false,
      now: p(8450),
      last: p(9000),
      versus: 'vs 1–26 Oct',
    );
    expect(lines.first.result, '₱8,450.00');
    expect(lines.last.worked, '(₱8,450.00 − ₱9,000.00) ÷ ₱9,000.00');
    expect(lines.last.result, 'down 6.1%');
  });

  test('Where your money is: accounts + archived = Available money', () {
    final lines = accountsFormulas(
      a,
      active: [('BPI', p(30000), 6667), ('Cash', p(15000), 3333)],
      archived: [p(500)],
      total: p(45500),
      cards: (p(2000), BigInt.zero),
    );
    expect(lines[0].result, '₱45,000.00');
    expect(lines[1].result, '₱500.00');
    expect(lines[2].worked, '₱45,000.00 + ₱500.00');
    expect(lines[2].result, '₱45,500.00');
    expect(lines[3].worked, '₱30,000.00 ÷ ₱45,000.00');
    expect(lines[3].result, '66.6%');
    expect(lines.last.result, '₱2,000.00');
  });

  test('a balance chart: last − first, high and low', () {
    final lines = balanceChartFormulas(
      a,
      values: [p(100), p(300), p(50), p(200)],
      period: '30 days',
    );
    expect(lines.first.worked, '₱200.00 − ₱100.00');
    expect(lines.first.result, '+₱100.00');
    expect(lines.last.result, '₱300.00 and ₱50.00');
  });

  test('a statement closes on starting + in − out', () {
    final lines = activityFormulas(
      a,
      moneyIn: p(500),
      moneyOut: p(200),
      starting: p(1000),
      closing: p(1300),
      balances: [p(1500), p(1300)],
    );
    expect(lines[2].result, '+₱300.00');
    expect(lines.last.worked, '₱1,000.00 + ₱500.00 − ₱200.00');
    expect(lines.last.result, '₱1,300.00');
  });

  test('a later record in a statement shows each step instead', () {
    final lines = activityFormulas(
      a,
      moneyIn: p(500),
      moneyOut: BigInt.zero,
      starting: p(1000),
      closing: p(1400),
      balances: [p(1500), p(1400)],
    );
    expect(lines.last.worked, '₱1,000.00 + ₱500.00 − ₱100.00');
    expect(lines.last.result, '₱1,400.00');
  });

  test('an account page and a balance check', () {
    final lines = accountFormulas(
      a,
      balance: p(1200),
      opening: p(1000),
      moneyIn: p(500),
      moneyOut: p(300),
    );
    expect(lines.first.worked, '₱1,000.00 + ₱200.00');
    expect(lines.first.result, '₱1,200.00');
    final check = checkFormula(
      a,
      actual: p(980),
      calculated: p(1000),
      difference: -p(20),
    );
    expect(check.worked, '₱980.00 − ₱1,000.00');
    expect(check.result, '−₱20.00');
  });

  test('cards: debt, still due, available credit and credit used', () {
    final debt = cardDebtFormulas(
      a,
      owed: [p(3000), BigInt.zero],
      total: p(3000),
      credit: p(150),
      before: p(2500),
      since: 'Sat, 31 Oct',
    );
    expect(debt.first.worked, '₱3,000.00 + ₱0.00');
    expect(debt.first.result, '₱3,000.00');
    expect(debt.first.why, contains('isn’t taken off'));
    expect(debt.last.result, 'up 20.0%');
    final due = stillDueFormulas(a, [('BPI', p(5000), p(2000), p(3000))]);
    expect(due.first.result, '₱3,000.00');
    expect(due.last.worked, '₱5,000.00 − ₱2,000.00');
    final credit = creditFormulas(
      a,
      limited: [('BPI', p(20000), p(3000), p(17000))],
      available: p(17000),
      usedBasisPoints: 1500,
      credit: p(150),
    );
    expect(credit.first.result, '₱17,000.00');
    expect(credit[1].worked, '₱20,000.00 − ₱3,000.00');
    expect(credit[2].worked, '₱3,000.00 ÷ ₱20,000.00');
    expect(credit[2].result, '15.0%');
    expect(credit.last.name, 'Card credit');
  });

  test('a statement, its comparison and a plan', () {
    expect(
      statementFormula(
        a,
        balance: p(500),
        paid: p(600),
        still: BigInt.zero,
      ).result,
      '₱0.00',
    );
    expect(
      compareFormula(
        a,
        balance: p(5000),
        recorded: p(4800),
        difference: p(200),
      ).worked,
      '₱5,000.00 − ₱4,800.00',
    );
    expect(
      planLeftFormula(a, left: [p(1000), p(1000)], total: p(6000)).result,
      '₱2,000.00 of ₱6,000.00',
    );
  });

  test('names, formulas and Why? carry no amounts, for Hide amounts', () {
    final lines = [
      ...availableFormulas(a, total: p(1), balances: [p(1)], before: p(2)),
      ...flowFormulas(a, into: true, now: p(1), last: p(2), versus: 'vs x'),
      ...accountsFormulas(
        a,
        active: [('Cash', p(1), 10000)],
        archived: [p(1)],
        total: p(2),
        cards: (p(1), p(1)),
      ),
      ...cardDebtFormulas(a, owed: [p(1)], total: p(1), credit: p(1)),
      ...creditFormulas(
        a,
        limited: [('Card', p(2), p(1), p(1))],
        available: p(1),
        usedBasisPoints: 5000,
        credit: p(1),
      ),
      ...stillDueFormulas(a, [('Card', p(2), p(1), p(1))]),
      ...activityFormulas(a, moneyIn: p(1), moneyOut: p(1)),
    ];
    for (final l in lines) {
      expect('${l.name} ${l.formula} ${l.why}', isNot(contains('₱')));
    }
  });
}
