import 'dart:math' as math;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/finance/credit_data.dart'
    show CreditInDebts, creditAccounts;
import 'package:salapiya/app/overview_cards.dart';
import 'package:salapiya/app/overview_data.dart';
import 'package:salapiya/app/overview_demo.dart';
import 'package:salapiya/design_system/kit/kit.dart';
import 'package:salapiya/design_system/theme.dart';
import 'package:salapiya/finance/debt_cards.dart'
    show AboutDebtCard, debtUnderName, dueEvery;
import 'package:salapiya/finance/debt_data.dart';
import 'package:salapiya/finance/debt_demo.dart';
import 'package:salapiya/finance/debt_screen.dart';
import 'package:salapiya/local/finance_domain.dart';
import 'package:salapiya/prototype/scenarios.dart';

const windows = TargetPlatform.windows, android = TargetPlatform.android;

/// §2 sweep: both platforms at every width and both text sizes.
const sizes = [
  (android, 320.0),
  (android, 360.0),
  (android, 412.0),
  (windows, 720.0),
  (windows, 1200.0),
  (windows, 1440.0),
];

void main() {
  Future<void> app(
    WidgetTester tester,
    Widget child, {
    required TargetPlatform platform,
    required double width,
    double text = 1,
    Brightness brightness = Brightness.light,
    double height = 3200,
  }) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        // No theme animation: each case renders its platform at once.
        themeAnimationDuration: Duration.zero,
        theme: SalapiyaTheme.build(brightness, platform: platform),
        home: MediaQuery(
          data: MediaQueryData(
            size: Size(width, height),
            textScaler: TextScaler.linear(text),
          ),
          child: child,
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> show(
    WidgetTester tester,
    PrototypeSession session, {
    required TargetPlatform platform,
    required double width,
    double text = 1,
    Brightness brightness = Brightness.light,
    double height = 3200,
    DebtsTab tab = DebtsTab.summary,
  }) => app(
    tester,
    Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(Space.lg),
        // A fresh dashboard each time, so it starts on [tab].
        child: DebtsDashboard(
          key: UniqueKey(),
          listenable: session,
          source: (context) => demoDebtsSource(context, session),
          initial: tab.label,
          actions: [
            for (final label in const [
              'Log a debt payment',
              'Add a debt',
              'Log a new loan',
            ])
              (label: label, icon: Icons.add, onSelected: () {}),
          ],
        ),
      ),
    ),
    platform: platform,
    width: width,
    text: text,
    brightness: brightness,
    height: height,
  );

  Future<void> detail(
    WidgetTester tester,
    PrototypeSession session,
    String title, {
    required TargetPlatform platform,
    required double width,
    double text = 1,
    Brightness brightness = Brightness.light,
  }) {
    final debt = demoSample(civilToday()).current
        .firstWhere((r) => r.title == title && r.kind != 'expense');
    return app(
      tester,
      DebtDetailView(
        key: UniqueKey(),
        listenable: session,
        source: (context) => demoDebtsSource(context, session),
        debtId: debt.id,
      ),
      platform: platform,
      width: width,
      text: text,
      brightness: brightness,
    );
  }

  Future<void> everyTab(
    WidgetTester tester,
    String label, {
    required TargetPlatform platform,
  }) async {
    // A phone has no Payments tab (milestone 11).
    for (final tab in debtsTabsShown(android: platform == android)) {
      await tester.ensureVisible(find.byKey(ValueKey(tab)));
      await tester.pump();
      await tester.tap(find.byKey(ValueKey(tab)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final error = tester.takeException();
      expect(error, isNull, reason: '$label ${tab.label}: $error');
    }
  }

  group('sweep', () {
    testWidgets('every tab at every size, text size and theme', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      for (final (platform, width) in sizes) {
        for (final text in [1.0, 2.0]) {
          for (final brightness in Brightness.values) {
            await show(
              tester,
              session,
              platform: platform,
              width: width,
              text: text,
              brightness: brightness,
            );
            // A phone keeps the one accent tile (picked 24 November).
            expect(
              find.byType(KpiTile),
              findsNWidgets(platform == android ? 1 : 4),
            );
            await everyTab(
              tester,
              '$platform $width $text $brightness',
              platform: platform,
            );
          }
        }
      }
    });

    testWidgets('debt details at every size, text size and theme', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      for (final title in const [
        'Phone installment',
        'Appliance plan',
        'Emergency loan',
        'Scooter loan',
        'Laptop loan',
      ]) {
        for (final (platform, width) in sizes) {
          for (final text in [1.0, 2.0]) {
            for (final brightness in Brightness.values) {
              await detail(
                tester,
                session,
                title,
                platform: platform,
                width: width,
                text: text,
                brightness: brightness,
              );
              final error = tester.takeException();
              expect(
                error,
                isNull,
                reason: '$title $platform $width $text $brightness: $error',
              );
            }
          }
        }
      }
    });

    testWidgets('hidden, incomplete and empty on both platforms', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      for (final (platform, width) in sizes) {
        session.togglePrivacy();
        await show(tester, session, platform: platform, width: width);
        expect(find.byType(Sparkline), findsNothing);
        expect(find.byType(ChangeLine), findsNothing);
        expect(find.text('Amount hidden'), findsWidgets);
        expect(find.textContaining('₱'), findsNothing);
        expect(find.textContaining('Amount hidden of'), findsNothing);
        await everyTab(tester, 'hidden $platform $width', platform: platform);
        session.togglePrivacy();

        session.select(OverviewScenario.incomplete);
        await show(tester, session, platform: platform, width: width);
        expect(
          find.text('Still getting your records from your other device'),
          findsOneWidget,
        );
        expect(find.text('Not available yet'), findsWidgets);
        expect(find.textContaining('₱'), findsNothing);
        await everyTab(
          tester,
          'incomplete $platform $width',
          platform: platform,
        );

        session.select(OverviewScenario.empty);
        await show(tester, session, platform: platform, width: width);
        // No debts at all: one card and its one action, no tiles of zeros.
        expect(find.text('No debts yet'), findsOneWidget);
        expect(find.byKey(const ValueKey('debts-add-first')), findsOneWidget);
        expect(find.byKey(const ValueKey('debts-actions')), findsNothing);
        expect(find.byKey(const ValueKey('debts-next')), findsNothing);
        expect(find.textContaining('₱0.00'), findsNothing);
        await everyTab(tester, 'empty $platform $width', platform: platform);
        session.select(OverviewScenario.local);
      }
    });
  });

  group('summary', () {
    testWidgets('the four answers are on the first screen', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(tester, session, platform: windows, width: 1440, height: 900);
      final s = demoSample(civilToday());
      // Debts and, since 16.7's review, what's owed on cards and pay later.
      final total =
          sumMinor(
            overviewDebtProgress(s, civilToday()).map((d) => d.outstanding),
          ) +
          CreditInDebts(creditAccounts(s, civilToday()), civilToday()).owed;
      for (final (key, label) in const [
        ('debts-owed', 'What you owe'),
        ('debts-overdue', 'Overdue'),
        ('debts-next', 'Next payment'),
        ('debts-month', 'Due this month'),
      ]) {
        final tile = find.byKey(ValueKey(key));
        expect(tester.getBottomLeft(tile).dy, lessThan(500), reason: key);
        expect(
          find.descendant(of: tile, matching: find.text(label)),
          findsOneWidget,
        );
      }
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('debts-owed')),
          matching: find.text(session.amount(total)),
        ),
        findsOneWidget,
      );
      expect(find.text('Your debts'), findsOneWidget);
      expect(find.text('Due next'), findsOneWidget);
      expect(find.text('Needs your input'), findsOneWidget);
    });

    testWidgets('tile values line up whichever labels wrap', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      double top(String key) => tester
          .getTopLeft(
            find.descendant(
              of: find.byKey(ValueKey(key)),
              matching: find.byType(MoneyAmount),
            ),
          )
          .dy;
      // A phone has only the accent tile (picked 24 November).
      for (final (platform, width, rows) in const [
        (
          windows,
          1440.0,
          [
            ['debts-owed', 'debts-overdue', 'debts-next', 'debts-month'],
          ],
        ),
      ]) {
        await show(tester, session, platform: platform, width: width);
        for (final row in rows) {
          expect({for (final key in row) top(key)}, hasLength(1));
        }
      }
    });

    // 0.9, §7: each pill sat wherever its name ended; now it's in its own
    // Status column, so every pill starts at one x, and hovering a row keeps
    // its bar and fills the row up to the end of Log payment.
    testWidgets('the debts table keeps status in a column, and hover keeps '
        'the bar', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(tester, session, platform: windows, width: 1440);
      final yours = find.byKey(const ValueKey('debts-yours'));
      expect(
        find.descendant(of: yours, matching: find.text('Status')),
        findsOneWidget,
      );
      final pills = find.descendant(
        of: find.byKey(const ValueKey('debts-table')),
        matching: find.byType(StatusPill),
      );
      expect(pills, findsWidgets);
      expect({
        for (var i = 0; i < pills.evaluate().length; i++)
          tester.getTopLeft(pills.at(i)).dx,
      }, hasLength(1));
      expect(
        tester.getTopLeft(pills.first).dx,
        moreOrLessEquals(
          tester
              .getTopLeft(
                find.descendant(of: yours, matching: find.text('Status')),
              )
              .dx,
        ),
      );

      // Hover the first debt's row.
      final d = overviewDebtProgress(
        demoSample(civilToday()),
        civilToday(),
      ).firstWhere((d) => d.fraction != null && !d.paidOff);
      final row = find.byKey(ValueKey('row-debt-${d.debt.actionId}'));
      final hover = find.byKey(ValueKey('hover-debt-${d.debt.actionId}'));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(row));
      await tester.pumpAndSettle();
      final c = CraftTheme.of(tester.element(row));
      final fill = tester.widget<AnimatedContainer>(
        find
            .descendant(of: hover, matching: find.byType(AnimatedContainer))
            .first,
      );
      expect((fill.decoration! as BoxDecoration).color, c.subtle);
      // The fill spans Log payment's column too.
      final log = find.byKey(ValueKey('debt-log-${d.debt.actionId}'));
      expect(
        tester.getTopRight(hover).dx,
        greaterThanOrEqualTo(tester.getTopRight(log).dx),
      );
      // The bar's empty steps aren't the hover fill.
      final steps = tester
          .widgetList<DecoratedBox>(
            find.descendant(
              of: find.descendant(of: row, matching: find.byType(SegmentBar)),
              matching: find.byType(DecoratedBox),
            ),
          )
          .map((b) => (b.decoration as BoxDecoration).color)
          .toSet();
      expect(steps, isNot(contains(c.subtle)));
      expect(steps, contains(c.divider));
    });

    testWidgets('a phone: the accent, its two actions, the debts, the card '
        'of rows, then Charts folded; two tabs', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(tester, session, platform: android, width: 412);
      double top(String key) => tester.getTopLeft(find.byKey(ValueKey(key))).dy;
      final order = [
        'debts-owed',
        'debts-actions',
        'debts-yours',
        'debts-places',
        'debts-charts',
      ];
      for (final (i, key) in order.indexed.skip(1)) {
        expect(top(key), greaterThan(top(order[i - 1])), reason: key);
      }
      // Your debts starts on the first screen.
      expect(top('debts-yours'), lessThan(700));
      expect(find.byKey(const ValueKey(DebtsTab.payments)), findsNothing);
      expect(find.byKey(const ValueKey('debts-due-next')), findsNothing);
      expect(find.byKey(const ValueKey('debts-menu')), findsNothing);
      // What the figure counts is How it's worked out's first line (14.5).
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('debts-owed')),
          matching: find.byKey(const ValueKey('formula-info-What you owe')),
        ),
        findsOneWidget,
      );
      // A two-line row: the amount centred on the row in its own column
      // (since 26 November), the status in words.
      final row = find.byKey(
        ValueKey(
          'row-debt-${overviewDebtProgress(demoSample(civilToday()), civilToday()).first.debt.actionId}',
        ),
      );
      final name = find.descendant(of: row, matching: find.byType(Text)).first;
      final amount = find.descendant(
        of: row,
        matching: find.byType(MoneyAmount),
      );
      expect(
        (tester.getCenter(amount).dy - tester.getCenter(row).dy).abs(),
        lessThan(1),
      );
      expect(
        tester.getTopRight(name).dx,
        lessThanOrEqualTo(tester.getTopLeft(amount).dx),
      );
      expect(
        find.descendant(of: row, matching: find.byType(StatusPill)),
        findsNothing,
      );
      // 0.9, §7: the caption's bar is on a phone's rows too, under the
      // lines and in line with their text.
      for (final d in overviewDebtProgress(
        demoSample(civilToday()),
        civilToday(),
      ).where((d) => d.fraction != null)) {
        final bar = find.byKey(ValueKey('row-debt-bar-${d.debt.actionId}'));
        expect(bar, findsOneWidget, reason: d.debt.title);
        expect(
          find.descendant(of: bar, matching: find.byType(SegmentBar)),
          findsOneWidget,
        );
        final text = find
            .descendant(
              of: find.byKey(ValueKey('row-debt-${d.debt.actionId}')),
              matching: find.text(d.debt.title),
            )
            .first;
        expect(
          tester
              .getTopLeft(
                find.descendant(of: bar, matching: find.byType(SegmentBar)),
              )
              .dx,
          tester.getTopLeft(text).dx,
        );
      }
      // Charts are folded; Payments you logged opens as a page.
      expect(find.byKey(const ValueKey('debts-owed-trend')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('debts-charts')));
      await tester.pump();
      expect(find.byKey(const ValueKey('debts-owed-trend')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('debts-payments-link')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('debts-payments-page')), findsOneWidget);
      expect(find.byKey(const ValueKey('debts-payments')), findsOneWidget);
    });

    testWidgets('lists start at the top and say where they end', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(tester, session, platform: windows, width: 1440);
      final needs = find.byKey(const ValueKey('debts-needs'));
      final title = find.descendant(
        of: needs,
        matching: find.text('Small things that keep these figures right'),
      );
      final rows = find.descendant(of: needs, matching: find.byType(ListRow));
      final end = find.byKey(const ValueKey('needs-end'));
      // The first row sits right under the header, however tall the card.
      expect(
        tester.getTopLeft(rows.first).dy - tester.getBottomLeft(title).dy,
        lessThanOrEqualTo(Space.md),
      );
      expect(find.text('That’s everything'), findsWidgets);
      expect(
        tester.getTopLeft(end).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(rows.last).dy),
      );
      expect(
        tester.getBottomLeft(needs).dy - tester.getBottomLeft(end).dy,
        greaterThan(Space.xxxl),
        reason: 'the marker closes the list, not the card',
      );
    });

    testWidgets('Android has no page title or quick actions; Summary has '
        'its two buttons once a debt exists', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(tester, session, platform: android, width: 360);
      expect(find.byKey(const ValueKey('debts-quick-actions')), findsNothing);
      expect(find.byType(PageHeader), findsNothing);
      // 0.9, §7 (picked 12 December): Log a payment and Add a debt, real
      // buttons of one size, side by side under the accent.
      final log = find.byKey(const ValueKey('debts-log-payment'));
      final add = find.byKey(const ValueKey('debts-add-debt'));
      expect(log, findsOneWidget);
      expect(add, findsOneWidget);
      expect(tester.getSize(log), tester.getSize(add));
      expect(tester.getSize(log).height, greaterThanOrEqualTo(Space.target));
      expect(tester.getTopLeft(log).dy, tester.getTopLeft(add).dy);
      expect(tester.getTopLeft(log).dx, lessThan(tester.getTopLeft(add).dx));
      expect(
        find.descendant(of: log, matching: find.text('Log a payment')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: add, matching: find.text('Add a debt')),
        findsOneWidget,
      );
      final pill = find.byKey(const ValueKey('debts-dues-pill'));
      expect(pill, findsOneWidget);
      await tester.tap(pill);
      await tester.pump();
      expect(find.byKey(const ValueKey('debts-dues')), findsOneWidget);
    });

    testWidgets('Windows actions end at the content edge', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(tester, session, platform: windows, width: 1440);
      final actions = find.byKey(const ValueKey('debts-quick-actions'));
      final tabs = find.byKey(const ValueKey('debts-tabs'));
      expect(
        tester.getTopRight(actions).dx,
        moreOrLessEquals(tester.getTopRight(tabs).dx),
      );
    });

    testWidgets('the filter narrows Your debts, and every debt is listed', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(tester, session, platform: windows, width: 1440);
      final titles = [
        'Phone installment',
        'Loan from Tita Rosa',
        'Appliance plan',
        'Emergency loan',
        'Scooter loan',
        'Laptop loan',
      ];
      final table = find.byKey(const ValueKey('debts-table'));
      bool listed(String title) => find
          .descendant(of: table, matching: find.textContaining(title))
          .evaluate()
          .isNotEmpty;
      expect(titles.where(listed), titles);
      await tester.tap(find.byKey(const ValueKey(DebtFilter.overdue)));
      await tester.pump();
      expect(titles.where(listed), ['Loan from Tita Rosa']);
      await tester.tap(find.byKey(const ValueKey(DebtFilter.noSchedule)));
      await tester.pump();
      expect(titles.where(listed), ['Emergency loan']);
      await tester.tap(find.byKey(const ValueKey(DebtFilter.paidOff)));
      await tester.pump();
      expect(titles.where(listed), ['Scooter loan', 'Laptop loan']);
    });
  });

  group('schedule', () {
    testWidgets('List view has the heading, totals and every item', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(
        tester,
        session,
        platform: windows,
        width: 1440,
        tab: DebtsTab.schedule,
      );
      await tester.tap(find.byKey(const ValueKey('dues-view')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey(DuesView.list)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final today = civilToday();
      expect(find.textContaining('as of ${civilLabel(today)}'), findsOneWidget);
      expect(find.text('Total due'), findsOneWidget);
      final week = OverviewDues.from(
        overviewDueSources(demoSample(today), today),
        today,
        DuePeriod.week,
      );
      expect(find.byKey(const ValueKey('dues-list')), findsOneWidget);
      for (final i in [...week.overdue, ...week.upcoming]) {
        expect(find.byKey(ValueKey('due-${i.source.id}')), findsOneWidget);
      }
      // Beside nothing: the list takes the whole row.
      expect(
        tester.getSize(find.byKey(const ValueKey('debts-dues'))).width,
        moreOrLessEquals(
          tester.getSize(find.byKey(const ValueKey('debts-tabs'))).width,
        ),
      );
    });

    // 0.9, §7: Schedule opened at Summary's scroll position, its first
    // card's title hidden under the pinned tabs.
    testWidgets('a phone opens Schedule at its top, under the tabs', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(tester, session, platform: android, width: 412, height: 800);
      final scroll = tester.state<ScrollableState>(
        find.byType(Scrollable).first,
      );
      scroll.position.jumpTo(scroll.position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(scroll.position.pixels, greaterThan(400));
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('debts-tabs')),
          matching: find.text('Schedule'),
        ),
      );
      await tester.pumpAndSettle();
      final tabs = tester.getSize(find.byKey(const ValueKey('debts-tabs')));
      final title = tester.getTopLeft(find.text('Due and overdue'));
      // Below the pinned row and on screen.
      expect(title.dy, greaterThanOrEqualTo(tabs.height));
      expect(title.dy, lessThan(400));
      expect(scroll.position.pixels, lessThan(400));
      expect(tester.takeException(), isNull);
    });

    testWidgets('Debts only leaves card statements out', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(
        tester,
        session,
        platform: windows,
        width: 1440,
        tab: DebtsTab.schedule,
      );
      await tester.tap(find.byKey(const ValueKey(DuePeriod.month)));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('dues-view')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('dues-scope-true')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Your debts only'), findsOneWidget);
      expect(find.textContaining('Card statement'), findsNothing);
    });
  });

  group('tables', () {
    double right(WidgetTester tester, Finder row) => tester
        .getTopRight(
          find.descendant(of: row, matching: find.byType(MoneyAmount)).last,
        )
        .dx;

    double left(WidgetTester tester, Finder row, String text) => tester
        .getTopLeft(find.descendant(of: row, matching: find.text(text)))
        .dx;

    testWidgets('payment rows keep their columns, whatever the amount', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(
        tester,
        session,
        platform: windows,
        width: 1440,
        tab: DebtsTab.payments,
      );
      final rows = debtPaymentRows(demoSample(civilToday()));
      final found = [
        for (final p in rows)
          find.byKey(ValueKey('row-payment-${p.record.id}')),
      ];
      expect(found, isNotEmpty);
      expect({for (final row in found) right(tester, row)}, hasLength(1));
      expect({
        for (final (i, row) in found.indexed)
          left(tester, row, rows[i].paidFrom),
      }, hasLength(1));
    });

    testWidgets('installment rows keep their columns', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await detail(
        tester,
        session,
        'Phone installment',
        platform: windows,
        width: 1440,
      );
      final rows = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('row-installment-'),
      );
      expect(rows, findsNWidgets(6));
      final moneyRights = {
        for (final e in rows.evaluate())
          tester
              .getTopRight(
                find
                    .descendant(
                      of: find.byWidget(e.widget),
                      matching: find.byType(MoneyAmount),
                    )
                    .last,
              )
              .dx,
      };
      expect(moneyRights, hasLength(1));
      final paid = {
        for (final e in rows.evaluate())
          tester
              .getTopRight(
                find
                    .descendant(
                      of: find.byWidget(e.widget),
                      matching: find.byType(MoneyAmount),
                    )
                    .first,
              )
              .dx,
      };
      expect(paid, hasLength(1));
    });

    // 0.9, §7 (picked 12 December): a phone's payment rows put the amount
    // over Log payment on one right edge, and stay short.
    testWidgets('a phone: each payment row\'s amount and Log payment share '
        'one right edge', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await detail(
        tester,
        session,
        'Phone installment',
        platform: android,
        width: 412,
      );
      final pairs = find.byType(AmountOverLink);
      expect(pairs, findsWidgets);
      final rights = <double>{};
      for (final e in pairs.evaluate()) {
        final pair = find.byWidget(e.widget);
        final amount = tester.getTopRight(
          find.descendant(of: pair, matching: find.byType(MoneyAmount)),
        );
        final link = tester.getTopRight(
          find.descendant(of: pair, matching: find.text('Log payment')),
        );
        expect(link.dx, moreOrLessEquals(amount.dx));
        rights.add(amount.dx);
        final row = find.ancestor(of: pair, matching: find.byType(AdaptiveRow));
        // The row is as tall as its text or the 48 pair, whichever is
        // taller, plus its padding: the link adds no height of its own (it
        // was about 96 with the link under the amount).
        final texts = find.descendant(of: row, matching: find.byType(Text));
        final title = tester.getRect(texts.first);
        final subtitle = tester.getRect(
          texts.evaluate().length > 3 ? texts.at(1) : texts.first,
        );
        final words = subtitle.bottom - title.top;
        expect(
          tester.getSize(row).height,
          lessThanOrEqualTo(
            math.max(words, tester.getSize(pair).height) + Space.sm * 2 + 1,
          ),
        );
        expect(tester.getSize(pair).height, Space.target);
      }
      expect(rights, hasLength(1));
      // The pair is Log payment's target.
      expect(find.text('Log payment ›'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the debts table keeps its amount column', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(tester, session, platform: windows, width: 1440);
      final rows = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('row-debt-'),
      );
      expect(rows, findsNWidgets(6));
      expect({
        for (final e in rows.evaluate())
          tester
              .getTopRight(
                find.descendant(
                  of: find.byWidget(e.widget),
                  matching: find.byType(MoneyAmount),
                ),
              )
              .dx,
      }, hasLength(1));
    });

    testWidgets('narrow cards turn tables into rows', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(
        tester,
        session,
        platform: android,
        width: 360,
        tab: DebtsTab.payments,
      );
      expect(find.text('Applied to'), findsNothing);
      expect(find.byType(AdaptiveRow), findsWidgets);
    });

    testWidgets('rows say when payments fall and how many are left, under '
        'the name (0.9, §3)', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      final today = civilToday();
      final debts = overviewDebtProgress(demoSample(today), today);
      final timed = debts.where((d) => dueEvery(d) != null).toList();
      expect(timed, isNotEmpty);
      for (final d in timed) {
        expect(
          dueEvery(d),
          matches(
            RegExp(
              r'^Due every (\d+(st|nd|rd|th)|[A-Z][a-z]+day|\d+ [A-Z][a-z]{2}|\d+ days?)$',
            ),
          ),
        );
        expect(debtUnderName(d), contains('${d.left} left'));
        expect(debtUnderName(d), isNot(contains(' - Due')));
      }
      for (final (platform, width) in [(windows, 1440.0), (android, 412.0)]) {
        await show(tester, session, platform: platform, width: width);
        final yours = find.byKey(const ValueKey('debts-yours'));
        for (final d in timed) {
          // A phone's detail lines keep each part whole with no-break spaces.
          final words = find.byWidgetPredicate(
            (w) =>
                w is Text &&
                (w.data ?? w.textSpan?.toPlainText() ?? '')
                    .replaceAll(' ', ' ')
                    .contains(debtUnderName(d)),
          );
          expect(
            find.descendant(of: yours, matching: words),
            findsWidgets,
            reason: '$platform ${d.debt.title}',
          );
        }
      }
    });
  });

  group('details', () {
    testWidgets('a phone folds About into Details, last; Windows keeps it '
        'beside Payoff', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await detail(
        tester,
        session,
        'Phone installment',
        platform: android,
        width: 412,
      );
      final fold = find.byKey(const ValueKey('debt-details'));
      expect(fold, findsOneWidget);
      expect(find.byType(AboutDebtCard), findsNothing);
      expect(
        tester.getTopLeft(fold).dy,
        greaterThan(
          tester.getTopLeft(find.byKey(const ValueKey('debt-activity'))).dy,
        ),
      );
      await tester.tap(fold);
      await tester.pump();
      expect(find.byType(AboutDebtCard), findsOneWidget);
      await detail(
        tester,
        session,
        'Phone installment',
        platform: windows,
        width: 1440,
      );
      expect(find.byKey(const ValueKey('debt-details')), findsNothing);
      expect(find.byType(AboutDebtCard), findsOneWidget);
    });

    testWidgets('a scheduled debt shows progress, payments and history', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await detail(
        tester,
        session,
        'Phone installment',
        platform: windows,
        width: 1440,
      );
      expect(find.text('Phone installment'), findsOneWidget);
      expect(find.text('Sample lender · Installment loan'), findsOneWidget);
      expect(find.text('Log a payment'), findsOneWidget);
      expect(find.byType(SegmentBar), findsOneWidget);
      expect(find.textContaining('2 of 6 payments logged'), findsOneWidget);
      expect(find.text('Last payment'), findsOneWidget);
      expect(
        find.text('If every payment is made as scheduled'),
        findsOneWidget,
      );
      expect(find.text('Payments you logged'), findsOneWidget);
      expect(find.text('About this debt'), findsOneWidget);
    });

    testWidgets('the More menu keeps every action', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await detail(
        tester,
        session,
        'Appliance plan',
        platform: windows,
        width: 1440,
      );
      await tester.tap(find.byKey(const ValueKey('debt-more')));
      await tester.pump();
      const keys = [
        'debt-edit-details',
        'debt-edit-schedule',
        'debt-update-amounts',
        'debt-break-down',
        'debt-lender-charge',
        'debt-early-payoff',
        'debt-view-record',
      ];
      for (final key in keys) {
        expect(find.byKey(ValueKey(key)), findsOneWidget, reason: key);
      }
      // Edit details is first and View record last.
      final tops = [
        for (final key in keys) tester.getTopLeft(find.byKey(ValueKey(key))).dy,
      ];
      expect(tops, orderedEquals([...tops]..sort()));
    });

    testWidgets('a phone: the open More menu keeps the gutter from the edge', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await detail(
        tester,
        session,
        'Appliance plan',
        platform: android,
        // The test font is far wider than the app's, so at 412 the menu
        // can't fit at all; at 600 it fits and would sit on the edge.
        width: 600,
      );
      await tester.tap(find.byKey(const ValueKey('debt-more')));
      await tester.pumpAndSettle();
      final screen = tester.getSize(find.byType(MaterialApp).first).width;
      // The widest item spans the menu's panel.
      final menu = tester.getRect(
        find.byKey(const ValueKey('debt-lender-charge')),
      );
      expect(screen - menu.right, greaterThanOrEqualTo(Space.lg));
      expect(menu.left, greaterThanOrEqualTo(Space.lg));
    });

    testWidgets('a closed debt offers no new payment', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await detail(
        tester,
        session,
        'Scooter loan',
        platform: windows,
        width: 1440,
      );
      expect(find.text('Log a payment'), findsNothing);
      expect(find.text('Closed'), findsOneWidget);
      expect(find.text('Cancelled by payoff'), findsNWidgets(2));
      expect(find.text('Closed with a payoff'), findsOneWidget);
    });

    testWidgets('no schedule: no invented date, and Set schedule', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await detail(
        tester,
        session,
        'Emergency loan',
        platform: windows,
        width: 1440,
      );
      expect(find.text('Schedule not set'), findsOneWidget);
      expect(find.text('Set schedule'), findsOneWidget);
      expect(find.text('Last payment'), findsNothing);
      expect(find.text('Not available yet'), findsWidgets);
    });

    testWidgets('a varied amount asks for a check while it is close', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await detail(
        tester,
        session,
        'Appliance plan',
        platform: windows,
        width: 1440,
      );
      expect(find.text('Different each time'), findsOneWidget);
      expect(find.text('Without a breakdown'), findsOneWidget);
    });
  });

  testWidgets('Open as a page shows only the list', (tester) async {
    final session = PrototypeSession();
    addTearDown(session.dispose);
    await show(
      tester,
      session,
      platform: android,
      width: 360,
      tab: DebtsTab.schedule,
    );
    await tester.tap(find.byKey(const ValueKey('dues-view')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('dues-open-page')));
    await tester.pump();
    await tester.pump();
    // A page comes in over `long` (0.9, §10); the page under it goes
    // offstage the frame after.
    await tester.pump(Motion.long + Motion.quick);
    await tester.pump();
    expect(find.byType(DuesListPage), findsOneWidget);
    expect(find.byType(AppTabs<DebtsTab>), findsNothing);
    expect(find.textContaining('as of'), findsOneWidget);
  });

  // How it's worked out (14.5): each ⓘ ends on its card's figure.
  group('How it’s worked out', () {
    Future<void> open(WidgetTester tester, String title) async {
      final info = find.byKey(ValueKey('formula-info-$title'));
      await tester.ensureVisible(info);
      await tester.tap(info);
      await tester.pumpAndSettle();
      expect(find.text('How it’s worked out · $title'), findsOneWidget);
    }

    Future<void> close(WidgetTester tester) async {
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
    }

    testWidgets('Summary’s tiles end on their figures', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(tester, session, platform: windows, width: 1440);
      final today = civilToday();
      final summary = DebtsSummary(
        overviewDebtProgress(demoSample(today), today),
        today,
      );
      final credit = CreditInDebts(
        creditAccounts(demoSample(today), today),
        today,
      );
      await open(tester, 'What you owe');
      expect(
        find.text(
          'Each debt’s balance, plus what you owe on each card and pay-later account',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('= ${session.amount(summary.owed + credit.owed)}'),
        findsOneWidget,
      );
      await close(tester);
      await open(tester, 'Overdue');
      // Overdue counts credit's overdue months too (0.8), as What you owe
      // counts its balances; the demo's dates decide whether there are any.
      final overdue =
          summary.overdueTotal + sumMinor(credit.overdue.map((d) => d.left));
      expect(
        find.textContaining('= ${session.amount(overdue)}'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('formula-see-all')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('formula-see-all')));
      await tester.pumpAndSettle();
      expect(find.byType(DuesListPage), findsOneWidget);
    });

    testWidgets('Schedule and Payments explain their charts', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(
        tester,
        session,
        platform: windows,
        width: 1440,
        tab: DebtsTab.schedule,
      );
      await open(tester, 'Due and overdue');
      expect(find.textContaining('= '), findsWidgets);
      await close(tester);
      await open(tester, 'Upcoming by month');
      expect(find.text('Next six months'), findsWidgets);
      await close(tester);
      await show(
        tester,
        session,
        platform: windows,
        width: 1440,
        tab: DebtsTab.payments,
      );
      await open(tester, 'Paid over time');
      expect(find.text('Paid down this month'), findsWidgets);
      await close(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a debt’s Payoff: scheduled − left = logged so far', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await detail(
        tester,
        session,
        'Phone installment',
        platform: windows,
        width: 1440,
      );
      await open(tester, 'Payoff');
      expect(find.text('Scheduled − Left on the schedule'), findsOneWidget);
      expect(find.byKey(const ValueKey('formula-see-all')), findsNothing);
      await close(tester);
      // About this debt keeps no ⓘ: its principal range isn't explained.
      expect(
        find.byKey(const ValueKey('formula-info-About this debt')),
        findsNothing,
      );
    });

    testWidgets('a phone, hidden and incomplete: formulas, no amounts', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      session.togglePrivacy();
      await show(tester, session, platform: android, width: 412);
      await open(tester, 'What you owe');
      expect(find.text('= hidden'), findsWidgets);
      expect(find.textContaining('₱'), findsNothing);
      await close(tester);
      session.togglePrivacy();
      session.select(OverviewScenario.incomplete);
      await show(tester, session, platform: android, width: 412);
      await open(tester, 'What you owe');
      expect(find.text('= not available yet'), findsWidgets);
      expect(find.textContaining('₱'), findsNothing);
      await close(tester);
    });
  });
}
