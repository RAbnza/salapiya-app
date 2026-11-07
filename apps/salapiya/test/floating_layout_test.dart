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
        final scroll = find.byKey(const PageStorageKey('destination-overview'));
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
        }
        final controller = tester
            .widget<SingleChildScrollView>(scroll)
            .controller!;
        controller.jumpTo(controller.position.maxScrollExtent);
        await tester.pumpAndSettle();
        if (dockRect != null) expect(tester.getRect(dock), dockRect);
        expect(
          tester.getBottomLeft(find.textContaining('Tala logged')).dy,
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
    testWidgets('landscape puts the dock and + in one centred row: ${scale}x', (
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
      final dock = tester.getRect(
        find.byKey(const ValueKey('floating-dock-surface')),
      );
      final add = tester.getRect(find.byKey(const ValueKey('shell-new')));
      // One row: the + after the dock, centred on its height.
      expect(add.left, greaterThan(dock.right));
      expect(add.center.dy, moreOrLessEquals(dock.center.dy, epsilon: 0.5));
      // Centred together on the window.
      final row = dock.expandToInclude(add);
      expect(row.center.dx, moreOrLessEquals(892 / 2, epsilon: 0.5));
      // The last item still ends above them.
      final scroll = find.byKey(const PageStorageKey('destination-overview'));
      final controller = tester
          .widget<SingleChildScrollView>(scroll)
          .controller!;
      controller.jumpTo(controller.position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(
        tester.getBottomLeft(find.textContaining('Tala logged')).dy,
        lessThan(row.top),
      );

      // Portrait keeps the + above the dock, at its end.
      tester.view.physicalSize = const Size(412, 892);
      await tester.pumpAndSettle();
      final tall = tester.getRect(
        find.byKey(const ValueKey('floating-dock-surface')),
      );
      final tallAdd = tester.getRect(find.byKey(const ValueKey('shell-new')));
      expect(tallAdd.bottom, lessThan(tall.top));
      expect(tallAdd.right, moreOrLessEquals(tall.right, epsilon: 0.5));
      expect(tester.takeException(), isNull);
      debugDefaultTargetPlatformOverride = null;
    });
  }
}
