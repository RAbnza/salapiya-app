import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../life/groceries_data.dart';
import '../life/groceries_source.dart' show groceriesOf;
import '../lists/list_model.dart';
import '../local/finance_domain.dart' show LocalRuleException, phpDecimal;
import '../app/demo_routes.dart' show openDemoPage;
import 'group_plan_data.dart';
import 'group_templates.dart';
import 'group_tools.dart';
import 'shared_bill_form.dart';
import 'shared_data.dart';
import 'shared_domain.dart';
import 'shared_hub.dart';
import 'shared_payment_form.dart';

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
  });
  final bool required;
  final int lines;
  final String? hint, helper;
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

class QuantitySpec extends ToolField {
  const QuantitySpec() : super('amount', 'Amount');
}

class SwitchSpec extends ToolField {
  const SwitchSpec(super.key, super.label, {this.note});
  final String? note;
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

  Iterable<ToolField> get all sync* {
    for (final f in widget.fields) {
      if (f is MoreSpec) {
        yield* f.fields;
      } else {
        yield f;
      }
    }
  }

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
    TextSpec() => HelpTextField(
      key: ValueKey('tool-${f.key}'),
      label: f.label,
      controller: controller(f.key),
      required: f.required,
      maxLines: f.lines,
      hintText: f.hint,
      helper: f.helper,
      errorText: errors[f.key],
    ),
    AmountSpec() => AmountField(
      key: ValueKey('tool-${f.key}'),
      label: f.label,
      controller: controller(f.key),
      helper: f.helper,
      required: f.required,
      errorText: errors[f.key],
    ),
    DateSpec() => DateField(
      key: ValueKey('tool-${f.key}'),
      label: f.label,
      helper: f.helper,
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
      helper: f.helper,
      value: values[f.key] ?? '',
      options: [
        for (final e in f.options.entries)
          PickerOption(value: e.key, label: e.value),
      ],
      onChanged: (v) => setState(() => values[f.key] = v),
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
      note: f.note,
      switchKey: ValueKey('tool-${f.key}'),
      value: values[f.key] == 'true',
      onChanged: (on) => setState(() => values[f.key] = '$on'),
    ),
    MoreSpec() => FormMoreDetails(
      open: f.open || f.fields.any((x) => errors.containsKey(x.key)),
      children: [
        for (final x in f.fields) ...[
          SizedBox(height: CompactForm.fieldGap(context)),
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
        for (final (i, f) in widget.fields.indexed) ...[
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

  /// New list: a "things to get" list or a shopping list.
  Future<void> newList(BuildContext context) => showToolForm(
    context,
    title: 'New list',
    saveLabel: 'Add list',
    values: {'kind': 'groupList', 'name': '', 'plan': '', 'notes': ''},
    fields: [
      const TextSpec(
        'name',
        'Name',
        required: true,
        hint: 'Example: appliances',
      ),
      const PickSpec('kind', 'What kind', {
        'groupList': 'Things to get · prices, who’s handling it',
        'grocery': 'Shopping list · ticks and aisles',
      }),
      if (groupHas(group, GroupTool.plan) && tools.docs('groupPlan').isNotEmpty)
        PickSpec(
          'plan',
          'Part of a plan',
          plans(),
          helper: 'Things to get on it count as still planned.',
        ),
      const MoreSpec([TextSpec('notes', 'Notes', lines: 3)]),
    ],
    onSave: (v) async {
      if (v['kind'] == 'grocery') {
        await tools.saveList(
          'grocery',
          groceryListFields(name: cleanName(v['name']!), notes: v['notes']!),
        );
      } else {
        await tools.saveList('groupList', {
          'name': cleanName(v['name']!),
          'notes': v['notes']!,
          'plan': v['plan']!,
        });
      }
    },
  );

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

  /// An item on a "things to get" list: only a name is needed.
  Future<void> thing(BuildContext context, ThingsList l, {ListItem? item}) {
    final f = item?.fields ?? const <String, String>{};
    final mayDelete = item != null && rights.owns(item.createdBy);
    return showToolForm(
      context,
      title: item == null ? 'Add to ${l.name}' : 'Edit item',
      saveLabel: item == null ? 'Add item' : 'Save item',
      values: thingFields({...f, 'status': f['status'] ?? 'toBuy'}),
      fields: [
        const TextSpec(
          'name',
          'Item',
          required: true,
          hint: 'Example: refrigerator',
        ),
        MoreSpec(open: item != null, [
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
            'normal': 'Normal',
            'low': 'Low',
          }),
          const TextSpec('notes', 'Notes', lines: 3),
        ]),
      ],
      onSave: (v) => tools.saveItem(
        l.id,
        thingFields({...f, ...v, 'name': cleanName(v['name']!)}),
        was: item,
      ),
      onDelete: mayDelete ? () => tools.deleteItem(item) : null,
      deleteLabel: 'Delete item',
    );
  }

  /// Add as shared expense: the bill form with the item's name and estimate,
  /// and its plan. Saving marks the item Bought with the bill's id.
  Future<void> addAsExpense(BuildContext context, ThingsList l, ListItem i) {
    final estimate = lineEstimate(i.fields);
    return openDemoPage<void>(
      context,
      SharedBillForm(
        hub: hub,
        group: group,
        prefill: {
          'name': i.title,
          if (estimate != null)
            'total': phpDecimal(Estimate(estimate).centavos),
          if (l.plan.isNotEmpty) 'plan': l.plan,
        },
        onSaved: (bill) => tools.bought(i, bill),
      ),
      'shared/editor',
      title: 'Add shared expense',
    );
  }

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
        PickSpec('assignee', 'Who’s doing it', people('Anyone')),
        const DateSpec(
          'due',
          'Due date',
          helper: 'It shows on the Calendar of whoever’s doing it.',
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

  /// A plan's name, target and planned shares: admins only.
  Future<void> plan(BuildContext context, {GroupPlan? p}) async {
    final form = GlobalKey<_PlanFormState>();
    await showAdaptiveModal<bool>(
      context,
      title: p == null ? 'New plan' : 'Edit plan',
      purpose: ModalPurpose.choice,
      body: _PlanForm(key: form, flows: this, plan: p),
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

  /// A line of the plan (Materials, Labor): admins only.
  Future<void> line(BuildContext context, GroupPlan p, {ListItem? line}) =>
      showToolForm(
        context,
        title: line == null ? 'Add a line' : 'Edit line',
        values: {
          'name': line?.fields['name'] ?? '',
          'amount': line?.fields['amount'] ?? '',
          'position': line?.fields['position'] ?? '${p.lines.length}',
        },
        fields: const [
          TextSpec('name', 'Line', required: true, hint: 'Example: materials'),
          AmountSpec('amount', 'Planned amount'),
        ],
        onSave: (v) => tools.saveItem(p.id, {
          'name': cleanName(v['name']!),
          'amount': v['amount']!,
          'position': v['position']!,
        }, was: line),
        onDelete: line == null ? null : () => tools.deleteItem(line),
        deleteLabel: 'Delete line',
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
        return SectionPage(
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
  const _PlanForm({super.key, required this.flows, this.plan});
  final GroupToolFlows flows;
  final GroupPlan? plan;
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
  late ShareMode mode = widget.plan?.mode ?? ShareMode.equal;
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
  String? nameError, targetError, sharesError, overall;

  @override
  void dispose() {
    name.dispose();
    target.dispose();
    for (final c in parts.values) {
      c.dispose();
    }
    super.dispose();
  }

  BigInt? get total => typedAmount(target.text);
  List<String> get people => [
    for (final p in group.people.keys)
      if (chosen.contains(p) && active.contains(p)) p,
  ];

  /// Each person's share as it stands, or null until it adds up.
  Map<String, BigInt>? get shares {
    final t = total;
    if (t == null || people.isEmpty) return null;
    return switch (mode) {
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
    setState(() {
      nameError = name.text.trim().isEmpty ? 'Name the plan.' : null;
      targetError = t == null || t <= BigInt.zero
          ? 'Enter the target, like 500000.00.'
          : null;
      sharesError = null;
      overall = null;
    });
    if (nameError != null || targetError != null) return false;
    final s = shares;
    if (people.isNotEmpty && s == null) {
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
        'target': phpDecimal(t!),
        'shareMode': mode.name,
        'shares': s == null
            ? ''
            : sharesText(mode, s, {
                for (final p in people) p: parts[p]!.text.trim(),
              }),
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
    final s = shares;
    final t = total;
    final extra = s == null || t == null
        ? const <String>[]
        : extraCentavos(mode, t, s, {
            for (final p in people) p: parts[p]!.text.trim(),
          });
    final amount = flows.source.amount;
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
            key: const ValueKey('plan-name'),
            label: 'Plan',
            controller: name,
            required: true,
            hintText: 'Example: renovation',
            errorText: nameError,
          ),
          gap,
          AmountField(
            key: const ValueKey('plan-target'),
            label: 'Target',
            controller: target,
            required: true,
            helper: 'What the group plans to spend. A plan, not money anyone holds.',
            errorText: targetError,
            onChanged: (_) => setState(() {}),
          ),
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
          for (final p in active) ...[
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
        ],
      ),
    );
  }
}
