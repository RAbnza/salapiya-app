import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/app.dart';
import 'package:salapiya/app/app_tour.dart';
import 'package:salapiya/app/profile_utilities.dart';
import 'package:salapiya/app/shell.dart';
import 'package:salapiya/app/shell_navigation.dart';
import 'package:salapiya/app/title_bar.dart';
import 'package:salapiya/design_system/kit/kit.dart';
import 'package:salapiya/gallery/settings.dart';
import 'package:salapiya/profile/what_to_show.dart'
    show groupsOnlyKeys, hideDebts;
import 'package:salapiya/prototype/scenarios.dart';

// 1.0 milestone 2: the tour button, the app tour, "Want a quick look
// around?" and Help's "Take the tour again" (DESIGN_SYSTEM §5 Guided tour).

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

/// The demo app at [size]; on Windows with the custom title bar when
/// [frame] is on.
Future<PrototypeSession> pumpApp(
  WidgetTester tester, {
  Size size = const Size(360, 780),
  bool frame = false,
  PrototypeSession? session,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(WindowFrame.channel, (_) async => null);
  addTearDown(() {
    messenger.setMockMethodCallHandler(WindowFrame.channel, null);
    WindowFrame.reset();
  });
  WindowFrame.enabled = frame;
  final settings = GallerySettings();
  addTearDown(settings.dispose);
  final s = session ?? (PrototypeSession()..select(OverviewScenario.local));
  addTearDown(s.dispose);
  await tester.pumpWidget(SalapiyaApp(settings: settings, session: s));
  await tester.pumpAndSettle();
  return s;
}

TourCard? card(WidgetTester tester) {
  final found = find.byType(TourCard);
  return found.evaluate().isEmpty ? null : tester.widget<TourCard>(found);
}

/// Presses the card's main button: Next, Done, or a tap-through's action.
Future<void> next(WidgetTester tester) async {
  final c = card(tester)!;
  final done = c.last ?? c.position == c.count;
  final label = c.step.action ?? (done ? 'Done' : 'Next');
  await tester.tap(
    find.descendant(of: find.byType(TourCard), matching: find.text(label)),
  );
  await tester.pumpAndSettle();
}

/// Walks the tour to its end: each step's title and "n of m".
Future<List<(String, String)>> walk(
  WidgetTester tester, {
  Future<void> Function(TourStep step)? at,
}) async {
  final seen = <(String, String)>[];
  for (var i = 0; i < 12; i++) {
    final c = card(tester);
    if (c == null) break;
    seen.add((c.step.title, '${c.position} of ${c.count}'));
    await at?.call(c.step);
    await next(tester);
  }
  return seen;
}

/// The app tour from Help's "Take the tour again", over Life, or Groups
/// when Life is off. Every section's button has its own tour since 1.0's
/// milestone 4. Help is in the sidebar's footer on a wide window, the rail's
/// on a medium one, and in the profile sheet otherwise.
Future<void> startAppTourFromButton(WidgetTester tester) async {
  final nav = shellOf(tester);
  final section = nav.shown.contains(AppDestination.life)
      ? AppDestination.life
      : AppDestination.shared;
  await nav.select(section);
  await tester.pumpAndSettle();
  final help = find.text('Help'), rail = find.byTooltip('Help');
  if (help.evaluate().isNotEmpty) {
    await tester.tap(help.last);
  } else if (rail.evaluate().isNotEmpty) {
    await tester.tap(rail.last);
  } else {
    await tester.tap(key('shell-profile'));
    await tester.pumpAndSettle();
    await tester.tap(key('profile-menu-Help'));
  }
  await tester.pumpAndSettle();
  await tester.tap(key('help-take-tour'));
  await tester.pumpAndSettle();
}

List<String> titles(List<(String, String)> steps) => [
  for (final s in steps) s.$1,
];

void main() {
  tearDown(() => expect(TourGate.running, isFalse));

  group('the tour button', () {
    for (final android in [true, false]) {
      final test = android ? androidTest : windowsTest;
      test('ends every section\'s header on ${android ? 'a phone' : 'Windows'}'
          ', and starts the section\'s own tour', (tester) async {
        final session = await pumpApp(
          tester,
          size: android ? const Size(360, 780) : const Size(1440, 900),
          frame: !android,
        );
        final nav = shellOf(tester);
        for (final destination in nav.shown) {
          await nav.select(destination);
          await tester.pumpAndSettle();
          final button = key('tour-button-${destination.name}');
          expect(button, findsOneWidget, reason: destination.label);
          await tester.ensureVisible(button);
          await tester.pumpAndSettle();
          final box = tester.getSize(button);
          // A 48 touch target on a phone, the compact 32 on Windows.
          expect(box.height, android ? greaterThanOrEqualTo(48) : 32);
          expect(
            find.descendant(
              of: button,
              matching: find.byTooltip(SectionTourButton.label),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: button,
              matching: find.byIcon(Icons.explore_outlined),
            ),
            findsOneWidget,
          );
        }
        // Since milestone 4 every section's button starts its own tour.
        await tester.tap(key('tour-button-${nav.destination.name}'));
        await tester.pumpAndSettle();
        expect(card(tester)!.step.title, isNot('Your sections'));
        await tester.tap(find.text('Skip'));
        await tester.pumpAndSettle();
        expect(session.tourSeen(appTourId), isFalse);
        await startAppTourFromButton(tester);
        expect(card(tester)!.step.title, 'Your sections');
        await tester.tap(find.text('Skip'));
        await tester.pumpAndSettle();
        expect(session.tourSeen(appTourId), isTrue);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('nothing outside the shell', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: SectionTourButton(section: AppDestination.money),
        ),
      );
      expect(find.byType(AppIconButton), findsNothing);
    });
  });

  group('the app tour', () {
    windowsTest('Windows with the sidebar: 9 steps, New opens its menu and '
        'its items do nothing', (tester) async {
      final session = await pumpApp(
        tester,
        size: const Size(1440, 900),
        frame: true,
      );
      await startAppTourFromButton(tester);
      final steps = await walk(
        tester,
        at: (step) async {
          if (step.target != AppTourTargets.newList) return;
          // The menu is open under the dim; a tap on its item opens nothing.
          final item = find.widgetWithText(MenuItemButton, 'Log expense');
          expect(item, findsOneWidget);
          await tester.tapAt(
            tester.getCenter(item),
            kind: PointerDeviceKind.mouse,
          );
          await tester.pumpAndSettle();
          expect(card(tester)!.step.title, 'What’s in New');
          expect(find.byType(ProfileUtilities), findsNothing);
        },
      );
      expect(titles(steps), [
        'Your sections',
        'Go to',
        'Notifications',
        'New',
        'What’s in New',
        'Your profile',
        'Hide amounts',
        'Settings and Help',
        'Take a tour any time',
      ]);
      expect(steps.first.$2, '1 of 9');
      expect(steps.last.$2, '9 of 9');
      // The menu closed when the tour moved on, and the tour is marked.
      expect(find.widgetWithText(MenuItemButton, 'Log expense'), findsNothing);
      expect(session.toursSeen, {appTourId});
      expect(tester.takeException(), isNull);
    });

    windowsTest('the rail keeps every step', (tester) async {
      await pumpApp(tester, size: const Size(800, 800), frame: true);
      await startAppTourFromButton(tester);
      expect((await walk(tester)).length, 9);
    });

    windowsTest('Windows below 600: no sidebar, and the profile button opens '
        'its sheet for Settings and Help', (tester) async {
      await pumpApp(tester, size: const Size(560, 800), frame: true);
      expect(find.byType(TitleBar), findsOneWidget);
      await startAppTourFromButton(tester);
      final steps = await walk(
        tester,
        at: (step) async {
          if (step.target == AppTourTargets.settings) {
            expect(key('profile-menu-Help'), findsOneWidget);
          }
        },
      );
      expect(titles(steps), [
        'Go to',
        'Notifications',
        'New',
        'What’s in New',
        'Hide amounts',
        'Your profile',
        'Settings and Help',
        'Take a tour any time',
      ]);
      expect(key('profile-menu-Help'), findsNothing);
    });

    androidTest('a phone: 9 steps, New\'s and the profile\'s sheets open and '
        'close, and nothing is saved', (tester) async {
      final session = await pumpApp(tester);
      final hidden = session.hideAmounts;
      await startAppTourFromButton(tester);
      expect(TourGate.running, isTrue);
      final steps = await walk(
        tester,
        at: (step) async {
          switch (step.target) {
            case AppTourTargets.newList:
              expect(key('new-calculator'), findsOneWidget);
              // A row under the dim opens no form.
              await tester.tapAt(tester.getCenter(key('new-calculator')));
              await tester.pumpAndSettle();
              expect(card(tester)!.step.title, 'What’s in New');
              expect(key('calculator-display'), findsNothing);
            case AppTourTargets.hide:
              // Hide amounts stays as it was.
              await tester.tapAt(tester.getCenter(key('shell-hide-amounts')));
              await tester.pumpAndSettle();
              expect(session.hideAmounts, hidden);
            case AppTourTargets.settings:
              expect(key('profile-menu-Help'), findsOneWidget);
          }
        },
      );
      expect(titles(steps), [
        'Your sections',
        'New',
        'What’s in New',
        'Search',
        'Notifications',
        'Hide amounts',
        'Your profile',
        'Settings and Help',
        'Take a tour any time',
      ]);
      expect(steps.last.$2, '9 of 9');
      expect(key('new-calculator'), findsNothing);
      expect(key('profile-menu-Help'), findsNothing);
      expect(session.hideAmounts, hidden);
      expect(session.toursSeen, {appTourId});
      expect(tester.takeException(), isNull);
    });

    // 1.0 milestone 5: the app tour shows my own screens, so Hide amounts
    // keeps hiding them, and New and the profile still open.
    for (final android in [true, false]) {
      (android ? androidTest : windowsTest)(
        'with Hide amounts on, every step is there and amounts stay hidden '
        '(${android ? 'a phone' : 'Windows'})',
        (tester) async {
          final session = PrototypeSession()
            ..select(OverviewScenario.local)
            ..hideAmounts = true;
          await pumpApp(
            tester,
            size: android ? const Size(360, 780) : const Size(1440, 900),
            frame: !android,
            session: session,
          );
          await startAppTourFromButton(tester);
          final steps = await walk(
            tester,
            at: (_) async => expect(find.textContaining('₱'), findsNothing),
          );
          expect(steps, hasLength(9));
          expect(steps.last.$2, '9 of 9');
          expect(session.hideAmounts, isTrue);
          expect(tester.takeException(), isNull);
        },
      );
    }

    androidTest('a section turned off is left out of the first step', (
      tester,
    ) async {
      final session = PrototypeSession()..show = {'groups', hideDebts};
      await pumpApp(tester, session: session);
      final nav = shellOf(tester);
      expect(nav.shown, isNot(contains(AppDestination.debts)));
      await startAppTourFromButton(tester);
      final body = card(tester)!.step.body;
      expect(body, isNot(contains('Debts')));
      expect(body, startsWith('Money has your accounts and spending'));
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
    });

    windowsTest('Groups-only gets its own words', (tester) async {
      final session = PrototypeSession()..show = {'groups', ...groupsOnlyKeys};
      await pumpApp(
        tester,
        size: const Size(1440, 900),
        frame: true,
        session: session,
      );
      await startAppTourFromButton(tester);
      final bodies = <String, String>{};
      await walk(tester, at: (step) async => bodies[step.title] = step.body);
      expect(
        bodies['Your sections'],
        'Overview sums up where things stand, Groups has bills you share, and '
        'History everything you’ve logged.',
      );
      expect(bodies['New'], startsWith('Split a bill or add a shared expense'));
      expect(bodies['What’s in New'], startsWith('Split a bill, add a shared'));
    });
  });

  group('Want a quick look around?', () {
    androidTest('asked once for a new profile; Show me starts the tour', (
      tester,
    ) async {
      final session = await pumpApp(tester);
      expect(find.text('Want a quick look around?'), findsNothing);
      session.askAboutTour();
      await tester.pumpAndSettle();
      expect(find.text('Want a quick look around?'), findsOneWidget);
      // Asked is saved as soon as it shows.
      expect(session.tourSeen(tourAskedMark), isTrue);
      await tester.tap(find.text('Show me'));
      await tester.pumpAndSettle();
      expect(card(tester)!.step.title, 'Your sections');
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      // Money offers its own tour as the app tour ends (milestone 3).
      expect(find.text('New to Money?'), findsOneWidget);
      // Never again.
      session.askAboutTour();
      await tester.pumpAndSettle();
      expect(find.text('Want a quick look around?'), findsNothing);
      expect(session.toursSeen, {tourAskedMark, appTourId, 'money'});
    });

    windowsTest('Not now doesn\'t ask again or start anything', (tester) async {
      final session = await pumpApp(
        tester,
        size: const Size(1440, 900),
        frame: true,
      );
      session.askAboutTour();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
      expect(card(tester), isNull);
      // The Overview offers its own tour instead (milestone 3).
      expect(find.text('New to the Overview?'), findsOneWidget);
      expect(session.toursSeen, {tourAskedMark, 'overview'});
      expect(session.offerTour, isFalse);
    });

    androidTest('never over What\'s new or a page: it waits until it closes', (
      tester,
    ) async {
      final session = await pumpApp(tester);
      final root = tester.state<NavigatorState>(find.byType(Navigator).first);
      // What's new, or Connect to Google, over the shell.
      root.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Over the shell')),
        ),
      );
      await tester.pumpAndSettle();
      session.askAboutTour();
      await tester.pumpAndSettle();
      expect(find.text('Want a quick look around?'), findsNothing);
      root.pop();
      await tester.pumpAndSettle();
      expect(find.text('Want a quick look around?'), findsOneWidget);
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
    });
  });

  // 1.0 milestone 5: the menu stayed open to the end, over the last step's
  // button.
  windowsTest('with the arrow keys the New menu closes past its step, and '
      'on the way back', (tester) async {
    await pumpApp(tester, size: const Size(1440, 900), frame: true);
    await startAppTourFromButton(tester);
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    final open = <String, bool>{};
    for (var i = 0; i < 12 && card(tester) != null; i++) {
      final title = card(tester)!.step.title;
      open[title] = AppMenuAnchor.anyOpen.value;
      if (title == 'What\u2019s in New') {
        await press(LogicalKeyboardKey.arrowLeft);
        expect(card(tester)!.step.title, 'New');
        expect(AppMenuAnchor.anyOpen.value, isFalse);
        await press(LogicalKeyboardKey.arrowRight);
        expect(card(tester)!.step.title, title);
      }
      await press(LogicalKeyboardKey.arrowRight);
    }
    expect(open.length, 9);
    expect(open.keys.where((t) => open[t]!), ['What\u2019s in New']);
  });

  group('Help\'s Take the tour again', () {
    windowsTest('Windows: Settings closes and the tour starts on the section', (
      tester,
    ) async {
      final session = await pumpApp(
        tester,
        size: const Size(1440, 900),
        frame: true,
      );
      await tester.tap(find.text('Help').last);
      await tester.pumpAndSettle();
      expect(find.byType(ProfileUtilities), findsOneWidget);
      await tester.tap(key('help-take-tour'));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileUtilities), findsNothing);
      expect(shellOf(tester).hasPages, isFalse);
      expect(card(tester)!.step.title, 'Your sections');
      expect((await walk(tester)).length, 9);
      expect(session.tourSeen(appTourId), isTrue);
    });

    androidTest('a phone: Help from the profile sheet, then the tour', (
      tester,
    ) async {
      await pumpApp(tester);
      await tester.tap(key('shell-profile'));
      await tester.pumpAndSettle();
      await tester.tap(key('profile-menu-Help'));
      await tester.pumpAndSettle();
      expect(key('help-take-tour'), findsOneWidget);
      await tester.tap(key('help-take-tour'));
      await tester.pumpAndSettle();
      expect(shellOf(tester).hasPages, isFalse);
      expect(card(tester)!.step.title, 'Your sections');
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
    });
  });
}
