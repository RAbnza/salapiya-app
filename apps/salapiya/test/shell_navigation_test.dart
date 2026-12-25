import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/app.dart';
import 'package:salapiya/app/shell.dart';
import 'package:salapiya/app/shell_navigation.dart';
import 'package:salapiya/design_system/kit/kit.dart'
    show AppMenuAnchor, TourCard, TourGate;
import 'package:salapiya/design_system/theme.dart';
import 'package:salapiya/gallery/settings.dart';
import 'package:salapiya/features/life/presentation/life_screen.dart'
    show lifeShownTabs;
import 'package:salapiya/life/life_hub.dart' show lifeHubOf;
import 'package:salapiya/features/finance/presentation/financial_editor.dart';
import 'package:salapiya/features/finance/presentation/financial_widgets.dart';
import 'package:salapiya/prototype/scenarios.dart';
import 'package:salapiya/shared/shared_demo.dart' show demoHouseholdId;

import 'app_tour_test.dart' show pumpApp;
import 'shell_journey.dart';

final windows = TargetPlatformVariant.only(TargetPlatform.windows);
final android = TargetPlatformVariant.only(TargetPlatform.android);

Future<void> pumpShell(WidgetTester tester, Size size) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(const SalapiyaApp());
  await tester.pumpAndSettle();
}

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

List<String> crumbs(WidgetTester tester) => [
  for (final crumb in shellOf(tester).breadcrumb) crumb.label,
];

Future<void> altArrow(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
  await tester.sendKeyEvent(key);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Windows sidebar follows the width classes', (tester) async {
    await pumpShell(tester, const Size(1440, 900));
    final card = find.byKey(const ValueKey('sidebar-card'));
    expect(tester.getSize(card).width, Space.sidebarWidth);
    await tester.tap(find.byTooltip('Collapse sidebar'));
    await tester.pumpAndSettle();
    expect(tester.getSize(card).width, Space.railWidth);
    await tester.tap(find.byTooltip('Expand sidebar'));
    await tester.pumpAndSettle();

    tester.view.physicalSize = const Size(800, 700);
    await tester.pumpAndSettle();
    expect(tester.getSize(card).width, Space.railWidth);
    expect(find.byTooltip('Expand sidebar'), findsNothing);

    tester.view.physicalSize = const Size(500, 700);
    await tester.pumpAndSettle();
    expect(find.byType(ShellSidebar), findsNothing);
    await tester.tap(find.byKey(const ValueKey('shell-destinations')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('choose-money')));
    await tester.pumpAndSettle();
    expect(crumbs(tester), ['Money', 'Accounts']);
    expect(find.text('Money › Accounts'), findsOneWidget);
    expect(tester.takeException(), isNull);
  }, variant: windows);

  testWidgets('the breadcrumb names a tab as its tab does', (tester) async {
    await pumpShell(tester, const Size(1440, 900));
    await shellOf(tester).select(AppDestination.money, tab: 'Cards');
    await tester.pumpAndSettle();
    expect(crumbs(tester), ['Money', 'Credit & Installments']);
    expect(tester.takeException(), isNull);
  }, variant: windows);

  testWidgets('Windows back and forward over destinations and tabs', (
    tester,
  ) async {
    await pumpShell(tester, const Size(1440, 900));
    final shell = shellOf(tester);
    expect(shell.canGoBack, isFalse);
    await tester.tap(find.byKey(const ValueKey('nav-money')));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Activity'));
    expect(crumbs(tester), ['Money', 'Activity']);

    await altArrow(tester, LogicalKeyboardKey.arrowLeft);
    expect(crumbs(tester), ['Money', 'Accounts']);
    await altArrow(tester, LogicalKeyboardKey.arrowLeft);
    expect(shell.destination, AppDestination.overview);
    expect(shell.canGoBack, isFalse);
    expect(shell.canGoForward, isTrue);

    await altArrow(tester, LogicalKeyboardKey.arrowRight);
    expect(crumbs(tester), ['Money', 'Accounts']);
    await altArrow(tester, LogicalKeyboardKey.arrowRight);
    expect(crumbs(tester), ['Money', 'Activity']);
    expect(shell.canGoForward, isFalse);

    // The mouse back button goes back too.
    final mouse = await tester.startGesture(
      tester.getCenter(find.byType(Navigator).last),
      kind: PointerDeviceKind.mouse,
      buttons: kBackMouseButton,
    );
    await mouse.up();
    await tester.pumpAndSettle();
    expect(crumbs(tester), ['Money', 'Accounts']);
    expect(tester.takeException(), isNull);
  }, variant: windows);

  testWidgets('Windows pages open beside the sidebar and never come forward', (
    tester,
  ) async {
    await pumpShell(tester, const Size(1440, 900));
    final shell = shellOf(tester);
    // 0.9, §7: the Overview's lone crumb only repeated its heading, so it
    // isn't shown; a page opened on it brings the trail back.
    expect(find.byKey(const ValueKey('breadcrumb-hidden')), findsOneWidget);
    expect(find.byType(ShellBreadcrumb), findsNothing);
    await tester.tap(find.byKey(const ValueKey('shell-new')));
    await tester.pumpAndSettle();
    await tester.tap(newItem('Log expense'));
    await tester.pumpAndSettle();
    expect(find.byType(FinancialEditor), findsOneWidget);
    expect(find.byType(ShellSidebar), findsOneWidget);
    expect(crumbs(tester), ['Overview', 'Log expense']);
    expect(find.byType(ShellBreadcrumb), findsOneWidget);
    expect(shell.pages.single.name, 'action/Add expense');
    expect(shell.canGoBack, isTrue);

    await altArrow(tester, LogicalKeyboardKey.arrowLeft);
    expect(find.byType(FinancialEditor), findsNothing);
    expect(shell.hasPages, isFalse);
    expect(shell.canGoForward, isFalse);

    // Choosing a destination closes the open page first.
    await tester.tap(find.byKey(const ValueKey('shell-new')));
    await tester.pumpAndSettle();
    await tester.tap(newItem('Log income'));
    await tester.pumpAndSettle();
    expect(shell.hasPages, isTrue);

    // Esc closes the New menu, not the page under it.
    await tester.tap(find.byKey(const ValueKey('shell-new')));
    await tester.pumpAndSettle();
    expect(find.text('Log a transfer'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Log a transfer'), findsNothing);
    expect(shell.hasPages, isTrue);

    await tester.tap(find.byKey(const ValueKey('nav-debts')));
    await tester.pumpAndSettle();
    expect(shell.hasPages, isFalse);
    expect(crumbs(tester), ['Debts', 'Summary']);
    expect(tester.takeException(), isNull);
  }, variant: windows);

  testWidgets('Android opens on Money, and Back from a section lands there', (
    tester,
  ) async {
    await pumpShell(tester, const Size(412, 900));
    final shell = shellOf(tester);
    // No Overview on Android (R11).
    expect(shell.destination, AppDestination.money);
    expect(crumbs(tester), ['Money', 'Accounts']);
    await tapVisible(tester, find.byKey(const ValueKey('nav-life')));
    expect(shell.destination, AppDestination.life);
    expect(find.byType(FinancePage), findsNothing);
    expect(find.byKey(const ValueKey('floating-dock-surface')), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(shell.destination, AppDestination.money);
    expect(find.text('Available money'), findsWidgets);
    expect(tester.takeException(), isNull);
  }, variant: android);

  testWidgets('A swipe changes tab as a tap does, and history records it', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(412, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = PrototypeSession();
    addTearDown(session.dispose);
    await tester.pumpWidget(SalapiyaApp(session: session));
    await tester.pumpAndSettle();
    final shell = shellOf(tester);
    // On the content, below Activity's search field and filters, which keep
    // their own drags.
    // Activity's list keeps its own swipes for its filter (SwipeChoices,
    // 24 November), so a swipe back starts just under the tab row instead.
    Future<void> swipe(String tabs, double dx, {bool top = false}) async {
      final row = tester.getRect(find.byKey(ValueKey(tabs)));
      await tester.flingFrom(
        Offset(
          row.center.dx,
          top ? row.bottom + Space.md : 900 - Space.xxxl * 4,
        ),
        Offset(dx, 0),
        1200,
      );
      await tester.pumpAndSettle();
    }

    await tester.tap(find.byKey(const ValueKey('nav-money')));
    await tester.pumpAndSettle();
    await swipe('money-tabs', -Space.xxxl * 2);
    expect(crumbs(tester), ['Money', 'Activity']);
    await swipe('money-tabs', Space.xxxl * 2, top: true);
    expect(crumbs(tester), ['Money', 'Accounts']);
    // Back retraces the swipes.
    await shell.goBack();
    await tester.pumpAndSettle();
    expect(crumbs(tester), ['Money', 'Activity']);
    await shell.goBack();
    await tester.pumpAndSettle();
    expect(crumbs(tester), ['Money', 'Accounts']);
    // The app opened on Money, so there's nothing further back.
    expect(shell.canGoBack, isFalse);
    expect(shell.destination, AppDestination.money);

    // Life skips a tab hidden in its preferences, and stops at the first.
    final hub = lifeHubOf(session);
    await hub.saveView({
      ...hub.view,
      'tabs': {...hub.view['tabs'] as Map, 'Tasks': false},
    });
    await tester.tap(find.byKey(const ValueKey('nav-life')));
    await tester.pumpAndSettle();
    expect(shell.tab, 'Calendar');
    // The Calendar's month keeps its own swipes (24 November), so these
    // start under the tab row too.
    await swipe('life-tabs', Space.xxxl * 2, top: true);
    expect(shell.tab, 'Calendar');
    await swipe('life-tabs', -Space.xxxl * 2, top: true);
    // The next tab that's on, past the hidden Tasks.
    final shown = lifeShownTabs(hub);
    expect(shown, isNot(contains('Tasks')));
    expect(shell.tab, shown[shown.indexOf('Calendar') + 1]);
    expect(tester.takeException(), isNull);
  }, variant: android);

  testWidgets('A short tab swipes from the empty space below it too', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(412, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = PrototypeSession()..select(OverviewScenario.empty);
    addTearDown(session.dispose);
    await tester.pumpWidget(SalapiyaApp(session: session));
    await tester.pumpAndSettle();
    final shell = shellOf(tester);
    await tester.tap(find.byKey(const ValueKey('nav-money')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('Cards')));
    await tester.pumpAndSettle();
    final dock = tester.getRect(
      find.byKey(const ValueKey('floating-dock-surface')),
    );
    // Between the empty card and the + button, and in the gutter.
    final below = Offset(Space.sm, dock.top - Space.xxxl * 3);
    expect(
      tester.getRect(find.byKey(const ValueKey('money-cards-tab'))).bottom,
      lessThan(below.dy),
    );
    await tester.flingFrom(below, const Offset(-Space.xxxl * 2, 0), 1200);
    await tester.pumpAndSettle();
    expect(shell.tab, 'Planning');
    await tester.flingFrom(below, const Offset(Space.xxxl * 2, 0), 1200);
    await tester.pumpAndSettle();
    expect(shell.tab, 'Cards');
    expect(tester.takeException(), isNull);
  }, variant: android);

  testWidgets('Android pages hide the app bar and dock', (tester) async {
    await pumpShell(tester, const Size(412, 900));
    // The profile button opens a sheet: Profile's tabs, then Settings and
    // Help.
    await tester.tap(find.byKey(const ValueKey('shell-profile')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('profile-menu-Settings')), findsOneWidget);
    expect(find.byKey(const ValueKey('profile-menu-Help')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('profile-menu-Profile')));
    await tester.pumpAndSettle();
    expect(crumbs(tester), ['Money', 'Accounts', 'Profile']);
    expect(find.byKey(const ValueKey('floating-dock-surface')), findsNothing);
    expect(find.byKey(const ValueKey('shell-profile')), findsNothing);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('floating-dock-surface')), findsOneWidget);
    expect(shellOf(tester).hasPages, isFalse);

    await tester.tap(find.byKey(const ValueKey('shell-new')));
    await tester.pumpAndSettle();
    expect(newItem('Log a transfer'), findsOneWidget);
    expect(find.text('Transfer money'), findsNothing);
    expect(tester.takeException(), isNull);
  }, variant: android);

  testWidgets('Windows sidebar: tabs, Go to, attention and utilities', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final settings = GallerySettings();
    final session = PrototypeSession();
    await tester.pumpWidget(SalapiyaApp(settings: settings, session: session));
    await tester.pumpAndSettle();

    // A section opens its tabs; a tab row goes straight to that tab.
    await tester.tap(find.byKey(const ValueKey('nav-money')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nav-money-Reports')));
    await tester.pumpAndSettle();
    expect(crumbs(tester), ['Money', 'Reports']);
    // Pressing the current section away from its start goes there (16.6);
    // pressed again at its start, it folds its tabs away.
    await tester.tap(find.byKey(const ValueKey('nav-money')));
    await tester.pumpAndSettle();
    expect(crumbs(tester), ['Money', 'Accounts']);
    expect(find.byKey(const ValueKey('nav-money-Reports')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('nav-money')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('nav-money-Reports')), findsNothing);

    // Go to (Ctrl+K) filters, and Enter opens the first match.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('goto-field')), 'books');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(crumbs(tester), ['Life', 'Books']);

    // The demo has a payment waiting for confirmation.
    expect(find.text('1 payment to confirm'), findsOneWidget);
    await tester.tap(find.text('1 payment to confirm'));
    await tester.pumpAndSettle();
    expect(crumbs(tester), ['Groups', 'Household', 'Payments']);

    await tester.tap(find.byKey(const ValueKey('shell-hide-amounts')));
    await tester.pumpAndSettle();
    expect(session.hideAmounts, isTrue);
    await tester.tap(find.byKey(const ValueKey('theme-dark')));
    await tester.pumpAndSettle();
    expect(settings.themeMode, ThemeMode.dark);

    // The profile card opens its menu.
    await tester.tap(find.byKey(const ValueKey('shell-profile')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('profile-menu-Profile')));
    await tester.pumpAndSettle();
    expect(crumbs(tester), ['Groups', 'Household', 'Payments', 'Profile']);
    expect(tester.takeException(), isNull);
  }, variant: windows);

  // Groups-only and the dock's re-tap (16.6, picked by default while I was
  // away).
  Future<PrototypeSession> pumpWith(
    WidgetTester tester,
    Size size, {
    Set<String>? show,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = PrototypeSession()..show = show;
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        themeAnimationDuration: Duration.zero,
        theme: SalapiyaTheme.build(
          Brightness.light,
          platform: defaultTargetPlatform,
        ),
        home: SalapiyaShell(settings: GallerySettings(), session: session),
      ),
    );
    await tester.pumpAndSettle();
    return session;
  }

  const groupsOnly = {'groups', 'hide:money', 'hide:debts', 'hide:life'};

  testWidgets('Just groups on a phone: Groups, History and New, opening on '
      'Groups; What to show brings Money back', (tester) async {
    final session = await pumpWith(
      tester,
      const Size(412, 900),
      show: groupsOnly,
    );
    final shell = shellOf(tester);
    expect(shell.destination, AppDestination.shared);
    expect(shell.shown, [AppDestination.shared, AppDestination.history]);
    for (final key in ['nav-shared', 'nav-history', 'shell-new']) {
      expect(find.byKey(ValueKey(key)), findsOneWidget, reason: key);
    }
    for (final key in ['nav-money', 'nav-debts', 'nav-life']) {
      expect(find.byKey(ValueKey(key)), findsNothing, reason: key);
    }
    // The dock keeps its usual width: three wide slots.
    final dock = tester.getSize(
      find.byKey(const ValueKey('floating-dock-surface')),
    );
    expect(dock.width, closeTo(412 - Space.md * 2, 0.5));
    await tester.tap(find.byKey(const ValueKey('shell-new')));
    await tester.pumpAndSettle();
    expect(newItem('Add shared expense'), findsOneWidget);
    expect(newItem('Log expense'), findsNothing);
    await tester.tap(find.text('Cancel').last);
    await tester.pumpAndSettle();
    // Back has nowhere else to go: Groups is home.
    expect(shell.home, AppDestination.shared);

    session.setShow({'groups', 'hide:debts', 'hide:life'});
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('nav-money')), findsOneWidget);
    expect(shell.home, AppDestination.money);
    expect(find.byKey(const ValueKey('nav-life')), findsNothing);
    expect(tester.takeException(), isNull);
  }, variant: android);

  testWidgets('Life only on a phone opens on Life: the first section '
      'that’s on (16.6 review)', (tester) async {
    await pumpWith(
      tester,
      const Size(412, 900),
      show: {'hide:money', 'hide:debts', 'groceries', 'meals'},
    );
    final shell = shellOf(tester);
    expect(shell.home, AppDestination.life);
    expect(shell.destination, AppDestination.life);
    expect(shell.shown, [
      AppDestination.shared,
      AppDestination.life,
      AppDestination.history,
    ]);
    expect(tester.takeException(), isNull);
  }, variant: android);

  testWidgets('Just groups on Windows: Overview with the group cards, Groups '
      'and History', (tester) async {
    await pumpWith(tester, const Size(1440, 900), show: groupsOnly);
    final shell = shellOf(tester);
    expect(shell.destination, AppDestination.overview);
    for (final key in ['nav-overview', 'nav-shared', 'nav-history']) {
      expect(find.byKey(ValueKey(key)), findsOneWidget, reason: key);
    }
    for (final key in ['nav-money', 'nav-debts', 'nav-life']) {
      expect(find.byKey(ValueKey(key)), findsNothing, reason: key);
    }
    expect(find.byKey(const ValueKey('overview-groups-list')), findsOneWidget);
    expect(find.byKey(const ValueKey('overview-tabs')), findsNothing);
    expect(find.byKey(const ValueKey('overview-start')), findsNothing);
    expect(tester.takeException(), isNull);
  }, variant: windows);

  testWidgets('Tapping the dock’s current section goes to its start: Groups '
      'back to choosing a group, Life to its first tab', (tester) async {
    await pumpWith(tester, const Size(412, 900));
    final shell = shellOf(tester);
    await tapVisible(tester, find.byKey(const ValueKey('nav-shared')));
    expect(find.byKey(const ValueKey('shared-chooser')), findsOneWidget);
    await tapVisible(
      tester,
      find.byKey(const ValueKey('group-card-$demoHouseholdId')),
    );
    expect(find.byKey(const ValueKey('shared-chooser')), findsNothing);
    await shell.select(AppDestination.shared, tab: 'History');
    await tester.pumpAndSettle();
    expect(shell.tab, 'History');
    await tester.tap(find.byKey(const ValueKey('nav-shared')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('shared-chooser')), findsOneWidget);
    expect(shell.destination, AppDestination.shared);

    await tapVisible(tester, find.byKey(const ValueKey('nav-life')));
    await shell.select(AppDestination.life, tab: 'Tasks');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nav-life')));
    await tester.pumpAndSettle();
    expect(shell.tab, 'Calendar');
    expect(tester.takeException(), isNull);
  }, variant: android);

  // 0.9, §7: a phone's tabs pin under the header and the section shares one
  // scroller, so a new tab opened at the last tab's scroll position.
  testWidgets('Money, Groups and Life open a new tab at its top', (
    tester,
  ) async {
    await pumpWith(tester, const Size(412, 700));
    await tapVisible(tester, find.byKey(const ValueKey('nav-shared')));
    await tapVisible(
      tester,
      find.byKey(const ValueKey('group-card-$demoHouseholdId')),
    );
    for (final (section, tabs, next) in [
      ('money', 'money-tabs', 'Activity'),
      ('shared', 'shared-tabs', 'Payments'),
      ('life', 'life-tabs', 'Tasks'),
    ]) {
      await tapVisible(tester, find.byKey(ValueKey('nav-$section')));
      final scroller = find.byKey(PageStorageKey('destination-$section'));
      final controller = tester
          .widget<SingleChildScrollView>(scroller)
          .controller!;
      controller.jumpTo(0);
      await tester.pumpAndSettle();
      // Where the tab row starts, in the page's own coordinates.
      final start =
          tester.getTopLeft(find.byKey(ValueKey(tabs))).dy -
          tester.getTopLeft(scroller).dy;
      controller.jumpTo(controller.position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(controller.offset, greaterThan(start), reason: section);
      await tester.tap(
        find.descendant(
          of: find.byKey(ValueKey(tabs)),
          matching: find.text(next),
        ),
      );
      await tester.pumpAndSettle();
      expect(controller.offset, lessThanOrEqualTo(start + 1), reason: section);
    }
    expect(tester.takeException(), isNull);
  }, variant: android);

  // 0.9 left Life's tab row: the picked tab off the row's edge on a phone
  // (1.0 plan §3). I couldn't make it happen; this keeps each way in to a
  // tab honest.
  testWidgets('Life\'s tab row keeps the picked tab in view: a link, a '
      'swipe, a tab cut by the edge, and a tour\'s tap', (tester) async {
    // The whole app, so the tour has its host.
    final session = await pumpApp(
      tester,
      session: PrototypeSession()
        ..show = {'Cards', 'debts', 'groups', 'groceries', 'meals'},
    );
    final shell = shellOf(tester);
    final row = find.byKey(const ValueKey('life-tabs'));
    Finder pill(String tab) =>
        find.descendant(of: row, matching: find.byKey(ValueKey(tab)));
    void inView(String tab) {
      final edge = tester.getRect(row), p = tester.getRect(pill(tab));
      expect(p.left, greaterThanOrEqualTo(edge.left - 1), reason: tab);
      expect(p.right, lessThanOrEqualTo(edge.right + 1), reason: tab);
    }

    await shell.select(AppDestination.life, tab: 'Career');
    await tester.pumpAndSettle();
    expect(shell.tab, 'Career');
    inView('Career');
    await shell.select(AppDestination.life, tab: 'Calendar');
    await tester.pumpAndSettle();
    inView('Calendar');
    // A swipe under the row, through every tab.
    final tabs = lifeShownTabs(lifeHubOf(session));
    expect(tabs.length, 7);
    for (final next in tabs.skip(1)) {
      final edge = tester.getRect(row);
      await tester.flingFrom(
        Offset(edge.center.dx, edge.bottom + Space.md),
        const Offset(-Space.xxxl * 2, 0),
        1200,
      );
      await tester.pumpAndSettle();
      expect(shell.tab, next);
      inView(next);
    }
    // Back to the start, then a tab the row's right edge cuts.
    await shell.select(AppDestination.life, tab: 'Calendar');
    await tester.pumpAndSettle();
    final edge = tester.getRect(row);
    final cut = tabs.firstWhere(
      (t) => tester.getRect(pill(t)).right > edge.right,
    );
    await tester.tapAt(
      Offset(edge.right - Space.sm, tester.getRect(pill(cut)).center.dy),
    );
    await tester.pumpAndSettle();
    expect(shell.tab, cut);
    inView(cut);
    // A tour's tap-through to a tab off the row's end.
    await shell.select(AppDestination.life, tab: 'Calendar');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tour-button-life')));
    await tester.pumpAndSettle();
    for (var i = 0; i < 80; i++) {
      final card = tester.widget<TourCard>(find.byType(TourCard));
      final label =
          card.step.action ??
          ((card.last ?? card.position == card.count) ? 'Done' : 'Next');
      final career = card.step.target == 'life-tab-Career';
      await tester.tap(
        find.descendant(of: find.byType(TourCard), matching: find.text(label)),
      );
      await tester.pumpAndSettle();
      if (career) break;
    }
    expect(shell.tab, 'Career');
    inView('Career');
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(TourGate.running, isFalse);
    expect(tester.takeException(), isNull);
  }, variant: android);

  testWidgets('Windows: clicking the current section away from its start '
      'goes there', (tester) async {
    await pumpWith(tester, const Size(1440, 900));
    final shell = shellOf(tester);
    await shell.select(AppDestination.money, tab: 'Activity');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nav-money')));
    await tester.pumpAndSettle();
    expect(shell.destination, AppDestination.money);
    expect(shell.tab, 'Accounts');
    expect(tester.takeException(), isNull);
  }, variant: windows);

  testWidgets('Android’s Back closes an open menu first, and never leaves '
      'the app with one open', (tester) async {
    await pumpApp(tester);
    final shell = shellOf(tester);
    // Whether the shell lets Back out of the app.
    bool leaves() => tester
        .widgetList(find.byWidgetPredicate((w) => w is PopScope))
        .every((p) => (p as PopScope).canPop);
    final menu = find.byWidgetPredicate((w) => w is AppMenuAnchor);
    Future<void> open() async {
      final MenuController controller =
          (tester.state(menu.first) as dynamic).controller;
      controller.open();
      await tester.pumpAndSettle();
      expect(AppMenuAnchor.anyOpen.value, isTrue);
      expect(leaves(), isFalse);
    }

    await shell.select(AppDestination.life, tab: 'Books');
    await tester.pumpAndSettle();
    await open();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(AppMenuAnchor.anyOpen.value, isFalse);
    expect(shell.tab, 'Books');
    // The next Back goes back as before.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(shell.tab, isNot('Books'));
    // At Money's start, Back leaves the app; not over an open menu.
    await shell.select(AppDestination.money, tab: 'Accounts');
    await tester.pumpAndSettle();
    expect(leaves(), isTrue);
    await open();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(shell.destination, AppDestination.money);
    expect(leaves(), isTrue);
  }, variant: android);

  test('page titles come from the page, then the route name', () {
    expect(
      ShellNavigation.pageTitle(
        const RouteSettings(name: 'debt/1', arguments: 'Home loan'),
      ),
      'Home loan',
    );
    expect(
      ShellNavigation.pageTitle(const RouteSettings(name: 'debt/1')),
      'Debt',
    );
    // A Life record's page says what it is, as a Money record's does.
    for (final (name, title) in const [
      ('life/event', 'Event'),
      ('life/career/a1', 'Application'),
      ('life/career-step/s1', 'Step'),
      ('life/list', 'Life'),
    ]) {
      expect(ShellNavigation.pageTitle(RouteSettings(name: name)), title);
    }
    expect(
      ShellNavigation.pageTitle(const RouteSettings(name: 'report/source')),
      'Details',
    );
  });

  // Releasing 1.0: at 200% the count grew over the Groups icon.
  testWidgets('The rail’s count keeps its size at large text', (tester) async {
    final sizes = <double, Size>{};
    // Large text takes the window one width class down, so it needs a wider
    // one to keep the rail.
    for (final (scale, width) in [(1.0, 800.0), (2.0, 1200.0)]) {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final settings = GallerySettings()..textScale = scale;
      addTearDown(settings.dispose);
      // The sample has a payment to confirm, so Groups has a count.
      await tester.pumpWidget(
        SalapiyaApp(key: ValueKey(scale), settings: settings),
      );
      await tester.pumpAndSettle();
      final count = find.descendant(
        of: find.byKey(const ValueKey('nav-shared')),
        matching: find.descendant(
          of: find.byType(Badge),
          matching: find.byType(Text),
        ),
      );
      expect(count, findsOneWidget, reason: '$scale');
      sizes[scale] = tester.getSize(count);
    }
    expect(sizes[2.0], sizes[1.0]);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
}
