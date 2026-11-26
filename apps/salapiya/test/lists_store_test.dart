import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/connected/command_connector.dart';
import 'package:salapiya/lists/list_kinds.dart';
import 'package:salapiya/local/finance_domain.dart';
import 'package:salapiya/local/local_profiles.dart';
import 'package:salapiya/local/local_store.dart';

import 'local_test_support.dart';

const actor = '30000000-0000-4000-8000-000000000008';
final fixture = jsonDecode(
  File('../../contracts/salapiya/p8_lists.json').readAsStringSync(),
) as Map<String, dynamic>;
Map<String, String> valid(String kind, String target) =>
    Map<String, String>.from(fixture['valid'][kind][target] as Map);

Map<String, Object?> fromCase(Map row) {
  final base = Map<String, Object?>.from(
    (fixture['valid'][row['kind']] as Map?)?[row['target']] as Map? ?? {},
  );
  for (final MapEntry(:key, :value) in (row['set'] as Map).entries) {
    if (value == null) {
      base.remove(key);
    } else if (value is Map && value.containsKey('repeat')) {
      base[key as String] =
          (value['repeat'] as String) * (value['times'] as int);
    } else if (value is Map && value.containsKey('number')) {
      base[key as String] = value['number'];
    } else {
      base[key as String] = value;
    }
  }
  return base;
}

/// Connects the fixture's profile as far as lists need: a finished connection.
Future<void> connect(LocalStore store) async {
  await store.stageConnection(actor, 'lists@example.test', newLocalId());
  await store.db.execute("UPDATE connected_profile SET phase='connected'");
}

/// Sends every queued change through the real connector, answering as the
/// service would through [answer].
Future<List<ListOp>> upload(
  LocalStore store,
  Map<String, dynamic> Function(ListOp op) answer,
) async {
  final sent = <ListOp>[];
  final connector = FinancialConnector(
    store: store,
    actor: actor,
    credentials: () async => null,
    submit: (_, _) async => throw StateError('No money changes here'),
    submitLists: (id, payload) async {
      final op = ListOp.decode(id, payload);
      sent.add(op);
      return answer(op);
    },
  );
  while (await store.db.getNextCrudTransaction() != null) {
    await connector.uploadData(store.db);
  }
  return sent;
}

Map<String, dynamic> accepted(ListOp op, int version, int change) => {
  'id': op.id,
  'owner_id': actor,
  'outcome': 'accepted',
  'reason': null,
  'version': version,
  'change_no': change,
};
Map<String, dynamic> refused(ListOp op, String reason) => {
  'id': op.id,
  'owner_id': actor,
  'outcome': 'rejected',
  'reason': reason,
};

// Explicit download simulation, like p2_connected_test: rows written into the
// PowerSync views, then the view-write queue they leave behind is cleared.
// These don't certify CDC; the hosted check does.
Future<void> serve(
  LocalStore store, {
  List<Map<String, Object?>> lists = const [],
  List<Map<String, Object?>> items = const [],
  List<String> gone = const [],
}) async {
  for (final l in lists) {
    await store.db.execute(
      'INSERT OR REPLACE INTO p8_list(id,scope,owner_id,profile_id,group_id,kind,version,change_no,fields,archived,deleted,created_by,created_at,updated_by,updated_at) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)',
      [
        l['id'],
        l['scope'] ?? 'personal',
        l['scope'] == 'group' ? null : actor,
        l['scope'] == 'group' ? null : store.owner,
        l['group_id'],
        l['kind'],
        l['version'],
        l['change_no'],
        jsonEncode(l['fields']),
        l['archived'] ?? 0,
        l['deleted'] ?? 0,
        actor,
        '2026-11-07 01:00:00Z',
        l['updated_by'] ?? actor,
        '2026-11-07 01:00:00Z',
      ],
    );
  }
  for (final i in items) {
    await store.db.execute(
      'INSERT OR REPLACE INTO p8_item(id,list_id,scope,owner_id,profile_id,group_id,kind,version,change_no,fields,done,done_by,done_at,archived,deleted,created_by,created_at,updated_by,updated_at) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)',
      [
        i['id'],
        i['list_id'],
        i['scope'] ?? 'personal',
        i['scope'] == 'group' ? null : actor,
        i['scope'] == 'group' ? null : store.owner,
        i['group_id'],
        i['kind'],
        i['version'],
        i['change_no'],
        jsonEncode(i['fields']),
        i['done'] ?? 0,
        i['done_by'],
        null,
        0,
        i['deleted'] ?? 0,
        actor,
        '2026-11-07 01:00:00Z',
        actor,
        '2026-11-07 01:00:00Z',
      ],
    );
  }
  for (final id in gone) {
    await store.db.execute('DELETE FROM p8_item WHERE id=?', [id]);
    await store.db.execute('DELETE FROM p8_list WHERE id=?', [id]);
  }
  while (true) {
    final t = await store.db.getNextCrudTransaction();
    if (t == null) break;
    await t.complete();
  }
}

void main() {
  test(
    'every kind gives the same answer as p8_apply on the shared fixture',
    () {
      expect((fixture['valid'] as Map).keys.toSet(), listKinds.keys.toSet());
      for (final MapEntry(key: kind, value: targets)
          in (fixture['valid'] as Map).entries) {
        for (final target in (targets as Map).keys) {
          expect(
            listFieldsOk(kind as String, target as String, valid(kind, target)),
            isTrue,
            reason: '$kind/$target',
          );
        }
      }
      for (final raw in fixture['cases'] as List) {
        final row = raw as Map;
        expect(
          listFieldsOk(
            row['kind'] as String,
            row['target'] as String,
            fromCase(row),
          ),
          row['ok'],
          reason: '${row['kind']}/${row['target']} ${jsonEncode(row['set'])}',
        );
      }
    },
  );

  test('schema 7 upgrades to 8 without touching money, and an interrupted upgrade rolls back', () async {
    final f = await LocalFixture.open();
    try {
      await f.account('Kept wallet', '100.00');
      final before = await f.store.snapshot();
      for (final table in ['list_conflict', 'list_item', 'list_doc']) {
        await f.store.db.execute('DROP TABLE $table');
      }
      await f.store.db.execute('UPDATE local_schema SET version=7');
      await expectLater(f.store.migrate(interrupt: true), throwsStateError);
      expect(
        (await f.store.db.get('SELECT version FROM local_schema'))['version'],
        7,
      );
      expect(
        await f.store.db.getAll(
          "SELECT name FROM sqlite_master WHERE name='list_doc'",
        ),
        isEmpty,
      );
      await f.store.migrate();
      expect(
        (await f.store.db.get('SELECT version FROM local_schema'))['version'],
        localSchemaVersion,
      );
      expect(localSchemaVersion, 9);
      expect(await f.store.lists(), isEmpty);
      expect((await f.store.snapshot()).version, before.version);
      expect(
        (await f.store.snapshot()).balance(before.accounts.single.id),
        before.balance(before.accounts.single.id),
      );
      await f.store.integrity();
    } finally {
      await f.close();
    }
  });

  test('a profile that doesn\'t sync writes at once, deletes for good and sends nothing', () async {
    final f = await LocalFixture.open();
    final s = f.store;
    try {
      final list = await s.putList(
        kind: 'grocery',
        fields: valid('grocery', 'list'),
      );
      final item = await s.putItem(
        listId: list,
        fields: valid('grocery', 'item'),
      );
      expect((await s.lists()).single.sync, 'local');
      expect((await s.listItems(list)).single.fields['name'], 'Eggs');
      await s.tick(item, true);
      expect((await s.listItem(item))!.done, isTrue);
      expect((await s.listItem(item))!.version, 1);
      await s.putItem(
        listId: list,
        id: item,
        expectedVersion: 1,
        fields: {...valid('grocery', 'item'), 'name': 'Brown eggs'},
      );
      expect((await s.listItem(item))!.version, 2);
      expect((await s.listItem(item))!.done, isTrue);
      await expectLater(
        s.putItem(
          listId: list,
          id: item,
          expectedVersion: 1,
          fields: valid('grocery', 'item'),
        ),
        throwsA(isA<LocalRuleException>()),
      );
      await expectLater(
        s.putItem(
          listId: list,
          fields: {...valid('grocery', 'item'), 'amount': '1.2345'},
        ),
        throwsA(isA<LocalRuleException>()),
      );
      await expectLater(
        s.putList(kind: 'groupList', fields: valid('groupList', 'list')),
        throwsA(isA<LocalRuleException>()),
      );
      await expectLater(
        s.putList(
          kind: 'grocery',
          fields: valid('grocery', 'list'),
          groupId: newLocalId(),
        ),
        throwsA(isA<LocalRuleException>()),
      );
      await s.deleteItem(item, expectedVersion: 2);
      expect(await s.listItem(item), isNull);
      await expectLater(
        s.deleteList(list, expectedVersion: 1),
        throwsA(isA<LocalRuleException>()),
      );
      await s.archiveList(list, archived: true, expectedVersion: 1);
      await expectLater(
        s.putItem(listId: list, fields: valid('grocery', 'item')),
        throwsA(isA<LocalRuleException>()),
      );
      await s.deleteList(list, expectedVersion: 2);
      expect(await s.listDoc(list), isNull);
      expect(await s.db.getNextCrudTransaction(), isNull);
      expect(await s.db.getAll('SELECT * FROM ps_crud'), isEmpty);
    } finally {
      await f.close();
    }
  });

  test('caps: 500 lists, 10,000 items, one usual and food list, one food log a day', () async {
    final f = await LocalFixture.open();
    final s = f.store;
    try {
      await s.db.execute(
        '''WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<499)
        INSERT INTO list_doc SELECT 'cap-'||i,?,'personal',NULL,'grocery',1,0,?,0,0,NULL,'2026-11-07T00:00:00Z',NULL,'2026-11-07T00:00:00Z','local',NULL,NULL FROM n''',
        [s.owner, jsonEncode(valid('grocery', 'list'))],
      );
      final last = await s.putList(
        kind: 'grocery',
        fields: valid('grocery', 'list'),
      );
      await expectLater(
        s.putList(kind: 'grocery', fields: valid('grocery', 'list')),
        throwsA(
          isA<LocalRuleException>().having(
            (e) => e.message,
            'message',
            contains('500 lists'),
          ),
        ),
      );
      await s.db.execute(
        '''WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<10000)
        INSERT INTO list_item SELECT 'cap-item-'||i,?,?,'personal',NULL,'grocery',1,0,?,0,NULL,NULL,0,0,NULL,'2026-11-07T00:00:00Z',NULL,'2026-11-07T00:00:00Z','local',NULL,NULL FROM n''',
        [s.owner, last, jsonEncode(valid('grocery', 'item'))],
      );
      await expectLater(
        s.putItem(listId: last, fields: valid('grocery', 'item')),
        throwsA(
          isA<LocalRuleException>().having(
            (e) => e.message,
            'message',
            contains('10,000 items'),
          ),
        ),
      );
      await s.db.execute('DELETE FROM list_doc');
      for (final kind in ['usual', 'food']) {
        await s.putList(kind: kind, fields: valid(kind, 'list'));
        await expectLater(
          s.putList(kind: kind, fields: valid(kind, 'list')),
          throwsA(isA<LocalRuleException>()),
        );
      }
      await s.putList(kind: 'foodLog', fields: valid('foodLog', 'list'));
      await expectLater(
        s.putList(kind: 'foodLog', fields: valid('foodLog', 'list')),
        throwsA(isA<LocalRuleException>()),
      );
      await s.putList(
        kind: 'foodLog',
        fields: {...valid('foodLog', 'list'), 'date': '2026-11-09'},
      );
    } finally {
      await f.close();
    }
  });

  test('connected: changes wait for the download, a refused one is kept to check, Keep theirs and Use mine resolve it, and ticks apply last-wins', () async {
    final f = await LocalFixture.open();
    final s = f.store;
    try {
      await connect(s);
      final list = await s.putList(
        kind: 'grocery',
        fields: valid('grocery', 'list'),
      );
      final item = await s.putItem(
        listId: list,
        fields: valid('grocery', 'item'),
      );
      expect((await s.listItem(item))!.sync, 'pending');
      var counts = await s.listCounts();
      expect(counts.waiting, 2);
      var sent = await upload(s, (op) => accepted(op, 1, 1));
      expect(sent.map((o) => (o.op, o.target, o.expectedVersion)), [
        ('put', 'list', 0),
        ('put', 'item', 0),
      ]);
      expect(sent.first.profile, s.owner);
      await s.reconcileLists(complete: false);
      expect((await s.listItem(item))!.sync, 'pending');
      final listRow = {
        'id': list,
        'kind': 'grocery',
        'version': 1,
        'change_no': 1,
        'fields': valid('grocery', 'list'),
      };
      Map<String, Object?> itemRow(
        int version,
        int change,
        String name, {
        int done = 0,
      }) => {
        'id': item,
        'list_id': list,
        'kind': 'grocery',
        'version': version,
        'change_no': change,
        'fields': {...valid('grocery', 'item'), 'name': name},
        'done': done,
      };
      await serve(s, lists: [listRow], items: [itemRow(1, 1, 'Eggs')]);
      await s.reconcileLists(complete: true);
      expect((await s.listItem(item))!.sync, 'synced');
      expect((await s.listCounts()).waiting, 0);

      // Someone else edits first; mine is refused and kept.
      await s.putItem(
        listId: list,
        id: item,
        expectedVersion: 1,
        fields: {...valid('grocery', 'item'), 'name': 'Mine'},
      );
      sent = await upload(s, (op) => refused(op, 'changed'));
      expect(sent.single.expectedVersion, 1);
      await serve(s, items: [itemRow(2, 2, 'Theirs')]);
      await s.reconcileLists(complete: true);
      expect((await s.listItem(item))!.fields['name'], 'Theirs');
      var conflicts = await s.listConflicts();
      expect(conflicts.single.reason, 'changed');
      expect(conflicts.single.mine.fields!['name'], 'Mine');
      expect(conflicts.single.canUseMine, isTrue);
      expect((await s.listCounts()).toCheck, 1);

      // A later change on the same record joins it and doesn't go out.
      await s.putItem(
        listId: list,
        id: item,
        expectedVersion: 2,
        fields: {...valid('grocery', 'item'), 'name': 'Mine, again'},
      );
      sent = await upload(s, (op) => fail('folded changes are not sent'));
      expect(sent, isEmpty);
      conflicts = await s.listConflicts();
      expect(conflicts.single.mine.fields!['name'], 'Mine, again');
      await s.reconcileLists(complete: true);
      expect((await s.listItem(item))!.fields['name'], 'Theirs');

      await s.keepTheirs(conflicts.single.id);
      expect(await s.listConflicts(), isEmpty);

      // Refused again, then Use mine sends it from theirs' version.
      await s.putItem(
        listId: list,
        id: item,
        expectedVersion: 2,
        fields: {...valid('grocery', 'item'), 'name': 'Mine for real'},
      );
      await upload(s, (op) => refused(op, 'changed'));
      await serve(s, items: [itemRow(3, 3, 'Theirs again')]);
      await s.reconcileLists(complete: true);
      await s.useMine((await s.listConflicts()).single.id);
      expect(await s.listConflicts(), isEmpty);
      sent = await upload(s, (op) => accepted(op, 4, 4));
      expect(sent.single.expectedVersion, 3);
      expect(sent.single.fields!['name'], 'Mine for real');
      await serve(s, items: [itemRow(4, 4, 'Mine for real')]);
      await s.reconcileLists(complete: true);
      expect((await s.listItem(item))!.sync, 'synced');

      // Ticks: mine arrives, then someone else's later one wins. No conflict.
      await s.tick(item, true);
      sent = await upload(s, (op) => accepted(op, 4, 5));
      expect(sent.single.op, 'tick');
      await serve(s, items: [itemRow(4, 6, 'Mine for real', done: 0)]);
      await s.reconcileLists(complete: true);
      expect((await s.listItem(item))!.done, isFalse);
      expect((await s.listItem(item))!.version, 4);
      expect(await s.listConflicts(), isEmpty);

      // A group I leave: its rows stop arriving and go from this device.
      final group = newLocalId();
      final groupList = await s.putList(
        kind: 'groupList',
        fields: valid('groupList', 'list'),
        groupId: group,
      );
      sent = await upload(s, (op) => accepted(op, 1, 1));
      expect(sent.single.scope, 'group');
      expect(sent.single.profile, '');
      expect(sent.single.group, group);
      await serve(
        s,
        lists: [
          {
            'id': groupList,
            'scope': 'group',
            'group_id': group,
            'kind': 'groupList',
            'version': 1,
            'change_no': 1,
            'fields': valid('groupList', 'list'),
          },
        ],
      );
      await s.reconcileLists(complete: true);
      expect((await s.lists(groupId: group)).single.sync, 'synced');
      await serve(s, gone: [groupList]);
      await s.reconcileLists(complete: false);
      expect(await s.lists(groupId: group), hasLength(1));
      await s.reconcileLists(complete: true);
      expect(await s.lists(groupId: group), isEmpty);
      expect((await s.lists()).single.id, list);
    } finally {
      await f.close();
    }
  });

  test(
    'connecting sends the lists made before: lists, items, then archiving',
    () async {
      final f = await LocalFixture.open();
      final s = f.store;
      try {
        final list = await s.putList(
          kind: 'grocery',
          fields: valid('grocery', 'list'),
        );
        final item = await s.putItem(
          listId: list,
          fields: valid('grocery', 'item'),
        );
        await s.tick(item, true);
        await s.archiveList(list, archived: true, expectedVersion: 1);
        await connect(s);
        await s.publishLocalLists();
        await s.publishLocalLists();
        final sent = await upload(s, (op) => accepted(op, 1, 1));
        expect(sent.map((o) => (o.op, o.target, o.expectedVersion)), [
          ('put', 'list', 0),
          ('put', 'item', 0),
          ('tick', 'item', 1),
          ('archive', 'list', 1),
        ]);
        expect((await s.listDoc(list))!.version, 2);
        expect((await s.listDoc(list))!.sync, 'pending');
      } finally {
        await f.close();
      }
    },
  );

  test('a backup round trip keeps lists, and a backup from before lists still restores', () async {
    final f = await LocalFixture.open();
    final dir = await Directory.systemTemp.createTemp(
      'salapiya-lists-restore-',
    );
    final old = await Directory.systemTemp.createTemp('salapiya-lists-old-');
    final profiles = LocalProfiles(dir, MemoryProfileVault());
    final earlier = LocalProfiles(old, MemoryProfileVault());
    try {
      await f.account('Restored wallet');
      final list = await f.store.putList(
        kind: 'dish',
        fields: valid('dish', 'list'),
      );
      await f.store.putItem(listId: list, fields: valid('dish', 'item'));
      final bundle = await LocalBackup.capture(f.store);
      expect((bundle['lists'] as Map)['docs'], hasLength(1));
      expect((bundle['lists'] as Map)['items'], hasLength(1));
      expect(bundle['localSchema'], 9);
      final sealed = await LocalBackup.seal(bundle, 'A' * 43 + '=');
      final opened = await LocalBackup.unseal(sealed, 'A' * 43 + '=');
      final restored = await profiles.restore(opened);
      final docs = await restored.lists(kind: 'dish');
      expect(docs.single.id, list);
      expect(docs.single.sync, 'local');
      expect(
        (await restored.listItems(list)).single.fields['name'],
        'Chicken thigh',
      );

      final before = Map<String, dynamic>.from(bundle)
        ..remove('lists')
        ..['localSchema'] = 7;
      LocalBackup.validate(before);
      final back = await earlier.restore(before);
      expect(await back.lists(), isEmpty);
      expect((await back.snapshot()).accounts.single.name, 'Restored wallet');

      final damaged = jsonDecode(jsonEncode(bundle)) as Map<String, dynamic>;
      ((damaged['lists'] as Map)['items'] as List).first['fields']['amount'] =
          '1.2345';
      expect(
        () => LocalBackup.validate(damaged),
        throwsA(isA<LocalRuleException>()),
      );
    } finally {
      await profiles.close();
      await earlier.close();
      await dir.delete(recursive: true);
      await old.delete(recursive: true);
      await f.close();
    }
  }, timeout: const Timeout(Duration(minutes: 2)));
}
