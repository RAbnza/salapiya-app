import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/design_system/kit/kit.dart';
import 'package:salapiya/design_system/theme.dart';
import 'package:salapiya/local/finance_domain.dart';
import 'package:salapiya/shared/group_formulas.dart';

// "How it's worked out" (review 5 of Simpler groups): each card's lines end
// on the figure the card shows, and hidden or incomplete records show the
// formulas without amounts.
String a(BigInt v) => '₱${phpDecimal(v)}';
BigInt p(int pesos) => BigInt.from(pesos * 100);

void main() {
  test('Where you stand ends on owed to you − you owe', () {
    final lines = standingFormulas(
      a,
      pairs: [('Nico', p(500)), ('Lola', -p(200))],
      owe: p(200),
      owed: p(500),
      part: p(1000),
      spending: p(3000),
      paid: p(1300),
      month: p(400),
    );
    expect(lines.first.worked, '₱500.00 − ₱200.00');
    expect(lines.first.result, '₱300.00 owed to you');
    expect(lines[1].worked, '₱200.00');
    expect(lines[2].worked, '₱500.00');
  });

  test('the Totals row adds up the counted expenses', () {
    final lines = totalsFormulas(
      a,
      totals: [p(100), p(250)],
      people: [('You', p(175)), ('Nico', p(175))],
      waiting: 1,
    );
    expect(lines.first.worked, startsWith('₱100.00 + ₱250.00'));
    expect(lines.first.result, '₱350.00');
  });

  test('a pair nets out to the card figure', () {
    final line = pairFormula(
      a,
      first: 'You',
      second: 'Nico',
      firstOwes: p(300),
      secondOwes: p(100),
      payments: -p(50),
      net: p(150),
    );
    expect(line.result, contains('₱150.00'));
  });

  test('the group adds up to ₱0.00', () {
    final line = groupSumFormula(a, [p(300), -p(100), -p(200)]);
    expect(line.worked, '₱300.00 − ₱100.00 − ₱200.00');
    expect(line.result, '₱0.00');
  });

  test('an equal split shows the extra centavo and adds up', () {
    final lines = splitFormulas(
      a,
      total: BigInt.from(1000),
      parts: [
        ('You', BigInt.from(334)),
        ('Nico', BigInt.from(333)),
        ('Lola', BigInt.from(333)),
      ],
      equal: true,
    );
    expect(lines.first.worked, '₱10.00 ÷ 3');
    expect(lines.first.result, '₱3.34 or ₱3.33');
    expect(lines.last.result, '₱10.00');
  });

  test('Progress ends on spent + still planned', () {
    final lines = progressFormulas(
      a,
      spent: p(1500),
      bills: [p(1000), p(500)],
      still: p(2000),
      unpriced: 1,
      recorded: p(3000),
      target: p(10000),
    );
    expect(lines.first.worked, '₱1000.00 + ₱500.00');
    expect(lines.first.result, '₱1500.00');
    expect(lines[1].worked, contains('1 with no price'));
    expect(lines.last.worked, '₱1500.00 + ₱2000.00 of ₱10000.00');
    expect(lines.last.result, '₱3500.00');
  });

  test('planned shares: target ÷ people, recorded of planned', () {
    final lines = sharesFormulas(
      a,
      target: p(9000),
      mode: 'equal',
      people: [('You', p(3000), p(3000)), ('Nico', p(3000), p(1000))],
    );
    expect(lines.first.worked, '₱9000.00 ÷ 2');
    expect(lines[1].result, 'all in');
    expect(lines[2].result, '₱2000.00 to go');
  });

  test('keepers: should hold, still to come, has now', () {
    final lines = keeperFormulas(
      a,
      target: p(10000),
      split: 'equally',
      keepers: [('Nico', '50%', p(5000), p(3000), p(4000))],
    );
    expect(lines[0].result, '₱5000.00');
    expect(lines[1].worked, '₱5000.00 − ₱3000.00');
    expect(lines[1].result, '₱2000.00');
    expect(lines[2].result, '₱0.00 (₱1000.00 of their own)');
  });

  test('What this left and a payment', () {
    final left = leftFormula(
      a,
      debtor: 'Nico',
      creditor: 'you',
      left0: p(500),
      paid: p(200),
      left: p(300),
    );
    expect(left.worked, '₱500.00 − ₱200.00');
    expect(left.result, '₱300.00');
    final pay = paymentFormula(a, now: p(300), amount: p(400), after: -p(100));
    expect(pay.result, '₱100.00 paid ahead');
  });

  Future<void> open(
    WidgetTester t, {
    bool hidden = false,
    bool unavailable = false,
  }) async {
    await t.pumpWidget(
      MaterialApp(
        theme: SalapiyaTheme.build(
          Brightness.light,
          platform: TargetPlatform.windows,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FormulaButton(
                onPressed: () => showFormulas(
                  context,
                  title: 'Test',
                  hidden: hidden,
                  unavailable: unavailable,
                  lines: [
                    FormulaLine(
                      name: 'Overall',
                      formula: 'Owed to you − You owe',
                      worked: '₱500.00 − ₱200.00',
                      result: '₱300.00',
                      why: 'Everything others owe you, less what you owe.',
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.byKey(const ValueKey('formula-info')));
    await t.pumpAndSettle();
  }

  testWidgets('the dialog shows the numbers and Why?', (t) async {
    await open(t);
    expect(find.text('How it’s worked out · Test'), findsOneWidget);
    expect(find.text('₱500.00 − ₱200.00 = ₱300.00'), findsOneWidget);
    expect(
      find.text('Everything others owe you, less what you owe.'),
      findsNothing,
    );
    await t.tap(find.byKey(const ValueKey('formula-why-Overall')));
    await t.pumpAndSettle();
    expect(
      find.text('Everything others owe you, less what you owe.'),
      findsOneWidget,
    );
  });

  testWidgets('hidden and incomplete show the formulas, no amounts', (t) async {
    await open(t, hidden: true);
    expect(find.text('Owed to you − You owe'), findsOneWidget);
    expect(find.text('= hidden'), findsOneWidget);
    expect(find.textContaining('₱'), findsNothing);
    await t.tap(find.text('Close'));
    await t.pumpAndSettle();
    await open(t, unavailable: true);
    expect(find.text('= not available yet'), findsOneWidget);
    expect(find.textContaining('₱'), findsNothing);
  });
}
