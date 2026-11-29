import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart';
import '../finance/debt_cards.dart' show civilDay;
import '../finance/form_mechanics.dart';
import '../local/finance_domain.dart';
import 'group_plan_data.dart';
import 'group_tools.dart';
import 'shared_bill_form.dart';
import 'shared_cards.dart' show SharedMoneyTable;
import 'shared_data.dart';
import 'shared_domain.dart';
import 'shared_hub.dart';

/// Spend from the plan (review 4 of Simpler groups): something bought with
/// the money a keeper holds for a plan. What it was, the amount, which
/// keeper paid and the date; no split to work out. It saves the same `bill`
/// command as Add shared expense: paid by that keeper, split by the planned
/// shares (equally while they aren't decided), tagged to the plan. What
/// members gave the keeper and their part of this net out in the balances.
class PlanSpendForm extends StatefulWidget {
  const PlanSpendForm({
    super.key,
    required this.hub,
    required this.group,
    required this.plan,
    this.name = '',
    this.total,
    this.onSaved,
    this.asItem = false,
  });
  final SharedHub hub;
  final SharedGroup group;
  final GroupPlan plan;
  final String name;
  final BigInt? total;

  /// From Progress (16.5 review): what's bought also becomes an item on one
  /// of the plan's lists, already Bought and linked to the expense, so its
  /// line, store and phase count like any other item's.
  final bool asItem;

  /// With the bill's id, once it's saved: list items mark themselves bought.
  final ValueChanged<String>? onSaved;
  static const title = 'Spend from the plan';
  @override
  State<PlanSpendForm> createState() => _PlanSpendFormState();
}

class _PlanSpendFormState extends State<PlanSpendForm>
    with FormInputs, SharedFormSteps {
  @override
  SharedHub get hub => widget.hub;
  @override
  SharedGroup get group => widget.group;
  @override
  late String id = newLocalId();
  @override
  bool get queued => true;
  @override
  String get op => 'bill';
  String? get me => group.participant(writer.actor ?? '');

  List<String> get active => [
    for (final p in group.people.entries)
      if (p.value['active'] == true) p.key,
  ];

  /// Who can have paid: the plan's keepers, or anyone while it has none.
  List<String> get payers {
    final keepers = [
      for (final k in widget.plan.keepers)
        if (active.contains(k)) k,
    ];
    return keepers.isEmpty ? active : keepers;
  }

  @override
  late final Map<String, String> values = {
    'name': widget.name,
    'total': widget.total == null ? '' : phpDecimal(widget.total!),
    'payer': payers.contains(me) ? me! : (payers.firstOrNull ?? ''),
    'date': source.today,
    'list': lists.firstOrNull?.id ?? '',
    'line': '',
    'store': '',
    'phase': '',
  };

  GroupToolsSource get tools => hub.toolsFor(group);

  /// The plan's open lists, for the item it becomes.
  late final List<ThingsList> lists = [
    for (final l in tools.things)
      if (l.plan == widget.plan.id && !l.archived) l,
  ];

  /// The plan's Planned spending lines.
  late final lines = [
    for (final l in tools.items(widget.plan.id))
      if (!l.deleted && !l.archived) l,
  ];

  String listName(String id) =>
      lists.where((l) => l.id == id).firstOrNull?.name ?? 'A new list, Bought';

  /// Adds the item, Bought and linked to [bill], making a list if the plan
  /// has none.
  Future<void> addItem(String bill) async {
    final list = values['list']!.isNotEmpty
        ? values['list']!
        : await tools.saveList('groupList', {
            'name': 'Bought',
            'notes': '',
            'plan': widget.plan.id,
          });
    await tools.saveItem(
      list,
      thingFields({
        'name': answer('name'),
        'price': phpDecimal(total!),
        'status': 'bought',
        'bill': bill,
        'date': civilDate(values['date']!).substring(0, 10),
        'line': values['line'] ?? '',
        'store': answer('store'),
        'phase': answer('phase'),
      }),
    );
  }

  @override
  Map<String, dynamic> get draftData => {
    'title': PlanSpendForm.title,
    'op': 'bill',
  };

  BigInt? get total => typedAmount(values['total']);

  (String, Map<String, BigInt>)? get split {
    final t = total;
    if (t == null || t <= BigInt.zero) return null;
    return splitByShares(t, widget.plan, active);
  }

  String who(String p) => personLabel(group, p, me);

  @override
  void check() {
    if (answer('name').isEmpty) reject('Say what it was.', field: 'name');
    final t = total;
    if (t == null || t <= BigInt.zero) {
      reject('Enter the amount, like 1500.00.', field: 'total');
    }
    if (!payers.contains(values['payer'])) {
      reject('Choose who paid.', field: 'payer');
    }
    if (answer('date').isEmpty) reject('Choose a date.', field: 'date');
  }

  @override
  SharedJson command() {
    final t = total!;
    final (method, parts) = split!;
    final payer = values['payer']!;
    return {
      'date': civilDate(values['date']!),
      'total': '$t',
      'name': answer('name'),
      'paid': {
        for (final p in active) p: p == payer ? '$t' : '0',
      },
      'shares': {for (final e in parts.entries) e.key: '${e.value}'},
      'method': method,
      'plan': widget.plan.id,
    };
  }

  @override
  Future<void> send() async {
    await super.send();
    if (saved && widget.asItem) {
      try {
        await addItem(id);
      } on LocalRuleException {
        // The expense is saved; the item can be added on the list.
      }
    }
    if (saved) widget.onSaved?.call(id);
  }

  @override
  void dispose() {
    for (final field in fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  List<Widget> details() {
    firstField = true;
    return [
      textInput('name', 'What was it?', required: true),
      amountInput('total', 'Amount', required: true),
      pickInput(
        'payer',
        widget.plan.keepers.isEmpty ? 'Paid by' : 'Paid by (from the plan’s money)',
        {for (final p in payers) p: who(p)},
        required: true,
      ),
      dateInput('date', 'Date', required: true),
      if (widget.asItem) ...[
        pickInput('list', 'Goes on the list', {
          for (final l in lists) l.id: l.name,
          '': 'A new list, Bought',
        }, helper: 'It\u2019s added there, already bought.'),
        if (lines.isNotEmpty)
          pickInput('line', 'Planned spending', {
            '': 'Not on a line',
            for (final l in lines) l.id: l.title,
          }),
        textInput('store', 'Store'),
        textInput('phase', 'Phase'),
      ],
      Padding(
        padding: gapAbove(),
        child: InlineNotice(
          widget.plan.undecided || widget.plan.shares == null
              ? 'It’s split equally between the people in ${widget.plan.name} while shares aren’t decided, and counts as spent on the plan.'
              : 'It’s split by ${widget.plan.name}’s planned shares and counts as spent on the plan.',
          title: 'Paid from the plan',
        ),
      ),
    ];
  }

  Widget review() {
    final a = source.amount;
    final (_, parts) = split!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FactRow('What', answer('name')),
        FactRow('Amount', a(total!)),
        FactRow('Paid by', who(values['payer']!)),
        FactRow('Date', civilDay(values['date']!)),
        FactRow('Part of a plan', widget.plan.name),
        if (widget.asItem) ...[
          FactRow('Goes on the list', listName(values['list'] ?? '')),
          if ((values['line'] ?? '').isNotEmpty)
            FactRow(
              'Planned spending',
              lines.where((l) => l.id == values['line']).firstOrNull?.title ??
                  '',
            ),
        ],
        SizedBox(height: CompactForm.fieldGap(context)),
        SharedMoneyTable(
          key: const ValueKey('plan-spend-parts'),
          label: 'Each person’s part',
          columns: const ['Part'],
          rows: [
            for (final e in parts.entries) (who(e.key), [a(e.value)]),
          ],
        ),
        SizedBox(height: CompactForm.fieldGap(context)),
        const InlineNotice(
          'This records something bought with the plan’s money. Your own accounts don’t change.',
        ),
        ...reviewNotices(),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = saved
        ? savedPanel('Spent from the plan')
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              errorNotices(),
              if (reviewing) review() else ...details(),
              SizedBox(height: CompactForm.groupGap(context)),
              stepActions('Save'),
            ],
          );
    return framed(PlanSpendForm.title, body);
  }
}

