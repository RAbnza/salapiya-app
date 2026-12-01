import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import 'credit_data.dart' show quickTerms, termLabel;

/// The months an account offers (16.7, R20): a toggle per quick length and
/// per length it already offers, then **Custom**, which adds any other
/// length from 1 to 120 as a ticked toggle. Custom lives here, where the
/// account is set up; a purchase on it only picks one of these (my review,
/// 1 December 2026). Add a pay-later account, a card's Edit details, and a
/// plan's Add, Edit and Merge accounts use it.
class MonthsOffered extends StatefulWidget {
  const MonthsOffered({
    super.key,
    required this.label,
    required this.chosen,
    required this.onChanged,
    required this.keyPrefix,
    this.helper,
    this.errorText,
  });
  final String label;
  final List<int> chosen;
  final ValueChanged<List<int>> onChanged;

  /// Each toggle is keyed "‹prefix›-‹months›"; Custom's box and Add follow.
  final String keyPrefix;
  final String? helper, errorText;

  @override
  State<MonthsOffered> createState() => _MonthsOfferedState();
}

class _MonthsOfferedState extends State<MonthsOffered> {
  final box = TextEditingController();
  bool adding = false;
  String? problem;

  @override
  void dispose() {
    box.dispose();
    super.dispose();
  }

  void set(Set<int> next) => widget.onChanged(next.toList()..sort());

  void add() {
    final typed = box.text.trim();
    final n = int.tryParse(typed);
    if (n == null || n < 1 || n > 120 || '$n' != typed) {
      setState(() => problem = 'Enter a number of months, from 1 to 120.');
      return;
    }
    box.clear();
    setState(() {
      adding = false;
      problem = null;
    });
    set({...widget.chosen, n});
  }

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final chosen = widget.chosen.toSet();
    final shown = {...quickTerms, ...chosen}.toList()..sort();
    final note = widget.errorText ?? widget.helper;
    final p = widget.keyPrefix;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(widget.label, style: text.labelMedium),
        const SizedBox(height: Space.xs),
        Wrap(
          spacing: Space.xs,
          runSpacing: Space.xs,
          children: [
            for (final n in shown)
              FilterChip(
                key: ValueKey('$p-$n'),
                label: Text(termLabel(n)),
                selected: chosen.contains(n),
                onSelected: (on) =>
                    set(on ? {...chosen, n} : ({...chosen}..remove(n))),
              ),
            FilterChip(
              key: ValueKey('$p-custom'),
              label: const Text('Custom'),
              selected: adding,
              onSelected: (_) => setState(() {
                adding = !adding;
                problem = null;
              }),
            ),
          ],
        ),
        if (adding) ...[
          SizedBox(height: CompactForm.fieldGap(context)),
          HelpTextField(
            key: ValueKey('$p-custom-number'),
            label: 'How many months?',
            controller: box,
            input: FieldInput.wholeNumber,
            helper: 'From 1 to 120. Add puts it with the others, ticked.',
            errorText: problem,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => add(),
            beside: [
              const SizedBox(width: Space.sm),
              AppButton.secondary(
                'Add',
                key: ValueKey('$p-custom-add'),
                onPressed: add,
              ),
            ],
          ),
        ],
        if (note != null) ...[
          const SizedBox(height: Space.helperGap),
          Text(
            note,
            style: text.bodySmall?.copyWith(
              color: widget.errorText == null
                  ? c.secondary
                  : Theme.of(context).colorScheme.error,
            ),
          ),
        ],
      ],
    );
  }
}

/// A purchase's months as chips, one chosen (my review, 1 December 2026:
/// chips everywhere a purchase picks its months, Log expense included). Its
/// label, helper and error sit as on any field. Each chip is keyed
/// "‹prefix›-‹value›" ("‹prefix›-none" for the empty value).
class MonthsChoice extends StatelessWidget {
  const MonthsChoice({
    super.key,
    required this.label,
    required this.options,
    required this.value,
    required this.onChanged,
    required this.keyPrefix,
    this.helper,
    this.errorText,
    this.required = false,
  });
  final String label;
  final Map<String, String> options;
  final String? value;
  final ValueChanged<String> onChanged;
  final String keyPrefix;
  final String? helper, errorText;
  final bool required;

  @override
  Widget build(BuildContext context) => HelpField(
    label: label,
    helper: helper,
    errorText: errorText,
    required: required,
    child: Wrap(
      spacing: Space.xs,
      runSpacing: Space.xs,
      children: [
        for (final e in options.entries)
          FilterChip(
            key: ValueKey('$keyPrefix-${e.key.isEmpty ? 'none' : e.key}'),
            label: Text(e.value),
            selected: value == e.key,
            onSelected: (_) => onChanged(e.key),
          ),
      ],
    ),
  );
}
