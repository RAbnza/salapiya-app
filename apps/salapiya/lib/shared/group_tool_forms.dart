import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../finance/months_offered.dart';
import '../life/groceries_data.dart';
import '../life/groceries_source.dart' show groceriesOf;
import '../lists/list_model.dart';
import '../local/finance_domain.dart'
    show LocalRuleException, phpDecimal, sumMinor;
import '../app/demo_routes.dart' show openDemoPage;
import 'group_files.dart';
import 'group_plan_data.dart';
import 'group_plan_money.dart';
import 'group_plan_spend.dart';
import 'group_templates.dart';
import 'group_tools.dart';
import 'shared_bill_form.dart';
import 'shared_data.dart';
import 'shared_domain.dart';
import 'shared_hub.dart';
import 'shared_payment_form.dart';
import 'group_page.dart';

/// The forms behind a group's tools (0.8): an item on a list, a task, a
/// note, a plan and its lines, a list itself, and the tools switch. Each is
/// a short form, so a dialog on Windows and a sheet on a phone (§5). They
/// write through the group's lists source; nothing here posts money.

// A form described by its fields, for the lists kind's short forms.

sealed class ToolField {
  const ToolField(this.key, this.label);
  final String key, label;
}

class TextSpec extends ToolField {
  const TextSpec(
    super.key,
    super.label, {
    this.required = false,
    this.lines = 1,
    this.hint,
    this.helper,
    this.suggestions,
  });
  final bool required;
  final int lines;
  final String? hint, helper;

  /// Names to pick from a dropdown instead, with Another provider… for one
  /// typed (a pay-later account's providers, as in Add a pay-later account;
  /// my review, 1 December: a dropdown, not chips). Empty: a text field.
  final List<String> Function(Map<String, String> values)? suggestions;
}

class AmountSpec extends ToolField {
  const AmountSpec(
    super.key,
    super.label, {
    this.helper,
    this.required = false,
  });
  final String? helper;
  final bool required;
}

class DateSpec extends ToolField {
  const DateSpec(super.key, super.label, {this.helper});
  final String? helper;
}

class PickSpec extends ToolField {
  const PickSpec(super.key, super.label, this.options, {this.helper});
  final Map<String, String> options;
  final String? helper;
}

/// How it's paid, as in Log expense (my review, 1 December 2026): a
/// segmented choice of [cash] or Credit & Installments, then the Account
/// when it's an account. Only [key] (the account's id, or empty for cash)
/// is kept.
class PaidWithSpec extends ToolField {
  const PaidWithSpec(
    super.key,
    super.label, {
    required this.cash,
    required this.accounts,
    this.helper,
  });
  final String cash;
  final Map<String, String> accounts;
  final String? helper;
}

class QuantitySpec extends ToolField {
  const QuantitySpec() : super('amount', 'Amount');
}

class SwitchSpec extends ToolField {
  const SwitchSpec(super.key, super.label, {this.note});
  final String? note;
}

/// A month (R17), picked as a month and a year and saved as its first day,
/// with the plan's month number under it when [start] is given. [none] is an
/// empty choice first ("The month after it's received").
class MonthSpec extends ToolField {
  const MonthSpec(super.key, super.label, {this.start, this.none, this.helper});
  final PlanMonth? start;
  final String? none, helper;
}

/// A number of months, 1 to 120 (R17). With [choices] (16.7, R20) they're
/// chips, with Custom for any number.
class TermSpec extends ToolField {
  const TermSpec(
    super.key,
    super.label, {
    this.helper,
    this.required = false,
    this.choices,
  });
  final String? helper;
  final bool required;
  final List<int> Function(Map<String, String> values)? choices;
}

/// The months an account offers (16.7, R20): a toggle chip per length,
/// saved as "1,3,6,12".
class TermsSpec extends ToolField {
  const TermsSpec(super.key, super.label, {this.helper});
  final String? helper;
}

String _months(int n) => n == 1 ? '1 month' : '$n months';

/// A line worked out from what's typed so far, such as a loan's total and
/// interest. [watch] names the fields it reads.
class LiveSpec extends ToolField {
  const LiveSpec(this.line, {this.watch = const []}) : super('', '');
  final String? Function(Map<String, String> values) line;
  final List<String> watch;
}

/// A month picked as Month and Year (16.5 review): two dropdowns side by
/// side, saved as the month's first day, and under them which month of the
/// plan it is ("Month 1 of this plan, which starts in Nov 2026") when the
/// plan's [start] is given. The number is shown, never picked.
class MonthYearField extends StatelessWidget {
  const MonthYearField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.start,
    this.none,
    this.helper,
  });
  final String label;

  /// A month's first day ("2026-11-01"), or empty for [none].
  final String value;
  final ValueChanged<String> onChanged;
  final PlanMonth? start;
  final String? none, helper;

  static const names = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  @override
  Widget build(BuildContext context) {
    final picked = PlanMonth.parse(value);
    final base = start ?? PlanMonth.of(DateTime.now());
    final shown = picked ?? (none == null ? base : null);
    final year = shown?.year ?? base.year;
    final low = (year < base.year ? year : base.year) - 2;
    final high = (year > base.year ? year : base.year) + 6;
    final line = [
      if (shown != null && start != null)
        shown - start! < 0
            ? '${start! - shown} ${start! - shown == 1 ? 'month' : 'months'} before this plan starts, in ${start!.label}.'
            : '${monthNumber(shown, start!)} of this plan, which starts in ${start!.label}.',
      ?helper,
    ].join(' ');
    final month = OptionPicker<String>(
      key: key == null ? null : ValueKey('${(key as ValueKey).value}-month'),
      label: label,
      // Under the month's own box, level with Year's (my review, 1 December
      // 2026: under both, it sat below Year's line).
      helper: line.isEmpty ? null : line,
      style: PickerStyle.dropdown,
      chosenLine: false,
      value: shown == null ? '' : '${shown.month}',
      options: [
        if (none != null) PickerOption(value: '', label: none!),
        for (var i = 1; i <= 12; i++)
          PickerOption(value: '$i', label: names[i - 1]),
      ],
      onChanged: (v) =>
          onChanged(v.isEmpty ? '' : PlanMonth(year, int.parse(v)).day),
    );
    final yearPicker = OptionPicker<String>(
      key: key == null ? null : ValueKey('${(key as ValueKey).value}-year'),
      label: 'Year',
      style: PickerStyle.dropdown,
      chosenLine: false,
      value: '$year',
      disabledReason: shown == null ? 'Choose a month first.' : null,
      options: [
        for (var y = low; y <= high; y++)
          PickerOption(value: '$y', label: '$y'),
      ],
      onChanged: shown == null
          ? null
          : (v) => onChanged(PlanMonth(int.parse(v), shown.month).day),
    );
    // Side by side while the month's box holds its longest choice on one
    // line; stacked, each full width, when it can't (a phone, large text; my
    // review, 1 December 2026: beside Year, "The month after it's bought"
    // took two lines).
    double needs(BuildContext context) {
      final theme = Theme.of(context);
      final input = theme.inputDecorationTheme;
      final scaler = MediaQuery.textScalerOf(context);
      var widest = 0.0;
      for (final label in [?none, ...names]) {
        final painter = TextPainter(
          text: TextSpan(text: label, style: theme.textTheme.bodyLarge),
          textDirection: Directionality.of(context),
          textScaler: scaler,
          maxLines: 1,
        )..layout();
        if (painter.width > widest) widest = painter.width;
        painter.dispose();
      }
      final padding =
          input.contentPadding
              ?.resolve(Directionality.of(context))
              .horizontal ??
          Space.md * 2;
      final chevron = input.suffixIconConstraints?.minWidth ?? Space.target;
      return widest + padding + chevron;
    }

    return LayoutBuilder(
      builder: (context, box) =>
          (box.maxWidth - Space.sm) * 3 / 5 < needs(context)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                month,
                SizedBox(height: CompactForm.fieldGap(context)),
                yearPicker,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: month),
                const SizedBox(width: Space.sm),
                Expanded(flex: 2, child: yearPicker),
              ],
            ),
    );
  }
}

/// Fields shown only while [when] holds for what's chosen so far (R17: an
/// item's months once it's paid on an account).
class WhenSpec extends ToolField {
  const WhenSpec(this.when, this.fields) : super('', '');
  final bool Function(Map<String, String> values) when;
  final List<ToolField> fields;
}

/// Fields most people skip, closed until asked for.
class MoreSpec extends ToolField {
  const MoreSpec(this.fields, {this.open = false}) : super('', 'More details');
  final List<ToolField> fields;
  final bool open;
}

/// What a form's Save does with the values; throws a rule's refusal.
typedef ToolSave = Future<void> Function(Map<String, String> values);

/// Opens a short form and saves through [onSave]. True once saved. A
/// [delete] action shows beside Save, in red, and asks nothing more: lists
/// items, tasks and notes have no history to keep (Lists §3).
Future<bool> showToolForm(
  BuildContext context, {
  required String title,
  required Map<String, String> values,
  required List<ToolField> fields,
  required ToolSave onSave,
  String saveLabel = 'Save',
  String? deleteLabel,
  Future<void> Function()? onDelete,
}) async {
  final form = GlobalKey<_ToolFormState>();
  final result = await showAdaptiveModal<String>(
    context,
    title: title,
    purpose: ModalPurpose.choice,
    body: _ToolForm(key: form, values: values, fields: fields, onSave: onSave),
    primary: ModalAction(
      saveLabel,
      value: 'saved',
      onPressed: () async => await form.currentState?.save() ?? false,
    ),
    extra: onDelete == null
        ? null
        : ModalAction(
            deleteLabel ?? 'Delete',
            value: 'deleted',
            destructive: true,
            onPressed: () async {
              try {
                await onDelete();
                return true;
              } on LocalRuleException catch (e) {
                form.currentState?.problem(e.message);
                return false;
              }
            },
          ),
  );
  return result != null;
}

class _ToolForm extends StatefulWidget {
  const _ToolForm({
    super.key,
    required this.values,
    required this.fields,
    required this.onSave,
  });
  final Map<String, String> values;
  final List<ToolField> fields;
  final ToolSave onSave;
  @override
  State<_ToolForm> createState() => _ToolFormState();
}

class _ToolFormState extends State<_ToolForm> {
  late final values = Map<String, String>.of(widget.values);
  final controllers = <String, TextEditingController>{};
  final errors = <String, String>{};
  String? overall;

  TextEditingController controller(String key) =>
      controllers[key] ??= TextEditingController(text: values[key] ?? '');

  @override
  void dispose() {
    for (final c in controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void problem(String message) => setState(() => overall = message);

  /// An item's Months: chips, as in Log expense (my review, 1 December), of
  /// the account's lengths only, plus one it was saved with
  /// that the account no longer offers; Custom is in the account's setup.
  /// None is one payment, the month after (R17).
  Widget termChoices(TermSpec f, List<int> offered) {
    final n = int.tryParse(controller(f.key).text.trim());
    final choices = {...offered, ?n}.toList()..sort();
    return MonthsChoice(
      key: ValueKey('tool-${f.key}'),
      keyPrefix: 'tool-${f.key}',
      label: f.label,
      required: f.required,
      helper: f.helper ?? formHelp(f.key, f.label),
      errorText: errors[f.key],
      value: n == null ? '' : '$n',
      options: {
        if (!f.required) '': 'One payment',
        for (final t in choices) '$t': _months(t),
      },
      onChanged: (v) => setState(() => controller(f.key).text = v),
    );
  }

  /// Text fields whose name is typed after Another provider….
  final _typed = <String>{};

  /// A text field; with [TextSpec.suggestions], a dropdown of them and
  /// Another provider…, which opens the field for its name.
  Widget textField(TextSpec f) {
    final names = f.suggestions?.call(values) ?? const <String>[];
    final now = controller(f.key).text.trim();
    final other =
        names.isNotEmpty &&
        (_typed.contains(f.key) || (now.isNotEmpty && !names.contains(now)));
    final field = HelpTextField(
      key: ValueKey('tool-${f.key}'),
      label: names.isEmpty ? f.label : '${f.label}’s name',
      controller: controller(f.key),
      required: f.required,
      maxLines: f.lines,
      hintText: f.hint,
      helper: names.isEmpty
          ? f.helper ?? formHelp(f.key, f.label)
          : 'As it shows in its app.',
      errorText: errors[f.key],
    );
    if (names.isEmpty) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        OptionPicker<String>(
          key: ValueKey('tool-${f.key}-pick'),
          label: f.label,
          style: PickerStyle.dropdown,
          required: f.required,
          helper: 'Pick it, or Another provider… to type its name.',
          errorText: other ? null : errors[f.key],
          value: other ? 'other' : (names.contains(now) ? now : null),
          options: [
            for (final p in names) PickerOption(value: p, label: p),
            const PickerOption(value: 'other', label: 'Another provider…'),
          ],
          onChanged: (v) => setState(() {
            if (v == 'other') {
              _typed.add(f.key);
              if (names.contains(now)) controller(f.key).text = '';
            } else {
              _typed.remove(f.key);
              controller(f.key).text = v;
            }
          }),
        ),
        if (other) ...[SizedBox(height: CompactForm.fieldGap(context)), field],
      ],
    );
  }

  /// How it's paid: the segmented choice, then the Account on an account.
  Widget paidWith(PaidWithSpec f) {
    final id = values[f.key] ?? '';
    final onAccount = id.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        OptionPicker<String>(
          key: ValueKey('tool-${f.key}-paid'),
          label: f.label,
          style: PickerStyle.segmented,
          helper: f.helper ?? formHelp(f.key, f.label),
          value: onAccount ? 'account' : 'cash',
          options: [
            PickerOption(value: 'cash', label: f.cash),
            const PickerOption(
              value: 'account',
              label: 'Credit & Installments',
            ),
          ],
          onChanged: (v) => setState(
            () => values[f.key] = v == 'account' ? f.accounts.keys.first : '',
          ),
        ),
        if (onAccount) ...[
          SizedBox(height: CompactForm.fieldGap(context)),
          OptionPicker<String>(
            key: ValueKey('tool-${f.key}'),
            label: 'Account',
            style: PickerStyle.dropdown,
            required: true,
            helper: 'Its months come from what it offers.',
            value: id,
            options: [
              for (final e in f.accounts.entries)
                PickerOption(value: e.key, label: e.value),
            ],
            onChanged: (v) => setState(() => values[f.key] = v),
          ),
        ],
      ],
    );
  }

  Widget termsChips(TermsSpec f) => KeyedSubtree(
    key: ValueKey('tool-${f.key}'),
    child: MonthsOffered(
      keyPrefix: 'tool-${f.key}',
      label: f.label,
      chosen: [
        for (final p in (values[f.key] ?? '').split(',')) ?int.tryParse(p),
      ],
      helper: f.helper,
      onChanged: (next) => setState(() => values[f.key] = next.join(',')),
    ),
  );

  Iterable<ToolField> get all => _flat(widget.fields);
  Iterable<ToolField> _flat(List<ToolField> fields) sync* {
    for (final f in fields) {
      if (f is MoreSpec) {
        yield* _flat(f.fields);
      } else if (f is WhenSpec) {
        if (shown(f)) yield* _flat(f.fields);
      } else {
        yield f;
      }
    }
  }

  bool shown(ToolField f) => f is! WhenSpec || f.when(values);

  /// Reads the fields, checks them, and saves. Says whether to close.
  Future<bool> save() async {
    for (final e in controllers.entries) {
      values[e.key] = e.value.text.trim();
    }
    errors.clear();
    for (final f in all) {
      final v = values[f.key] ?? '';
      if (f is TextSpec && f.required && v.isEmpty) {
        errors[f.key] = 'Enter ${f.label.toLowerCase()}.';
      }
      if (f is TextSpec && f.key == 'link' && v.isNotEmpty && !_link(v)) {
        errors[f.key] = 'Enter a link that starts with https://.';
      }
      if (f is TextSpec && f.key == 'links' && v.isNotEmpty) {
        final lines = [
          for (final l in v.split('\n'))
            if (l.trim().isNotEmpty) l.trim(),
        ];
        if (lines.length > 10 || !lines.every(_link)) {
          errors[f.key] =
              'Up to 10 links, one per line, each starting with https://.';
        } else {
          values[f.key] = lines.join('\n');
        }
      }
      if (f is AmountSpec) {
        if (v.isEmpty) {
          if (f.required) errors[f.key] = 'Enter an amount.';
        } else {
          final a = typedAmount(v);
          if (a == null || a < BigInt.zero) {
            errors[f.key] = 'Enter an amount like 1500.00.';
          } else {
            values[f.key] = phpDecimal(a);
          }
        }
      }
      if (f is QuantitySpec && v.isNotEmpty && quantityMilli(v) == null) {
        errors['amount'] = 'Enter an amount like 1.5, up to three decimals.';
      }
      if (f is MonthSpec && v.isEmpty && f.none == null) {
        values[f.key] = (f.start ?? PlanMonth.of(DateTime.now())).day;
      }
      if (f is TermSpec) {
        final n = int.tryParse(v);
        if (v.isEmpty) {
          if (f.required) errors[f.key] = 'Enter how many months.';
        } else if (n == null || n < 1 || n > 120 || '$n' != v) {
          errors[f.key] = 'Enter a number of months from 1 to 120.';
        }
      }
    }
    if (errors.isNotEmpty) {
      setState(() => overall = null);
      return false;
    }
    try {
      await widget.onSave(values);
      return true;
    } on LocalRuleException catch (e) {
      setState(() => overall = e.message);
      return false;
    }
  }

  static bool _link(String v) =>
      RegExp(r'^https?://[^\s@/]+(/\S*)?$').hasMatch(v);

  Widget field(ToolField f) => switch (f) {
    TextSpec() => textField(f),
    PaidWithSpec() => paidWith(f),
    AmountSpec() => AmountField(
      key: ValueKey('tool-${f.key}'),
      label: f.label,
      controller: controller(f.key),
      helper: f.helper ?? formHelp(f.key, f.label),
      required: f.required,
      errorText: errors[f.key],
    ),
    DateSpec() => DateField(
      key: ValueKey('tool-${f.key}'),
      label: f.label,
      helper: f.helper ?? formHelp(f.key, f.label),
      value: DateTime.tryParse(values[f.key] ?? ''),
      onChanged: (d) => setState(
        () => values[f.key] = d == null
            ? ''
            : d.toIso8601String().substring(0, 10),
      ),
    ),
    PickSpec() => OptionPicker<String>(
      key: ValueKey('tool-${f.key}'),
      label: f.label,
      style: PickerStyle.dropdown,
      helper: f.helper ?? formHelp(f.key, f.label),
      value: values[f.key] ?? '',
      options: [
        for (final e in f.options.entries)
          PickerOption(value: e.key, label: e.value),
      ],
      onChanged: (v) => setState(() => values[f.key] = v),
    ),
    MonthSpec() => MonthYearField(
      key: ValueKey('tool-${f.key}'),
      label: f.label,
      value: values[f.key] ?? '',
      start: f.start,
      none: f.none,
      helper: f.helper ?? formHelp(f.key, f.label),
      onChanged: (v) => setState(() => values[f.key] = v),
    ),
    TermSpec(choices: final choices?) => termChoices(f, choices(values)),
    TermsSpec() => termsChips(f),
    TermSpec() => HelpTextField(
      key: ValueKey('tool-${f.key}'),
      label: f.label,
      controller: controller(f.key),
      required: f.required,
      keyboardType: TextInputType.number,
      helper: f.helper ?? formHelp(f.key, f.label),
      errorText: errors[f.key],
    ),
    LiveSpec() => ListenableBuilder(
      listenable: Listenable.merge([for (final k in f.watch) controller(k)]),
      builder: (context, _) {
        final line = f.line({
          ...values,
          for (final k in f.watch) k: controller(k).text.trim(),
        });
        return line == null
            ? const SizedBox.shrink()
            : InlineNotice(line, key: const ValueKey('tool-live'));
      },
    ),
    QuantitySpec() => QuantityField(
      key: const ValueKey('tool-amount'),
      amount: controller('amount'),
      unit: controller('unit'),
      units: groceryUnits,
      errorText: errors['amount'],
    ),
    SwitchSpec() => SwitchRow(
      label: f.label,
      note: f.note ?? formHelp(f.key, f.label),
      switchKey: ValueKey('tool-${f.key}'),
      value: values[f.key] == 'true',
      onChanged: (on) => setState(() => values[f.key] = '$on'),
    ),
    MoreSpec() => FormMoreDetails(
      open: f.open || _flat(f.fields).any((x) => errors.containsKey(x.key)),
      children: [
        for (final x in f.fields)
          if (shown(x)) ...[
            SizedBox(height: CompactForm.fieldGap(context)),
            field(x),
          ],
      ],
    ),
    WhenSpec() => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, x) in f.fields.indexed) ...[
          if (i > 0) SizedBox(height: CompactForm.fieldGap(context)),
          field(x),
        ],
      ],
    ),
  };

  @override
  Widget build(BuildContext context) => CompactForm(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (overall != null) ...[
          InlineNotice(overall!, tone: NoticeTone.error, live: true),
          SizedBox(height: CompactForm.fieldGap(context)),
        ],
        for (final (i, f) in widget.fields.indexed)
          if (shown(f)) ...[
            if (i > 0) SizedBox(height: CompactForm.fieldGap(context)),
            field(f),
          ],
      ],
    ),
  );
}

// The flows.

/// What a group's tools open, from any tab or from New.
class GroupToolFlows {
  const GroupToolFlows(this.hub, this.group);
  final SharedHub hub;
  final SharedGroup group;
  SharedSource get source => hub.source();
  GroupToolsSource get tools => hub.toolsFor(group);

  /// Where this group's attachments live (R14).
  AttachmentStore get files => hub.files;
  String? get me => group.participant(source.actor ?? '');
  ToolRights get rights => ToolRights(group, me, source.actor);

  /// Who can be doing a task or handling an item: everyone active in the
  /// group, people who aren't registered too. They're named; they can't act.
  Map<String, String> people(String none) => {
    '': none,
    for (final p in group.people.entries)
      if (p.value['active'] == true) p.key: personLabel(group, p.key, me),
  };

  /// The group's open plans, for a list that counts toward one.
  Map<String, String> plans() => {
    '': 'None',
    for (final d in tools.docs('groupPlan')) d.id: GroupPlan(d, const []).name,
  };

  Future<void> _tell(BuildContext context, String message) =>
      showAdaptiveModal<void>(
        context,
        title: 'That didn’t work',
        body: Text(message),
        primary: null,
        secondary: const ModalAction.cancel(label: 'Close'),
      );

  /// Runs a write that has no form, saying what refused it.
  Future<void> run(BuildContext context, Future<void> Function() write) async {
    try {
      await write();
    } on LocalRuleException catch (e) {
      if (context.mounted) await _tell(context, e.message);
    }
  }

  // Lists.

  /// New list (Simpler groups, picked 25 November): what kind, said plainly
  /// with examples, and presets that fill in the name and the kind. Things to
  /// buy can be part of a plan ([plan] starts it there).
  Future<void> newList(BuildContext context, {String plan = ''}) async {
    final form = GlobalKey<_NewListFormState>();
    await showAdaptiveModal<bool>(
      context,
      title: 'New list',
      purpose: ModalPurpose.choice,
      body: _NewListForm(key: form, flows: this, plan: plan),
      primary: ModalAction(
        'Add list',
        value: true,
        onPressed: () async => await form.currentState?.save() ?? false,
      ),
    );
  }

  Future<void> editList(BuildContext context, ThingsList l) => showToolForm(
    context,
    title: 'Edit list',
    values: {'name': l.name, 'plan': l.plan, 'notes': l.notes},
    fields: [
      const TextSpec('name', 'Name', required: true),
      if (groupHas(group, GroupTool.plan))
        PickSpec('plan', 'Part of a plan', {
          ...plans(),
          if (l.plan.isNotEmpty && !plans().containsKey(l.plan))
            l.plan: 'A finished plan',
        }),
      const TextSpec('notes', 'Notes', lines: 3),
    ],
    onSave: (v) => tools.saveList('groupList', {
      'name': cleanName(v['name']!),
      'notes': v['notes']!,
      'plan': v['plan'] ?? l.plan,
    }, was: l.doc),
  );

  /// An item on a "things to buy" list: only a name is needed. Add with
  /// details opens with More details already open ([details]).
  Future<void> thing(
    BuildContext context,
    ThingsList l, {
    ListItem? item,
    bool details = false,
  }) {
    final f = item?.fields ?? const <String, String>{};
    final mayDelete = item != null && rights.owns(item.createdBy);
    // On a plan's list (R17): where it's bought, its phase, who it's for,
    // options of one thing, and for admins how it's paid.
    final planDoc = l.plan.isEmpty ? null : tools.doc(l.plan);
    final plan = planDoc == null
        ? null
        : GroupPlan(planDoc, tools.items(planDoc.id));
    final start =
        PlanMonth.parse(plan?.start ?? '') ?? PlanMonth.of(DateTime.now());
    final accounts = plan == null
        ? const <PlanAccount>[]
        : [
            for (final d in tools.planAccounts(plan.id))
              if (PlanAccount(d, const []) case final a when !a.cash && !a.loan)
                a,
          ];
    final phases = <String>{
      for (final x in tools.things)
        if (plan != null && x.plan == plan.id)
          for (final i in x.items)
            if ((i.fields['phase'] ?? '').isNotEmpty) i.fields['phase']!,
    };
    final self = item?.id ?? '';
    final others = {
      '': 'Not an option',
      if ((f['options'] ?? '') == self && self.isNotEmpty)
        self: 'Has options: this is the first',
      for (final i in l.items)
        if (i.id != self) i.id: i.title,
    };
    final optionOf = (f['options'] ?? '').isEmpty
        ? ''
        : others.containsKey(f['options'])
        ? f['options']!
        : l.items
                  .where(
                    (i) => i.id != self && i.fields['options'] == f['options'],
                  )
                  .firstOrNull
                  ?.id ??
              '';
    String accountLabel(PlanAccount a) => [
      a.name.isEmpty ? a.type.label : a.name,
      if (a.holder.isNotEmpty) personLabel(group, a.holder, me),
    ].join(' · ');
    final amount = source.amount;
    return showToolForm(
      context,
      title: item == null ? 'Add to ${l.name}' : 'Edit item',
      saveLabel: item == null ? 'Add item' : 'Save item',
      values: thingFields({
        ...f,
        'status': f['status'] ?? 'toBuy',
        'options': optionOf,
      }),
      fields: [
        const TextSpec(
          'name',
          'Item',
          required: true,
          hint: 'Example: refrigerator',
        ),
        // How it's paid sits up front since 16.7's review, so it's found;
        // only admins set it (R17).
        if (plan != null && rights.admin && accounts.isNotEmpty) ...[
          PaidWithSpec(
            'account',
            'How it’s paid',
            cash: 'The plan’s cash',
            accounts: {for (final a in accounts) a.id: accountLabel(a)},
            helper: 'The plan’s cash, or a card or pay-later account on it.',
          ),
          // Months, Monthly payment, First payment, as in Log expense (my
          // review, 1 December).
          WhenSpec((v) => (v['account'] ?? '').isNotEmpty, [
            TermSpec(
              'months',
              'Months',
              helper: 'One payment, the month after, or a length it offers.',
              // The account's lengths, in a dropdown (16.7; my review, 1
              // December: chips here, a dropdown in Log expense).
              choices: (v) =>
                  accounts
                      .where((a) => a.id == (v['account'] ?? ''))
                      .firstOrNull
                      ?.choices ??
                  const [1, 3, 6, 12, 24],
            ),
            const AmountSpec(
              'monthly',
              'Monthly payment',
              helper: 'As the provider’s app shows it.',
            ),
            MonthSpec(
              'first',
              'First payment',
              start: start,
              none: 'The month after it’s bought',
            ),
            LiveSpec(watch: const ['price', 'amount', 'months', 'monthly'], (
              v,
            ) {
              final i = PlanItem.of(thingFields(v), start: start);
              final total = i.total, extra = i.extra;
              if (total == null || !i.overTime) return null;
              if (source.hidden) return 'The total shows here.';
              return [
                'Total ${amount(total)}',
                if (extra != null && extra != BigInt.zero)
                  i.rounding
                      ? 'Rounding ${extra.isNegative ? '−' : '+'}${amount(extra.abs())}'
                      : 'Interest and fees ${amount(extra)}',
                if (extra == BigInt.zero) 'No interest',
              ].join(' · ');
            }),
          ]),
        ],
        MoreSpec(open: item != null || details, [
          const QuantitySpec(),
          const AmountSpec(
            'price',
            'Estimated price',
            helper: 'For one. An estimate, never a record of money.',
          ),
          const TextSpec('link', 'Link', hint: 'Example: https://…'),
          PickSpec('handler', 'Who’s handling it', people('Nobody yet')),
          const PickSpec('status', 'Status', {
            'toBuy': 'To buy',
            'bought': 'Bought',
            'notDoing': 'Not doing',
          }),
          const PickSpec('priority', 'Priority', {
            'high': 'High',
            'normal': 'Medium',
            'low': 'Low',
          }),
          if (plan != null) ...[
            const TextSpec('store', 'Store', hint: 'Example: IKEA'),
            TextSpec(
              'phase',
              'Phase',
              hint: 'Example: Moving day',
              helper: phases.isEmpty
                  ? 'Optional. Groups items by when they’re needed.'
                  : 'In this plan: ${(phases.toList()..sort()).join(', ')}.',
            ),
            PickSpec(
              'person',
              'For',
              people('Everyone'),
              helper: 'An item for one person counts toward their budget, not the group’s totals.',
            ),
            const DateSpec(
              'date',
              'Bought on',
              helper: 'Or when it’s planned. Cash counts in this month.',
            ),
            if (plan.lines.isNotEmpty)
              PickSpec('line', 'Planned spending', {
                '': 'Not on a line',
                for (final x in plan.lines) x.id: x.title,
              }, helper: 'Counts its price toward this line in Budgets.'),
            PickSpec(
              'options',
              'Option of',
              others,
              helper:
                  'Compare several for one thing; only the chosen one counts.',
            ),
            WhenSpec((v) => (v['options'] ?? '').isNotEmpty, const [
              SwitchSpec('final', 'The one we chose'),
            ]),
          ],
          const TextSpec('notes', 'Notes', lines: 3),
        ]),
      ],
      onSave: (v) async {
        final next = {...f, ...v, 'name': cleanName(v['name']!)};
        final acct = accounts
            .where((a) => a.id == (next['account'] ?? ''))
            .firstOrNull;
        if (acct == null) {
          if (rights.admin) {
            next['months'] = next['monthly'] = next['first'] = '';
            next['account'] = '';
          }
        } else {
          if ((next['months'] ?? '').isEmpty && acct.months != null) {
            next['months'] = '${acct.months}';
          }
          if ((next['months'] ?? '').isNotEmpty &&
              (next['monthly'] ?? '').isEmpty) {
            throw const LocalRuleException(
              'Enter the monthly payment as the provider’s app shows it.',
            );
          }
        }
        // Options of one thing share the first one's id; only one is final.
        final pick = next['options'] ?? '';
        if (pick.isNotEmpty && pick != self) {
          final first = l.items.where((i) => i.id == pick).firstOrNull;
          final key = first == null
              ? pick
              : (first.fields['options'] ?? '').isEmpty
              ? first.id
              : first.fields['options']!;
          next['options'] = key;
          if (first != null && (first.fields['options'] ?? '').isEmpty) {
            await tools.saveItem(
              l.id,
              thingFields({...first.fields, 'options': key}),
              was: first,
            );
          }
        }
        if ((next['options'] ?? '').isEmpty) next['final'] = 'false';
        final saved = await tools.saveItem(l.id, thingFields(next), was: item);
        if (next['final'] == 'true') {
          final now = tools.things.where((x) => x.id == l.id).firstOrNull;
          for (final o in now?.items ?? const <ListItem>[]) {
            if (o.id != saved &&
                o.fields['options'] == next['options'] &&
                o.fields['final'] == 'true') {
              await tools.saveItem(
                l.id,
                thingFields({...o.fields, 'final': 'false'}),
                was: o,
              );
            }
          }
        }
      },
      onDelete: mayDelete ? () => tools.deleteItem(item) : null,
      deleteLabel: 'Delete item',
    );
  }

  /// Add as a shared expense (review 1): one expense for the ticked items,
  /// as one receipt. Named from them, the estimates summed when every one
  /// has a price, its plan filled in and shown, and Paid by a keeper of
  /// that plan when it has one (me if I'm one). Saving marks every item
  /// Bought with the bill's id.
  Future<void> addAsExpense(
    BuildContext context,
    ThingsList l,
    List<ListItem> items,
  ) {
    final estimates = [for (final i in items) lineEstimate(i.fields)];
    final priced = estimates.every((e) => e != null);
    final total = priced
        ? estimates.fold<BigInt>(
            BigInt.zero,
            (a, e) => a + Estimate(e!).centavos,
          )
        : null;
    final name = items.length == 1
        ? items.single.title
        : items.length <= 3
        ? items.map((i) => i.title).join(', ')
        : '${l.name} \u00b7 ${items.length} items';
    final plan = l.plan.isEmpty
        ? null
        : [
            for (final d in tools.docs('groupPlan'))
              if (d.id == l.plan) GroupPlan(d, tools.items(d.id)),
          ].firstOrNull;
    // A plan's list is paid from the plan's money (review 4).
    if (plan != null) {
      return spendFromPlan(
        context,
        plan,
        name: name,
        total: total,
        items: items,
        onSaved: (bill) async {
          for (final i in items) {
            await tools.bought(i, bill);
          }
        },
      );
    }
    final keepers = [
      for (final k in plan?.keepers ?? const <String>[])
        if (group.active(k)) k,
    ];
    final payer = keepers.isEmpty
        ? null
        : keepers.contains(me)
        ? me
        : keepers.first;
    return openDemoPage<void>(
      context,
      SharedBillForm(
        hub: hub,
        group: group,
        prefill: {
          'name': name,
          if (total != null) 'total': phpDecimal(total),
          if (l.plan.isNotEmpty) 'plan': l.plan,
          'payer': ?payer,
        },
        onSaved: (bill) async {
          for (final i in items) {
            await tools.bought(i, bill);
          }
        },
      ),
      'shared/editor',
      title: 'Add shared expense',
    );
  }

  /// Spend from the plan (review 4): something bought with the money a
  /// keeper holds; no split to work out.
  Future<void> spendFromPlan(
    BuildContext context,
    GroupPlan plan, {
    String name = '',
    BigInt? total,
    ValueChanged<String>? onSaved,
    bool asItem = false,
    List<ListItem> items = const [],
  }) => openDemoPage<void>(
    context,
    PlanSpendForm(
      hub: hub,
      group: group,
      plan: plan,
      name: name,
      total: total,
      onSaved: onSaved,
      asItem: asItem,
      items: items,
    ),
    'shared/editor',
    title: PlanSpendForm.title,
  );

  /// A keeper's own contribution to a plan (review 4, R16): an amount, a
  /// date and a note, saved on the plan. It moves no balance. Only its
  /// keeper changes it.
  Future<void> ownContribution(
    BuildContext context,
    GroupPlan plan, {
    ListItem? item,
  }) => showToolForm(
    context,
    title: item == null ? 'Log my own contribution' : 'Edit my contribution',
    saveLabel: item == null ? 'Log it' : 'Save',
    values: {
      'amount': item?.fields['amount'] ?? '',
      'date': item?.fields['date'] ?? source.today,
      'notes': item?.fields['notes'] ?? '',
    },
    fields: const [
      AmountSpec(
        'amount',
        'Amount',
        helper: 'What you put in yourself. It\u2019s already with you, so nothing is paid.',
      ),
      DateSpec('date', 'Date'),
      TextSpec('notes', 'Note', hint: 'Example: from my salary'),
    ],
    onSave: (v) async {
      final amount = priceCentavos(v['amount'] ?? '');
      if (amount == null || amount <= BigInt.zero) {
        throw const LocalRuleException('Enter the amount, like 3333.33.');
      }
      final list =
          tools
              .docs('groupPlanOwn')
              .where((d) => d.fields['plan'] == plan.id)
              .firstOrNull
              ?.id ??
          await tools.saveList('groupPlanOwn', {'plan': plan.id});
      await tools.saveItem(list, {
        'amount': v['amount']!,
        'date': (v['date'] ?? '').isEmpty ? source.today : v['date']!,
        'notes': cleanName(v['notes'] ?? ''),
      }, was: item);
    },
    onDelete: item == null ? null : () => tools.deleteItem(item),
    deleteLabel: 'Delete',
  );

  /// List › its menu: edit, finish (archive), bring back, delete.
  Future<void> archive(BuildContext context, ListDoc d, bool archived) =>
      run(context, () => tools.archive(d, archived));
  Future<void> delete(BuildContext context, ListDoc d) =>
      run(context, () => tools.deleteList(d));

  /// Move a list here (S8): one of my open shopping lists becomes the
  /// group's, ticks kept, and leaves my lists.
  Future<void> moveHere(BuildContext context) async {
    final mine = groceriesOf(hub.session);
    final open = mine.open;
    if (open.isEmpty) {
      await _tell(context, 'You have no open shopping lists to move.');
      return;
    }
    final picked = await showAdaptiveModal<String>(
      context,
      title: 'Move a list here',
      purpose: ModalPurpose.choice,
      primary: null,
      body: Builder(
        builder: (context) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'It leaves your lists and everyone in ${group.name} can see and change it.',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: CraftTheme.of(context).secondary),
            ),
            const SizedBox(height: Space.sm),
            ListGroup(
              children: [
                for (final l in open)
                  AdaptiveRow(
                    key: ValueKey('move-${l.id}'),
                    title: l.name,
                    subtitle: '${l.items.length} items',
                    onTap: () => Navigator.pop(context, l.id),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
    final l = open.where((x) => x.id == picked).firstOrNull;
    if (l == null || !context.mounted) return;
    await run(context, () async {
      final id = await tools.saveList('grocery', {...l.doc.fields});
      for (final i in l.items) {
        final made = await tools.writeItem(id, itemFields('grocery', i.fields));
        if (i.done) await tools.writeTick(made, true);
      }
      await tools.load();
      await mine.archive(l, true);
      final archived = mine.list(l.id);
      if (archived != null) await mine.delete(archived);
    });
  }

  /// Copy to my lists: the group's shopping list as a new open list of mine.
  Future<void> copyToMine(BuildContext context, GroceryList l) =>
      run(context, () async => await groceriesOf(hub.session).copyList(l));

  // Tasks.

  Future<void> task(BuildContext context, {GroupTask? t}) {
    final mayDelete = t != null && rights.owns(t.item.createdBy);
    return showToolForm(
      context,
      title: t == null ? 'Add a task' : 'Edit task',
      saveLabel: t == null ? 'Add task' : 'Save task',
      values: taskFields(t?.item.fields ?? {'assignee': me ?? ''}),
      fields: [
        const TextSpec(
          'title',
          'Task',
          required: true,
          hint: 'Example: call the plumber',
        ),
        PickSpec('assignee', 'Assigned to', people('Anyone')),
        const PickSpec('priority', 'Priority', {
          'high': 'High',
          'normal': 'Medium',
          'low': 'Low',
        }),
        const DateSpec(
          'due',
          'Due date',
          helper: 'It shows on the Calendar of whoever it’s assigned to.',
        ),
        const MoreSpec([TextSpec('notes', 'Notes', lines: 3)]),
      ],
      onSave: (v) => tools.saveTask({
        ...?t?.item.fields,
        ...v,
        'title': cleanName(v['title']!),
      }, was: t),
      onDelete: mayDelete ? () => tools.deleteItem(t.item) : null,
      deleteLabel: 'Delete task',
    );
  }

  Future<void> tickTask(BuildContext context, GroupTask t, bool done) =>
      run(context, () => tools.tick(t.item, done));

  // Notes.

  Future<void> note(BuildContext context, {ListItem? n}) {
    final mayDelete = n != null && rights.owns(n.createdBy);
    return showToolForm(
      context,
      title: n == null ? 'New note' : 'Edit note',
      saveLabel: n == null ? 'Add note' : 'Save note',
      values: noteFields(n?.fields ?? const {}),
      fields: const [
        TextSpec(
          'title',
          'Title',
          required: true,
          hint: 'Example: contractor numbers',
        ),
        TextSpec('text', 'Note', lines: 6, helper: 'Up to 5,000 characters.'),
        TextSpec('links', 'Links', lines: 3, helper: 'One per line, up to 10.'),
        SwitchSpec('pinned', 'Pin it', note: 'Pinned notes come first.'),
      ],
      onSave: (v) =>
          tools.saveNote({...v, 'title': cleanName(v['title']!)}, was: n),
      onDelete: mayDelete ? () => tools.deleteItem(n) : null,
      deleteLabel: 'Delete note',
    );
  }

  // The plan.

  /// A plan's name, description, target and planned shares: admins only.
  /// The target can wait (Simpler groups); with [figures], Edit plan offers
  /// the plan's estimate so far as one.
  Future<void> plan(
    BuildContext context, {
    GroupPlan? p,
    PlanFigures? figures,
  }) async {
    final form = GlobalKey<_PlanFormState>();
    await showAdaptiveModal<bool>(
      context,
      title: p == null ? 'New plan' : 'Edit plan',
      purpose: ModalPurpose.choice,
      body: _PlanForm(key: form, flows: this, plan: p, figures: figures),
      primary: ModalAction(
        p == null ? 'Add plan' : 'Save plan',
        value: true,
        onPressed: () async => await form.currentState?.save() ?? false,
      ),
      extra: p == null
          ? null
          : ModalAction(
              p.archived ? 'Bring back' : 'Finish this plan',
              value: true,
              onPressed: () async {
                await run(context, () => tools.archive(p.doc, !p.archived));
                return true;
              },
            ),
    );
  }

  /// Planned spending: a line of the plan (Food, Venue): admins only.
  Future<void> line(
    BuildContext context,
    GroupPlan p, {
    ListItem? line,
  }) => showToolForm(
    context,
    title: line == null ? 'Add to planned spending' : 'Edit planned spending',
    values: {
      'name': line?.fields['name'] ?? '',
      'amount': line?.fields['amount'] ?? '',
      'position': line?.fields['position'] ?? '${p.lines.length}',
    },
    fields: const [
      TextSpec('name', 'What it’s for', required: true, hint: 'Example: food'),
      AmountSpec('amount', 'Planned amount'),
    ],
    onSave: (v) => tools.saveItem(p.id, {
      'name': cleanName(v['name']!),
      'amount': v['amount']!,
      'position': v['position']!,
    }, was: line),
    onDelete: line == null ? null : () => tools.deleteItem(line),
    deleteLabel: 'Delete',
  );

  /// Log a contribution: a payment between members, tagged to the plan.
  Future<void> contribution(BuildContext context, GroupPlan p) =>
      openDemoPage<void>(
        context,
        SharedPaymentForm(hub: hub, group: group, plan: p.id),
        'shared/editor',
        title: SharedPaymentForm.title,
      );

  // Repeating bills.

  /// Adds a due period's bill: the normal form, filled in and dated its day.
  Future<void> addReady(BuildContext context, ReadyBill r) {
    final t = r.template;
    final shares = t.shares;
    final active = [
      for (final p in group.people.entries)
        if (p.value['active'] == true) p.key,
    ];
    final inBill = shares.isEmpty ? active : shares.keys.toList();
    return openDemoPage<void>(
      context,
      SharedBillForm(
        hub: hub,
        group: group,
        template: t.tag(r.due),
        prefill: {
          'name': t.title,
          'total': t.amount,
          'date': r.due,
          if (active.contains(t.payer)) 'payer': t.payer,
          'method': t.split == 'equal' ? 'equal' : 'exact',
          for (final p in active)
            'include:$p': inBill.contains(p) ? 'yes' : 'no',
          if (t.split != 'equal')
            for (final e in shares.entries) 'share:${e.key}': e.value,
        },
      ),
      'shared/editor',
      title: 'Add shared expense',
    );
  }

  Future<void> stopRepeating(BuildContext context, BillTemplate t) =>
      run(context, () => tools.archive(t.doc, true));

  /// Bills › Repeating bills: each one, what it repeats, and Stop repeating.
  Future<void> openRepeating(BuildContext context) => openDemoPage<void>(
    context,
    ListenableBuilder(
      listenable: hub,
      builder: (context, _) {
        final amount = source.amount;
        final templates = [
          for (final d in tools.docs('billTemplate')) BillTemplate(d),
        ];
        return GroupPage(
          title: 'Repeating bills',
          caption:
              'Each due period shows as ready to add. Nothing adds itself.',
          child: SurfaceCard(
            child: templates.isEmpty
                ? const EmptyState(
                    icon: Icons.event_repeat_outlined,
                    title: 'No repeating bills',
                    message: 'Choose Repeats under More details on Add shared expense.',
                  )
                : ListGroup(
                    children: [
                      for (final t in templates)
                        AdaptiveRow(
                          key: ValueKey('repeating-${t.id}'),
                          title: t.title,
                          subtitle: t.repeats,
                          trailing: MoneyAmount(
                            source.hidden
                                ? null
                                : amount(
                                    priceCentavos(t.amount) ?? BigInt.zero,
                                  ),
                          ),
                          onTap: rights.owns(t.doc.createdBy)
                              ? () async {
                                  final stop = await showAdaptiveModal<bool>(
                                    context,
                                    title: 'Stop repeating ${t.title}?',
                                    body: const Text(
                                      'It won’t show as ready to add again. Bills already added stay as they are.',
                                    ),
                                    primary: const ModalAction(
                                      'Stop repeating',
                                      value: true,
                                    ),
                                  );
                                  if (stop == true && context.mounted) {
                                    await stopRepeating(context, t);
                                  }
                                }
                              : null,
                        ),
                    ],
                  ),
          ),
        );
      },
    ),
    'shared/repeating',
    title: 'Repeating bills',
  );

  // Tools.

  /// Turns tools on or off. Admins only, online, and never off while a tool
  /// holds something; the server checks all three.
  Future<void> setTools(BuildContext context, List<GroupTool> next) async {
    if (!source.online) {
      await _tell(context, 'Turning tools on or off needs a connection.');
      return;
    }
    await run(
      context,
      () => source.writer.submit(group.id, 'tools', {
        'tools': [for (final t in next) t.name],
      }, version: group.version),
    );
  }
}

/// A plan's name, target and shares. Equal works the parts out to the
/// centavo; Exact and Percentages ask for each person's.
class _PlanForm extends StatefulWidget {
  const _PlanForm({super.key, required this.flows, this.plan, this.figures});
  final GroupToolFlows flows;
  final GroupPlan? plan;
  final PlanFigures? figures;
  @override
  State<_PlanForm> createState() => _PlanFormState();
}

class _PlanFormState extends State<_PlanForm> {
  GroupToolFlows get flows => widget.flows;
  SharedGroup get group => flows.group;
  late final name = TextEditingController(text: widget.plan?.name ?? '');
  late final target = TextEditingController(
    text: widget.plan?.doc.fields['target'] ?? '',
  );
  late final notes = TextEditingController(
    text: widget.plan?.doc.fields['notes'] ?? '',
  );
  late ShareMode mode = widget.plan?.mode ?? ShareMode.equal;

  /// Month 0 (R17): the plan's start, or this month for a new plan.
  late String start = widget.plan?.start ?? PlanMonth.of(DateTime.now()).day;
  late final active = [
    for (final p in group.people.entries)
      if (p.value['active'] == true) p.key,
  ];
  late final Set<String> chosen =
      {...(widget.plan?.stored.keys ?? const <String>[])}.isEmpty
      ? {
          for (final p in active)
            if (group.people[p]['kind'] == 'registered') p,
        }
      : {...widget.plan!.stored.keys};
  late final parts = {
    for (final p in group.people.keys)
      p: TextEditingController(text: widget.plan?.stored[p] ?? ''),
  };

  /// Who keeps the plan's money (R13), and how it's split between them.
  late final Set<String> keepers = {...?widget.plan?.keepers};
  late ShareMode keeperMode = widget.plan?.keeperMode ?? ShareMode.equal;
  late final keeperParts = {
    for (final p in group.people.keys)
      p: TextEditingController(
        text: widget.plan?.keeperMode == ShareMode.equal
            ? ''
            : widget.plan?.keeperWeights[p] ?? '',
      ),
  };
  String? nameError, targetError, sharesError, keepersError, overall;

  @override
  void dispose() {
    name.dispose();
    target.dispose();
    notes.dispose();
    for (final c in [...parts.values, ...keeperParts.values]) {
      c.dispose();
    }
    super.dispose();
  }

  BigInt? get total => typedAmount(target.text);
  List<String> get people => [
    for (final p in group.people.keys)
      if (chosen.contains(p) && active.contains(p)) p,
  ];

  /// The keepers, in the group's order.
  List<String> get keeperIds => [
    for (final p in group.people.keys)
      if (keepers.contains(p) && active.contains(p)) p,
  ];

  /// What the keepers' split saves, or null with what's wrong in
  /// [keepersError]. One keeper keeps it all.
  String? keepersText() {
    final ids = keeperIds;
    if (ids.isEmpty) return '';
    if (ids.length == 1 || keeperMode == ShareMode.equal) {
      return writeShares({for (final k in ids) k: '1'});
    }
    if (keeperMode == ShareMode.percent) {
      final typed = {for (final k in ids) k: keeperParts[k]!.text.trim()};
      final all = [for (final v in typed.values) percentHundredths(v)];
      if (all.any((v) => v == null || v <= BigInt.zero) ||
          sumMinor(all.cast<BigInt>()) != BigInt.from(10000)) {
        keepersError =
            'The keepers’ percentages need to add up to exactly 100.';
        return null;
      }
      return writeShares(typed);
    }
    final t = total;
    if (t == null) {
      keepersError =
          'Exact amounts need a target. Choose Equal or Percentages.';
      return null;
    }
    final amounts = {for (final k in ids) k: typedAmount(keeperParts[k]!.text)};
    if (amounts.values.any((v) => v == null || v <= BigInt.zero) ||
        sumMinor(amounts.values.cast<BigInt>()) != t) {
      keepersError = 'The keepers’ amounts need to add up to the target.';
      return null;
    }
    return writeShares({
      for (final e in amounts.entries) e.key: pesoText(e.value!),
    });
  }

  /// Each person's share as it stands, or null until it adds up.
  Map<String, BigInt>? get shares {
    final t = total;
    if (t == null || people.isEmpty) return null;
    return switch (mode) {
      ShareMode.later => const {},
      ShareMode.equal => equalPlanShares(t, people),
      ShareMode.percent => percentPlanShares(t, {
        for (final p in people) p: parts[p]!.text.trim(),
      }),
      ShareMode.exact => () {
        final out = <String, BigInt>{};
        for (final p in people) {
          final v = typedAmount(parts[p]!.text);
          if (v == null) return null;
          out[p] = v;
        }
        return out.values.fold(BigInt.zero, (a, b) => a + b) == t ? out : null;
      }(),
    };
  }

  Future<bool> save() async {
    final t = total;
    final empty = target.text.trim().isEmpty;
    setState(() {
      nameError = name.text.trim().isEmpty ? 'Name the plan.' : null;
      targetError = !empty && (t == null || t <= BigInt.zero)
          ? 'Enter the target, like 500000.00, or leave it empty.'
          : null;
      sharesError = null;
      keepersError = null;
      overall = null;
    });
    if (nameError != null || targetError != null) return false;
    final kept = keepersText();
    if (kept == null) {
      setState(() {});
      return false;
    }
    final s = shares;
    if (mode != ShareMode.later &&
        t != null &&
        people.isNotEmpty &&
        s == null) {
      setState(
        () => sharesError = mode == ShareMode.percent
            ? 'The percentages need to add up to exactly 100.'
            : 'The shares need to add up to the target exactly.',
      );
      return false;
    }
    try {
      await flows.tools.saveList('groupPlan', {
        'name': cleanName(name.text),
        'target': t == null ? '' : phpDecimal(t),
        'shareMode': mode.name,
        'shares': mode == ShareMode.later || t == null || s == null
            ? ''
            : sharesText(mode, s, {
                for (final p in people) p: parts[p]!.text.trim(),
              }),
        'notes': notes.text.trim(),
        'keepers': kept,
        'keeperMode': keeperIds.length < 2 ? 'equal' : keeperMode.name,
        // Plans paid over time (R17): Month 0 and the budgets.
        'start': start,
        'budget': widget.plan?.doc.fields['budget'] ?? '',
        'budgets': widget.plan?.doc.fields['budgets'] ?? '',
      }, was: widget.plan?.doc);
      return true;
    } on LocalRuleException catch (e) {
      setState(() => overall = e.message);
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final gap = SizedBox(height: CompactForm.fieldGap(context));
    final me = flows.me;
    final amount = flows.source.amount;
    final s = shares;
    final t = total;
    final extra = s == null || t == null
        ? const <String>[]
        : extraCentavos(mode, t, s, {
            for (final p in people) p: parts[p]!.text.trim(),
          });
    return CompactForm(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (overall != null) ...[
            InlineNotice(overall!, tone: NoticeTone.error, live: true),
            gap,
          ],
          HelpTextField(
            helper: 'What you’re planning, like "Renovation".',
            key: const ValueKey('plan-name'),
            label: 'Plan',
            controller: name,
            required: true,
            hintText: 'Example: renovation',
            errorText: nameError,
          ),
          gap,
          HelpTextField(
            key: const ValueKey('plan-notes'),
            label: 'Description',
            controller: notes,
            maxLines: 3,
            helper: 'Optional. What it’s for, where and when.',
          ),
          gap,
          MonthYearField(
            key: const ValueKey('plan-start'),
            label: 'Starts in',
            value: start,
            helper: 'Month 0 of the monthly report, when things are paid over time.',
            onChanged: (v) => setState(() => start = v),
          ),
          gap,
          AmountField(
            key: const ValueKey('plan-target'),
            label: 'Target',
            controller: target,
            helper: 'Optional: leave it empty to plan first. What the group plans to spend, not money anyone holds.',
            errorText: targetError,
            onChanged: (_) => setState(() {}),
          ),
          if (widget.figures != null &&
              target.text.trim().isEmpty &&
              widget.figures!.committed > BigInt.zero) ...[
            const SizedBox(height: Space.xs),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppButton.secondary(
                'Use the estimate: ${amount(widget.figures!.committed)}',
                key: const ValueKey('plan-use-estimate'),
                onPressed: () => setState(
                  () => target.text = phpDecimal(widget.figures!.committed),
                ),
              ),
            ),
          ],
          gap,
          OptionPicker<ShareMode>(
            key: const ValueKey('plan-mode'),
            label: 'Planned shares',
            style: PickerStyle.radio,
            value: mode,
            options: [
              for (final m in ShareMode.values)
                PickerOption(value: m, label: m.label, description: m.line),
            ],
            onChanged: (m) => setState(() => mode = m),
          ),
          gap,
          for (final p
              in mode == ShareMode.later ? const <String>[] : active) ...[
            PersonCheck(
              key: ValueKey('plan-person-$p'),
              name: personLabel(group, p, me),
              value: chosen.contains(p),
              onChanged: (yes) =>
                  setState(() => yes ? chosen.add(p) : chosen.remove(p)),
              trailing: mode != ShareMode.equal || s == null || s[p] == null
                  ? null
                  : Text(amount(s[p]!), style: text.bodyMedium),
            ),
            if (mode != ShareMode.equal && chosen.contains(p))
              HelpTextField(
                key: ValueKey('plan-part-$p'),
                label: mode == ShareMode.percent
                    ? '${personLabel(group, p, me)} · percent'
                    : '${personLabel(group, p, me)}’s planned share',
                controller: parts[p],
                amount: mode == ShareMode.exact,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                helper: mode == ShareMode.percent && s?[p] != null
                    ? amount(s![p]!)
                    : null,
                onChanged: (_) => setState(() {}),
              ),
          ],
          if (extra.isNotEmpty) ...[
            const SizedBox(height: Space.xs),
            Text(
              'The extra ${extra.length == 1 ? 'centavo goes' : 'centavos go'} to ${extra.map((p) => personLabel(group, p, me)).join(' and ')}.',
              style: text.bodySmall?.copyWith(color: c.secondary),
            ),
          ],
          if (sharesError != null) ...[
            const SizedBox(height: Space.xs),
            Text(
              sharesError!,
              style: text.bodySmall?.copyWith(
                color: c.tone(NoticeTone.error).$1,
              ),
            ),
          ],
          gap,
          ..._keepers(context),
        ],
      ),
    );
  }

  /// Who keeps the money (R13): optional; with two or more, how it's split.
  List<Widget> _keepers(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final me = flows.me;
    final ids = keeperIds;
    return [
      const FormGroupLabel('Who keeps the money?'),
      Text(
        'Optional. Contributions go to them, and the plan shows what each '
        'one holds. Salapiya only keeps the record.',
        style: text.bodySmall?.copyWith(color: c.secondary),
      ),
      const SizedBox(height: Space.xs),
      for (final p in active)
        PersonCheck(
          key: ValueKey('plan-keeper-$p'),
          name: personLabel(group, p, me),
          value: keepers.contains(p),
          onChanged: (yes) =>
              setState(() => yes ? keepers.add(p) : keepers.remove(p)),
        ),
      if (ids.length > 1) ...[
        SizedBox(height: CompactForm.fieldGap(context)),
        OptionPicker<ShareMode>(
          key: const ValueKey('plan-keeper-mode'),
          label: 'How they split it',
          style: PickerStyle.radio,
          value: keeperMode,
          options: [
            for (final m in ShareMode.keeperModes)
              PickerOption(
                value: m,
                label: m.label,
                description: switch (m) {
                  ShareMode.equal =>
                    'Each contribution is split evenly between them.',
                  ShareMode.exact => 'How much of the target each one keeps.',
                  _ => 'Each one’s part of every contribution.',
                },
              ),
          ],
          onChanged: (m) => setState(() => keeperMode = m),
        ),
        if (keeperMode != ShareMode.equal)
          for (final k in ids)
            HelpTextField(
              helper: 'This keeper’s part of the target.',
              key: ValueKey('plan-keeper-part-$k'),
              label: keeperMode == ShareMode.percent
                  ? '${personLabel(group, k, me)} · percent'
                  : '${personLabel(group, k, me)} keeps',
              controller: keeperParts[k],
              amount: keeperMode == ShareMode.exact,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),
      ],
      if (keepersError != null) ...[
        const SizedBox(height: Space.xs),
        Text(
          keepersError!,
          style: text.bodySmall?.copyWith(color: c.tone(NoticeTone.error).$1),
        ),
      ],
    ];
  }
}

/// What a list preset fills in: its name and kind (Simpler groups).
const _presets = [
  ('Appliances', 'groupList'),
  ('Furniture', 'groupList'),
  ('Party supplies', 'groupList'),
  ('Gift ideas', 'groupList'),
  ('Groceries', 'grocery'),
  ('Household supplies', 'grocery'),
];

/// New list: what kind, with what each is for and examples; a preset fills
/// in a name and kind; things to buy can be part of a plan.
class _NewListForm extends StatefulWidget {
  const _NewListForm({super.key, required this.flows, this.plan = ''});
  final GroupToolFlows flows;
  final String plan;
  @override
  State<_NewListForm> createState() => _NewListFormState();
}

class _NewListFormState extends State<_NewListForm> {
  GroupToolFlows get flows => widget.flows;
  final name = TextEditingController(), notes = TextEditingController();
  var kind = 'groupList';
  late var plan = widget.plan;
  String? nameError, overall;

  @override
  void dispose() {
    name.dispose();
    notes.dispose();
    super.dispose();
  }

  Future<bool> save() async {
    setState(() {
      nameError = name.text.trim().isEmpty ? 'Name the list.' : null;
      overall = null;
    });
    if (nameError != null) return false;
    try {
      if (kind == 'grocery') {
        await flows.tools.saveList(
          'grocery',
          groceryListFields(
            name: cleanName(name.text),
            notes: notes.text.trim(),
          ),
        );
      } else {
        await flows.tools.saveList('groupList', {
          'name': cleanName(name.text),
          'notes': notes.text.trim(),
          'plan': plan,
        });
      }
      return true;
    } on LocalRuleException catch (e) {
      setState(() => overall = e.message);
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final gap = SizedBox(height: CompactForm.fieldGap(context));
    final plans = flows.plans();
    final planOn = groupHas(flows.group, GroupTool.plan) && plans.length > 1;
    return CompactForm(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (overall != null) ...[
            InlineNotice(overall!, tone: NoticeTone.error, live: true),
            gap,
          ],
          Text('Start from', style: text.labelLarge),
          const SizedBox(height: Space.xs),
          // One line on both platforms, sideways (review 1).
          ScrollRow(
            key: const ValueKey('list-presets'),
            children: [
              for (final (label, k) in _presets)
                ChipButton(
                  label,
                  key: ValueKey('list-preset-$label'),
                  icon: k == 'grocery'
                      ? Icons.shopping_basket_outlined
                      : Icons.checklist_outlined,
                  onPressed: () => setState(() {
                    name.text = label;
                    kind = k;
                  }),
                ),
            ],
          ),
          gap,
          OptionPicker<String>(
            helper: 'Things to buy, a checklist, or notes.',
            key: const ValueKey('list-kind'),
            label: 'What kind of list?',
            style: PickerStyle.radio,
            value: kind,
            options: const [
              PickerOption(
                value: 'groupList',
                label: 'Things to buy',
                description: 'Bigger purchases with prices, a link and who’s handling each. Example: appliances, furniture.',
              ),
              PickerOption(
                value: 'grocery',
                label: 'Shopping list',
                description: 'A tick-off list for a store run, sorted by aisle. Example: groceries, toiletries.',
              ),
            ],
            onChanged: (v) => setState(() => kind = v),
          ),
          const SizedBox(height: Space.xs),
          Text(
            'For a to-do, use Tasks.',
            style: text.bodySmall?.copyWith(color: c.secondary),
          ),
          gap,
          HelpTextField(
            helper: 'What you’ll see it as in your lists.',
            key: const ValueKey('list-name'),
            label: 'Name',
            controller: name,
            required: true,
            hintText: 'Example: appliances',
            errorText: nameError,
          ),
          if (planOn && kind == 'groupList') ...[
            gap,
            OptionPicker<String>(
              key: const ValueKey('list-plan'),
              label: 'Part of a plan',
              style: PickerStyle.dropdown,
              value: plans.containsKey(plan) ? plan : '',
              helper: 'Things to buy on it count as still planned.',
              options: [
                for (final e in plans.entries)
                  PickerOption(value: e.key, label: e.value),
              ],
              onChanged: (v) => setState(() => plan = v),
            ),
          ],
          gap,
          HelpTextField(
            helper: 'Optional. Anything the group should know about it.',
            key: const ValueKey('list-notes'),
            label: 'Notes',
            controller: notes,
            maxLines: 3,
          ),
        ],
      ),
    );
  }
}
