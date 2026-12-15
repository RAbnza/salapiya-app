import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/app.dart';
import 'package:salapiya/app/shell.dart' show NewItem;
import 'package:salapiya/design_system/kit/kit.dart';
import 'package:salapiya/gallery/settings.dart';
import 'package:salapiya/life/life_forms.dart';
import 'package:salapiya/prototype/scenarios.dart';
import 'package:salapiya/app/shell_navigation.dart';

import 'shell_journey.dart';

void main() {
  for (final platform in [TargetPlatform.windows, TargetPlatform.android]) {
    testWidgets('D2 acceptance journey $platform', (tester) async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = platform == TargetPlatform.windows
          ? const Size(1440, 900)
          : const Size(412, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await shellJourney(tester);
      debugDefaultTargetPlatformOverride = null;
    });
    testWidgets(
      'adaptive shell $platform, themes, scale and resize retention',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final settings = GallerySettings();
        await tester.pumpWidget(SalapiyaApp(settings: settings));
        // Android opens on Money, whose New has no Add task; Life's does.
        final android = platform == TargetPlatform.android;
        if (android) {
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey('nav-life')));
          await tester.pumpAndSettle();
        }
        for (final size in [
          const Size(320, 568),
          const Size(800, 360),
          const Size(640, 480),
          const Size(900, 600),
          const Size(1280, 800),
          const Size(1440, 900),
        ]) {
          tester.view.physicalSize = size;
          for (final scale in [1.0, 1.5, 2.0]) {
            for (final theme in [ThemeMode.light, ThemeMode.dark]) {
              settings.change(() {
                settings.textScale = scale;
                settings.themeMode = theme;
                settings.reduceMotion = scale == 2;
                settings.effects = scale != 2;
              });
              await tester.pumpAndSettle();
              expect(
                tester.takeException(),
                isNull,
                reason: '$platform $size $scale $theme',
              );
              await tester.tap(find.byKey(const ValueKey('shell-new')));
              await tester.pumpAndSettle();
              await tapVisible(
                tester,
                android
                    ? find.byKey(const ValueKey('new-Add task'))
                    : find.text('Add task'),
              );
              expect(find.byType(LifeTaskForm), findsOneWidget);
              await tester.binding.handlePopRoute();
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
            }
          }
        }
        debugDefaultTargetPlatformOverride = null;
      },
    );
  }
  test('scenario amounts and transport never imply recipient confirmation', () {
    final session = PrototypeSession();
    session.select(OverviewScenario.pending);
    expect(session.accepted.toString(), '2930075');
    expect(session.projected.toString(), '2911525');
    session.select(OverviewScenario.incomplete);
    expect(session.accepted, isNull);
    session.select(OverviewScenario.empty);
    expect(session.accepted, BigInt.zero);
    session.select(OverviewScenario.current);
    expect(session.receipt.name, 'awaiting');
    session.dispose();
  });
  testWidgets(
    'scroll, nested source return, menu shield and final-item clearance',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(412, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const SalapiyaApp());
      await tester.pumpAndSettle();
      // Android opens on Money (R11).
      final money = find.byKey(const PageStorageKey('destination-money'));
      final controller = tester
          .widget<SingleChildScrollView>(money)
          .controller!;
      controller.jumpTo(controller.position.maxScrollExtent);
      await tester.pumpAndSettle();
      final original = controller.offset;
      final footerTop = tester.getTopLeft(find.byType(ShellBottomBar)).dy;
      // A phone's Money ends on Charts, with Balance folded in it (11).
      final last = find.byKey(const ValueKey('money-charts'));
      expect(tester.getBottomLeft(last).dy, lessThan(footerTop));
      await tester.tap(find.byKey(const ValueKey('nav-life')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('nav-money')));
      await tester.pumpAndSettle();
      expect(controller.offset, original);
      tester.view.physicalSize = const Size(800, 600);
      await tester.pumpAndSettle();
      expect(controller.offset, greaterThan(0));
      final moneyPoint = tester.getCenter(
        find.byKey(const ValueKey('nav-money')),
      );
      await tester.tap(find.byKey(const ValueKey('shell-new')));
      await tester.pumpAndSettle();
      await tester.tapAt(moneyPoint);
      await tester.pumpAndSettle();
      // A phone's Money says it twice: its tile and its accent card's title.
      expect(find.text('Available money'), findsWidgets);
      expect(newItem('Log expense'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('New offers Log a card payment in Money only', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = PrototypeSession();
    addTearDown(session.dispose);
    await tester.pumpWidget(SalapiyaApp(session: session));
    await tester.pumpAndSettle();
    // Android opens on Money; Debts' New has the debt payment and no card's.
    await tester.tap(find.byKey(const ValueKey('nav-debts')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('shell-new')));
    await tester.pumpAndSettle();
    expect(find.text('Log a debt payment'), findsWidgets);
    expect(find.text('Log a card payment'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nav-money')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('shell-new')));
    await tester.pumpAndSettle();
    // Money's long list waits under More. It opens in place, so it has no
    // chevron (0.9, 9.7).
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('new-more')),
        matching: find.byIcon(Icons.chevron_right),
      ),
      findsNothing,
    );
    await tester.tap(find.byKey(const ValueKey('new-more')));
    await tester.pumpAndSettle();
    expect(find.text('Log a card payment'), findsOneWidget);
  });

  testWidgets(
    'utilities, all scenarios, enlarged text and keyboard-safe task',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final settings = GallerySettings()..textScale = 2;
      final session = PrototypeSession();
      await tester.pumpWidget(
        SalapiyaApp(settings: settings, session: session),
      );
      await tester.pumpAndSettle();
      await openProfile(tester);
      for (final scenario in OverviewScenario.values) {
        session.select(scenario);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      await tapVisible(tester, find.text('First-run preview'));
      await tapVisible(tester, find.text('Get started'));
      // Restore is under "I've used Salapiya before" (First steps, 0.8).
      await tapVisible(tester, find.text('I’ve used Salapiya before'));
      await tapVisible(tester, find.text('Restore from backup'));
      expect(find.text('Choose backup file'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      // Add task is Life's; Android opens on Money.
      await tester.tap(find.byKey(const ValueKey('nav-life')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('shell-new')));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byKey(const ValueKey('new-Add task')));
      final taskTitle = find.descendant(
        of: find.byKey(const ValueKey('life-field-title')),
        matching: find.byType(EditableText),
      );
      await tester.ensureVisible(taskTitle);
      await tester.enterText(taskTitle, 'Review the weekly plan');
      FocusManager.instance.primaryFocus?.unfocus();
      tester.view.viewInsets = const FakeViewPadding(bottom: 220);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      final submit = find.byKey(const ValueKey('life-submit'));
      await tapVisible(tester, submit);
      expect(find.byType(LifeTaskForm), findsOneWidget);
      await tester.ensureVisible(submit);
      expect(tester.getBottomLeft(submit).dy, lessThanOrEqualTo(348));
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('every destination stays reachable at narrow 200% text', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      SalapiyaApp(settings: GallerySettings()..textScale = 2),
    );
    await tester.pumpAndSettle();
    for (final destination in AppDestination.values) {
      // Android has no Overview (R11).
      if (destination == AppDestination.overview) continue;
      // The dock keeps every icon (labels hidden) at narrow 200% text.
      await tester.tap(find.byKey(ValueKey('nav-${destination.name}')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: destination.label);
      await tester.tap(find.byKey(const ValueKey('shell-new')));
      await tester.pumpAndSettle();
      // The sheet's title. Income's change line can say "New" too.
      expect(
        find.descendant(
          of: find.byType(ModalScaffold<NewItem>),
          matching: find.text('New'),
        ),
        findsOneWidget,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
  });

  testWidgets(
    'shell destinations and quick actions have labeled touch targets',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(412, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(const SalapiyaApp());
      await tester.pumpAndSettle();
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      semantics.dispose();
    },
  );
}
