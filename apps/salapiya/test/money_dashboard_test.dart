import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/app/overview_data.dart';
import 'package:salapiya/app/overview_demo.dart';
import 'package:salapiya/design_system/kit/kit.dart';
import 'package:salapiya/design_system/theme.dart';
import 'package:salapiya/features/finance/presentation/money_screen.dart';
import 'package:salapiya/finance/money_cards.dart';
import 'package:salapiya/finance/money_data.dart';
import 'package:salapiya/finance/money_demo.dart';
import 'package:salapiya/finance/debt_reversal.dart'
    show debtDependents, dependentKind, reversesWithDependents;
import 'package:salapiya/finance/money_details.dart';
import 'package:salapiya/finance/record_facts.dart';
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

const ownTabs = ['Accounts', 'Activity'];

void main() {
  Future<void> app(
    WidgetTester tester,
    Widget child, {
    required TargetPlatform platform,
    required double width,
    double text = 1,
    Brightness brightness = Brightness.light,
    double height = 3600,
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
    double height = 3600,
    String tab = 'Accounts',
  }) => app(
    tester,
    Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(Space.lg),
        child: MoneyScreen(
          key: UniqueKey(),
          session: session,
          initial: tab,
          actions: [
            for (final label in const [
              'Log expense',
              'Log income',
              'Log a transfer',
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

  Future<void> everyTab(WidgetTester tester, String label) async {
    for (final tab in ownTabs) {
      await tester.ensureVisible(find.byKey(ValueKey(tab)));
      await tester.pump();
      await tester.tap(find.byKey(ValueKey(tab)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final error = tester.takeException();
      expect(error, isNull, reason: '$label $tab: $error');
    }
  }

  LocalSnapshot sample() => demoSample(civilToday());

  LocalRevision record(String title) =>
      sample().revisions.lastWhere((r) => r.title.startsWith(title));

  group('sweep', () {
    testWidgets('Accounts and Activity at every size, text size and theme', (
      tester,
    ) async {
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
              reason: '$platform $width $text $brightness',
            );
            await everyTab(tester, '$platform $width $text $brightness');
          }
        }
      }
    });

    testWidgets('the Activity list layout at every size', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      for (final (platform, width) in sizes) {
        for (final text in [1.0, 2.0]) {
          await show(
            tester,
            session,
            platform: platform,
            width: width,
            text: text,
            tab: 'Activity',
          );
          await tester.tap(find.byTooltip('Layout: By day'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          await tester.tap(find.byKey(const ValueKey('activity-layout-list')));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          expect(find.byType(StatementList), findsOneWidget);
          final error = tester.takeException();
          expect(error, isNull, reason: '$platform $width $text: $error');
        }
      }
    });

    testWidgets('account details at every size, text size and theme', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      final s = sample();
      for (final a in s.accounts) {
        for (final (platform, width) in sizes) {
          for (final text in [1.0, 2.0]) {
            for (final brightness in Brightness.values) {
              await app(
                tester,
                AccountDetailView(
                  key: UniqueKey(),
                  listenable: session,
                  source: (context) => demoMoneySource(context, session),
                  accountId: a.id,
                ),
                platform: platform,
                width: width,
                text: text,
                brightness: brightness,
              );
              final error = tester.takeException();
              expect(
                error,
                isNull,
                reason: '${a.name} $platform $width $text $brightness: $error',
              );
            }
          }
        }
      }
    });

    testWidgets('transaction details at every size and text size', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      for (final title in const [
        'Work shoes',
        'Taxi home',
        'Reversal · Coffee beans',
        'Move to savings',
        'Balance adjustment',
        'Reconciliation',
        'Household run',
        'Salary',
        'Scooter loan payoff',
      ]) {
        final id = record(title).id;
        for (final (platform, width) in sizes) {
          for (final text in [1.0, 2.0]) {
            await app(
              tester,
              RecordDetailView(
                key: UniqueKey(),
                listenable: session,
                source: (context) => demoMoneySource(context, session),
                id: id,
              ),
              platform: platform,
              width: width,
              text: text,
            );
            final error = tester.takeException();
            expect(error, isNull, reason: '$title $platform $width: $error');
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
        expect(find.byType(SlimBar), findsNothing);
        expect(find.text('Amount hidden'), findsWidgets);
        expect(find.textContaining('₱'), findsNothing);
        expect(find.textContaining('+Amount'), findsNothing);
        await everyTab(tester, 'hidden $platform $width');
        expect(find.textContaining('₱'), findsNothing);
        session.togglePrivacy();

        session.select(OverviewScenario.incomplete);
        await show(tester, session, platform: platform, width: width);
        expect(
          find.text('Still getting your records from your other device'),
          findsOneWidget,
        );
        expect(find.text('Not available yet'), findsWidgets);
        expect(find.textContaining('₱'), findsNothing);
        await everyTab(tester, 'incomplete $platform $width');

        session.select(OverviewScenario.empty);
        await show(tester, session, platform: platform, width: width);
        expect(find.text('No accounts yet'), findsOneWidget);
        await everyTab(tester, 'empty $platform $width');
        session.select(OverviewScenario.local);
      }
    });
  });

  group('Accounts', () {
    testWidgets('the five-second answers are on the first screen', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(tester, session, platform: windows, width: 1440, height: 900);
      expect(find.text('Available money'), findsWidgets);
      expect(find.text('₱29,300.75'), findsWidgets);
      expect(find.text('Where your money is'), findsOneWidget);
      expect(find.text('Needs your attention'), findsOneWidget);
      final where = tester.getTopLeft(find.text('Where your money is'));
      expect(where.dy, lessThan(900));
    });

    testWidgets('Due in 7 days matches the Overview’s figure', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(tester, session, platform: windows, width: 1440);
      final today = civilToday();
      final week = OverviewDues.from(
        overviewDueSources(sample(), today),
        today,
        DuePeriod.week,
      );
      // The demo has something overdue, which the tile leaves to its caption.
      expect(week.overdue, isNotEmpty);
      final tile = find.byKey(const ValueKey('money-due'));
      expect(
        tester
            .widget<MoneyAmount>(
              find.descendant(of: tile, matching: find.byType(MoneyAmount)),
            )
            .text,
        session.amount(week.upcomingTotal),
      );
      expect(
        find.descendant(
          of: tile,
          // The tile leaves out a part that's empty, so on a day with
          // nothing upcoming in 7 days it reads "1 overdue".
          matching: find.text(
            [
              if (week.upcoming.isNotEmpty) '${week.upcoming.length} due',
              '${week.overdue.length} overdue',
            ].join(' · '),
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets('the table adds up to the tile', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(tester, session, platform: windows, width: 1440);
      final total = find.descendant(
        of: find.byKey(const ValueKey('accounts-total')),
        matching: find.text('₱29,300.75'),
      );
      expect(total, findsOneWidget);
      final rows = accountRows(sample(), civilToday());
      expect(
        sumMinor(rows.map((r) => r.balance)),
        availableMoney(sample(), civilToday()),
      );
    });

    testWidgets('archived accounts are a view of their own', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(tester, session, platform: windows, width: 1440);
      expect(find.text('Old savings'), findsNothing);
      await tester.tap(find.text('Archived'));
      await tester.pump();
      expect(find.text('Old savings'), findsOneWidget);
      expect(find.byKey(const ValueKey('accounts-total')), findsNothing);
    });

    testWidgets('the attention card sits beside the table; on phones its '
        'rows close the accounts card', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(tester, session, platform: windows, width: 1440);
      final table = tester.getRect(
        find.byKey(const ValueKey('money-accounts')),
      );
      final side = tester.getRect(
        find.byKey(const ValueKey('money-attention')),
      );
      expect(side.top, table.top);
      expect(side.bottom, table.bottom);
      await show(tester, session, platform: android, width: 360);
      expect(find.byKey(const ValueKey('money-attention')), findsNothing);
      final rows = find.descendant(
        of: find.byKey(const ValueKey('money-accounts')),
        matching: find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith('attention-'),
        ),
      );
      expect(rows, findsWidgets);
    });

    testWidgets('a phone: the accent, Needs you, the accounts, Recent, the '
        'card of rows, then Charts folded', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(tester, session, platform: android, width: 412);
      double top(String key) => tester.getTopLeft(find.byKey(ValueKey(key))).dy;
      final order = [
        'money-available',
        'money-accounts',
        'money-recent',
        'money-places',
        'money-charts',
      ];
      for (final (i, key) in order.indexed.skip(1)) {
        expect(top(key), greaterThan(top(order[i - 1])), reason: key);
      }
      // In and Out are one line in the accent; what it counts is in How
      // it's worked out, behind its ⓘ (14.5).
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('money-available')),
          matching: find.byKey(const ValueKey('formula-info-Available money')),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('In ₱'), findsOneWidget);
      expect(find.text('Cash and bank · card credit excluded'), findsNothing);
      // Where your money is starts on the first screen.
      expect(top('money-accounts'), lessThan(800));
      // The ways into Money's pages are rows, not a corner menu.
      expect(find.byKey(const ValueKey('money-accounts-menu')), findsNothing);
      for (final key in const [
        'money-categories',
        'money-drafts',
        'money-history',
      ]) {
        expect(find.byKey(ValueKey(key)), findsOneWidget, reason: key);
      }
      // Charts are folded until asked for.
      expect(find.byKey(const ValueKey('money-balance')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('money-charts')));
      await tester.pump();
      expect(find.byKey(const ValueKey('money-balance')), findsOneWidget);
    });

    testWidgets('a card header\'s link and menu center on each other', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      // Phones put the link under the title, where it has the room.
      for (final width in const [1440.0, 1200.0, 720.0]) {
        await show(tester, session, platform: windows, width: width);
        expect(
          tester.getCenter(find.byKey(const ValueKey('money-add-account'))).dy,
          tester
              .getCenter(find.byKey(const ValueKey('money-accounts-menu')))
              .dy,
          reason: '$width',
        );
      }
    });

    testWidgets('account icons follow the account, not its place', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(tester, session, platform: windows, width: 1440);
      final bank = find.byKey(
        ValueKey('row-account-${sample().accounts[1].id}'),
      );
      expect(
        find.descendant(
          of: bank,
          matching: find.byIcon(Icons.account_balance_outlined),
        ),
        findsOneWidget,
      );
    });

    testWidgets('tiles in a set keep their values level', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      for (final (platform, width) in sizes.skip(3)) {
        await show(tester, session, platform: platform, width: width);
        final tops = [
          for (final key in const ['money-available', 'money-in'])
            tester
                .getTopLeft(
                  find.descendant(
                    of: find.byKey(ValueKey(key)),
                    matching: find.byType(MoneyAmount),
                  ),
                )
                .dy,
        ];
        expect(tops.first, tops.last, reason: '$width');
      }
    });

    testWidgets('the trend line is centred on the amount, change and caption', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      for (final (platform, width) in const [
        (android, 412.0),
        (windows, 1200.0),
        (windows, 1440.0),
      ]) {
        await show(tester, session, platform: platform, width: width);
        final tile = find.byKey(const ValueKey('money-available'));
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
        // Beside the figures, not under them.
        expect(spark.left, greaterThan(amount.left), reason: '$width');
        expect(
          spark.center.dy,
          closeTo((amount.top + bottom) / 2, 0.5),
          reason: '$width',
        );
        // The caption sits right under the figures, as close as the
        // change line sits under the amount.
        final caption = find.descendant(
          of: tile,
          matching: find.byKey(const ValueKey('kpi-caption')),
        );
        expect(caption, findsOneWidget, reason: '$width');
        final changes = find.descendant(
          of: tile,
          matching: find.byType(ChangeLine),
        );
        final above = changes.evaluate().isEmpty
            ? amount.bottom
            : tester.getRect(changes.first).bottom;
        expect(
          tester.getRect(caption).top - above,
          closeTo(Space.xs, 0.5),
          reason: '$width',
        );
      }
    });

    testWidgets('table columns line up on every row', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(tester, session, platform: windows, width: 1440);
      final amounts = find.descendant(
        of: find.byKey(const ValueKey('accounts-table')),
        matching: find.byType(MoneyAmount),
      );
      final ends = {
        for (final element in amounts.evaluate())
          tester.getTopRight(find.byElementPredicate((e) => e == element)).dx,
      };
      expect(
        ends.length,
        2,
        reason: 'This month and Balance end at one x each',
      );
    });
  });

  group('Activity', () {
    testWidgets('records are grouped by day, with Later first', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(
        tester,
        session,
        platform: windows,
        width: 1440,
        tab: 'Activity',
      );
      await tester.tap(find.byKey(const ValueKey('activity-period')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const ValueKey('period-all')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final later = find.textContaining('not in your balance yet');
      final today = find.textContaining('Today · ');
      expect(later, findsOneWidget);
      expect(
        tester.getTopLeft(later).dy,
        lessThan(tester.getTopLeft(today).dy),
      );
    });

    testWidgets('on a phone a day’s total ends over the rows’ amounts', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(
        tester,
        session,
        platform: android,
        width: 412,
        tab: 'Activity',
      );
      // A day header with its total: a header's Wrap of the day and amount.
      final totals = find.descendant(
        of: find.byWidgetPredicate(
          (w) => w is Semantics && (w.properties.header ?? false),
        ),
        matching: find.byType(Wrap),
      );
      // One whose total shares the day's line (the test font is wide enough
      // to wrap a long one, as 200% text does).
      Finder? total;
      for (var i = 0; i < totals.evaluate().length && total == null; i++) {
        final texts = find.descendant(
          of: totals.at(i),
          matching: find.byType(Text),
        );
        if (tester.getTopLeft(texts.first).dy ==
            tester.getTopLeft(texts.last).dy) {
          total = texts.last;
        }
      }
      expect(total, isNotNull);
      // The first amount under that header.
      final top = tester.getBottomLeft(total!).dy;
      final under =
          [
            for (var i = 0; i < find.byType(MoneyAmount).evaluate().length; i++)
              tester.getRect(find.byType(MoneyAmount).at(i)),
          ].where((r) => r.top > top).toList()..sort(
            (a, b) => a.top.compareTo(b.top),
          );
      expect(tester.getTopRight(total).dx, moreOrLessEquals(under.first.right));
    });

    testWidgets('search finds an old record whatever the period', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(
        tester,
        session,
        platform: windows,
        width: 1440,
        tab: 'Activity',
      );
      const old = 'Freelance design project';
      expect(find.text(old), findsNothing);
      await tester.enterText(
        find.byKey(const ValueKey('money-search')),
        'freelance',
      );
      await tester.pump();
      expect(find.text(old), findsWidgets);
      expect(find.text('All dates'), findsOneWidget);
      expect(find.text('Search results'), findsOneWidget);
    });

    testWidgets('nothing matching offers a way back', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(
        tester,
        session,
        platform: windows,
        width: 1440,
        tab: 'Activity',
      );
      await tester.enterText(
        find.byKey(const ValueKey('money-search')),
        'zzzz',
      );
      await tester.pump();
      expect(find.text('Nothing matches'), findsOneWidget);
      await tester.tap(find.text('Clear filters'));
      await tester.pump();
      expect(find.text('Nothing matches'), findsNothing);
    });

    testWidgets('corrected and reversed records carry their pills', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(
        tester,
        session,
        platform: windows,
        width: 1440,
        tab: 'Activity',
      );
      await tester.tap(find.byKey(const ValueKey('activity-period')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const ValueKey('period-all')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.enterText(
        find.byKey(const ValueKey('money-search')),
        'taxi',
      );
      await tester.pump();
      expect(find.text('Corrected'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('money-search')),
        'coffee beans',
      );
      await tester.pump();
      expect(find.text('Reversed'), findsOneWidget);
    });

    testWidgets('amount columns are one width across day groups', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(
        tester,
        session,
        platform: windows,
        width: 1440,
        tab: 'Activity',
      );
      final amounts = find.descendant(
        of: find.byKey(const ValueKey('activity-table')),
        matching: find.byType(MoneyAmount),
      );
      final ends = {
        for (final element in amounts.evaluate())
          tester.getTopRight(find.byElementPredicate((e) => e == element)).dx,
      };
      expect(ends.length, 1);
    });

    testWidgets('each day has room above it and stays with its rows', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      final today = civilToday();
      final last = moneyActivity(
        sample(),
        (id) => id ?? '',
      ).lastWhere((r) => r.date == today);
      for (final (platform, width) in const [
        (windows, 1440.0),
        (android, 360.0),
      ]) {
        await show(
          tester,
          session,
          platform: platform,
          width: width,
          tab: 'Activity',
        );
        // This month has no yesterday on the 1st.
        await tester.tap(find.byKey(const ValueKey('activity-period')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Last 90 days').last);
        await tester.pumpAndSettle();
        final next = find.textContaining('Yesterday · ');
        final above = tester.getBottomLeft(
          find.byKey(ValueKey('row-${last.id}')),
        );
        final day = tester.getRect(next);
        expect(day.top - above.dy, Space.groupGap, reason: '$platform');
        // The date sits close to its own rows, with no hairline around it.
        for (final divider in find.byType(Divider).evaluate()) {
          final y = tester
              .getTopLeft(find.byElementPredicate((e) => e == divider))
              .dy;
          expect(
            y >= above.dy && y <= day.bottom + Space.xs,
            isFalse,
            reason: '$platform: a hairline at the day header',
          );
        }
      }
    });

    testWidgets('long lists grow by a page', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(
        tester,
        session,
        platform: windows,
        width: 1440,
        height: 9000,
        tab: 'Activity',
      );
      await tester.tap(find.byKey(const ValueKey('activity-period')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const ValueKey('period-all')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('Show more ·'), findsOneWidget);
      await tester.tap(find.textContaining('Show more ·'));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });

  group('details', () {
    testWidgets('an ordinary record offers Correct at the top', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      final id = record('Taxi home').id;
      await app(
        tester,
        RecordDetailView(
          listenable: session,
          source: (context) => demoMoneySource(context, session),
          id: id,
        ),
        platform: windows,
        width: 1200,
      );
      expect(find.byKey(const ValueKey('record-correct')), findsOneWidget);
    });

    // 0.9, §8: a debt added by mistake. Its page names what depends on it
    // and offers to reverse them all, where it used to say only "Reverse
    // those first".
    testWidgets('a debt names what depends on it and offers to reverse them '
        'together', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      final s = sample();
      final debt = s.current.firstWhere(
        (r) => reversesWithDependents(r) && debtDependents(s, r).length > 1,
      );
      final dependents = debtDependents(s, debt);
      LocalRevision? asked;
      for (final offered in [false, true]) {
        await app(
          tester,
          RecordDetailView(
            listenable: session,
            source: (context) {
              final d = demoMoneySource(context, session);
              return offered ? withReverseDebt(d, (r) => asked = r) : d;
            },
            id: debt.id,
          ),
          platform: windows,
          width: 1200,
        );
        final notice = find.byKey(const ValueKey('record-dependents'));
        expect(notice, findsOneWidget);
        expect(
          find.descendant(
            of: notice,
            matching: find.text('Other records depend on this one'),
          ),
          findsOneWidget,
        );
        expect(find.textContaining('Reverse those first'), findsNothing);
        for (final d in dependents) {
          expect(
            find.byKey(ValueKey('record-dependent-${d.id}')),
            findsOneWidget,
            reason: dependentKind(d),
          );
        }
        // Correct and Reverse stay off: only all of it can go.
        expect(find.byKey(const ValueKey('record-correct')), findsNothing);
        final all = find.byKey(const ValueKey('record-reverse-all'));
        if (!offered) {
          // The demo doesn't save, so it only lists them.
          expect(all, findsNothing);
          continue;
        }
        expect(
          find.descendant(
            of: all,
            matching: find.text(
              'Reverse this debt and ${dependents.length} records',
            ),
          ),
          findsOneWidget,
        );
        expect(
          tester.widget<AppButton>(all).variant,
          AppButtonVariant.destructive,
        );
        await tester.tap(all);
        await tester.pump();
        expect(asked?.id, debt.id);
      }
    });

    testWidgets('a record with a refund says what to do first', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      final id = record('Work shoes').id;
      await app(
        tester,
        RecordDetailView(
          listenable: session,
          source: (context) => demoMoneySource(context, session),
          id: id,
        ),
        platform: windows,
        width: 1200,
      );
      expect(find.textContaining('Reverse that first'), findsOneWidget);
      expect(find.textContaining('Refund · Work shoes'), findsOneWidget);
    });

    testWidgets('a balance check offers to adjust the difference', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      final id = record('Reconciliation').id;
      await app(
        tester,
        RecordDetailView(
          listenable: session,
          source: (context) => demoMoneySource(context, session),
          id: id,
        ),
        platform: windows,
        width: 1200,
      );
      expect(find.textContaining('Balance check · '), findsWidgets);
      expect(find.text('No money moved'), findsOneWidget);
      expect(find.text('Adjust balance to match'), findsOneWidget);
      expect(find.text('Actual balance'), findsOneWidget);
      expect(find.text('Balance in Salapiya'), findsOneWidget);
    });

    testWidgets('an account shows its own statement, closing on its balance', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      final s = sample();
      final a = s.accounts.first;
      await app(
        tester,
        AccountDetailView(
          listenable: session,
          source: (context) => demoMoneySource(context, session),
          accountId: a.id,
        ),
        platform: windows,
        width: 1200,
        height: 9000,
      );
      await tester.tap(find.byTooltip('Layout: By day'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const ValueKey('account-layout-list')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Closing balance'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('statement-totals')),
          matching: find.text(
            session.amount(s.balance(a.id, through: civilToday())),
          ),
        ),
        findsOneWidget,
      );
    });
  });

  group('details changes', () {
    testWidgets(
      'a renamed debt’s record keeps its first name and type in Edit history',
      (tester) async {
        final session = PrototypeSession();
        addTearDown(session.dispose);
        final debt = sample().current.firstWhere(
          (r) => financeType(r) == 'debtImport' && r.title == 'Appliance plan',
        );
        // The record underneath still has what it was saved with.
        expect(sample().stored.revision(debt.id).title, 'Appliance store loan');
        expect(debt.values['debtType'], 'bnpl');
        await app(
          tester,
          RecordDetailView(
            listenable: session,
            source: (context) => demoMoneySource(context, session),
            id: debt.id,
          ),
          platform: windows,
          width: 1200,
        );
        expect(find.text('Appliance plan'), findsWidgets);
        final history = find.byKey(const ValueKey('record-history'));
        expect(
          find.descendant(of: history, matching: find.text('Details changed')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: history,
            matching: find.textContaining(
              'Name: Appliance store loan → Appliance plan',
            ),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: history,
            matching: find.textContaining(
              'Type: Personal loan → Buy now pay later',
            ),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: history,
            matching: find.textContaining('The store calls it a plan'),
          ),
          findsOneWidget,
        );
        // Above the versions, in the same list.
        final change = tester.getTopLeft(find.text('Details changed')).dy;
        final version = tester
            .getTopLeft(find.byKey(ValueKey('version-${debt.id}')))
            .dy;
        expect(change, lessThan(version));
      },
    );

    testWidgets('an account’s menu starts with Edit details', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await app(
        tester,
        AccountDetailView(
          listenable: session,
          source: (context) => demoMoneySource(context, session),
          accountId: sample().accounts.first.id,
        ),
        platform: android,
        width: 412,
        height: 9000,
      );
      await tester.tap(find.byKey(const ValueKey('account-more')));
      await tester.pumpAndSettle();
      final first = tester
          .getTopLeft(find.byKey(const ValueKey('account-edit-details')))
          .dy;
      final next = tester
          .getTopLeft(find.byKey(const ValueKey('account-log-income')))
          .dy;
      expect(first, lessThan(next));
    });

    testWidgets('each category has Edit details and Edit history', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      for (final (platform, width) in [(windows, 1200.0), (android, 412.0)]) {
        await app(
          tester,
          CategoriesView(
            listenable: session,
            source: (context) => demoMoneySource(context, session),
          ),
          platform: platform,
          width: width,
          text: platform == android ? 2 : 1,
          height: 9000,
        );
        expect(tester.takeException(), isNull);
        final id = sample().categories.first.id;
        await tester.tap(find.byKey(ValueKey('category-more-$id')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(ValueKey('category-edit-details-$id')),
          findsOneWidget,
        );
        expect(find.byKey(ValueKey('category-history-$id')), findsOneWidget);
        await tester.tapAt(const Offset(4, 4));
        await tester.pumpAndSettle();
      }
    });

    testWidgets('a category’s Edit history page lists its earlier names', (
      tester,
    ) async {
      await app(
        tester,
        DetailHistoryPage(
          name: 'Pet care',
          changes: [
            DetailChange('b', '2026-11-14', 'Shorter', const [
              ('Name', 'Pets and vet', 'Pet care'),
            ]),
            DetailChange('a', '2026-11-01', '', const [
              ('Name', 'Pets', 'Pets and vet'),
            ]),
          ],
        ),
        platform: windows,
        width: 1200,
      );
      expect(find.text('Details changed'), findsNWidgets(2));
      expect(
        find.textContaining('Name: Pets and vet → Pet care · Shorter'),
        findsOneWidget,
      );
      await app(
        tester,
        const DetailHistoryPage(name: 'Food', changes: []),
        platform: android,
        width: 412,
      );
      expect(find.text('No changes yet'), findsOneWidget);
    });
  });

  // How it's worked out (14.5): the ⓘ opens the card's own figures.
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

    testWidgets('the tiles and Where your money is end on their figures', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(tester, session, platform: windows, width: 1440);
      await open(tester, 'Available money');
      expect(find.textContaining('= ₱29,300.75'), findsOneWidget);
      await close(tester);
      await open(tester, 'Where your money is');
      expect(find.textContaining('= ₱29,300.75'), findsWidgets);
      await close(tester);
      final today = civilToday();
      final week = OverviewDues.from(
        overviewDueSources(sample(), today),
        today,
        DuePeriod.week,
      );
      await open(tester, 'Due in 7 days');
      expect(
        find.textContaining('= ${session.amount(week.upcomingTotal)}'),
        findsWidgets,
      );
      expect(find.byKey(const ValueKey('formula-see-all')), findsOneWidget);
      await close(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a phone: the footnote is the first line, Why? opens', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(tester, session, platform: android, width: 412);
      expect(find.byType(InfoControl), findsNothing);
      await open(tester, 'Available money');
      expect(
        find.text(
          'Every cash and bank balance added up; card credit isn’t counted',
        ),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('formula-why-Available money')),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('card debt and card credit stay out'),
        findsOneWidget,
      );
      await close(tester);
    });

    testWidgets('hidden and incomplete leave the numbers out', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      session.togglePrivacy();
      await show(tester, session, platform: windows, width: 1440);
      await open(tester, 'Available money');
      expect(find.text('= hidden'), findsWidgets);
      expect(find.textContaining('₱'), findsNothing);
      await close(tester);
      session.togglePrivacy();
      session.select(OverviewScenario.incomplete);
      await show(tester, session, platform: windows, width: 1440);
      await open(tester, 'Available money');
      expect(find.text('= not available yet'), findsWidgets);
      expect(find.textContaining('₱'), findsNothing);
      await close(tester);
    });

    testWidgets('Activity and an account’s statement explain their totals', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await show(
        tester,
        session,
        platform: windows,
        width: 1440,
        tab: 'Activity',
      );
      final info = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('formula-info-'),
      );
      expect(info, findsOneWidget);
      await tester.tap(info);
      await tester.pumpAndSettle();
      expect(find.text('Money in − Money out'), findsOneWidget);
      await close(tester);
      final s = sample();
      final id = s.accounts.first.id;
      await app(
        tester,
        AccountDetailView(
          listenable: session,
          source: (context) => demoMoneySource(context, session),
          accountId: id,
        ),
        platform: windows,
        width: 1440,
      );
      await open(tester, 'Balance');
      expect(
        find.textContaining(
          '= ${session.amount(s.balance(id, through: civilToday()))}',
        ),
        findsOneWidget,
      );
      await close(tester);
    });

    testWidgets('a balance check: actual − in Salapiya = the difference', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      final r = record('Reconciliation');
      await app(
        tester,
        RecordDetailView(
          listenable: session,
          source: (context) => demoMoneySource(context, session),
          id: r.id,
        ),
        platform: windows,
        width: 1440,
      );
      await open(tester, 'What this did');
      expect(
        find.textContaining('= ${session.amount(r.amount)}'),
        findsOneWidget,
      );
      await close(tester);
    });
  });
}

/// The demo's Money, with Reverse this debt and its records offered: the
/// demo itself doesn't save, so it leaves the action out.
MoneySource withReverseDebt(
  MoneySource d,
  void Function(LocalRevision debt) reverseDebt,
) {
  final a = d.actions;
  return MoneySource(
    today: d.today,
    snapshot: d.snapshot,
    complete: d.complete,
    hidden: d.hidden,
    amount: d.amount,
    categoryName: d.categoryName,
    waiting: d.waiting,
    cards: d.cards,
    pending: d.pending,
    pendingCount: d.pendingCount,
    needsReview: d.needsReview,
    syncLabel: d.syncLabel,
    onReview: d.onReview,
    draftCount: d.draftCount,
    importDraft: d.importDraft,
    files: d.files,
    actions: MoneyActions(
      logExpense: a.logExpense,
      logIncome: a.logIncome,
      logTransfer: a.logTransfer,
      addAccount: a.addAccount,
      addCategory: a.addCategory,
      checkBalance: a.checkBalance,
      adjustBalance: a.adjustBalance,
      archive: a.archive,
      openAccount: a.openAccount,
      openRecord: a.openRecord,
      openCategories: a.openCategories,
      openDrafts: a.openDrafts,
      correct: a.correct,
      reverse: a.reverse,
      refund: a.refund,
      adjustToMatch: a.adjustToMatch,
      form: a.form,
      openItem: a.openItem,
      openForecast: a.openForecast,
      openCardDues: a.openCardDues,
      openCreditReport: a.openCreditReport,
      exportCsv: a.exportCsv,
      importFile: a.importFile,
      continueImport: a.continueImport,
      openImport: a.openImport,
      attachFile: a.attachFile,
      openFile: a.openFile,
      logAgain: a.logAgain,
      changeMonths: a.changeMonths,
      reverseDebt: reverseDebt,
    ),
  );
}
