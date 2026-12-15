import '../finance/card_data.dart' show cardRecordTypes;
import '../life/groceries_data.dart' show GroceryList;
import '../finance/money_data.dart' show moneyLabel, payLaterIds, recordTitle;
import '../life/life_domain.dart';
import '../local/finance_domain.dart';
import '../shared/shared_data.dart' show civilDayOf;
import '../shared/shared_domain.dart' show SharedGroup;
import '../shared/shared_people_data.dart' show HistoryRow, historyRows;

/// History: one list of what I did, read from the records that are already
/// there (rule R11). Display-only, like `overview_data.dart`: no rule, table,
/// command or sync of its own.
///
/// Each source gives cheap entries (part, day, when, order). Their words and
/// amounts are made only when a row is shown or searched, so a long history
/// costs a sort, not a screen of strings.

/// The parts of the app a row can belong to, in the chips' order.
enum HistoryPart {
  money('Money'),
  debts('Debts'),
  groups('Groups'),
  life('Life');

  const HistoryPart(this.label);
  final String label;

  /// The part a chip's label names; null for All.
  static HistoryPart? named(String? label) =>
      values.where((p) => p.label == label).firstOrNull;
}

/// A narrower look inside Money, for the doors that used to have their own
/// lists (Card history, Planning history, Imported history).
enum HistoryScope {
  cards('Credit'),
  planning('Planning'),
  imports('Imports');

  const HistoryScope(this.label);
  final String label;
}

/// What a row opens: the page it already opens elsewhere.
sealed class HistoryTarget {
  const HistoryTarget();
}

/// A money or debt record's page (`MoneyActions.openRecord`).
final class MoneyTarget extends HistoryTarget {
  const MoneyTarget(this.id);
  final String id;
}

/// A Life record's page, by its type.
final class LifeTarget extends HistoryTarget {
  const LifeTarget(this.id, this.type);
  final String id;
  final LifeType type;
}

/// A grocery list's page (Life › Groceries).
final class GroceryTarget extends HistoryTarget {
  const GroceryTarget(this.list);
  final String list;
}

/// A group's bill or payment page, or else the group's own History tab.
final class GroupTarget extends HistoryTarget {
  const GroupTarget(this.group, {this.bill, this.payment});
  final String group;
  final String? bill, payment;
}

/// A row's words, made when it's shown or searched.
class HistoryWords {
  HistoryWords(this.what, this.title, {this.amount, this.where = ''});

  /// What I did, in the past tense: "Logged an expense".
  final String what;

  /// What it was about: the record's name, a task's title, a group's name.
  final String title;

  /// Already formatted, so Hide amounts reads "Amount hidden". Null when the
  /// row has no amount.
  final String? amount;

  /// More words search looks through (a category); never shown, never an
  /// amount.
  final String where;
}

/// One thing I did.
class HistoryEntry {
  HistoryEntry({
    required this.id,
    required this.part,
    required this.day,
    required this.order,
    required this.make,
    this.at,
    this.scope,
    this.target,
  });
  final String id;
  final HistoryPart part;

  /// The civil day it's filed under.
  final String day;

  /// When it was saved, where the source knows (Life, groups). Money
  /// records have only their date.
  final DateTime? at;

  /// Its place in its own source's log, for rows without [at].
  final int order;
  final HistoryScope? scope;
  final HistoryTarget? target;

  /// Makes [words] the first time they're needed.
  final HistoryWords Function() make;
  late final HistoryWords words = make();

  /// Lower-case words for search: what, title, where and the part. Amounts
  /// are never searched, so Hide amounts can't be worked around.
  late final String search = [
    words.what,
    words.title,
    words.where,
    part.label,
  ].join(' ').toLowerCase();

  bool matches(List<String> terms) => terms.every(search.contains);
}

/// Newest day first. Inside a day, rows with a time come newest first, then
/// rows that only have a date, newest logged first.
int compareHistory(HistoryEntry a, HistoryEntry b) {
  final byDay = b.day.compareTo(a.day);
  if (byDay != 0) return byDay;
  final at = a.at, bt = b.at;
  if (at != null && bt != null) return bt.compareTo(at);
  if (at != null) return -1;
  if (bt != null) return 1;
  return b.order.compareTo(a.order);
}

/// Every entry, in order, with the filters History offers.
class HistoryIndex {
  HistoryIndex(List<HistoryEntry> entries)
    : entries = List<HistoryEntry>.unmodifiable(
        <HistoryEntry>[...entries]..sort(compareHistory),
      );
  final List<HistoryEntry> entries;

  /// The entries for a chip, a scope and typed words. Words in any order
  /// and case; every one has to be there.
  List<HistoryEntry> where({
    HistoryPart? part,
    HistoryScope? scope,
    String query = '',
  }) {
    final terms = query
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();
    return [
      for (final e in entries)
        if ((part == null || e.part == part) &&
            (scope == null || e.scope == scope) &&
            (terms.isEmpty || e.matches(terms)))
          e,
    ];
  }
}

// Money and Debts

const _logged = {
  'expense': 'Logged an expense',
  'income': 'Logged income',
  'transfer': 'Logged a transfer',
  'refund': 'Logged a refund',
  'adjustment': 'Adjusted a balance',
  'opening': 'Added an opening balance',
  'reconcile': 'Checked a balance',
  'cardPurchase': 'Logged a card purchase',
  'cardPayment': 'Logged a card payment',
  'cardRefund': 'Logged a card refund',
  'cardFee': 'Logged a card fee',
  'cardInterest': 'Logged card interest',
  'debtPayment': 'Logged a debt payment',
  'debtPayoff': 'Logged an early payoff',
  'debtClassification': 'Broke down a payment',
  'debtAdjustment': 'Logged a lender charge or waiver',
  'borrowing': 'Logged a new loan',
  'debtImport': 'Added a debt',
  'debtSchedule': 'Set a payment schedule',
  'creditCard': 'Added a card',
  'cardAuthorization': 'Logged a pending charge',
  'statement': 'Added a card statement',
  'statementLink': 'Matched activity to a statement',
  'cardAllocation': 'Matched a payment to a statement',
  'installment': 'Added an installment plan',
  'installmentApplication': 'Matched a payment to an installment',
  'budget': 'Added a budget',
  'budgetSeries': 'Added a repeating budget',
  'budgetPeriod': 'Changed one period’s limit',
  'recordDetails': 'Changed details',
  'savingsGoal': 'Added a savings goal',
  'reservation': 'Set money aside',
  'savingsReallocation': 'Moved money between goals',
  'recurrence': 'Added a recurring item',
  'recurrenceGenerate': 'Added dates to Upcoming',
  'occurrenceOverride': 'Changed a recurring date',
  'recurrenceLink': 'Linked a record to a recurring date',
  'recurrenceUnlink': 'Removed a link to a recurring date',
  'financialFile': 'Attached a file',
  'fileDetach': 'Archived an attachment link',
  'cashImport': 'Chose a file to import',
  'cashImportProcess': 'Imported a file',
  'cashImportCancel': 'Cancelled an import',
};

/// Money going out and coming in, for the sign in front of an amount.
const _out = {
  'expense',
  'cardPurchase',
  'cardFee',
  'cardInterest',
  'cardPayment',
  'debtPayment',
  'debtPayoff',
};
const _in = {'income', 'refund', 'cardRefund', 'borrowing'};

/// No amount on these rows: they compare, or change words only.
const _noAmount = {'reconcile', 'recordDetails', 'fileDetach'};

/// "an expense", "a debt payment", "income".
String _noun(String label) {
  final word = label.toLowerCase();
  if (word == 'income') return word;
  return '${'aeiou'.contains(word[0]) ? 'an' : 'a'} $word';
}

/// What I did with a money record, or null for an import's working steps
/// (choosing columns, a preview, a decision), which aren't something to list.
String? moneyWhat(LocalRevision r, {bool payLater = false}) {
  final type = financeType(r);
  final label = moneyLabel(r, payLater: payLater);
  if (r.change == 'reverse') return 'Reversed ${_noun(label)}';
  if (r.change == 'replace') {
    return type == 'debtSchedule' &&
            r.values['reason'] == amountsConfirmedReason
        ? 'Confirmed payment amounts'
        : type == 'debtSchedule'
        ? 'Edited a payment schedule'
        : 'Corrected ${_noun(label)}';
  }
  if (r.values.containsKey('sharedGroup')) {
    return 'Logged ${_noun(label)}';
  }
  // A pay-later account's records aren't a card's (9.7).
  if (label.startsWith('Pay-later ') && r.change == 'create') {
    return type == 'creditCard'
        ? 'Added a pay-later account'
        : 'Logged ${_noun(label)}';
  }
  // A debt paid back in one payment (0.8, R6).
  if (type == 'debtSchedule' && r.values['frequency'] == 'once') {
    return 'Set one payment';
  }
  return _logged[type];
}

HistoryPart _moneyPart(LocalRevision r) {
  final type = financeType(r);
  if (nativeDebtCommands.contains(type)) return HistoryPart.debts;
  if (type == 'recordDetails' && r.values['recordKind'] == 'debt') {
    return HistoryPart.debts;
  }
  return HistoryPart.money;
}

HistoryScope? _moneyScope(LocalRevision r) {
  final type = financeType(r);
  if (cardRecordTypes.contains(type) ||
      (type == 'recordDetails' && r.values['recordKind'] == 'card')) {
    return HistoryScope.cards;
  }
  if (nativePlanningCommands.contains(type) ||
      nativeRecurrenceCommands.contains(type)) {
    return HistoryScope.planning;
  }
  if (type.startsWith('cashImport') || r.values.containsKey('importBatch')) {
    return HistoryScope.imports;
  }
  return null;
}

/// Every money and debt record's versions, corrections and reversals each a
/// row of their own, under the record's own date. [amount] already hides.
List<HistoryEntry> moneyHistory(
  LocalSnapshot s, {
  required String Function(BigInt) amount,
  required bool hidden,
  String Function(String? id)? categoryName,
}) {
  final later = payLaterIds(s);
  return [
    for (final (i, r) in s.revisions.indexed)
      if (moneyWhat(r, payLater: later.contains(r.values['card']))
          case final what?)
        HistoryEntry(
          id: 'money-${r.id}',
          part: _moneyPart(r),
          scope: _moneyScope(r),
          day: r.date,
          order: i,
          target: MoneyTarget(r.id),
          make: () {
            final type = financeType(r);
            final shown = r.amount == BigInt.zero || _noAmount.contains(type)
                ? null
                : amount(r.amount);
            final sign = hidden || shown == null || r.change != 'create'
                ? ''
                : _out.contains(type)
                ? '−'
                : _in.contains(type)
                ? '+'
                : '';
            final category = r.values['category'];
            return HistoryWords(
              what,
              recordTitle(r),
              amount: shown == null ? null : '$sign$shown',
              where: [
                moneyLabel(r, payLater: later.contains(r.values['card'])),
                if (category != null && categoryName != null)
                  categoryName(category),
              ].join(' '),
            );
          },
        ),
  ];
}

// Life

String _lifeNoun(LifeType type) => switch (type) {
  LifeType.task => 'a task',
  LifeType.personal => 'an event',
  LifeType.learning => 'a learning goal',
  LifeType.book => 'a book',
  LifeType.application => 'an application',
  LifeType.careerEvent => 'a step',
  LifeType.document => 'a document',
};

/// What a Life command did, from the version before it.
String lifeWhat(LifeCommand c, Map<String, String>? before) {
  final noun = _lifeNoun(c.type);
  if (before == null || c.expectedVersion == 0) return 'Added $noun';
  final f = c.fields;
  if (f['archived'] != before['archived']) {
    return f['archived'] == 'true' ? 'Archived $noun' : 'Restored $noun';
  }
  final status = f['status'], was = before['status'];
  if (status != was) {
    switch (c.type) {
      case LifeType.application:
        return 'Moved an application to $status';
      case LifeType.personal || LifeType.careerEvent:
        return switch (status) {
          'Completed' => 'Marked $noun as done',
          'Cancelled' => 'Cancelled $noun',
          _ => 'Restored $noun',
        };
      default:
        if (status == 'Completed') return 'Finished $noun';
        if (was == 'Completed') return 'Reopened $noun';
    }
  }
  if ((c.type == LifeType.learning || c.type == LifeType.book) &&
      f['progress'] != before['progress']) {
    return 'Logged progress on $noun';
  }
  return 'Changed $noun';
}

/// Every Life command, oldest first in [log], as a row on the day it was
/// saved. Documents are left out. A row opens its record while it's there.
/// Only the title shows (and an application's company), never notes or a
/// salary.
List<HistoryEntry> lifeHistory(
  List<(String, LifeCommand)> log, {
  required bool Function(String id) exists,
}) {
  final before = <String, Map<String, String>>{};
  final out = <HistoryEntry>[];
  for (final (i, (at, c)) in log.indexed) {
    final was = before[c.recordId];
    before[c.recordId] = c.fields;
    if (c.type == LifeType.document) continue;
    final day = civilDayOf(at);
    if (day == null) continue;
    out.add(
      HistoryEntry(
        id: 'life-${c.id}',
        part: HistoryPart.life,
        day: day,
        at: DateTime.tryParse(at),
        order: i,
        target: exists(c.recordId) ? LifeTarget(c.recordId, c.type) : null,
        make: () {
          final company = c.type == LifeType.application
              ? (c.fields['company'] ?? '').trim()
              : '';
          final title = c.fields['title'] ?? '';
          return HistoryWords(
            lifeWhat(c, was),
            company.isEmpty ? title : '$title · $company',
          );
        },
      ),
    );
  }
  return out;
}

// Groceries

/// A finished trip as one row under Life: "Finished shopping", the list and
/// its store, and the expense it was logged as. Filed on the day of its last
/// tick, since lists keep no per-change history; for the same reason ticks
/// and edits aren't rows. Search looks through the store and every item.
List<HistoryEntry> groceryHistory(
  List<GroceryList> lists, {
  required String? Function(GroceryList l) logged,
}) => [
  for (final (i, l) in lists.indexed)
    if (l.done && l.tripDay.isNotEmpty)
      HistoryEntry(
        id: 'grocery-${l.id}',
        part: HistoryPart.life,
        day: l.tripDay,
        order: i,
        target: GroceryTarget(l.id),
        make: () => HistoryWords(
          'Finished shopping',
          l.store.isEmpty ? l.name : '${l.name} · ${l.store}',
          amount: logged(l),
          where: l.searchWords,
        ),
      ),
];

// Groups

/// When [me] last left [g], or null while they're in it.
String? leftAt(SharedGroup g, String? me) {
  if (me == null || g.active(me)) return null;
  final intervals = (g.people[me]?['intervals'] as List?) ?? const [];
  String? last;
  for (final i in intervals) {
    final left = (i as Map)['left'] as String?;
    if (left != null && (last == null || left.compareTo(last) > 0)) {
      last = left;
    }
  }
  return last;
}

/// Everything that happened in my groups, in the group History tab's words,
/// under the group's name. A group I left shows nothing after I left.
List<HistoryEntry> groupHistory(
  List<SharedGroup> groups, {
  required String? Function(SharedGroup g) me,
  required String today,
  required String Function(BigInt) amount,
}) {
  final out = <HistoryEntry>[];
  for (final g in groups) {
    final m = me(g);
    final gone = leftAt(g, m);
    final goneAt = gone == null ? null : DateTime.tryParse(gone);
    Map<String, HistoryRow>? rows;
    HistoryRow? row(String id) =>
        (rows ??= {for (final r in historyRows(g, m, today)) r.id: r})[id];
    final activity = (g.data['activity'] as List?) ?? const [];
    for (final (i, raw) in activity.indexed) {
      final e = raw as Map;
      final id = e['id'] as String?, stamp = e['at'] as String?;
      final at = stamp == null ? null : DateTime.tryParse(stamp);
      final day = civilDayOf(stamp);
      if (id == null || day == null) continue;
      if (goneAt != null && at != null && at.isAfter(goneAt)) continue;
      out.add(
        HistoryEntry(
          id: 'group-${g.id}-$id',
          part: HistoryPart.groups,
          day: day,
          at: at,
          order: i,
          target: GroupTarget(g.id),
          make: () {
            final r = row(id);
            return HistoryWords(
              r?.title ?? 'The group changed',
              g.name,
              amount: r?.amount == null ? null : amount(r!.amount!),
              where: r?.reason ?? '',
            );
          },
        ),
      );
    }
  }
  return out;
}

/// A group row's target, with its bill or payment once its words are made.
HistoryTarget? groupRowTarget(
  HistoryEntry e,
  List<SharedGroup> groups, {
  required String? Function(SharedGroup g) me,
  required String today,
}) {
  final t = e.target;
  if (t is! GroupTarget) return t;
  final g = groups.where((x) => x.id == t.group).firstOrNull;
  if (g == null) return null;
  final id = e.id.substring('group-${g.id}-'.length);
  final r = historyRows(g, me(g), today).where((r) => r.id == id).firstOrNull;
  return GroupTarget(g.id, bill: r?.bill, payment: r?.payment);
}
