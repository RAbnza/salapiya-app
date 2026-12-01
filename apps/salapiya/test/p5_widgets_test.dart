import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/app.dart';
import 'package:salapiya/gallery/settings.dart';
import 'package:salapiya/local/local_profiles.dart';
import 'package:salapiya/local/local_runtime.dart';
import 'package:salapiya/life/career_pages.dart';
import 'package:salapiya/life/life_controller.dart';
import 'package:salapiya/life/life_domain.dart';
import 'package:salapiya/features/life/application/life_controller.dart';

import 'local_test_support.dart';
import 'local_money_journey.dart' show localSettle, localTap;
import 'p1_widgets_test.dart' show closeWithWidgetClock;

void main() {
  for (final mobile in [false, true]) {
    testWidgets(
      'P5 ${mobile ? 'Android' : 'Windows'} production Life navigation, labels, themes and large text remain usable',
      (tester) async {
        debugDefaultTargetPlatformOverride = mobile
            ? TargetPlatform.android
            : TargetPlatform.windows;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        tester.view.physicalSize = mobile
            ? const Size(412, 900)
            : const Size(1000, 850);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final fixture = (await tester.runAsync(LocalFixture.open))!,
            settings = GallerySettings()
              ..textScale = 2
              ..reduceMotion = true;
        final runtime = LocalRuntime(
          LocalProfiles(fixture.directory, MemoryProfileVault()),
          settings,
        );
        final semantics = tester.ensureSemantics();
        try {
          await tester.runAsync(() async {
            await runtime.activate(fixture.store);
            final c = runtime.session!.life as DurableLifeController;
            await c.saveEntry(LifeKind.task, {
              'title': 'A durable accessible task',
              'due': '',
              'status': 'Not started',
            });
            await c.saveApplication({
              'company': 'Synthetic salary employer',
              'position': 'Private role',
              'stage': 'Saved',
              'stageDate': LifeTime.today(),
              'salaryMin': '12345.67',
            });
            runtime.session!.togglePrivacy();
            settings.textScale = 2;
            settings.reduceMotion = true;
            settings.themeMode = mobile ? ThemeMode.dark : ThemeMode.light;
          });
          await tester.pumpWidget(
            SalapiyaApp(session: runtime.session, settings: settings),
          );
          await localSettle(tester);
          await localTap(tester, find.byKey(const ValueKey('nav-life')));
          await localTap(tester, find.text('Tasks').first);
          expect(find.text('A durable accessible task'), findsWidgets);
          expect(find.textContaining('View state:'), findsNothing);
          expect(find.text('Simulated outcome'), findsNothing);
          expect(
            find.bySemanticsLabel('Complete task A durable accessible task'),
            findsWidgets,
          );
          expect(tester.takeException(), isNull);
          // A phone's tabs scroll sideways (24 November): bring Career in.
          await tester.ensureVisible(find.text('Career').first);
          await localTap(tester, find.text('Career').first);
          await localTap(tester, find.text('Synthetic salary employer'));
          // A phone folds About this application into Details (11).
          if (mobile) {
            await localTap(
              tester,
              find.byKey(const ValueKey('life-application-details')),
            );
          }
          expect(find.text('12345.67'), findsNothing);
          expect(find.text('Amount hidden'), findsWidgets);
          await tester.runAsync(() async {
            runtime.session!.togglePrivacy();
          });
          await localSettle(tester);
          expect(find.text('From ₱12,345.67 a month'), findsWidgets);
          Navigator.of(tester.element(find.byType(LifeApplicationPage))).pop();
          await localSettle(tester);
          await localTap(tester, find.text('Calendar').first);
          expect(find.text('Demo today'), findsNothing);
          expect(tester.takeException(), isNull);
          await localTap(tester, find.byTooltip('Calendar options'));
          await localTap(tester, find.text('Preferences & help'));
          // Which tabs Life shows moved to Settings › General › What to show.
          expect(find.text('Show in Life'), findsNothing);
          expect(find.text('Show on Calendar'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
          await localSettle(tester);
        } finally {
          debugDefaultTargetPlatformOverride = null;
          semantics.dispose();
          await closeWithWidgetClock(tester, runtime.close);
          runtime.dispose();
          settings.dispose();
          await closeWithWidgetClock(tester, fixture.close);
        }
      },
    );
  }
}
