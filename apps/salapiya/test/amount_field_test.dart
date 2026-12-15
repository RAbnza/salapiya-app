import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/design_system/kit/kit.dart';
import 'package:salapiya/design_system/theme.dart';

/// The amount field (0.9, §6): focus selects the whole amount, typing
/// replaces it, zero is a hint, and away from it the amount reads formatted
/// while the caller's controller keeps the plain amount.
Widget harness(
  List<Widget> children, {
  TargetPlatform platform = TargetPlatform.android,
}) => MaterialApp(
  theme: SalapiyaTheme.build(Brightness.light, platform: platform),
  home: Scaffold(
    body: Padding(
      padding: const EdgeInsets.all(Space.lg),
      child: Column(children: children),
    ),
  ),
);

TextField box(WidgetTester tester, String key) => tester.widget<TextField>(
  find.descendant(
    of: find.byKey(ValueKey(key)),
    matching: find.byType(TextField),
  ),
);

void main() {
  for (final platform in [TargetPlatform.android, TargetPlatform.windows]) {
    group('AmountField on ${platform.name}', () {
      testWidgets('a tap selects the whole amount and typing replaces it', (
        tester,
      ) async {
        final amount = TextEditingController(text: '4166.66');
        final typed = <String>[];
        await tester.pumpWidget(
          harness([
            AmountField(
              key: const ValueKey('amount'),
              label: 'Amount',
              controller: amount,
              onChanged: typed.add,
            ),
          ], platform: platform),
        );
        // Away from it, the prefill reads formatted.
        expect(box(tester, 'amount').controller!.text, '4,166.66');

        await tester.tap(find.byType(TextField));
        await tester.pumpAndSettle();
        final shown = box(tester, 'amount').controller!;
        expect(shown.text, '4166.66');
        expect(shown.selection.start, 0);
        expect(shown.selection.end, '4166.66'.length);

        // Typing over the selection replaces it; the two-decimal guard
        // doesn't refuse the key.
        await tester.enterText(find.byType(TextField), '4166.67');
        await tester.pump();
        expect(find.byKey(const ValueKey('field-note')), findsNothing);
        expect(amount.text, '4166.67');
        expect(typed.last, '4166.67');
      });

      testWidgets('typing a key over the selected value isn’t refused', (
        tester,
      ) async {
        final amount = TextEditingController(text: '4166.66');
        await tester.pumpWidget(
          harness([
            AmountField(
              key: const ValueKey('amount'),
              label: 'Amount',
              controller: amount,
            ),
          ], platform: platform),
        );
        await tester.tap(find.byType(TextField));
        await tester.pumpAndSettle();
        // One key over the whole selection, as a keyboard sends it.
        tester.testTextInput.updateEditingValue(
          const TextEditingValue(
            text: '5',
            selection: TextSelection.collapsed(offset: 1),
          ),
        );
        await tester.pump();
        expect(find.byKey(const ValueKey('field-note')), findsNothing);
        expect(amount.text, '5');
      });

      testWidgets('zero shows as the hint and empty stays empty', (
        tester,
      ) async {
        final fee = TextEditingController();
        await tester.pumpWidget(
          harness([
            AmountField(
              key: const ValueKey('fee'),
              label: 'New fee',
              controller: fee,
              zeroHint: true,
            ),
          ], platform: platform),
        );
        final field = box(tester, 'fee');
        expect(field.controller!.text, isEmpty);
        expect(field.decoration!.hintText, '0.00');
        expect(fee.text, isEmpty);
      });

      testWidgets('after leaving, it reads formatted; the controller stays '
          'plain', (tester) async {
        final amount = TextEditingController();
        final other = TextEditingController();
        await tester.pumpWidget(
          harness([
            AmountField(
              key: const ValueKey('amount'),
              label: 'Amount',
              controller: amount,
            ),
            HelpTextField(
              key: const ValueKey('other'),
              label: 'Notes',
              controller: other,
            ),
          ], platform: platform),
        );
        await tester.tap(
          find.descendant(
            of: find.byKey(const ValueKey('amount')),
            matching: find.byType(TextField),
          ),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.descendant(
            of: find.byKey(const ValueKey('amount')),
            matching: find.byType(TextField),
          ),
          '29166.65',
        );
        await tester.tap(
          find.descendant(
            of: find.byKey(const ValueKey('other')),
            matching: find.byType(TextField),
          ),
        );
        await tester.pumpAndSettle();
        expect(box(tester, 'amount').controller!.text, '29,166.65');
        expect(amount.text, '29166.65');

        // A fill from outside, such as "payment left", reads formatted too.
        amount.text = '1984.7';
        await tester.pump();
        expect(box(tester, 'amount').controller!.text, '1,984.70');
      });
    });
  }

  test('formatted groups thousands and writes two decimals', () {
    expect(AmountField.formatted('29166.65'), '29,166.65');
    expect(AmountField.formatted('5'), '5.00');
    expect(AmountField.formatted('1234567.8'), '1,234,567.80');
    expect(AmountField.formatted('-2500'), '-2,500.00');
    expect(AmountField.formatted('0.5'), '0.50');
    expect(AmountField.formatted(''), '');
    expect(AmountField.formatted('abc'), 'abc');
  });
}
