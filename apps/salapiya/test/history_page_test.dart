import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/app.dart';
import 'package:salapiya/app/history_data.dart';
import 'package:salapiya/app/history_page.dart';
import 'package:salapiya/app/shell.dart';
import 'package:salapiya/app/shell_navigation.dart';
import 'package:salapiya/app/shell_tools.dart';
import 'package:salapiya/design_system/kit/kit.dart';
import 'package:salapiya/design_system/theme.dart';
import 'package:salapiya/life/life_domain.dart' show LifeType;
import 'package:salapiya/gallery/settings.dart';
import 'package:salapiya/prototype/scenarios.dart';
import 'package:salapiya/shared/shared_hub.dart';

// History as a section, its doors, search, and Android's dock without the
// Overview (§2 History, App shell; rule R11), on the demo build.

Finder key(String value) => find.byKey(ValueKey(value));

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

Future<PrototypeSession> pumpDemo(
  WidgetTester tester, {
  required Size size,
  double scale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final settings = GallerySettings()..textScale = scale;
  final session = PrototypeSession();
  addTearDown(session.dispose);
  await tester.pumpWidget(SalapiyaApp(settings: settings, session: session));
  await tester.pumpAndSettle();
  return session;
}

Future<void> tapKey(WidgetTester tester, String value) async {
  await tester.ensureVisible(key(value));
  await tester.pumpAndSettle();
  await tester.tap(key(value));
  await tester.pumpAndSettle();
}

void windowsTest(String name, WidgetTesterCallback body) => testWidgets(
  name,
  body,
  variant: TargetPlatformVariant.only(TargetPlatform.windows),
);

void androidTest(String name, WidgetTesterCallback body) => testWidgets(
  name,
  body,
  variant: TargetPlatformVariant.only(TargetPlatform.android),
);

const wide = Size(1440, 900), phone = Size(412, 915);

void main() {
  group('Windows', () {
    windowsTest('History is a sidebar row and lists what I did by day', (
      tester,
    ) async {
      await pumpDemo(tester, size: wide);
      expect(shellOf(tester).destination, AppDestination.overview);
      await tapKey(tester, 'nav-history');
      expect(shellOf(tester).destination, AppDestination.history);
      expect(key('history-card'), findsOneWidget);
      expect(find.text('By day'), findsOneWidget);
      // A header per day, and the parts' labels on the rows.
      expect(find.textContaining('Today'), findsWidgets);
      expect(find.text('Money'), findsWidgets);
      expect(shellOf(tester).breadcrumb.map((c) => c.label), ['History']);
    });

    windowsTest('a chip names itself in the heading and the breadcrumb', (
      tester,
    ) async {
      await pumpDemo(tester, size: wide);
      await tapKey(tester, 'nav-history');
      await tester.tap(
        find.descendant(of: key('history-parts'), matching: find.text('Debts')),
      );
      await tester.pumpAndSettle();
      expect(find.text('History · Debts'), findsOneWidget);
      expect(shellOf(tester).tab, 'Debts');
      expect(shellOf(tester).breadcrumb.map((c) => c.label), [
        'History',
        'Debts',
      ]);
      // Back goes to All.
      await shellOf(tester).goBack();
      await tester.pumpAndSettle();
      expect(shellOf(tester).tab, 'All');
    });

    windowsTest('By part shows a block per part, and See all picks it', (
      tester,
    ) async {
      await pumpDemo(tester, size: wide);
      await tapKey(tester, 'nav-history');
      await tapKey(tester, 'history-layout');
      await tapKey(tester, 'history-layout-By part');
      for (final part in ['Money', 'Debts', 'Groups', 'Life']) {
        expect(key('history-part-$part'), findsOneWidget);
      }
      await tapKey(tester, 'history-see-Life');
      expect(shellOf(tester).tab, 'Life');
      expect(key('history-card'), findsOneWidget);
    });

    windowsTest('search finds rows by words, never by amount', (tester) async {
      await pumpDemo(tester, size: wide);
      await tapKey(tester, 'nav-history');
      await tester.enterText(key('history-search'), 'life');
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Found'), findsOneWidget);
      expect(find.textContaining('match'), findsWidgets);
      await tester.enterText(key('history-search'), 'zzzz nothing');
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Nothing matches "zzzz nothing"'), findsOneWidget);
    });

    windowsTest('Debts’ menu opens History on Debts; its tab is gone', (
      tester,
    ) async {
      await pumpDemo(tester, size: wide);
      await tapKey(tester, 'nav-debts');
      expect(
        find.descendant(of: key('debts-tabs'), matching: find.text('History')),
        findsNothing,
      );
      await tapKey(tester, 'debts-menu');
      await tapKey(tester, 'debts-history');
      expect(shellOf(tester).destination, AppDestination.history);
      expect(shellOf(tester).tab, 'Debts');
    });

    windowsTest('Card history opens History on Money with a Credit pill', (
      tester,
    ) async {
      await pumpDemo(tester, size: wide);
      await shellOf(tester).select(AppDestination.money, tab: 'Cards');
      await tester.pumpAndSettle();
      await tapKey(tester, 'cards-menu');
      await tapKey(tester, 'cards-history');
      expect(shellOf(tester).tab, 'Money');
      expect(find.text('History · Money · Credit'), findsOneWidget);
      await tapKey(tester, 'history-scope');
      expect(find.text('History · Money'), findsOneWidget);
    });

    windowsTest('Go to lists places, then records, then See all', (
      tester,
    ) async {
      await pumpDemo(tester, size: wide);
      await tester.tap(find.byType(GoToField));
      await tester.pumpAndSettle();
      await tester.enterText(key('goto-field'), 'life');
      await tester.pumpAndSettle();
      expect(find.text('IN HISTORY'), findsOneWidget);
      // Places come first on Windows.
      final place = tester.getTopLeft(key('choose-life')).dy;
      final record = tester.getTopLeft(key('goto-records-all')).dy;
      expect(place, lessThan(record));
      await tester.tap(key('goto-records-all'));
      await tester.pumpAndSettle();
      expect(shellOf(tester).destination, AppDestination.history);
      expect(
        tester.widget<TextField>(key('history-search')).controller!.text,
        'life',
      );
    });

    windowsTest('the Overview’s Recent reads every part', (tester) async {
      await pumpDemo(tester, size: wide);
      expect(key('overview-recent'), findsOneWidget);
      await tapKey(tester, 'overview-recent-history');
      expect(shellOf(tester).destination, AppDestination.history);
    });
  });

  group('Android', () {
    androidTest('opens on Money; the dock has History and New, no Overview', (
      tester,
    ) async {
      await pumpDemo(tester, size: phone);
      expect(shellOf(tester).destination, AppDestination.money);
      expect(key('nav-overview'), findsNothing);
      for (final k in [
        'nav-money',
        'nav-debts',
        'nav-shared',
        'nav-life',
        'nav-history',
        'shell-new',
      ]) {
        expect(key(k), findsOneWidget);
      }
      // Every label fits on a 412-wide phone.
      for (final label in ['Money', 'Debts', 'Groups', 'Life', 'History']) {
        expect(
          find.descendant(
            of: key('floating-dock-surface'),
            matching: find.text(label),
          ),
          findsOneWidget,
        );
      }
      expect(
        find.descendant(of: key('shell-new'), matching: find.text('New')),
        findsOneWidget,
      );
    });

    androidTest('Back from Life lands on Money', (tester) async {
      await pumpDemo(tester, size: phone);
      await tapKey(tester, 'nav-life');
      expect(shellOf(tester).destination, AppDestination.life);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(shellOf(tester).destination, AppDestination.money);
      // A link to the Overview lands on Money too.
      await shellOf(tester).select(AppDestination.overview);
      await tester.pumpAndSettle();
      expect(shellOf(tester).destination, AppDestination.money);
    });

    androidTest('Money carries You owe and Needs you; the bell matches', (
      tester,
    ) async {
      await pumpDemo(tester, size: phone);
      expect(key('money-you-owe'), findsOneWidget);
      expect(
        tester.widget<CardLink>(key('money-you-owe')).label,
        startsWith('You owe ₱'),
      );
      expect(key('money-needs-you'), findsOneWidget);
      expect(
        find.descendant(
          of: key('money-needs-you'),
          matching: find.textContaining('1 to confirm'),
        ),
        findsOneWidget,
      );
      // One chevron: the row's own (two once, 26 November).
      expect(
        find.descendant(
          of: key('money-needs-you'),
          matching: find.byIcon(Icons.chevron_right),
        ),
        findsOneWidget,
      );
      await tapKey(tester, 'money-needs-you');
      expect(find.text('Notifications'), findsWidgets);
      expect(find.text('1 payment to confirm'), findsOneWidget);
    });

    androidTest('You owe opens Debts', (tester) async {
      await pumpDemo(tester, size: phone);
      // It closes the accent card at the top, in view as Money opens.
      await tester.tap(key('money-you-owe'));
      await tester.pumpAndSettle();
      expect(shellOf(tester).destination, AppDestination.debts);
    });

    androidTest('no status row with nothing to report; the eye is in the bar', (
      tester,
    ) async {
      await pumpDemo(tester, size: phone);
      expect(find.byType(SyncStatusButton), findsNothing);
      final eye = tester.getCenter(find.byType(HideAmountsButton)).dy;
      final profile = tester.getCenter(key('shell-profile')).dy;
      expect(eye, closeTo(profile, 1));
    });

    androidTest('New lists Log expense and Log income first everywhere', (
      tester,
    ) async {
      await pumpDemo(tester, size: phone);
      await tapKey(tester, 'nav-debts');
      await tapKey(tester, 'shell-new');
      final expense = tester.getTopLeft(key('new-Log expense')).dy;
      final income = tester.getTopLeft(key('new-Log income')).dy;
      final debt = tester.getTopLeft(key('new-Log a debt payment')).dy;
      expect(expense, lessThan(income));
      expect(income, lessThan(debt));
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      // Money's long list waits under More.
      await tapKey(tester, 'nav-money');
      await tapKey(tester, 'shell-new');
      expect(key('new-Log expense'), findsOneWidget);
      expect(key('new-Log a transfer'), findsOneWidget);
      expect(key('new-Add a budget'), findsNothing);
      await tapKey(tester, 'new-more');
      expect(key('new-Add a budget'), findsOneWidget);
    });

    androidTest('the magnifier lists records first, then places', (
      tester,
    ) async {
      await pumpDemo(tester, size: phone);
      await tapKey(tester, 'shell-goto');
      await tester.enterText(key('goto-field'), 'life');
      await tester.pumpAndSettle();
      final records = tester.getTopLeft(key('goto-group-In History')).dy;
      final places = tester.getTopLeft(key('goto-group-Sections')).dy;
      expect(records, lessThan(places));
    });

    androidTest('History at 200% text: chips scroll, nothing overflows', (
      tester,
    ) async {
      await pumpDemo(tester, size: phone, scale: 2);
      await tapKey(tester, 'nav-history');
      expect(shellOf(tester).destination, AppDestination.history);
      expect(key('history-card'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tapKey(tester, 'history-layout');
      await tapKey(tester, 'history-layout-By part');
      expect(key('history-part-Money'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    androidTest('a card’s menu opens above the dock', (tester) async {
      await pumpDemo(tester, size: phone);
      for (final anchor in tester.widgetList<MenuAnchor>(
        find.descendant(
          of: find.byType(CardMenu),
          matching: find.byType(MenuAnchor),
        ),
      )) {
        expect(anchor.useRootOverlay, isTrue);
      }
    });
  });

  group('Log again', () {
    windowsTest('the demo build offers no ⋯ on History rows', (tester) async {
      await pumpDemo(tester, size: wide);
      await tapKey(tester, 'nav-history');
      expect(find.byType(RowMenu), findsNothing);
    });

    // A real profile gives HistoryTable each row's ⋯ (HistoryFeed.menus):
    // Log again on money rows only, the same space empty on the rest.
    for (final (platform, size) in [
      (TargetPlatform.windows, wide),
      (TargetPlatform.android, phone),
    ]) {
      testWidgets('a row’s ⋯ sits at its end; other rows keep the space '
          '(${platform.name})', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.reset);
        HistoryEntry entry(String id, HistoryTarget target, String what) =>
            HistoryEntry(
              id: id,
              part: target is MoneyTarget
                  ? HistoryPart.money
                  : HistoryPart.life,
              day: '2026-11-25',
              order: 0,
              target: target,
              make: () => HistoryWords(
                what,
                'Jeepney fare',
                amount: target is MoneyTarget ? '−₱13.00' : null,
              ),
            );
        final entries = [
          entry('fare', const MoneyTarget('m1'), 'Logged an expense'),
          entry('task', const LifeTarget('t1', LifeType.task), 'Added a task'),
        ];
        var again = '';
        await tester.pumpWidget(
          MaterialApp(
            theme: SalapiyaTheme.build(Brightness.light, platform: platform),
            home: Scaffold(
              body: SingleChildScrollView(
                child: HistoryTable(
                  entries: entries,
                  today: '2026-11-26',
                  days: true,
                  onOpen: (_) {},
                  menu: (e) => e.target is MoneyTarget
                      ? RowMenu(
                          key: ValueKey('menu-${e.id}'),
                          items: [
                            MenuItemButton(
                              onPressed: () => again = e.id,
                              child: const Text('Log again'),
                            ),
                          ],
                        )
                      : null,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        // Releasing 1.0: a task has no amount, so Windows shows a dash in its
        // column and a phone shows nothing.
        expect(find.text('−₱13.00'), findsOneWidget);
        expect(
          find.text('—'),
          platform == TargetPlatform.windows ? findsOneWidget : findsNothing,
        );
        expect(find.text('Not available yet'), findsNothing);
        expect(find.byType(RowMenu), findsOneWidget);
        expect(key('menu-fare'), findsOneWidget);
        await tester.tap(
          find.descendant(
            of: key('menu-fare'),
            matching: find.byType(IconButton),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Log again'));
        await tester.pumpAndSettle();
        expect(again, 'fare');
        // The ⋯ ends its row, and rows without one end at the same x.
        final rowEnd = tester.getTopRight(key('menu-fare')).dx;
        expect(
          rowEnd,
          moreOrLessEquals(
            tester.getTopRight(find.byType(HistoryTable)).dx,
            epsilon: Space.sm + 1,
          ),
        );
        // On a phone a row with no ⋯ runs to the card's edge instead of
        // keeping the ⋯'s space (my review, 27 November).
        if (platform == TargetPlatform.android) {
          expect(
            tester.getTopRight(key('history-row-task')).dx,
            moreOrLessEquals(rowEnd, epsilon: Space.sm + 1),
          );
        }
        // The part and the amount stay beside the text, centred with the
        // chevron, on a phone too (my review, 27 November).
        for (final id in [
          if (platform == TargetPlatform.android) ...['fare', 'task'],
        ]) {
          expect(
            tester
                .widget<ListRow>(
                  find.descendant(
                    of: key('history-row-$id'),
                    matching: find.byType(ListRow),
                  ),
                )
                .stackTrailing,
            isFalse,
            reason: id,
          );
        }
        expect(tester.takeException(), isNull);
      });
    }
  });

  test('History’s heading names the chip and the scope', () {
    final session = PrototypeSession();
    addTearDown(session.dispose);
    final hub = SharedHub(session);
    addTearDown(hub.dispose);
    final feed = HistoryFeed(session, hub);
    addTearDown(feed.dispose);
    expect(feed.heading(null), 'History');
    expect(feed.heading(HistoryPart.debts), 'History · Debts');
    feed.show(scope: HistoryScope.cards);
    expect(feed.heading(HistoryPart.money), 'History · Money · Credit');
    // A scope is only Money's.
    expect(feed.heading(HistoryPart.life), 'History · Life');
  });
}
