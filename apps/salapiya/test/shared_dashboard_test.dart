import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/app.dart';
import 'package:salapiya/app/shell.dart';
import 'package:salapiya/app/shell_navigation.dart';
import 'package:salapiya/design_system/kit/kit.dart';
import 'package:salapiya/design_system/theme.dart';
import 'package:salapiya/features/finance/presentation/shared_screen.dart';
import 'package:salapiya/finance/money_details.dart' show isFormDraft;
import 'package:salapiya/gallery/settings.dart';
import 'package:salapiya/local/finance_domain.dart';
import 'package:salapiya/local/local_profiles.dart';
import 'package:salapiya/local/local_runtime.dart';
import 'package:salapiya/local/local_store.dart';
import 'package:salapiya/prototype/scenarios.dart';
import 'package:salapiya/shared/shared_bills_tab.dart' show ExpenseFilter;
import 'package:salapiya/shared/shared_cards.dart';
import 'package:salapiya/shared/shared_data.dart';
import 'package:salapiya/shared/shared_demo.dart';
import 'package:salapiya/shared/shared_hub.dart';
import 'package:salapiya/shared/shared_pages.dart';

import 'local_money_journey.dart';
import 'local_test_support.dart';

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

  /// The section with a group open. [choose] leaves it to the section.
  Future<void> section(
    WidgetTester tester,
    PrototypeSession session, {
    required TargetPlatform platform,
    required double width,
    double text = 1,
    Brightness brightness = Brightness.light,
    SharedHub? hub,
    String tab = 'Home',
    bool choose = false,
    String group = demoHouseholdId,
  }) {
    var used = hub;
    if (used == null) {
      used = SharedHub(session);
      if (!choose) used.selected = group;
      addTearDown(used.dispose);
    }
    return app(
      tester,
      Scaffold(
        body: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(Space.lg),
            child: SharedScreen(session: session, hub: used, initial: tab),
          ),
        ),
      ),
      platform: platform,
      width: width,
      text: text,
      brightness: brightness,
    );
  }

  group('sweep', () {
    for (final (platform, width) in sizes) {
      for (final text in [1.0, 2.0]) {
        for (final brightness in Brightness.values) {
          testWidgets(
            'Home at ${platform.name} $width, ${text * 100}% text, ${brightness.name}',
            (tester) async {
              final session = PrototypeSession();
              addTearDown(session.dispose);
              await section(
                tester,
                session,
                platform: platform,
                width: width,
                text: text,
                brightness: brightness,
              );
              expect(tester.takeException(), isNull);
              // Every group opens on Home: where I stand, then the master
              // list (Simpler groups).
              expect(find.text('Where you stand'), findsOneWidget);
              expect(find.text('Shared expenses'), findsOneWidget);
              expect(find.text('Household'), findsWidgets);
              await tester.pumpWidget(const SizedBox.shrink());
            },
          );
        }
      }
    }

    for (final (platform, width) in sizes) {
      for (final text in [1.0, 2.0]) {
        for (final brightness in Brightness.values) {
          testWidgets(
            'Payments at ${platform.name} $width, ${text * 100}% text, ${brightness.name}',
            (tester) async {
              final session = PrototypeSession();
              addTearDown(session.dispose);
              await section(
                tester,
                session,
                platform: platform,
                width: width,
                text: text,
                brightness: brightness,
                tab: 'Payments',
              );
              expect(tester.takeException(), isNull);
              expect(find.text('Waiting for you'), findsOneWidget);
              expect(find.text('Waiting for others'), findsOneWidget);
              expect(find.text('Between you and others'), findsNothing);
              await tester.pumpWidget(const SizedBox.shrink());
            },
          );
        }
      }
    }

    for (final (platform, width) in sizes) {
      for (final text in [1.0, 2.0]) {
        for (final brightness in Brightness.values) {
          testWidgets(
            'chooser at ${platform.name} $width, ${text * 100}% text, ${brightness.name}',
            (tester) async {
              final session = PrototypeSession();
              addTearDown(session.dispose);
              await section(
                tester,
                session,
                platform: platform,
                width: width,
                text: text,
                brightness: brightness,
                choose: true,
              );
              expect(tester.takeException(), isNull);
              expect(find.text('Boracay trip'), findsOneWidget);
              await tester.pumpWidget(const SizedBox.shrink());
            },
          );
        }
      }
    }

    for (final scenario in [
      OverviewScenario.empty,
      OverviewScenario.incomplete,
      OverviewScenario.pending,
      OverviewScenario.review,
      OverviewScenario.waiting,
    ]) {
      for (final (platform, width) in const [
        (android, 320.0),
        (windows, 1200.0),
      ]) {
        for (final text in [1.0, 2.0]) {
          testWidgets('${scenario.name} at ${platform.name} $width, $text', (
            tester,
          ) async {
            final session = PrototypeSession()..select(scenario);
            addTearDown(session.dispose);
            await section(
              tester,
              session,
              platform: platform,
              width: width,
              text: text,
            );
            expect(tester.takeException(), isNull);
            await section(
              tester,
              session,
              platform: platform,
              width: width,
              text: text,
              tab: 'Payments',
            );
            expect(tester.takeException(), isNull);
            await tester.pumpWidget(const SizedBox.shrink());
          });
        }
      }
    }

    for (final (platform, width) in sizes) {
      testWidgets('hidden amounts at ${platform.name} $width', (tester) async {
        final session = PrototypeSession()..togglePrivacy();
        addTearDown(session.dispose);
        await section(tester, session, platform: platform, width: width);
        expect(tester.takeException(), isNull);
        expect(find.textContaining('₱'), findsNothing);
        // A phone folds the chart under Charts (picked 24 November).
        if (platform == android) {
          await tester.ensureVisible(
            find.byKey(const ValueKey('bills-charts')),
          );
          await tester.tap(find.byKey(const ValueKey('bills-charts')));
          await tester.pump();
          expect(find.textContaining('₱'), findsNothing);
        }
        expect(find.text('Amounts hidden'), findsWidgets);
        await section(
          tester,
          session,
          platform: platform,
          width: width,
          tab: 'Payments',
        );
        expect(tester.takeException(), isNull);
        expect(find.textContaining('₱'), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  });

  group('a phone', () {
    // A group that only splits bills opens on Home too (Boracay trip in the
    // demo), with no tools card.
    const trip = '20000000-0000-4000-8000-000000000002';
    testWidgets('Home: where I stand first, then the expenses, everyone and '
        'the charts folded', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await section(
        tester,
        session,
        platform: android,
        width: 412,
        group: trip,
      );
      double top(String key) => tester.getTopLeft(find.byKey(ValueKey(key))).dy;
      final order = [
        'shared-standing',
        'bills-$trip',
        'home-who-owes',
        'bills-charts',
      ];
      for (final (i, key) in order.indexed.skip(1)) {
        expect(top(key), greaterThan(top(order[i - 1])), reason: key);
      }
      // The summary answers what I owe, what I'm owed and my part at once.
      expect(top('shared-standing'), lessThan(400));
      expect(find.text('You owe'), findsWidgets);
      expect(find.text('Owed to you'), findsWidgets);
      expect(find.byKey(const ValueKey('home-part')), findsOneWidget);
      expect(find.byType(KpiTile), findsNothing);
      expect(find.byKey(const ValueKey('home-tools')), findsNothing);
      // The charts are folded until asked for.
      expect(find.byType(SharedOverTimeCard), findsNothing);
      await tester.ensureVisible(find.byKey(const ValueKey('bills-charts')));
      await tester.tap(find.byKey(const ValueKey('bills-charts')));
      await tester.pump();
      expect(find.byType(SharedOverTimeCard), findsOneWidget);
    });

    testWidgets('Home with tools: what needs me is the summary\'s last line, '
        'ready to add tops the list, and Repeating bills is a row', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await section(tester, session, platform: android, width: 412);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('home-needs-line')), findsOneWidget);
      expect(find.byKey(const ValueKey('home-needs')), findsNothing);
      expect(find.textContaining('Home internet for'), findsWidgets);
      expect(find.byKey(const ValueKey('home-repeating')), findsOneWidget);
      double top(String key) => tester.getTopLeft(find.byKey(ValueKey(key))).dy;
      expect(top('home-tools'), greaterThan(top('home-who-owes')));
      // The line opens what needs me, as a sheet.
      await tester.tap(find.byKey(const ValueKey('home-needs-line')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Confirm'), findsWidgets);
    });

    testWidgets('Windows: the summary beside what needs me and everyone; the '
        'master table has a column per person', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await section(tester, session, platform: windows, width: 1440);
      expect(find.byType(KpiTile), findsNothing);
      expect(find.byKey(const ValueKey('home-needs')), findsOneWidget);
      expect(find.byKey(const ValueKey('home-needs-line')), findsNothing);
      final summary = tester.getTopLeft(
        find.byKey(const ValueKey('shared-standing')),
      );
      final needs = tester.getTopLeft(find.byKey(const ValueKey('home-needs')));
      expect(needs.dy, summary.dy);
      expect(needs.dx, greaterThan(summary.dx));
      final table = find.byKey(const ValueKey('shared-bills-table'));
      for (final name in const ['You', 'Nico', 'Tala']) {
        expect(
          find.descendant(of: table, matching: find.text(name)),
          findsWidgets,
          reason: name,
        );
      }
      expect(find.text('Totals'), findsOneWidget);
    });
  });

  group('states', () {
    testWidgets('an incomplete download never shows ₱', (tester) async {
      final session = PrototypeSession()..select(OverviewScenario.incomplete);
      addTearDown(session.dispose);
      await section(tester, session, platform: windows, width: 1200);
      expect(find.textContaining('₱'), findsNothing);
      expect(
        find.text('Still getting your records from your other device'),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('no groups offers Create and Join', (tester) async {
      final session = PrototypeSession()..select(OverviewScenario.empty);
      addTearDown(session.dispose);
      await section(tester, session, platform: windows, width: 1200);
      expect(find.byKey(const ValueKey('shared-empty')), findsOneWidget);
      expect(find.text('Create a group'), findsOneWidget);
      expect(find.text('Join with a code'), findsOneWidget);
      expect(find.byKey(const ValueKey('shared-tabs')), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('a waiting bill and a refused one show where they apply', (
      tester,
    ) async {
      final pending = PrototypeSession()..select(OverviewScenario.pending);
      addTearDown(pending.dispose);
      await section(tester, pending, platform: windows, width: 1440);
      expect(find.text('1 change is waiting for the group.'), findsOneWidget);
      expect(find.text('Birthday cake'), findsWidgets);
      await tester.pumpWidget(const SizedBox.shrink());

      final review = PrototypeSession()..select(OverviewScenario.review);
      addTearDown(review.dispose);
      await section(tester, review, platform: windows, width: 1440);
      // Needs you shows four rows beside the summary; the rest are a tap
      // away (review 1).
      final all = find.byKey(const ValueKey('home-needs-all'));
      if (all.evaluate().isNotEmpty) {
        await tester.tap(all);
        await tester.pumpAndSettle();
      }
      expect(
        find.text(
          'The group changed while you were working. Check it and try again.',
        ),
        findsWidgets,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('offline says what still works', (tester) async {
      final session = PrototypeSession()..select(OverviewScenario.waiting);
      addTearDown(session.dispose);
      await section(tester, session, platform: android, width: 360);
      expect(find.text('You’re offline'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('a one-member group asks for someone', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      final hub = SharedHub(session)..selected = demoNewGroupId;
      addTearDown(hub.dispose);
      await section(tester, session, platform: windows, width: 1200, hub: hub);
      expect(find.text('Just you so far'), findsWidgets);
      expect(find.text('Log a payment between members'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('a group the user left shows earlier records and no totals', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      final hub = SharedHub(session)
        ..selected = demoSharedGroups(civilToday())[3].id;
      addTearDown(hub.dispose);
      await section(tester, session, platform: windows, width: 1200, hub: hub);
      expect(tester.takeException(), isNull);
      expect(find.text('Move-out cleaning'), findsOneWidget);
      expect(find.text('Not available yet'), findsWidgets);
      expect(find.text('Add shared expense'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('the Windows switcher shows each group’s standing', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await section(tester, session, platform: windows, width: 1200);
      await tester.tap(find.byKey(const ValueKey('shared-switcher')));
      await tester.pump();
      expect(find.text('Boracay trip'), findsOneWidget);
      expect(find.textContaining('You owe ₱'), findsOneWidget);
      expect(find.text('You’ve left this group'), findsOneWidget);
      expect(find.text('Join with a code'), findsOneWidget);
      await tester.tap(find.text('Boracay trip'));
      await tester.pumpAndSettle();
      expect(find.text('Hotel, two nights'), findsWidgets);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('the Android switcher is a sheet', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await section(tester, session, platform: android, width: 360);
      // What's to confirm is the summary's Needs you line (Simpler groups).
      expect(find.textContaining('1 to confirm'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('shared-switcher')));
      await tester.pumpAndSettle();
      // A dropdown under a label, not every group listed (24 November).
      expect(find.text('Choose a group'), findsOneWidget);
      expect(find.byKey(const ValueKey('switch-about')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('switch-group')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Boracay trip').last);
      await tester.pumpAndSettle();
      expect(find.text('Hotel, two nights'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('payments', () {
    Future<PrototypeSession> open(WidgetTester tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await section(
        tester,
        session,
        platform: windows,
        width: 1440,
        tab: 'Payments',
      );
      return session;
    }

    testWidgets('the tab answers who paid whom and what’s waiting', (
      tester,
    ) async {
      await open(tester);
      // No tiles: what waits for me, what waits for others, then everything.
      expect(find.byType(KpiTile), findsNothing);
      expect(find.text('Waiting for you'), findsOneWidget);
      expect(find.text('Waiting for others'), findsOneWidget);
      final waiting = find.byKey(const ValueKey('shared-waiting'));
      final others = find.byKey(const ValueKey('shared-waiting-others'));
      // One waiting for the user, and one Nico confirmed for them.
      expect(
        find.descendant(of: waiting, matching: find.text('Tala → You')),
        findsNWidgets(2),
      );
      final forYou = find.byKey(const ValueKey('shared-for-you'));
      expect(
        find.descendant(of: forYou, matching: find.text('Tala → You')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: waiting, matching: find.text('Confirmed for you')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: others, matching: find.text('Confirm for Nico')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: waiting, matching: find.text('Confirm')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: waiting, matching: find.byType(ListEnd)),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('filters narrow the list, and each state has a name', (
      tester,
    ) async {
      await open(tester);
      final table = find.byKey(const ValueKey('shared-payments-table'));
      // Disputed sits with cancelled and reversed (Simpler groups).
      await tester.tap(find.byKey(const ValueKey(PaymentFilter.closed)));
      await tester.pump();
      expect(
        find.descendant(of: table, matching: find.text('Disputed')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: table, matching: find.text('Confirmed')),
        findsNothing,
      );
      expect(
        find.descendant(of: table, matching: find.text('Cancelled')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: table, matching: find.text('Reversed')),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('payment amounts share one measured column', (tester) async {
      await open(tester);
      final amounts = find.descendant(
        of: find.byKey(const ValueKey('shared-payments-table')),
        matching: find.byType(MoneyAmount),
      );
      expect(amounts, findsWidgets);
      expect(
        {
          for (final e in amounts.evaluate())
            tester.getTopRight(find.byWidget(e.widget)).dx,
        }.length,
        1,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets(
      'Confirm in a row is a button that ends flush with the amount',
      (tester) async {
        await open(tester);
        final waiting = find.byKey(const ValueKey('shared-waiting'));
        final amount = tester.getTopRight(
          find
              .descendant(of: waiting, matching: find.byType(MoneyAmount))
              .first,
        );
        final button = find.ancestor(
          of: find.descendant(of: waiting, matching: find.text('Confirm')),
          matching: find.byType(AppButton),
        );
        expect(button, findsOneWidget);
        expect(tester.getTopRight(button).dx, closeTo(amount.dx, 1));
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets('every answer in a row is a button: mine filled, someone '
        'else’s outlined; Disputed is a red pill', (tester) async {
      await open(tester);
      final waiting = find.byKey(const ValueKey('shared-waiting'));
      final mine = find.ancestor(
        of: find.descendant(
          of: waiting,
          matching: find.text('Confirm it myself'),
        ),
        matching: find.byType(AppButton),
      );
      expect(mine, findsOneWidget);
      expect(tester.widget<AppButton>(mine).variant, AppButtonVariant.primary);
      final others = find.byKey(const ValueKey('shared-waiting-others'));
      final forThem = find.ancestor(
        of: find.descendant(
          of: others,
          matching: find.textContaining('Confirm for'),
        ),
        matching: find.byType(AppButton),
      );
      expect(forThem, findsOneWidget);
      expect(
        tester.widget<AppButton>(forThem).variant,
        AppButtonVariant.secondary,
      );
      final disputed = find.ancestor(
        of: find.descendant(of: others, matching: find.text('Disputed')),
        matching: find.byType(StatusPill),
      );
      expect(disputed, findsOneWidget);
      expect(tester.widget<StatusPill>(disputed).tone, PillTone.error);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('who owes whom isn’t repeated here: it’s on Home', (
      tester,
    ) async {
      await open(tester);
      expect(find.byKey(const ValueKey('shared-pairs')), findsNothing);
      expect(find.text('Between you and others'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('a group with no payments says so on every card', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      final hub = SharedHub(session)..selected = demoNewGroupId;
      addTearDown(hub.dispose);
      await section(
        tester,
        session,
        platform: windows,
        width: 1200,
        hub: hub,
        tab: 'Payments',
      );
      expect(find.text('Nothing waiting'), findsNWidgets(2));
      expect(find.text('No payments yet'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('offline, a row offers no Confirm that would fail', (
      tester,
    ) async {
      final session = PrototypeSession()..select(OverviewScenario.waiting);
      addTearDown(session.dispose);
      await section(
        tester,
        session,
        platform: windows,
        width: 1200,
        tab: 'Payments',
      );
      expect(find.text('Confirm'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('Confirm in a row asks first, with what’s applied', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
      // The title asks the real question (Simpler groups).
      expect(find.textContaining('Did you get'), findsOneWidget);
      expect(find.textContaining('Tala logged'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('alignment', () {
    testWidgets('expense amounts share one measured column each', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await section(tester, session, platform: windows, width: 1440);
      final table = find.byKey(const ValueKey('shared-bills-table'));
      final amounts = find.descendant(
        of: table,
        matching: find.byType(MoneyAmount),
      );
      expect(amounts, findsWidgets);
      // Total and one column per person with a part: every amount ends on
      // one of those edges, whatever its length.
      final people = peopleTotals(
        demoSharedGroups(civilToday()).first,
        null,
      ).length;
      final all = <int>{
        for (final e in amounts.evaluate())
          tester.getTopRight(find.byWidget(e.widget)).dx.round(),
      };
      expect(all.length, lessThanOrEqualTo(people + 1));
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('Total is the last column, and a filter moves no column', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await section(tester, session, platform: windows, width: 1440);
      final table = find.byKey(const ValueKey('shared-bills-table'));
      double left(String label) => tester
          .getTopLeft(
            find.descendant(of: table, matching: find.text(label)).first,
          )
          .dx;
      double right(String label) => tester
          .getTopRight(
            find.descendant(of: table, matching: find.text(label)).first,
          )
          .dx;
      // Each person's part, then Total at the right end (review 1).
      for (final name in const ['You', 'Nico', 'Tala']) {
        expect(right('Total'), greaterThan(right(name)), reason: name);
      }
      final before = {
        for (final label in const ['Paid by', 'Total', 'Nico'])
          label: left(label),
      };
      for (final f in const ['I’m in', 'I paid', 'All']) {
        await tester.tap(
          find.descendant(
            of: find.byKey(const ValueKey('expenses-filter')),
            matching: find.text(f),
          ),
        );
        await tester.pumpAndSettle();
        for (final e in before.entries) {
          expect(left(e.key), e.value, reason: '${e.key} after $f');
        }
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('a swipe on Shared expenses changes its filter (review 6)', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await section(tester, session, platform: android, width: 412);
      MiniSegmented<ExpenseFilter> filter() =>
          tester.widget(find.byKey(const ValueKey('expenses-filter')));
      expect(filter().selected, ExpenseFilter.all);
      final rows = find.byKey(const ValueKey('shared-bills-table'));
      await tester.ensureVisible(rows);
      await tester.pumpAndSettle();
      await tester.fling(rows, const Offset(-Space.xxxl * 2, 0), 1000);
      await tester.pumpAndSettle();
      expect(filter().selected, ExpenseFilter.mine);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('the attention list starts at the top and closes', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await section(tester, session, platform: windows, width: 1440);
      final card = find.byKey(const ValueKey('home-needs'));
      final title = find.descendant(of: card, matching: find.text('Needs you'));
      // The first row sits under the title; four rows show beside the
      // summary, then See all (review 1).
      final rows = find.descendant(
        of: card,
        matching: find.byType(AdaptiveRow),
      );
      expect(rows, findsNWidgets(4));
      expect(
        tester.getTopLeft(rows.first).dy - tester.getBottomLeft(title).dy,
        lessThan(Space.xxxl),
      );
      expect(
        find.descendant(of: card, matching: find.byType(ListEnd)),
        findsOneWidget,
      );
      // A linked record that changed and a draft are listed with the rest.
      await tester.tap(find.byKey(const ValueKey('home-needs-all')));
      await tester.pumpAndSettle();
      expect(find.text('Weekly market'), findsWidgets);
      expect(find.text('Gas refill'), findsWidgets);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('pages', () {
    Future<void> page(
      WidgetTester tester,
      Widget child, {
      TargetPlatform platform = windows,
      double width = 1200,
      double text = 1,
    }) async {
      await app(tester, child, platform: platform, width: width, text: text);
      await tester.pump();
    }

    for (final (platform, width) in sizes) {
      testWidgets('bill and group pages at ${platform.name} $width', (
        tester,
      ) async {
        final session = PrototypeSession();
        addTearDown(session.dispose);
        final hub = SharedHub(session);
        addTearDown(hub.dispose);
        final g = hub.source().groups.first;
        final me = g.participant(demoActor);
        final corrected = sharedBillRows(g, me).firstWhere((r) => r.corrected);
        for (final text in [1.0, 2.0]) {
          await page(
            tester,
            SharedBillPage(hub: hub, group: g.id, bill: corrected.id),
            platform: platform,
            width: width,
            text: text,
          );
          expect(tester.takeException(), isNull);
          expect(find.text('Corrected'), findsOneWidget);
          expect(find.text('What this left'), findsOneWidget);
          // Edit history is under Details (Simpler groups).
          await tester.ensureVisible(
            find.byKey(const ValueKey('bill-details')),
          );
          await tester.tap(find.byKey(const ValueKey('bill-details')));
          await tester.pump();
          expect(find.text('Earlier version'), findsOneWidget);
          await page(
            tester,
            SharedGroupPage(hub: hub, group: g.id),
            platform: platform,
            width: width,
            text: text,
          );
          expect(tester.takeException(), isNull);
          expect(find.text('Where everyone stands'), findsOneWidget);
        }
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }

    for (final (platform, width) in sizes) {
      testWidgets('payment and shareable pages at ${platform.name} $width', (
        tester,
      ) async {
        final session = PrototypeSession();
        addTearDown(session.dispose);
        final hub = SharedHub(session);
        addTearDown(hub.dispose);
        final g = hub.source().groups.first;
        final me = g.participant(demoActor);
        final rows = sharedPaymentRows(g, me, civilToday());
        final bill = sharedBillRows(g, me).firstWhere((r) => r.refunds > 0);
        for (final text in [1.0, 2.0]) {
          for (final p in rows) {
            await page(
              tester,
              SharedPaymentPage(hub: hub, group: g.id, payment: p.id),
              platform: platform,
              width: width,
              text: text,
            );
            expect(tester.takeException(), isNull);
          }
          for (final child in <Widget>[
            SharedBillsPage(hub: hub, group: g.id),
            SharedPaymentsPage(hub: hub, group: g.id),
            SharedSplitPage(hub: hub, group: g.id, bill: bill.id),
          ]) {
            await page(
              tester,
              child,
              platform: platform,
              width: width,
              text: text,
            );
            expect(tester.takeException(), isNull);
          }
        }
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }

    testWidgets('a payment offers only what the rules allow you', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      final hub = SharedHub(session);
      addTearDown(hub.dispose);
      final g = hub.source().groups.first;
      final me = g.participant(demoActor);
      final rows = sharedPaymentRows(g, me, civilToday());
      SharedPaymentRow row(PaymentStatus status) =>
          rows.firstWhere((p) => p.status == status);
      Future<void> open(PaymentStatus status) => page(
        tester,
        SharedPaymentPage(hub: hub, group: g.id, payment: row(status).id),
      );
      await open(PaymentStatus.toConfirm);
      expect(find.text('Confirm you received it'), findsOneWidget);
      expect(find.text('Dispute this payment'), findsOneWidget);
      expect(find.text('Cancel this payment'), findsNothing);
      expect(find.byKey(const ValueKey('payment-next')), findsOneWidget);
      await open(PaymentStatus.waiting);
      expect(find.text('Cancel this payment'), findsOneWidget);
      expect(find.text('Confirm you received it'), findsNothing);
      await open(PaymentStatus.confirmed);
      expect(find.text('Undo confirmation'), findsOneWidget);
      await open(PaymentStatus.cancelled);
      expect(find.text('Undo confirmation'), findsNothing);
      expect(find.text('Cancel this payment'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets(
      'a payment from someone unregistered never says the owner confirmed it',
      (tester) async {
        final session = PrototypeSession();
        addTearDown(session.dispose);
        final hub = SharedHub(session);
        addTearDown(hub.dispose);
        final g = hub.source().groups.first;
        final manual = sharedPaymentRows(
          g,
          g.participant(demoActor),
          civilToday(),
        ).firstWhere((p) => p.manual);
        await page(
          tester,
          SharedPaymentPage(hub: hub, group: g.id, payment: manual.id),
        );
        // Its recipient is registered, so the server would never mark it as
        // confirmed for them: it reads as the recipient's own confirmation.
        expect(find.textContaining('owner'), findsNothing);
        expect(find.text('Confirmed for them'), findsNothing);
        await tester.tap(find.byKey(const ValueKey('payment-details')));
        await tester.pump();
        expect(find.byKey(const ValueKey('payment-about')), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets('a shareable list has its period, the totals and every row', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      final hub = SharedHub(session);
      addTearDown(hub.dispose);
      final g = hub.source().groups.first;
      await page(tester, SharedBillsPage(hub: hub, group: g.id));
      expect(find.textContaining('As of '), findsOneWidget);
      // On the 1st nothing has happened this month, so it opens with no total.
      await tester.tap(find.text('All dates'));
      await tester.pump();
      expect(find.text('Total shared'), findsOneWidget);
      for (final r in sharedBillRows(g, g.participant(demoActor))) {
        expect(find.text(r.name), findsOneWidget);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('a bill page lists what the old dialog printed raw', (
      tester,
    ) async {
      final session = PrototypeSession()..togglePrivacy();
      addTearDown(session.dispose);
      final hub = SharedHub(session);
      addTearDown(hub.dispose);
      final g = hub.source().groups.first;
      final me = g.participant(demoActor);
      final refunded = sharedBillRows(g, me).firstWhere((r) => r.refunds > 0);
      await page(
        tester,
        SharedBillPage(hub: hub, group: g.id, bill: refunded.id),
      );
      expect(find.text('Returned the balloons'), findsOneWidget);
      expect(find.textContaining('₱'), findsNothing);
      expect(find.textContaining('10000000-'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('only the creator can change a bill', (tester) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      final hub = SharedHub(session);
      addTearDown(hub.dispose);
      final g = hub.source().groups.first;
      final me = g.participant(demoActor);
      final rows = sharedBillRows(g, me);
      await page(
        tester,
        SharedBillPage(
          hub: hub,
          group: g.id,
          bill: rows.firstWhere((r) => r.name == 'Water bill').id,
        ),
      );
      expect(find.text('Correct'), findsOneWidget);
      expect(find.text('Log a refund'), findsOneWidget);
      await page(
        tester,
        SharedBillPage(
          hub: hub,
          group: g.id,
          bill: rows.firstWhere((r) => r.name == 'Groceries').id,
        ),
      );
      expect(find.text('Correct'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('an equal split with a remainder names who gets it', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      final hub = SharedHub(session);
      addTearDown(hub.dispose);
      final g = hub.source().groups.first;
      final me = g.participant(demoActor);
      final market = sharedBillRows(
        g,
        me,
      ).firstWhere((r) => r.name == 'Weekly market');
      await page(
        tester,
        SharedBillPage(hub: hub, group: g.id, bill: market.id),
      );
      expect(find.textContaining('the extra goes to You'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('sidebar', () {
    testWidgets(
      'a sidebar tab keeps the group and never shows the empty state',
      (tester) async {
        debugDefaultTargetPlatformOverride = windows;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        tester.view.physicalSize = const Size(1440, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final f = (await tester.runAsync(LocalFixture.open))!;
        final settings = GallerySettings();
        final runtime = LocalRuntime(
          LocalProfiles(f.directory, MemoryProfileVault()),
          settings,
        );
        final actor = newLocalId();
        final first = '00000000-0000-4000-8000-00000000000a';
        final second = '00000000-0000-4000-8000-00000000000b';
        final me = newLocalId();
        String document(String id, String name) => jsonEncode({
          'id': id,
          'name': name,
          'owner': me,
          'version': 1,
          'complete': true,
          'archived': false,
          'people': {
            me: {
              'name': 'Owner',
              'user': actor,
              'active': true,
              'kind': 'registered',
            },
          },
          'bills': <String, dynamic>{},
          'settlements': <String, dynamic>{},
          'activity': const <dynamic>[],
        });
        try {
          await tester.runAsync(() async {
            await f.store.stageConnection(
              actor,
              'synthetic@example.test',
              newLocalId(),
            );
            await f.store.db.execute(
              "UPDATE connected_profile SET phase='connected'",
            );
            for (final (id, name) in [
              (first, 'Alpha group'),
              (second, 'Beta group'),
            ]) {
              await f.store.db.execute(
                'INSERT INTO p3_group(id,owner_id,group_id,version,document) VALUES(?,?,?,?,?)',
                ['$id:$actor', actor, id, 1, document(id, name)],
              );
            }
            await runtime.activate(f.store);
          });
          await tester.pumpWidget(
            SalapiyaApp(
              production: true,
              settings: settings,
              localRuntime: runtime,
            ),
          );
          await localSettle(tester);
          await localTap(tester, find.byKey(const ValueKey('nav-shared')));
          final switcher = find.byKey(const ValueKey('shared-switcher'));
          final betaCard = find.text('Beta group');
          await localWait(tester, () => betaCard.evaluate().isNotEmpty);
          // New offers both actions on the real build; they used to be empty.
          await localTap(tester, find.byKey(const ValueKey('shell-new')));
          expect(find.text('Add shared expense'), findsWidgets);
          expect(find.text('Log a payment between members'), findsWidgets);
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await localSettle(tester);
          await localTap(tester, betaCard);
          await localWait(tester, () => switcher.evaluate().isNotEmpty);
          expect(
            find.descendant(of: switcher, matching: find.text('Beta group')),
            findsOneWidget,
          );
          // The sidebar's tab, not the page's: the shell rebuilds the section.
          final sidebarTab = find.byKey(const ValueKey('nav-shared-Payments'));
          await tester.tap(sidebarTab);
          // Every frame after the tap: the empty state used to flash here.
          for (var i = 0; i < 6; i++) {
            await tester.pump(const Duration(milliseconds: 16));
            expect(find.byKey(const ValueKey('shared-empty')), findsNothing);
            expect(find.byKey(const ValueKey('shared-loading')), findsNothing);
          }
          expect(
            find.descendant(of: switcher, matching: find.text('Beta group')),
            findsOneWidget,
            reason: 'The chosen group stays chosen.',
          );
          expect(tester.takeException(), isNull);

          // The breadcrumb names the group and goes back to choosing.
          final crumb = find.descendant(
            of: find.byType(ShellBreadcrumb),
            matching: find.text('Beta group'),
          );
          expect(crumb, findsOneWidget);
          await localTap(
            tester,
            find.descendant(
              of: find.byType(ShellBreadcrumb),
              matching: find.text('Groups'),
            ),
          );
          expect(
            find.byKey(const ValueKey('shared-group-chooser')),
            findsOneWidget,
          );

          // The default is saved with the profile, and another setting
          // saving afterwards doesn't lose it.
          final session = runtime.session!;
          session.sharedDefaultGroup = first;
          settings.change(() {});
          settings.change(() => settings.compact = !settings.compact);
          Map<String, String>? saved;
          final reading = runtime
              .flushPreferences()
              .then((_) => f.store.preferences())
              .then((values) => saved = values);
          for (var i = 0; i < 300 && saved == null; i++) {
            await tester.pump(const Duration(milliseconds: 20));
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 10)),
            );
          }
          await reading;
          expect(saved!['sharedDefaultGroup'], first);
        } finally {
          debugDefaultTargetPlatformOverride = null;
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
          var closed = false;
          final closing = (() async {
            await runtime.close();
            runtime.dispose();
            settings.dispose();
            await f.close();
          })().whenComplete(() => closed = true);
          for (var i = 0; i < 300 && !closed; i++) {
            await tester.pump(const Duration(milliseconds: 20));
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 10)),
            );
          }
          expect(closed, isTrue);
          await closing;
        }
      },
    );
  });

  group('confirmed for you', () {
    testWidgets(
      'the bell, the Payments card and the page notice, until I open it',
      (tester) async {
        debugDefaultTargetPlatformOverride = windows;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        tester.view.physicalSize = const Size(1440, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final f = (await tester.runAsync(LocalFixture.open))!;
        final settings = GallerySettings();
        final runtime = LocalRuntime(
          LocalProfiles(f.directory, MemoryProfileVault()),
          settings,
        );
        final actor = newLocalId();
        const id = '00000000-0000-4000-8000-00000000000c';
        const me = '00000000-0000-4000-8000-0000000000a1';
        const kuya = '00000000-0000-4000-8000-0000000000a2';
        const ben = '00000000-0000-4000-8000-0000000000a3';
        Map<String, dynamic> someone(String name, String user) => {
          'name': name,
          'user': user,
          'active': true,
          'kind': 'registered',
        };
        final document = jsonEncode({
          'id': id,
          'name': 'Household',
          'owner': kuya,
          'version': 3,
          'complete': true,
          'archived': false,
          'people': {
            me: someone('Ana', actor),
            kuya: someone('Kuya', 'kuya-user'),
            ben: someone('Ben', 'ben-user'),
          },
          'bills': <String, dynamic>{},
          'settlements': {
            's1': {
              'id': 's1',
              'sender': ben,
              'recipient': me,
              'amount': '50000',
              'date': '2026-11-04',
              'allocations': <String, dynamic>{},
              'advance': '50000',
              'acknowledge': true,
              'state': 'confirmed',
              'manual': false,
              'events': [
                {
                  'state': 'pending',
                  'actor': 'ben-user',
                  'at': '2026-11-04 01:00:00+00',
                },
                {
                  'id': 'e2',
                  'state': 'confirmed',
                  'actor': 'kuya-user',
                  'reason': 'He told me he got it',
                  'at': '2026-11-05 01:00:00+00',
                  'manual': false,
                  'onBehalf': me,
                  'by': kuya,
                  'as': 'admin',
                },
              ],
            },
          },
          'activity': const <dynamic>[],
        });
        try {
          await tester.runAsync(() async {
            await f.store.stageConnection(
              actor,
              'synthetic@example.test',
              newLocalId(),
            );
            await f.store.db.execute(
              "UPDATE connected_profile SET phase='connected'",
            );
            await f.store.db.execute(
              'INSERT INTO p3_group(id,owner_id,group_id,version,document) VALUES(?,?,?,?,?)',
              ['$id:$actor', actor, id, 3, document],
            );
            await runtime.activate(f.store);
          });
          await tester.pumpWidget(
            SalapiyaApp(
              production: true,
              settings: settings,
              localRuntime: runtime,
            ),
          );
          await localSettle(tester);
          final bell = find.text('Kuya confirmed a payment for you');
          await localWait(tester, () => bell.evaluate().isNotEmpty);
          await localTap(tester, bell);
          // One payment: the bell opens it, with the notice and both answers.
          final notice = find.byKey(const ValueKey('payment-for-you'));
          await localWait(tester, () => notice.evaluate().isNotEmpty);
          expect(
            find.textContaining('Kuya confirmed this for you on'),
            findsOneWidget,
          );
          expect(find.textContaining('“He told me he got it”'), findsOneWidget);
          expect(
            find.byKey(const ValueKey('payment-confirmMyself')),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('payment-notRight')),
            findsOneWidget,
          );
          expect(find.text('Confirmed for you'), findsWidgets);
          // Who confirmed it is in the page's Details.
          await localTap(tester, find.byKey(const ValueKey('payment-details')));
          expect(find.text('Kuya, for you'), findsOneWidget);
          expect(find.text('Confirmed by recipient'), findsNothing);
          // Opened: the bell stops listing it; Payments still does.
          await localSettle(tester);
          expect(runtime.session!.sharedSeenOnBehalf, {'s1'});
          expect(bell, findsNothing);
          await localTap(
            tester,
            find.byKey(const ValueKey('nav-shared-Payments')),
          );
          expect(find.byKey(const ValueKey('for-you-s1')), findsOneWidget);
          expect(find.text('Confirmed for you'), findsWidgets);
          expect(tester.takeException(), isNull);
        } finally {
          debugDefaultTargetPlatformOverride = null;
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
          var closed = false;
          final closing = (() async {
            await runtime.close();
            runtime.dispose();
            settings.dispose();
            await f.close();
          })().whenComplete(() => closed = true);
          for (var i = 0; i < 300 && !closed; i++) {
            await tester.pump(const Duration(milliseconds: 20));
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 10)),
            );
          }
          expect(closed, isTrue);
          await closing;
        }
      },
    );
  });

  group('choosing a group', () {
    Future<(PrototypeSession, SharedHub)> open(
      WidgetTester tester, {
      void Function(SharedHub)? before,
      TargetPlatform platform = windows,
      String tab = 'Home',
    }) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      final hub = SharedHub(session);
      addTearDown(hub.dispose);
      before?.call(hub);
      await section(
        tester,
        session,
        platform: platform,
        width: platform == windows ? 1200 : 360,
        hub: hub,
        tab: tab,
      );
      return (session, hub);
    }

    final chooser = find.byKey(const ValueKey('shared-group-chooser'));
    final tabs = find.byKey(const ValueKey('shared-tabs'));

    testWidgets('several groups ask first, each with where you stand', (
      tester,
    ) async {
      await open(tester);
      expect(chooser, findsOneWidget);
      expect(tabs, findsNothing);
      expect(find.text('Choose a group'), findsOneWidget);
      expect(find.text('Create a group'), findsOneWidget);
      expect(find.text('Join with a code'), findsOneWidget);
      expect(find.text('1 to confirm'), findsOneWidget);
      expect(find.text('Archived or left'), findsOneWidget);
      expect(find.text('You’re owed'), findsOneWidget);
      expect(find.text('You owe'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('choosing one opens it, on the tab that was asked for', (
      tester,
    ) async {
      await open(tester, tab: 'Payments');
      await tester.tap(find.text('Household'));
      await tester.pumpAndSettle();
      expect(chooser, findsNothing);
      expect(tabs, findsOneWidget);
      expect(find.text('Waiting for you'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('a chosen group stays until the user asks to see them all', (
      tester,
    ) async {
      final (_, hub) = await open(
        tester,
        before: (hub) => hub.choose(demoHouseholdId),
      );
      expect(chooser, findsNothing);
      await tester.tap(find.byKey(const ValueKey('shared-switcher')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('See all groups'));
      await tester.pumpAndSettle();
      expect(chooser, findsOneWidget);
      expect(hub.selected, isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('the default opens by itself, and See all groups still asks', (
      tester,
    ) async {
      final (_, hub) = await open(
        tester,
        before: (hub) => hub.setDefault(demoHouseholdId),
      );
      expect(chooser, findsNothing);
      expect(find.text('Where you stand'), findsOneWidget);
      hub.showChooser();
      await tester.pumpAndSettle();
      expect(chooser, findsOneWidget);
      expect(find.text('Default'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('a default that can’t be used falls back to asking', (
      tester,
    ) async {
      for (final id in ['gone', demoSharedGroups(civilToday())[2].id]) {
        await open(tester, before: (hub) => hub.setDefault(id));
        expect(chooser, findsOneWidget, reason: id);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets('the menu sets and clears the default without opening it', (
      tester,
    ) async {
      final (session, hub) = await open(tester);
      await tester.tap(
        find.descendant(
          of: find.byKey(ValueKey('group-menu-$demoHouseholdId')),
          matching: find.byType(IconButton),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Make this my default'));
      await tester.pumpAndSettle();
      expect(session.sharedDefaultGroup, demoHouseholdId);
      expect(hub.selected, isNull);
      hub.showChooser();
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byKey(ValueKey('group-menu-$demoHouseholdId')),
          matching: find.byType(IconButton),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Stop opening this first'));
      await tester.pumpAndSettle();
      expect(session.sharedDefaultGroup, isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    test('an only active group opens by itself, whatever else is listed', () {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      final hub = SharedHub(session);
      addTearDown(hub.dispose);
      final all = hub.source().groups;
      SharedSource only(Iterable<int> keep) => SharedSource(
        today: civilToday(),
        groups: [for (final i in keep) all[i]],
        loaded: true,
        connected: true,
        online: true,
        complete: true,
        hidden: false,
        amount: (v) => '$v',
        writer: const DemoSharedWriter(),
        profileName: 'Amihan',
        actor: demoActor,
      );
      // Household, plus an archived group and one the user left.
      expect(hub.group(only([0, 2, 3]))?.id, all[0].id);
      expect(hub.group(only([0])), isNotNull);
      // Nothing active but one old group: that one still opens.
      expect(hub.group(only([3]))?.id, all[3].id);
      expect(hub.group(only([0, 1])), isNull);
      expect(hub.group(only([2, 3])), isNull);
      expect(hub.group(only(const [])), isNull);
    });

    testWidgets('Android asks too, with Create and Join below the groups', (
      tester,
    ) async {
      await open(tester, platform: android);
      expect(chooser, findsOneWidget);
      expect(find.byKey(const ValueKey('chooser-create')), findsOneWidget);
      expect(find.byKey(const ValueKey('chooser-join')), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('a payment from New asks which group when none is open', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      final hub = SharedHub(session);
      addTearDown(hub.dispose);
      await app(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => SharedFlows(hub).startPayment(context),
              child: const Text('Open'),
            ),
          ),
        ),
        platform: windows,
        width: 1200,
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('Which group?'), findsOneWidget);
      expect(find.text('Reunion 2025'), findsNothing);
      await tester.tap(find.text('Household'));
      await tester.pumpAndSettle();
      expect(find.text('Log a payment between members'), findsWidgets);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('landing', () {
    Widget demoApp(PrototypeSession session) => MaterialApp(
      themeAnimationDuration: Duration.zero,
      theme: SalapiyaTheme.build(Brightness.light, platform: windows),
      home: SalapiyaShell(settings: GallerySettings(), session: session),
    );

    testWidgets('a confirm count lands on the group that has one', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1440, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final session = PrototypeSession();
      addTearDown(session.dispose);
      final hub = SharedHub(session);
      addTearDown(hub.dispose);
      final other = hub.source().groups[1].id;
      hub.choose(other);
      hub.focusWaiting();
      expect(hub.selected, demoHouseholdId);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('a linked record opens its bill, in its group', (tester) async {
      debugDefaultTargetPlatformOverride = windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      tester.view.physicalSize = const Size(1440, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await tester.pumpWidget(demoApp(session));
      await tester.pumpAndSettle();
      final shell = tester.state<State>(find.byType(SalapiyaShell));
      final linked = demoLinkedBill(civilToday());
      await SharedFlows(
        SharedScope.maybeOf(
          tester.element(find.byType(SharedScreen, skipOffstage: false)),
        )!,
      ).openLinked(
        tester.element(find.byType(SharedScreen, skipOffstage: false)),
        {
          'sharedGroup': linked.group,
          'sharedKey': linked.bill,
          'sharedMode': 'bill',
        },
      );
      await tester.pumpAndSettle();
      expect(shell.mounted, isTrue);
      expect(find.text('Who paid and each part'), findsOneWidget);
      expect(find.text('Water bill'), findsWidgets);
      expect(tester.takeException(), isNull);
      debugDefaultTargetPlatformOverride = null;
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  test('a shared purchase’s link row isn’t a draft to finish', () {
    expect(isFormDraft({'operation': 'shared-purchase:abc'}), isFalse);
    expect(isFormDraft({'operation': 'expense:'}), isTrue);
  });

  test('card helpers read plainly', () {
    expect(monthHeading('2026-10-31'), 'October 2026');
    final row = SharedPaymentRow(
      id: 'p',
      sender: 'a',
      recipient: 'b',
      from: 'You',
      to: 'Maria',
      date: '2026-10-30',
      amount: BigInt.one,
      status: PaymentStatus.waiting,
      role: PaymentRole.sender,
      applied: const {},
      ahead: BigInt.zero,
    );
    expect(paymentStatusLabel(row), 'Waiting for Maria');
  });
}
