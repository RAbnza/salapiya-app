import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/app/overview_data.dart';
import 'package:salapiya/design_system/cue.dart';
import 'package:salapiya/design_system/kit/kit.dart';
import 'package:salapiya/design_system/kit/review.dart' show FormStatus;
import 'package:salapiya/design_system/theme.dart';
import 'package:salapiya/features/finance/presentation/financial_widgets.dart';
import 'package:salapiya/finance/debt_data.dart';
import 'package:salapiya/finance/finance_screen.dart';
import 'package:salapiya/local/finance_domain.dart' show civilToday;
import 'package:salapiya/local/local_finance_controller.dart';

import 'local_money_journey.dart' show localSettle, localTap;
import 'local_test_support.dart';
import 'motion_test.dart' show RecordedCues, harness;
import 'p1_widgets_test.dart' show closeWithWidgetClock;

// The Debt paid off moment (0.9 plan §10, milestone 7): it plays in the
// Saved card of the save that pays a debt off, once per debt on this
// device; a tap skips it; with reduced motion it's still. Its cue replaces
// the Saved one.

String _offset(int days) =>
    DateTime.parse('${civilToday()}T00:00:00Z')
        .add(Duration(days: days))
        .toIso8601String()
        .substring(0, 10);

void main() {
  late RecordedCues cues;
  setUp(() {
    cues = RecordedCues();
    Cue.output = cues;
    MyChange.reset();
  });
  tearDown(() => Cue.output = SystemCueOutput());

  group('The moment', () {
    Widget card({bool reduced = false}) => harness(
      const SizedBox(
        width: 400,
        child: FormStatus(
          title: 'Paid off',
          message: 'GLoan · nothing left to pay',
          tone: NoticeTone.success,
          paidOff: true,
        ),
      ),
      reduced: reduced,
    );

    bool bursting(WidgetTester tester) => tester.binding.hasScheduledFrame;

    testWidgets('the tick lands with the paid-off cue, not the saved one', (
      tester,
    ) async {
      await tester.pumpWidget(card());
      expect(find.text('Paid off'), findsOneWidget);
      expect(find.text('GLoan · nothing left to pay'), findsOneWidget);
      await tester.pump(Motion.quick);
      expect(cues.played, isEmpty);
      await tester.pump(Motion.tick);
      expect(cues.played, [CueSound.paidOff]);
      await tester.pump(Motion.moment);
      await tester.pump(Motion.short);
      expect(cues.played, [CueSound.paidOff]);
      expect(cues.haptics, [CueHaptic.heavy, CueHaptic.success]);
      expect(bursting(tester), isFalse);
    });

    testWidgets('a tap skips to the still end and plays the cue once', (
      tester,
    ) async {
      await tester.pumpWidget(card());
      await tester.pump(Motion.quick);
      await tester.tap(find.byKey(const ValueKey('form-status-paid-off')));
      await tester.pump();
      expect(cues.played, [CueSound.paidOff]);
      await tester.pump();
      expect(bursting(tester), isFalse);
      await tester.pump(Motion.moment);
      expect(cues.played, [CueSound.paidOff]);
    });

    testWidgets('with reduced motion it’s still, and the cue plays at once', (
      tester,
    ) async {
      await tester.pumpWidget(card(reduced: true));
      await tester.pump();
      expect(cues.played, [CueSound.paidOff]);
      expect(find.text('Paid off'), findsOneWidget);
      expect(bursting(tester), isFalse);
      // The success haptic follows the heavy one.
      await tester.pump(Motion.short);
      expect(cues.haptics, [CueHaptic.heavy, CueHaptic.success]);
    });

    testWidgets('with Sounds off it’s silent', (tester) async {
      await tester.pumpWidget(
        harness(
          const FormStatus(
            title: 'Paid off',
            message: 'GLoan',
            tone: NoticeTone.success,
            paidOff: true,
          ),
          sounds: false,
          vibration: false,
        ),
      );
      await tester.pump(Motion.moment);
      await tester.pump(Motion.short);
      expect(cues.played, isEmpty);
      expect(cues.haptics, isEmpty);
    });
  });

  group('When it plays', () {
    /// A profile with an account and one debt of two payments.
    Future<(LocalFixture, LocalFinancialController)> open(
      WidgetTester tester,
    ) async {
      final f = (await tester.runAsync(LocalFixture.open))!;
      late LocalFinancialController controller;
      await tester.runAsync(() async {
        await f.account('Wallet', '5000.00');
        final debt = await f.post('debtImport', {
          'name': 'Phone loan',
          'lender': 'Lender',
          'debtType': 'installment_loan',
          'amount': '1000.00',
          'principal': '',
        });
        await f.post('debtSchedule', {
          'name': 'Phone schedule',
          'debt': debt,
          'schedule': 'one,${_offset(2)},400.00\ntwo,${_offset(32)},600.00',
          'verified': 'true',
          'reference': 'Letter',
        });
        controller = LocalFinancialController(
          f.store,
          await f.store.snapshot(),
        );
      });
      return (f, controller);
    }

    Widget app(LocalFinancialController c) => MaterialApp(
      themeAnimationDuration: Duration.zero,
      theme: SalapiyaTheme.build(
        Brightness.light,
        platform: TargetPlatform.windows,
      ),
      home: FinancialEnvironment(
        production: true,
        child: NativeFinanceEditor(
          controller: c,
          operation: 'debtPayment',
          title: 'Log a debt payment',
          initial: debtPaymentInitial(
            overviewDebtProgress(c.snapshot, civilToday()).single,
          ),
        ),
      ),
    );

    Finder submit() => find.byKey(const ValueKey('native-submit'));
    final moment = find.byKey(const ValueKey('form-status-paid-off'));

    /// Logs the next payment the debt proposes, through review to Saved.
    Future<void> pay(WidgetTester tester, LocalFinancialController c) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(app(c));
      await localSettle(tester);
      await localTap(tester, submit());
      await localTap(tester, submit());
      await tester.pump(Motion.moment);
      await tester.pump(Motion.short);
    }

    Future<void> close(
      WidgetTester tester,
      LocalFixture f,
      LocalFinancialController c,
    ) async {
      await tester.pumpWidget(const SizedBox.shrink());
      c.dispose();
      await closeWithWidgetClock(tester, f.close);
    }

    void sized(WidgetTester tester) {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    String debtId(LocalFinancialController c) =>
        overviewDebtProgress(c.snapshot, civilToday()).single.debt.actionId;

    testWidgets('the payment that clears a debt plays it, once', (
      tester,
    ) async {
      sized(tester);
      final (f, c) = await open(tester);
      var shown = 0;
      c.onPaidOffShown = () => shown++;
      try {
        await pay(tester, c);
        expect(moment, findsNothing);
        expect(cues.played, [CueSound.success]);
        expect(c.paidOffShown, isEmpty);
        cues.played.clear();
        await pay(tester, c);
        expect(moment, findsOneWidget);
        expect(find.text('Paid off'), findsOneWidget);
        expect(
          find.textContaining('Phone loan · nothing left to pay'),
          findsOneWidget,
        );
        expect(cues.played, [CueSound.paidOff]);
        // Saved with the profile's preferences, so it never plays again
        // for this debt here.
        expect(c.paidOffShown, {debtId(c)});
        expect(shown, 1);
      } finally {
        await close(tester, f, c);
      }
    });

    testWidgets('a debt it already played for gets the plain Saved card', (
      tester,
    ) async {
      sized(tester);
      final (f, c) = await open(tester);
      try {
        c.paidOffShown.add(debtId(c));
        await pay(tester, c);
        await pay(tester, c);
        expect(moment, findsNothing);
        expect(find.text('Paid off'), findsNothing);
        expect(cues.played, [CueSound.success, CueSound.success]);
      } finally {
        await close(tester, f, c);
      }
    });
  });

  test('the shown set keeps the newest 500', () async {
    final f = await LocalFixture.open();
    final c = LocalFinancialController(f.store, await f.store.snapshot());
    var saves = 0;
    c.onPaidOffShown = () => saves++;
    for (var i = 0; i < 502; i++) {
      c.markPaidOffShown('debt-$i');
    }
    expect(c.paidOffShown.length, 500);
    expect(c.paidOffShown.contains('debt-0'), isFalse);
    expect(c.paidOffShown.contains('debt-501'), isTrue);
    expect(saves, 502);
    c.dispose();
    await f.close();
  });
}
