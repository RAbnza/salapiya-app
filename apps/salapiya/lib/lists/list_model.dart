import 'dart:convert';

import '../connected/financial_contract.dart' show canonicalJson;
import 'list_kinds.dart';

/// Where a row stands with the service. `local`: a profile that doesn't sync.
/// `pending`: changed here and waiting for the service. `synced`: the
/// service's copy.
typedef ListSync = String;

Map<String, String> _fields(Object? raw) => raw == null
    ? const {}
    : Map<String, String>.from(jsonDecode(raw as String) as Map);
bool _flag(Object? v) => v == 1 || v == true || v == 't' || v == 'true';

/// One list, with its current fields. There's no history of earlier ones.
class ListDoc {
  const ListDoc({
    required this.id,
    required this.scope,
    required this.groupId,
    required this.kind,
    required this.version,
    required this.changeNo,
    required this.fields,
    required this.archived,
    required this.deleted,
    required this.createdBy,
    required this.createdAt,
    required this.updatedBy,
    required this.updatedAt,
    required this.sync,
  });
  factory ListDoc.row(Map<String, Object?> r) => ListDoc(
    id: r['id'] as String,
    scope: r['scope'] as String,
    groupId: r['group_id'] as String?,
    kind: r['kind'] as String,
    version: r['version'] as int,
    changeNo: r['change_no'] as int,
    fields: _fields(r['fields']),
    archived: _flag(r['archived']),
    deleted: _flag(r['deleted']),
    createdBy: r['created_by'] as String?,
    createdAt: r['created_at'] as String,
    updatedBy: r['updated_by'] as String?,
    updatedAt: r['updated_at'] as String,
    sync: r['sync'] as String? ?? 'synced',
  );
  final String id, scope, kind, createdAt, updatedAt;
  final String? groupId, createdBy, updatedBy;
  final int version, changeNo;
  final Map<String, String> fields;
  final bool archived, deleted;
  final ListSync sync;

  /// What a person calls it: its name, or a bill template's title, or a food
  /// log's date.
  String get title =>
      fields['name'] ?? fields['title'] ?? fields['date'] ?? 'List';
}

/// One item on a list. `done` is the tick, which applies last-wins.
class ListItem {
  const ListItem({
    required this.id,
    required this.listId,
    required this.scope,
    required this.groupId,
    required this.kind,
    required this.version,
    required this.changeNo,
    required this.fields,
    required this.done,
    required this.doneBy,
    required this.doneAt,
    required this.archived,
    required this.deleted,
    required this.createdBy,
    required this.createdAt,
    required this.updatedBy,
    required this.updatedAt,
    required this.sync,
  });
  factory ListItem.row(Map<String, Object?> r) => ListItem(
    id: r['id'] as String,
    listId: r['list_id'] as String,
    scope: r['scope'] as String,
    groupId: r['group_id'] as String?,
    kind: r['kind'] as String,
    version: r['version'] as int,
    changeNo: r['change_no'] as int,
    fields: _fields(r['fields']),
    done: _flag(r['done']),
    doneBy: r['done_by'] as String?,
    doneAt: r['done_at'] as String?,
    archived: _flag(r['archived']),
    deleted: _flag(r['deleted']),
    createdBy: r['created_by'] as String?,
    createdAt: r['created_at'] as String,
    updatedBy: r['updated_by'] as String?,
    updatedAt: r['updated_at'] as String,
    sync: r['sync'] as String? ?? 'synced',
  );
  final String id, listId, scope, kind, createdAt, updatedAt;
  final String? groupId, doneBy, doneAt, createdBy, updatedBy;
  final int version, changeNo;
  final Map<String, String> fields;
  final bool done, archived, deleted;
  final ListSync sync;
  String get title => fields['name'] ?? fields['title'] ?? 'Item';
}

/// What I tried to do, kept on this device after the service refused it.
/// Each part is null when I didn't change it.
class ListMine {
  const ListMine({this.fields, this.archived, this.done, this.delete = false});
  factory ListMine.decode(String raw) {
    final m = jsonDecode(raw) as Map;
    return ListMine(
      fields: m['fields'] == null
          ? null
          : Map<String, String>.from(m['fields'] as Map),
      archived: m['archived'] as bool?,
      done: m['done'] as bool?,
      delete: m['delete'] == true,
    );
  }
  final Map<String, String>? fields;
  final bool? archived, done;
  final bool delete;

  /// A later change on the same record joins what's already waiting.
  ListMine and(ListOp op) => switch (op.op) {
    'put' => ListMine(
      fields: op.fields,
      archived: archived,
      done: done,
      delete: false,
    ),
    'archive' => ListMine(
      fields: fields,
      archived: op.archived,
      done: done,
      delete: delete,
    ),
    'tick' => ListMine(
      fields: fields,
      archived: archived,
      done: op.done,
      delete: delete,
    ),
    _ => ListMine(archived: archived, delete: true),
  };
  static ListMine of(ListOp op) => const ListMine().and(op);
  String encode() => canonicalJson({
    'fields': fields,
    'archived': archived,
    'done': done,
    'delete': delete,
  });
}

/// A change the service refused, waiting for Keep theirs or Use mine.
class ListConflict {
  const ListConflict({
    required this.id,
    required this.target,
    required this.recordId,
    required this.listId,
    required this.scope,
    required this.groupId,
    required this.kind,
    required this.op,
    required this.baseVersion,
    required this.mine,
    required this.reason,
    required this.recordedAt,
  });
  factory ListConflict.row(Map<String, Object?> r) => ListConflict(
    id: r['id'] as String,
    target: r['target'] as String,
    recordId: r['record_id'] as String,
    listId: r['list_id'] as String,
    scope: r['scope'] as String,
    groupId: r['group_id'] as String?,
    kind: r['kind'] as String,
    op: r['op'] as String,
    baseVersion: r['base_version'] as int,
    mine: ListMine.decode(r['mine'] as String),
    reason: r['reason'] as String,
    recordedAt: r['recorded_at'] as String,
  );
  final String id, target, recordId, listId, scope, kind, op, reason;
  final String recordedAt;
  final String? groupId;
  final int baseVersion;
  final ListMine mine;

  /// Use mine can put it over theirs only when theirs moved on or went.
  bool get canUseMine =>
      const {'changed', 'deleted', 'restored'}.contains(reason);
}

/// A refused change with the service's current copy beside it: the list, and
/// the item when it's about one. Either is null once it's gone from here.
class ListCheck {
  const ListCheck(this.conflict, {this.list, this.item});
  final ListConflict conflict;
  final ListDoc? list;
  final ListItem? item;
}

/// One write, as `p8_apply` takes it. Its id is the operation id the
/// service keeps for 30 days, so a retry never applies twice.
class ListOp {
  const ListOp({
    required this.id,
    required this.op,
    required this.target,
    required this.scope,
    required this.profile,
    required this.group,
    required this.list,
    required this.record,
    required this.kind,
    required this.expectedVersion,
    this.fields,
    this.archived,
    this.done,
    required this.recordedAt,
  });
  final String id, op, target, scope, profile, group, list, record, kind;
  final String recordedAt;
  final int expectedVersion;
  final Map<String, String>? fields;
  final bool? archived, done;

  String get payload => canonicalJson({
    'contract': 8,
    'op': op,
    'target': target,
    'scope': scope,
    'profile': profile,
    'group': group,
    'list': list,
    'record': record,
    'kind': kind,
    'expectedVersion': expectedVersion,
    'fields': fields,
    'archived': archived,
    'done': done,
    'recordedAt': recordedAt,
  });

  static const _keys = {
    'contract', 'op', 'target', 'scope', 'profile', 'group', 'list', //
    'record', 'kind', 'expectedVersion', 'fields', 'archived', 'done',
    'recordedAt',
  };

  /// Reads a queued payload back, refusing anything this version didn't write.
  factory ListOp.decode(String id, String payload) {
    final m = jsonDecode(payload) as Map;
    if (m.length != _keys.length ||
        !_keys.every(m.containsKey) ||
        m['contract'] != 8 ||
        !listId(id)) {
      throw const FormatException('Unexpected list change');
    }
    final op = ListOp(
      id: id,
      op: m['op'] as String,
      target: m['target'] as String,
      scope: m['scope'] as String,
      profile: m['profile'] as String,
      group: m['group'] as String,
      list: m['list'] as String,
      record: m['record'] as String,
      kind: m['kind'] as String,
      expectedVersion: m['expectedVersion'] as int,
      fields: m['fields'] == null
          ? null
          : Map<String, String>.from(m['fields'] as Map),
      archived: m['archived'] as bool?,
      done: m['done'] as bool?,
      recordedAt: m['recordedAt'] as String,
    );
    if (op.payload != payload) {
      throw const FormatException('Unexpected list change');
    }
    return op;
  }
}
