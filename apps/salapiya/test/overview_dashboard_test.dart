import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/app/overview_cards.dart';
import 'package:salapiya/app/overview_controls.dart';
import 'package:salapiya/app/overview_dashboard.dart';
import 'package:salapiya/app/overview_data.dart';
import 'package:salapiya/finance/card_data.dart';
import 'package:salapiya/finance/credit_data.dart' show isPayLater;
import 'package:salapiya/finance/planning_cards.dart';
import 'package:salapiya/finance/planning_data.dart';
import 'package:salapiya/app/overview_demo.dart';
import 'package:salapiya/finance/money_data.dart' show moneyActivity;
import 'package:salapiya/prototype/scenarios.dart';
import 'package:salapiya/design_system/kit/kit.dart';
import 'package:salapiya/design_system/theme.dart';
import 'package:salapiya/local/finance_domain.dart';
import 'package:salapiya/life/groceries_source.dart' show MemoryGroceries;
import 'package:salapiya/life/life_data.dart' show taskRows;
import 'package:salapiya/life/life_demo.dart' show demoLife;
import 'package:salapiya/life/meals_source.dart'
    show MealsSource, seedMealsSample;
import 'package:salapiya/shared/group_plan_data.dart' show GroupPlan;
import 'package:salapiya/shared/group_tools.dart' show taskGroups;
import 'package:salapiya/shared/shared_data.dart'
    show PaymentStatus, sharedPaymentRows, sharedStanding;
import 'package:salapiya/shared/shared_demo.dart';
import 'package:salapiya/shared/shared_header.dart' show standingLine;
import 'package:salapiya/shared/shared_hub.dart';

/// Wednesday. Its ISO week runs Mon 26 Oct – Sun 1 Nov 2026.
const today = '2026-10-28';

const empty = LocalSnapshot(
  owner: 'owner',
  version: 0,
  accounts: [],
  categories: [],
  revisions: [],
);

FinancialReminderSource due(String date, {String kind = 'Debt due'}) =>
    FinancialReminderSource(
      'id-$date-$kind',
      '1',
      'source',
      'Item $date',
      date,
      BigInt.from(150000),
      kind,
    );

String amount(BigInt v) => '₱${phpDecimal(v)}';

Finder pill(String label) =>
    find.byWidgetPredicate((w) => w is StatusPill && w.label == label);

LocalRevision revision(String id, String kind, Map<String, String> values) =>
    LocalRevision(
      id: id,
      actionId: id,
      kind: kind,
      change: 'create',
      date: '2026-09-01',
      title: 'Phone loan',
      amount: BigInt.from(960000),
      values: values,
      postings: const [],
      number: 1,
    );

final debt = revision('debt', 'debtImport', const {});
final schedule = revision('schedule', 'debtSchedule', {
  'debt': 'debt',
  'schedule': debtCadenceRows(
    firstDue: '2026-09-30',
    frequency: 'monthly',
    installmentAmount: '3200.00',
    count: 3,
  ),
});
List<FinanceScheduleRow> get rows =>
    financeSchedule(schedule.values['schedule']!);

Future<void> pump(WidgetTester tester, Widget child) async {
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

void main() {
  group('periods', () {
    test('Life\'s week runs Monday to Sunday; the dues\' next 7 days start '
        'today; a month is the calendar month', () {
      expect(duePeriodRange(today, DuePeriod.week), (
        '2026-10-26',
        '2026-11-01',
      ));
      expect(duePeriodRange('2026-10-26', DuePeriod.week).$1, '2026-10-26');
      expect(duePeriodRange('2026-11-01', DuePeriod.week).$2, '2026-11-01');
      // 0.9, §7: on a Friday, Monday and Tuesday are in the next 7 days.
      expect(duesRange('2026-12-11', DuePeriod.week), (
        '2026-12-11',
        '2026-12-17',
      ));
      expect(DuePeriod.week.label, 'Next 7 days');
      expect(duePeriodRange(today, DuePeriod.month), (
        '2026-10-01',
        '2026-10-31',
      ));
      expect(duesRange(today, DuePeriod.month), ('2026-10-01', '2026-10-31'));
      expect(monthEnd('2028-02-10'), '2028-02-29');
      expect(monthEnd('2026-12-31'), '2026-12-31');
    });
  });

  group('dues', () {
    test('empty data', () {
      final week = OverviewDues.from(const [], today, DuePeriod.week);
      expect(week.isEmpty, isTrue);
      expect(week.overdueTotal, BigInt.zero);
      expect(week.upcomingTotal, BigInt.zero);
      expect(week.days.map((d) => d.$1), [
        '2026-10-28',
        '2026-10-29',
        '2026-10-30',
        '2026-10-31',
        '2026-11-01',
        '2026-11-02',
        '2026-11-03',
      ]);
      expect(
        OverviewDues.from(const [], today, DuePeriod.month).days,
        hasLength(31),
      );
    });

    test('due today is listed, not overdue', () {
      final week = OverviewDues.from([due(today)], today, DuePeriod.week);
      expect(week.overdue, isEmpty);
      expect(week.upcoming.single.status, DebtDueStatus.dueToday);
      expect(week.upcoming.single.days, 0);
    });

    test('overdue by one day is only under Overdue', () {
      final week = OverviewDues.from(
        [due('2026-10-27', kind: 'Card statement due')],
        today,
        DuePeriod.week,
      );
      expect(week.upcoming, isEmpty);
      expect(week.overdue.single.status, DebtDueStatus.overdue);
      expect(week.overdue.single.days, -1);
      expect(week.overdueTotal, BigInt.from(150000));
    });

    test('items exactly on the 7 days\' and month boundaries', () {
      final sources = [
        due('2026-10-26'), // Monday of this week, before today: overdue
        due('2026-10-01'), // first of the month, before today: overdue
        due('2026-10-31'), // last of the month
        due('2026-11-01'), // Sunday
        due('2026-11-03'), // the seventh day, counting today
        due('2026-11-04'), // the eighth
      ];
      final week = OverviewDues.from(sources, today, DuePeriod.week);
      final month = OverviewDues.from(sources, today, DuePeriod.month);
      expect(week.overdue.map((i) => i.date), ['2026-10-01', '2026-10-26']);
      expect(week.upcoming.map((i) => i.date), [
        '2026-10-31',
        '2026-11-01',
        '2026-11-03',
      ]);
      expect(month.overdue.map((i) => i.date), ['2026-10-01', '2026-10-26']);
      expect(month.upcoming.map((i) => i.date), ['2026-10-31']);
      expect(week.upcomingTotal, BigInt.from(450000));
      // Overdue rows on a day of the period show on its calendar day too.
      expect(
        month.days.firstWhere((d) => d.$1 == '2026-10-26').$2.single.days,
        -2,
      );
    });
  });

  group('debt progress', () {
    test('partly paid, by the schedule', () {
      final p = DebtProgress(
        debt,
        DebtDueSummary(
          schedule,
          [(rows[1], BigInt.from(120000)), (rows[2], rows[2].amount)],
          today,
          7,
        ),
        BigInt.from(640000),
      );
      expect((p.done, p.total), (1, 3));
      expect(p.scheduledTotal, BigInt.from(960000));
      expect(p.scheduledLeft, BigInt.from(440000));
      expect(p.fraction, closeTo(520000 / 960000, 1e-9));
      expect(p.statusLabel, 'Due soon');
      expect(
        DebtProgressCard.progressLine(p, amount),
        '1 of 3 payments logged · ₱4400.00 of ₱9600.00 left',
      );
    });

    test('fully paid off', () {
      final p = DebtProgress(
        debt,
        DebtDueSummary(schedule, const [], today, 7),
        BigInt.zero,
      );
      expect(p.finished, isTrue);
      expect((p.done, p.total), (3, 3));
      expect(p.scheduledLeft, BigInt.zero);
      expect(p.fraction, 1);
      expect(p.statusLabel, 'Settled');
      expect(DebtProgressCard.progressLine(p, amount), 'All 3 payments logged');
      final closed = DebtProgress(
        debt,
        DebtDueSummary(schedule, const [], today, 7, closed: true),
        BigInt.zero,
      );
      expect(closed.statusLabel, 'Closed');
      expect(closed.fraction, 1);
      expect(
        DebtProgressCard.progressLine(closed, amount),
        'Closed with a payoff',
      );
    });

    test('no schedule has no bar', () {
      final p = DebtProgress(
        debt,
        const DebtDueSummary(null, [], today, 7),
        BigInt.from(100),
      );
      expect(p.fraction, isNull);
      expect(p.statusLabel, 'Schedule not set');
      expect(
        DebtProgressCard.progressLine(p, amount),
        'No payment schedule yet',
      );
    });
  });

  group('money derivations', () {
    test('empty data adds up to zero, never invents values', () {
      expect(overviewDebtProgress(empty, today), isEmpty);
      expect(activeBudgets(empty, today), isEmpty);
      expect(
        spendingByCategory(empty, '2026-10-01', today, (_) => ''),
        isEmpty,
      );
      expect(dailySpending(empty, '2026-10-01', today), hasLength(28));
      final owed = debtBalanceByMonth(empty, today);
      expect(owed.map((p) => p.$1), [
        '2026-05-31',
        '2026-06-30',
        '2026-07-31',
        '2026-08-31',
        '2026-09-30',
        today,
      ]);
      expect(owed.every((p) => p.$2 == BigInt.zero), isTrue);
      final comparison = SpendingComparison(empty, today);
      expect(comparison.difference, BigInt.zero);
      expect(
        overviewInsights(
          week: OverviewDues.from(const [], today, DuePeriod.week),
          comparison: comparison,
          categories: const [],
          budgets: const [],
          amount: amount,
        ),
        isEmpty,
      );
    });

    test('last month stops at its own last day', () {
      final march = SpendingComparison(empty, '2026-03-31');
      expect(
        (march.previousStart, march.previousEnd),
        ('2026-02-01', '2026-02-28'),
      );
      final october = SpendingComparison(empty, today);
      expect(october.previousEnd, '2026-09-28');
    });

    test('budgets use exact basis points; a zero limit has none', () {
      final b = BudgetProgress(
        revision('b', 'budget', const {}),
        BigInt.from(433276),
      );
      expect(b.basisPoints, 4513);
      expect(BudgetsCard.percent(b.basisPoints!), '45.13%');
      expect(BudgetsCard.percent(5), '0.05%');
      final zero = BudgetProgress(
        LocalRevision(
          id: 'z',
          actionId: 'z',
          kind: 'budget',
          change: 'create',
          date: today,
          title: 'Zero',
          amount: BigInt.zero,
          values: const {},
          postings: const [],
          number: 1,
        ),
        BigInt.from(100),
      );
      expect(zero.basisPoints, isNull);
      expect(zero.over, BigInt.from(100));
    });

    test('insights state overdue and due counts in plain words', () {
      final week = OverviewDues.from(
        [due('2026-10-27'), due(today), due('2026-10-30')],
        today,
        DuePeriod.week,
      );
      expect(
        overviewInsights(
          week: week,
          comparison: null,
          categories: [('Food', BigInt.from(100))],
          budgets: const [],
          amount: amount,
        ),
        [
          '1 payment is overdue, ₱1500.00 in total.',
          '2 payments are due in the next 7 days, ₱3000.00 in total.',
          'Your largest spending category this month is Food.',
        ],
      );
      // Hidden amounts leave the amounts out of the sentences.
      expect(
        overviewInsights(
          week: week,
          comparison: null,
          categories: [('Food', BigInt.from(100))],
          budgets: const [],
          amount: (_) => 'Amount hidden',
          hidden: true,
        ),
        [
          '1 payment is overdue.',
          '2 payments are due in the next 7 days.',
          'Your largest spending category this month is Food.',
        ],
      );
    });
  });

  group('dues card', () {
    testWidgets('empty data in both periods', (tester) async {
      final none = OverviewDues.from(const [], today, DuePeriod.week);
      await pump(
        tester,
        DuesCard(
          week: none,
          month: OverviewDues.from(const [], today, DuePeriod.month),
          amount: amount,
          onOpen: (_) {},
        ),
      );
      expect(find.text('Nothing due in the next 7 days'), findsOneWidget);
      await tester.tap(find.text('This month'));
      await tester.pump();
      expect(find.text('Nothing due this month'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    // Review of milestone 13: This month steps through the next twelve.
    test('months ahead: dates, words and the year end', () {
      expect(addMonths('2026-11-26', 1), '2026-12-01');
      expect(addMonths('2026-12-31', 1), '2027-01-01');
      expect(addMonths('2026-01-31', 12), '2027-01-01');
      expect(addMonths('2028-02-29', 0), '2028-02-01');
      expect(monthWords('2026-12-01', '2026-11-26'), 'December');
      expect(monthWords('2027-01-01', '2026-11-26'), 'January 2027');
      expect(shortMonthWords('2026-12-01'), 'Dec 2026');
      expect(shortMonthWords('2027-05-01'), 'May 2027');
      final dues = OverviewDues.ahead(
        [due('2026-10-26'), due('2026-11-03'), due('2026-11-30')],
        today,
        '2026-11-01',
        expected: [due('2026-11-15', kind: 'Recurring expectation')],
      );
      expect(dues.dueLabel, 'Due in November');
      // Overdue stays on top whatever month is shown.
      expect(dues.overdue.map((i) => i.date), ['2026-10-26']);
      expect(dues.upcoming.map((i) => i.date), ['2026-11-03', '2026-11-30']);
      // Expected is listed by date but never counted.
      expect(dues.upcomingTotal, BigInt.from(300000));
      expect(dues.coming.map((i) => i.date), [
        '2026-11-03',
        '2026-11-15',
        '2026-11-30',
      ]);
      expect(dues.coming[1].expected, isTrue);
    });

    test('a month ahead of the demo sample', () {
      final s = demoOverviewSnapshot(today);
      final now = OverviewDues.from(
        overviewDueSources(s, today),
        today,
        DuePeriod.month,
      );
      for (var n = 1; n <= duesMonthsAhead; n++) {
        final m = addMonths(today, n);
        final dues = dueMonth(s, today, m);
        expect(dues.start, m);
        expect(dues.overdue.length, now.overdue.length, reason: m);
        for (final i in dues.coming) {
          expect(i.date.compareTo(dues.start) >= 0, isTrue, reason: m);
          expect(i.date.compareTo(dues.end) <= 0, isTrue, reason: m);
        }
        // A date already added is never Expected as well.
        final added = {for (final i in dues.upcoming) i.source.id};
        expect(
          dues.expected.where((i) => added.contains(i.source.id)),
          isEmpty,
        );
        // Debts only: no card, bill or Expected rows.
        final debts = dueMonth(s, today, m, debtsOnly: true);
        expect(debts.expected, isEmpty);
        expect(debts.coming.every((i) => i.source.kind == 'Debt due'), isTrue);
      }
    });

    testWidgets('This month steps ahead with its arrows and comes back', (
      tester,
    ) async {
      final s = demoOverviewSnapshot(today);
      final sources = overviewDueSources(s, today);
      await pump(
        tester,
        DuesCard(
          week: OverviewDues.from(sources, today, DuePeriod.week),
          month: OverviewDues.from(sources, today, DuePeriod.month),
          amount: amount,
          onOpen: (_) {},
          monthAhead: (m) => dueMonth(s, today, m),
        ),
      );
      // No arrows on This week.
      expect(find.byKey(const ValueKey('dues-month')), findsNothing);
      await tester.tap(find.text('This month'));
      await tester.pump();
      // The month slides in from the right, as a swipe would bring it.
      // It starts after the frame that builds it, then takes long.
      await tester.pump(Motion.long);
      await tester.pump(Motion.long);
      Text month() =>
          tester.widget<Text>(find.byKey(const ValueKey('dues-month')));
      expect(month().data, 'October 2026');
      expect(find.byKey(const ValueKey('dues-month-now')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('dues-month-next')));
      await tester.pump();
      expect(month().data, 'November 2026');
      expect(find.text('Due in November'), findsWidgets);
      // Today sits on the month's own row, never under it.
      expect(
        tester.getCenter(find.byKey(const ValueKey('dues-month-now'))).dy,
        moreOrLessEquals(
          tester.getCenter(find.byKey(const ValueKey('dues-month'))).dy,
          epsilon: 1,
        ),
      );
      for (var i = 1; i < duesMonthsAhead; i++) {
        await tester.tap(find.byKey(const ValueKey('dues-month-next')));
        await tester.pump();
      }
      expect(month().data, 'October 2027');
      // Twelve ahead is as far as it goes.
      final next = tester.widget<AppIconButton>(
        find.byKey(const ValueKey('dues-month-next')),
      );
      expect(next.onPressed, isNull);
      await tester.tap(find.byKey(const ValueKey('dues-month-now')));
      await tester.pump();
      expect(month().data, 'October 2026');
      expect(tester.takeException(), isNull);
    });

    testWidgets('a swipe on the calendar changes the month; elsewhere, '
        'the period', (tester) async {
      final s = demoOverviewSnapshot(today);
      final sources = overviewDueSources(s, today);
      // `pump` builds the Android theme, where swipes are on.
      await pump(
        tester,
        DuesCard(
          week: OverviewDues.from(sources, today, DuePeriod.week),
          month: OverviewDues.from(sources, today, DuePeriod.month),
          amount: amount,
          onOpen: (_) {},
          monthAhead: (m) => dueMonth(s, today, m),
        ),
      );
      await tester.tap(find.text('This month'));
      await tester.pumpAndSettle();
      Text month() =>
          tester.widget<Text>(find.byKey(const ValueKey('dues-month')));
      final calendar = find.byType(DueCalendar);
      // Leftward: the next month; again; then rightward: back one.
      await tester.fling(calendar, const Offset(-300, 0), 1000);
      await tester.pumpAndSettle();
      expect(month().data, 'November 2026');
      await tester.fling(calendar, const Offset(-300, 0), 1000);
      await tester.pumpAndSettle();
      expect(month().data, 'December 2026');
      await tester.fling(calendar, const Offset(300, 0), 1000);
      await tester.pumpAndSettle();
      expect(month().data, 'November 2026');
      // This month is as far back as it goes.
      await tester.fling(calendar, const Offset(300, 0), 1000);
      await tester.pumpAndSettle();
      await tester.fling(calendar, const Offset(300, 0), 1000);
      await tester.pumpAndSettle();
      expect(month().data, 'October 2026');
      expect(find.byKey(const ValueKey('dues-month')), findsOneWidget);
      // Outside the calendar a rightward swipe still goes to This week,
      // which has no months.
      await tester.fling(find.byType(DueFigures), const Offset(300, 0), 1000);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('dues-month')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Today ends the month row; the month stays on one line', (
      tester,
    ) async {
      final s = demoOverviewSnapshot(today);
      final sources = overviewDueSources(s, today);
      for (final (platform, width) in [
        (TargetPlatform.windows, 520.0),
        (TargetPlatform.windows, 1440.0),
        (TargetPlatform.android, 360.0),
        (TargetPlatform.android, 412.0),
      ]) {
        tester.view.physicalSize = Size(width, 1600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            themeAnimationDuration: Duration.zero,
            theme: SalapiyaTheme.build(Brightness.light, platform: platform),
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(Space.lg),
                child: DuesCard(
                  key: UniqueKey(),
                  week: OverviewDues.from(sources, today, DuePeriod.week),
                  month: OverviewDues.from(sources, today, DuePeriod.month),
                  amount: amount,
                  onOpen: (_) {},
                  monthAhead: (m) => dueMonth(s, today, m),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('This month'));
        await tester.pumpAndSettle();
        // December: a long month name.
        for (var i = 0; i < 2; i++) {
          await tester.tap(find.byKey(const ValueKey('dues-month-next')));
          await tester.pumpAndSettle();
        }
        final month = find.byKey(const ValueKey('dues-month'));
        // The full name, or "Dec 2026" where it doesn't fit.
        expect(
          tester.widget<Text>(month).data,
          anyOf('December 2026', 'Dec 2026'),
        );
        expect(tester.widget<Text>(month).semanticsLabel, 'December 2026');
        // One line: no taller than the style's own line.
        final style = tester.widget<Text>(month).style!;
        expect(
          tester.getSize(month).height,
          lessThan(style.fontSize! * 2),
          reason: '$platform',
        );
        // Today ends where the card's content ends.
        expect(
          tester.getRect(find.byKey(const ValueKey('dues-month-now'))).right,
          moreOrLessEquals(
            tester.getRect(find.byType(DueFigures)).right,
            epsilon: 1,
          ),
          reason: '$platform',
        );
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('overdue rows sit on top; a day filters the list', (
      tester,
    ) async {
      final sources = [
        due('2026-10-27'),
        due(today),
        due('2026-10-31'),
        due('2026-11-01'),
      ];
      FinancialReminderSource? opened;
      await pump(
        tester,
        DuesCard(
          week: OverviewDues.from(sources, today, DuePeriod.week),
          month: OverviewDues.from(sources, today, DuePeriod.month),
          amount: amount,
          onOpen: (s) => opened = s,
        ),
      );
      expect(find.text('Overdue'), findsWidgets);
      expect(find.text('Due in the next 7 days'), findsWidgets);
      expect(find.textContaining('1 day overdue'), findsOneWidget);
      expect(pill('Due today'), findsOneWidget);
      final overdueRow = tester.getTopLeft(find.text('Item 2026-10-27'));
      final todayRow = tester.getTopLeft(find.text('Item $today'));
      expect(overdueRow.dy, lessThan(todayRow.dy));
      expect(find.text('Item 2026-11-01'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('due-day-2026-10-31')));
      await tester.pump();
      expect(find.text('Item 2026-10-31'), findsOneWidget);
      expect(find.text('Item $today'), findsNothing);
      expect(find.text('Item 2026-10-27'), findsNothing);

      await tester.tap(find.text('This month'));
      await tester.pump();
      // It starts after the frame that builds it, then takes long; the
      // view leaving goes once it's done, on the frame after.
      await tester.pump(Motion.long);
      await tester.pump(Motion.long);
      await tester.pump(Motion.quick);
      await tester.pump();
      expect(find.text('Item 2026-11-01'), findsNothing);
      expect(find.text('Item 2026-10-31'), findsOneWidget);

      await tester.ensureVisible(find.text('Item 2026-10-31'));
      await tester.pump();
      await tester.tap(find.text('Item 2026-10-31'));
      expect(opened?.date, '2026-10-31');
      expect(tester.takeException(), isNull);
    });

    testWidgets('list view: every item in one table, with the total', (
      tester,
    ) async {
      final sources = [
        due('2026-10-27'),
        due(today),
        due('2026-10-31'),
        due('2026-11-01'),
      ];
      await pump(
        tester,
        DuesCard(
          week: OverviewDues.from(sources, today, DuePeriod.week),
          month: OverviewDues.from(sources, today, DuePeriod.month),
          amount: amount,
          onOpen: (_) {},
          shown: 1,
        ),
      );
      // The layout choice sits in the corner menu.
      await tester.tap(find.byKey(const ValueKey('dues-view')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey(DuesView.calendar)), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey(DuesView.list)));
      await tester.pumpAndSettle();
      final table = find.byKey(const ValueKey('dues-list'));
      expect(table, findsOneWidget);
      // No calendar and no "Show all": every item is listed.
      expect(find.byType(DueCalendar), findsNothing);
      expect(find.textContaining('Show all'), findsNothing);
      for (final date in ['2026-10-27', today, '2026-10-31', '2026-11-01']) {
        expect(
          find.descendant(of: table, matching: find.text('Item $date')),
          findsOneWidget,
        );
      }
      expect(find.text('Due date'), findsOneWidget);
      expect(find.text('Total due'), findsOneWidget);
      expect(find.text('₱6000.00'), findsOneWidget);
      expect(
        find.textContaining('Next 7 days · 28 Oct – 3 Nov'),
        findsOneWidget,
      );
      // Amounts end at the same x on every row.
      expect({
        for (final e
            in find
                .descendant(of: table, matching: find.byType(MoneyAmount))
                .evaluate())
          tester.getTopRight(find.byWidget(e.widget)).dx,
      }, hasLength(1));
      await tester.tap(find.text('This month'));
      await tester.pump();
      // The old view slides out first.
      await tester.pump(Motion.long);
      await tester.pump(Motion.long);
      await tester.pump(Motion.quick);
      await tester.pump();
      expect(find.text('Item 2026-11-01'), findsNothing);
      expect(find.textContaining('This month · 1–31 Oct'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('incomplete history shows "Not available yet"', (tester) async {
      final none = OverviewDues.from(const [], today, DuePeriod.week);
      await pump(
        tester,
        DuesCard(
          week: none,
          month: none,
          amount: amount,
          onOpen: (_) {},
          available: false,
        ),
      );
      expect(find.text('Not available yet'), findsOneWidget);
    });
  });

  group('category donut', () {
    // 60%, 30% and 10%: from 12 o'clock clockwise, Food runs to 216°, Bills
    // to 324°. 3 o'clock is in Food, 9 o'clock in Bills.
    Future<Offset> pumpCard(WidgetTester tester) async {
      await pump(
        tester,
        CategoryCard(
          categories: [
            ('Food', BigInt.from(600)),
            ('Bills', BigInt.from(300)),
            ('Fees', BigInt.from(100)),
          ],
          amount: amount,
          caption: '1–28 Oct',
          onOpen: () {},
        ),
      );
      return tester.getCenter(find.byType(OverviewDonut));
    }

    // The selection shows in the hole: name, share and amount.
    void showing(String name, String share, String value) {
      final hole = find.byKey(const ValueKey('category-selected'));
      for (final t in [name, share, value]) {
        expect(
          find.descendant(of: hole, matching: find.text(t)),
          findsOneWidget,
        );
      }
    }

    // Halfway across the ring.
    const ring = Space.xxxl + Space.lg + Space.xxs;

    testWidgets('tapping a section shows it; tapping the hole clears it', (
      tester,
    ) async {
      final center = await pumpCard(tester);
      expect(find.text('Top category'), findsOneWidget);
      await tester.tapAt(center + const Offset(ring, 0));
      await tester.pump();
      showing('Food', '60.0%', '₱6.00');
      await tester.tapAt(center + const Offset(-ring, 0));
      await tester.pump();
      showing('Bills', '30.0%', '₱3.00');
      await tester.tapAt(center);
      await tester.pump();
      expect(find.byKey(const ValueKey('category-selected')), findsNothing);
      expect(find.text('Top category'), findsOneWidget);
    });

    testWidgets('hovering a section shows it until the pointer leaves', (
      tester,
    ) async {
      final center = await pumpCard(tester);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(center + const Offset(-ring, 0));
      await tester.pump();
      showing('Bills', '30.0%', '₱3.00');
      await mouse.moveTo(Offset.zero);
      await tester.pump();
      expect(find.text('Top category'), findsOneWidget);
    });

    testWidgets('legend names sit centered beside the share and amount', (
      tester,
    ) async {
      for (final (platform, width) in [
        (TargetPlatform.windows, 1440.0),
        (TargetPlatform.android, 412.0),
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            themeAnimationDuration: Duration.zero,
            theme: SalapiyaTheme.build(Brightness.light, platform: platform),
            home: Scaffold(
              body: SingleChildScrollView(
                child: SizedBox(
                  // The Spending tab's share of a Windows row, or a phone.
                  width: platform == TargetPlatform.windows ? 560 : width,
                  child: CategoryCard(
                    categories: [
                      ('Food', BigInt.from(831750)),
                      ('Bills', BigInt.from(2500)),
                    ],
                    amount: amount,
                    caption: '1–28 Oct',
                    onOpen: () {},
                  ),
                ),
              ),
            ),
          ),
        );
        for (final (i, name) in ['Food', 'Bills'].indexed) {
          final row = find.byKey(ValueKey('category-$i'));
          final label = tester.getRect(
            find.descendant(of: row, matching: find.text(name)),
          );
          final share = tester.getRect(
            find.descendant(of: row, matching: find.textContaining('%')),
          );
          final money = tester.getRect(
            find.descendant(of: row, matching: find.byType(MoneyAmount)),
          );
          final right = share.expandToInclude(money);
          expect(
            label.center.dy,
            moreOrLessEquals(right.center.dy, epsilon: .5),
            reason: '$platform $name',
          );
        }
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('a legend row selects its section too', (tester) async {
      await pumpCard(tester);
      await tester.tap(find.byKey(const ValueKey('category-2')));
      await tester.pump();
      showing('Fees', '10.0%', '₱1.00');
      expect(
        tester
            .widget<PieChart>(find.byType(PieChart))
            .data
            .sections
            .map((s) => s.radius),
        [Space.lg, Space.lg, Space.lg + Space.xs],
      );
    });
  });

  testWidgets('payoff card: a paid-off debt is Settled with a full bar', (
    tester,
  ) async {
    await pump(
      tester,
      DebtProgressCard(
        debts: [
          DebtProgress(
            debt,
            DebtDueSummary(schedule, const [], today, 7),
            BigInt.zero,
          ),
        ],
        amount: amount,
        onOpen: () {},
      ),
    );
    expect(pill('Settled'), findsOneWidget);
    expect(find.text('All 3 payments logged'), findsOneWidget);
    // The pill sits on the name’s line, not under it.
    expect(
      (tester.getCenter(pill('Settled')).dy -
              tester.getCenter(find.text(debt.title)).dy)
          .abs(),
      lessThan(Space.sm),
    );
    final bar = tester.widget<SegmentBar>(find.byType(SegmentBar));
    expect((bar.done, bar.total), (3, 3));
    await pump(
      tester,
      DebtProgressCard(debts: const [], amount: amount, onOpen: () {}),
    );
    expect(find.text('No debts yet'), findsOneWidget);
  });

  group('owner review helpers', () {
    test('changes and shares are whole basis points, rounded toward zero', () {
      expect(changeBasisPoints(BigInt.from(110), BigInt.from(100)), 1000);
      expect(changeBasisPoints(BigInt.from(90), BigInt.from(100)), -1000);
      expect(changeBasisPoints(BigInt.from(1), BigInt.from(3)), -6666);
      expect(changeBasisPoints(BigInt.one, BigInt.zero), isNull);
      // Nothing then and nothing now is no change, not "New".
      expect(changeBasisPoints(BigInt.zero, BigInt.zero), 0);
      expect(percentLabel(-6666), '66.6%');
      expect(percentLabel(42), '0.4%');
      expect(shareBasisPoints(BigInt.one, BigInt.from(3)), 3333);
      expect(shareBasisPoints(BigInt.one, BigInt.zero), isNull);
      expect(ChangeLine.spoken(1000, 'vs 1–28 Sep'), 'Up 10.0% vs 1–28 Sep');
      expect(
        ChangeLine.spoken(null, 'vs 1–28 Sep'),
        'No earlier amount vs 1–28 Sep',
      );
    });

    test('category shares keep the top five and group the rest', () {
      final many = [
        for (var i = 7; i > 0; i--) ('C$i', BigInt.from(i * 100)),
        ('Refunded', BigInt.from(-50)),
      ];
      final shares = categoryShares(many);
      expect(shares.map((s) => s.$1), ['C7', 'C6', 'C5', 'C4', 'C3', 'Other']);
      expect(shares.last.$2, BigInt.from(300));
      expect(categoryShares(many.take(6).toList()), hasLength(6));
    });

    test('budget totals skip zero limits', () {
      final totals = budgetTotals([
        BudgetProgress(revision('a', 'budget', const {}), BigInt.from(480000)),
        BudgetProgress(
          LocalRevision(
            id: 'z',
            actionId: 'z',
            kind: 'budget',
            change: 'create',
            date: today,
            title: 'Zero',
            amount: BigInt.zero,
            values: const {},
            postings: const [],
            number: 1,
          ),
          BigInt.from(100),
        ),
      ]);
      expect(totals.limit, BigInt.from(960000));
      expect(totals.spent, BigInt.from(480000));
      expect(totals.basisPoints, 5000);
      expect(budgetTotals(const []).basisPoints, isNull);
    });
  });

  group('demo sample', () {
    // Week and month edges, a year end and both kinds of February.
    final days = [
      for (
        var d = '2026-10-24';
        d.compareTo('2026-11-09') <= 0;
        d = addCivilDays(d, 1)
      )
        d,
      '2026-12-31', '2027-01-01', '2027-02-28', '2027-03-01', //
      '2028-02-28', '2028-02-29', '2028-03-01',
    ];
    test('replays through the real rules on any day', () {
      for (final day in days) {
        final s = demoOverviewSnapshot(day);
        final ids = [for (final a in s.accounts) a.id];
        expect(ids, hasLength(4), reason: day);
        for (final id in ids) {
          for (final b in balanceByDay(s, [id], addCivilDays(day, -69), day)) {
            expect(b.$2 >= BigInt.zero, isTrue, reason: '$day $id ${b.$1}');
          }
        }
        expect(
          balanceByDay(s, ids, day, day).single.$2,
          sumMinor(ids.map((id) => s.balance(id, through: day))),
        );
        // Today the accounts hold the demo balances, as Money shows them.
        expect(
          [for (final id in ids) phpDecimal(s.balance(id, through: day))],
          ['1250.00', '24850.50', '3200.25', '0.00'],
          reason: day,
        );
        final week = OverviewDues.from(
          overviewDueSources(s, day),
          day,
          DuePeriod.week,
        );
        expect(week.overdue.map((i) => i.days), contains(-3), reason: day);
        final progress = overviewDebtProgress(s, day);
        expect(progress.map((p) => p.statusLabel), contains('Settled'));
        expect(progress.map((p) => p.statusLabel), contains('Overdue'));
        expect(activeBudgets(s, day), hasLength(6));
        final cards = CardsSummary(cardRows(s, day));
        // Three cards and, since 16.7, two pay-later accounts.
        expect(cards.cards, hasLength(5));
        expect(cards.cards.where((c) => isPayLater(c.card)), hasLength(2));
        expect(cards.cards.any((c) => c.over > BigInt.zero), isTrue);
        expect(cards.credit, BigInt.from(30000));
        expect(cardDues(s, day).any((d) => d.statement), isTrue);
        expect(cardDues(s, day).any((d) => !d.statement), isTrue);
        final goals = goalRows(s, day).map((g) => g.funding).toSet();
        expect(goals, contains(GoalFunding.funded));
        expect(goals, contains(GoalFunding.shared));
        expect(goals, contains(GoalFunding.partly));
        expect(recurringRows(s, day), hasLength(5));
        expect(upcomingRows(s, day).any((r) => r.expected), isTrue);
        expect(spendingBetween(s, monthStart(day), day) > BigInt.zero, isTrue);
      }
      expect(demoOverviewSnapshot(today, empty: true).accounts, isEmpty);
    });

    // Milestone 13: every new card has something to show, on any day.
    test('fills Today, Groups, At home and the Life tab on any day', () async {
      for (final day in days) {
        // Today: a task due today in Life.
        final tasks = taskRows(demoLife(day).records, day);
        expect(tasks.any((t) => t.open && t.due == day), isTrue, reason: day);
        // Groups: a payment to confirm, a task of mine, a plan with a
        // target, an open list and a dated shopping trip.
        final g = demoSharedGroups(day)
            .firstWhere((g) => g.id == demoHouseholdId);
        final me = g.participant(demoActor);
        expect(
          sharedPaymentRows(
            g,
            me,
            day,
          ).any((p) => p.status == PaymentStatus.toConfirm),
          isTrue,
          reason: day,
        );
        final tools = demoGroupTools(demoHouseholdId, day);
        await tools.load();
        expect(taskGroups(tools.tasks, me).mine, isNotEmpty, reason: day);
        expect(
          [
            for (final d in tools.docs('groupPlan'))
              GroupPlan(d, tools.items(d.id)),
          ].any((p) => p.target != null),
          isTrue,
          reason: day,
        );
        expect(tools.things.any((l) => !l.archived), isTrue, reason: day);
        // At home: a dated trip with prices, and today's food against the
        // target; Meals this week: a cook day inside the week.
        final groceries = MemoryGroceries.sample(day);
        await groceries.load();
        final trip = groceries.next;
        expect(trip, isNotNull, reason: day);
        expect(trip!.estimate.any, isTrue, reason: day);
        final meals = MealsSource(groceries);
        await seedMealsSample(meals, day);
        await meals.load();
        expect(meals.dayTotal(day), isNotNull, reason: day);
        expect(meals.targetOn(day)['calories'], isNotNull, reason: day);
        final (monday, sunday) = duePeriodRange(day, DuePeriod.week);
        expect(meals.cookDaysBetween(monday, sunday), isNotEmpty, reason: day);
        meals.dispose();
        groceries.dispose();
        tools.dispose();
      }
    });
  });

  group('dashboard', () {
    Future<void> show(
      WidgetTester tester,
      PrototypeSession session, {
      required TargetPlatform platform,
      required double width,
      double text = 1,
      Brightness brightness = Brightness.light,
    }) async {
      tester.view.physicalSize = Size(width, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          // No theme animation: each case renders its platform at once.
          themeAnimationDuration: Duration.zero,
          theme: SalapiyaTheme.build(brightness, platform: platform),
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(width, 2400),
              textScaler: TextScaler.linear(text),
            ),
            child: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(Space.lg),
                // A fresh dashboard each time, so it starts on Summary.
                child: OverviewDashboard(
                  key: UniqueKey(),
                  session: session,
                  open: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    Future<void> everyTab(WidgetTester tester, String label) async {
      // Accounts & Activity last, so the checks after it see its cards.
      for (final tab in [
        for (final t in OverviewTab.values)
          if (t != OverviewTab.accounts) t,
        OverviewTab.accounts,
      ]) {
        // Life and Groups show only for what's chosen (milestone 13).
        if (find.byKey(ValueKey(tab)).evaluate().isEmpty) continue;
        await tester.ensureVisible(find.byKey(ValueKey(tab)));
        await tester.pump();
        await tester.tap(find.byKey(ValueKey(tab)));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull, reason: '$label ${tab.label}');
      }
    }

    testWidgets('a trend line beside the figures is centred on them', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      // Four tiles to a row at 1440 and two at 900 leave room beside the
      // figures; at about 1200 the line goes under them.
      for (final width in const [1440.0, 900.0]) {
        await show(
          tester,
          session,
          platform: TargetPlatform.windows,
          width: width,
        );
        for (final key in const [
          'overview-available',
          'overview-spent',
          'overview-owed',
        ]) {
          final tile = find.byKey(ValueKey(key));
          Rect rect(Type type) => tester.getRect(
            find.descendant(of: tile, matching: find.byType(type)).first,
          );
          final amount = rect(MoneyAmount), spark = rect(Sparkline);
          // The figures run from the amount down to the last of its change
          // line and the caption, whichever the tile shows.
          var bottom = amount.bottom;
          for (final below in [
            find.descendant(of: tile, matching: find.byType(ChangeLine)),
            find.descendant(
              of: tile,
              matching: find.byKey(const ValueKey('kpi-caption')),
            ),
          ]) {
            if (below.evaluate().isNotEmpty) {
              final edge = tester.getRect(below.first).bottom;
              if (edge > bottom) bottom = edge;
            }
          }
          expect(spark.left, greaterThan(amount.left), reason: '$width $key');
          expect(
            spark.center.dy,
            closeTo((amount.top + bottom) / 2, 0.5),
            reason: '$width $key',
          );
        }
      }
    });

    testWidgets('the demo sample fills every tab on both platforms', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      for (final (platform, width, text) in [
        (TargetPlatform.android, 320.0, 1.0),
        (TargetPlatform.android, 360.0, 2.0),
        (TargetPlatform.android, 412.0, 1.0),
        (TargetPlatform.windows, 720.0, 1.0),
        (TargetPlatform.windows, 1200.0, 1.0),
        (TargetPlatform.windows, 1440.0, 1.0),
        (TargetPlatform.windows, 1440.0, 2.0),
      ]) {
        for (final brightness in Brightness.values) {
          await show(
            tester,
            session,
            platform: platform,
            width: width,
            text: text,
            brightness: brightness,
          );
          expect(find.byType(KpiTile), findsNWidgets(4));
          expect(find.byType(InsightsCard), findsOneWidget);
          await everyTab(tester, '$platform $width $text $brightness');
        }
      }
      // The last tab is Accounts & Activity: three accounts and the card.
      expect(find.byType(AccountMiniCard), findsNWidgets(4));
    });

    testWidgets('spending and debts tabs show the donut, gauge and steps', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(
        tester,
        session,
        platform: TargetPlatform.windows,
        width: 1440,
      );
      await tester.tap(find.byKey(const ValueKey(OverviewTab.spending)));
      await tester.pump();
      expect(find.text('Top category'), findsOneWidget);
      expect(find.byKey(const ValueKey('budget-gauge')), findsOneWidget);
      expect(find.text('Largest expenses this month'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey(OverviewTab.debts)));
      await tester.pump();
      expect(find.byType(SegmentBar), findsNWidgets(5));
      expect(pill('Settled'), findsOneWidget);
      expect(find.textContaining('3 days overdue'), findsWidgets);
      // Bar steps are drawn 8 tall, not collapsed to nothing.
      final steps = find.descendant(
        of: find.byType(SegmentBar),
        matching: find.byType(DecoratedBox),
      );
      expect(steps, findsWidgets);
      for (final step in steps.evaluate()) {
        expect(step.size!.height, Space.sm);
      }
      // The payoff table's middle column starts at the same x on every row,
      // whatever each row's amount.
      final lines = find.textContaining(RegExp(r'payments? logged'));
      expect({
        for (final e in lines.evaluate())
          tester.getTopLeft(find.byWidget(e.widget)).dx,
      }, hasLength(1));
      // What you owe: the figures and each debt's share.
      expect(find.byKey(const ValueKey('owed-stats')), findsOneWidget);
      expect(find.text('By debt'), findsOneWidget);

      // The Accounts tab's activity table: every Category cell lines up.
      await tester.tap(find.byKey(const ValueKey(OverviewTab.accounts)));
      await tester.pump();
      final table = find.byKey(const ValueKey('overview-activity'));
      final xs = {
        for (final name in ['Food & drink', 'Transport', 'Groceries', 'Bills'])
          for (final e
              in find
                  .descendant(of: table, matching: find.text(name))
                  .evaluate())
            tester.getTopLeft(find.byWidget(e.widget)).dx,
      };
      expect(xs, hasLength(1));
    });

    testWidgets('KPI values line up across tiles, whichever labels wrap', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      double valueTop(String key) => tester
          .getTopLeft(
            find.descendant(
              of: find.byKey(ValueKey('overview-$key')),
              matching: find.byType(MoneyAmount),
            ),
          )
          .dy;
      for (final (platform, width, rows) in [
        (
          TargetPlatform.android,
          412.0,
          [
            ['available', 'spent'],
            ['income', 'owed'],
          ],
        ),
        (
          TargetPlatform.windows,
          1440.0,
          [
            ['available', 'spent', 'income', 'owed'],
          ],
        ),
      ]) {
        await show(tester, session, platform: platform, width: width);
        for (final row in rows) {
          expect(
            {for (final key in row) valueTop(key)},
            hasLength(1),
            reason: '$platform $row',
          );
        }
      }
      // Wide tiles reserve no extra line: one-line labels stay one line.
      final label = tester.getSize(find.text('What you owe'));
      final line = tester.getSize(find.text('Available money'));
      expect(label.height, line.height);
    });

    testWidgets('no Android header: the date row and dues pill are gone', (
      tester,
    ) async {
      // Android has no Overview since 0.8 (R11), so the dashboard keeps the
      // Windows header wherever it's drawn.
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(tester, session, platform: TargetPlatform.android, width: 640);
      expect(find.byKey(const ValueKey('overview-date')), findsNothing);
      expect(find.byKey(const ValueKey('overview-dues-pill')), findsNothing);
      expect(find.byKey(const ValueKey('overview-calendar')), findsNothing);
      expect(find.byType(PageHeader), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('quick actions end at the content edge, beside the title', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      tester.view.physicalSize = const Size(1440, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: SalapiyaTheme.build(
            Brightness.light,
            platform: TargetPlatform.windows,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(Space.lg),
              child: OverviewDashboard(
                session: session,
                open: (_) {},
                actions: [
                  for (final label in ['Log expense', 'Log income'])
                    (label: label, icon: Icons.add, onSelected: () {}),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final quick = tester.getRect(
        find.byKey(const ValueKey('overview-quick-actions')),
      );
      final tabs = tester.getRect(find.byKey(const ValueKey('overview-tabs')));
      final title = tester.getRect(find.text('Overview'));
      expect(quick.right, moreOrLessEquals(tabs.right, epsilon: .5));
      expect(quick.top, lessThan(tabs.top));
      expect(quick.top, lessThan(title.bottom + Space.xl));
    });

    testWidgets('a shorter Spending card centers its content in the row', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(
        tester,
        session,
        platform: TargetPlatform.windows,
        width: 1440,
      );
      await tester.tap(find.byKey(const ValueKey(OverviewTab.spending)));
      await tester.pump();
      // Space above and below each card's content, under its header.
      (double, double) gaps(String key, Finder content, String caption) {
        final card = find.byKey(ValueKey(key));
        final box = tester.getRect(card);
        final body = tester.getRect(
          find.ancestor(of: content, matching: find.byType(Row)).first,
        );
        final head = tester.getRect(
          find.descendant(of: card, matching: find.textContaining(caption)),
        );
        final inset =
            Space.cardPaddingOf(tester.element(card)) +
            Border.all(color: const Color(0x00000000)).dimensions.vertical / 2;
        return (
          body.top - (head.bottom + Space.md),
          box.bottom - inset - body.bottom,
        );
      }

      expect(
        tester.getSize(find.byKey(const ValueKey('overview-budgets'))).height,
        tester
            .getSize(find.byKey(const ValueKey('overview-categories')))
            .height,
      );
      final budgets = gaps(
        'overview-budgets',
        find.byKey(const ValueKey('budget-gauge')),
        'Active budgets',
      );
      final categories = gaps(
        'overview-categories',
        find.byType(OverviewDonut),
        'refunds subtracted',
      );
      for (final (above, below) in [budgets, categories]) {
        expect(above, moreOrLessEquals(below, epsilon: 1));
      }
    });

    testWidgets('a centered card beside a taller one centers its content', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: SalapiyaTheme.build(
            Brightness.light,
            platform: TargetPlatform.windows,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              child: DashboardGrid(
                cards: const [
                  (
                    OverviewCard(
                      key: ValueKey('short'),
                      title: 'Short',
                      centered: true,
                      child: SizedBox(key: ValueKey('body'), height: 40),
                    ),
                    6,
                    6,
                  ),
                  (SizedBox(height: 400), 6, 6),
                ],
                stacked: const [],
              ),
            ),
          ),
        ),
      );
      final card = tester.getRect(find.byKey(const ValueKey('short')));
      final body = tester.getRect(find.byKey(const ValueKey('body')));
      final title = tester.getRect(find.text('Short'));
      final inset =
          Space.cardPaddingOf(
            tester.element(find.byKey(const ValueKey('short'))),
          ) +
          Border.all(color: const Color(0x00000000)).dimensions.vertical / 2;
      expect(card.height, 400);
      final above = body.top - (title.bottom + Space.md);
      final below = card.bottom - inset - body.bottom;
      expect(above, greaterThan(Space.xxxl));
      expect(above, moreOrLessEquals(below, epsilon: 1));
    });

    testWidgets('the Summary spending card shows its figures', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(
        tester,
        session,
        platform: TargetPlatform.windows,
        width: 1440,
      );
      final stats = find.byKey(const ValueKey('spending-stats'));
      expect(stats, findsOneWidget);
      for (final label in [
        'Highest day',
        'Days with spending',
        'Top category',
        'Last month by now',
      ]) {
        expect(
          find.descendant(of: stats, matching: find.text(label)),
          findsOneWidget,
        );
      }
    });

    testWidgets('activity lists close by saying how many more there are', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(
        tester,
        session,
        platform: TargetPlatform.windows,
        width: 1440,
      );
      ListEnd end(String card) => tester.widget<ListEnd>(
        find.descendant(
          of: find.byKey(ValueKey(card)),
          matching: find.byType(ListEnd),
        ),
      );
      // The same count Money's Activity gives, five of them shown here.
      final today = civilToday();
      final sample = demoSample(today);
      final logged = moneyActivity(
        sample,
        (id) =>
            sample.categories.where((c) => c.id == id).firstOrNull?.name ?? '',
      ).where((r) => r.date.compareTo(today) <= 0).length;
      expect(end('overview-recent').label, '${logged - 5} more in Activity');
      expect(end('overview-recent').onPressed, isNotNull);
      await tester.tap(find.byKey(const ValueKey(OverviewTab.spending)));
      await tester.pump();
      expect(
        end('overview-largest').label,
        matches(r'^\d+ more expenses? in Activity$'),
      );
    });

    testWidgets('hidden amounts, an incomplete download and an empty profile', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      session.togglePrivacy();
      await show(
        tester,
        session,
        platform: TargetPlatform.windows,
        width: 1440,
      );
      expect(find.byType(Sparkline), findsNothing);
      expect(find.byType(ChangeLine), findsNothing);
      expect(find.text('Amounts hidden'), findsWidgets);
      await everyTab(tester, 'hidden');
      session.togglePrivacy();

      session.select(OverviewScenario.incomplete);
      await show(tester, session, platform: TargetPlatform.android, width: 360);
      expect(
        find.text('Still getting your records from your other device'),
        findsOneWidget,
      );
      expect(find.text('Not available yet'), findsWidgets);
      await everyTab(tester, 'incomplete');

      session.select(OverviewScenario.empty);
      await show(tester, session, platform: TargetPlatform.android, width: 360);
      await everyTab(tester, 'empty');
      expect(find.text('No accounts yet'), findsOneWidget);
    });
  });

  group('Budgets card with a repeating budget', () {
    testWidgets(
      'each row names its own period, and mixed periods have no gauge',
      (tester) async {
        final s = demoSample(today);
        final rows = activeBudgets(s, today);
        final everything = rows.singleWhere((b) => b.repeats);
        expect(everything.budget.title, 'Everything else');
        await pump(
          tester,
          BudgetsCard(
            budgets: rows,
            amount: (v) => phpDecimal(v),
            onOpen: () {},
          ),
        );
        expect(find.text('Repeats'), findsOneWidget);
        expect(
          find.byKey(ValueKey('budget-period-${everything.budget.actionId}')),
          findsOneWidget,
        );
        // The demo's repeating budget is monthly on the 1st, so every budget
        // shares one period and the gauge can add them up.
        expect(sameBudgetTerms(rows), isTrue);
        expect(find.byKey(const ValueKey('budget-gauge')), findsOneWidget);
        // Take one whose period differs: no total across different periods.
        final own = everything.period!;
        final shifted = BudgetProgress.period(
          BudgetPeriod(
            own.series,
            own.terms,
            addCivilDays(own.start, 1),
            own.endExclusive,
            null,
          ),
          everything.spent,
        );
        await pump(
          tester,
          BudgetsCard(
            budgets: [...rows.where((b) => !b.repeats), shifted],
            amount: (v) => phpDecimal(v),
            onOpen: () {},
          ),
        );
        expect(find.byKey(const ValueKey('budget-gauge')), findsNothing);
        expect(find.text('Repeats'), findsOneWidget);
      },
    );

    test(
      'the demo’s repeating budget has past periods, one with its own limit',
      () {
        final s = demoSample(today);
        final series = s.current.singleWhere(
          (r) => financeType(r) == 'budgetSeries',
        );
        final past = pastBudgetPeriods(s, series.actionId, today);
        expect(past, hasLength(3));
        expect(past.first.period!.own, isNotNull);
        expect(past.first.limit, BigInt.from(250000));
        expect(past.last.limit, BigInt.from(150000));
      },
    );
  });

  // A fuller Overview on Windows (milestone 13): Summary's fourth row, the
  // Life and Groups tabs.
  group('fuller Overview', () {
    Future<void> render(
      WidgetTester tester,
      PrototypeSession session,
      SharedHub hub, {
      double width = 1440,
      double text = 1,
      Brightness brightness = Brightness.light,
      bool highContrast = false,
    }) async {
      tester.view.physicalSize = Size(width, 3200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          themeAnimationDuration: Duration.zero,
          theme: SalapiyaTheme.build(
            brightness,
            highContrast: highContrast,
            platform: TargetPlatform.windows,
          ),
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(width, 3200),
              textScaler: TextScaler.linear(text),
            ),
            child: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(Space.lg),
                child: OverviewDashboard(
                  key: UniqueKey(),
                  session: session,
                  open: (_) {},
                  groups: hub,
                ),
              ),
            ),
          ),
        ),
      );
      // The demo's lists and meals load in memory after the first frame.
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    (PrototypeSession, SharedHub) demo(Set<String> show) {
      final session = PrototypeSession()..show = show;
      final hub = SharedHub(session);
      addTearDown(session.dispose);
      addTearDown(hub.dispose);
      return (session, hub);
    }

    const everything = {'groups', 'debts', 'groceries', 'meals'};
    Finder key(String k) => find.byKey(ValueKey(k));
    Rect box(WidgetTester tester, String k) => tester.getRect(key(k));

    Future<void> openTab(WidgetTester tester, OverviewTab tab) async {
      await tester.ensureVisible(find.byKey(ValueKey(tab)));
      await tester.pump();
      await tester.tap(find.byKey(ValueKey(tab)));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('the fourth row shares one height, wide and medium', (
      tester,
    ) async {
      final (session, hub) = demo(everything);
      // Wide: three equal cards on one row.
      await render(tester, session, hub);
      final today = box(tester, 'overview-today');
      final groups = box(tester, 'overview-groups');
      final home = box(tester, 'overview-home');
      expect(groups.height, today.height);
      expect(home.height, today.height);
      expect(groups.top, today.top);
      expect(home.top, today.top);
      expect(groups.width, moreOrLessEquals(today.width, epsilon: 1));
      // Groups has a "to check" line only when there's something to check.
      expect(
        key('overview-groups-check'),
        hub.overview().toCheck > 0 ? findsOneWidget : findsNothing,
      );
      // Medium (a 1200 window with the sidebar open): two side by side,
      // then At home across the row.
      await render(tester, session, hub, width: 1000);
      final t = box(tester, 'overview-today');
      final g = box(tester, 'overview-groups');
      expect(g.top, t.top);
      expect(g.height, t.height);
      expect(box(tester, 'overview-home').top, greaterThan(t.bottom));
      // Narrow: nothing overflows.
      await render(tester, session, hub, width: 720);
      expect(tester.takeException(), isNull);
    });

    testWidgets('At home goes with Groceries and Meals; the row closes up', (
      tester,
    ) async {
      final (session, hub) = demo(const {'groups', 'debts'});
      await render(tester, session, hub);
      expect(key('overview-home'), findsNothing);
      final today = box(tester, 'overview-today');
      final groups = box(tester, 'overview-groups');
      expect(groups.width, moreOrLessEquals(today.width, epsilon: 1));
      expect(groups.height, today.height);
      // Only Groceries: At home is back, with the trip and no food line.
      session.show = const {'groups', 'debts', 'groceries'};
      await render(tester, session, hub);
      expect(key('overview-home-trip'), findsOneWidget);
      expect(key('overview-home-food'), findsNothing);
    });

    testWidgets('the Groups tab shows each group on its own', (tester) async {
      final (session, hub) = demo(everything);
      await render(tester, session, hub);
      await openTab(tester, OverviewTab.groups);
      final glance = hub.overview();
      expect(glance.groups, isNotEmpty);
      for (final g in glance.groups) {
        // The same words and figure as the group's own page.
        final line = standingLine(
          sharedStanding(g.group, g.me),
          session.amount,
        );
        expect(
          find.descendant(
            of: key('overview-group-${g.group.id}'),
            matching: find.textContaining(detailLine([line])),
          ),
          findsOneWidget,
          reason: g.group.name,
        );
      }
      // Nothing adds the groups' standings together.
      final standings = [
        for (final g in glance.groups)
          if (g.row.standing.amount > BigInt.zero) g.row.standing.amount,
      ];
      if (standings.length > 1) {
        final sum = standings.fold(BigInt.zero, (a, b) => a + b);
        expect(find.textContaining(session.amount(sum)), findsNothing);
      }
      expect(key('overview-groups-needs'), findsOneWidget);
      expect(key('overview-groups-plans'), findsOneWidget);
      expect(key('overview-groups-things'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the Life tab shows the Calendar tiles and the week', (
      tester,
    ) async {
      final (session, hub) = demo(everything);
      await render(tester, session, hub);
      await openTab(tester, OverviewTab.life);
      expect(find.byType(KpiTile), findsNWidgets(4));
      expect(key('overview-life-week'), findsOneWidget);
      expect(key('overview-life-groceries'), findsOneWidget);
      expect(key('overview-life-meals'), findsOneWidget);
      // Seven day chips, Monday to Sunday; the list opens on today.
      final day = civilToday();
      final monday = duePeriodRange(day, DuePeriod.week).$1;
      for (var i = 0; i < 7; i++) {
        expect(key('overview-week-${addCivilDays(monday, i)}'), findsOneWidget);
      }
      Text heading() => tester.widget<Text>(key('overview-week-heading'));
      expect(heading().data, startsWith('Today'));
      // Another day's chip lists that day instead.
      final other = day == monday ? addCivilDays(monday, 1) : monday;
      await tester.tap(key('overview-week-$other'));
      await tester.pump();
      expect(heading().data, isNot(startsWith('Today')));
      expect(tester.takeException(), isNull);
    });

    testWidgets('hidden amounts, an unfinished download, large text and '
        'every theme', (tester) async {
      final (session, hub) = demo(everything);
      final tabs = [OverviewTab.summary, OverviewTab.life, OverviewTab.groups];
      for (final (text, brightness, contrast) in [
        (1.0, Brightness.dark, false),
        (1.0, Brightness.light, true),
        (1.0, Brightness.dark, true),
        (2.0, Brightness.light, false),
      ]) {
        await render(
          tester,
          session,
          hub,
          text: text,
          brightness: brightness,
          highContrast: contrast,
        );
        for (final t in tabs) {
          await openTab(tester, t);
          expect(tester.takeException(), isNull, reason: '$t $text');
        }
      }
      session.togglePrivacy();
      await render(tester, session, hub);
      await openTab(tester, OverviewTab.groups);
      expect(find.textContaining('₱'), findsNothing);
      session.togglePrivacy();
      session.select(OverviewScenario.incomplete);
      await render(tester, session, hub);
      expect(
        find.descendant(
          of: key('overview-groups'),
          matching: find.text(MoneyAmount.unknown),
        ),
        findsOneWidget,
      );
      await openTab(tester, OverviewTab.groups);
      expect(find.text(MoneyAmount.unknown), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    // How it's worked out (14.5): each ⓘ ends on its card's figure.
    group('How it’s worked out', () {
      Future<void> info(WidgetTester tester, String title) async {
        final button = find.byKey(ValueKey('formula-info-$title')).first;
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(find.text('How it’s worked out · $title'), findsOneWidget);
      }

      Future<void> close(WidgetTester tester) async {
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();
      }

      String? shown(WidgetTester tester, String tile) => tester
          .widget<MoneyAmount>(
            find.descendant(of: key(tile), matching: find.byType(MoneyAmount)),
          )
          .text;

      testWidgets('the four tiles end on what they show', (tester) async {
        final (session, hub) = demo(everything);
        await render(tester, session, hub);
        for (final (title, tile) in const [
          ('Available money', 'overview-available'),
          ('Spent this month', 'overview-spent'),
          ('Income this month', 'overview-income'),
          ('What you owe', 'overview-owed'),
        ]) {
          final figure = shown(tester, tile);
          await info(tester, title);
          expect(find.textContaining('= $figure'), findsWidgets, reason: title);
          await close(tester);
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('Due and overdue and the Groups card open; At home waits', (
        tester,
      ) async {
        final (session, hub) = demo(everything);
        await render(tester, session, hub);
        await info(tester, 'Due and overdue');
        await close(tester);
        // No trip and nothing logged today: nothing worked out, no ⓘ.
        expect(find.text('No trip planned'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('formula-info-At home')),
          findsNothing,
        );
        if (find
            .byKey(const ValueKey('formula-info-Groups'))
            .evaluate()
            .isNotEmpty) {
          await info(tester, 'Groups');
          expect(find.text('Spent on the plan ÷ its target'), findsWidgets);
          await close(tester);
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('the Groups and Life tabs explain theirs', (tester) async {
        final (session, hub) = demo(everything);
        await render(tester, session, hub);
        await openTab(tester, OverviewTab.groups);
        await info(tester, 'Your groups');
        expect(find.text('Owed to you − you owe, in this group'), findsWidgets);
        await close(tester);
        await openTab(tester, OverviewTab.life);
        if (find
            .byKey(const ValueKey('formula-info-Groceries'))
            .evaluate()
            .isNotEmpty) {
          await info(tester, 'Groceries');
          expect(find.textContaining('= about'), findsWidgets);
          await close(tester);
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('hidden and incomplete: formulas, no amounts', (
        tester,
      ) async {
        final (session, hub) = demo(const {'debts'});
        session.hideAmounts = true;
        await render(tester, session, hub);
        await info(tester, 'Available money');
        expect(find.text('= hidden'), findsWidgets);
        expect(find.textContaining('₱'), findsNothing);
        await close(tester);
        session.hideAmounts = false;
        session.select(OverviewScenario.incomplete);
        await render(tester, session, hub);
        await info(tester, 'What you owe');
        expect(find.text('= not available yet'), findsWidgets);
        expect(find.textContaining('₱'), findsNothing);
        await close(tester);
      });

      testWidgets('Budgets hides its gauge with amounts hidden', (
        tester,
      ) async {
        final (session, hub) = demo(const {'debts'});
        session.hideAmounts = true;
        await render(tester, session, hub);
        expect(find.byKey(const ValueKey('budget-gauge')), findsNothing);
      });
    });
  });
}
