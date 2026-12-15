import 'package:flutter/material.dart';

import '../../../design_system/kit/kit.dart' show DateField;
import '../../../design_system/theme.dart' show Space;
import '../../../design_system/kit/review.dart';
import '../../../local/finance_domain.dart';

/// Reads the validated plan. Never parses prose or recalculates a command.
class FinancialReview extends StatelessWidget {
  const FinancialReview({
    super.key,
    required this.plan,
    required this.snapshot,
    required this.amount,
    this.hidden = false,
    this.commandId,
    this.details = const {},
    this.quietNotes = false,
    this.title,
    this.dateLine,
    this.summary = false,
    this.receipt = false,
  });
  final LocalPlan plan;
  final LocalSnapshot snapshot;
  final String Function(BigInt) amount;
  final bool hidden;
  final String? commandId;
  final Map<String, String> details;

  /// Keeps the rules' own notes inside the details disclosure.
  final bool quietNotes;

  /// The record's title for the eye, when it differs from the stored one.
  final String Function(LocalRevision)? title;

  /// The line under the title, when the record's own date means nothing to
  /// the eye: a new schedule says when its first payment is (0.9, §5).
  final String? dateLine;

  /// The Review step (24 November): the record, its date and its main rows
  /// open, the rest folded under What changes, so the button shows without
  /// scrolling.
  final bool summary;

  /// After saving (24 November): everything folded under View details,
  /// because the title card already names the record ([recordLine]).
  final bool receipt;

  /// The saved record in a line, for the title card: "Sample Debt ·
  /// ₱20,000.00".
  static String? recordLine(
    LocalPlan? plan,
    String Function(BigInt) amount, {
    bool hidden = false,
    String Function(LocalRevision)? title,
  }) {
    final r = plan?.revision;
    if (r == null) return null;
    return [
      title?.call(r) ?? r.title,
      if (!hidden && !(r.postings.isEmpty && r.amount == BigInt.zero))
        amount(r.amount),
    ].join(' · ');
  }

  /// How many of the form's own details a Review summary shows open.
  static const summaryDetails = 3;

  static const labels = {
    'cash': 'Cash movement',
    'expense': 'Spending',
    'income': 'Income',
    'card_liability': 'Credit debt',
    'debt_liability': 'What you owe',
    'receivable': 'Owed to you',
    'shared_receivable': 'Owed to you in a group',
    'shared_payable': 'You owe in a group',
    'shared_clearing': 'Group payments not counted yet',
    'payable': 'You owe',
    'equity': 'Opening balance',
    'private_clearing': 'Not in your group balance yet',
  };
  static const credits = {
    'income',
    'card_liability',
    'debt_liability',
    'payable',
    'shared_payable',
    'equity',
  };

  static String _day(String date) => DateField.format(DateTime.parse(date));

  String accountName(String id) => plan.account?.id == id
      ? plan.account!.name
      : snapshot.accounts.where((a) => a.id == id).firstOrNull?.name ?? id;

  Widget posting(LocalPosting p) {
    final known = labels.containsKey(p.ledger);
    final value = credits.contains(p.ledger) ? -p.amount : p.amount;
    final category = snapshot.categories
        .where((c) => c.id == p.category)
        .firstOrNull
        ?.name;
    // Add a debt (0.9, §3): a debt I already had, as on the record page,
    // never "Opening balance · Decreases by ₱…". Accounts and cards keep it.
    final opening =
        p.ledger == 'equity' &&
        plan.revision != null &&
        financeType(plan.revision!) == 'debtImport';
    return ReviewRow(
      opening
          ? 'Owed before tracking'
          : labels[p.ledger] ?? p.ledger.replaceAll('_', ' '),
      hidden
          ? 'Amounts hidden'
          : opening
          ? amount(p.amount.abs())
          : known
          ? '${value.isNegative ? 'Decreases by' : 'Increases by'} ${amount(value.abs())}'
          : 'Changes by ${amount(p.amount)}',
      detail: [
        if (p.account != null) accountName(p.account!),
        ?category,
        _day(p.date),
      ].join(' · '),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = plan.revision;
    final prior = r?.previous == null
        ? null
        : snapshot.revisions.where((x) => x.id == r!.previous).firstOrNull;
    final generated = <String>{
      for (final p in r?.postings ?? <LocalPosting>[]) ...[
        '${p.ledger.replaceAll('_', ' ')}: ${phpDecimal(p.amount)} PHP on ${p.date}.',
        if (p.account != null)
          '${accountName(p.account!)}: ${phpDecimal(p.amount)} PHP on ${p.date}.',
        if (p.category != null)
          '${p.ledger == 'income' ? 'Recognized income' : 'Recognized spending'} · ${snapshot.categories.where((c) => c.id == p.category).firstOrNull?.name}: ${phpDecimal(p.ledger == 'income' ? -p.amount : p.amount)} PHP on ${p.date}.',
      ],
    };
    // A form's defaults can fill these on records they don't apply to; a
    // record's own id (a new debt's) and an id with no name aren't shown.
    final refs = <Widget>[
      if (r != null)
        for (final key in [
          if (financeType(r).startsWith('card')) 'card',
          'debt',
          if (financeType(r) == 'transfer') 'destination',
        ])
          if (r.values[key] case final String id
              when id.isNotEmpty && id != r.actionId && id != r.id)
            if (snapshot.accounts.where((x) => x.id == id).firstOrNull?.name ??
                    snapshot.revisions
                        .where((x) => x.actionId == id || x.id == id)
                        .lastOrNull
                        ?.title
                case final String name)
              ReviewRow(
                switch (key) {
                  // A pay-later account isn't a card (0.9, 9.7).
                  'card'
                      when snapshot.revisions
                              .where((x) => x.actionId == id || x.id == id)
                              .lastOrNull
                              ?.values['cardKind'] ==
                          'later' =>
                    'Account',
                  'card' => 'Card',
                  'debt' => 'Debt',
                  _ => 'To',
                },
                name,
                compact: summary,
              ),
    ];
    final head = r == null
        ? const <Widget>[]
        : [
            ReviewRow(
              title?.call(r) ?? r.title,
              hidden
                  ? 'Amounts hidden'
                  : r.postings.isEmpty && r.amount == BigInt.zero
                  ? 'No money moves'
                  : amount(r.amount),
              emphasis: true,
              detail: dateLine ?? 'Date · ${_day(r.date)}',
            ),
            ...refs,
          ];
    final changes = r == null
        ? const <Widget>[]
        : [
            if (prior != null) ...[
              Text(
                r.change == 'reverse'
                    ? 'These come off on their original dates. The earlier version stays in Edit history.'
                    : 'These replace the earlier values. It isn’t logged as a new record.',
              ),
              if (r.change == 'replace') const SectionHeading('Before'),
              for (final p in prior.postings) posting(p),
              if (r.change == 'replace') const SectionHeading('After'),
            ],
            for (final p in r.postings) posting(p),
            if (prior == null && !r.postings.any((p) => p.ledger == 'cash'))
              const ReviewRow('Cash movement', 'None'),
          ];
    final heading = r == null
        ? 'Details'
        : r.change == 'replace'
        ? 'What changes now'
        : r.change == 'reverse'
        ? 'What’s removed'
        : 'What changes';
    final notes = hidden
        ? const Text('Amounts hidden.')
        : !quietNotes
        ? ReviewNotes(plan.effects.where((e) => !generated.contains(e)))
        : null;
    // The change id and version only: the rules' own notes repeat the rows
    // above in their terms.
    final evidence = FormEvidence(
      children: [
        if (commandId != null) SelectableText('Change: $commandId'),
        if (r != null)
          SelectableText(
            'Version: ${r.number}\nEarlier version: ${r.previous ?? 'None'}\nSource: ${r.source ?? 'None'}',
          ),
      ],
    );
    final shownDetails = hidden
        ? const <MapEntry<String, String>>[]
        : [...details.entries];

    if (receipt) {
      return ReviewFold(
        title: 'View details',
        children: [
          ...head,
          if (r != null) ...[
            const Divider(height: 24),
            SectionHeading(heading, spaced: false),
            ...changes,
          ],
          if (shownDetails.isNotEmpty) ...[
            const SectionHeading('Details'),
            for (final e in shownDetails) ReviewRow(e.key, e.value),
          ],
          ?notes,
          // Already inside View details: the ids show as they are.
          ...evidence.children.map(
            (id) => Padding(
              padding: const EdgeInsets.only(top: Space.sm),
              child: id,
            ),
          ),
        ],
      );
    }

    if (summary) {
      // The accounts and categories the record touches, from its rows.
      final accounts = {
        for (final p in r?.postings ?? <LocalPosting>[])
          if (p.account != null) accountName(p.account!),
      };
      final categories = {
        for (final p in r?.postings ?? <LocalPosting>[])
          if (snapshot.categories.where((c) => c.id == p.category).firstOrNull
              case final c?)
            c.name,
      };
      final open = shownDetails.take(summaryDetails).toList();
      final rest = shownDetails.skip(summaryDetails).toList();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...head,
          if (accounts.isNotEmpty)
            ReviewRow(
              accounts.length == 1 ? 'Account' : 'Accounts',
              accounts.join(', '),
              compact: true,
            ),
          if (categories.isNotEmpty)
            ReviewRow('Category', categories.join(', '), compact: true),
          for (final e in open) ReviewRow(e.key, e.value, compact: true),
          ReviewFold(
            title: heading,
            children: [
              ...changes,
              if (rest.isNotEmpty) ...[
                const SectionHeading('Details'),
                for (final e in rest) ReviewRow(e.key, e.value),
              ],
              ?notes,
              evidence,
            ],
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (r != null) ...[
          ...head,
          const Divider(height: 24),
          SectionHeading(heading, spaced: false),
          ...changes,
        ],
        if (shownDetails.isNotEmpty) ...[
          const SectionHeading('Details'),
          for (final e in shownDetails) ReviewRow(e.key, e.value),
        ],
        ?notes,
        evidence,
      ],
    );
  }
}
