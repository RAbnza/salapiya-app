import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/design_system/kit/kit.dart';
import 'package:salapiya/design_system/theme.dart';
import 'package:salapiya/features/finance/presentation/money_screen.dart';
import 'package:salapiya/features/life/application/life_controller.dart'
    show LifeKind;
import 'package:salapiya/features/life/presentation/life_screen.dart'
    show lifeShownTabs;
import 'package:salapiya/life/life_controller.dart';
import 'package:salapiya/life/life_hub.dart';
import 'package:salapiya/local/local_finance_controller.dart';
import 'package:salapiya/profile/what_to_show.dart';
import 'package:salapiya/prototype/scenarios.dart';

import 'local_test_support.dart';
import 'p1_widgets_test.dart' show closeWithWidgetClock;

const windows = TargetPlatform.windows, android = TargetPlatform.android;

/// A card, so Money › Cards holds something.
Future<String> card(LocalFixture f) => f.post('creditCard', {
  'name': 'Synthetic card',
  'issuer': 'Synthetic issuer',
  'amount': '0.00',
  'limit': '10000.00',
});

/// A profile over [f]'s records, as the app opens one.
Future<PrototypeSession> profile(LocalFixture f) async {
  final c = LocalFinancialController(f.store, await f.store.snapshot());
  await c.reload();
  return PrototypeSession(financial: c, production: true);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Money’s tabs', () {
    test('a profile that never chose shows every tab', () {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      expect(session.show, isNull);
      expect(moneyShownTabs(session), moneyTabs);
      expect(debtsShown(session), isTrue);
      expect(groupsShown(session), isTrue);
    });

    test('a choice keeps Accounts and Activity, in tab order', () {
      final session = PrototypeSession()..show = {};
      addTearDown(session.dispose);
      expect(moneyShownTabs(session), ['Accounts', 'Activity']);
      // Chosen out of order; shown in Money's own.
      session.show = {'Reports', 'Cards'};
      expect(moneyShownTabs(session), [
        'Accounts',
        'Activity',
        'Cards',
        'Reports',
      ]);
      session.show = {'Planning'};
      expect(moneyShownTabs(session), ['Accounts', 'Activity', 'Planning']);
    });

    test('the two topics follow their ticks', () {
      final session = PrototypeSession()..show = {};
      addTearDown(session.dispose);
      expect(debtsShown(session), isFalse);
      expect(groupsShown(session), isFalse);
      session.show = {'debts', 'groups'};
      expect(debtsShown(session), isTrue);
      expect(groupsShown(session), isTrue);
    });

    test('the demo’s sample doesn’t count as in use', () {
      final session = PrototypeSession()..show = {};
      addTearDown(session.dispose);
      expect(moneyTabsInUse(session), isEmpty);
      expect(debtsInUse(session), isFalse);
    });
  });

  group('a tab that holds something', () {
    late LocalFixture f;
    setUp(() async => f = await LocalFixture.open());
    tearDown(() => f.close());

    test('shows whatever was chosen', () async {
      await card(f);
      final session = await profile(f);
      addTearDown(session.dispose);
      session.show = {};
      expect(moneyTabsInUse(session), {'Cards'});
      expect(moneyShownTabs(session), ['Accounts', 'Activity', 'Cards']);
      // With nothing in them the others stay off.
      expect(moneyShownTabs(session), isNot(contains('Planning')));
    });

    test('an unfinished download shows only the chosen tabs', () async {
      await card(f);
      final session = await profile(f);
      addTearDown(session.dispose);
      session
        ..show = {'Planning'}
        ..scenario = OverviewScenario.incomplete;
      expect(session.complete, isFalse);
      // Nothing can be counted yet, so the card doesn't bring Cards in.
      expect(moneyTabsInUse(session), isEmpty);
      expect(moneyShownTabs(session), ['Accounts', 'Activity', 'Planning']);
      // It joins when the download finishes.
      session.scenario = OverviewScenario.local;
      expect(moneyShownTabs(session), [
        'Accounts',
        'Activity',
        'Cards',
        'Planning',
      ]);
    });

    test('Life: a hidden tab with a record comes back, an empty one '
        'stays hidden', () async {
      final life = DurableLifeController(f.store);
      await life.initialize();
      final session = PrototypeSession(lifeController: life, production: true);
      addTearDown(session.dispose);
      final hub = lifeHubOf(session);
      await hub.saveView({
        ...hub.view,
        'tabs': {
          'Calendar': true,
          'Tasks': false,
          'Learning': false,
          'Books': false,
          'Career': false,
        },
      });
      expect(hub.tabsInUse, isEmpty);
      expect(lifeShownTabs(hub), ['Calendar']);
      await life.saveEntry(LifeKind.task, {
        'title': 'A task from before',
        'due': '',
        'status': 'Not started',
      });
      expect(hub.tabsInUse, {'Tasks'});
      expect(lifeShownTabs(hub), ['Calendar', 'Tasks']);
    });
  });

  Future<void> pump(
    WidgetTester tester,
    PrototypeSession session, {
    TargetPlatform platform = windows,
    double width = 1440,
    double text = 1,
    Brightness brightness = Brightness.light,
  }) async {
    tester.view.physicalSize = Size(width, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        themeAnimationDuration: Duration.zero,
        theme: SalapiyaTheme.build(brightness, platform: platform),
        home: MediaQuery(
          data: MediaQueryData(
            size: Size(width, 3200),
            textScaler: TextScaler.linear(text),
          ),
          child: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(Space.lg),
              child: WhatToShowCard(key: UniqueKey(), session: session),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  SwitchRow row(WidgetTester tester, String key) => tester.widget<SwitchRow>(
    find.ancestor(
      of: find.byKey(ValueKey(key)),
      matching: find.byType(SwitchRow),
    ),
  );

  Future<void> flip(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
  }

  group('Settings › General › What to show', () {
    testWidgets('a switch per tab; Accounts and Activity are always on', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await pump(tester, session);
      expect(find.text('What to show'), findsOneWidget);
      // Accounts and Activity, and the Groups and History sections (16.6).
      expect(find.text('Always on'), findsNWidgets(4));
      for (final tab in ['Accounts', 'Activity']) {
        expect(row(tester, 'show-$tab').value, isTrue);
        expect(row(tester, 'show-$tab').onChanged, isNull);
      }
      // Never chose: everything is on, and free to turn off.
      for (final key in [
        for (final tab in moneyOptionalTabs) 'show-$tab',
        'show-debts',
        'show-groups',
      ]) {
        expect(row(tester, key).value, isTrue, reason: key);
        expect(row(tester, key).onChanged, isNotNull, reason: key);
      }
      // Money sits beside Life on a wide window.
      expect(
        tester.getTopLeft(find.text('MONEY')).dy,
        tester.getTopLeft(find.text('LIFE')).dy,
      );
    });

    testWidgets('turning one off starts from everything and keeps the rest', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await pump(tester, session);
      await flip(tester, 'show-Reports');
      expect(session.show, {...showEverything}..remove('Reports'));
      expect(row(tester, 'show-Reports').value, isFalse);
      expect(moneyShownTabs(session), isNot(contains('Reports')));
      expect(moneyShownTabs(session), contains('Cards'));

      await flip(tester, 'show-debts');
      expect(debtsShown(session), isFalse);
      expect(row(tester, 'show-debts').value, isFalse);

      await flip(tester, 'show-Reports');
      expect(moneyShownTabs(session), contains('Reports'));
    });

    testWidgets('Life’s last tab reads “One always stays” and is locked', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await pump(tester, session);
      expect(find.text('One always stays'), findsNothing);
      for (final tab in ['Tasks', 'Learning', 'Books', 'Career']) {
        await flip(tester, 'life-setting-$tab');
      }
      expect(lifeShownTabs(lifeHubOf(session)), ['Calendar']);
      expect(find.text('One always stays'), findsOneWidget);
      expect(row(tester, 'life-setting-Calendar').value, isTrue);
      expect(row(tester, 'life-setting-Calendar').onChanged, isNull);
      // Another one on, and Calendar is free again.
      await flip(tester, 'life-setting-Books');
      expect(find.text('One always stays'), findsNothing);
      expect(row(tester, 'life-setting-Calendar').onChanged, isNotNull);
    });

    testWidgets('a tab with a record reads “In use”, on and locked', (
      tester,
    ) async {
      final f = (await tester.runAsync(LocalFixture.open))!;
      late PrototypeSession session;
      await tester.runAsync(() async {
        await card(f);
        session = await profile(f);
      });
      try {
        session.show = {};
        await pump(tester, session);
        // Cards, and Money as a section (16.6): it holds a record.
        expect(find.text('In use'), findsNWidgets(2));
        expect(row(tester, 'show-section-Money').note, 'In use');
        expect(row(tester, 'show-Cards').note, 'In use');
        expect(row(tester, 'show-Cards').value, isTrue);
        expect(row(tester, 'show-Cards').onChanged, isNull);
        // Nothing in Planning, and it wasn't chosen: off, and free.
        expect(row(tester, 'show-Planning').value, isFalse);
        expect(row(tester, 'show-Planning').onChanged, isNotNull);
        await flip(tester, 'show-Planning');
        expect(session.show, {'Planning'});
        expect(moneyShownTabs(session), [
          'Accounts',
          'Activity',
          'Cards',
          'Planning',
        ]);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        session.dispose();
        await closeWithWidgetClock(tester, f.close);
      }
    });

    // Sections (16.6, R19; picked by default while I was away).
    testWidgets('Money, Debts and Life can be off; Groups and History '
        'always show', (tester) async {
      final session = PrototypeSession()
        ..show = {'groups', ...groupsOnlyKeys};
      addTearDown(session.dispose);
      await pump(tester, session);
      expect(find.text('SECTIONS'), findsOneWidget);
      for (final label in ['Money', 'Debts', 'Life']) {
        expect(row(tester, 'show-section-$label').value, isFalse);
        expect(row(tester, 'show-section-$label').onChanged, isNotNull);
      }
      for (final label in ['Groups', 'History']) {
        expect(row(tester, 'show-section-$label').value, isTrue);
        expect(row(tester, 'show-section-$label').onChanged, isNull);
      }
      expect(sectionsOff(session), {
        AppDestination.money,
        AppDestination.debts,
        AppDestination.life,
      });
      await flip(tester, 'show-section-Money');
      expect(session.show, {'groups', hideDebts, hideLife});
      expect(sectionsOff(session), {AppDestination.debts, AppDestination.life});
      expect(row(tester, 'show-section-Money').value, isTrue);
      // A profile that never chose keeps every section.
      final before = PrototypeSession();
      addTearDown(before.dispose);
      expect(sectionsOff(before), isEmpty);
    });

    testWidgets('a phone at 200% text stacks Money over Life, both themes', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      for (final brightness in Brightness.values) {
        await pump(
          tester,
          session,
          platform: android,
          width: 360,
          text: 2,
          brightness: brightness,
        );
        expect(tester.takeException(), isNull);
        final money = tester.getTopLeft(find.text('MONEY'));
        final life = tester.getTopLeft(find.text('LIFE'));
        expect(money.dx, life.dx);
        expect(money.dy, lessThan(life.dy));
        // Every switch is still there to reach: 7 Money tabs, 2 topics,
        // 7 Life tabs and, since 16.6, 5 sections.
        expect(find.byType(SwitchRow), findsNWidgets(21));
      }
      // A note keeps its row whole at 200%.
      expect(find.text('Always on'), findsNWidgets(4));
    });
  });
}
