part of '../local/local_store.dart';

// Lists (0.8, rule R1). Ordinary tables for every profile. A profile that
// doesn't sync writes `local` rows and nothing leaves the device. A connected
// profile writes `pending` rows, queues the change in `p8_transport`, and the
// service's copy comes back through the `p8_list` and `p8_item` views.
Future<void> _migrateLists(SqliteWriteContext tx) async {
  for (final sql in [
    '''CREATE TABLE IF NOT EXISTS list_doc(id TEXT PRIMARY KEY, owner_id TEXT NOT NULL REFERENCES local_profile(id),
      scope TEXT NOT NULL CHECK(scope IN ('personal','group')), group_id TEXT, kind TEXT NOT NULL,
      version INTEGER NOT NULL CHECK(version>0), change_no INTEGER NOT NULL CHECK(change_no>=0), fields TEXT NOT NULL,
      archived INTEGER NOT NULL CHECK(archived IN (0,1)), deleted INTEGER NOT NULL CHECK(deleted IN (0,1)),
      created_by TEXT, created_at TEXT NOT NULL, updated_by TEXT, updated_at TEXT NOT NULL,
      sync TEXT NOT NULL CHECK(sync IN ('local','pending','synced')), pending_op TEXT, pending_change INTEGER,
      CHECK((scope='personal' AND group_id IS NULL) OR (scope='group' AND group_id IS NOT NULL))) STRICT''',
    '''CREATE TABLE IF NOT EXISTS list_item(id TEXT PRIMARY KEY, owner_id TEXT NOT NULL REFERENCES local_profile(id),
      list_id TEXT NOT NULL REFERENCES list_doc(id) ON DELETE CASCADE,
      scope TEXT NOT NULL CHECK(scope IN ('personal','group')), group_id TEXT, kind TEXT NOT NULL,
      version INTEGER NOT NULL CHECK(version>0), change_no INTEGER NOT NULL CHECK(change_no>=0), fields TEXT NOT NULL,
      done INTEGER NOT NULL CHECK(done IN (0,1)), done_by TEXT, done_at TEXT,
      archived INTEGER NOT NULL CHECK(archived IN (0,1)), deleted INTEGER NOT NULL CHECK(deleted IN (0,1)),
      created_by TEXT, created_at TEXT NOT NULL, updated_by TEXT, updated_at TEXT NOT NULL,
      sync TEXT NOT NULL CHECK(sync IN ('local','pending','synced')), pending_op TEXT, pending_change INTEGER) STRICT''',
    '''CREATE TABLE IF NOT EXISTS list_conflict(id TEXT PRIMARY KEY, owner_id TEXT NOT NULL REFERENCES local_profile(id),
      target TEXT NOT NULL CHECK(target IN ('list','item')), record_id TEXT NOT NULL, list_id TEXT NOT NULL,
      scope TEXT NOT NULL CHECK(scope IN ('personal','group')), group_id TEXT, kind TEXT NOT NULL,
      op TEXT NOT NULL CHECK(op IN ('put','archive','delete','tick')), base_version INTEGER NOT NULL CHECK(base_version>=0),
      mine TEXT NOT NULL, reason TEXT NOT NULL CHECK(reason IN ('changed','deleted','full','access','invalid','restored')),
      recorded_at TEXT NOT NULL, resolved_at TEXT, resolution TEXT CHECK(resolution IN ('theirs','mine'))) STRICT''',
    'CREATE INDEX IF NOT EXISTS list_doc_scope ON list_doc(owner_id,scope,group_id,kind)',
    'CREATE INDEX IF NOT EXISTS list_item_list ON list_item(list_id)',
    'CREATE INDEX IF NOT EXISTS list_conflict_open ON list_conflict(owner_id,resolved_at,record_id)',
  ]) {
    await tx.execute(sql);
  }
}

const _listGone = 'This was deleted, so nothing changed.';
const _listMoved =
    'This changed since you opened it. Open it again to see the latest.';
const _listShape =
    'Some of these details aren’t in a form Salapiya can save. Check them and try again.';
const _listColumns =
    'id,scope,group_id,kind,version,change_no,fields,archived,deleted,created_by,created_at,updated_by,updated_at,sync';
const _itemColumns =
    'id,list_id,scope,group_id,kind,version,change_no,fields,done,done_by,done_at,archived,deleted,created_by,created_at,updated_by,updated_at,sync';

String _listNow() => DateTime.now().toUtc().toIso8601String();
int _bit(Object? v) => v == 1 || v == true || v == 't' || v == 'true' ? 1 : 0;

extension ListsStore on LocalStore {
  /// One of my own changes (0.9, §10): saved, then marked, so the rows it
  /// adds or removes move (`LocalStore.onCommitted`).
  Future<T> _mine<T>(Future<T> Function(SqliteWriteContext tx) run) async {
    TourGate.check('a list change');
    final result = await db.writeTransaction(run);
    LocalStore.onCommitted?.call();
    return result;
  }

  // Reads. Deleted rows (tombstones from the service) never show.

  Future<List<ListDoc>> lists({
    String? kind,
    String? groupId,
    bool archived = false,
  }) async => [
    for (final r in await db.getAll(
      '''SELECT * FROM list_doc WHERE owner_id=? AND deleted=0 AND (?2 IS NULL OR kind=?2)
      AND (CASE WHEN ?3 IS NULL THEN scope='personal' ELSE group_id=?3 END) AND (?4=1 OR archived=0)
      ORDER BY created_at,id''',
      [owner, kind, groupId, archived ? 1 : 0],
    ))
      ListDoc.row(r),
  ];

  Future<List<ListItem>> listItems(String listId) async => [
    for (final r in await db.getAll(
      'SELECT * FROM list_item WHERE owner_id=? AND list_id=? AND deleted=0 ORDER BY created_at,id',
      [owner, listId],
    ))
      ListItem.row(r),
  ];

  Future<ListDoc?> listDoc(String id) async {
    final rows = await db.getAll(
      'SELECT * FROM list_doc WHERE owner_id=? AND id=?',
      [owner, id],
    );
    return rows.isEmpty ? null : ListDoc.row(rows.single);
  }

  Future<ListItem?> listItem(String id) async {
    final rows = await db.getAll(
      'SELECT * FROM list_item WHERE owner_id=? AND id=?',
      [owner, id],
    );
    return rows.isEmpty ? null : ListItem.row(rows.single);
  }

  /// Refused changes still waiting for Keep theirs or Use mine.
  Future<List<ListConflict>> listConflicts() async => [
    for (final r in await db.getAll(
      'SELECT * FROM list_conflict WHERE owner_id=? AND resolved_at IS NULL ORDER BY recorded_at,id',
      [owner],
    ))
      ListConflict.row(r),
  ];

  /// Each refused change with the copy it would replace.
  Future<List<ListCheck>> listChecks() async => [
    for (final c in await listConflicts())
      ListCheck(
        c,
        list: await listDoc(c.listId),
        item: c.target == 'item' ? await listItem(c.recordId) : null,
      ),
  ];

  Future<({int lists, int items, int waiting, int toCheck})> listCounts() =>
      db.readTransaction((tx) async {
        final r = await tx.get(
          '''SELECT (SELECT count(*) FROM list_doc WHERE owner_id=?1 AND deleted=0) AS lists,
          (SELECT count(*) FROM list_item WHERE owner_id=?1 AND deleted=0) AS items,
          (SELECT count(*) FROM list_doc WHERE owner_id=?1 AND sync='pending')+
          (SELECT count(*) FROM list_item WHERE owner_id=?1 AND sync='pending') AS waiting,
          (SELECT count(*) FROM list_conflict WHERE owner_id=?1 AND resolved_at IS NULL) AS checks''',
          [owner],
        );
        return (
          lists: r['lists'] as int,
          items: r['items'] as int,
          waiting: r['waiting'] as int,
          toCheck: r['checks'] as int,
        );
      });

  // Writes. Each names the version it started from.

  Future<String> putList({
    required String kind,
    required Map<String, String> fields,
    String? id,
    int expectedVersion = 0,
    String? groupId,
  }) => _mine(
    (tx) => _putList(
      tx,
      kind: kind,
      fields: fields,
      id: id ?? newLocalId(),
      expectedVersion: expectedVersion,
      groupId: groupId,
    ),
  );

  Future<void> archiveList(
    String id, {
    required bool archived,
    required int expectedVersion,
  }) => _mine((tx) => _archiveList(tx, id, archived, expectedVersion));

  /// A list is archived before it's deleted; its items go with it.
  Future<void> deleteList(String id, {required int expectedVersion}) =>
      _mine((tx) => _deleteList(tx, id, expectedVersion));

  Future<String> putItem({
    required String listId,
    required Map<String, String> fields,
    String? id,
    int expectedVersion = 0,
  }) => _mine(
    (tx) => _putItem(
      tx,
      listId: listId,
      fields: fields,
      id: id ?? newLocalId(),
      expectedVersion: expectedVersion,
    ),
  );

  Future<void> archiveItem(
    String id, {
    required bool archived,
    required int expectedVersion,
  }) => _mine((tx) => _archiveItem(tx, id, archived, expectedVersion));

  Future<void> deleteItem(String id, {required int expectedVersion}) =>
      _mine((tx) => _deleteItem(tx, id, expectedVersion));

  /// Ticking always applies; the last tick to reach the service wins.
  Future<void> tick(String itemId, bool done) =>
      _mine((tx) => _tick(tx, itemId, done));

  /// Drops what I tried. The service's copy stays as it is.
  Future<void> keepTheirs(String conflictId) => db.execute(
    "UPDATE list_conflict SET resolved_at=?,resolution='theirs' WHERE id=? AND owner_id=? AND resolved_at IS NULL",
    [_listNow(), conflictId, owner],
  );

  /// Puts what I tried over the service's current copy, as new changes from
  /// its current version.
  Future<void> useMine(String conflictId) => db.writeTransaction((tx) async {
    final rows = await tx.getAll(
      'SELECT * FROM list_conflict WHERE id=? AND owner_id=? AND resolved_at IS NULL',
      [conflictId, owner],
    );
    if (rows.isEmpty) return;
    final c = ListConflict.row(rows.single);
    if (!c.canUseMine) {
      reject('This can’t be put back. Keep theirs to clear it.');
    }
    final mine = c.mine;
    if (c.target == 'list') {
      var cur = await _row(tx, 'list_doc', c.recordId);
      if (mine.delete) {
        if (cur != null && cur['deleted'] == 0) {
          if (cur['archived'] == 0) {
            await _archiveList(tx, c.recordId, true, cur['version'] as int);
            cur = await _row(tx, 'list_doc', c.recordId);
          }
          await _deleteList(tx, c.recordId, cur!['version'] as int);
        }
      } else {
        if (mine.fields case final fields?) {
          await _putList(
            tx,
            kind: c.kind,
            fields: fields,
            id: c.recordId,
            expectedVersion: cur?['version'] as int? ?? 0,
            groupId: c.groupId,
          );
          cur = await _row(tx, 'list_doc', c.recordId);
        }
        if (mine.archived case final archived?) {
          if (cur == null || cur['deleted'] == 1) reject(_listGone);
          await _archiveList(tx, c.recordId, archived, cur['version'] as int);
        }
      }
    } else {
      final list = await _row(tx, 'list_doc', c.listId);
      if (list == null || list['deleted'] == 1) {
        reject('The list this was on was deleted, so nothing changed.');
      }
      var cur = await _row(tx, 'list_item', c.recordId);
      if (mine.delete) {
        if (cur != null && cur['deleted'] == 0) {
          await _deleteItem(tx, c.recordId, cur['version'] as int);
        }
      } else {
        if (mine.fields case final fields?) {
          await _putItem(
            tx,
            listId: c.listId,
            fields: fields,
            id: c.recordId,
            expectedVersion: cur?['version'] as int? ?? 0,
          );
          cur = await _row(tx, 'list_item', c.recordId);
        }
        if (mine.archived case final archived?) {
          if (cur == null || cur['deleted'] == 1) reject(_listGone);
          await _archiveItem(tx, c.recordId, archived, cur['version'] as int);
        }
        if (mine.done case final done?) await _tick(tx, c.recordId, done);
      }
    }
    await tx.execute(
      "UPDATE list_conflict SET resolved_at=?,resolution='mine' WHERE id=?",
      [_listNow(), conflictId],
    );
  });

  Future<Map<String, Object?>?> _row(
    SqliteReadContext tx,
    String table,
    String id,
  ) async {
    final rows = await tx.getAll(
      'SELECT * FROM $table WHERE id=? AND owner_id=?',
      [id, owner],
    );
    return rows.isEmpty ? null : rows.single;
  }

  /// Who is writing: nobody on a profile that doesn't sync, or the Google
  /// account of a connected one, which must have finished connecting.
  Future<({bool connected, String? actor})> _listMode(
    SqliteWriteContext tx,
  ) async {
    final binding = await connectionIn(tx);
    if (binding == null) return (connected: false, actor: null);
    if (binding['phase'] != 'connected') {
      reject(
        'Finish checking your connection first. What you entered is kept.',
      );
    }
    return (connected: true, actor: binding['remote_owner'] as String);
  }

  Future<void> _queueList(
    SqliteWriteContext tx,
    ({bool connected, String? actor}) mode, {
    required String id,
    required String op,
    required String target,
    required String scope,
    required String? groupId,
    required String list,
    required String record,
    required String kind,
    required int expectedVersion,
    Map<String, String>? fields,
    bool? archived,
    bool? done,
  }) async {
    if (!mode.connected) return;
    final change = ListOp(
      id: id,
      op: op,
      target: target,
      scope: scope,
      profile: scope == 'personal' ? owner : '',
      group: groupId ?? '',
      list: list,
      record: record,
      kind: kind,
      expectedVersion: expectedVersion,
      fields: fields,
      archived: archived,
      done: done,
      recordedAt: _listNow(),
    );
    await tx.execute('INSERT INTO p8_transport(id,payload) VALUES(?,?)', [
      id,
      change.payload,
    ]);
  }

  Future<void> _listCap(
    SqliteReadContext tx,
    String table,
    String? groupId,
  ) async {
    final n =
        (await tx.get(
              "SELECT count(*) AS n FROM $table WHERE owner_id=? AND deleted=0 AND (CASE WHEN ?2 IS NULL THEN scope='personal' ELSE group_id=?2 END)",
              [owner, groupId],
            ))['n']
            as int;
    if (table == 'list_doc' && n >= maxLists) {
      reject(
        'This already holds 500 lists, the most it can. Delete one you don’t need first.',
      );
    }
    if (table == 'list_item' && n >= maxItems) {
      reject(
        'This already holds 10,000 items, the most it can. Delete some you don’t need first.',
      );
    }
  }

  Future<String> _putList(
    SqliteWriteContext tx, {
    required String kind,
    required Map<String, String> fields,
    required String id,
    required int expectedVersion,
    required String? groupId,
  }) async {
    final k = listKinds[kind];
    final scope = groupId == null ? 'personal' : 'group';
    if (k == null || !k.scopes.contains(scope) || !listId(id)) {
      reject('This kind of list can’t be saved here.');
    }
    if (!listFieldsOk(kind, 'list', fields)) reject(_listShape);
    final mode = await _listMode(tx);
    if (scope == 'group' && !mode.connected) {
      reject('Group lists need sync. Your details are kept.');
    }
    final old = await _row(tx, 'list_doc', id);
    if (old == null) {
      if (expectedVersion != 0) reject(_listGone);
    } else {
      if (old['kind'] != kind || old['group_id'] != groupId) {
        reject('This kind of list can’t be saved here.');
      }
      if (old['version'] != expectedVersion) reject(_listMoved);
    }
    if (old == null || old['deleted'] == 1) {
      await _listCap(tx, 'list_doc', groupId);
    }
    if (k.single != null) {
      final same = await tx.getAll(
        "SELECT id FROM list_doc WHERE owner_id=? AND scope='personal' AND kind=? AND deleted=0 AND id<>? AND (?4 IS NULL OR json_extract(fields,'\$.date')=?4)",
        [owner, kind, id, k.single == 'date' ? fields['date'] : null],
      );
      if (same.isNotEmpty) {
        reject(
          k.single == 'date'
              ? 'There’s already a food log for that day.'
              : 'There’s already one of these. Use the one you have.',
        );
      }
    }
    final now = _listNow(), op = newLocalId();
    await tx.execute(
      '''INSERT INTO list_doc VALUES(?,?,?,?,?,?,?,?,0,0,?,?,?,?,?,?,NULL)
      ON CONFLICT(id) DO UPDATE SET version=excluded.version,fields=excluded.fields,
      archived=list_doc.archived AND NOT list_doc.deleted,deleted=0,updated_by=excluded.updated_by,
      updated_at=excluded.updated_at,sync=excluded.sync,pending_op=excluded.pending_op,pending_change=NULL''',
      [
        id,
        owner,
        scope,
        groupId,
        kind,
        expectedVersion + 1,
        old?['change_no'] ?? 0,
        canonicalJson(fields),
        mode.actor,
        now,
        mode.actor,
        now,
        mode.connected ? 'pending' : 'local',
        mode.connected ? op : null,
      ],
    );
    await _queueList(
      tx,
      mode,
      id: op,
      op: 'put',
      target: 'list',
      scope: scope,
      groupId: groupId,
      list: id,
      record: id,
      kind: kind,
      expectedVersion: expectedVersion,
      fields: fields,
    );
    return id;
  }

  Future<Map<String, Object?>> _liveList(
    SqliteReadContext tx,
    String id,
    int expectedVersion,
  ) async {
    final old = await _row(tx, 'list_doc', id);
    if (old == null || old['deleted'] == 1) reject(_listGone);
    if (old['version'] != expectedVersion) reject(_listMoved);
    return old;
  }

  Future<void> _archiveList(
    SqliteWriteContext tx,
    String id,
    bool archived,
    int expectedVersion,
  ) async {
    final old = await _liveList(tx, id, expectedVersion);
    final mode = await _listMode(tx), op = newLocalId();
    await tx.execute(
      'UPDATE list_doc SET archived=?,version=version+1,updated_by=?,updated_at=?,sync=?,pending_op=?,pending_change=NULL WHERE id=?',
      [
        archived ? 1 : 0,
        mode.actor,
        _listNow(),
        mode.connected ? 'pending' : 'local',
        mode.connected ? op : null,
        id,
      ],
    );
    await _queueList(
      tx,
      mode,
      id: op,
      op: 'archive',
      target: 'list',
      scope: old['scope'] as String,
      groupId: old['group_id'] as String?,
      list: id,
      record: id,
      kind: old['kind'] as String,
      expectedVersion: expectedVersion,
      archived: archived,
    );
  }

  Future<void> _deleteList(
    SqliteWriteContext tx,
    String id,
    int expectedVersion,
  ) async {
    final old = await _liveList(tx, id, expectedVersion);
    if (old['archived'] != 1) reject('Archive this list before deleting it.');
    final mode = await _listMode(tx), op = newLocalId();
    if (!mode.connected) {
      await tx.execute('DELETE FROM list_doc WHERE id=?', [id]);
      return;
    }
    await tx.execute('DELETE FROM list_item WHERE list_id=?', [id]);
    await tx.execute(
      "UPDATE list_doc SET fields='{}',deleted=1,version=version+1,updated_by=?,updated_at=?,sync='pending',pending_op=?,pending_change=NULL WHERE id=?",
      [mode.actor, _listNow(), op, id],
    );
    await _queueList(
      tx,
      mode,
      id: op,
      op: 'delete',
      target: 'list',
      scope: old['scope'] as String,
      groupId: old['group_id'] as String?,
      list: id,
      record: id,
      kind: old['kind'] as String,
      expectedVersion: expectedVersion,
    );
  }

  /// The list an item goes on: it exists, isn't deleted and isn't archived.
  Future<Map<String, Object?>> _openList(
    SqliteReadContext tx,
    String listId,
  ) async {
    final list = await _row(tx, 'list_doc', listId);
    if (list == null || list['deleted'] == 1) {
      reject('The list this was on was deleted, so nothing changed.');
    }
    if (list['archived'] == 1) {
      reject('This list is archived. Bring it back first.');
    }
    return list;
  }

  Future<String> _putItem(
    SqliteWriteContext tx, {
    required String listId,
    required Map<String, String> fields,
    required String id,
    required int expectedVersion,
  }) async {
    final list = await _openList(tx, listId);
    final kind = list['kind'] as String, groupId = list['group_id'] as String?;
    if (!(listKinds[kind]?.items ?? false) || !listIdOk(id)) {
      reject('Items can’t be added to this.');
    }
    if (!listFieldsOk(kind, 'item', fields)) reject(_listShape);
    final mode = await _listMode(tx);
    final old = await _row(tx, 'list_item', id);
    if (old == null) {
      if (expectedVersion != 0) reject(_listGone);
    } else {
      if (old['list_id'] != listId) reject('Items can’t be added to this.');
      if (old['version'] != expectedVersion) reject(_listMoved);
    }
    if (old == null || old['deleted'] == 1) {
      await _listCap(tx, 'list_item', groupId);
    }
    final now = _listNow(), op = newLocalId();
    await tx.execute(
      '''INSERT INTO list_item VALUES(?,?,?,?,?,?,?,?,?,0,NULL,NULL,0,0,?,?,?,?,?,?,NULL)
      ON CONFLICT(id) DO UPDATE SET version=excluded.version,fields=excluded.fields,
      done=list_item.done AND NOT list_item.deleted,archived=list_item.archived AND NOT list_item.deleted,
      deleted=0,updated_by=excluded.updated_by,updated_at=excluded.updated_at,sync=excluded.sync,
      pending_op=excluded.pending_op,pending_change=NULL''',
      [
        id,
        owner,
        listId,
        list['scope'],
        groupId,
        kind,
        expectedVersion + 1,
        old?['change_no'] ?? 0,
        canonicalJson(fields),
        mode.actor,
        now,
        mode.actor,
        now,
        mode.connected ? 'pending' : 'local',
        mode.connected ? op : null,
      ],
    );
    await _queueList(
      tx,
      mode,
      id: op,
      op: 'put',
      target: 'item',
      scope: list['scope'] as String,
      groupId: groupId,
      list: listId,
      record: id,
      kind: kind,
      expectedVersion: expectedVersion,
      fields: fields,
    );
    return id;
  }

  Future<Map<String, Object?>> _liveItem(
    SqliteReadContext tx,
    String id, [
    int? expectedVersion,
  ]) async {
    final old = await _row(tx, 'list_item', id);
    if (old == null || old['deleted'] == 1) reject(_listGone);
    if (expectedVersion != null && old['version'] != expectedVersion) {
      reject(_listMoved);
    }
    await _openList(tx, old['list_id'] as String);
    return old;
  }

  Future<void> _archiveItem(
    SqliteWriteContext tx,
    String id,
    bool archived,
    int expectedVersion,
  ) async {
    final old = await _liveItem(tx, id, expectedVersion);
    final mode = await _listMode(tx), op = newLocalId();
    await tx.execute(
      'UPDATE list_item SET archived=?,version=version+1,updated_by=?,updated_at=?,sync=?,pending_op=?,pending_change=NULL WHERE id=?',
      [
        archived ? 1 : 0,
        mode.actor,
        _listNow(),
        mode.connected ? 'pending' : 'local',
        mode.connected ? op : null,
        id,
      ],
    );
    await _queueList(
      tx,
      mode,
      id: op,
      op: 'archive',
      target: 'item',
      scope: old['scope'] as String,
      groupId: old['group_id'] as String?,
      list: old['list_id'] as String,
      record: id,
      kind: old['kind'] as String,
      expectedVersion: expectedVersion,
      archived: archived,
    );
  }

  Future<void> _deleteItem(
    SqliteWriteContext tx,
    String id,
    int expectedVersion,
  ) async {
    final old = await _row(tx, 'list_item', id);
    if (old == null || old['deleted'] == 1) reject(_listGone);
    if (old['version'] != expectedVersion) reject(_listMoved);
    final mode = await _listMode(tx), op = newLocalId();
    if (!mode.connected) {
      await tx.execute('DELETE FROM list_item WHERE id=?', [id]);
      return;
    }
    await tx.execute(
      "UPDATE list_item SET fields='{}',deleted=1,done=0,done_by=NULL,done_at=NULL,version=version+1,updated_by=?,updated_at=?,sync='pending',pending_op=?,pending_change=NULL WHERE id=?",
      [mode.actor, _listNow(), op, id],
    );
    await _queueList(
      tx,
      mode,
      id: op,
      op: 'delete',
      target: 'item',
      scope: old['scope'] as String,
      groupId: old['group_id'] as String?,
      list: old['list_id'] as String,
      record: id,
      kind: old['kind'] as String,
      expectedVersion: expectedVersion,
    );
  }

  Future<void> _tick(SqliteWriteContext tx, String id, bool done) async {
    final old = await _liveItem(tx, id);
    if (!(listKinds[old['kind']]?.tick ?? false)) {
      reject('Items on this list can’t be ticked.');
    }
    final mode = await _listMode(tx), op = newLocalId(), now = _listNow();
    await tx.execute(
      'UPDATE list_item SET done=?,done_by=?,done_at=?,sync=?,pending_op=?,pending_change=NULL WHERE id=?',
      [
        done ? 1 : 0,
        mode.actor,
        now,
        mode.connected ? 'pending' : 'local',
        mode.connected ? op : null,
        id,
      ],
    );
    await _queueList(
      tx,
      mode,
      id: op,
      op: 'tick',
      target: 'item',
      scope: old['scope'] as String,
      groupId: old['group_id'] as String?,
      list: old['list_id'] as String,
      record: id,
      kind: old['kind'] as String,
      expectedVersion: old['version'] as int,
      done: done,
    );
  }

  // Sync.

  /// A queued change on a record that already has a refused change waiting
  /// joins it instead of going out, so it can't land on theirs unseen.
  Future<bool> foldIntoListConflict(ListOp op) => db.writeTransaction((
    tx,
  ) async {
    final open = await tx.getAll(
      'SELECT id,mine FROM list_conflict WHERE owner_id=? AND record_id=? AND resolved_at IS NULL ORDER BY recorded_at DESC LIMIT 1',
      [owner, op.record],
    );
    if (open.isEmpty) return false;
    await tx.execute('UPDATE list_conflict SET mine=? WHERE id=?', [
      ListMine.decode(open.single['mine'] as String).and(op).encode(),
      open.single['id'],
    ]);
    await tx.execute(
      "UPDATE ${op.target == 'list' ? 'list_doc' : 'list_item'} SET sync='synced',pending_op=NULL,pending_change=NULL WHERE id=? AND pending_op=?",
      [op.record, op.id],
    );
    await _forgetListsSeen(tx);
    return true;
  });

  /// The service's answer to one change. Accepted: the row waits for the
  /// download that carries it. Refused: what I tried is kept as a change to
  /// check, and the row goes back to the service's copy.
  Future<void> recordListReceipt(
    ListOp op,
    String actor,
    Map<String, dynamic> receipt,
  ) => db.writeTransaction((tx) async {
    if (receipt['id'] != op.id ||
        receipt['owner_id'] != actor ||
        !['accepted', 'rejected'].contains(receipt['outcome'])) {
      reject(
        'Salapiya couldn’t confirm a list change with the service. Your lists are safe. Try again.',
      );
    }
    final table = op.target == 'list' ? 'list_doc' : 'list_item';
    if (receipt['outcome'] == 'accepted') {
      await tx.execute(
        'UPDATE $table SET pending_change=? WHERE id=? AND owner_id=? AND pending_op=?',
        [receipt['change_no'] as int, op.record, owner, op.id],
      );
      return;
    }
    final reason = receipt['reason'];
    await tx.execute(
      'INSERT OR IGNORE INTO list_conflict VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,NULL,NULL)',
      [
        op.id,
        owner,
        op.target,
        op.record,
        op.list,
        op.scope,
        op.group.isEmpty ? null : op.group,
        op.kind,
        op.op,
        op.expectedVersion,
        ListMine.of(op).encode(),
        const ['changed', 'deleted', 'full', 'access'].contains(reason)
            ? reason
            : 'invalid',
        _listNow(),
      ],
    );
    await tx.execute(
      "UPDATE $table SET sync='synced',pending_op=NULL,pending_change=NULL WHERE id=? AND owner_id=? AND sync='pending'",
      [op.record, owner],
    );
    await _forgetListsSeen(tx);
  });

  /// The row went back to the service's copy without the download moving,
  /// so the next reconcile has to run even though nothing new arrived.
  Future<void> _forgetListsSeen(SqliteWriteContext tx) =>
      tx.execute("DELETE FROM life_device WHERE key='lists:seen'");

  /// Copies the service's rows into the list tables. A row changed here
  /// stays as it is until the download carries that change. Once a full
  /// checkpoint has arrived ([complete]), rows the service no longer sends
  /// (a group I left, a pruned delete) go too.
  Future<void> reconcileLists({required bool complete}) =>
      db.writeTransaction((tx) async {
        final binding = await connectionIn(tx);
        if (binding == null) return;
        final remote = binding['remote_owner'] as String;
        final mark =
            (await tx.get(
                  '''SELECT (SELECT count(*)||':'||coalesce(sum(change_no),0) FROM p8_list)||'/'||
          (SELECT count(*)||':'||coalesce(sum(change_no),0) FROM p8_item)||'/'||
          (SELECT count(*) FROM list_doc WHERE owner_id=?1 AND sync='pending' AND pending_change IS NOT NULL)||'/'||
          (SELECT count(*) FROM list_item WHERE owner_id=?1 AND sync='pending' AND pending_change IS NOT NULL)||'/'||?2 AS m''',
                  [owner, complete ? 1 : 0],
                ))['m']
                as String;
        final seen = await tx.getAll(
          "SELECT value FROM life_device WHERE key='lists:seen'",
        );
        if (seen.isNotEmpty && seen.single['value'] == mark) return;
        final docs = await tx.getAll(
          "SELECT * FROM p8_list WHERE (scope='personal' AND owner_id=?) OR scope='group'",
          [remote],
        );
        const upsertDoc = '''INSERT INTO list_doc VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,'synced',NULL,NULL)
            ON CONFLICT(id) DO UPDATE SET scope=excluded.scope,group_id=excluded.group_id,kind=excluded.kind,
            version=excluded.version,change_no=excluded.change_no,fields=excluded.fields,archived=excluded.archived,
            deleted=excluded.deleted,created_by=excluded.created_by,created_at=excluded.created_at,
            updated_by=excluded.updated_by,updated_at=excluded.updated_at,sync='synced',pending_op=NULL,pending_change=NULL
            WHERE list_doc.owner_id=excluded.owner_id AND (list_doc.sync='synced' OR (list_doc.sync='pending'
            AND list_doc.pending_change IS NOT NULL AND excluded.change_no>=list_doc.pending_change))''';
        final ids = <String>{};
        for (final r in docs) {
          ids.add(r['id'] as String);
          await tx.execute(upsertDoc, [
            r['id'],
            owner,
            r['scope'],
            r['group_id'],
            r['kind'],
            r['version'],
            r['change_no'],
            canonicalJson(jsonDecode(r['fields'] as String)),
            _bit(r['archived']),
            _bit(r['deleted']),
            r['created_by'],
            r['created_at'],
            r['updated_by'],
            r['updated_at'],
          ]);
        }
        for (final r in await tx.getAll(
          'SELECT id FROM list_doc WHERE owner_id=?',
          [owner],
        )) {
          ids.add(r['id'] as String);
        }
        const upsertItem = '''INSERT INTO list_item VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,'synced',NULL,NULL)
            ON CONFLICT(id) DO UPDATE SET list_id=excluded.list_id,scope=excluded.scope,group_id=excluded.group_id,
            kind=excluded.kind,version=excluded.version,change_no=excluded.change_no,fields=excluded.fields,
            done=excluded.done,done_by=excluded.done_by,done_at=excluded.done_at,archived=excluded.archived,
            deleted=excluded.deleted,created_by=excluded.created_by,created_at=excluded.created_at,
            updated_by=excluded.updated_by,updated_at=excluded.updated_at,sync='synced',pending_op=NULL,pending_change=NULL
            WHERE list_item.owner_id=excluded.owner_id AND (list_item.sync='synced' OR (list_item.sync='pending'
            AND list_item.pending_change IS NOT NULL AND excluded.change_no>=list_item.pending_change))''';
        for (final r in await tx.getAll(
          "SELECT * FROM p8_item WHERE (scope='personal' AND owner_id=?) OR scope='group'",
          [remote],
        )) {
          if (!ids.contains(r['list_id'])) continue;
          await tx.execute(upsertItem, [
            r['id'],
            owner,
            r['list_id'],
            r['scope'],
            r['group_id'],
            r['kind'],
            r['version'],
            r['change_no'],
            canonicalJson(jsonDecode(r['fields'] as String)),
            _bit(r['done']),
            r['done_by'],
            r['done_at'],
            _bit(r['archived']),
            _bit(r['deleted']),
            r['created_by'],
            r['created_at'],
            r['updated_by'],
            r['updated_at'],
          ]);
        }
        if (complete) {
          await tx.execute(
            "DELETE FROM list_item WHERE owner_id=? AND sync='synced' AND id NOT IN (SELECT id FROM p8_item)",
            [owner],
          );
          await tx.execute(
            "DELETE FROM list_doc WHERE owner_id=? AND sync='synced' AND id NOT IN (SELECT id FROM p8_list)",
            [owner],
          );
        }
        await tx.execute(
          "INSERT INTO life_device VALUES('lists:seen',?) ON CONFLICT(key) DO UPDATE SET value=excluded.value",
          [mark],
        );
      });

  /// A profile that just connected sends the lists it made on its own:
  /// lists, then their items, then the lists' archiving, because the service
  /// takes no new items on an archived list.
  Future<void> publishLocalLists() => db.writeTransaction((tx) async {
    final binding = await connectionIn(tx);
    if (binding?['phase'] != 'connected') return;
    final mode = (connected: true, actor: binding!['remote_owner'] as String?);
    final docs = [
      for (final r in await tx.getAll(
        "SELECT * FROM list_doc WHERE owner_id=? AND sync='local' AND deleted=0 ORDER BY created_at,id",
        [owner],
      ))
        ListDoc.row(r),
    ];
    final items = [
      for (final r in await tx.getAll(
        "SELECT * FROM list_item WHERE owner_id=? AND sync='local' AND deleted=0 ORDER BY created_at,id",
        [owner],
      ))
        ListItem.row(r),
    ];
    Future<String> send(
      String op,
      String target,
      String list,
      String record,
      String kind,
      int expected, {
      Map<String, String>? fields,
      bool? archived,
      bool? done,
    }) async {
      final id = newLocalId();
      await _queueList(
        tx,
        mode,
        id: id,
        op: op,
        target: target,
        scope: 'personal',
        groupId: null,
        list: list,
        record: record,
        kind: kind,
        expectedVersion: expected,
        fields: fields,
        archived: archived,
        done: done,
      );
      return id;
    }

    for (final d in docs) {
      final last = await send(
        'put',
        'list',
        d.id,
        d.id,
        d.kind,
        0,
        fields: d.fields,
      );
      await tx.execute(
        "UPDATE list_doc SET version=1,change_no=0,created_by=?,updated_by=?,sync='pending',pending_op=?,pending_change=NULL WHERE id=?",
        [mode.actor, mode.actor, last, d.id],
      );
    }
    for (final i in items) {
      var last = await send(
        'put',
        'item',
        i.listId,
        i.id,
        i.kind,
        0,
        fields: i.fields,
      );
      var version = 1;
      if (i.archived) {
        last = await send(
          'archive',
          'item',
          i.listId,
          i.id,
          i.kind,
          1,
          archived: true,
        );
        version = 2;
      }
      if (i.done) {
        last = await send(
          'tick',
          'item',
          i.listId,
          i.id,
          i.kind,
          version,
          done: true,
        );
      }
      await tx.execute(
        "UPDATE list_item SET version=?,change_no=0,created_by=?,updated_by=?,sync='pending',pending_op=?,pending_change=NULL WHERE id=?",
        [version, mode.actor, mode.actor, last, i.id],
      );
    }
    for (final d in docs.where((d) => d.archived)) {
      final last = await send(
        'archive',
        'list',
        d.id,
        d.id,
        d.kind,
        1,
        archived: true,
      );
      await tx.execute(
        'UPDATE list_doc SET version=2,pending_op=? WHERE id=?',
        [last, d.id],
      );
    }
  });

  // Backups.

  /// The backup's `lists` section: my personal lists and items, group rows
  /// only while they wait to upload, and changes still to check. Group lists
  /// otherwise come back from the group.
  Future<Map<String, dynamic>> captureListsArchive(SqliteReadContext tx) async {
    Map<String, dynamic> shaped(Map<String, Object?> r) => {
      for (final e in r.entries)
        e.key: switch (e.key) {
          'fields' => jsonDecode(e.value as String),
          'archived' || 'deleted' || 'done' => e.value == 1,
          _ => e.value,
        },
    };
    return {
      'contract': 1,
      'docs': [
        for (final r in await tx.getAll(
          "SELECT $_listColumns FROM list_doc WHERE owner_id=? AND deleted=0 AND (scope='personal' OR sync='pending') ORDER BY created_at,id",
          [owner],
        ))
          shaped(r),
      ],
      'items': [
        for (final r in await tx.getAll(
          "SELECT $_itemColumns FROM list_item WHERE owner_id=? AND deleted=0 AND (scope='personal' OR sync='pending') ORDER BY created_at,id",
          [owner],
        ))
          shaped(r),
      ],
      'conflicts': [
        for (final r in await tx.getAll(
          'SELECT id,target,record_id,list_id,scope,group_id,kind,op,base_version,mine,reason,recorded_at FROM list_conflict WHERE owner_id=? AND resolved_at IS NULL ORDER BY recorded_at,id',
          [owner],
        ))
          Map<String, dynamic>.from(r),
      ],
    };
  }

  /// A local backup's rows come back as they were. A connected one's
  /// personal rows stand in until the download replaces them, and anything
  /// that hadn't reached the service comes back as a change to check, never
  /// sent again by itself.
  Future<void> restoreListsArchive(
    Map<String, dynamic> lists, {
    required bool connected,
  }) => db.writeTransaction((tx) async {
    validateListsArchive(lists, connected: connected);
    final now = _listNow();
    Future<void> restored(Map r, String target) => tx.execute(
      "INSERT OR IGNORE INTO list_conflict VALUES(?,?,?,?,?,?,?,?,'put',?,?,'restored',?,NULL,NULL)",
      [
        newLocalId(),
        owner,
        target,
        r['id'],
        target == 'list' ? r['id'] : r['list_id'],
        r['scope'],
        r['group_id'],
        r['kind'],
        (r['version'] as int) - 1,
        ListMine(
          fields: Map<String, String>.from(r['fields'] as Map),
          archived: r['archived'] == true ? true : null,
          done: r['done'] == true ? true : null,
        ).encode(),
        now,
      ],
    );
    for (final raw in lists['docs'] as List) {
      final r = raw as Map;
      if (connected && r['scope'] == 'group') {
        await restored(r, 'list');
        continue;
      }
      await tx.execute(
        'INSERT INTO list_doc VALUES(?,?,?,?,?,?,?,?,?,0,?,?,?,?,?,NULL,NULL)',
        [
          r['id'],
          owner,
          r['scope'],
          r['group_id'],
          r['kind'],
          r['version'],
          connected ? r['change_no'] : 0,
          canonicalJson(r['fields']),
          r['archived'] == true ? 1 : 0,
          r['created_by'],
          r['created_at'],
          r['updated_by'],
          r['updated_at'],
          connected ? 'synced' : 'local',
        ],
      );
      if (connected && r['sync'] == 'pending') await restored(r, 'list');
    }
    for (final raw in lists['items'] as List) {
      final r = raw as Map;
      if (connected && r['scope'] == 'group') {
        await restored(r, 'item');
        continue;
      }
      await tx.execute(
        'INSERT INTO list_item VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,0,?,?,?,?,?,NULL,NULL)',
        [
          r['id'],
          owner,
          r['list_id'],
          r['scope'],
          r['group_id'],
          r['kind'],
          r['version'],
          connected ? r['change_no'] : 0,
          canonicalJson(r['fields']),
          r['done'] == true ? 1 : 0,
          r['done_by'],
          r['done_at'],
          r['archived'] == true ? 1 : 0,
          r['created_by'],
          r['created_at'],
          r['updated_by'],
          r['updated_at'],
          connected ? 'synced' : 'local',
        ],
      );
      if (connected && r['sync'] == 'pending') await restored(r, 'item');
    }
    for (final raw in lists['conflicts'] as List) {
      final r = raw as Map;
      await tx.execute(
        'INSERT OR IGNORE INTO list_conflict VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,NULL,NULL)',
        [
          r['id'],
          owner,
          r['target'],
          r['record_id'],
          r['list_id'],
          r['scope'],
          r['group_id'],
          r['kind'],
          r['op'],
          r['base_version'],
          r['mine'],
          r['reason'],
          r['recorded_at'],
        ],
      );
    }
  });
}

bool listIdOk(String value) => listId(value);

/// Checks a backup's `lists` section before anything is restored from it.
void validateListsArchive(
  Map<String, dynamic> lists, {
  required bool connected,
}) {
  Never damaged() =>
      reject('This backup’s lists are damaged. Nothing changed.');
  final docs = lists['docs'],
      items = lists['items'],
      conflicts = lists['conflicts'];
  if (lists['contract'] != 1 ||
      docs is! List ||
      items is! List ||
      conflicts is! List ||
      docs.length > 5000 ||
      items.length > 50000 ||
      conflicts.length > 10000) {
    damaged();
  }
  final ids = <String>{}, personal = <String>{};
  var personalItems = 0;
  bool row(Map r, String target) {
    final kind = listKinds[r['kind']];
    final scope = r['scope'];
    final fields = r['fields'];
    return r['id'] is String &&
        listId(r['id'] as String) &&
        ids.add(r['id'] as String) &&
        kind != null &&
        kind.scopes.contains(scope) &&
        (scope == 'personal'
            ? r['group_id'] == null
            : connected &&
                  r['group_id'] is String &&
                  listId(r['group_id'] as String)) &&
        r['version'] is int &&
        (r['version'] as int) > 0 &&
        r['change_no'] is int &&
        fields is Map &&
        listFieldsOk(
          r['kind'] as String,
          target,
          Map<String, Object?>.from(fields),
        ) &&
        r['archived'] is bool &&
        r['deleted'] == false &&
        r['created_at'] is String &&
        r['updated_at'] is String &&
        (connected
            ? const ['pending', 'synced'].contains(r['sync'])
            : r['sync'] == 'local');
  }

  for (final raw in docs) {
    if (raw is! Map || !row(raw, 'list')) damaged();
    if (raw['scope'] == 'personal') personal.add(raw['id'] as String);
  }
  for (final raw in items) {
    if (raw is! Map ||
        !row(raw, 'item') ||
        raw['done'] is! bool ||
        raw['list_id'] is! String ||
        (raw['scope'] == 'personal' && !personal.contains(raw['list_id']))) {
      damaged();
    }
    if (raw['scope'] == 'personal') personalItems++;
  }
  if (personal.length > maxLists || personalItems > maxItems) damaged();
  final conflictIds = <String>{};
  for (final raw in conflicts) {
    if (raw is! Map ||
        raw['id'] is! String ||
        !conflictIds.add(raw['id'] as String) ||
        !const ['list', 'item'].contains(raw['target']) ||
        !const ['put', 'archive', 'delete', 'tick'].contains(raw['op']) ||
        !const [
          'changed',
          'deleted',
          'full',
          'access',
          'invalid',
          'restored',
        ].contains(raw['reason']) ||
        raw['record_id'] is! String ||
        raw['list_id'] is! String ||
        !const ['personal', 'group'].contains(raw['scope']) ||
        raw['kind'] is! String ||
        raw['base_version'] is! int ||
        raw['mine'] is! String ||
        raw['recorded_at'] is! String) {
      damaged();
    }
    try {
      ListMine.decode(raw['mine'] as String);
    } on Object {
      damaged();
    }
  }
}
