import 'package:flutter/material.dart';

import '../app/overview_cards.dart' show civilLabel;
import '../app/overview_data.dart' show overviewDebtProgress;
import '../connected/financial_contract.dart' show applyFinancialPlan;
import '../design_system/cue.dart';
import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../local/finance_domain.dart';
import '../local/local_finance_controller.dart';
import 'form_mechanics.dart' show isSyncBlock, syncBlockedMessage;

/// Removing a debt added by mistake (0.9, §8). A debt's schedule, payments,
/// breakdowns, payoff and lender charges all name it, so the debt can't be
/// reversed while they stand. Its record page lists them and reverses them
/// together, each before anything it depends on, the debt last.
///
/// Nothing here is a new rule or record type: each step is the same
/// `financeReversal` that Reverse sends, with one reason for all of them,
/// and each is kept in Edit history. Nothing is deleted; money doesn't move.
/// It only changes my records.

/// The records that are reversed together with everything that names them:
/// a debt added with Add a debt, or a new loan.
bool reversesWithDependents(LocalRevision r) =>
    const {'debtImport', 'borrowing'}.contains(financeType(r));

/// Every current record that depends on [debt], directly or through another
/// (a breakdown on a payment, a payment on the schedule), attached files
/// left out, in the order they're reversed: each before anything it depends
/// on. Among those free at a step: a payoff first (the rules check it adds
/// up), then charges and waivers, breakdowns, payments newest first, then
/// the schedule.
List<LocalRevision> debtDependents(LocalSnapshot s, LocalRevision debt) {
  final found = <LocalRevision>[debt];
  for (var grew = true; grew;) {
    grew = false;
    for (final r in s.current) {
      if (financeType(r) == 'financialFile' || found.any((x) => x.id == r.id)) {
        continue;
      }
      if (found.any((x) => financeDependsOn(r, x))) {
        found.add(r);
        grew = true;
      }
    }
  }
  int rank(LocalRevision r) => switch (financeType(r)) {
    'debtPayoff' => 0,
    'debtAdjustment' => 1,
    'debtClassification' => 2,
    'debtPayment' => 3,
    'debtSchedule' => 4,
    _ => 5,
  };
  final left = found.skip(1).toList();
  final ordered = <LocalRevision>[];
  while (left.isNotEmpty) {
    final free =
        left
            .where(
              (r) => !left.any((o) => o.id != r.id && financeDependsOn(o, r)),
            )
            .toList()
          ..sort((a, b) {
            final byKind = rank(a).compareTo(rank(b));
            if (byKind != 0) return byKind;
            final byDate = b.date.compareTo(a.date);
            return byDate != 0 ? byDate : b.id.compareTo(a.id);
          });
    if (free.isEmpty) {
      reject(
        'These records depend on each other in a way that can’t be '
        'reversed together. Reverse them one at a time.',
      );
    }
    ordered.add(free.first);
    left.remove(free.first);
  }
  return ordered;
}

/// What a dependent is, in the list.
String dependentKind(LocalRevision r) => switch (financeType(r)) {
  'debtSchedule' => 'Payment schedule',
  'debtPayment' => 'Payment',
  'debtClassification' => 'Payment breakdown',
  'debtPayoff' => 'Early payoff',
  'debtAdjustment' => 'Lender charge or waiver',
  'debtImport' => 'The debt',
  'borrowing' => 'The loan',
  _ => r.title,
};

/// The current debt record for [debt] (an action id), or null once it's
/// reversed.
LocalRevision? currentDebt(LocalSnapshot s, String debt) => s.current
    .where((r) => r.actionId == debt && reversesWithDependents(r))
    .firstOrNull;

/// What's still to save, against the records as they are now: one reversal
/// per dependent, then the debt, each planned on the one before, so a step
/// the rules refuse stops everything before anything is saved. Each record
/// keeps the command id it got the first time ([ids], by revision id), so a
/// retry never reverses anything twice; a record already reversed is no
/// longer current and drops out.
List<LocalCommand> debtReversalCommands(
  LocalSnapshot s,
  String debt, {
  required String reason,
  required Map<String, String> ids,
}) {
  final d = currentDebt(s, debt);
  if (d == null) return const [];
  final out = <LocalCommand>[];
  var at = s;
  for (final r in [...debtDependents(s, d), d]) {
    final command = LocalCommand(
      id: ids.putIfAbsent(r.id, newLocalId),
      owner: at.owner,
      expectedVersion: at.version,
      kind: 'financeReversal',
      values: {
        'replace': r.id,
        'replaceVersion': '${r.number}',
        'reason': reason,
      },
    );
    at = applyFinancialPlan(at, planLocal(at, command));
    out.add(command);
  }
  return out;
}

/// Saves the reversals one at a time, each against the records as they are
/// then. A connected profile syncs between steps, since a reversal needs the
/// latest records and nothing waiting (the way Add a debt saves its
/// schedule). A step whose receipt is already there is skipped.
Future<void> saveDebtReversal(
  LocalFinancialController c,
  String debt, {
  required String reason,
  required Map<String, String> ids,
}) async {
  for (var step = 0; step < 256; step++) {
    if (c.connected && step > 0) await c.syncLatest?.call();
    await c.reload();
    final left = debtReversalCommands(
      c.snapshot,
      debt,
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
  if (currentDebt(c.snapshot, debt) != null) {
    reject(
      'Some of these are saved and still waiting to sync. Once they have, '
      'open the debt’s record again to finish.',
    );
  }
}

/// What reversing them all changes in my records: what I owe on the debt,
/// and each account's balance (a payment comes back to the account it was
/// logged from).
({BigInt? owed, Map<String, BigInt> accounts}) debtReversalEffect(
  LocalSnapshot s,
  LocalRevision debt,
  List<LocalRevision> records,
) {
  final today = civilToday();
  final owed = overviewDebtProgress(
    s,
    today,
  ).where((d) => d.debt.actionId == debt.actionId).firstOrNull?.outstanding;
  final accounts = <String, BigInt>{};
  for (final r in [...records, debt]) {
    for (final p in r.postings) {
      if (p.ledger != 'cash' || p.account == null) continue;
      accounts[p.account!] = (accounts[p.account!] ?? BigInt.zero) - p.amount;
    }
  }
  accounts.removeWhere((_, v) => v == BigInt.zero);
  return (owed: owed, accounts: accounts);
}

/// Opens the review for reversing [debt] and everything that depends on it.
Future<void> openDebtReversal(
  BuildContext context,
  LocalFinancialController c,
  LocalRevision debt,
) async {
  final key = GlobalKey<_DebtReversalFormState>();
  final ids = <String, String>{};
  final count = debtDependents(c.snapshot, debt).length + 1;
  Future<bool> save() async {
    final reason = key.currentState?.answer();
    if (reason == null) return false;
    try {
      await saveDebtReversal(c, debt.actionId, reason: reason, ids: ids);
      // Reversed (0.9, §10): soft down once, as the review closes; the rows
      // underneath leave silently.
      if (context.mounted) Cue.softDown(context);
      return true;
    } on LocalRuleException catch (e) {
      key.currentState?.fail(
        isSyncBlock(e) ? syncBlockedMessage : e.message,
        field: e.field,
      );
      return false;
    } catch (_) {
      key.currentState?.fail(
        'Couldn’t confirm the save. Check the debt’s Edit history before trying again.',
      );
      return false;
    }
  }

  await showAdaptiveModal<bool>(
    context,
    title: 'Reverse this debt',
    purpose: ModalPurpose.choice,
    body: _DebtReversalForm(key: key, c: c, debt: debt),
    primary: ModalAction(
      'Reverse $count records',
      value: true,
      destructive: true,
      onPressed: save,
    ),
  );
}

class _DebtReversalForm extends StatefulWidget {
  const _DebtReversalForm({super.key, required this.c, required this.debt});
  final LocalFinancialController c;
  final LocalRevision debt;

  @override
  State<_DebtReversalForm> createState() => _DebtReversalFormState();
}

class _DebtReversalFormState extends State<_DebtReversalForm> {
  final reason = TextEditingController();
  String? reasonError, problem;

  @override
  void dispose() {
    reason.dispose();
    super.dispose();
  }

  String? answer() {
    final why = reason.text.trim();
    setState(() {
      reasonError = why.isEmpty ? 'Say why you’re reversing this.' : null;
      problem = null;
    });
    return why.isEmpty ? null : why;
  }

  void fail(String message, {String? field}) => setState(() {
    if (field == 'reason') {
      reasonError = message;
    } else {
      problem = message;
    }
  });

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final s = c.snapshot;
    final theme = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: theme.secondary);
    final gap = CompactForm.fieldGap(context);
    final hidden = c.amountsHidden;
    List<LocalRevision> records;
    try {
      records = debtDependents(s, widget.debt);
    } on LocalRuleException catch (e) {
      return InlineNotice(e.message, tone: NoticeTone.error);
    }
    final effect = debtReversalEffect(s, widget.debt, records);
    String signed(BigInt v) =>
        '${v < BigInt.zero ? '−' : '+'}${c.amount(v.abs())}';
    String accountName(String id) =>
        s.accounts.where((a) => a.id == id).firstOrNull?.name ?? 'Account';
    final all = [...records, widget.debt];
    return Column(
      key: const ValueKey('debt-reversal-form'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (problem != null) ...[
          InlineNotice(problem!, tone: NoticeTone.error, live: true),
          SizedBox(height: gap),
        ],
        Text(widget.debt.title, style: text.titleSmall),
        const SizedBox(height: Space.xs),
        Text(
          'Reversed in this order, each kept in Edit history. This changes '
          'your records only; no money moves.',
          style: muted,
        ),
        const SizedBox(height: Space.sm),
        for (final (i, r) in all.indexed)
          Padding(
            key: ValueKey('debt-reversal-step-$i'),
            padding: const EdgeInsets.symmetric(vertical: Space.xxs),
            child: Text(
              [
                '${i + 1}. ${dependentKind(r)}',
                civilLabel(r.date),
                if (!hidden &&
                    r.amount != BigInt.zero &&
                    financeType(r) != 'debtSchedule')
                  c.amount(r.amount),
              ].join(' · '),
              style: text.bodyMedium,
            ),
          ),
        SizedBox(height: gap),
        Text('What changes in your records', style: text.titleSmall),
        const SizedBox(height: Space.xs),
        Text(
          key: const ValueKey('debt-reversal-owed'),
          hidden || effect.owed == null
              ? 'What you owe on this debt goes, and it leaves Debts'
              : 'What you owe ${signed(-effect.owed!)} · it leaves Debts',
          style: text.bodyMedium,
        ),
        for (final MapEntry(key: id, value: v) in effect.accounts.entries)
          Text(
            key: ValueKey('debt-reversal-account-$id'),
            hidden
                ? '${accountName(id)}: its payments come back to it'
                : '${accountName(id)} ${signed(v)}',
            style: text.bodyMedium,
          ),
        SizedBox(height: gap),
        HelpTextField(
          key: const ValueKey('debt-reversal-reason'),
          label: 'Why?',
          required: true,
          controller: reason,
          helper: 'Kept with each record in its Edit history.',
          errorText: reasonError,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => setState(() => reasonError = null),
        ),
      ],
    );
  }
}
