import 'package:flutter/material.dart';

import '../connected/financial_contract.dart' show applyFinancialPlan;
import '../design_system/cue.dart';
import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../local/finance_domain.dart';
import '../local/local_finance_controller.dart';
import '../p0/exact_money.dart' show parsePhp;
import '../shared/group_tool_forms.dart' show MonthYearField;
import 'card_data.dart' show cardRecord;
import 'credit_data.dart';
import 'months_offered.dart' show MonthsChoice;

/// Change months (0.8, rule R20, built with Releasing 0.8): a purchase over
/// months gets other months, monthly payment or first payment after it's
/// logged. Its interest and fees name the purchase, and the purchase can't
/// be corrected while that charge stands (DOMAIN_RULES §21a), so it's three
/// records, in order, each with my reason and kept in Edit history:
///
/// 1. the standing interest-and-fees charge is reversed;
/// 2. the purchase is corrected with its new months;
/// 3. a new charge is logged when the new total is above the price.
///
/// The price, date and account don't change. Nothing here is a new rule or
/// record type: these are the commands Correct, Reverse and Log expense
/// already send.

/// The ids Change months saves under, made once per form, so a retry after
/// a failed save carries on where it stopped.
typedef MonthsChangeIds = ({String reverse, String correct, String interest});

MonthsChangeIds newMonthsChangeIds() =>
    (reverse: newLocalId(), correct: newLocalId(), interest: newLocalId());

/// The purchase over months that [purchase] (an action id) is now.
LocalRevision currentPurchase(LocalSnapshot s, String purchase) =>
    s.current
        .where(
          (r) => r.actionId == purchase && financeType(r) == 'cardPurchase',
        )
        .firstOrNull ??
    reject(
      'This purchase isn’t available any more. Go back and choose it again.',
    );

/// Whether a record's page offers Change months: the latest version of a
/// purchase over months that isn't from a group.
bool offersChangeMonths(LocalSnapshot s, LocalRevision r) =>
    financeType(r) == 'cardPurchase' &&
    r.change != 'reverse' &&
    !r.values.containsKey('sharedGroup') &&
    s.current.any((x) => x.id == r.id) &&
    OverMonths.of(r) != null;

/// What's still to save for Change months, against the records as they are
/// now, each command planned on the one before it, so a step the rules
/// refuse stops everything before anything is saved. Steps already saved
/// under [ids] are left out. [months] is empty for In full (a credit card
/// only), and then [monthly] and [first] are ignored.
List<LocalCommand> monthsChangeCommands(
  LocalSnapshot s,
  String purchase, {
  required String months,
  required String monthly,
  required String first,
  required String reason,
  required MonthsChangeIds ids,
}) {
  final p = currentPurchase(s, purchase);
  final over = months.isNotEmpty;
  final BigInt extra;
  if (over) {
    final sum = monthsTotal(phpDecimal(p.amount), months, monthly);
    if (sum == null) {
      reject('Enter the monthly payment.', field: 'monthly');
    }
    extra = sum.extra;
  } else {
    extra = BigInt.zero;
  }
  final out = <LocalCommand>[];
  var at = s;
  void add(String id, String kind, Map<String, String> values) {
    final command = LocalCommand(
      id: id,
      owner: at.owner,
      expectedVersion: at.version,
      kind: kind,
      values: values,
    );
    at = applyFinancialPlan(at, planLocal(at, command));
    out.add(command);
  }

  final old = interestFor(at, purchase);
  if (old != null && old.actionId != ids.interest) {
    add(ids.reverse, 'financeReversal', {
      'replace': old.id,
      'replaceVersion': '${old.number}',
      'reason': reason,
    });
  }
  if (p.id != ids.correct) {
    add(ids.correct, 'financeCorrection', {
      'replace': p.id,
      'replaceVersion': '${p.number}',
      'reason': reason,
      'months': over ? months : '',
      'monthly': over ? monthly.trim() : '',
      'first': over ? first : '',
    });
  }
  if (extra > BigInt.zero &&
      !at.revisions.any((r) => r.actionId == ids.interest)) {
    add(ids.interest, 'cardInterest', {
      'name': 'Interest and fees · ${p.title}',
      'amount': phpDecimal(extra),
      'card': p.values['card'] ?? '',
      'category': 'category-fees',
      'date': p.date,
      'postingDate': p.values['postingDate'] ?? p.date,
      'chargeFor': purchase,
      'reference': '',
      'notes': '',
      'acknowledge': 'false',
    });
  }
  return out;
}

/// Saves Change months one step at a time, each against the records as they
/// are then. A step whose receipt is already there is skipped, so a retry
/// never reverses or logs twice.
Future<void> saveMonthsChange(
  LocalFinancialController c,
  String purchase, {
  required String months,
  required String monthly,
  required String first,
  required String reason,
  required MonthsChangeIds ids,
}) async {
  for (var step = 0; step < 4; step++) {
    await c.reload();
    final left = monthsChangeCommands(
      c.snapshot,
      purchase,
      months: months,
      monthly: monthly,
      first: first,
      reason: reason,
      ids: ids,
    );
    LocalCommand? next;
    for (final command in left) {
      if (!await c.store.hasReceipt(command.id)) {
        next = command;
        break;
      }
    }
    if (next == null) break;
    await c.store.commit(next);
  }
  await c.reload();
}

/// The month part ("2026-12") of a first payment, or empty.
String _monthKey(String raw) =>
    RegExp(r'^[0-9]{4}-(0[1-9]|1[0-2])').hasMatch(raw)
    ? raw.substring(0, 7)
    : '';

/// Opens Change months for [purchase] (a revision of a purchase over
/// months): a dialog on Windows, a sheet on a phone.
Future<void> openChangeMonths(
  BuildContext context,
  LocalFinancialController c,
  LocalRevision purchase,
) async {
  final key = GlobalKey<_ChangeMonthsFormState>();
  final ids = newMonthsChangeIds();
  Future<bool> save() async {
    final answer = key.currentState?.answer();
    if (answer == null) return false;
    try {
      await saveMonthsChange(
        c,
        purchase.actionId,
        months: answer.months,
        monthly: answer.monthly,
        first: answer.first,
        reason: answer.reason,
        ids: ids,
      );
      return true;
    } on LocalRuleException catch (e) {
      key.currentState?.fail(e.message, field: e.field);
      return false;
    } catch (_) {
      key.currentState?.fail(
        'Couldn’t confirm the save. Check the purchase’s Edit history before trying again.',
      );
      return false;
    }
  }

  await showAdaptiveModal<bool>(
    context,
    title: 'Change months',
    purpose: ModalPurpose.choice,
    body: _ChangeMonthsForm(key: key, c: c, purchase: purchase),
    primary: ModalAction('Save', value: true, onPressed: save),
  );
}

class _ChangeMonthsForm extends StatefulWidget {
  const _ChangeMonthsForm({super.key, required this.c, required this.purchase});
  final LocalFinancialController c;
  final LocalRevision purchase;

  @override
  State<_ChangeMonthsForm> createState() => _ChangeMonthsFormState();
}

class _ChangeMonthsFormState extends State<_ChangeMonthsForm> {
  late final LocalRevision p = widget.purchase;
  late final LocalRevision? account = cardRecord(
    widget.c.snapshot,
    p.values['card'] ?? '',
  );
  late String months = p.values['months'] ?? '';
  late String first = p.values['first'] ?? '';
  late final monthly = TextEditingController(text: p.values['monthly'] ?? '');
  final reason = TextEditingController();
  String? monthlyError, reasonError, problem;

  /// Where each problem shows, so a refused save brings it into view: on a
  /// phone the sheet can hide it below the fold.
  final _anchors = {
    for (final k in ['problem', 'monthly', 'reason']) k: GlobalKey(),
  };

  void _reveal(String key) {
    Cue.error(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _anchors[key]?.currentContext;
      if (target == null || !target.mounted) return;
      Scrollable.ensureVisible(
        target,
        alignment: .15,
        duration: Motion.of(context, Motion.medium),
        curve: Motion.move,
      );
    });
  }

  @override
  void dispose() {
    monthly.dispose();
    reason.dispose();
    super.dispose();
  }

  void fail(String message, {String? field}) {
    setState(() {
      if (field == 'monthly') {
        monthlyError = message;
      } else {
        problem = message;
      }
    });
    _reveal(field == 'monthly' ? 'monthly' : 'problem');
  }

  bool get over => months.isNotEmpty;

  /// The months it can take: the account's lengths and the one it was saved
  /// with, In full first on a credit card (as Log expense offers them).
  Map<String, String> get options {
    final later = isPayLater(account);
    final kept = int.tryParse(p.values['months'] ?? '');
    return {
      if (!later) '': 'In full',
      for (final t in {
        ...offeredTerms(account),
        if (kept != null && kept >= 1 && kept <= 120) kept,
      }.toList()..sort())
        '$t': termLabel(t),
    };
  }

  /// The answers, or null with the problems shown on their fields.
  ({String months, String monthly, String first, String reason})? answer() {
    final typed = monthly.text.trim();
    String? mError, rError, whole;
    if (over) {
      BigInt? value;
      try {
        value = typed.isEmpty ? null : parsePhp(typed);
      } on FormatException {
        value = null;
      }
      if (value == null || value <= BigInt.zero) {
        mError = 'Enter the monthly payment, as the provider shows it.';
      }
    }
    if (reason.text.trim().isEmpty) rError = 'Say why you’re changing this.';
    BigInt? was;
    try {
      was = parsePhp((p.values['monthly'] ?? '').trim());
    } on FormatException {
      was = null;
    }
    BigInt? now;
    try {
      now = over && typed.isNotEmpty ? parsePhp(typed) : null;
    } on FormatException {
      now = null;
    }
    final same =
        months == (p.values['months'] ?? '') &&
        (!over || now == was) &&
        (!over || _monthKey(first) == _monthKey(p.values['first'] ?? ''));
    if (mError == null && same) {
      whole = 'Nothing changed. Choose other months, monthly payment or first payment.';
    }
    setState(() {
      monthlyError = mError;
      reasonError = rError;
      problem = whole;
    });
    if (mError != null || rError != null || whole != null) {
      _reveal(
        whole != null
            ? 'problem'
            : mError != null
            ? 'monthly'
            : 'reason',
      );
      return null;
    }
    return (
      months: months,
      monthly: over ? typed : '',
      first: over ? first : '',
      reason: reason.text.trim(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final theme = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final sum = over
        ? monthsTotal(phpDecimal(p.amount), months, monthly.text)
        : null;
    final gap = CompactForm.fieldGap(context);
    return Column(
      key: const ValueKey('change-months-form'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (problem != null) ...[
          KeyedSubtree(
            key: _anchors['problem'],
            child: InlineNotice(problem!, tone: NoticeTone.error, live: true),
          ),
          SizedBox(height: gap),
        ],
        Text(
          c.amountsHidden ? p.title : '${p.title} · ${c.amount(p.amount)}',
          key: const ValueKey('change-months-purchase'),
          style: text.titleSmall,
        ),
        const SizedBox(height: Space.xs),
        Text(
          'The price, date and account stay. Its interest and fees are logged again for the new months.',
          style: text.bodySmall?.copyWith(color: theme.secondary),
        ),
        SizedBox(height: gap),
        MonthsChoice(
          keyPrefix: 'change-months',
          label: 'Months',
          options: options,
          value: months,
          helper: isPayLater(account)
              ? 'One of the months it offers. Add others in its details.'
              : 'In full, or one of the months its installment plan offers.',
          onChanged: (v) => setState(() {
            months = v;
            problem = null;
          }),
        ),
        if (over) ...[
          SizedBox(height: gap),
          KeyedSubtree(
            key: _anchors['monthly'],
            // The kit's amount field, as every money form has: it reads
            // "1,100.00" until focused, and has the calculator (0.9).
            child: AmountField(
              key: const ValueKey('change-months-monthly'),
              label: 'Monthly payment',
              required: true,
              controller: monthly,
              helper: 'As the provider’s app shows it.',
              errorText: monthlyError,
              onChanged: (_) => setState(() {
                monthlyError = null;
                problem = null;
              }),
            ),
          ),
          SizedBox(height: gap),
          MonthYearField(
            key: const ValueKey('change-months-first'),
            label: 'First payment',
            value: first,
            none: 'The month after it’s bought',
            helper:
                'The month of the first installment; empty is the month after.',
            onChanged: (v) => setState(() {
              first = v;
              problem = null;
            }),
          ),
          if (sum != null)
            Padding(
              key: const ValueKey('change-months-total'),
              padding: const EdgeInsets.only(top: Space.xs),
              child: Text(
                c.amountsHidden
                    ? 'The total shows here.'
                    : [
                        'Total ${c.amount(sum.total)}',
                        sum.extra == BigInt.zero
                            ? 'No interest'
                            : 'Interest and fees ${c.amount(sum.extra)}, logged as its own charge',
                      ].join(' · '),
                style: text.bodySmall?.copyWith(color: theme.secondary),
              ),
            ),
        ],
        SizedBox(height: gap),
        KeyedSubtree(
          key: _anchors['reason'],
          child: HelpTextField(
            key: const ValueKey('change-months-reason'),
            label: 'Why?',
            required: true,
            controller: reason,
            helper: 'Kept with the change in its Edit history.',
            errorText: reasonError,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() => reasonError = null),
          ),
        ),
      ],
    );
  }
}
