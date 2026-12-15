import 'package:flutter/material.dart';

import 'menus.dart';

import '../theme.dart';
import 'buttons.dart';
import 'compact_form.dart';
import 'dashboard.dart' show narrowAt;
import 'fields.dart';

/// An exact amount with its unit (§5, since 0.8): "1.5" and "kg". The amount
/// takes up to three decimals and nothing else, as typed ([FieldInput
/// .quantity]); the caller keeps it as text, so it never becomes a floating
/// point number. The unit is a short word: one of [units] from the menu at
/// its end, which names each in full ("Kilogram (kg)") and fills in the short
/// word, or my own. Side by side, or the unit under the amount when the form
/// is narrow or the text is large.
class QuantityField extends StatelessWidget {
  const QuantityField({
    super.key,
    required this.amount,
    required this.unit,
    this.units = const [],
    this.label = 'Amount',
    this.unitLabel = 'Unit',
    this.helper,
    this.errorText,
    this.unitError,
    this.onChanged,
  });
  final TextEditingController amount, unit;

  /// What the field stores, then what the menu says.
  final List<(String, String)> units;
  final String label, unitLabel;
  final String? helper, errorText, unitError;

  /// After either part changes.
  final VoidCallback? onChanged;

  static const _base = Space.xxxl * 6;

  @override
  Widget build(BuildContext context) {
    final amountField = HelpTextField(
      key: const ValueKey('quantity-amount'),
      label: label,
      controller: amount,
      input: FieldInput.quantity,
      helper: helper,
      errorText: errorText,
      onChanged: (_) => onChanged?.call(),
    );
    final unitField = HelpTextField(
      key: const ValueKey('quantity-unit'),
      label: unitLabel,
      controller: unit,
      errorText: unitError,
      hintText: units.isEmpty ? null : 'Example: ${units.first.$1}',
      onChanged: (_) => onChanged?.call(),
      suffix: units.isEmpty
          ? null
          // Its own semantics node, so the menu's button is clipped with the
          // field when a list scrolls it away (the menu and the tooltip are
          // overlay portals, which kept it in the tree on its own).
          : Semantics(
              container: true,
              child: AppMenuAnchor(
                useRootOverlay: true,
                alignmentOffset: const Offset(0, Space.xs),
                menuChildren: [
                  for (final (value, label) in units)
                    MenuItemButton(
                      key: ValueKey('quantity-unit-$value'),
                      trailingIcon: unit.text.trim() == value
                          ? const Icon(Icons.check)
                          : null,
                      onPressed: () {
                        unit.text = value;
                        onChanged?.call();
                      },
                      child: Text(label),
                    ),
                ],
                builder: (context, controller, _) => AppIconButton(
                  icon: Icons.arrow_drop_down,
                  tooltip: 'Choose a unit',
                  onPressed: () => controller.isOpen
                      ? controller.close()
                      : controller.open(),
                ),
              ),
            ),
    );
    return LayoutBuilder(
      builder: (context, box) => narrowAt(context, box.maxWidth, _base)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                amountField,
                SizedBox(height: CompactForm.fieldGap(context)),
                unitField,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: amountField),
                const SizedBox(width: Space.md),
                Expanded(flex: 2, child: unitField),
              ],
            ),
    );
  }
}
