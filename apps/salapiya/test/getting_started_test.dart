import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/app/getting_started.dart';
import 'package:salapiya/app/overview_dashboard.dart';
import 'package:salapiya/design_system/kit/kit.dart';
import 'package:salapiya/design_system/theme.dart';
import 'package:salapiya/prototype/scenarios.dart';

GettingStarted state({
  String? saved = 'open',
  bool skipped = false,
  bool complete = true,
  bool account = false,
  bool expense = false,
  bool debt = false,
  bool debtStep = true,
}) => GettingStarted(
  saved: saved,
  skipped: skipped,
  complete: complete,
  account: account,
  expense: expense,
  debt: debt,
  debtStep: debtStep,
);

void main() {
  group('when it shows', () {
    test('a new profile sees it until every step is done', () {
      expect(state().shows, isTrue);
      expect(state(account: true).shows, isTrue);
      expect(state(account: true, expense: true).shows, isTrue);
      expect(state(account: true, expense: true, debt: true).shows, isFalse);
      expect(state(account: true, expense: true, debt: true).finished, isTrue);
    });

    test('skipping the debt step finishes it', () {
      final s = state(account: true, expense: true, skipped: true);
      expect(s.finished, isTrue);
      expect(s.shows, isFalse);
    });

    test('without Debts and loans there are two steps', () {
      final s = state(account: true, expense: true, debtStep: false);
      expect(s.steps, hasLength(2));
      expect(s.finished, isTrue);
      expect(state(debtStep: false).steps.map((s) => s.action), [
        'Add account',
        'Log expense',
      ]);
    });

    test('a profile from before sees it only while it has no account', () {
      expect(state(saved: null).shows, isTrue);
      expect(state(saved: null, account: true).shows, isFalse);
    });

    test('dismissed or done, it stays away', () {
      expect(state(saved: 'dismissed').shows, isFalse);
      expect(state(saved: 'done').shows, isFalse);
    });

    test('an unfinished first download hides it: the counts aren’t in', () {
      expect(state(complete: false).shows, isFalse);
    });

    test('ticks follow the counts', () {
      final s = state(account: true);
      expect([for (final step in s.steps) step.done], [true, false, false]);
    });
  });

  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    TargetPlatform platform = TargetPlatform.android,
    double width = 360,
    double text = 1,
    Brightness brightness = Brightness.light,
  }) async {
    tester.view.physicalSize = Size(width, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        themeAnimationDuration: Duration.zero,
        theme: SalapiyaTheme.build(brightness, platform: platform),
        home: MediaQuery(
          data: MediaQueryData(
            size: Size(width, 2400),
            textScaler: TextScaler.linear(text),
          ),
          child: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(Space.lg),
              child: child,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  group('the card', () {
    testWidgets('only the next step has its button, and Skip is on step 3', (
      tester,
    ) async {
      final pressed = <String>[];
      var skipped = 0;
      Widget card(GettingStarted s) => GettingStartedCard(
        state: s,
        onStep: pressed.add,
        onSkip: () => skipped++,
        onDismiss: () {},
      );
      await pump(tester, card(state()));
      expect(find.text('Three small steps.'), findsOneWidget);
      expect(find.byKey(const ValueKey('start-Add account')), findsOneWidget);
      expect(find.byKey(const ValueKey('start-Log expense')), findsNothing);
      expect(find.byKey(const ValueKey('start-skip')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('start-Add account')));
      expect(pressed, ['Add account']);

      await pump(tester, card(state(account: true)));
      expect(
        find.byKey(const ValueKey('start-done-Add account')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('start-Add account')), findsNothing);
      expect(find.byKey(const ValueKey('start-Log expense')), findsOneWidget);

      await pump(tester, card(state(account: true, expense: true)));
      expect(find.byKey(const ValueKey('start-Add a debt')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('start-skip')));
      expect(skipped, 1);
    });

    testWidgets('it fits a phone at 200% text, dark and light', (tester) async {
      for (final brightness in Brightness.values) {
        await pump(
          tester,
          GettingStartedCard(
            state: state(account: true),
            onStep: (_) {},
            onSkip: () {},
            onDismiss: () {},
          ),
          text: 2,
          brightness: brightness,
        );
        expect(tester.takeException(), isNull);
      }
    });
  });

  group('on the Overview', () {
    Widget overview(PrototypeSession session, List<String> opened) =>
        OverviewDashboard(
          key: UniqueKey(),
          session: session,
          open: (_) {},
          onNew: opened.add,
        );

    testWidgets('a profile with no account gets the card, not ₱0.00 tiles', (
      tester,
    ) async {
      final session = PrototypeSession()..select(OverviewScenario.empty);
      addTearDown(session.dispose);
      final opened = <String>[];
      for (final (platform, width) in [
        (TargetPlatform.android, 360.0),
        (TargetPlatform.windows, 1440.0),
        (TargetPlatform.windows, 720.0),
      ]) {
        await pump(
          tester,
          overview(session, opened),
          platform: platform,
          width: width,
        );
        expect(find.byKey(const ValueKey('overview-start')), findsOneWidget);
        expect(find.byType(KpiTile), findsNothing);
        expect(find.textContaining('₱0.00'), findsNothing);
        // What you chose sits beside it on a wide window only.
        expect(
          find.byKey(const ValueKey('overview-chose')),
          platform == TargetPlatform.windows ? findsOneWidget : findsNothing,
        );
        expect(tester.takeException(), isNull);
      }
      await tester.tap(find.byKey(const ValueKey('start-Add account')));
      expect(opened, ['Add account']);
    });

    testWidgets('dismissed with no account, Summary is one card', (
      tester,
    ) async {
      final session = PrototypeSession()..select(OverviewScenario.empty);
      addTearDown(session.dispose);
      await pump(tester, overview(session, []));
      await tester.tap(find.byKey(const ValueKey('start-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('start-dismiss')));
      await tester.pumpAndSettle();
      expect(session.started, 'dismissed');
      expect(find.byKey(const ValueKey('overview-start')), findsNothing);
      expect(find.text('No accounts yet'), findsOneWidget);
      expect(find.byType(KpiTile), findsNothing);
    });

    testWidgets('a profile with records from before never sees it', (
      tester,
    ) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      await pump(
        tester,
        overview(session, []),
        platform: TargetPlatform.windows,
        width: 1440,
      );
      expect(find.byKey(const ValueKey('overview-start')), findsNothing);
      expect(find.byType(KpiTile), findsNWidgets(4));
    });

    testWidgets('a started profile keeps the card above its tiles, then it '
        'marks itself done', (tester) async {
      final session = PrototypeSession()..started = 'open';
      addTearDown(session.dispose);
      await pump(tester, overview(session, []));
      // The demo sample has accounts, spending and debts: all three done.
      await tester.pump();
      expect(session.started, 'done');
      expect(find.byKey(const ValueKey('overview-start')), findsNothing);
    });

    testWidgets('an unfinished first download shows no card', (tester) async {
      final session = PrototypeSession()..select(OverviewScenario.incomplete);
      addTearDown(session.dispose);
      await pump(tester, overview(session, []));
      expect(find.byKey(const ValueKey('overview-start')), findsNothing);
    });
  });

  group('nothing to compare', () {
    test('no change line without an earlier amount', () {
      expect(
        ChangeLine.between(
          BigInt.zero,
          BigInt.zero,
          versus: 'since 31 Oct',
          meaning: ChangeMeaning.riseIsGood,
        ),
        isNull,
      );
      expect(
        ChangeLine.between(
          BigInt.from(500),
          BigInt.zero,
          versus: 'since 31 Oct',
          meaning: ChangeMeaning.riseIsGood,
        ),
        isNull,
      );
      expect(
        ChangeLine.between(
          BigInt.from(150),
          BigInt.from(100),
          versus: 'since 31 Oct',
          meaning: ChangeMeaning.riseIsGood,
        )?.basisPoints,
        5000,
      );
    });

    testWidgets('a tile draws no sparkline of zeros', (tester) async {
      await pump(
        tester,
        KpiTile(
          icon: Icons.account_balance_wallet_outlined,
          label: 'Available money',
          value: const MoneyAmount('₱0.00', size: MoneySize.tile),
          spark: [BigInt.zero, BigInt.zero, BigInt.zero],
        ),
      );
      expect(find.byType(Sparkline), findsNothing);
      await pump(
        tester,
        KpiTile(
          icon: Icons.account_balance_wallet_outlined,
          label: 'Available money',
          value: const MoneyAmount('₱5.00', size: MoneySize.tile),
          spark: [BigInt.zero, BigInt.from(500)],
        ),
      );
      expect(find.byType(Sparkline), findsOneWidget);
    });
  });
}
