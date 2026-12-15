import 'dart:async';

import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../finance/debt_cards.dart' show civilDay;
import '../finance/form_mechanics.dart';
import '../local/finance_domain.dart';
import 'shared_bill_form.dart';
import 'shared_cards.dart';
import 'shared_data.dart';
import 'shared_domain.dart';
import 'group_plan_data.dart' show GroupPlan, contributionSplit;
import 'group_tools.dart';
import 'shared_hub.dart';

/// Log a payment between members. It starts from what's owed, and it only
/// records a payment that happened elsewhere: the recipient still has to
/// confirm it. It sends the same `report` command as before.
class SharedPaymentForm extends StatefulWidget {
  const SharedPaymentForm({
    super.key,
    required this.hub,
    required this.group,
    this.sender,
    this.recipient,
    this.draftId,
    this.plan,
  });
  final SharedHub hub;
  final SharedGroup group;

  /// Log a contribution (0.8): the plan this payment starts tagged to.
  final String? plan;

  /// Prefilled, from a row that says who's owed. The sender is set when the
  /// admin logs for someone who isn't registered.
  final String? sender, recipient;
  final String? draftId;
  static const title = 'Log a payment between members';
  @override
  State<SharedPaymentForm> createState() => _SharedPaymentFormState();
}

class _SharedPaymentFormState extends State<SharedPaymentForm>
    with FormInputs, SharedFormSteps {
  @override
  SharedHub get hub => widget.hub;
  @override
  SharedGroup get group => widget.group;
  @override
  late String id = widget.draftId ?? newLocalId();
  @override
  bool get queued => true;
  @override
  String get op => 'report';
  late bool loading = widget.draftId != null;
  String? get me => group.participant(writer.actor ?? '');
  bool get admin => me != null && group.active(me) && group.administers(me);

  /// The rules let you log your own payment; an admin can log one for
  /// someone who isn't registered. A contribution to a plan can also be
  /// logged for a registered member by a keeper who got it or an admin
  /// (16.5 review).
  List<String> get senders => [
    ?me,
    if (admin)
      for (final p in group.people.entries)
        if (p.key != me && p.value['kind'] != 'registered') p.key,
    if (logsFor)
      for (final p in group.people.entries)
        if (p.key != me &&
            p.value['kind'] == 'registered' &&
            p.value['active'] == true)
          p.key,
  ];

  /// Logging a contribution for a registered member: an admin, or a keeper
  /// of the plan (who then logs only what they got themselves).
  bool get logsFor {
    final id = widget.plan;
    if (id == null || id.isEmpty || me == null) return false;
    final p = plans.where((x) => x.id == id).firstOrNull;
    return p != null && (admin || p.keepers.contains(me));
  }

  /// A registered member's contribution this keeper logs: it goes to them,
  /// and it's confirmed at once.
  bool get forMember =>
      sender != me && group.people[sender]?['kind'] == 'registered';

  /// Current members, and anyone who left but is still owed.
  List<String> get recipients => [
    for (final p in group.people.entries)
      if (p.key != sender &&
          (p.value['active'] == true ||
              owedBetween(group, sender, p.key) > BigInt.zero))
        p.key,
  ];

  String get sender => values['sender'] ?? '';
  String get recipient => values['recipient'] ?? '';
  String get mode => values['mode'] ?? 'custom';
  BigInt get owed => recipient.isEmpty || recipient == sender
      ? BigInt.zero
      : owedBetween(group, sender, recipient);

  @override
  late final Map<String, String> values = startingValues();

  Map<String, String> startingValues() {
    final me = widget.sender ?? this.me ?? '';
    final to = widget.recipient ?? '';
    final due = to.isEmpty ? BigInt.zero : owedBetween(group, me, to);
    return {
      'sender': me,
      'recipient': to,
      'date': source.today,
      'mode': due > BigInt.zero ? 'full' : 'custom',
      'amount': '',
      'acknowledge': 'no',
      'plan': widget.plan ?? '',
      for (final b in group.bills.keys) 'allocation:$b': '',
      for (final p in group.people.keys) 'keeper:$p': '',
      for (final p in group.people.keys) 'keeperPick:$p': 'yes',
      'keepersMode': 'all',
      'keeperOne': '',
    };
  }

  /// Log a contribution to a plan with keepers (R13): the money goes to
  /// them, so there's no one to choose. Null for any other payment.
  GroupPlan? get keeperPlan {
    final id = widget.plan;
    if (id == null || id.isEmpty || values['plan'] != id) return null;
    final p = plans.where((x) => x.id == id).firstOrNull;
    if (p == null) return null;
    return keepers(p).isEmpty ? null : p;
  }

  /// The plan's keepers this sender pays: a keeper's own money is already
  /// with them.
  List<String> keepers(GroupPlan p) => [
    for (final k in p.keepers)
      if (k != sender && group.active(k) && (!forMember || admin || k == me)) k,
  ];

  /// Whose hands it goes to (review 3): all the keepers, some of them, or
  /// one, as the group agreed.
  List<String> chosen(GroupPlan p) {
    final all = keepers(p);
    if (all.length < 2) return all;
    return switch (values['keepersMode']) {
      'some' => [
        for (final k in all)
          if (values['keeperPick:$k'] != 'no') k,
      ],
      'one' => [
        all.contains(values['keeperOne']) ? values['keeperOne']! : all.first,
      ],
      _ => all,
    };
  }

  /// Each chosen keeper's part as typed, once it's a valid amount. One
  /// keeper takes it all.
  Map<String, BigInt?> get keeperParts {
    final p = keeperPlan;
    if (p == null) return const {};
    final to = chosen(p);
    if (to.length == 1) return {to.single: typedAmount(values['amount'])};
    return {for (final k in to) k: typedAmount(values['keeper:$k'])};
  }

  /// Fills each chosen keeper's part from the plan's split between them.
  void refill() {
    final p = keeperPlan;
    if (p == null) return;
    final to = chosen(p);
    final split = contributionSplit(
      typedAmount(values['amount']) ?? BigInt.zero,
      p,
      from: sender,
      to: to.toSet(),
    );
    for (final k in keepers(p)) {
      final text = split?[k] == null ? '' : phpDecimal(split![k]!);
      values['keeper:$k'] = text;
      fields['keeper:$k']?.text = text;
    }
  }

  /// A new amount fills in each keeper's part from the plan's split.
  @override
  void changed(String key, String value) {
    super.changed(key, value);
    if (key != 'amount' || keeperPlan == null) return;
    setState(refill);
  }

  /// "Your part", "Nico's part".
  String partOf(String k) => k == me ? 'Your part' : '${who(k)}\u2019s part';

  /// One command id per keeper, made once, so a repeat asks about the same
  /// payments.
  late final Map<String, String> keeperIds = {};
  String keeperId(String k, int i) =>
      keeperIds.putIfAbsent(k, () => i == 0 ? id : newLocalId());

  /// The group's open plans a payment can be a contribution to (0.8), while
  /// Plan is on.
  List<GroupPlan> get plans => !groupHas(group, GroupTool.plan)
      ? const []
      : [
          for (final d in hub.toolsFor(group).docs('groupPlan'))
            GroupPlan(d, const []),
        ];
  String planName(String id) =>
      plans.where((p) => p.id == id).firstOrNull?.name ?? 'a plan';

  /// "This is a contribution to ‹plan›": a tick with one open plan, a choice
  /// with several. Counts toward the sender's planned share once confirmed.
  Widget contribution() {
    final open = plans;
    final c = CraftTheme.of(context);
    final note = Text(
      'It counts toward ${sender == me ? 'your' : '${who(sender)}’s'} planned share once it’s confirmed, like any payment.',
      style: Theme.of(context).textTheme.bodySmall
          ?.copyWith(color: c.secondary),
    );
    if (open.length == 1) {
      final p = open.single;
      return Padding(
        padding: gapAbove(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PersonCheck(
              key: const ValueKey('payment-contribution'),
              name: 'This is a contribution to ${p.name}',
              value: values['plan'] == p.id,
              onChanged: (yes) {
                setState(() => values['plan'] = yes ? p.id : '');
                retain();
              },
            ),
            note,
          ],
        ),
      );
    }
    return pickInput('plan', 'Contribution to', {
      '': 'Not a contribution',
      for (final p in open) p.id: p.name,
    }, helper: 'Counts toward the sender’s planned share once it’s confirmed.');
  }

  @override
  void initState() {
    super.initState();
    final draftId = widget.draftId;
    if (draftId != null) unawaited(restore(draftId));
  }

  Future<void> restore(String draftId) async {
    try {
      final draft = await writer.readDraft(draftId);
      if (draft != null) {
        for (final e in object(draft['fields']).entries) {
          if (values.containsKey(e.key) && e.value is String) {
            values[e.key] = e.value as String;
          }
        }
        // Whatever the group is now, the form only offers what still applies.
        if (!senders.contains(sender)) values['sender'] = me ?? '';
        if (!recipients.contains(recipient)) values['recipient'] = '';
        if (mode == 'full' && owed <= BigInt.zero) values['mode'] = 'custom';
        if (mode == 'selected' && openBills.isEmpty) values['mode'] = 'custom';
        dirty = true;
      }
    } catch (_) {
      error = 'Your saved draft could not be read. Reopen this profile.';
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  void dispose() {
    for (final field in fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  @override
  Map<String, dynamic> get draftData => {
    'title': SharedPaymentForm.title,
    'op': 'report',
  };

  /// The bills this payment can go against, with what's left on each.
  Map<String, BigInt> get openBills {
    if (recipient.isEmpty) return const {};
    return {
      for (final b in group.bills.keys)
        if (group.due(sender, recipient, bill: b) > BigInt.zero)
          b: group.due(sender, recipient, bill: b),
    };
  }

  BigInt allocated(String bill) =>
      typedAmount(values['allocation:$bill']) ?? BigInt.zero;
  Map<String, dynamic> get selected => {
    for (final b in group.bills.keys)
      if (allocated(b) > BigInt.zero)
        b: {'amount': '${allocated(b)}', 'revision': group.revision(b)['id']},
  };

  /// What's being logged, once it's a valid amount.
  BigInt? get amountNow => switch (mode) {
    'full' => owed,
    'selected' =>
      group.bills.keys
          .map(allocated)
          .fold<BigInt>(BigInt.zero, (a, b) => a + b),
    _ => typedAmount(values['amount']),
  };

  /// How the rules would apply it. Null until there's something to apply.
  SharedJson? get applied {
    final amount = amountNow;
    if (amount == null || amount <= BigInt.zero || recipient.isEmpty) {
      return null;
    }
    try {
      return group.settlementAllocation(
        sender,
        recipient,
        amount,
        selected: mode == 'selected' ? selected : null,
      );
    } on LocalRuleException {
      return null;
    }
  }

  bool get needsConsent {
    final p = applied;
    return p != null && (p['advance'] != '0' || p['overNet'] == true);
  }

  @override
  void check() {
    if (keeperPlan != null) return checkKeepers();
    if (recipient.isEmpty) reject('Choose who was paid.', field: 'recipient');
    if (recipient == sender) {
      reject('Choose two different people.', field: 'recipient');
    }
    if (answer('date').isEmpty) reject('Choose a date.', field: 'date');
    if (mode == 'full' && owed <= BigInt.zero) {
      reject(
        'Nothing is owed here right now. Choose Part of it to log it anyway.',
        field: 'mode',
      );
    }
    if (mode == 'custom' && answer('amount').isEmpty) {
      reject('Enter the amount.', field: 'amount');
    }
    if (mode == 'custom' && typedAmount(values['amount']) == null) {
      reject('Enter an amount like 1500.00.', field: 'amount');
    }
    if (mode == 'selected') {
      for (final b in group.bills.keys) {
        if (answer('allocation:$b').isNotEmpty &&
            typedAmount(values['allocation:$b']) == null) {
          reject('Enter an amount like 1500.00.', field: 'allocation:$b');
        }
      }
    }
    final amount = amountNow!;
    if (amount <= BigInt.zero) {
      reject(
        mode == 'selected'
            ? 'Enter an amount on at least one bill.'
            : 'Enter an amount greater than zero.',
        field: mode == 'selected' ? 'bills' : 'amount',
      );
    }
    try {
      group.settlementAllocation(
        sender,
        recipient,
        amount,
        selected: mode == 'selected' ? selected : null,
      );
    } on LocalRuleException catch (e) {
      reject(e.message, field: 'bills');
    }
    if (needsConsent && values['acknowledge'] != 'yes') {
      reject(
        'Confirm that’s right, or change the amount.',
        field: 'acknowledge',
      );
    }
  }

  /// A contribution to keepers: an amount and a date, and parts that add
  /// up to it.
  void checkKeepers() {
    if (answer('date').isEmpty) reject('Choose a date.', field: 'date');
    final amount = typedAmount(values['amount']);
    if (amount == null || amount <= BigInt.zero) {
      reject('Enter an amount like 1500.00.', field: 'amount');
    }
    final parts = keeperParts;
    if (parts.isEmpty) {
      reject('Tick at least one keeper.', field: 'keepersMode');
    }
    for (final e in parts.entries) {
      if (e.value == null || e.value! <= BigInt.zero) {
        reject('Enter each keeper\u2019s part.', field: 'keeper:${e.key}');
      }
    }
    if (sumMinor(parts.values.cast<BigInt>()) != amount) {
      reject(
        'The keepers\u2019 parts need to add up to ${source.amount(amount)}.',
        field: 'keeper:${parts.keys.first}',
      );
    }
  }

  /// Sends one payment per keeper, each tagged to the plan.
  @override
  Future<void> send() async {
    final p = keeperPlan;
    if (p == null) return super.send();
    for (final (i, e) in keeperParts.entries.indexed) {
      await writer.submit(
        group.id,
        'report',
        {
          'sender': sender,
          'recipient': e.key,
          'date': civilDate(values['date']!),
          'amount': '${e.value}',
          'mode': 'custom',
          'allocations': <String, dynamic>{},
          // Money a keeper holds for the plan is paid ahead of anything
          // owed; the form said so before Save.
          'acknowledge': true,
          'plan': p.id,
        },
        version: group.version,
        id: keeperId(e.key, i),
      );
    }
    saved = true;
  }

  @override
  Future<void> checkAgain() async {
    if (keeperPlan == null) return super.checkAgain();
    setState(() => busy = true);
    try {
      for (final id in keeperIds.values) {
        await writer.retry(id);
      }
      saved = true;
      unknown = false;
    } on LocalRuleException catch (e) {
      errorMessage = sharedReason(e.message);
      if (writer.online) unknown = false;
    } catch (_) {}
    if (mounted) setState(() => busy = false);
  }

  @override
  SharedJson command() {
    if (keeperPlan != null) return const {};
    final amount = amountNow!;
    return {
      'sender': sender,
      'recipient': recipient,
      'date': civilDate(values['date']!),
      'amount': '$amount',
      'mode': mode,
      'allocations': mode == 'selected' ? selected : <String, dynamic>{},
      'acknowledge': values['acknowledge'] == 'yes',
      if ((values['plan'] ?? '').isNotEmpty) 'plan': values['plan'],
    };
  }

  String who(String person) => personLabel(group, person, me);

  /// A name, and what's owed when that's something to know.
  String owedLabel(String person) {
    final due = owedBetween(group, sender, person);
    if (due <= BigInt.zero || source.hidden) return who(person);
    return '${who(person)} · owed ${source.amount(due)}';
  }

  void choose() => setState(() {
    if (recipient.isNotEmpty && owed <= BigInt.zero && mode == 'full') {
      values['mode'] = 'custom';
    }
    if (mode != 'full' && owed > BigInt.zero && answer('amount').isEmpty) {
      values['mode'] = 'full';
    }
    values['acknowledge'] = 'no';
  });

  Widget consent() {
    final a = source.amount, p = applied!;
    final ahead = sharedMinor(p['advance']);
    final over = amountNow! - (owed > BigInt.zero ? owed : BigInt.zero);
    final extra = ahead > over ? ahead : over;
    return shaken(
      'acknowledge',
      Padding(
        key: anchor('acknowledge'),
        padding: gapAbove(),
        child: OptionPicker<String>(
          helper: 'Say yes only if it really is right.',
          key: const ValueKey('native-select-acknowledge'),
          label: extra > BigInt.zero
              ? 'That’s ${a(extra)} more than what’s owed'
              : 'This is more than what’s owed',
          style: PickerStyle.radio,
          errorText: problemFor('acknowledge'),
          value: values['acknowledge'],
          options: const [
            PickerOption(
              value: 'yes',
              label: 'That is right',
              description: 'Keep the extra as paid ahead.',
            ),
            PickerOption(
              value: 'no',
              label: 'Let me check',
              description: 'Change the amount first.',
            ),
          ],
          onChanged: (x) {
            if (errorField == 'acknowledge') errorField = errorMessage = null;
            changed('acknowledge', x);
          },
        ),
      ),
    );
  }

  Widget billFields() {
    final a = source.amount;
    final bills = openBills;
    return shaken(
      'bills',
      Column(
        key: anchor('bills'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (bills.isEmpty)
            Padding(
              padding: EdgeInsets.only(top: CompactForm.fieldGap(context)),
              child: const InlineNotice('Nothing is owed on any bill here.'),
            ),
          for (final b in bills.entries)
            amountInput(
              'allocation:${b.key}',
              group.revision(b.key)['name'] as String,
              helper: 'Up to ${a(b.value)}',
            ),
          if (bills.isNotEmpty)
            FormRunningTotal(
              label: 'This payment',
              sum: amountNow ?? BigInt.zero,
              total: null,
              amount: a,
            ),
          if (errorField == 'bills')
            Padding(
              padding: const EdgeInsets.only(top: Space.xs),
              child: Text(
                errorMessage!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: CraftTheme.of(context).tone(NoticeTone.error).$1,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Log a contribution to keepers: who it goes to, the amount, each
  /// keeper's part when there are several, and the date.
  List<Widget> keeperDetails(GroupPlan p) {
    final text = Theme.of(context).textTheme;
    final c = CraftTheme.of(context);
    final all = keepers(p);
    final to = chosen(p);
    final names = [for (final k in to) who(k)];
    final mode = values['keepersMode'] ?? 'all';
    return [
      if (senders.length > 1)
        pickInput(
          'sender',
          'Who paid',
          {for (final x in senders) x: who(x)},
          required: true,
          onChanged: (_) => setState(refill),
        ),
      if (all.length > 1) ...[
        pickInput(
          'keepersMode',
          'Who gets it?',
          const {
            'all': 'All the keepers',
            'some': 'Some of them',
            'one': 'One of them',
          },
          style: PickerStyle.radio,
          descriptions: const {
            'all': 'Split by the plan\u2019s split.',
            'some': 'Split by the plan\u2019s split between the ones you tick.',
            'one': 'All of it to one keeper, as you agreed.',
          },
          onChanged: (_) => setState(refill),
        ),
        if (mode == 'some')
          for (final k in all)
            PersonCheck(
              key: ValueKey('keeper-pick-$k'),
              name: who(k),
              value: values['keeperPick:$k'] != 'no',
              onChanged: (yes) => setState(() {
                values['keeperPick:$k'] = yes ? 'yes' : 'no';
                refill();
              }),
            ),
        if (mode == 'one')
          pickInput('keeperOne', 'Which keeper?', {
            for (final k in all) k: who(k),
          }, onChanged: (_) => setState(refill)),
      ],
      Padding(
        padding: gapAbove(),
        child: InlineNotice(
          to.isEmpty
              ? 'Tick at least one keeper.'
              : '${joinWords(names)} ${to.length == 1 ? 'keeps' : 'keep'} this for ${p.name}. Until it\u2019s spent on the plan, it shows as ${to.length == 1 ? names.single : 'them'} owing ${sender == me ? 'you' : who(sender)}.',
          title: to.isEmpty ? 'Nobody chosen' : 'Goes to ${joinWords(names)}',
        ),
      ),
      amountInput('amount', 'Amount', required: true),
      if (to.length > 1) ...[
        for (final k in to) amountInput('keeper:$k', partOf(k), required: true),
        Padding(
          padding: const EdgeInsets.only(top: Space.xs),
          child: Text(
            'Filled in from the plan\u2019s split. Change them if the money went differently.',
            style: text.bodySmall?.copyWith(color: c.secondary),
          ),
        ),
      ],
      dateInput('date', 'Date paid', required: true),
    ];
  }

  Widget keeperReview(GroupPlan p) {
    final a = source.amount;
    final parts = keeperParts;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FactRow('Contribution to', p.name),
        FactRow('From', who(sender)),
        for (final e in parts.entries) FactRow('To ${who(e.key)}', a(e.value!)),
        FactRow('Date paid', civilDay(values['date']!)),
        SizedBox(height: CompactForm.fieldGap(context)),
        if (forMember && parts.keys.contains(me))
          InlineNotice(
            parts.length == 1
                ? 'You got it, so it counts at once. ${who(sender)} sees it and can dispute it if it\u2019s wrong.'
                : 'Your part counts at once, since you got it; each other keeper confirms theirs. ${who(sender)} can dispute yours if it\u2019s wrong.',
            title: 'Logged for ${who(sender)}',
          )
        else
          InlineNotice(
            parts.length == 1
                ? 'One payment, waiting for ${who(parts.keys.single)} to confirm.'
                : '${parts.length} payments, one to each keeper. Each waits for its keeper to confirm.',
            title: 'Waiting to be confirmed',
          ),
        SizedBox(height: CompactForm.fieldGap(context)),
        const InlineNotice(
          'This only records money given elsewhere. Your own accounts don\u2019t change.',
        ),
        ...reviewNotices(),
      ],
    );
  }

  List<Widget> details() {
    firstField = true;
    final a = source.amount;
    if (keeperPlan case final p?) return keeperDetails(p);
    return [
      if (senders.length > 1)
        pickInput(
          'sender',
          'Who paid',
          {for (final p in senders) p: who(p)},
          required: true,
          onChanged: (_) => choose(),
        ),
      pickInput(
        'recipient',
        senders.length > 1 ? 'Who was paid?' : 'Who did you pay?',
        {for (final p in recipients) p: owedLabel(p)},
        required: true,
        onChanged: (_) => choose(),
      ),
      pickInput(
        'mode',
        'How much',
        {
          if (owed > BigInt.zero) 'full': 'All of it · ${a(owed)}',
          'custom': 'Part of it',
          if (openBills.isNotEmpty) 'selected': 'Choose bills',
        },
        style: PickerStyle.radio,
        descriptions: {
          if (owed > BigInt.zero) 'full': 'Everything owed to them right now.',
          'custom': 'Any amount. It goes against the oldest bills first.',
          if (openBills.isNotEmpty)
            'selected': 'Say how much went against each bill.',
        },
        onChanged: (_) => setState(() => values['acknowledge'] = 'no'),
      ),
      if (mode == 'custom') amountInput('amount', 'Amount', required: true),
      if (mode == 'selected') billFields(),
      if (needsConsent) consent(),
      dateInput('date', 'Date paid', required: true),
      if (plans.isNotEmpty) contribution(),
    ];
  }

  Widget review() {
    final a = source.amount, amount = amountNow!, p = applied!;
    final ahead = sharedMinor(p['advance']);
    final bills = object(p['allocations']);
    final after = owed - amount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FactRow('Payment', '${who(sender)} → ${who(recipient)}'),
        FactRow('Amount', a(amount)),
        FactRow('Date paid', civilDay(values['date']!)),
        if ((values['plan'] ?? '').isNotEmpty)
          FactRow('Contribution to', planName(values['plan']!)),
        if (bills.isNotEmpty) ...[
          SizedBox(height: CompactForm.fieldGap(context)),
          SharedMoneyTable(
            key: const ValueKey('payment-review-table'),
            label: 'Applied to',
            columns: const ['Amount'],
            rows: [
              for (final b in bills.entries)
                (
                  group.revision(b.key)['name'] as String,
                  [a(sharedMinor(b.value['amount']))],
                ),
              if (ahead > BigInt.zero) ('Paid ahead', [a(ahead)]),
            ],
          ),
        ] else if (ahead > BigInt.zero)
          FactRow('Paid ahead', a(ahead)),
        SizedBox(height: CompactForm.fieldGap(context)),
        InlineNotice(
          after > BigInt.zero
              ? 'If it’s confirmed, ${who(sender) == 'You' ? 'you’d' : '${who(sender)} would'} still owe ${who(recipient)} ${a(after)}.'
              : after < BigInt.zero
              ? 'If it’s confirmed, ${who(recipient)} would owe ${who(sender) == 'You' ? 'you' : who(sender)} ${a(-after)}.'
              : 'If it’s confirmed, nothing is left between ${who(sender) == 'You' ? 'you' : who(sender)} and ${who(recipient)}.',
          title: 'Waiting for ${who(recipient)} to confirm',
        ),
        SizedBox(height: CompactForm.fieldGap(context)),
        const InlineNotice(
          'This only records a payment made elsewhere. Your own accounts don’t change.',
        ),
        ...reviewNotices(),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = loading
        ? const LoadingSkeleton.lines(label: 'your draft', lines: 4)
        : saved
        ? savedPanel('Payment logged')
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              errorNotices(),
              if (reviewing)
                keeperPlan == null ? review() : keeperReview(keeperPlan!)
              else
                ...details(),
              SizedBox(height: CompactForm.groupGap(context)),
              stepActions('Save'),
            ],
          );
    return framed(SharedPaymentForm.title, body);
  }
}

/// What a person can do to a payment that's been logged.
enum PaymentAnswer {
  confirm(
    'Confirm you received it',
    'confirmed',
    'Confirm',
    needsReason: false,
  ),
  dispute('Dispute this payment', 'disputed', 'Dispute'),
  cancel('Cancel this payment', 'cancelled', 'Cancel payment'),
  undo('Undo confirmation', 'reversed', 'Undo confirmation'),

  /// For the recipient: an admin any time, the sender after three days.
  confirmFor('Confirm for them', 'confirmed', 'Confirm for them'),

  /// The recipient's answers to a payment someone confirmed for them.
  confirmMyself(
    'Confirm it myself',
    'confirmed',
    'Confirm it myself',
    needsReason: false,
  ),
  notRight('That’s not right', 'disputed', 'Mark as disputed');

  const PaymentAnswer(
    this.title,
    this.state,
    this.action, {
    this.needsReason = true,
  });
  final String title, state, action;
  final bool needsReason;

  /// The title and button, with the recipient's name where it belongs.
  String titleFor(SharedPaymentRow p) =>
      this == confirmFor ? 'Confirm for ${p.to}' : title;
  String actionFor(SharedPaymentRow p) =>
      this == confirmFor ? 'Confirm for ${p.to}' : action;

  /// The modal's title, as the question it really asks (Simpler groups).
  String questionFor(
    SharedPaymentRow p,
    String Function(BigInt) amount,
  ) => switch (this) {
    confirm =>
      'Did you get ${amount(p.amount)} from ${p.from == 'You' ? 'yourself' : p.from}?',
    dispute => 'Say this payment isn’t right?',
    cancel => 'Cancel this payment?',
    undo => 'Undo your confirmation?',
    confirmFor => 'Confirm for ${p.to}?',
    confirmMyself => 'Confirm it yourself?',
    notRight => 'Say this isn’t right?',
  };
}

/// Asks, and sends the answer. A short form, so a dialog on Windows and a
/// sheet on Android. Returns true once the group has it.
Future<bool> showPaymentAnswer(
  BuildContext context,
  SharedHub hub,
  SharedGroup group,
  String payment,
  PaymentAnswer answer,
) async {
  final form = GlobalKey<_AnswerState>();
  final source = hub.source();
  final p = sharedPaymentRow(
    group,
    payment,
    group.participant(source.actor ?? ''),
    source.today,
  );
  final done = await showAdaptiveModal<bool>(
    context,
    title: answer.questionFor(p, source.amount),
    purpose: ModalPurpose.choice,
    body: _Answer(
      key: form,
      hub: hub,
      group: group,
      payment: payment,
      answer: answer,
    ),
    primary: ModalAction(
      answer.actionFor(p),
      value: true,
      destructive:
          answer == PaymentAnswer.cancel ||
          answer == PaymentAnswer.undo ||
          answer == PaymentAnswer.notRight,
      onPressed: () async => await form.currentState?.save() ?? false,
    ),
  );
  return done == true;
}

class _Answer extends StatefulWidget {
  const _Answer({
    super.key,
    required this.hub,
    required this.group,
    required this.payment,
    required this.answer,
  });
  final SharedHub hub;
  final SharedGroup group;
  final String payment;
  final PaymentAnswer answer;
  @override
  State<_Answer> createState() => _AnswerState();
}

class _AnswerState extends State<_Answer> {
  var command = newLocalId();
  final reason = TextEditingController();
  String? reasonError, problem, manualError;
  bool lost = false, manual = false;

  SharedGroup get g => widget.group;
  PaymentAnswer get answer => widget.answer;
  bool get forThem => answer == PaymentAnswer.confirmFor;

  @override
  void dispose() {
    reason.dispose();
    super.dispose();
  }

  /// Sends, and says whether the modal can close. After a lost answer the
  /// same command goes again, and the server answers from its receipt.
  Future<bool> save() async {
    final source = widget.hub.source();
    final needsTick =
        forThem ||
        (answer == PaymentAnswer.confirm &&
            paymentChoices(
              g,
              widget.payment,
              g.participant(source.actor ?? ''),
            ).manual);
    final why = reason.text.trim();
    setState(() {
      reasonError = answer.needsReason && why.isEmpty
          ? forThem
                ? 'Add a short note, so everyone can see why.'
                : 'Say why, so everyone can see it.'
          : null;
      manualError = needsTick && !manual
          ? forThem
                ? 'Tick this to confirm it for them.'
                : 'Tick this to record it for them.'
          : null;
      problem = null;
    });
    if (reasonError != null || manualError != null) return false;
    final latest = source.group(g.id);
    if (!lost && g.complete && latest != null && latest.version != g.version) {
      setState(
        () => problem = 'The group changed while you were working. Close this and check the payment again.',
      );
      return false;
    }
    try {
      await source.writer.submit(
        g.id,
        'resolve',
        {
          'settlement': widget.payment,
          'state': answer.state,
          'reason': why,
          'acknowledge': manual,
          if (forThem) 'onBehalf': true,
        },
        version: g.version,
        id: command,
      );
      return true;
    } on LocalRuleException catch (e) {
      setState(() {
        problem = sharedReason(e.message);
        command = newLocalId();
        lost = false;
      });
    } catch (_) {
      setState(() => lost = true);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final source = widget.hub.source();
    final me = g.participant(source.actor ?? '');
    final p = sharedPaymentRow(g, widget.payment, me, source.today);
    final choices = paymentChoices(g, widget.payment, me);
    final text = Theme.of(context).textTheme;
    final c = CraftTheme.of(context);
    final gap = SizedBox(height: CompactForm.fieldGap(context));
    final bills = [
      for (final b in p.applied.entries)
        if (g.bills.containsKey(b.key))
          (g.revision(b.key)['name'] as String, [source.amount(b.value)]),
      if (p.ahead > BigInt.zero) ('Paid ahead', [source.amount(p.ahead)]),
    ];
    final confirming =
        answer == PaymentAnswer.confirm || answer == PaymentAnswer.confirmFor;
    final tick = forThem
        ? '${p.to} hasn’t confirmed this themselves. I’m confirming it for them.'
        : 'I’m recording this for ${p.to}. They didn’t sign in to confirm it.';
    return CompactForm(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (lost) ...[
            const InlineNotice(
              lostResponseMessage,
              title: lostResponseTitle,
              tone: NoticeTone.warning,
              live: true,
            ),
            gap,
          ],
          if (problem != null) ...[
            InlineNotice(problem!, tone: NoticeTone.error, live: true),
            gap,
          ],
          Text(
            '${p.from} logged ${source.amount(p.amount)} to ${p.to == 'You' ? 'you' : p.to} on ${civilDay(p.date)}.',
          ),
          if (bills.isNotEmpty && confirming) ...[
            const SizedBox(height: Space.sm),
            SharedMoneyTable(
              label: 'Applied to',
              columns: const ['Amount'],
              rows: bills,
            ),
          ],
          if (answer == PaymentAnswer.undo) ...[
            gap,
            const Text('No money moves back. Only the group’s records change.'),
          ],
          if (answer == PaymentAnswer.confirmMyself) ...[
            gap,
            const Text(
              'It stays confirmed, now by you. Nothing in the balances changes.',
            ),
          ],
          if (answer == PaymentAnswer.notRight) ...[
            gap,
            const Text(
              'It goes back to disputed and stops counting in balances. The sender can cancel it and log it again. The amount doesn’t change.',
            ),
          ],
          if (answer.needsReason) ...[
            gap,
            HelpTextField(
              key: const ValueKey('payment-reason'),
              label: forThem ? 'Note' : 'Why',
              controller: reason,
              required: true,
              readOnly: lost,
              helper: forThem ? 'Everyone in the group sees it.' : null,
              errorText: reasonError,
            ),
          ],
          if (forThem ||
              (answer == PaymentAnswer.confirm && choices.manual)) ...[
            gap,
            PersonCheck(
              key: const ValueKey('payment-manual'),
              name: tick,
              value: manual,
              onChanged: lost
                  ? (_) {}
                  : (v) => setState(() {
                      manual = v;
                      manualError = null;
                    }),
            ),
            if (manualError != null)
              Text(
                manualError!,
                style: text.bodySmall?.copyWith(
                  color: c.tone(NoticeTone.error).$1,
                ),
              ),
          ],
          if (forThem) ...[
            gap,
            Text(
              '${p.to} gets a notice and can say it’s not right. It’s marked as confirmed by you, never by them.',
              key: const ValueKey('payment-for-them-note'),
              style: text.bodySmall?.copyWith(color: c.secondary),
            ),
          ],
        ],
      ),
    );
  }
}

/// "Ana", "Ana and Ben", "Ana, Ben and Cy".
String joinWords(List<String> words) => words.length <= 1
    ? words.join()
    : '${words.sublist(0, words.length - 1).join(', ')} and ${words.last}';
