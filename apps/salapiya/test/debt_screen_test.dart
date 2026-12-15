import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/app/overview_data.dart' show overviewDebtProgress;
import 'package:salapiya/app/shell_navigation.dart' show ShellNavigation;
import 'package:salapiya/design_system/kit/kit.dart'
    show AmountField, DateField, HelpTextField, OptionPicker;
import 'package:salapiya/design_system/theme.dart';
import 'package:salapiya/features/finance/presentation/financial_widgets.dart';
import 'package:salapiya/finance/debt_data.dart';
import 'package:salapiya/finance/debt_screen.dart';
import 'package:salapiya/finance/finance_screen.dart';
import 'package:salapiya/local/finance_domain.dart';
import 'package:salapiya/local/local_finance_controller.dart';

import 'local_money_journey.dart' show localSettle, localTap;
import 'local_test_support.dart';
import 'p1_widgets_test.dart' show closeWithWidgetClock;

String _offset(int days) =>
    DateTime.parse('${civilToday()}T00:00:00Z')
        .add(Duration(days: days))
        .toIso8601String()
        .substring(0, 10);

Future<(LocalFixture, LocalFinancialController, Map<String, String>)> _open(
  WidgetTester tester,
) async {
  final f = (await tester.runAsync(LocalFixture.open))!;
  late LocalFinancialController controller;
  final ids = <String, String>{};
  await tester.runAsync(() async {
    Future<void> debt(String name, int? firstDue, [String extra = '']) async {
      final id = ids[name] = await f.post('debtImport', {
        'name': name,
        'lender': '$name lender',
        'debtType': 'installment_loan',
        'amount': '1000.00',
        'principal': '',
      });
      if (firstDue == null) return;
      await f.post('debtSchedule', {
        'name': '$name schedule',
        'debt': id,
        'schedule':
            'one,${_offset(firstDue)},500.00\ntwo,${_offset(firstDue + 30)},500.00',
        'verified': 'true',
        'reference': 'letter',
        if (extra.isNotEmpty) ...{
          'frequency': 'monthly',
          'firstDue': _offset(firstDue),
          'installmentAmount': '500.00',
        },
      });
    }

    await debt('Unscheduled loan', null);
    await debt('Later loan', 30);
    await debt('Overdue loan', -5, 'cadence');
    await debt('Soon loan', 3);
    await debt('Today loan', 0);
    controller = LocalFinancialController(f.store, await f.store.snapshot());
  });
  return (f, controller, ids);
}

Widget _app(Widget child) => MaterialApp(
  theme: SalapiyaTheme.build(Brightness.light),
  home: FinancialEnvironment(production: true, child: child),
);

void main() {
  testWidgets(
    'debts are ordered by urgency with text status and no invented date',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 6000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final (f, controller, _) = await _open(tester);
      try {
        await tester.pumpWidget(
          _app(
            Scaffold(
              body: SingleChildScrollView(
                child: NativeDebtsScreen(controller: controller),
              ),
            ),
          ),
        );
        await localSettle(tester);
        final table = find.byKey(const ValueKey('debts-table'));
        Finder inTable(String text) =>
            find.descendant(of: table, matching: find.text(text));
        double top(String title) => tester.getTopLeft(inTable(title)).dy;
        final order = [
          'Overdue loan',
          'Today loan',
          'Soon loan',
          'Later loan',
          'Unscheduled loan',
        ];
        for (var i = 0; i + 1 < order.length; i++) {
          expect(top(order[i]), lessThan(top(order[i + 1])), reason: order[i]);
        }
        expect(inTable('Overdue'), findsOneWidget);
        expect(inTable('Due today'), findsOneWidget);
        expect(inTable('Due soon'), findsOneWidget);
        expect(inTable('Upcoming'), findsOneWidget);
        expect(inTable('Schedule not set'), findsOneWidget);
        // A count keeps its unit on the same line, and a " · " stays with
        // the part before it (0.9, 9.7).
        expect(
          find.textContaining('\u00A0· 5\u00A0days overdue'),
          findsWidgets,
        );
        expect(inTable('No payment schedule yet'), findsOneWidget);
        expect(find.text('Set schedule'), findsOneWidget);

        await localTap(tester, find.byKey(const ValueKey(DebtFilter.overdue)));
        expect(inTable('Due today'), findsNothing);
        expect(inTable('Schedule not set'), findsNothing);
        expect(inTable('Overdue'), findsOneWidget);
        await localTap(
          tester,
          find.byKey(const ValueKey(DebtFilter.noSchedule)),
        );
        expect(inTable('Schedule not set'), findsOneWidget);
        expect(inTable('Due soon'), findsNothing);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        controller.dispose();
        await closeWithWidgetClock(tester, f.close);
      }
    },
  );

  testWidgets('a form opened from the debts names itself in the breadcrumb', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final (f, controller, _) = await _open(tester);
    try {
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: SingleChildScrollView(
              child: NativeDebtsScreen(controller: controller),
            ),
          ),
        ),
      );
      await localSettle(tester);
      await localTap(tester, find.text('Set schedule'));
      final editor = find.byType(NativeFinanceEditor);
      expect(editor, findsOneWidget);
      // Found on Windows (0.9, 9.7): it read "Details".
      final title = tester.widget<NativeFinanceEditor>(editor).title;
      expect(
        ShellNavigation.pageTitle(
          ModalRoute.of(tester.element(editor))!.settings,
        ),
        title,
      );
      expect(title, isNot('Details'));
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      await closeWithWidgetClock(tester, f.close);
    }
  });

  testWidgets(
    'detail separates next installment from final scheduled installment',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final (f, controller, ids) = await _open(tester);
      try {
        await tester.pumpWidget(
          _app(
            NativeDebtDetail(
              controller: controller,
              debtId: ids['Overdue loan']!,
            ),
          ),
        );
        await localSettle(tester);
        expect(find.text('Log a payment'), findsOneWidget);
        expect(find.text('Next payment'), findsOneWidget);
        expect(find.text('Last payment'), findsOneWidget);
        expect(
          find.text('If every payment is made as scheduled'),
          findsOneWidget,
        );
        expect(
          find.text(DateField.format(DateTime.parse(_offset(25)))),
          findsWidgets,
        );
        // A phone folds About into Details (24 November).
        if (find.byKey(const ValueKey('debt-details')).evaluate().isNotEmpty) {
          await localTap(tester, find.byKey(const ValueKey('debt-details')));
        }
        expect(find.text('Monthly'), findsOneWidget);
        await localTap(tester, find.byKey(const ValueKey('debt-more')));
        expect(find.text('Edit schedule'), findsOneWidget);
        // Edit details leads the menu, above the debt's own actions.
        expect(
          tester.getTopLeft(find.text('Edit details')).dy,
          lessThan(tester.getTopLeft(find.text('Edit schedule')).dy),
        );
        await localTap(tester, find.byKey(const ValueKey('debt-more')));

        // A details change renames it on the page; its schedule is untouched.
        await tester.runAsync(() async {
          await f.store.commit(
            LocalCommand(
              id: newLocalId(),
              owner: f.store.owner,
              expectedVersion: (await f.store.snapshot()).version,
              kind: 'recordDetails',
              values: {
                'date': '2026-10-21',
                ...detailsInitial(
                  controller.snapshot,
                  'debt',
                  ids['Overdue loan']!,
                )..remove('date'),
                'name': 'Renamed loan',
              },
            ),
          );
          await controller.reload();
        });
        await tester.pump();
        await localSettle(tester);
        expect(find.text('Renamed loan'), findsWidgets);
        expect(find.text('Overdue loan'), findsNothing);
        expect(find.text('Last payment'), findsOneWidget);

        await tester.pumpWidget(
          _app(
            NativeDebtDetail(
              controller: controller,
              debtId: ids['Unscheduled loan']!,
            ),
          ),
        );
        await localSettle(tester);
        expect(find.text('Schedule not set'), findsWidgets);
        expect(find.text('Set schedule'), findsOneWidget);
        expect(find.text('Last payment'), findsNothing);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        controller.dispose();
        await closeWithWidgetClock(tester, f.close);
      }
    },
  );

  Future<void> choose(WidgetTester tester, String label) async {
    // A new schedule asks "One payment or several?" first (0.8, R6), and how
    // often only for several.
    final frequency = find.byKey(const ValueKey('native-select-frequency'));
    if (frequency.evaluate().isEmpty &&
        find.text('Several').evaluate().isNotEmpty) {
      await localTap(tester, find.text('Several'));
    }
    await localTap(
      tester,
      find.byKey(const ValueKey('native-select-frequency')),
    );
    await localTap(tester, find.text(label).last);
  }

  // A radio list since 0.9 (§4): the option itself is the target.
  Future<void> chooseSplit(WidgetTester tester, String label) async {
    await localTap(tester, find.text(label).last);
  }

  Future<void> enter(WidgetTester tester, String key, String value) async {
    final field = find.byKey(ValueKey('native-$key'));
    await tester.ensureVisible(field);
    final widget = tester.widget(field);
    if (widget is DateField) {
      widget.onChanged!(DateTime.parse(value));
    } else {
      await tester.enterText(field, value);
    }
    await tester.pumpAndSettle();
  }

  /// A problem shows in place, never as a popup (§6).
  void expectProblem(String contains) {
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.textContaining(contains), findsWidgets);
  }

  DateTime? dateOf(WidgetTester tester, String key) =>
      tester.widget<DateField>(find.byKey(ValueKey('native-$key'))).value;

  bool splitEnabled(WidgetTester tester) =>
      tester
          .widget<OptionPicker<String>>(
            find.byKey(const ValueKey('native-select-splitMode')),
          )
          .onChanged !=
      null;

  Widget editor(
    LocalFinancialController controller,
    String operation,
    String title, {
    Map<String, String> initial = const {},
  }) => _app(
    NativeFinanceEditor(
      controller: controller,
      operation: operation,
      title: title,
      initial: initial,
    ),
  );

  testWidgets('a new schedule divides the debt itself and guides each step', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final (f, controller, ids) = await _open(tester);
    try {
      await tester.pumpWidget(
        editor(
          controller,
          'debtSchedule',
          'Set schedule',
          initial: {'debt': ids['Unscheduled loan']!},
        ),
      );
      await localSettle(tester);
      for (final hidden in [
        'schedule',
        'reference',
        'name',
        'verified',
        'installmentAmount',
        'totalAmount',
      ]) {
        expect(find.byKey(ValueKey('native-$hidden')), findsNothing);
      }
      expect(
        find.byKey(const ValueKey('native-select-splitMode')),
        findsNothing,
      );
      await choose(tester, 'Monthly');
      // The same amount each time first, then Divide evenly and Different
      // amount each time (0.9, §4).
      for (final option in [
        'The same amount each time',
        'Divide evenly',
        'Different amount each time',
      ]) {
        expect(find.text(option), findsOneWidget, reason: option);
      }
      expect(splitEnabled(tester), isFalse, reason: 'needs a payment count');
      expect(
        find.text('Enter how many payments are left first.'),
        findsOneWidget,
      );

      await localTap(tester, find.widgetWithText(FilledButton, 'Review'));
      expectProblem('Enter the date of your next payment.');
      expect(
        find.text('Enter the date of your next payment.'),
        findsOneWidget,
        reason: 'the date field is marked',
      );

      await enter(tester, 'firstDue', '2026-11-30');
      expect(
        find.text('Enter the date of your next payment.'),
        findsNothing,
        reason: 'editing the field clears its mark',
      );
      await enter(tester, 'installmentCount', '3');
      expect(splitEnabled(tester), isTrue);
      await chooseSplit(tester, 'Divide evenly');
      // Rounded up, the last one smaller, as lenders do (0.9, §4).
      expect(
        find.text(
          'Your debt of ₱1,000.00 will be paid in 3 payments of ₱333.34, with the last payment ₱333.32 so the total is exact.',
        ),
        findsOneWidget,
      );

      await choose(tester, 'Custom');
      await enter(tester, 'intervalDays', '0');
      await localTap(tester, find.widgetWithText(FilledButton, 'Review'));
      expectProblem('1 to 3660');
      expect(find.textContaining('1 to 3660'), findsOneWidget);
      expect(
        dateOf(tester, 'firstDue'),
        DateTime.parse('2026-11-30'),
        reason: 'entered values survive a failed validation',
      );

      await enter(tester, 'intervalDays', '10');
      await localTap(tester, find.widgetWithText(FilledButton, 'Review'));
      expect(
        find.textContaining('2 payments of ₱333.34 and a last one of ₱333.32'),
        findsOneWidget,
      );
      await localTap(tester, find.byKey(const ValueKey('native-submit')));
      expect(find.textContaining('Schedule saved'), findsOneWidget);

      final saved = controller.snapshot.current.firstWhere(
        (r) =>
            financeType(r) == 'debtSchedule' &&
            r.values['debt'] == ids['Unscheduled loan'],
      );
      expect(
        saved.values['schedule'],
        'Installment 1,2026-11-30,333.34\n'
        'Installment 2,2026-12-10,333.34\n'
        'Installment 3,2026-12-20,333.32',
      );
      expect(saved.values['frequency'], 'custom');
      expect(saved.values['intervalDays'], '10');
      expect(saved.values['splitMode'], 'divide');
      expect(saved.values['installmentAmount'], '333.34');
      expect(saved.values['verified'], 'true');
      expect(saved.values.containsKey('installmentCount'), isFalse);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      await closeWithWidgetClock(tester, f.close);
    }
  });

  testWidgets('dividing evenly uses what is still owed after payments', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final f = (await tester.runAsync(LocalFixture.open))!;
    late LocalFinancialController controller;
    late String debt;
    await tester.runAsync(() async {
      final account = await f.account('Wallet', '5000.00');
      debt = await f.post('debtImport', {
        'name': 'Part paid loan',
        'lender': 'Synthetic lender',
        'debtType': 'installment_loan',
        'amount': '1000.00',
        'principal': '',
      });
      await f.post('debtPayment', {
        'name': 'Earlier payment',
        'debt': debt,
        'account': account,
        'amount': '400.00',
        'externalFee': '0.00',
        'reduction': '400.00',
        'interest': '0.00',
        'fee': '0.00',
        'clearing': '0.00',
        'certainty': 'confirmed_total',
        'allocations': '',
        'unapplied': '400.00',
      });
      controller = LocalFinancialController(f.store, await f.store.snapshot());
    });
    try {
      await tester.pumpWidget(
        editor(
          controller,
          'debtSchedule',
          'Set schedule',
          initial: {'debt': debt},
        ),
      );
      await localSettle(tester);
      await choose(tester, 'Weekly');
      await enter(tester, 'firstDue', '2026-11-30');
      await enter(tester, 'installmentCount', '3');
      await chooseSplit(tester, 'Divide evenly');
      expect(
        find.text(
          'Your debt of ₱600.00 will be paid in 3 equal payments of ₱200.00.',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      await closeWithWidgetClock(tester, f.close);
    }
  });

  testWidgets(
    'add existing debt can set its payment schedule in the same form',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 5000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final (f, controller, _) = await _open(tester);
      try {
        await tester.pumpWidget(
          editor(controller, 'debtImport', 'Add existing debt'),
        );
        await localSettle(tester);
        // A debt I'm already paying (0.9, §3): the lender's amount, payments
        // in all and those made; What you owe now is worked out.
        await localTap(tester, find.text('Already paying'));
        expect(find.byKey(const ValueKey('native-firstDue')), findsNothing);
        await enter(tester, 'name', 'Motorcycle loan');
        await enter(tester, 'lender', 'Synthetic lender');
        await choose(tester, 'Monthly');
        await enter(tester, 'installmentAmount', '2000.00');
        await enter(tester, 'paymentsInAll', '3');
        await enter(tester, 'paymentsBefore', '0');
        await enter(tester, 'firstDue', '2026-01-31');
        expect(
          tester
              .widget<AmountField>(find.byKey(const ValueKey('native-amount')))
              .controller
              .text,
          '6000.00',
        );
        await localTap(tester, find.widgetWithText(FilledButton, 'Review'));
        expect(find.textContaining('3 payments of ₱2,000.00'), findsOneWidget);
        await localTap(tester, find.byKey(const ValueKey('native-submit')));
        expect(find.text('Debt added'), findsOneWidget);
        expect(find.textContaining('Schedule saved'), findsOneWidget);

        final s = controller.snapshot;
        final debt = s.current.firstWhere((r) => r.title == 'Motorcycle loan');
        expect(debt.values.containsKey('frequency'), isFalse);
        expect(debt.values.containsKey('installmentCount'), isFalse);
        expect(debt.values.containsKey(debtPaymentsBeforeKey), isFalse);
        final schedule = s.current.firstWhere(
          (r) =>
              financeType(r) == 'debtSchedule' &&
              r.values['debt'] == debt.actionId,
        );
        expect(
          schedule.values['schedule'],
          'Installment 1,2026-01-31,2000.00\n'
          'Installment 2,2026-02-28,2000.00\n'
          'Installment 3,2026-03-31,2000.00',
        );
        expect(schedule.values['splitMode'], 'equal');
        expect(schedule.values['installmentAmount'], '2000.00');
        expect(
          debtDueSummary(s, debt, '2026-01-20').status,
          DebtDueStatus.upcoming,
        );
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        controller.dispose();
        await closeWithWidgetClock(tester, f.close);
      }
    },
  );

  testWidgets('add existing debt still works without a schedule', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 5000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final (f, controller, _) = await _open(tester);
    try {
      await tester.pumpWidget(
        editor(controller, 'debtImport', 'Add existing debt'),
      );
      await localSettle(tester);
      await localTap(tester, find.text('Already paying'));
      await enter(tester, 'name', 'Plain loan');
      await enter(tester, 'lender', 'Synthetic lender');
      await enter(tester, 'amount', '100.00');
      await localTap(tester, find.widgetWithText(FilledButton, 'Review'));
      await localTap(tester, find.byKey(const ValueKey('native-submit')));
      expect(find.text('Debt added'), findsOneWidget);
      expect(find.textContaining('Schedule saved'), findsNothing);
      final debt = controller.snapshot.current.firstWhere(
        (r) => r.title == 'Plain loan',
      );
      expect(
        debtDueSummary(controller.snapshot, debt, civilToday()).status,
        DebtDueStatus.scheduleNotSet,
      );
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      await closeWithWidgetClock(tester, f.close);
    }
  });

  testWidgets('a missing debt amount shows on that field, with no popup', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 5000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final (f, controller, _) = await _open(tester);
    try {
      await tester.pumpWidget(
        editor(controller, 'debtImport', 'Add existing debt'),
      );
      await localSettle(tester);
      await localTap(tester, find.text('Already paying'));
      await enter(tester, 'name', 'Forgot the amount');
      await enter(tester, 'lender', 'Synthetic lender');
      await localTap(tester, find.widgetWithText(FilledButton, 'Review'));
      expectProblem('This amount is required.');
      expect(find.text('Could not save'), findsNothing);
      expect(find.text('This amount is required.'), findsOneWidget);
      expect(
        tester
            .widget<AmountField>(find.byKey(const ValueKey('native-amount')))
            .errorText,
        'This amount is required.',
      );
      expect(
        tester
            .widget<HelpTextField>(find.byKey(const ValueKey('native-name')))
            .errorText,
        isNull,
      );

      await enter(tester, 'amount', '100.00');
      expect(find.text('This amount is required.'), findsNothing);
      await localTap(tester, find.widgetWithText(FilledButton, 'Review'));
      // On the review, where the last button reads the form's own name.
      expect(find.textContaining('Step 2 of 2'), findsOneWidget);
      expect(find.text('Save reviewed values'), findsNothing);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      await closeWithWidgetClock(tester, f.close);
    }
  });

  // Add a debt is always the same amount each time since 0.9 (§3);
  // different amounts are set on Set schedule.
  testWidgets('different amounts must add up to the whole debt', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final (f, controller, ids) = await _open(tester);
    try {
      final record = controller.snapshot.current.firstWhere(
        (r) => r.actionId == ids['Unscheduled loan'],
      );
      await tester.pumpWidget(
        editor(
          controller,
          'debtSchedule',
          'Set schedule',
          initial: {'debt': record.id},
        ),
      );
      await localSettle(tester);
      await choose(tester, 'Monthly');
      await enter(tester, 'firstDue', '2026-01-31');
      expect(splitEnabled(tester), isFalse);
      await enter(tester, 'installmentCount', '3');
      await chooseSplit(tester, 'Different amount each time');
      expect(find.byKey(const ValueKey('native-payment-2')), findsOneWidget);
      expect(find.textContaining('Payment 2 · due'), findsOneWidget);
      expect(
        find.textContaining('add up to the whole debt of ₱1,000.00'),
        findsOneWidget,
      );

      await enter(tester, 'payment-0', '600.00');
      await enter(tester, 'payment-1', '200.00');
      await localTap(tester, find.widgetWithText(FilledButton, 'Review'));
      expectProblem('Enter the amount for payment 3');
      expect(
        tester
            .widget<AmountField>(find.byKey(const ValueKey('native-payment-2')))
            .errorText,
        contains('payment 3'),
      );

      await enter(tester, 'payment-2', '100.00');
      // Every box filled and short of the debt (0.9, §4).
      expect(find.text('₱100.00 less than you owe'), findsOneWidget);
      await localTap(tester, find.widgetWithText(FilledButton, 'Review'));
      expectProblem('add up to ₱900.00, but the debt is ₱1,000.00');
      expect(
        find.textContaining('The payments must add up to the debt exactly.'),
        findsOneWidget,
        reason: 'the total line is marked',
      );

      await enter(tester, 'payment-1', '300.00');
      expect(find.text('Adds up to ₱1,000.00 ✓'), findsOneWidget);
      await localTap(tester, find.widgetWithText(FilledButton, 'Review'));
      expect(
        find.textContaining('3 payments adding up to ₱1,000.00'),
        findsOneWidget,
      );
      await localTap(tester, find.byKey(const ValueKey('native-submit')));

      final s = controller.snapshot;
      final schedule = s.current.firstWhere(
        (r) =>
            financeType(r) == 'debtSchedule' &&
            r.values['debt'] == ids['Unscheduled loan'],
      );
      expect(
        schedule.values['schedule'],
        'Installment 1,2026-01-31,600.00\n'
        'Installment 2,2026-02-28,300.00\n'
        'Installment 3,2026-03-31,100.00',
      );
      expect(schedule.values['splitMode'], 'varied');
      expect(schedule.values['installmentAmount'], '');
      expect(schedule.values.containsKey('paymentAmounts'), isFalse);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      await closeWithWidgetClock(tester, f.close);
    }
  });

  testWidgets('These are right confirms unchanged amounts, with no error', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final f = (await tester.runAsync(LocalFixture.open))!;
    late LocalFinancialController controller;
    late String scheduleId;
    await tester.runAsync(() async {
      final debt = await f.post('debtImport', {
        'name': 'GLoan',
        'lender': 'Synthetic lender',
        'debtType': 'installment_loan',
        'amount': '3000.00',
        'principal': '',
      });
      // Saved before 0.9: varied amounts and no confirmation.
      scheduleId = await f.post('debtSchedule', {
        'name': 'GLoan schedule',
        'debt': debt,
        'schedule':
            'Installment 1,${_offset(2)},2000.00\n'
            'Installment 2,${_offset(32)},1000.00',
        'verified': 'true',
        'reference': 'note',
        'frequency': 'monthly',
        'firstDue': _offset(2),
        'splitMode': 'varied',
        'installmentAmount': '',
      });
      controller = LocalFinancialController(f.store, await f.store.snapshot());
    });
    try {
      List<DebtTask> tasks() =>
          debtTasks(overviewDebtProgress(controller.snapshot, civilToday()));
      expect(tasks().single.need, DebtNeed.confirmAmount);
      await tester.pumpWidget(
        _app(
          NativeScheduleAmounts(controller: controller, scheduleId: scheduleId),
        ),
      );
      await localSettle(tester);
      Finder button() => find.byKey(const ValueKey('amounts-save'));
      expect(
        find.descendant(of: button(), matching: find.text('These are right')),
        findsOneWidget,
      );
      // Changing an amount turns it into Save amounts; changing it back,
      // into These are right again.
      await tester.enterText(find.byKey(const ValueKey('amount-0')), '1500.00');
      await tester.pump();
      expect(
        find.descendant(of: button(), matching: find.text('Save amounts')),
        findsOneWidget,
      );
      await tester.enterText(find.byKey(const ValueKey('amount-0')), '2000.00');
      await tester.pump();
      await localTap(tester, button());
      // The save runs on the real store, and under load it can finish after
      // localTap has settled; wait for it, a few seconds at most.
      for (
        var i = 0;
        i < 60 && find.text('Amounts confirmed').evaluate().isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.text('No amounts were changed.'), findsNothing);
      expect(find.text('Amounts confirmed'), findsOneWidget);
      final current = controller.snapshot.current.firstWhere(
        (r) => financeType(r) == 'debtSchedule',
      );
      expect(current.number, 2);
      expect(current.values['amountsConfirmed'], civilToday());
      expect(current.values['splitMode'], 'varied');
      expect(tasks(), isEmpty);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      await closeWithWidgetClock(tester, f.close);
    }
  });

  testWidgets('updating amounts must still add up to what is owed', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final f = (await tester.runAsync(LocalFixture.open))!;
    late LocalFinancialController controller;
    late String debt, scheduleId, account;
    await tester.runAsync(() async {
      account = await f.account('Wallet', '5000.00');
      debt = await f.post('debtImport', {
        'name': 'Varied loan',
        'lender': 'Synthetic lender',
        'debtType': 'installment_loan',
        'amount': '3000.00',
        'principal': '',
      });
      scheduleId = await f.post('debtSchedule', {
        'name': 'Varied schedule',
        'debt': debt,
        'schedule':
            'Installment 1,${_offset(2)},2000.00\n'
            'Installment 2,${_offset(32)},500.00\n'
            'Installment 3,${_offset(62)},500.00',
        'verified': 'true',
        'reference': 'note',
        'frequency': 'monthly',
        'firstDue': _offset(2),
        'splitMode': 'varied',
        'installmentAmount': '',
      });
      await f.post('debtPayment', {
        'name': 'First part',
        'debt': debt,
        'account': account,
        'amount': '2000.00',
        'externalFee': '0.00',
        'reduction': '2000.00',
        'interest': '0.00',
        'fee': '0.00',
        'clearing': '0.00',
        'certainty': 'confirmed_total',
        'scheduleSource': scheduleId,
        'allocations': 'Installment 1,2000.00',
        'unapplied': '0.00',
      });
      controller = LocalFinancialController(f.store, await f.store.snapshot());
    });
    try {
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: SingleChildScrollView(
              child: NativeDebtsScreen(controller: controller),
            ),
          ),
        ),
      );
      await localSettle(tester);
      // Installment 1 is paid, so the next one is 32 days out: no prompt yet.
      expect(
        find.textContaining('different amount for each payment'),
        findsNothing,
      );

      await tester.pumpWidget(
        _app(
          NativeScheduleAmounts(controller: controller, scheduleId: scheduleId),
        ),
      );
      await localSettle(tester);
      expect(find.text('Installment 1'), findsOneWidget);
      expect(find.byKey(const ValueKey('amount-0')), findsNothing);
      expect(find.text('Still owed'), findsOneWidget);
      expect(find.text('Adds up'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('amount-1')), '700.00');
      await tester.pump();
      expect(find.text('₱200.00 too much'), findsOneWidget);
      await tester.pump();
      await localTap(tester, find.widgetWithText(FilledButton, 'Save amounts'));
      expectProblem('add up to ₱1,200.00, but you still owe ₱1,000.00');
      expect(find.text('Amounts saved'), findsNothing);

      await tester.enterText(find.byKey(const ValueKey('amount-2')), '300.00');
      await tester.pump();
      await localTap(tester, find.widgetWithText(FilledButton, 'Save amounts'));
      expect(find.text('Amounts saved'), findsOneWidget);

      final current = controller.snapshot.current.firstWhere(
        (r) => financeType(r) == 'debtSchedule',
      );
      expect(current.number, 2);
      expect(
        current.values['schedule'],
        'Installment 1,${_offset(2)},2000.00\n'
        'Installment 2,${_offset(32)},700.00\n'
        'Installment 3,${_offset(62)},300.00',
      );
      expect(current.values['splitMode'], 'varied');
      expect(
        financeBalance(controller.snapshot, 'debt_liability', 'debt', debt),
        BigInt.from(-100000),
      );
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      await closeWithWidgetClock(tester, f.close);
    }
  });

  testWidgets(
    'the next varying payment prompts for confirmation once it is due soon',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final f = (await tester.runAsync(LocalFixture.open))!;
      late LocalFinancialController controller;
      await tester.runAsync(() async {
        final debt = await f.post('debtImport', {
          'name': 'Soon varied loan',
          'lender': 'Synthetic lender',
          'debtType': 'installment_loan',
          'amount': '1000.00',
          'principal': '',
        });
        await f.post('debtSchedule', {
          'name': 'Soon schedule',
          'debt': debt,
          'schedule':
              'Installment 1,${_offset(3)},600.00\nInstallment 2,${_offset(33)},400.00',
          'verified': 'true',
          'reference': 'note',
          'frequency': 'monthly',
          'firstDue': _offset(3),
          'splitMode': 'varied',
          'installmentAmount': '',
        });
        controller = LocalFinancialController(
          f.store,
          await f.store.snapshot(),
        );
      });
      try {
        await tester.pumpWidget(
          _app(
            Scaffold(
              body: SingleChildScrollView(
                child: NativeDebtsScreen(controller: controller),
              ),
            ),
          ),
        );
        await localSettle(tester);
        expect(find.text('Each payment has its own amount'), findsOneWidget);
        expect(find.text('Check amounts'), findsOneWidget);

        final debt = controller.snapshot.current.firstWhere(
          (r) => r.title == 'Soon varied loan',
        );
        await tester.pumpWidget(
          _app(NativeDebtDetail(controller: controller, debtId: debt.id)),
        );
        await localSettle(tester);
        expect(
          find.textContaining('Check that ₱600.00 is right'),
          findsOneWidget,
        );
        expect(find.text('Update amounts'), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        controller.dispose();
        await closeWithWidgetClock(tester, f.close);
      }
    },
  );

  testWidgets('editing a schedule preloads its saved cadence', (tester) async {
    tester.view.physicalSize = const Size(1000, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final (f, controller, _) = await _open(tester);
    try {
      final schedule = controller.snapshot.current.firstWhere(
        (r) =>
            financeType(r) == 'debtSchedule' &&
            r.values['frequency'] == 'monthly',
      );
      await tester.pumpWidget(
        _app(
          NativeFinanceEditor(
            controller: controller,
            operation: 'financeCorrection',
            title: 'Edit schedule',
            replacing: schedule,
          ),
        ),
      );
      await localSettle(tester);
      expect(dateOf(tester, 'firstDue'), DateTime.parse(_offset(-5)));
      expect(find.text('Monthly'), findsOneWidget);
      expect(find.byKey(const ValueKey('native-intervalDays')), findsNothing);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      await closeWithWidgetClock(tester, f.close);
    }
  });
}
