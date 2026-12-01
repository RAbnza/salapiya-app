import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/app/overview_dashboard.dart';
import 'package:salapiya/app.dart';
import 'package:salapiya/gallery/settings.dart';
import 'package:salapiya/local/finance_domain.dart';
import 'package:salapiya/local/local_profiles.dart';
import 'package:salapiya/local/local_runtime.dart';

import 'local_test_support.dart';
import 'local_money_journey.dart' show localSettle, localTap;

Future<void> closeWithWidgetClock(
  WidgetTester tester,
  Future<void> Function() work,
) async {
  Future<void>? closing;
  var closed = false;
  await tester.runAsync(() async {
    closing = work().whenComplete(() => closed = true);
  });
  for (var i = 0; i < 200 && !closed; i++) {
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
  }
  expect(
    closed,
    isTrue,
    reason: 'Native cleanup must release its asynchronous leases',
  );
  await tester.runAsync(() => closing!);
}

void main() {
  for (final mobile in [false, true]) {
    testWidgets(
      'P1 ${mobile ? 'Android' : 'Windows'} composition uses committed records and truthful availability',
      (tester) async {
        debugDefaultTargetPlatformOverride = mobile
            ? TargetPlatform.android
            : TargetPlatform.windows;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        tester.view.physicalSize = mobile
            ? const Size(412, 900)
            : const Size(1400, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final f = (await tester.runAsync(LocalFixture.open))!;
        final settings = GallerySettings();
        final runtime = LocalRuntime(
          LocalProfiles(f.directory, MemoryProfileVault()),
          settings,
        );
        try {
          await tester.runAsync(() async {
            final account = await f.account('Real wallet', '150.00');
            await f.post('expense', {
              'name': 'Real receipt',
              'account': account,
              'date': civilToday(),
              'amount': '50.00',
              'category': 'category-food',
            });
            await runtime.activate(f.store);
          });
          await tester.pumpWidget(
            SalapiyaApp(session: runtime.session, settings: settings),
          );
          await localSettle(tester);
          // Windows opens on the Overview; a phone has none and opens on
          // Money (R11).
          expect(
            find.byType(OverviewDashboard),
            mobile ? findsNothing : findsOneWidget,
          );
          expect(find.textContaining('Tala logged'), findsNothing);
          expect(find.textContaining('DEMO ·'), findsNothing);
          expect(runtime.session!.finance.liquid, BigInt.from(10000));
          expect(find.text('Real receipt'), findsOneWidget);
          await tester.tap(find.byKey(const ValueKey('nav-money')));
          await localSettle(tester);
          expect(find.text('Money'), findsWidgets);
          expect(find.text('Real wallet'), findsWidgets);
          await tester.tap(find.byKey(const ValueKey('nav-debts')));
          await localSettle(tester);
          expect(find.text('Debts'), findsWidgets);
          expect(find.text('Home essentials loan'), findsNothing);
          // Both navigation systems stay usable with enlarged text and Midnight.
          await tester.runAsync(() async {
            settings.change(() {
              settings.textScale = 2;
              settings.themeMode = ThemeMode.dark;
            });
            await runtime.flushPreferences();
          });
          await localSettle(tester);
          expect(tester.takeException(), isNull);
          await tester.tap(find.byKey(const ValueKey('nav-money')));
          await localSettle(tester);
          expect(find.text('Money'), findsWidgets);
          expect(tester.takeException(), isNull);
        } finally {
          debugDefaultTargetPlatformOverride = null;
          await tester.pumpWidget(const SizedBox.shrink());
          await localSettle(tester);
          await tester.runAsync(runtime.flushPreferences);
          await closeWithWidgetClock(tester, runtime.close);
          runtime.dispose();
          settings.dispose();
          await closeWithWidgetClock(tester, f.close);
        }
      },
    );
  }
  testWidgets(
    'first-run keeps the three approved choices and no fake connection',
    (tester) async {
      final dir = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('salapiya-p1-welcome-'),
      ))!;
      final settings = GallerySettings();
      final runtime = LocalRuntime(
        LocalProfiles(dir, MemoryProfileVault()),
        settings,
      );
      try {
        await tester.runAsync(runtime.reopen);
        await tester.pumpWidget(
          SalapiyaApp(
            production: true,
            settings: settings,
            localRuntime: runtime,
          ),
        );
        await localSettle(tester);
        expect(find.text('Get started'), findsOneWidget);
        await localTap(tester, find.byKey(const ValueKey('greeting-start')));
        expect(find.byKey(const ValueKey('welcome-local')), findsOneWidget);
        // The other two ways are under "I've used Salapiya before".
        expect(find.text('Continue with Google'), findsNothing);
        await localTap(tester, find.text('I’ve used Salapiya before'));
        expect(find.text('Continue with Google'), findsOneWidget);
        expect(find.text('Restore from backup'), findsOneWidget);
        // This test build can't connect, so the row says so and goes nowhere.
        expect(find.textContaining('can’t connect to Google'), findsOneWidget);
        expect(runtime.session, isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await localSettle(tester);
        await closeWithWidgetClock(tester, runtime.close);
        runtime.dispose();
        settings.dispose();
        await tester.runAsync(() => dir.delete(recursive: true));
      }
    },
  );
}
