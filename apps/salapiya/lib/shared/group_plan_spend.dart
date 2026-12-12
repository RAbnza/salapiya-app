import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../finance/months_offered.dart' show MonthsChoice;
import '../finance/debt_cards.dart' show civilDay;
import '../finance/form_mechanics.dart';
import '../life/groceries_data.dart' show Estimate, lineEstimate;
import '../lists/list_model.dart';
import '../local/finance_domain.dart';
import 'group_plan_data.dart';
import 'group_plan_money.dart';
import 'group_tool_forms.dart' show MonthYearField;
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
    this.items = const [],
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

  /// A plan list's items, when Spend all opened it (16.7 review): on an
  /// account each becomes that account's, with its own months.
  final List<ListItem> items;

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
    'account': '',
    'paidWith': 'cash',
    'months': '',
    'monthly': '',
    'first': '',
    'monthsMode': 'each',
  };

  /// Every months answer starts on the account's first length, as a
  /// pay-later purchase does in Log expense.
  void resetMonths() {
    final first = account == null ? '' : '${account!.choices.first}';
    values['months'] = first;
    for (final i in widget.items) {
      values['months-${i.id}'] = first;
    }
  }

  /// The plan's cards and pay-later accounts (16.7 review): a purchase on
  /// one is paid over months, so Spend from the plan asks How it's paid.
  /// Only admins set it (R17), and only for one purchase from Progress.
  late final List<PlanAccount> accounts = [
    if ((widget.asItem || widget.items.isNotEmpty) &&
        ToolRights(group, me, writer.actor).admin)
      for (final d in tools.planAccounts(widget.plan.id))
        if (PlanAccount(d, const []) case final a when !a.cash && !a.loan) a,
  ];

  PlanAccount? get account =>
      accounts.where((a) => a.id == values['account']).firstOrNull;

  /// "SPayLater · Rendel".
  String accountLabel(PlanAccount a) => [
    a.name.isEmpty ? a.type.label : a.name,
    if (a.holder.isNotEmpty) personLabel(group, a.holder, me),
  ].join(' · ');

  /// An item's price, its estimate, or null with none.
  BigInt? priceOf(ListItem i) {
    final e = lineEstimate(i.fields);
    return e == null ? null : Estimate(e).centavos;
  }

  /// The months [i] is paid over: its own row's, or one for all.
  String monthsOf(ListItem i) =>
      answer(values['monthsMode'] == 'all' ? 'months' : 'months-${i.id}');

  /// [i] as it will be on the account, read as the plan reads it.
  PlanItem itemOnAccount(ListItem i) => PlanItem.of(
    thingFields({
      ...i.fields,
      'account': values['account'] ?? '',
      'months': monthsOf(i),
      'monthly': answer('monthly-${i.id}'),
      'first': values['first'] ?? '',
    }),
    start: PlanMonth.parse(widget.plan.start),
  );

  /// The item it becomes on an account, read as the plan reads it.
  PlanItem get onAccount => PlanItem.of(
    thingFields({
      'name': answer('name'),
      'price': total == null ? '' : phpDecimal(total!),
      'account': values['account'] ?? '',
      'months': answer('months'),
      'monthly': answer('monthly'),
      'first': values['first'] ?? '',
      'date': (values['date'] ?? '').length >= 10
          ? values['date']!.substring(0, 10)
          : '',
    }),
    start: PlanMonth.parse(widget.plan.start),
  );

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

  /// Adds the item, Bought and linked to [bill] (or, on an account, with its
  /// months and nothing spent yet), making a list if the plan has none.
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
        if (account case final a?) ...{
          'account': a.id,
          'months': answer('months'),
          'monthly': answer('monthly'),
          'first': values['first'] ?? '',
        },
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
    final several = account != null && widget.items.isNotEmpty;
    if (!several && (t == null || t <= BigInt.zero)) {
      reject('Enter the amount, like 1500.00.', field: 'total');
    }
    if (several) {
      for (final i in widget.items) {
        final n = int.tryParse(monthsOf(i));
        final key = values['monthsMode'] == 'all' ? 'months' : 'months-${i.id}';
        if (n == null || n < 1 || n > 120) {
          reject('Choose how many months, from 1 to 120.', field: key);
        }
        final m = typedAmount(answer('monthly-${i.id}'));
        if (m == null || m <= BigInt.zero) {
          reject(
            'Enter ${i.title}’s monthly payment as the provider’s app shows it.',
            field: 'monthly-${i.id}',
          );
        }
      }
      if (answer('date').isEmpty) reject('Choose a date.', field: 'date');
      return;
    }
    if (account == null && !payers.contains(values['payer'])) {
      reject('Choose who paid.', field: 'payer');
    }
    if (account != null) {
      final n = int.tryParse(answer('months'));
      if (n == null || n < 1 || n > 120) {
        reject('Choose how many months, from 1 to 120.', field: 'months');
      }
      final m = typedAmount(answer('monthly'));
      if (m == null || m <= BigInt.zero) {
        reject(
          'Enter the monthly payment as the provider’s app shows it.',
          field: 'monthly',
        );
      }
    }
    if (answer('date').isEmpty) reject('Choose a date.', field: 'date');
  }

  @override
  SharedJson command() {
    if (account != null && widget.items.isNotEmpty) return const {};
    final t = total!;
    final (method, parts) = split!;
    final payer = values['payer']!;
    return {
      'date': civilDate(values['date']!),
      'total': '$t',
      'name': answer('name'),
      'paid': {for (final p in active) p: p == payer ? '$t' : '0'},
      'shares': {for (final e in parts.entries) e.key: '${e.value}'},
      'method': method,
      'plan': widget.plan.id,
    };
  }

  @override
  Future<void> send() async {
    // On an account (16.7 review): no expense now. The purchase becomes an
    // item on the account with its months; each month counts as spent when
    // its Paid tick adds it, so nothing counts twice.
    if (account case final a? when widget.items.isNotEmpty) {
      for (final i in widget.items) {
        final fresh = tools.item(i.id) ?? i;
        await tools.saveItem(
          fresh.listId,
          thingFields({
            ...fresh.fields,
            'status': 'bought',
            'account': a.id,
            'months': monthsOf(i),
            'monthly': answer('monthly-${i.id}'),
            'first': values['first'] ?? '',
            'date': civilDate(values['date']!).substring(0, 10),
          }),
          was: fresh,
        );
      }
      saved = true;
      return;
    }
    if (account != null) {
      await addItem('');
      saved = true;
      return;
    }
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
      if (widget.items.isEmpty || account == null)
        amountInput('total', 'Amount', required: true),
      // How it's paid as in Log expense (my review, 1 December): the
      // plan's cash or Credit & Installments, then which account.
      if (accounts.isNotEmpty) ...[
        pickInput(
          'paidWith',
          'How it’s paid',
          const {'cash': 'The plan’s cash', 'account': 'Credit & Installments'},
          helper: 'The plan’s cash, or a card or pay-later account on it.',
          style: PickerStyle.segmented,
          onChanged: (v) => setState(() {
            values['account'] = v == 'account' ? accounts.first.id : '';
            resetMonths();
          }),
        ),
        if (account != null)
          pickInput(
            'account',
            'Account',
            {for (final a in accounts) a.id: accountLabel(a)},
            required: true,
            helper: 'Its months come from what it offers.',
            onChanged: (_) => setState(resetMonths),
          ),
      ],
      if (account case final a? when widget.items.isNotEmpty)
        ...itemsFields(a)
      else if (account case final a?)
        ...monthsFields(a)
      else
        pickInput(
          'payer',
          widget.plan.keepers.isEmpty
              ? 'Paid by'
              : 'Paid by (from the plan’s money)',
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
        child: account != null
            ? const InlineNotice(
                'Nothing is spent yet: each month counts when its Paid tick adds it as spent from the plan.',
                title: 'Paid over months',
              )
            : InlineNotice(
                widget.plan.undecided || widget.plan.shares == null
                    ? 'It’s split equally between the people in ${widget.plan.name} while shares aren’t decided, and counts as spent on the plan.'
                    : 'It’s split by ${widget.plan.name}’s planned shares and counts as spent on the plan.',
                title: 'Paid from the plan',
              ),
      ),
    ];
  }

  /// Months as chips of the account's lengths, as in Log expense (my
  /// review, 1 December), for [key] ("months", or an item's own
  /// "months-‹id›"). No Custom: another length is added in the account's
  /// setup; one an item was saved with stays.
  Widget monthsPick(PlanAccount a, String key, {String label = 'Months'}) {
    final picked = int.tryParse(answer(key));
    final choices = {...a.choices, ?picked}.toList()..sort();
    return shaken(
      key,
      Padding(
        key: anchor(key),
        padding: gapAbove(),
        child: MonthsChoice(
          keyPrefix: 'plan-spend-$key',
          label: label,
          required: true,
          options: {
            for (final t in choices) '$t': t == 1 ? '1 month' : '$t months',
          },
          value: values[key],
          helper: 'One of the months it offers. Add others in its setup.',
          errorText: problemFor(key),
          onChanged: (v) => setState(() => changed(key, v)),
        ),
      ),
    );
  }

  /// "Total ₱3,300.00 · Interest and fees ₱300.00" for [item].
  Widget totalLine(PlanItem item, Key key) {
    final sum = item.total, extra = item.extra;
    if (sum == null || !item.overTime) return const SizedBox.shrink();
    return Padding(
      key: key,
      padding: const EdgeInsets.only(top: Space.xs),
      child: Text(
        source.hidden
            ? 'The total shows here.'
            : [
                'Total ${source.amount(sum)}',
                if (extra != null && extra > BigInt.zero)
                  'Interest and fees ${source.amount(extra)}',
                if (extra == BigInt.zero) 'No interest',
              ].join(' · '),
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: CraftTheme.of(context).secondary),
      ),
    );
  }

  Widget firstMonth() => Padding(
    padding: gapAbove(),
    child: MonthYearField(
      helper: 'The month of the first installment; empty is the month after.',
      key: const ValueKey('plan-spend-first'),
      label: 'First payment',
      value: values['first'] ?? '',
      start: PlanMonth.parse(widget.plan.start),
      none: 'The month after it’s bought',
      onChanged: (v) => setState(() => changed('first', v)),
    ),
  );

  /// One purchase on an account: Months, Monthly payment, First payment and
  /// what it comes to.
  List<Widget> monthsFields(PlanAccount a) => [
    monthsPick(a, 'months'),
    amountInput(
      'monthly',
      'Monthly payment',
      required: true,
      helper: 'As the provider’s app shows it.',
    ),
    firstMonth(),
    totalLine(onAccount, const ValueKey('plan-spend-total')),
  ];

  /// Several items on an account (16.7 review, picked 30 November): months
  /// a row per item, or one months for all; each item's monthly payment.
  List<Widget> itemsFields(PlanAccount a) {
    final text = Theme.of(context).textTheme;
    final each = values['monthsMode'] != 'all';
    return [
      pickInput(
        helper: 'Each item its own months, or the same months for every item.',
        'monthsMode',
        'Months',
        const {'each': 'A row per item', 'all': 'One months for all'},
        style: PickerStyle.segmented,
        onChanged: (_) => setState(() {}),
      ),
      if (!each) monthsPick(a, 'months', label: 'Months for every item'),
      for (final i in widget.items) ...[
        Padding(
          padding: gapAbove(),
          child: Text(
            [
              i.title,
              if (priceOf(i) case final p? when !source.hidden)
                source.amount(p)
              else if (priceOf(i) == null)
                'no price',
            ].join(' · '),
            style: text.titleSmall,
          ),
        ),
        if (each) monthsPick(a, 'months-${i.id}'),
        amountInput(
          'monthly-${i.id}',
          'Monthly payment',
          required: true,
          helper: 'As the provider’s app shows it.',
        ),
        totalLine(itemOnAccount(i), ValueKey('plan-spend-total-${i.id}')),
      ],
      firstMonth(),
    ];
  }

  Widget review() {
    final a = source.amount;
    if (account case final acct? when widget.items.isNotEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FactRow('How it’s paid', accountLabel(acct)),
          for (final i in widget.items)
            () {
              final p = itemOnAccount(i);
              return FactRow(
                i.title,
                '${p.term} × ${a(p.each!)}${p.total == null ? '' : ' · ${a(p.total!)}'}',
              );
            }(),
          if (onAccount.first case final m?) FactRow('First payment', m.label),
          FactRow('Bought on', civilDay(values['date']!)),
          SizedBox(height: CompactForm.fieldGap(context)),
          const InlineNotice(
            'Nothing is spent yet. Each month counts when its Paid tick adds it as spent from the plan.',
          ),
          ...reviewNotices(),
        ],
      );
    }
    if (account case final acct?) {
      final i = onAccount;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FactRow('What', answer('name')),
          FactRow('Price', a(total!)),
          FactRow('How it’s paid', accountLabel(acct)),
          FactRow('Months', '${i.term} × ${a(i.each!)}'),
          if (i.first case final m?) FactRow('First payment', m.label),
          FactRow('Total', a(i.total!)),
          FactRow('Bought on', civilDay(values['date']!)),
          FactRow('Goes on the list', listName(values['list'] ?? '')),
          SizedBox(height: CompactForm.fieldGap(context)),
          const InlineNotice(
            'Nothing is spent yet. Each month counts when its Paid tick adds it as spent from the plan.',
          ),
          ...reviewNotices(),
        ],
      );
    }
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
        ? savedPanel(
            account == null ? 'Spent from the plan' : 'Added to the plan',
          )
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
