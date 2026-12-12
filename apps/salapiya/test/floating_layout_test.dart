import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/app.dart';
import 'package:salapiya/app/shell_navigation.dart';

void main() {
  for (final platform in [TargetPlatform.windows, TargetPlatform.android]) {
    testWidgets(
      'overlay keeps a full scroll viewport and final-item clearance: $platform',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = platform == TargetPlatform.windows
            ? const Size(1440, 900)
            : const Size(412, 900);
        tester.view.padding = const FakeViewPadding(bottom: 24);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPadding);
        await tester.pumpWidget(const SalapiyaApp());
        await tester.pumpAndSettle();
        // Windows opens on the Overview, Android on Money (R11).
        final android = platform == TargetPlatform.android;
        final scroll = find.byKey(
          PageStorageKey(
            android ? 'destination-money' : 'destination-overview',
          ),
        );
        // A phone's Money ends with Charts, folded (24 November). The
        // Windows Overview's Summary ends with Recent, then the Today,
        // Groups and At home cards that are on (13): the last one shown.
        final last = android
            ? find.byKey(const ValueKey('money-charts'))
            : [
                for (final k in [
                  'overview-home',
                  'overview-groups',
                  'overview-today',
                  'overview-recent',
                ])
                  find.byKey(ValueKey(k)),
              ].firstWhere((f) => f.evaluate().isNotEmpty);
        final dock = find.byKey(const ValueKey('floating-dock-surface'));
        final dockRect = platform == TargetPlatform.android
            ? tester.getRect(dock)
            : null;
        if (platform == TargetPlatform.windows) {
          expect(dock, findsNothing);
          expect(find.byType(ShellSidebar), findsOneWidget);
          // Only the button: a change line also says New early in a month.
          expect(
            find.descendant(
              of: find.byKey(const ValueKey('shell-new')),
              matching: find.text('New'),
            ),
            findsOneWidget,
          );
        } else {
          expect(
            tester.getBottomLeft(scroll).dy,
            greaterThan(dockRect!.bottom),
          );
          expect(dockRect.bottom, lessThanOrEqualTo(900 - 24 - 16));
          // 0.9, §7: nothing shows under the bar. An opaque band, full
          // width, runs from the dock's top to the viewport's bottom.
          final backing = find.byKey(const ValueKey('floating-dock-backing'));
          final band = tester.getRect(backing);
          expect(band.top, dockRect.top);
          expect(band.left, 0);
          expect(band.right, 412);
          expect(band.bottom, tester.getBottomLeft(scroll).dy);
          expect(tester.widget<ColoredBox>(backing).color.a, 1);
        }
        final controller = tester
            .widget<SingleChildScrollView>(scroll)
            .controller!;
        controller.jumpTo(controller.position.maxScrollExtent);
        await tester.pumpAndSettle();
        if (dockRect != null) expect(tester.getRect(dock), dockRect);
        expect(
          tester.getBottomLeft(last).dy,
          lessThan(dockRect?.top ?? tester.getBottomLeft(scroll).dy),
        );
        if (platform == TargetPlatform.android) {
          tester.view.viewInsets = const FakeViewPadding(bottom: 280);
          await tester.pumpAndSettle();
          expect(dock, findsNothing);
          tester.view.resetViewInsets();
          await tester.pumpAndSettle();
          expect(tester.getRect(dock), dockRect);
        }
        expect(tester.takeException(), isNull);
        debugDefaultTargetPlatformOverride = null;
      },
    );
  }

  for (final scale in [1.0, 2.0]) {
    testWidgets('New is the dock’s last slot, centred, both ways: ${scale}x', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(892, 412);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(const SalapiyaApp());
      await tester.pumpAndSettle();
      Future<void> check(double width) async {
        final dock = tester.getRect(
          find.byKey(const ValueKey('floating-dock-surface')),
        );
        final add = tester.getRect(find.byKey(const ValueKey('shell-new')));
        // Inside the dock, at its end: nothing floats over the page (F40).
        expect(add.top, greaterThanOrEqualTo(dock.top));
        expect(add.bottom, lessThanOrEqualTo(dock.bottom));
        expect(add.right, lessThanOrEqualTo(dock.right));
        expect(
          add.left,
          greaterThan(
            tester.getRect(find.byKey(const ValueKey('nav-history'))).right -
                0.5,
          ),
        );
        expect(dock.center.dx, moreOrLessEquals(width / 2, epsilon: 0.5));
        // The last item still ends above it.
        final scroll = find.byKey(const PageStorageKey('destination-money'));
        final controller = tester
            .widget<SingleChildScrollView>(scroll)
            .controller!;
        controller.jumpTo(controller.position.maxScrollExtent);
        await tester.pumpAndSettle();
        expect(
          tester.getBottomLeft(find.byKey(const ValueKey('money-charts'))).dy,
          lessThan(dock.top),
        );
      }

      await check(892);
      tester.view.physicalSize = const Size(412, 892);
      await tester.pumpAndSettle();
      await check(412);
      expect(tester.takeException(), isNull);
      debugDefaultTargetPlatformOverride = null;
    });
  }
}
