import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/app.dart';
import 'package:salapiya/app/overview_dashboard.dart';
import 'package:salapiya/app/overview_controls.dart';
import 'package:salapiya/design_system/kit/kit.dart';
import 'package:salapiya/prototype/activity.dart';
import 'package:salapiya/prototype/fixtures.dart';
import 'package:salapiya/prototype/scenarios.dart';

import 'shell_journey.dart';

void main() {
  // The Overview is Windows only since 0.8 (R11): a phone opens on Money.
  testWidgets('demo Overview: tabs and links open their section and return', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 1000);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    // A link moves to its section; the sidebar's Overview row comes back.
    Future<void> back() async {
      await tapVisible(tester, find.byKey(const ValueKey('nav-overview')));
      expect(find.byType(OverviewDashboard), findsOneWidget);
    }

    try {
      await tester.pumpWidget(const SalapiyaApp());
      await tester.pumpAndSettle();
      expect(find.byType(OverviewDashboard), findsOneWidget);
      expect(find.byType(KpiTile), findsNWidgets(4));
      await tapVisible(
        tester,
        find.byKey(const ValueKey(OverviewTab.accounts)),
      );
      expect(find.byType(AccountMiniCard), findsNWidgets(4));
      expect(find.text('₱1,250.00'), findsOneWidget);
      await tapVisible(tester, find.text('Cash wallet'));
      expect(find.byType(OverviewDashboard), findsNothing);
      expect(find.text('Accounts'), findsWidgets);
      await back();
      await tapVisible(
        tester,
        find.byKey(const ValueKey(OverviewTab.spending)),
      );
      expect(find.text('Top category'), findsOneWidget);
      await tapVisible(tester, find.text('View report'));
      expect(find.text('Reports'), findsWidgets);
      await back();
      await tapVisible(tester, find.byKey(const ValueKey(OverviewTab.debts)));
      await tapVisible(tester, find.text('View debts'));
      expect(find.byType(OverviewDashboard), findsNothing);
      await back();
      expect(tester.takeException(), isNull);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  test('synthetic weekly activity reconciles to liquid balances exactly', () {
    expect(DemoActivity.incoming, BigInt.from(1800000));
    expect(DemoActivity.outgoing, BigInt.from(474600));
    expect(DemoActivity.opening, BigInt.from(1604675));
    expect(
      DemoActivity.opening + DemoActivity.incoming - DemoActivity.outgoing,
      DemoMoney.liquid,
    );
    expect(
      DemoActivity.categories.fold(
        BigInt.zero,
        (sum, name) => sum + DemoActivity.categoryTotal(name),
      ),
      DemoActivity.outgoing,
    );
    expect(
      [for (var d = 15; d <= 21; d++) DemoActivity.spentOn(d)]
          .reduce((a, b) => a + b),
      DemoActivity.outgoing,
    );
  });

  testWidgets('demo Overview: hidden amounts and an incomplete download', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 1000);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = PrototypeSession();
    await tester.pumpWidget(SalapiyaApp(session: session));
    await tester.pumpAndSettle();
    expect(find.text('₱29,300.75'), findsOneWidget);
    session.togglePrivacy();
    await tester.pumpAndSettle();
    expect(find.text('₱29,300.75'), findsNothing);
    expect(find.text('Amounts hidden'), findsWidgets);
    session.togglePrivacy();
    session.select(OverviewScenario.incomplete);
    await tester.pumpAndSettle();
    expect(
      find.text('Still getting your records from your other device'),
      findsOneWidget,
    );
    expect(find.text('₱29,300.75'), findsNothing);
    session.select(OverviewScenario.pending);
    await tester.pumpAndSettle();
    expect(find.textContaining('₱29,115.25'), findsOneWidget);
    expect(tester.takeException(), isNull);
    debugDefaultTargetPlatformOverride = null;
  });
}
