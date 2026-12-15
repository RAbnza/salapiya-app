import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/app.dart';
import 'package:salapiya/features/finance/presentation/financial_editor.dart';
import 'package:salapiya/app/overview_dashboard.dart';
import 'package:salapiya/app/shell.dart';
import 'package:salapiya/gallery/settings.dart';
import 'package:salapiya/prototype/scenarios.dart';

/// [label] in the New menu or sheet, not the Overview's quick actions.
Finder newItem(String label) {
  final quick = find
      .descendant(
        of: find.byType(OverviewDashboard),
        matching: find.text(label),
      )
      .evaluate()
      .toSet();
  return find.byElementPredicate(
    (e) =>
        e.widget is Text &&
        (e.widget as Text).data == label &&
        !quick.contains(e),
  );
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
  await tester.tap(finder.first);
  await tester.pumpAndSettle();
}

/// Opens Profile: through the sidebar's profile menu, or the header button's
/// sheet (Android and Windows below 600). Android hides the header while a
/// page is open, so an open page closes first.
Future<void> openProfile(WidgetTester tester) =>
    _throughProfile(tester, 'Profile');

/// Opens Settings: the sidebar footer's Settings, or the header button's
/// sheet.
Future<void> openSettings(WidgetTester tester) async {
  final footer = find.byKey(const ValueKey('shell-settings'));
  if (footer.evaluate().isNotEmpty) return tapVisible(tester, footer);
  await _throughProfile(tester, 'Settings');
}

Future<void> _throughProfile(WidgetTester tester, String row) async {
  final button = find.byKey(const ValueKey('shell-profile'));
  while (button.evaluate().isEmpty) {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }
  await tapVisible(tester, button);
  await tapVisible(tester, find.byKey(ValueKey('profile-menu-$row')));
}

/// Shared native/widget acceptance journey; never captures screenshots.
Future<void> shellJourney(WidgetTester tester) async {
  final settings = GallerySettings();
  final session = PrototypeSession();
  await tester.pumpWidget(SalapiyaApp(settings: settings, session: session));
  await tester.pumpAndSettle();
  expect(find.byType(SalapiyaShell), findsOneWidget);
  // Android opens on Money, which has no Overview to come back to (R11).
  final android = defaultTargetPlatform == TargetPlatform.android;
  expect(find.text('Available money'), findsWidgets);
  expect(find.text('₱29,300.75'), android ? findsWidgets : findsOneWidget);

  for (final destination in AppDestination.values) {
    if (android && destination == AppDestination.overview) continue;
    final control = find.byKey(ValueKey('nav-${destination.name}'));
    if (control.evaluate().isEmpty) {
      await tapVisible(
        tester,
        find.byKey(const ValueKey('shell-destinations')),
      );
      await tapVisible(
        tester,
        find.byKey(ValueKey('choose-${destination.name}')),
      );
    } else {
      await tapVisible(tester, control);
    }
    expect(tester.takeException(), isNull);
  }
  await tapVisible(
    tester,
    find.byKey(ValueKey(android ? 'nav-money' : 'nav-overview')),
  );
  if (find.byTooltip('Collapse sidebar').evaluate().isNotEmpty) {
    await tester.tap(find.byTooltip('Collapse sidebar'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Expand sidebar'), findsOneWidget);
    await tester.tap(find.byTooltip('Expand sidebar'));
    await tester.pumpAndSettle();
  }
  // Overview links switch to the section and tab; Back (Alt+← on Windows)
  // returns to Overview. On Android, Back from a section lands on Money.
  final desktop = defaultTargetPlatform == TargetPlatform.windows;
  await tapVisible(
    tester,
    find.byKey(ValueKey(android ? 'nav-life' : 'overview-available')),
  );
  if (!android) {
    expect(find.text('Accounts'), findsWidgets);
    expect(find.text('Cash wallet'), findsWidgets);
  }
  if (desktop) {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
  } else {
    await tester.binding.handlePopRoute();
  }
  await tester.pumpAndSettle();
  // A phone's Money says it twice: its tile and its accent card's title.
  expect(find.text('Available money'), findsWidgets);

  final newAction = find.byKey(const ValueKey('shell-new'));
  await tester.tap(newAction);
  await tester.pumpAndSettle();
  expect(newItem('Log a transfer'), findsOneWidget);
  if (desktop) {
    await tester.tap(newAction);
  } else {
    await tester.binding.handlePopRoute();
  }
  await tester.pumpAndSettle();
  expect(newItem('Log a transfer'), findsNothing);
  await tester.tap(newAction);
  await tester.pumpAndSettle();
  await tester.tap(newItem('Log expense'));
  await tester.pumpAndSettle();
  expect(find.byType(FinancialEditor), findsOneWidget);
  // Windows keeps the shell around pages; Android pages are full screen.
  expect(newAction, desktop ? findsOneWidget : findsNothing);
  final field = find.byKey(const ValueKey('field-name'));
  if (kProfileMode) {
    final editable = find.descendant(
      of: field,
      matching: find.byType(EditableText),
    );
    tester
        .state<EditableTextState>(editable)
        .updateEditingValue(const TextEditingValue(text: 'Invented note'));
    await tester.pumpAndSettle();
  } else {
    await tester.enterText(field, 'Invented note');
    await tester.pumpAndSettle();
  }
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
  expect(find.text('Leave this demo draft?'), findsOneWidget);
  await tester.tap(find.text('Keep editing'));
  await tester.pumpAndSettle();
  expect(tester.widget<TextField>(field).controller!.text, 'Invented note');
  await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Discard draft'));
  await tester.pumpAndSettle();
  expect(find.byType(FinancialEditor), findsNothing);

  for (final scenario in OverviewScenario.values) {
    session.select(scenario);
    await tester.pumpAndSettle();
    if (scenario == OverviewScenario.incomplete) {
      expect(find.text('Not available yet'), findsWidgets);
      expect(find.text('₱29,300.75'), findsNothing);
    }
    if (scenario == OverviewScenario.empty) {
      // A profile with no account starts with Getting started (First
      // steps, 0.8).
      expect(
        find.byKey(ValueKey(android ? 'money-start' : 'overview-start')),
        findsOneWidget,
      );
    }
    // The Overview shows what's left after pending; Android has none (R11).
    if (scenario == OverviewScenario.pending && !android) {
      expect(find.textContaining('₱29,115.25'), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  }
  session.reset();
  await tester.tap(find.byKey(const ValueKey('shell-hide-amounts')));
  await tester.pumpAndSettle();
  expect(find.text('₱29,300.75'), findsNothing);
  await tester.tap(find.byKey(const ValueKey('shell-hide-amounts')));
  await tester.pumpAndSettle();
  await openSettings(tester);
  // A phone's Settings is a list of rows (0.9); General opens as a page.
  final general = find.byKey(const ValueKey('settings-row-General'));
  if (general.evaluate().isNotEmpty) await tapVisible(tester, general);
  await tapVisible(tester, find.text('Dark'));
  expect(settings.themeMode, ThemeMode.dark);
  await tapVisible(tester, find.byKey(const ValueKey('profile-reduce-motion')));
  expect(settings.reduceMotion, isTrue);
  await openProfile(tester);
  await tapVisible(tester, find.byKey(const ValueKey('demo-craft-effects')));
  expect(settings.effects, isFalse);
  await tapVisible(tester, find.text('First-run preview'));
  await tapVisible(tester, find.text('Get started'));
  expect(find.byKey(const ValueKey('welcome-local')), findsOneWidget);
  // The other two ways are under "I've used Salapiya before".
  await tapVisible(tester, find.text('I’ve used Salapiya before'));
  expect(find.text('Continue with Google'), findsOneWidget);
  expect(find.text('Restore from backup'), findsOneWidget);
  await tapVisible(tester, find.text('Continue with Google'));
  expect(find.text('What happens next'), findsOneWidget);
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
  expect(find.byKey(const ValueKey('welcome-local')), findsOneWidget);
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
  expect(find.text('Get started'), findsOneWidget);
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
  await tapVisible(tester, find.text('Design Gallery'));
  expect(find.text('Made with care.\nClear by design.'), findsOneWidget);
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
  expect(find.byType(SalapiyaShell), findsOneWidget);
  expect(tester.takeException(), isNull);
}
