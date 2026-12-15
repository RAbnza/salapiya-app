import '../app/overview_cards.dart' show civilLabel;
import '../local/finance_domain.dart';
import '../p0/exact_money.dart';
import 'files_data.dart';
import 'money_data.dart';
import 'planning_data.dart';

/// What a Cards, Planning or Files record holds, in plain labels, with ids
/// resolved to names. Empty for any other record, whose page lists its own.
/// Amounts go through [amount], so hidden amounts stay hidden.
List<(String, String?)> recordFacts(
  LocalSnapshot s,
  LocalRevision r,
  String Function(BigInt) amount,
  String Function(String?) categoryName,
) {
  final v = r.values;
  String? text(String key) =>
      (v[key] ?? '').trim().isEmpty ? null : v[key]!.trim();
  String? date(String key) => text(key) == null ? null : civilLabel(text(key)!);
  String? money(String key) =>
      text(key) == null ? null : amount(parsePhp(text(key)!));
  LocalRevision? record(String key) {
    final id = text(key);
    if (id == null) return null;
    return s.revisions
        .where((x) => x.id == id || x.actionId == id)
        .lastOrNull;
  }

  String? name(String key) {
    final found = record(key);
    return found == null ? null : recordTitle(found);
  }

  String? yes(String key) => text(key) == 'true' ? 'Yes' : 'No';
  String? account(String key) =>
      s.accounts.where((a) => a.id == text(key)).firstOrNull?.name;
  String? status() => switch (text('status')) {
    'active' => 'Active',
    'archived' => 'Archived',
    'completed' => 'Completed',
    'suspended' => 'Suspended',
    final other => other,
  };
  // A pay-later account isn't a card: "Account", as its forms say (9.7).
  final later = record('card')?.values['cardKind'] == 'later';
  final card = (later ? 'Account' : 'Card', name('card'));
  return switch (financeType(r)) {
    'creditCard' => [
      ('Issuer', text('issuer')),
      ('Credit limit', money('limit')),
    ],
    'cardPurchase' || 'cardFee' || 'cardInterest' => [
      card,
      ('Date it posted', date('postingDate')),
      ('Pending charge', name('authorization')),
    ],
    'cardRefund' => [
      card,
      ('Original purchase', name('purchase')),
      ('Why', text('reason')),
    ],
    'cardAuthorization' => [card],
    'statement' => [
      card,
      (
        'Period',
        text('start') == null || text('end') == null
            ? null
            : periodHeading(text('start')!, text('end')!),
      ),
      ('Statement date', date('issued')),
      ('Due date', date('due')),
      ('Minimum due', money('minimum')),
      ('Confirmed', yes('verified')),
    ],
    'statementLink' => [
      card,
      ('Statement', name('statement')),
      ('Activity', name('activity')),
      ('Confirmed', yes('verified')),
    ],
    'cardAllocation' => [
      card,
      ('Statement', name('statement')),
      ('Payment', name('payment')),
      ('Confirmed', yes('verified')),
    ],
    'installment' => [
      card,
      ('Purchase', name('purchase')),
      (
        'Payments',
        text('schedule') == null
            ? null
            : '${financeSchedule(text('schedule')!).length}',
      ),
      ('Principal', money('principal')),
      ('Interest', money('interest')),
      ('Fee', money('fee')),
      ('Confirmed', yes('verified')),
    ],
    'installmentApplication' => [
      card,
      ('Plan', name('plan')),
      ('Payment', name('payment')),
      ('Confirmed', yes('verified')),
    ],
    'budget' => [
      ('Category', categoryName(v['category'])),
      ('Period', budgetPeriodLabel(r)),
      ('What counts', text('basis') == 'gross' ? 'Gross' : 'Net'),
      ('Status', status()),
    ],
    'budgetSeries' => [
      ('Category', categoryName(v['category'])),
      ('Repeats', budgetRepeatLabel(r)),
      ('First day', date('start')),
      ('This version applies from', date('from')),
      ('Ends', date('end')),
      ('What counts', text('basis') == 'gross' ? 'Gross' : 'Net'),
      ('Status', status()),
    ],
    'budgetPeriod' => [
      ('Budget', name('series')),
      ('Period starts', date('periodStart')),
    ],
    'savingsGoal' => [
      ('Target date', date('targetDate')),
      ('Status', status()),
    ],
    'reservation' => [
      ('Goal', name('goal')),
      ('Account', account('account')),
      (
        'Change',
        text('delta') == null ? null : amount(BigInt.parse(text('delta')!)),
      ),
    ],
    'savingsReallocation' => [
      ('From goal', name('fromGoal')),
      ('From account', account('fromAccount')),
      ('To goal', name('goal')),
      ('To account', account('account')),
    ],
    'recurrence' => [
      ('Item type', recurringKindLabel(v['recurringKind'])),
      ('How often', recurringLabel(r)),
      ('Starts', date('start')),
      ('Ends', date('end')),
      ('How many times', text('count')),
      ('Time zone', text('timezone')),
      ('Account', account('account')),
      ('Status', status()),
    ],
    'recurrenceGenerate' => [
      ('Item', name('rule')),
      ('From', date('from')),
      ('Through', date('through')),
    ],
    'occurrenceOverride' => [
      ('Item', name('rule')),
      ('Original date', date('logicalDate')),
      ('New due date', date('due')),
      ('What happened', dateStateLabel(v['state'] ?? '')),
      ('Why', text('reason')),
    ],
    'recurrenceLink' => [
      ('Item', name('rule')),
      ('Original date', date('logicalDate')),
      ('Record', name('actual')),
    ],
    'recurrenceUnlink' => [('Link', name('link')), ('Why', text('reason'))],
    'financialFile' => [
      ('Attached to', name('sourceRevision')),
      ('File type', fileType(v['mime'])),
      ('Size', fileSize(int.tryParse(v['size'] ?? '') ?? 0)),
      ('Where', 'Stays on this device. Only its details sync.'),
    ],
    'fileDetach' => [('File', name('file')), ('Why', text('reason'))],
    _ => const [],
  };
}

/// One details change (0.8, rule R5): what each label was and became.
class DetailChange {
  const DetailChange(this.id, this.date, this.reason, this.changes);
  final String id, date, reason;

  /// Label, what it was, what it became.
  final List<(String, String, String)> changes;

  /// "14 Nov 2026 · Name: Home Credit loan → HC phone loan · why".
  String get line => [
    civilLabel(date),
    for (final (label, was, now) in changes) '$label: $was → $now',
    if (reason.isNotEmpty) reason,
  ].join(' · ');
}

const _detailLabels = {
  'name': 'Name',
  'lender': 'Lender',
  'debtType': 'Type',
  'issuer': 'Issuer',
  'institution': 'Bank or provider',
  'notes': 'Notes',
};

const _debtTypes = {
  'personal_loan': 'Personal loan',
  'installment_loan': 'Installment loan',
  'bnpl': 'Buy now pay later',
  'flexible_manual': 'Flexible credit',
};

/// Every details change on a record, newest first. The first one is told
/// against the labels the record was saved with. [record] is a debt's or
/// card's action id, or an account's or category's id.
List<DetailChange> detailChanges(LocalSnapshot s, String kind, String record) {
  final stored = s.stored;
  final chain =
      stored.revisions
          .where(
            (r) =>
                financeType(r) == 'recordDetails' &&
                r.change != 'reverse' &&
                r.values['recordKind'] == kind &&
                r.values['record'] == record,
          )
          .toList()
        ..sort((a, b) => a.number.compareTo(b.number));
  var was = storedRecordLabels(stored, kind, record) ?? const {};
  String shown(String key, String? value) => (value ?? '').trim().isEmpty
      ? 'None'
      : key == 'debtType'
      ? _debtTypes[value] ?? value!
      : value!.trim();
  final out = <DetailChange>[];
  for (final r in chain) {
    out.add(
      DetailChange(r.id, r.date, (r.values['reason'] ?? '').trim(), [
        for (final key in recordDetailKeys[kind] ?? const <String>[])
          if ((r.values[key] ?? '').trim() != (was[key] ?? '').trim())
            (
              _detailLabels[key]!,
              shown(key, was[key]),
              shown(key, r.values[key]),
            ),
      ]),
    );
    was = r.values;
  }
  return out.reversed.toList();
}
