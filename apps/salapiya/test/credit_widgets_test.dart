import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/design_system/kit/kit.dart';
import 'package:salapiya/design_system/theme.dart';
import 'package:salapiya/features/finance/contracts/financial_models.dart';
import 'package:salapiya/features/finance/presentation/financial_widgets.dart';
import 'package:salapiya/features/finance/presentation/money_screen.dart';
import 'package:salapiya/finance/credit_data.dart';
import 'package:salapiya/finance/credit_report.dart';
import 'package:salapiya/finance/debt_screen.dart' show NativeDebtsScreen;
import 'package:salapiya/finance/finance_screen.dart';
import 'package:salapiya/finance/money_details.dart'
    show CurrentRecordView, localMoneySource;
import 'package:salapiya/finance/money_cards.dart' show RecordListCard;
import 'package:salapiya/finance/money_data.dart' show moneyActivity;
import 'package:salapiya/finance/money_editor.dart';
import 'package:salapiya/finance/months_offered.dart';
import 'package:salapiya/local/finance_domain.dart';
import 'package:salapiya/local/local_finance_controller.dart';
import 'package:salapiya/prototype/scenarios.dart';
import 'package:salapiya/shared/group_plan_money.dart' show PlanMonth;
import 'package:salapiya/shared/group_tool_forms.dart' show MonthYearField;

import 'local_money_journey.dart' show localSettle, localTap;
import 'local_test_support.dart';
import 'p1_widgets_test.dart' show closeWithWidgetClock;

/// Credit & Installments (0.8, 16.7, R20) on screen: the tab, Add a
/// pay-later account, a purchase's months, Pay ‹month› and the report.
void main() {
  late LocalFixture f;
  late LocalFinancialController c;
  late String bank;
  final today = civilToday();
  final next = PlanMonth.parse(today)!.plus(1);

  Future<void> open(WidgetTester tester, {double width = 1440}) async {
    tester.view.physicalSize = Size(width, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    f = (await tester.runAsync(LocalFixture.open))!;
    await tester.runAsync(() async {
      bank = await f.account('GCash', '20000.00', '2026-01-01');
      c = LocalFinancialController(f.store, await f.store.snapshot());
      await c.reload();
    });
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    c.dispose();
    await closeWithWidgetClock(tester, f.close);
  }

  Future<String> book(
    WidgetTester tester,
    String kind,
    Map<String, String> values,
  ) async {
    late String id;
    await tester.runAsync(() async {
      id = await f.post(kind, values);
      await c.reload();
    });
    return id;
  }

  Future<String> later(WidgetTester tester, [String name = 'SPayLater']) =>
      book(tester, 'creditCard', {
        'name': name,
        'issuer': name,
        'date': '2026-01-01',
        'amount': '0.00',
        'limit': '25000.00',
        'cardKind': 'later',
        'terms': '1,3,6,12',
        'billDay': '5',
      });

  Future<String> buy(
    WidgetTester tester,
    String card,
    String name,
    String price,
    int months,
    String monthly,
  ) => book(tester, 'expense', {
    'name': name,
    'date': today,
    'funding': 'card',
    'card': card,
    'amount': price,
    'postingDate': today,
    'category': 'category-other',
    'months': '$months',
    'monthly': monthly,
    'first': '',
  });

  Widget app(Widget child, TargetPlatform platform) => MaterialApp(
    themeAnimationDuration: Duration.zero,
    theme: SalapiyaTheme.build(Brightness.light, platform: platform),
    home: FinancialEnvironment(production: true, child: child),
  );

  Finder field(String key) => find.byKey(ValueKey('native-$key'));
  Finder picker(String key) => find.byKey(ValueKey('native-select-$key'));
  Finder submit() => find.byKey(const ValueKey('native-submit'));

  Future<void> enter(WidgetTester tester, String key, String value) async {
    final finder = field(key);
    await tester.ensureVisible(finder);
    await tester.pump();
    final widget = tester.widget(finder);
    if (widget is DateField) {
      widget.onChanged!(DateTime.parse(value));
      await tester.pump();
      return;
    }
    tester
        .state<EditableTextState>(
          find.descendant(of: finder, matching: find.byType(EditableText)),
        )
        .updateEditingValue(
          TextEditingValue(
            text: value,
            selection: TextSelection.collapsed(offset: value.length),
          ),
        );
    await tester.pump();
  }

  Future<void> pick(WidgetTester tester, String key, String value) async {
    tester.widget<OptionPicker<String>>(picker(key)).onChanged!(value);
    await tester.pump();
  }

  Future<void> save(WidgetTester tester) async {
    await localTap(tester, submit());
    expect(find.textContaining('Step 2 of 2'), findsOneWidget);
    await localTap(tester, submit());
    expect(find.byKey(const ValueKey('form-saved')), findsOneWidget);
  }

  LocalRevision saved(String type) =>
      c.snapshot.current.lastWhere((r) => financeType(r) == type);

  testWidgets('Add a pay-later account: a provider picked from the chips '
      'names it, months it offers as toggles, its bill day', (tester) async {
    await open(tester, width: 900);
    try {
      await tester.pumpWidget(
        app(
          NativeFinanceEditor(
            controller: c,
            operation: 'creditCard',
            title: formTitles['payLater']!,
            initial: payLaterInitial,
          ),
          TargetPlatform.windows,
        ),
      );
      await localSettle(tester);
      // The provider is a dropdown, with Another provider… for one typed
      // (my review, 1 December).
      final provider = tester.widget<OptionPicker<String>>(
        find.byKey(const ValueKey('native-provider')),
      );
      expect(
        [for (final o in provider.options) o.value],
        [...payLaterProviders, 'other'],
      );
      provider.onChanged!('other');
      await tester.pump();
      expect(field('issuer'), findsOneWidget);
      tester
          .widget<OptionPicker<String>>(
            find.byKey(const ValueKey('native-provider')),
          )
          .onChanged!('SPayLater');
      await tester.pump();
      expect(field('issuer'), findsNothing);
      expect(find.byKey(const ValueKey('native-term-24')), findsOneWidget);
      await localTap(tester, find.byKey(const ValueKey('native-term-24')));
      await enter(tester, 'billDay', '5');
      // Review names the months as the form does, not as they're stored.
      await localTap(tester, submit());
      expect(
        find.text('1 month, 3 months, 6 months, 12 months'),
        findsOneWidget,
      );
      await localTap(tester, submit());
      expect(find.byKey(const ValueKey('form-saved')), findsOneWidget);
      expect(find.text('Pay-later account added'), findsOneWidget);
      final r = saved('creditCard');
      expect(r.title, 'SPayLater');
      expect(r.values['issuer'], 'SPayLater');
      expect(r.values['cardKind'], 'later');
      expect(r.values['terms'], '1,3,6,12');
      expect(r.values['billDay'], '5');
    } finally {
      await close(tester);
    }
  });

  testWidgets('a purchase over months: Months from the account\'s terms, the '
      'monthly as the provider shows it, and its interest and fees logged '
      'with it as their own charge', (tester) async {
    await open(tester, width: 900);
    try {
      final sp = await later(tester);
      await tester.pumpWidget(
        app(
          MoneyEditor(
            controller: c,
            action: FinancialAction.expense,
            initial: {'funding': 'card', 'card': sp},
          ),
          TargetPlatform.windows,
        ),
      );
      await localSettle(tester);
      // Months as chips, as everywhere a purchase picks them.
      for (final v in ['1', '3', '6', '12']) {
        expect(find.byKey(ValueKey('native-months-$v')), findsOneWidget);
      }
      expect(find.byKey(const ValueKey('native-months-none')), findsNothing);
      await enter(tester, 'amount', '3000.00');
      await enter(tester, 'name', 'Air fryer');
      await localTap(tester, find.byKey(const ValueKey('native-months-3')));
      await enter(tester, 'monthly', '1100.00');
      expect(find.byKey(const ValueKey('money-months-total')), findsOneWidget);
      expect(find.textContaining('Interest and fees ₱300.00'), findsWidgets);
      expect(find.text('When it appeared on your account.'), findsOneWidget);
      await enter(tester, 'date', today);
      await enter(tester, 'postingDate', today);
      // Review calls it what the form does: an account, not a card.
      await localTap(tester, submit());
      expect(find.text('Account'), findsOneWidget);
      expect(find.text('Card'), findsNothing);
      await localTap(tester, submit());
      expect(find.byKey(const ValueKey('form-saved')), findsOneWidget);
      final p = saved('cardPurchase');
      expect(p.values['months'], '3');
      expect(p.values['monthly'], '1100.00');
      expect(p.amount, BigInt.from(300000));
      final i = saved('cardInterest');
      expect(i.values['chargeFor'], p.id);
      expect(i.amount, BigInt.from(30000));
      expect(i.date, p.date);
      expect(
        -financeBalance(c.snapshot, 'card_liability', 'card', sp),
        BigInt.from(330000),
      );
    } finally {
      await close(tester);
    }
  });

  testWidgets('New’s Log expense starts on the account or card whose page is '
      'open, and as before anywhere else', (tester) async {
    await open(tester);
    try {
      await later(tester);
      // The second account, so the form's first-card default can't pass.
      final bill = await later(tester, 'BillEase');
      expect(c.expenseFromPage('money/item/$bill'), {
        'funding': 'card',
        'card': bill,
      });
      expect(c.expenseFromPage('money/account/$bank'), {'account': bank});
      expect(c.expenseFromPage('money/account/gone'), isNull);
      expect(c.expenseFromPage('money/item/gone'), isNull);
      expect(c.expenseFromPage('debt/$bill'), isNull);
      expect(c.expenseFromPage(null), isNull);
    } finally {
      await close(tester);
    }
  });

  testWidgets('a purchase picks only the months its account offers; Custom '
      'is in the account\'s setup (my review, 1 December)', (tester) async {
    await open(tester, width: 900);
    try {
      final sp = await later(tester);
      await tester.pumpWidget(
        app(
          MoneyEditor(
            controller: c,
            action: FinancialAction.expense,
            initial: {'funding': 'card', 'card': sp},
          ),
          TargetPlatform.windows,
        ),
      );
      await localSettle(tester);
      expect(
        [
          for (final v in ['1', '3', '6', '12'])
            (tester
                        .widget<FilterChip>(
                          find.byKey(ValueKey('native-months-$v')),
                        )
                        .label
                    as Text)
                .data,
        ],
        ['1 month', '3 months', '6 months', '12 months'],
      );
      expect(field('monthsOther'), findsNothing);
      await enter(tester, 'amount', '700.00');
      await enter(tester, 'name', 'Fan');
      await localTap(tester, find.byKey(const ValueKey('native-months-6')));
      expect(tester.takeException(), isNull);
      await enter(tester, 'monthly', '120.00');
      await enter(tester, 'date', today);
      await enter(tester, 'postingDate', today);
      await save(tester);
      expect(saved('cardPurchase').values['months'], '6');
    } finally {
      await close(tester);
    }
  });

  testWidgets('First payment stacks Year under the month when its longest '
      'choice does not fit beside it on one line (my review, 1 December)', (
    tester,
  ) async {
    // The test font's glyphs are square, so the wide case is wider than a
    // real form needs.
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final (width, stacked) in [(348.0, true), (1400.0, false)]) {
      await tester.pumpWidget(
        app(
          Scaffold(
            body: Center(
              child: SizedBox(
                width: width,
                child: CompactForm(
                  child: MonthYearField(
                    key: const ValueKey('first'),
                    label: 'First payment',
                    value: '',
                    none: 'The month after it’s bought',
                    onChanged: (_) {},
                  ),
                ),
              ),
            ),
          ),
          TargetPlatform.android,
        ),
      );
      await tester.pump();
      final month = tester.getTopLeft(
        find.byKey(const ValueKey('first-month')),
      );
      final year = tester.getTopLeft(find.byKey(const ValueKey('first-year')));
      expect(year.dy > month.dy, stacked, reason: 'at $width');
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Months it offers: Custom adds another length, ticked, and '
      'refuses one past 120', (tester) async {
    var chosen = [3, 6];
    await tester.pumpWidget(
      app(
        Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => MonthsOffered(
              keyPrefix: 'terms',
              label: 'Months it offers',
              chosen: chosen,
              onChanged: (v) => setState(() => chosen = v),
            ),
          ),
        ),
        TargetPlatform.windows,
      ),
    );
    await tester.tap(find.byKey(const ValueKey('terms-custom')));
    await tester.pump();
    final box = find.descendant(
      of: find.byKey(const ValueKey('terms-custom-number')),
      matching: find.byType(EditableText),
    );
    await tester.enterText(box, '200');
    await tester.tap(find.byKey(const ValueKey('terms-custom-add')));
    await tester.pump();
    expect(
      find.text('Enter a number of months, from 1 to 120.'),
      findsOneWidget,
    );
    expect(chosen, [3, 6]);
    await tester.enterText(box, '9');
    await tester.tap(find.byKey(const ValueKey('terms-custom-add')));
    await tester.pump();
    expect(chosen, [3, 6, 9]);
    expect(find.byKey(const ValueKey('terms-9')), findsOneWidget);
    expect(find.byKey(const ValueKey('terms-custom-number')), findsNothing);
  });

  testWidgets('Pay ‹month›: the month\'s items fold under the amount, and it '
      'saves one card payment tagged with its month', (tester) async {
    await open(tester, width: 900);
    try {
      final sp = await later(tester);
      await buy(tester, sp, 'Air fryer', '3000.00', 3, '1100.00');
      await buy(tester, sp, 'Shoes', '5100.00', 6, '850.00');
      final a = creditAccounts(c.snapshot, today).single;
      final m = a.next!;
      expect(m.total, BigInt.from(195000));
      await tester.pumpWidget(
        app(
          NativeFinanceEditor(
            controller: c,
            operation: 'cardPayment',
            title: '${monthName(m.month, today)}’s payment · SPayLater',
            initial: {
              'card': a.card.id,
              'amount': phpDecimal(m.left),
              'month': m.month.key,
              'name': '${monthName(m.month, today)}’s payment · SPayLater',
            },
          ),
          TargetPlatform.windows,
        ),
      );
      await localSettle(tester);
      expect(find.byKey(const ValueKey('native-month-items')), findsOneWidget);
      expect(find.textContaining('2 items'), findsOneWidget);
      await pick(tester, 'account', bank);
      final cash = c.snapshot.balance(bank);
      await save(tester);
      final r = saved('cardPayment');
      expect(r.values['month'], next.key);
      expect(r.amount, BigInt.from(195000));
      expect(c.snapshot.balance(bank), cash - BigInt.from(195000));
      expect(creditAccounts(c.snapshot, today).single.at(next)!.done, isTrue);
    } finally {
      await close(tester);
    }
  });

  testWidgets('Debts shows each card and pay-later account as a row, From '
      'Credit, with Pay, and What you owe adds what\'s owed on them (16.7 '
      'review)', (tester) async {
    await open(tester, width: 1440);
    final session = PrototypeSession(financial: c, production: true);
    try {
      final sp = await later(tester);
      await buy(tester, sp, 'Air fryer', '3000.00', 3, '1100.00');
      await tester.pumpWidget(
        app(
          Scaffold(
            body: SingleChildScrollView(
              child: NativeDebtsScreen(controller: c, session: session),
            ),
          ),
          TargetPlatform.windows,
        ),
      );
      await localSettle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('From Credit · Pay later'), findsOneWidget);
      expect(find.byKey(ValueKey('debts-credit-pay-$sp')), findsOneWidget);
      expect(find.text('Your debts and Credit & Installments'), findsOneWidget);
      expect(find.textContaining('Credit ₱3,000.00'), findsOneWidget);
      // A phone with only Credit's rows: Add a debt alone, since a Credit
      // row pays through its own Pay (0.9, 9.7; picked 15 December).
      tester.view.physicalSize = const Size(412, 3200);
      await tester.pumpWidget(
        app(
          Scaffold(
            body: SingleChildScrollView(
              child: NativeDebtsScreen(controller: c, session: session),
            ),
          ),
          TargetPlatform.android,
        ),
      );
      await localSettle(tester);
      expect(find.byKey(const ValueKey('debts-add-debt')), findsOneWidget);
      expect(find.byKey(const ValueKey('debts-log-payment')), findsNothing);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      session.dispose();
      await closeWithWidgetClock(tester, f.close);
    }
  });

  for (final (platform, width) in [
    (TargetPlatform.windows, 1440.0),
    (TargetPlatform.android, 412.0),
  ]) {
    testWidgets('the tab on ${platform.name}: Your credit with kinds mixed, '
        'each month due and its Pay button', (tester) async {
      await open(tester, width: width);
      final session = PrototypeSession(financial: c, production: true);
      try {
        final sp = await later(tester);
        await buy(tester, sp, 'Air fryer', '3000.00', 3, '1100.00');
        await book(tester, 'creditCard', {
          'name': 'BPI Visa',
          'issuer': 'BPI',
          'date': '2026-01-01',
          'amount': '0.00',
          'limit': '50000.00',
        });
        await tester.pumpWidget(
          app(
            Scaffold(
              body: SingleChildScrollView(
                child: MoneyScreen(session: session, initial: 'Cards'),
              ),
            ),
            platform,
          ),
        );
        await localSettle(tester);
        expect(tester.takeException(), isNull);
        expect(find.text('Your credit'), findsOneWidget);
        expect(find.text('Credit debt'), findsWidgets);
        if (platform == TargetPlatform.windows) {
          expect(find.text('Pay later'), findsOneWidget);
          expect(find.byKey(ValueKey('card-pay-$sp')), findsOneWidget);
          expect(find.text('Monthly report'), findsOneWidget);
        } else {
          expect(find.text('Credit'), findsOneWidget);
          expect(find.byKey(const ValueKey('cards-report')), findsOneWidget);
          // Pay is in the row's ⋯ (my review, 30 November).
          expect(find.byKey(ValueKey('card-menu-narrow-$sp')), findsOneWidget);
        }
        // The total keeps "Credit debt" and its amount on one line, a
        // phone's too; it stacks only when large text leaves no room (0.9).
        final total = find.byKey(const ValueKey('cards-total'));
        Finder label() =>
            find.descendant(of: total, matching: find.text('Credit debt'));
        Finder figure() =>
            find.descendant(of: total, matching: find.byType(MoneyAmount));
        expect(
          (tester.getCenter(label()).dy - tester.getCenter(figure()).dy).abs(),
          lessThan(Space.xs),
        );
        if (platform == TargetPlatform.android) {
          // A phone's total lines up with the rows above it: the label with
          // their names, the amount with theirs, clear of the ⋯ (Releasing
          // 0.9's spacing pass).
          final row = find.byKey(ValueKey('row-card-$sp'));
          final amount = find.descendant(
            of: row,
            matching: find.byType(MoneyAmount),
          );
          expect(
            tester.getTopLeft(label()).dx,
            moreOrLessEquals(
              tester.getTopLeft(row).dx +
                  ListRow.textInset(tester.element(row)),
            ),
          );
          expect(
            tester.getTopRight(figure()).dx,
            moreOrLessEquals(tester.getTopRight(amount).dx),
          );
          tester.platformDispatcher.textScaleFactorTestValue = 2;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await tester.pumpAndSettle();
          expect(
            tester.getTopLeft(figure()).dy,
            greaterThanOrEqualTo(tester.getBottomLeft(label()).dy),
          );
        }
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        session.dispose();
        await closeWithWidgetClock(tester, f.close);
      }
    });

    testWidgets('the report on ${platform.name}: an account folds to its '
        'terms, a debt is its own row', (tester) async {
      await open(tester, width: width);
      final session = PrototypeSession(financial: c, production: true);
      try {
        final sp = await later(tester);
        await buy(tester, sp, 'Air fryer', '3000.00', 3, '1100.00');
        await buy(tester, sp, 'Desk', '13500.00', 12, '1350.00');
        await tester.pumpWidget(
          app(
            Builder(
              builder: (context) => CreditReportPage(
                listenable: c,
                source: (context) => localMoneySource(context, c, session),
              ),
            ),
            platform,
          ),
        );
        await localSettle(tester);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        if (platform == TargetPlatform.windows) {
          expect(
            find.byKey(const ValueKey('credit-report-table')),
            findsOneWidget,
          );
          expect(find.text('SPayLater'), findsOneWidget);
          expect(find.text('3 months'), findsNothing);
          await localTap(tester, find.text('SPayLater'));
          await tester.pumpAndSettle();
          expect(find.text('3 months'), findsOneWidget);
          expect(find.text('12 months'), findsOneWidget);
        } else {
          expect(
            find.byKey(const ValueKey('credit-report-month')),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('credit-report-wide')),
            findsOneWidget,
          );
          // The first payments are next month.
          await localTap(
            tester,
            find.byKey(const ValueKey('credit-report-next')),
          );
          await tester.pumpAndSettle();
          expect(
            find.byKey(ValueKey('credit-report-account-$sp')),
            findsOneWidget,
          );
          await localTap(tester, find.text('SPayLater'));
          await tester.pumpAndSettle();
          expect(find.text('3 months'), findsOneWidget);
          expect(find.text('12 months'), findsOneWidget);
        }
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        session.dispose();
        await closeWithWidgetClock(tester, f.close);
      }
    });

    // 1.0 milestone 5: like a plan's report, its layout with no figure.
    testWidgets('the report on ${platform.name} with amounts hidden keeps its '
        'rows and months', (tester) async {
      await open(tester, width: width);
      final session = PrototypeSession(financial: c, production: true)
        ..hideAmounts = true;
      try {
        final sp = await later(tester);
        await buy(tester, sp, 'Air fryer', '3000.00', 3, '1100.00');
        await tester.pumpWidget(
          app(
            Builder(
              builder: (context) => CreditReportPage(
                listenable: Listenable.merge([c, session]),
                source: (context) => localMoneySource(context, c, session),
              ),
            ),
            platform,
          ),
        );
        await localSettle(tester);
        await tester.pumpAndSettle();
        final money = find.textContaining('₱');
        if (platform == TargetPlatform.windows) {
          expect(
            find.byKey(const ValueKey('credit-report-table')),
            findsOneWidget,
          );
        } else {
          await localTap(
            tester,
            find.byKey(const ValueKey('credit-report-next')),
          );
          await tester.pumpAndSettle();
          expect(find.text('Amount hidden'), findsWidgets);
        }
        expect(find.text('SPayLater'), findsOneWidget);
        expect(money, findsNothing);
        session.togglePrivacy();
        await localSettle(tester);
        await tester.pumpAndSettle();
        expect(find.text('SPayLater'), findsOneWidget);
        expect(money, findsWidgets);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        session.dispose();
        await closeWithWidgetClock(tester, f.close);
      }
    });

    testWidgets('Change months on ${platform.name}: on the purchase\'s page '
        'while its interest keeps Correct off; the account\'s lengths and the '
        'saved one; Why? needed; saved as reverse, correct, new charge', (
      tester,
    ) async {
      await open(tester, width: width);
      final session = PrototypeSession(financial: c, production: true);
      try {
        final sp = await later(tester);
        final fryer = await buy(
          tester,
          sp,
          'Air fryer',
          '3000.00',
          6,
          '550.00',
        );
        await book(tester, 'cardInterest', {
          'name': 'Interest and fees · Air fryer',
          'date': today,
          'postingDate': today,
          'card': sp,
          'amount': '300.00',
          'category': 'category-fees',
          'chargeFor': fryer,
        });
        await tester.pumpWidget(
          app(
            CurrentRecordView(
              listenable: c,
              source: (context) => localMoneySource(context, c, session),
              id: fryer,
            ),
            platform,
          ),
        );
        await localSettle(tester);
        expect(find.byKey(const ValueKey('record-correct')), findsNothing);
        await localTap(
          tester,
          find.byKey(const ValueKey('record-change-months')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('change-months-form')),
          findsOneWidget,
        );
        // A dialog on Windows, a sheet on a phone.
        expect(
          find.byType(BottomSheet),
          platform == TargetPlatform.android ? findsOneWidget : findsNothing,
        );
        // The account offers 1, 3, 6 and 12; a pay-later account has no In
        // full.
        for (final v in ['1', '3', '6', '12']) {
          expect(find.byKey(ValueKey('change-months-$v')), findsOneWidget);
        }
        expect(find.byKey(const ValueKey('change-months-none')), findsNothing);
        await localTap(tester, find.byKey(const ValueKey('change-months-12')));
        Future<void> type(String key, String value) async {
          final box = find.descendant(
            of: find.byKey(ValueKey(key)),
            matching: find.byType(EditableText),
          );
          await tester.ensureVisible(box);
          tester
              .state<EditableTextState>(box)
              .updateEditingValue(
                TextEditingValue(
                  text: value,
                  selection: TextSelection.collapsed(offset: value.length),
                ),
              );
          await tester.pump();
        }

        // A phone-tall view, so Why? starts below the fold.
        tester.view.physicalSize = Size(width, 900);
        await tester.pumpAndSettle();
        await type('change-months-monthly', '300.00');
        expect(find.textContaining('Interest and fees ₱600.00'), findsWidgets);
        Future<void> saveIt() async {
          await localTap(tester, find.text('Save'));
          for (var i = 0; i < 40; i++) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 50)),
            );
            await tester.pump();
          }
          await tester.pumpAndSettle();
        }

        // Back at the top of the form, as it opens.
        tester
            .state<ScrollableState>(
              find
                  .ancestor(
                    of: find.byKey(const ValueKey('change-months-form')),
                    matching: find.byType(Scrollable),
                  )
                  .first,
            )
            .position
            .jumpTo(0);
        await tester.pump();
        await saveIt();
        expect(find.text('Say why you’re changing this.'), findsOneWidget);
        // The refused save brings the problem into view: a phone's sheet
        // can hide it below the fold.
        final why = find.byKey(const ValueKey('change-months-reason'));
        final view = find
            .ancestor(of: why, matching: find.byType(Scrollable))
            .first;
        expect(
          tester.getRect(view).contains(tester.getRect(why).center),
          isTrue,
        );
        tester.view.physicalSize = Size(width, 3200);
        await tester.pumpAndSettle();
        await type('change-months-reason', 'Picked 12 at checkout');
        await saveIt();
        expect(find.byKey(const ValueKey('change-months-form')), findsNothing);
        await tester.runAsync(c.reload);
        // The page moves to the new version, as Correct leaves it.
        await tester.pumpAndSettle();
        expect(
          find.text('This is an earlier version. It no longer counts.'),
          findsNothing,
        );
        // A pay-later account's purchase isn't a card's.
        expect(find.textContaining('Pay-later purchase'), findsWidgets);
        expect(find.textContaining('Card purchase'), findsNothing);
        final p = saved('cardPurchase');
        expect(p.actionId, fryer);
        expect(p.values['months'], '12');
        expect(p.values['reason'], 'Picked 12 at checkout');
        expect(interestFor(c.snapshot, fryer)!.amount, BigInt.from(60000));
        expect(
          -financeBalance(c.snapshot, 'card_liability', 'card', sp),
          BigInt.from(360000),
        );
        // The account's Activity marks the purchase Corrected and the old
        // charge Reversed, as Activity does.
        await tester.pumpWidget(
          app(
            SingleChildScrollView(
              child: RecordListCard(
                title: 'Activity',
                rows: moneyActivity(
                  c.snapshot,
                  (_) => '',
                ).where((r) => r.record.values['card'] == sp).toList(),
                amount: c.amount,
                hidden: false,
                onOpen: (_) {},
                empty: const SizedBox.shrink(),
              ),
            ),
            platform,
          ),
        );
        await tester.pump();
        expect(find.textContaining('Corrected'), findsOneWidget);
        expect(find.textContaining('Reversed'), findsOneWidget);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        session.dispose();
        await closeWithWidgetClock(tester, f.close);
      }
    });

    testWidgets('Change months on ${platform.name} shows the saved monthly '
        'payment formatted, as every amount field does', (tester) async {
      await open(tester, width: width);
      final session = PrototypeSession(financial: c, production: true);
      try {
        final sp = await later(tester);
        // Saved as typed, with no centavos or comma.
        final phone = await buy(tester, sp, 'Phone', '6000.00', 6, '1100');
        await tester.pumpWidget(
          app(
            CurrentRecordView(
              listenable: c,
              source: (context) => localMoneySource(context, c, session),
              id: phone,
            ),
            platform,
          ),
        );
        await localSettle(tester);
        await localTap(
          tester,
          find.byKey(const ValueKey('record-change-months')),
        );
        await tester.pumpAndSettle();
        final box = find.descendant(
          of: find.byKey(const ValueKey('change-months-monthly')),
          matching: find.byType(EditableText),
        );
        expect(tester.widget<EditableText>(box).controller.text, '1,100.00');
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        session.dispose();
        await closeWithWidgetClock(tester, f.close);
      }
    });
  }
}
