import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/app/overview_cards.dart';
import 'package:salapiya/app/overview_data.dart';
import 'package:salapiya/design_system/kit/kit.dart';
import 'package:salapiya/design_system/theme.dart';
import 'package:salapiya/local/finance_domain.dart';

/// Paid payments in Schedule (0.9, §9): which scheduled payments count as
/// paid and when, the months behind, the month's figures, and the card.

/// Tuesday 10 November 2026.
const today = '2026-11-10';

var _number = 0;

LocalRevision record(
  String id,
  String kind, {
  String date = '2026-08-01',
  String title = '',
  int amount = 0,
  Map<String, String> values = const {},
  String change = 'create',
  String? previous,
}) => LocalRevision(
  id: id,
  actionId: id,
  kind: kind,
  change: change,
  date: date,
  title: title,
  amount: BigInt.from(amount),
  values: values,
  postings: const [],
  number: ++_number,
  previous: previous,
);

LocalRevision payment(
  String id,
  String date,
  String allocations, {
  String unapplied = '0.00',
}) => record(
  id,
  'debtPayment',
  date: date,
  title: 'Payment · Phone loan',
  values: {
    'debt': 'debt',
    'scheduleSource': allocations.isEmpty ? '' : 'schedule',
    'allocations': allocations,
    'unapplied': unapplied,
  },
);

/// The phone loan's rows: one paid before tracking (no date on record),
/// one partly paid before and finished late, one on time, one missed, one
/// paid in two parts (late), one whose payment was reversed, and one ahead.
const rows =
    'H0,2026-08-30,3200.00,3200.00\n'
    'H1,2026-09-15,3200.00,1200.00\n'
    'P1,2026-09-30,3200.00\n'
    'M1,2026-10-10,700.00\n'
    'P2,2026-10-30,3200.00\n'
    'P3,2026-11-30,3200.00\n'
    'P4,2026-12-30,3200.00';

List<LocalRevision> records() => [
  record('debt', 'debtImport', title: 'Phone loan'),
  record(
    'schedule',
    'debtSchedule',
    title: 'Phone loan payment schedule',
    values: const {'debt': 'debt', 'schedule': rows},
  ),
  payment('pay-h1', '2026-09-20', 'H1,2000.00'),
  payment('pay-p1', '2026-09-30', 'P1,3200.00'),
  payment('pay-p2a', '2026-10-25', 'P2,1000.00'),
  payment('pay-p2b', '2026-11-02', 'P2,2200.00'),
  payment('pay-p3', '2026-11-05', 'P3,3200.00'),
  // Reversed: P3 stays open.
  record(
    'pay-p3-reverse',
    'debtPayment',
    date: '2026-11-05',
    change: 'reverse',
    previous: 'pay-p3',
  ),
  // "Which payment?" left open.
  payment('pay-open', '2026-11-08', '', unapplied: '500.00'),
  // A verified statement on another card, paid in full.
  record('card2', 'creditCard', title: 'BPI card'),
  record(
    'stmt',
    'statement',
    title: 'BPI statement',
    amount: 500000,
    values: const {'card': 'card2', 'verified': 'true', 'due': '2026-10-25'},
  ),
  record(
    'cardpay',
    'cardPayment',
    date: '2026-10-20',
    amount: 500000,
    values: const {'card': 'card2'},
  ),
  record(
    'alloc',
    'cardAllocation',
    date: '2026-10-22',
    amount: 500000,
    values: const {'statement': 'stmt', 'payment': 'cardpay'},
  ),
  // An installment plan: its first row matched, the second open.
  record(
    'plan',
    'installment',
    title: 'BPI installment',
    values: const {
      'card': 'card2',
      'verified': 'true',
      'schedule': 'I1,2026-10-15,1000.00\nI2,2026-11-15,1000.00',
    },
  ),
  record(
    'apply',
    'installmentApplication',
    date: '2026-10-22',
    amount: 100000,
    values: const {'plan': 'plan', 'row': 'I1', 'payment': 'alloc'},
  ),
  // A pay-later account: October paid early, November open.
  record(
    'card',
    'creditCard',
    title: 'SPayLater',
    values: const {'billDay': '5'},
  ),
  record(
    'buy',
    'cardPurchase',
    date: '2026-09-10',
    amount: 300000,
    values: const {
      'card': 'card',
      'months': '2',
      'monthly': '1500.00',
      'first': '2026-10',
    },
  ),
  record(
    'paylater',
    'cardPayment',
    date: '2026-10-03',
    amount: 150000,
    values: const {'card': 'card', 'month': '2026-10'},
  ),
];

LocalSnapshot snapshot([List<LocalRevision> more = const []]) => LocalSnapshot(
  owner: 'owner',
  version: 0,
  accounts: const [],
  categories: const [],
  revisions: [...records(), ...more],
);

String amount(BigInt v) => '₱${phpDecimal(v)}';

Finder pill(String label) =>
    find.byWidgetPredicate((w) => w is StatusPill && w.label == label);

/// A row's second line, as `detailLine` joins it.
Finder line(List<String> parts) => find.text(detailLine(parts));

PaidReminder paidRowOf(List<PaidReminder> paid, String id) =>
    paid.singleWhere((p) => p.id == id);

DuesCard card(
  LocalSnapshot s, {
  Amount format = amount,
  bool hidden = false,
  ValueChanged<String>? onPaid,
}) {
  final paid = paidDueSources(s, today);
  final sources = overviewDueSources(s, today);
  return DuesCard(
    week: OverviewDues.from(sources, today, DuePeriod.week, paid: paid),
    month: OverviewDues.from(sources, today, DuePeriod.month, paid: paid),
    amount: format,
    hidden: hidden,
    onOpen: (_) {},
    onPaid: onPaid,
    monthAhead: (m) => dueMonth(s, today, m),
    behind: duesMonthsBehind(oldestReminderDate(s), today),
  );
}

Future<void> pump(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(412, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: SalapiyaTheme.build(
        Brightness.light,
        platform: TargetPlatform.android,
      ),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );
}

Future<void> openMonth(WidgetTester tester) async {
  await tester.tap(find.text('This month'));
  await tester.pumpAndSettle();
}

/// The month on show, in full whatever room the row has.
({String? data}) month(WidgetTester tester) => (
  data: tester
      .widget<Text>(find.byKey(const ValueKey('dues-month')))
      .semanticsLabel,
);

void main() {
  group('which payments are paid, and when', () {
    final paid = paidDueSources(snapshot(), today);

    test('a paid row sits on its due date with the date it was paid', () {
      final p = paidRowOf(paid, 'debt:schedule:P1');
      expect((p.due, p.paidOn, p.date, p.late), (
        '2026-09-30',
        '2026-09-30',
        '2026-09-30',
        false,
      ));
      expect(p.amount, BigInt.from(320000));
      expect(p.record, 'pay-p1');
      // Under the debt's own name, not its schedule's.
      expect(p.title, 'Phone loan');
    });

    test('a late one keeps both dates; two parts take the second', () {
      final p = paidRowOf(paid, 'debt:schedule:P2');
      expect((p.due, p.paidOn, p.late), ('2026-10-30', '2026-11-02', true));
      expect(p.record, 'pay-p2b');
      expect(p.amount, BigInt.from(320000));
      expect(paidWhen(p, today), ['Paid 2 Nov', 'due 30 Oct']);
    });

    test('a historical part finished by a payment takes its date; a row '
        'paid before tracking alone isn\'t listed', () {
      final p = paidRowOf(paid, 'debt:schedule:H1');
      expect((p.paidOn, p.late), ('2026-09-20', true));
      // What I logged toward it: the payment's part, not the historical one.
      expect(p.amount, BigInt.from(200000));
      expect(paid.where((p) => p.id == 'debt:schedule:H0'), isEmpty);
    });

    test('a reversed payment pays nothing; an open row isn\'t paid', () {
      expect(paid.where((p) => p.id == 'debt:schedule:P3'), isEmpty);
      expect(paid.where((p) => p.id == 'debt:schedule:M1'), isEmpty);
    });

    test('a payment without a scheduled payment sits on its own day', () {
      final p = paidRowOf(paid, 'paid:pay-open');
      expect((p.due, p.paidOn, p.date), (null, '2026-11-08', '2026-11-08'));
      expect(p.amount, BigInt.from(50000));
      expect(p.title, 'Phone loan');
      expect(paidWhen(p, today), ['Paid 8 Nov', 'no due date']);
    });

    test('statements, installment rows and pay-later months', () {
      final statement = paidRowOf(paid, 'statement:stmt');
      expect(
        (statement.due, statement.paidOn, statement.record, statement.late),
        ('2026-10-25', '2026-10-20', 'cardpay', false),
      );
      final row = paidRowOf(paid, 'installment:plan:I1');
      expect((row.due, row.paidOn, row.record), (
        '2026-10-15',
        '2026-10-20',
        'cardpay',
      ));
      expect(paid.where((p) => p.id == 'installment:plan:I2'), isEmpty);
      final payLater = paidRowOf(paid, 'months:card:2026-10');
      expect((payLater.due, payLater.paidOn, payLater.amount), (
        '2026-10-05',
        '2026-10-03',
        BigInt.from(150000),
      ));
      expect(paid.where((p) => p.id == 'months:card:2026-11'), isEmpty);
      // Debts only leaves the cards out.
      expect(
        paidDueSources(
          snapshot(),
          today,
          debtsOnly: true,
        ).every((p) => p.kind == 'Debt due'),
        isTrue,
      );
    });
  });

  group('months behind', () {
    test('back to the oldest scheduled payment, no more than twelve', () {
      expect(oldestReminderDate(snapshot()), '2026-08-30');
      expect(duesMonthsBehind('2026-08-30', today), 3);
      expect(duesMonthsBehind('2026-11-02', today), 0);
      expect(duesMonthsBehind(null, today), 0);
      expect(duesMonthsBehind('2024-01-15', today), 12);
      expect(duesMonthsBehind('2025-11-30', today), 12);
      expect(duesMonthsBehind('2025-12-01', today), 11);
    });

    test('a past month: its own rows, Paid and Missed', () {
      final october = dueMonth(snapshot(), today, '2026-10-01');
      expect(october.past, isTrue);
      // Only October's open row, not every overdue row.
      expect(october.overdue.map((i) => i.source.id), [
        'debt:schedule:M1',
      ]);
      expect(october.missedTotal, BigInt.from(70000));
      expect(october.paid.map((p) => p.id), [
        // Newest paid first; on the same day, by name.
        'debt:schedule:P2',
        'installment:plan:I1',
        'statement:stmt',
        'months:card:2026-10',
      ]);
      expect(october.paidTotal, BigInt.from(320000 + 500000 + 100000 + 150000));
      final august = dueMonth(snapshot(), today, '2026-08-01');
      expect(august.isEmpty, isTrue);
    });

    test('this month: Still due, Overdue and Paid', () {
      final s = snapshot();
      final month = OverviewDues.from(
        overviewDueSources(s, today),
        today,
        DuePeriod.month,
        paid: paidDueSources(s, today),
      );
      expect(month.paid.map((p) => p.id), ['paid:pay-open']);
      expect(month.paidTotal, BigInt.from(50000));
      expect(month.dueLabel, 'Still due this month');
      // P3 and I2 are still due; M1 and November's pay-later are overdue.
      expect(month.upcomingTotal, BigInt.from(320000 + 100000));
      expect(month.overdue.map((i) => i.source.id), [
        'debt:schedule:M1',
        'months:card:2026-11',
      ]);
    });

    test('the next 7 days and this month keep today\'s payment', () {
      final s = snapshot([
        // M1, due in October, paid today; P3 paid today, early.
        payment('pay-m1', today, 'M1,700.00'),
        payment('pay-p3-again', today, 'P3,3200.00'),
      ]);
      final paid = paidDueSources(s, today);
      final sources = overviewDueSources(s, today);
      for (final period in DuePeriod.values) {
        final dues = OverviewDues.from(sources, today, period, paid: paid);
        expect(
          dues.paid.map((p) => p.id),
          containsAll(['debt:schedule:M1', 'debt:schedule:P3']),
          reason: '$period',
        );
        expect(dues.overdue.where((i) => i.source.id == 'debt:schedule:M1'),
            isEmpty);
      }
    });
  });

  group('the card', () {
    testWidgets('a paid row shows on its due date as Paid with its date; '
        'tapping it opens the payment', (tester) async {
      String? opened;
      await pump(tester, card(snapshot(), onPaid: (id) => opened = id));
      await openMonth(tester);
      // November: the payment without a row, on the day it was logged.
      expect(line(['Debt', 'Paid 8 Nov', 'no due date']), findsOneWidget);
      expect(pill('Paid'), findsOneWidget);
      expect(find.text('Still due this month'), findsWidgets);
      expect(
        find.byKey(const ValueKey('due-day-2026-11-08-paid')),
        findsOneWidget,
      );
      // October: the late one says both dates; the statement just one.
      await tester.tap(find.byKey(const ValueKey('dues-month-back')));
      await tester.pumpAndSettle();
      expect(month(tester).data, 'October 2026');
      expect(line(['Debt', 'Paid 2 Nov', 'due 30 Oct']), findsOneWidget);
      expect(line(['Card statement', 'Paid 20 Oct']), findsOneWidget);
      expect(pill('Paid'), findsNWidgets(4));
      // A past month's figures: Paid, and Missed while M1 is open.
      final figures = find.byKey(const ValueKey('dues-figures'));
      expect(
        find.descendant(of: figures, matching: find.text('Paid')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: figures, matching: find.text('Missed')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: figures, matching: find.text('₱10700.00')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: figures, matching: find.text('₱700.00')),
        findsOneWidget,
      );
      // A day with only paid payments has a check; one with both, the
      // late icon and the check.
      expect(
        find.byKey(const ValueKey('due-day-2026-10-30-paid')),
        findsOneWidget,
      );
      // Paid comes after what's still due.
      expect(
        tester.getTopLeft(find.text('Overdue').first).dy,
        lessThan(tester.getTopLeft(find.text('Paid').last).dy),
      );
      await tester.ensureVisible(
        line(['Debt', 'Paid 2 Nov', 'due 30 Oct']),
      );
      await tester.tap(line(['Debt', 'Paid 2 Nov', 'due 30 Oct']));
      expect(opened, 'pay-p2b');
      expect(tester.takeException(), isNull);
    });

    testWidgets('‹ stops at the oldest scheduled payment; Today comes back', (
      tester,
    ) async {
      await pump(tester, card(snapshot()));
      await openMonth(tester);
      expect(find.byKey(const ValueKey('dues-month-now')), findsNothing);
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.byKey(const ValueKey('dues-month-back')));
        await tester.pumpAndSettle();
      }
      expect(month(tester).data, 'August 2026');
      expect(
        tester
            .widget<AppIconButton>(
              find.byKey(const ValueKey('dues-month-back')),
            )
            .onPressed,
        isNull,
      );
      // August: only the payment made before tracking, which has no date.
      expect(find.text('Nothing paid or due in August'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('dues-month-now')));
      await tester.pumpAndSettle();
      expect(month(tester).data, 'November 2026');
      expect(tester.takeException(), isNull);
    });

    testWidgets('the phone\'s swipe goes back and forward', (tester) async {
      await pump(tester, card(snapshot()));
      await openMonth(tester);
      final calendar = find.byType(DueCalendar);
      await tester.fling(calendar, const Offset(300, 0), 1000);
      await tester.pumpAndSettle();
      expect(month(tester).data, 'October 2026');
      await tester.fling(calendar, const Offset(300, 0), 1000);
      await tester.pumpAndSettle();
      expect(month(tester).data, 'September 2026');
      await tester.fling(calendar, const Offset(-300, 0), 1000);
      await tester.pumpAndSettle();
      expect(month(tester).data, 'October 2026');
      await tester.fling(calendar, const Offset(-300, 0), 1000);
      await tester.pumpAndSettle();
      await tester.fling(calendar, const Offset(-300, 0), 1000);
      await tester.pumpAndSettle();
      expect(month(tester).data, 'December 2026');
      expect(tester.takeException(), isNull);
    });

    testWidgets('the next 7 days keep today\'s payment', (tester) async {
      final s = snapshot([payment('pay-m1', today, 'M1,700.00')]);
      await pump(tester, card(s));
      expect(find.text('Next 7 days'), findsOneWidget);
      expect(line(['Debt', 'Paid 10 Nov', 'due 10 Oct']), findsOneWidget);
      expect(pill('Paid'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Hide amounts hides the paid amounts', (tester) async {
      await pump(
        tester,
        card(snapshot(), format: (_) => 'Amount hidden', hidden: true),
      );
      await openMonth(tester);
      await tester.tap(find.byKey(const ValueKey('dues-month-back')));
      await tester.pumpAndSettle();
      expect(pill('Paid'), findsNWidgets(4));
      expect(find.textContaining('₱'), findsNothing);
      expect(find.text('Amount hidden'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the List view lists Paid after what\'s still due', (
      tester,
    ) async {
      await pump(tester, card(snapshot()));
      await openMonth(tester);
      await tester.tap(find.byKey(const ValueKey('dues-month-back')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('dues-view')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey(DuesView.list)));
      await tester.pumpAndSettle();
      final table = find.byKey(const ValueKey('dues-list'));
      expect(
        find.descendant(of: table, matching: pill('Paid')),
        findsNWidgets(4),
      );
      expect(
        tester.getTopLeft(
          find.descendant(of: table, matching: pill('Overdue')),
        ).dy,
        lessThan(
          tester.getTopLeft(
            find.descendant(of: table, matching: pill('Paid')).first,
          ).dy,
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });
}
