import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/app.dart';
import 'package:salapiya/app/profile_utilities.dart';
import 'package:salapiya/app/shell.dart';
import 'package:salapiya/app/shell_navigation.dart';
import 'package:salapiya/app/title_bar.dart';
import 'package:salapiya/design_system/craft.dart' show BrandMark;
import 'package:salapiya/design_system/kit/kit.dart';
import 'package:salapiya/gallery/settings.dart';
import 'package:salapiya/app/overview_data.dart'
    show addCivilDays, overviewDueSources;
import 'package:salapiya/life/life_hub.dart' show lifeHubOf, lifeSource;
import 'package:salapiya/local/finance_domain.dart';
import 'package:salapiya/local/local_profiles.dart';
import 'package:salapiya/local/local_runtime.dart';
import 'package:salapiya/local/local_store.dart';
import 'package:salapiya/profile/connection_tab.dart';
import 'package:salapiya/prototype/scenarios.dart';

import 'local_test_support.dart';
import 'p1_widgets_test.dart' show closeWithWidgetClock;

// Android parity with the Windows title bar (§2): the app bar, its status
// row, Go to, the bell and the calculator in the + sheet, from the same
// sources as Windows.

Finder key(String value) => find.byKey(ValueKey(value));

void androidTest(String name, WidgetTesterCallback body) => testWidgets(
  name,
  body,
  variant: TargetPlatformVariant.only(TargetPlatform.android),
);

void windowsTest(String name, WidgetTesterCallback body) => testWidgets(
  name,
  body,
  variant: TargetPlatformVariant.only(TargetPlatform.windows),
);

ShellNavigation shellOf(WidgetTester tester) => ShellNavigation.of(
  tester.element(
    find
        .descendant(
          of: find.byType(SalapiyaShell),
          matching: find.byType(Scaffold),
        )
        .first,
  ),
);

/// The demo app on Android at [size].
Future<PrototypeSession> pumpDemo(
  WidgetTester tester, {
  Size size = const Size(360, 780),
  OverviewScenario scenario = OverviewScenario.local,
  double scale = 1,
  ThemeMode theme = ThemeMode.light,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final settings = GallerySettings()
    ..textScale = scale
    ..themeMode = theme;
  final session = PrototypeSession()..select(scenario);
  addTearDown(session.dispose);
  await tester.pumpWidget(SalapiyaApp(settings: settings, session: session));
  await tester.pumpAndSettle();
  return session;
}

Future<void> tapKey(WidgetTester tester, String value) async {
  await tester.tap(key(value));
  await tester.pumpAndSettle();
}

void main() {
  group('Android app bar and status row', () {
    androidTest('four actions; the pill and its row only with news', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final session = await pumpDemo(tester);
      final row = tester.getCenter(key('shell-profile')).dy;
      // On this device only: nothing to report, so no status row, and the
      // eye sits in the app bar (F6).
      expect(key('shell-sync'), findsNothing);
      for (final action in [
        'shell-goto',
        'shell-notifications',
        'shell-hide-amounts',
      ]) {
        expect(tester.getCenter(key(action)).dy, closeTo(row, 1));
        expect(tester.getSize(key(action)).height, greaterThanOrEqualTo(48));
      }
      expect(tester.getSize(key('shell-profile')), const Size(48, 48));
      // Android opens on Money (R11).
      expect(find.text('Money'), findsWidgets);

      // Something to say: the row comes back with the pill and the eye.
      session.select(OverviewScenario.waiting);
      await tester.pumpAndSettle();
      final status = tester.getCenter(key('shell-hide-amounts')).dy;
      expect(status, greaterThan(row));
      expect(tester.getCenter(key('shell-sync')).dy, closeTo(status, 1));
      // Every target is 48 tall, the pill's too.
      expect(
        tester
            .getSize(
              find.ancestor(
                of: key('shell-sync'),
                matching: find.byType(TouchArea),
              ),
            )
            .height,
        48,
      );

      // Screen readers can press the profile and the pill, and hear the eye
      // as a toggle.
      final profile = tester.getSemantics(key('shell-profile'));
      expect(profile.label, 'Profile and settings');
      expect(profile.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      final pill = tester.getSemantics(key('shell-sync'));
      expect(pill.label, 'Sync status, Demo · Waiting for connection');
      expect(pill.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      expect(
        tester
            .getSemantics(key('shell-hide-amounts'))
            .getSemanticsData()
            .flagsCollection
            .isToggled
            .toBoolOrNull(),
        isFalse,
      );
      semantics.dispose();
    });

    androidTest('Hide amounts works from the header', (tester) async {
      final session = await pumpDemo(tester);
      expect(session.hideAmounts, isFalse);
      await tapKey(tester, 'shell-hide-amounts');
      expect(session.hideAmounts, isTrue);
      expect(find.byTooltip('Show amounts'), findsOneWidget);
      await tapKey(tester, 'shell-hide-amounts');
      expect(session.hideAmounts, isFalse);
      expect(find.byTooltip('Hide amounts'), findsOneWidget);
    });

    androidTest('Groups keeps its name on phones and wider screens', (
      tester,
    ) async {
      await pumpDemo(tester);
      await tapKey(tester, 'nav-shared');
      final heading = find.descendant(
        of: find.byType(SalapiyaShell),
        matching: find.text('Groups'),
      );
      expect(heading, findsWidgets);
      expect(
        find.descendant(
          of: find.byType(SalapiyaShell),
          matching: find.text('Shared'),
        ),
        findsNothing,
      );
      tester.view.physicalSize = const Size(720, 900);
      await tester.pumpAndSettle();
      expect(heading, findsWidgets);
    });

    androidTest('at large text the title drops under the actions', (
      tester,
    ) async {
      await pumpDemo(tester, size: const Size(320, 780), scale: 2);
      final title = find.descendant(
        of: find.byType(SalapiyaShell),
        matching: find.text('Money'),
      );
      final heading = title.first;
      expect(
        tester.getTopLeft(heading).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(key('shell-profile')).dy),
      );
      final paragraph = tester.renderObject<RenderParagraph>(heading);
      expect(paragraph.didExceedMaxLines, isFalse);
      // At normal text it shares the row. (The test font is wider than
      // Geist, so this checks 412; the real-font render covers 320.)
      await tester.pumpWidget(const SizedBox.shrink());
      await pumpDemo(tester, size: const Size(412, 780));
      expect(
        tester.getCenter(title.first).dy,
        closeTo(tester.getCenter(key('shell-profile')).dy, 1),
      );
    });

    androidTest('the demo pill names its state in plain words', (tester) async {
      final session = await pumpDemo(tester);
      // On this device only and Synced have nothing to report: no pill.
      for (final scenario in [
        OverviewScenario.local,
        OverviewScenario.current,
      ]) {
        session.select(scenario);
        await tester.pumpAndSettle();
        expect(key('shell-sync'), findsNothing, reason: '$scenario');
      }
      for (final (scenario, label) in [
        (OverviewScenario.waiting, 'Demo · Waiting for connection'),
        (OverviewScenario.pending, 'Demo · Waiting for connection'),
        (OverviewScenario.incomplete, 'Demo · First download not finished'),
        (OverviewScenario.review, 'Demo · Needs review'),
      ]) {
        session.select(scenario);
        await tester.pumpAndSettle();
        expect(
          find.descendant(of: key('shell-sync'), matching: find.text(label)),
          findsOneWidget,
          reason: '$scenario',
        );
      }
    });

    androidTest('the pill opens Settings in the demo', (tester) async {
      await pumpDemo(tester, scenario: OverviewScenario.waiting);
      await tapKey(tester, 'shell-sync');
      await tester.pump();
      expect(find.byType(ProfileUtilities), findsOneWidget);
      // The app bar and its status row hide while a page is open.
      expect(key('shell-sync'), findsNothing);
      expect(key('shell-hide-amounts'), findsNothing);
    });
  });

  group('Back on Android', () {
    // Picked 24 November: Back goes to the section's start, then Money's,
    // then leaves. Picked 12 December (0.9, §7): every tab of a dock section
    // has the logo and no ←; a tab is a peer, not a page.
    Finder logo() => find.descendant(
      of: find.byType(SalapiyaShell),
      matching: find.byType(BrandMark),
    );

    androidTest('every tab of every section has the logo and no ←', (
      tester,
    ) async {
      await pumpDemo(tester, size: const Size(412, 900));
      final shell = shellOf(tester);
      expect(shell.destination, AppDestination.money);
      for (final (destination, tab) in [
        (AppDestination.money, 'Accounts'),
        (AppDestination.money, 'Cards'),
        (AppDestination.debts, 'Summary'),
        (AppDestination.debts, 'Schedule'),
        (AppDestination.shared, null),
        (AppDestination.life, 'Calendar'),
        (AppDestination.life, 'Tasks'),
        (AppDestination.history, 'Money'),
      ]) {
        await shell.select(destination, tab: tab);
        await tester.pumpAndSettle();
        final where = '${destination.name} › $tab';
        expect(shell.destination, destination, reason: where);
        expect(key('shell-back'), findsNothing, reason: where);
        expect(logo(), findsWidgets, reason: where);
      }
      expect(tester.takeException(), isNull);
    });

    androidTest('the gesture: the section start, then Money’s, never '
        'another section', (tester) async {
      await pumpDemo(tester, size: const Size(412, 900));
      final shell = shellOf(tester);
      await tapKey(tester, 'nav-debts');
      await tapKey(tester, 'nav-life');
      await tester.tap(find.byKey(const ValueKey('Tasks')).first);
      await tester.pumpAndSettle();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect((shell.destination, shell.tab), (AppDestination.life, 'Calendar'));
      // Not back into Debts: straight to Money's start.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        (shell.destination, shell.tab),
        (AppDestination.money, 'Accounts'),
      );
      expect(key('shell-back'), findsNothing);
      expect(key('shell-forward'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    androidTest('History says only "History", whatever the chip', (
      tester,
    ) async {
      await pumpDemo(tester, size: const Size(412, 900));
      await tapKey(tester, 'nav-history');
      await shellOf(tester).select(AppDestination.history, tab: 'Money');
      await tester.pumpAndSettle();
      expect(find.text('History · Money'), findsNothing);
      // A chip is a tab like any other: the logo, no ← (0.9).
      expect(key('shell-back'), findsNothing);
    });
  });

  group('Go to', () {
    androidTest('a full-screen page that filters and opens', (tester) async {
      await pumpDemo(tester);
      await tapKey(tester, 'shell-goto');
      await tester.pump();
      expect(key('goto-field'), findsOneWidget);
      for (final group in ['Sections', 'Tabs', 'New', 'Profile', 'Settings']) {
        expect(key('goto-group-$group'), findsOneWidget, reason: group);
      }
      expect(find.byType(ListEnd), findsOneWidget);

      await tester.enterText(key('goto-field'), 'activ');
      await tester.pumpAndSettle();
      expect(key('goto-group-Sections'), findsNothing);
      expect(key('goto-group-Tabs'), findsOneWidget);
      expect(find.text('Activity'), findsOneWidget);

      await tester.enterText(key('goto-field'), 'zzz');
      await tester.pumpAndSettle();
      expect(find.text('Nothing matches "zzz"'), findsOneWidget);

      // Enter opens the first match.
      await tester.enterText(key('goto-field'), 'activity');
      await tester.testTextInput.receiveAction(TextInputAction.go);
      await tester.pumpAndSettle();
      expect(key('goto-field'), findsNothing);
      final shell = shellOf(tester);
      expect(shell.destination, AppDestination.money);
      expect(shell.tab, 'Activity');

      // A row opens its place.
      await tapKey(tester, 'shell-goto');
      await tester.pump();
      await tester.tap(key('choose-debts'));
      await tester.pumpAndSettle();
      expect(shellOf(tester).destination, AppDestination.debts);
    });

    androidTest('Back closes it and leaves the place as it was', (
      tester,
    ) async {
      await pumpDemo(tester);
      await tapKey(tester, 'shell-goto');
      await tester.pump();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(key('goto-field'), findsNothing);
      expect(shellOf(tester).destination, AppDestination.money);
    });
  });

  group('Profile and Settings (9.5)', () {
    List<String?> pages(WidgetTester tester) => [
      for (final p in shellOf(tester).pages) p.title,
    ];

    androidTest('Settings leads to Profile and back, swapping, never '
        'stacking; Profile is rows with Connection as a page', (tester) async {
      await pumpDemo(tester, size: const Size(412, 900));
      await tapKey(tester, 'shell-profile');
      await tapKey(tester, 'profile-menu-Settings');
      expect(pages(tester), ['Settings']);

      await tapKey(tester, 'settings-profile');
      expect(pages(tester), ['Profile']);
      expect(key('profile-rows'), findsOneWidget);

      await tapKey(tester, 'glance-connection');
      expect(pages(tester), ['Profile', 'Connection']);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(pages(tester), ['Profile']);

      await tester.ensureVisible(key('profile-settings'));
      await tapKey(tester, 'profile-settings');
      expect(pages(tester), ['Settings']);
      expect(key('settings-rows'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    androidTest('the profile sheet still opens Profile on its rows', (
      tester,
    ) async {
      await pumpDemo(tester, size: const Size(412, 900));
      await tapKey(tester, 'shell-profile');
      await tapKey(tester, 'profile-menu-Profile');
      expect(pages(tester), ['Profile']);
      expect(key('profile-rows'), findsOneWidget);
      expect(key('profile-this'), findsOneWidget);
    });
  });

  group('the bell', () {
    androidTest('a sheet whose rows go where each is handled', (tester) async {
      await pumpDemo(tester);
      expect(find.byTooltip('Notifications, 2 need attention'), findsOneWidget);
      await tapKey(tester, 'shell-notifications');
      expect(find.text('NEEDS YOU'), findsOneWidget);
      await tapKey(tester, 'notice-1 payment to confirm');
      expect(find.text('NEEDS YOU'), findsNothing);
      final shell = shellOf(tester);
      expect(shell.destination, AppDestination.shared);
      expect(shell.tab, 'Payments');
    });

    androidTest('Coming up lists what is due soon; See all opens Life', (
      tester,
    ) async {
      await pumpDemo(tester);
      await tapKey(tester, 'shell-notifications');
      // The demo's sample is dated from today, so something is due soon.
      expect(find.text('COMING UP'), findsOneWidget);
      expect(key('coming-0'), findsOneWidget);
      expect(key('coming-6'), findsNothing);
      await tester.ensureVisible(key('notices-see-all'));
      await tapKey(tester, 'notices-see-all');
      expect(shellOf(tester).destination, AppDestination.life);
    });

    androidTest('its settings row opens Settings › Notifications', (
      tester,
    ) async {
      await pumpDemo(tester);
      await tapKey(tester, 'shell-notifications');
      await tester.ensureVisible(key('notices-settings'));
      await tapKey(tester, 'notices-settings');
      // A phone's Settings is rows; Notifications opens over them (F18).
      expect([for (final p in shellOf(tester).pages) p.title], [
        'Settings',
        'Notifications',
      ]);
      expect(key('life-reminders'), findsOneWidget);
    });

    androidTest('Coming up is one list: the Calendar\'s switches hide '
        'nothing, and Needs you counts its overdue', (tester) async {
      final session = await pumpDemo(tester);
      final context = tester.element(find.byType(SalapiyaShell));
      final hub = lifeHubOf(session);
      final source = lifeSource(context, session);
      final money = source.comingUp().where((r) => r.money).toList();
      expect(money, isNotEmpty);
      // Its money rows are Due and overdue's own, from today on and late.
      final dues = {
        for (final r in overviewDueSources(source.snapshot, source.today))
          if (r.date.compareTo(addCivilDays(source.today, 3)) <= 0) r.id,
      };
      expect({for (final r in money) r.id}, dues);
      // Show on Calendar off for Debts, Cards and Recurring: the Calendar
      // drops them, Coming up doesn't.
      await hub.saveView({
        ...hub.view,
        'calendar': {
          ...hub.view['calendar'] as Map,
          'Debts': false,
          'Cards': false,
          'Recurring': false,
        },
      });
      await tester.pumpAndSettle();
      final after = lifeSource(context, session);
      expect(
        after.rowsThrough(addCivilDays(after.today, 3)).where((r) => r.money),
        isEmpty,
      );
      expect({
        for (final r in after.comingUp().where((r) => r.money)) r.id,
      }, dues);
    });

    androidTest('Coming up shows a due\'s amount, hidden with Hide amounts', (
      tester,
    ) async {
      final session = await pumpDemo(tester);
      final context = tester.element(find.byType(SalapiyaShell));
      final rows = lifeSource(context, session).comingUp();
      final at = rows.indexWhere((r) => r.money);
      expect(at, inInclusiveRange(0, 5));
      final shown = session.amount(rows[at].amount!);
      Finder amountIn(int i) => find.descendant(
        of: key('coming-$i'),
        matching: find.byType(MoneyAmount),
      );
      await tapKey(tester, 'shell-notifications');
      expect(
        find.descendant(of: amountIn(at), matching: find.text(shown)),
        findsOneWidget,
      );
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      session.hideAmounts = true;
      session.notifyListeners();
      await tester.pumpAndSettle();
      await tapKey(tester, 'shell-notifications');
      expect(
        find.descendant(of: amountIn(at), matching: find.text(shown)),
        findsNothing,
      );
      expect(
        find.descendant(
          of: amountIn(at),
          matching: find.text(session.amount(rows[at].amount!)),
        ),
        findsOneWidget,
      );
    });

    androidTest('many rows, then Close', (tester) async {
      await pumpDemo(tester, scenario: OverviewScenario.review);
      expect(find.byTooltip('Notifications, 3 need attention'), findsOneWidget);
      await tapKey(tester, 'shell-notifications');
      expect(key('notice-1 payment to confirm'), findsOneWidget);
      expect(key('notice-Nico confirmed a payment for you'), findsOneWidget);
      expect(key('notice-Sync needs review'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.text('NEEDS YOU'), findsNothing);
      expect(shellOf(tester).destination, AppDestination.money);
    });
  });

  group('the + sheet', () {
    androidTest('its last row opens the calculator, with Copy', (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await pumpDemo(tester);
      await tapKey(tester, 'shell-new');
      final rows = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(ListRow),
      );
      expect(tester.widget<ListRow>(rows.last).title, 'Calculator');
      await tapKey(tester, 'new-calculator');
      expect(key('new-calculator'), findsNothing);
      expect(find.byType(BottomSheet), findsOneWidget);
      for (final k in ['1', '0', '0', '÷', '3', '=']) {
        await tester.tap(key('calc-$k'));
        await tester.pump();
      }
      expect(find.text('≈ 33.33'), findsOneWidget);
      await tester.tap(key('calc-Copy'));
      await tester.pump();
      expect(copied, '33.33');
      expect(key('calculator-use'), findsNothing);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(key('calculator-display'), findsNothing);
    });

    androidTest('an unfinished download offers only what works', (
      tester,
    ) async {
      final session = await pumpDemo(tester);
      Future<List<String>> offered(String destination) async {
        await tapKey(tester, destination);
        await tapKey(tester, 'shell-new');
        final titles = [
          for (final row in tester.widgetList<ListRow>(
            find.descendant(
              of: find.byType(BottomSheet),
              matching: find.byType(ListRow),
            ),
          ))
            row.title,
        ];
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        return titles;
      }

      const refused = [
        'Log expense',
        'Log income',
        'Add shared expense',
        'Log a payment between members',
      ];
      expect(await offered('nav-shared'), containsAll(refused));
      session.select(OverviewScenario.incomplete);
      await tester.pumpAndSettle();
      final groups = await offered('nav-shared');
      for (final label in refused) {
        expect(groups, isNot(contains(label)));
      }
      expect(groups, contains('Calculator'));
      expect(await offered('nav-debts'), contains('Log a debt payment'));
      final life = await offered('nav-life');
      expect(life, containsAll(['Add task', 'Calculator']));
      expect(life, isNot(contains('Log expense')));

      // Go to doesn't offer them either.
      await tapKey(tester, 'shell-goto');
      await tester.pump();
      expect(key('goto-group-New'), findsOneWidget);
      expect(find.text('Log expense'), findsNothing);
      expect(find.text('Log a payment between members'), findsNothing);
      // Once, though Money and Debts both offer it.
      expect(find.text('Log a debt payment'), findsOneWidget);
    });

    List<String> sheetRows(WidgetTester tester) => [
      for (final row in tester.widgetList<ListRow>(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(ListRow),
        ),
      ))
        row.title,
    ];

    androidTest('Money’s New: Log first, then the rest under More', (
      tester,
    ) async {
      final session = await pumpDemo(tester);
      await tapKey(tester, 'nav-money');
      await tapKey(tester, 'shell-new');
      expect(sheetRows(tester), [
        'Log expense',
        'Log income',
        'Log a transfer',
        'Add account',
        'More',
        'Calculator',
      ]);
      // Each short-list row sits under its own group's heading.
      expect(find.text('LOG'), findsOneWidget);
      expect(find.text('CARDS AND ACCOUNTS'), findsOneWidget);
      expect(find.text('UTILITIES'), findsOneWidget);
      // More shows the whole list in place, nothing twice (24 November).
      await tapKey(tester, 'new-more');
      expect(sheetRows(tester), [
        'Log expense',
        'Log income',
        'Log a transfer',
        'Log a card payment',
        'Log a debt payment',
        // Quick split (14) while groups are on.
        'Split a bill',
        'Add a budget',
        'Add a goal',
        'Add a recurring item',
        'Add a card',
        // Credit & Installments (16.7).
        'Add a pay-later account',
        'Add account',
        'Import a file',
        'Attach a file',
        'Fewer',
        'Calculator',
      ]);
      // Each heading sits between its group and the one before.
      for (final (heading, after, first) in [
        ('Plan', 'Log a debt payment', 'Add a budget'),
        ('Cards and accounts', 'Add a recurring item', 'Add a card'),
        ('Import and files', 'Add account', 'Import a file'),
        ('Utilities', 'more', 'calculator'),
      ]) {
        final top = tester.getTopLeft(key('new-heading-$heading')).dy;
        expect(top, lessThan(tester.getTopLeft(key('new-$first')).dy));
        expect(top, greaterThan(tester.getTopLeft(key('new-$after')).dy));
        expect(find.text(heading.toUpperCase()), findsOneWidget);
      }
      // A row opens its form: the demo's page for it.
      await tester.ensureVisible(key('new-Add a budget'));
      await tester.pumpAndSettle();
      await tapKey(tester, 'new-Add a budget');
      expect(shellOf(tester).pages.last.title, 'Add a budget');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // History's New is one group, so no heading but Utilities.
      await tapKey(tester, 'nav-history');
      await tapKey(tester, 'shell-new');
      expect(find.byKey(const ValueKey('new-heading-Log')), findsNothing);
      expect(sheetRows(tester).first, 'Log expense');
      expect(sheetRows(tester).last, 'Calculator');
      expect(sheetRows(tester), isNot(contains('Add a budget')));
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      // Debts: Log expense and Log income first, under Log, then its own.
      await tapKey(tester, 'nav-debts');
      await tapKey(tester, 'shell-new');
      expect(sheetRows(tester), [
        'Log expense',
        'Log income',
        'Log a debt payment',
        'Add a debt',
        'Log a new loan',
        'Calculator',
      ]);
      expect(find.text('DEBTS'), findsOneWidget);
      // 0.9, §7: the title, the headings and the rows' icons share one left
      // edge, and the same line sits between every group.
      final left = tester
          .getTopLeft(
            find.descendant(
              of: find.byType(BottomSheet),
              matching: find.text('New'),
            ),
          )
          .dx;
      expect(tester.getTopLeft(find.text('LOG')).dx, left);
      expect(tester.getTopLeft(find.text('DEBTS')).dx, left);
      expect(tester.getTopLeft(find.text('UTILITIES')).dx, left);
      expect(
        tester
            .getTopLeft(
              find
                  .descendant(
                    of: key('new-Log expense'),
                    matching: find.byType(Icon),
                  )
                  .first,
            )
            .dx,
        left,
      );
      final lines = tester.widgetList<Divider>(key('new-group-line')).toList();
      expect(lines, hasLength(2));
      expect(lines.map((d) => (d.height, d.thickness)).toSet(), hasLength(1));
      expect(find.byType(SectionRule), findsNothing);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      // Before the first download: no account, import or file rows, and
      // their heading goes with them. Plans and cards stay, as on Money.
      session.select(OverviewScenario.incomplete);
      await tester.pumpAndSettle();
      await tapKey(tester, 'nav-money');
      await tapKey(tester, 'shell-new');
      final now = sheetRows(tester);
      for (final label in [
        'Log expense',
        'Add account',
        'Import a file',
        'Attach a file',
      ]) {
        expect(now, isNot(contains(label)));
      }
      expect(
        now,
        containsAll(['Log a card payment', 'Add a budget', 'Add a card']),
      );
      expect(key('new-heading-Import and files'), findsNothing);
      expect(key('new-heading-Log'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('real build', () {
    Future<void> shell(
      WidgetTester tester,
      Future<void> Function(LocalRuntime) body,
    ) async {
      final directory = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('salapiya-parity-'),
      ))!;
      final settings = GallerySettings();
      final runtime = LocalRuntime(
        LocalProfiles(directory, MemoryProfileVault()),
        settings,
      );
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        await tester.runAsync(() async {
          await runtime.create('Rendel', ThemeMode.system);
          await runtime.session!.localFinance.store.stageConnection(
            '11111111-1111-4111-8111-111111111111',
            'synthetic@example.test',
            newLocalId(),
          );
          await runtime.session!.localFinance.store.db.execute(
            "UPDATE connected_profile SET phase='connected'",
          );
          await runtime.connected.attach();
        });
        await tester.pumpWidget(
          SalapiyaApp(
            production: true,
            settings: settings,
            localRuntime: runtime,
          ),
        );
        await tester.pumpAndSettle();
        await body(runtime);
      } finally {
        debugDefaultTargetPlatformOverride = null;
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await closeWithWidgetClock(tester, runtime.close);
        runtime.dispose();
        settings.dispose();
      }
    }

    Finder pill(String label) =>
        find.descendant(of: key('shell-sync'), matching: find.text(label));

    testWidgets('the pill opens Connection; an empty bell says so', (
      tester,
    ) async {
      await shell(tester, (runtime) async {
        expect(find.byTooltip('Notifications'), findsOneWidget);
        await tapKey(tester, 'shell-notifications');
        expect(key('notices-empty'), findsOneWidget);
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();
        expect(pill(runtime.connected.label), findsOneWidget);
        await tapKey(tester, 'shell-sync');
        await tester.pump();
        expect(find.byType(ConnectionTab), findsOneWidget);
      });
    });

    testWidgets('signed out: the pill says so and the bell has a row', (
      tester,
    ) async {
      await shell(tester, (runtime) async {
        runtime.connected
          ..sessionExpired = true
          ..changed();
        await tester.pumpAndSettle();
        expect(pill('Signed out'), findsOneWidget);
        expect(
          find.descendant(
            of: key('shell-sync'),
            matching: find.byIcon(Icons.no_accounts_outlined),
          ),
          findsOneWidget,
        );
        await tapKey(tester, 'shell-notifications');
        await tapKey(tester, 'notice-Sync needs you to sign in');
        await tester.pump();
        expect(find.byType(ConnectionTab), findsOneWidget);
      });
    });

    testWidgets('an unfinished first download warns and offers what works', (
      tester,
    ) async {
      await shell(tester, (runtime) async {
        runtime.connected
          ..binding = {...runtime.connected.binding!, 'phase': 'downloading'}
          ..changed();
        await tester.pumpAndSettle();
        expect(pill('First download not finished'), findsOneWidget);
        expect(
          find.descendant(
            of: key('shell-sync'),
            matching: find.byIcon(Icons.cloud_download_outlined),
          ),
          findsOneWidget,
        );
        await tapKey(tester, 'shell-new');
        expect(find.text('Log expense'), findsNothing);
        expect(find.text('Log a debt payment'), findsOneWidget);
        expect(find.text('Calculator'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
      });
    });
  });

  group('sweep', () {
    for (final width in [320.0, 360.0, 412.0]) {
      for (final scale in [1.0, 2.0]) {
        for (final theme in [ThemeMode.light, ThemeMode.dark]) {
          androidTest('Android $width, ${scale}x, ${theme.name}', (
            tester,
          ) async {
            await pumpDemo(
              tester,
              size: Size(width, 780),
              scale: scale,
              theme: theme,
              // The longest pill label at large text.
              scenario: scale == 2
                  ? OverviewScenario.incomplete
                  : OverviewScenario.review,
            );
            expect(tester.takeException(), isNull);
            for (final action in [
              'shell-goto',
              'shell-notifications',
              'shell-profile',
              'shell-sync',
              'shell-hide-amounts',
            ]) {
              final rect = tester.getRect(key(action));
              expect(rect.left, greaterThanOrEqualTo(0), reason: action);
              expect(rect.right, lessThanOrEqualTo(width), reason: action);
            }
            for (final destination in ['nav-shared', 'nav-history']) {
              await tapKey(tester, destination);
              expect(tester.takeException(), isNull);
            }
            await tapKey(tester, 'shell-goto');
            await tester.pump();
            expect(tester.takeException(), isNull);
            await tester.pageBack();
            await tester.pumpAndSettle();
            await tapKey(tester, 'shell-notifications');
            expect(tester.takeException(), isNull);
            await tester.tap(find.text('Close'));
            await tester.pumpAndSettle();
            await tapKey(tester, 'shell-new');
            // At large text the + sheet scrolls to its last row.
            await tester.ensureVisible(key('new-calculator'));
            await tester.pumpAndSettle();
            await tapKey(tester, 'new-calculator');
            expect(key('calculator-display'), findsOneWidget);
            expect(tester.takeException(), isNull);
            await tester.tap(find.text('Close'));
            await tester.pumpAndSettle();
          });
        }
      }
    }

    for (final frame in [true, false]) {
      for (final scale in [1.0, 2.0]) {
        windowsTest(
          'Windows below 600, ${frame ? 'with' : 'without'} the title bar, '
          '${scale}x: nothing doubled or lost',
          (tester) async {
            tester.view.devicePixelRatio = 1;
            tester.view.physicalSize = const Size(560, 800);
            addTearDown(tester.view.resetPhysicalSize);
            final messenger = tester.binding.defaultBinaryMessenger;
            messenger.setMockMethodCallHandler(
              WindowFrame.channel,
              (_) async => null,
            );
            addTearDown(() {
              messenger.setMockMethodCallHandler(WindowFrame.channel, null);
              WindowFrame.reset();
            });
            WindowFrame.enabled = frame;
            final settings = GallerySettings()..textScale = scale;
            await tester.pumpWidget(SalapiyaApp(settings: settings));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            // One bell, one eye and one sync status, wherever they are.
            expect(key('titlebar-notifications'), findsOneWidget);
            expect(key('shell-hide-amounts'), findsOneWidget);
            expect(key('titlebar-sync'), findsOneWidget);
            expect(key('shell-notifications'), findsNothing);
            expect(key('shell-sync'), findsNothing);
            // The menu button stays the way to Go to; Android's search
            // button isn't added.
            expect(key('shell-destinations'), findsOneWidget);
            expect(key('shell-goto'), findsNothing);
            expect(key('shell-new'), findsOneWidget);
            expect(key('shell-profile'), findsOneWidget);
            final inBar = find.descendant(
              of: find.byType(TitleBar),
              matching: key('titlebar-notifications'),
            );
            expect(inBar, frame ? findsOneWidget : findsNothing);
          },
        );
      }
    }
  });
}
