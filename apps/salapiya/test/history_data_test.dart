import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/app/history_data.dart';
import 'package:salapiya/app/history_page.dart' show historyParts;
import 'package:salapiya/life/life_domain.dart';
import 'package:salapiya/local/finance_domain.dart';
import 'package:salapiya/prototype/scenarios.dart';
import 'package:salapiya/shared/shared_domain.dart';

// History's display-only merge (§2 History, rule R11): order, days, part
// labels, filters, hidden amounts and a group I left.

const _owner = '00000000-0000-4000-8000-00000000a000';
String _id(int n) =>
    '00000000-0000-4000-8000-${n.toRadixString(16).padLeft(12, '0')}';

LocalRevision rev(
  String id,
  String type,
  String date,
  String title,
  int minor, {
  String change = 'create',
  String? previous,
  Map<String, String> values = const {},
}) => LocalRevision(
  id: id,
  actionId: previous ?? id,
  kind: type,
  change: change,
  date: date,
  title: title,
  amount: BigInt.from(minor),
  values: {'financeType': type, ...values},
  postings: const [],
  number: 1,
  previous: previous,
);

LocalSnapshot snap(List<LocalRevision> revisions) => LocalSnapshot(
  owner: _owner,
  version: revisions.length,
  accounts: const [],
  categories: const [],
  revisions: revisions,
);

String peso(BigInt v) => '₱${(v ~/ BigInt.from(100))}.00';

LifeCommand life(
  int record,
  LifeType type,
  int version,
  Map<String, String> fields,
) => LifeCommand(
  owner: _owner,
  recordId: _id(record),
  type: type,
  expectedVersion: version,
  fields: fields,
  reason: 'Test',
);

/// A group where person p1 is me (user u-me) and p2 is Tala.
SharedGroup household({
  required bool left,
  required List<Map<String, Object?>> activity,
}) => SharedGroup({
  'id': 'g1',
  'name': 'Household',
  'version': 1,
  'complete': true,
  'people': {
    'p1': {
      'user': 'u-me',
      'name': 'Me',
      'active': !left,
      'intervals': [
        {
          'joined': '2026-11-01T00:00:00Z',
          if (left) 'left': '2026-11-10T00:00:00Z',
        },
      ],
    },
    'p2': {
      'user': 'u-tala',
      'name': 'Tala',
      'active': true,
      'intervals': [
        {'joined': '2026-11-01T00:00:00Z'},
      ],
    },
  },
  'bills': <String, Object?>{},
  'settlements': <String, Object?>{},
  'activity': activity,
});

void main() {
  group('Money and Debts', () {
    final s = snap([
      rev(
        'r1',
        'expense',
        '2026-11-16',
        'Groceries',
        125000,
        values: {'category': 'c-food'},
      ),
      rev('r2', 'debtPayment', '2026-11-16', 'Phone plan', 200000),
      rev('r3', 'cardPurchase', '2026-11-15', 'Shoes', 300000),
      rev('r4', 'income', '2026-11-17', 'Salary', 5000000),
      rev(
        'r5',
        'expense',
        '2026-11-16',
        'Groceries',
        130000,
        change: 'replace',
        previous: 'r1',
        values: {'category': 'c-food'},
      ),
      rev('r6', 'budget', '2026-11-01', 'Food', 800000),
      rev('r7', 'cashImportChunk', '2026-11-02', 'Chunk', 0),
    ]);
    List<HistoryEntry> rows({bool hidden = false}) => moneyHistory(
      s,
      amount: hidden ? (_) => 'Amount hidden' : peso,
      hidden: hidden,
      categoryName: (id) => id == 'c-food' ? 'Food and drink' : 'Other',
    );

    test('every version is a row; working steps of an import aren’t', () {
      final all = rows();
      expect(all.map((e) => e.id), [
        'money-r1',
        'money-r2',
        'money-r3',
        'money-r4',
        'money-r5',
        'money-r6',
      ]);
    });

    test('newest day first, then newest logged first within a day', () {
      final index = HistoryIndex(rows());
      expect(index.entries.map((e) => e.day).toList(), [
        '2026-11-17',
        '2026-11-16',
        '2026-11-16',
        '2026-11-16',
        '2026-11-15',
        '2026-11-01',
      ]);
      expect(index.entries.take(4).map((e) => e.id), [
        'money-r4',
        'money-r5',
        'money-r2',
        'money-r1',
      ]);
    });

    test('what I did, its title, part and amount', () {
      final byId = {for (final e in rows()) e.id: e};
      expect(byId['money-r1']!.words.what, 'Logged an expense');
      expect(byId['money-r1']!.words.amount, '−₱1250.00');
      expect(byId['money-r4']!.words.what, 'Logged income');
      expect(byId['money-r4']!.words.amount, '+₱50000.00');
      expect(byId['money-r5']!.words.what, 'Corrected an expense');
      // A correction's amount has no sign: it isn't money moving again.
      expect(byId['money-r5']!.words.amount, '₱1300.00');
      expect(byId['money-r2']!.words.what, 'Logged a debt payment');
      expect(byId['money-r6']!.words.what, 'Added a budget');
      expect(byId['money-r2']!.part, HistoryPart.debts);
      expect(byId['money-r1']!.part, HistoryPart.money);
      expect(byId['money-r3']!.scope, HistoryScope.cards);
      expect(byId['money-r6']!.scope, HistoryScope.planning);
      expect(byId['money-r1']!.target, isA<MoneyTarget>());
    });

    test('chips, scope and search', () {
      final index = HistoryIndex(rows());
      expect(index.where(part: HistoryPart.debts).map((e) => e.id), [
        'money-r2',
      ]);
      expect(
        index
            .where(part: HistoryPart.money, scope: HistoryScope.cards)
            .map((e) => e.id),
        ['money-r3'],
      );
      // Title, category, kind and part, in any order and case.
      expect(index.where(query: 'groceries').length, 2);
      expect(index.where(query: 'DRINK food').length, 2);
      expect(index.where(query: 'debts phone').map((e) => e.id), ['money-r2']);
      expect(index.where(query: 'nothing like this'), isEmpty);
    });

    test('hidden amounts: no figure, no sign, and amounts aren’t searched', () {
      final index = HistoryIndex(rows(hidden: true));
      final r1 = index.entries.firstWhere((e) => e.id == 'money-r1');
      expect(r1.words.amount, 'Amount hidden');
      expect(index.where(query: '1250'), isEmpty);
      expect(HistoryIndex(rows()).where(query: '1250'), isEmpty);
    });
  });

  group('Life', () {
    final task = lifeDefaults(LifeType.task);
    final book = lifeDefaults(LifeType.book);
    final app = lifeDefaults(LifeType.application);
    final log = [
      (
        '2026-11-15T01:00:00Z',
        life(1, LifeType.task, 0, {...task, 'title': 'Call the insurer'}),
      ),
      (
        '2026-11-17T02:00:00Z',
        life(1, LifeType.task, 1, {
          ...task,
          'title': 'Call the insurer',
          'status': 'Completed',
          'completed': '2026-11-17',
        }),
      ),
      (
        '2026-11-16T03:00:00Z',
        life(2, LifeType.book, 0, {...book, 'title': 'Dune', 'total': '400'}),
      ),
      (
        '2026-11-16T04:00:00Z',
        life(2, LifeType.book, 1, {
          ...book,
          'title': 'Dune',
          'total': '400',
          'progress': '120',
        }),
      ),
      (
        '2026-11-16T05:00:00Z',
        life(3, LifeType.application, 0, {
          ...app,
          'title': 'Engineer',
          'company': 'Acme',
          'stageDate': '2026-11-16',
          'salaryMin': '90000',
          'notes': 'private words',
        }),
      ),
    ];
    final rows = lifeHistory(log, exists: (id) => id != _id(3));

    test('each save is a row on the day it was saved, in Manila', () {
      expect(rows.map((e) => e.part).toSet(), {HistoryPart.life});
      // 01:00Z on the 15th is 09:00 in Manila, the same day.
      expect(rows.first.day, '2026-11-15');
      final index = HistoryIndex(rows);
      expect(index.entries.first.words.what, 'Finished a task');
      // Same day: the later save first.
      expect(index.entries.skip(1).map((e) => e.words.what), [
        'Added an application',
        'Logged progress on a book',
        'Added a book',
        'Added a task',
      ]);
    });

    test('an application shows its company and nothing private', () {
      final a = rows.firstWhere((e) => e.words.what == 'Added an application');
      expect(a.words.title, 'Engineer · Acme');
      expect(a.search, isNot(contains('private')));
      expect(a.search, isNot(contains('90000')));
      expect(a.words.amount, isNull);
      // Its record is gone, so the row opens nothing.
      expect(a.target, isNull);
      expect(rows.first.target, isA<LifeTarget>());
    });

    test('a step after the first version keeps what it changed', () {
      expect(
        lifeWhat(
          life(1, LifeType.task, 1, {
            ...task,
            'title': 'x',
            'archived': 'true',
          }),
          {...task, 'title': 'x'},
        ),
        'Archived a task',
      );
      expect(
        lifeWhat(
          life(4, LifeType.application, 1, {
            ...app,
            'title': 'x',
            'company': 'Acme',
            'status': 'Interview',
            'date': '2026-11-10',
            'stageDate': '2026-11-16',
          }),
          {...app, 'title': 'x'},
        ),
        'Moved an application to Interview',
      );
    });
  });

  group('Groups', () {
    final activity = [
      {
        'id': 'a1',
        'op': 'create',
        'at': '2026-11-02T00:00:00Z',
        'actor': 'u-me',
      },
      {
        'id': 'a2',
        'op': 'leave',
        'at': '2026-11-10T00:00:00Z',
        'actor': 'u-me',
      },
      {
        'id': 'a3',
        'op': 'rename',
        'at': '2026-11-12T00:00:00Z',
        'actor': 'u-tala',
        'from': 'Household',
        'to': 'Flat',
      },
    ];
    List<HistoryEntry> rows(SharedGroup g) => groupHistory(
      [g],
      me: (g) => g.participant('u-me'),
      today: '2026-11-17',
      amount: peso,
    );

    test('a group’s rows, in its own words, under its name', () {
      final all = rows(household(left: false, activity: activity));
      expect(all.map((e) => e.part).toSet(), {HistoryPart.groups});
      final index = HistoryIndex(all);
      expect(index.entries.first.words.what, 'Tala renamed the group to Flat');
      expect(index.entries.first.words.title, 'Household');
      expect(index.entries.last.words.what, 'You started the group');
    });

    test('a group I left shows nothing after I left', () {
      final all = rows(household(left: true, activity: activity));
      expect(all.map((e) => e.id), ['group-g1-a1', 'group-g1-a2']);
      expect(
        leftAt(household(left: true, activity: activity), 'p1'),
        '2026-11-10T00:00:00Z',
      );
      expect(leftAt(household(left: false, activity: activity), 'p1'), isNull);
    });
  });

  group('Everything together', () {
    test('rows with a time come before date-only rows on the same day', () {
      final money = moneyHistory(
        snap([rev('r1', 'expense', '2026-11-17', 'Lunch', 25000)]),
        amount: peso,
        hidden: false,
      );
      final task = lifeHistory([
        (
          '2026-11-17T03:00:00Z',
          life(1, LifeType.task, 0, {
            ...lifeDefaults(LifeType.task),
            'title': 'Call the insurer',
          }),
        ),
      ], exists: (_) => true);
      final index = HistoryIndex([...money, ...task]);
      expect(index.entries.map((e) => e.part), [
        HistoryPart.life,
        HistoryPart.money,
      ]);
      expect(
        index.where(part: HistoryPart.life).single.words.title,
        'Call the insurer',
      );
    });

    test('What to show: a chip only for a part that’s on', () {
      final session = PrototypeSession()..show = {};
      addTearDown(session.dispose);
      expect(historyParts(session), [HistoryPart.money, HistoryPart.life]);
      session.show = {'debts', 'groups'};
      expect(historyParts(session), HistoryPart.values);
      session.show = null;
      expect(historyParts(session), HistoryPart.values);
    });
  });
}
