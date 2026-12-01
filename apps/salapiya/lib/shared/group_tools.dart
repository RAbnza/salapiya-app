import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../features/life/application/life_controller.dart' show AgendaItem;
import '../life/groceries_data.dart';
import '../life/groceries_source.dart';
import '../local/finance_domain.dart' show LocalRuleException, newLocalId;
import '../local/local_runtime.dart' show LocalSession;
import '../local/local_store.dart';
import '../prototype/scenarios.dart' show PrototypeSession;
import 'shared_data.dart' show civilDayOf, personLabel;
import 'shared_domain.dart';
import 'shared_people_data.dart' show HistoryKind, HistoryRow;

/// Groups as a shared space (0.8, rule R9): the tools a group can turn on,
/// the tabs they bring, and the lists they keep. Every tool is the lists kind
/// in group scope, so nothing here is money: an estimate, a planned share or
/// a task never posts and never changes a balance.

/// A tool a group can turn on, in tab order. The stored names are the enum's.
enum GroupTool {
  lists(
    'Lists',
    Icons.checklist_outlined,
    'Things to buy and shopping lists, under Plans',
  ),
  tasks('Tasks', Icons.task_alt_outlined, 'Who’s assigned what, by when'),
  plan(
    'Plan',
    Icons.flag_outlined,
    'Plans with a target, planned spending and shares',
  ),
  notes('Notes', Icons.sticky_note_2_outlined, 'Quotes, numbers and links'),
  polls(
    'Polls & Questions',
    Icons.how_to_vote_outlined,
    'Ask the group something, or let everyone vote',
  );

  const GroupTool(this.label, this.icon, this.line);
  final String label;
  final IconData icon;

  /// What it's for, in a line (Manage Group's Tools card).
  final String line;
}

/// "What's this group for?": it only decides which tools start on.
enum GroupPurpose {
  bills('Splitting bills', 'Bills, payments and balances', []),
  household(
    'A household',
    'Adds shopping lists, Tasks, Polls & Questions and Notes',
    [GroupTool.lists, GroupTool.tasks, GroupTool.notes, GroupTool.polls],
  ),
  project(
    'A project or trip',
    'Adds Plans, Tasks, Polls & Questions and Notes',
    [
      GroupTool.lists,
      GroupTool.tasks,
      GroupTool.plan,
      GroupTool.notes,
      GroupTool.polls,
    ],
  );

  const GroupPurpose(this.label, this.line, this.tools);
  final String label, line;
  final List<GroupTool> tools;
}

/// The tools a group has on, in order. A group from before tools has none.
List<GroupTool> groupTools(SharedGroup? g) {
  final on = g?.data['tools'];
  if (on is! List) return const [];
  return [
    for (final t in GroupTool.values)
      if (on.contains(t.name)) t,
  ];
}

bool groupHas(SharedGroup? g, GroupTool tool) => groupTools(g).contains(tool);

/// A bill-splitting group's tabs (Simpler groups): the expenses, then the
/// group's own. Bills and Balances are on Home now, People in Manage Group.
const billTabs = ['Home', 'Payments', 'History', 'My Records', 'Manage Group'];

/// The tab Lists and Plan share: Plans while Plan is on, Shopping when only
/// Lists is, because then it holds only things to buy and shopping lists.
String plansTab(List<GroupTool> tools) =>
    tools.contains(GroupTool.plan) ? 'Plans' : 'Shopping';

/// A group's tabs in their three groups (Simpler groups): the expenses, the
/// tools that are on, and the group's own. Someone who left keeps no tools:
/// the tools' lists went with the membership.
List<List<String>> groupTabGroups(SharedGroup? g, {bool member = true}) {
  final tools = member ? groupTools(g) : const <GroupTool>[];
  return [
    const ['Home', 'Payments'],
    if (tools.isNotEmpty)
      [
        if (tools.contains(GroupTool.lists) || tools.contains(GroupTool.plan))
          plansTab(tools),
        if (tools.contains(GroupTool.tasks)) 'Tasks',
        if (tools.contains(GroupTool.polls)) GroupTool.polls.label,
        if (tools.contains(GroupTool.notes)) 'Notes',
      ],
    const ['History', 'My Records', 'Manage Group'],
  ];
}

/// A group's tabs, in order.
List<String> groupTabs(SharedGroup? g, {bool member = true}) => [
  for (final group in groupTabGroups(g, member: member)) ...group,
];

/// Where each group of tabs starts, for the dividers between them.
Set<int> groupTabBreaks(SharedGroup? g, {bool member = true}) {
  final out = <int>{};
  var at = 0;
  for (final group in groupTabGroups(g, member: member)) {
    if (at > 0) out.add(at);
    at += group.length;
  }
  return out;
}

/// Where a tab from before Simpler groups lands now, so a saved choice, the
/// bell, the Overview and links from Money still open the right place.
String groupTabFor(String tab, List<String> tabs) {
  final now = switch (tab) {
    'Bills' || 'Balances' => 'Home',
    'People' => 'Manage Group',
    'Lists' ||
    'Plan' ||
    'Plans' ||
    'Shopping' => tabs.contains('Plans') ? 'Plans' : 'Shopping',
    'Polls' || 'Questions' => GroupTool.polls.label,
    _ => tab,
  };
  return tabs.contains(now) ? now : tabs.first;
}

/// Who may turn tools on and off: the main admin and admins, in a group that
/// isn't archived (DOMAIN_RULES Shared §50). The server checks it too.
bool canChangeTools(SharedGroup g, String? me) =>
    !g.archived && g.active(me) && g.administers(me);

/// Mirrors `salapiya_p3.tool_in_use`: a tool can't be turned off while it
/// holds open lists, open tasks, an unfinished plan or notes.
bool toolInUse(GroupToolsSource tools, GroupTool tool) => switch (tool) {
  GroupTool.lists => [
    ...tools.docs('groupList'),
    ...tools.docs('grocery'),
  ].isNotEmpty,
  GroupTool.tasks => tools.tasks.any((t) => !t.done),
  GroupTool.plan => tools.docs('groupPlan').isNotEmpty,
  GroupTool.notes => tools.notes.isNotEmpty,
  GroupTool.polls => [
    ...tools.docs('groupPoll'),
    ...tools.docs('groupQuestion'),
  ].isNotEmpty,
};

// What a group's lists hold, read from the lists kind.

/// What any active member may do to a row, and what only its maker or an
/// admin may (Lists §4). Plans are for admins only.
class ToolRights {
  const ToolRights(this.group, this.me, this.actor);
  final SharedGroup group;

  /// The user's participant id in the group, and their account id (what a
  /// list row's `created_by` holds).
  final String? me, actor;
  bool get member => group.active(me) && !group.archived;
  bool get admin => member && group.administers(me);
  bool mine(String? createdBy) => createdBy != null && createdBy == actor;

  /// Add and edit items, tasks and notes; add lists; tick.
  bool get add => member;

  /// Edit, archive or delete a list, or delete an item, task or note.
  bool owns(String? createdBy) => member && (admin || mine(createdBy));

  /// Tick a plan account's month Paid (R17): an admin, a keeper of the
  /// plan, or the account's holder.
  bool tick(List<String> keepers, String holder) =>
      member &&
      (admin || (me != null && (keepers.contains(me) || holder == me)));

  /// Set a person's pledge months (R17): their own, or an admin anyone's.
  bool pledge(String person) => member && (admin || person == me);
}

/// One task as the screens read it.
class GroupTask {
  const GroupTask(this.item);
  final ListItem item;
  String get id => item.id;
  String get title => item.fields['title'] ?? 'Task';
  String get assignee => item.fields['assignee'] ?? '';
  String get due => item.fields['due'] ?? '';
  String get notes => item.fields['notes'] ?? '';
  String get priority => item.fields['priority'] ?? 'normal';
  bool get done => item.done;
}

/// Today's tasks in groups: mine first (late, then by date, undated last),
/// then each person's, then anyone's. Done ones are kept apart.
({
  List<GroupTask> mine,
  List<(String, List<GroupTask>)> others,
  List<GroupTask> anyone,
  List<GroupTask> done,
})
taskGroups(Iterable<GroupTask> tasks, String? me) {
  int byDue(GroupTask a, GroupTask b) {
    if (a.due.isEmpty != b.due.isEmpty) return a.due.isEmpty ? 1 : -1;
    final d = a.due.compareTo(b.due);
    return d != 0 ? d : a.item.createdAt.compareTo(b.item.createdAt);
  }

  final open = [
    for (final t in tasks)
      if (!t.done) t,
  ]..sort(byDue);
  final people = <String, List<GroupTask>>{};
  for (final t in open) {
    if (t.assignee.isNotEmpty && t.assignee != me) {
      (people[t.assignee] ??= []).add(t);
    }
  }
  return (
    mine: [
      for (final t in open)
        if (me != null && t.assignee == me) t,
    ],
    others: [for (final e in people.entries) (e.key, e.value)],
    anyone: [
      for (final t in open)
        if (t.assignee.isEmpty) t,
    ],
    done: [
      for (final t in tasks)
        if (t.done) t,
    ]..sort((a, b) => (b.item.doneAt ?? '').compareTo(a.item.doneAt ?? '')),
  );
}

/// A task's status in words, as Life's rows say it.
String taskStatus(GroupTask t, String today) {
  if (t.done) return 'Done';
  if (t.due.isEmpty) return 'No due date';
  final late = DateTime.parse(today).difference(DateTime.parse(t.due)).inDays;
  if (late > 0) return 'Overdue $late ${late == 1 ? 'day' : 'days'}';
  if (late == 0) return 'Due today';
  return 'Due';
}

/// A "things to get" list with its items, as the screens read it.
class ThingsList {
  ThingsList(this.doc, List<ListItem> items)
    : items = [
        for (final i in items)
          if (!i.deleted && !i.archived) i,
      ];
  final ListDoc doc;
  final List<ListItem> items;
  String get id => doc.id;
  String get name => doc.fields['name'] ?? 'List';
  String get notes => doc.fields['notes'] ?? '';

  /// The plan this list counts toward, or empty.
  String get plan => doc.fields['plan'] ?? '';
  bool get archived => doc.archived;
  List<ListItem> withStatus(String status) => [
    for (final i in items)
      if ((i.fields['status'] ?? 'toBuy') == status) i,
  ];
  List<ListItem> get toBuy => withStatus('toBuy');
  List<ListItem> get bought => withStatus('bought');

  /// To buy and bought: what the bar counts. Not doing is left out.
  int get counted => toBuy.length + bought.length;

  /// What's still to buy, at its estimates: only an option that's final and
  /// only Everyone's items (R17).
  Estimate get still => Estimate.of([
    for (final i in toBuy)
      if (thingCounts(i.fields)) i.fields,
  ]);
}

/// An item's status in words.
String thingStatus(String status) => switch (status) {
  'bought' => 'Bought',
  'notDoing' => 'Not doing',
  _ => 'To buy',
};

/// A list item's or task's priority, in words: `normal` reads Medium
/// (review 3 of Simpler groups).
String priorityLabel(String p) => switch (p) {
  'high' => 'High',
  'low' => 'Low',
  _ => 'Medium',
};

/// Whether an item counts toward a plan's figures (R17): an option counts
/// only once it's the final one, and an item for one person counts toward
/// their budget, never the group's totals.
bool thingCounts(Map<String, String> f) =>
    (f['person'] ?? '').isEmpty &&
    ((f['options'] ?? '').isEmpty || f['final'] == 'true');

/// Every field a `groupList` item holds, from what a form gives.
Map<String, String> thingFields(Map<String, String> from) => {
  'name': from['name'] ?? '',
  'amount': from['amount'] ?? '',
  'unit': from['unit'] ?? '',
  'price': from['price'] ?? '',
  'link': from['link'] ?? '',
  'handler': from['handler'] ?? '',
  'status': from['status'] ?? 'toBuy',
  'priority': from['priority'] ?? 'normal',
  'notes': from['notes'] ?? '',
  'bill': from['bill'] ?? '',
  'position': from['position'] ?? '',
  // Plans paid over time (R17).
  'store': from['store'] ?? '',
  'phase': from['phase'] ?? '',
  'person': from['person'] ?? '',
  'account': from['account'] ?? '',
  'date': from['date'] ?? '',
  'first': from['first'] ?? '',
  'months': from['months'] ?? '',
  'monthly': from['monthly'] ?? '',
  'options': from['options'] ?? '',
  'final': from['final'] == 'true' ? 'true' : 'false',
  'line': from['line'] ?? '',
};

Map<String, String> taskFields(Map<String, String> from) => {
  'title': from['title'] ?? '',
  'assignee': from['assignee'] ?? '',
  'due': from['due'] ?? '',
  'notes': from['notes'] ?? '',
  'position': from['position'] ?? '',
  'priority': from['priority'] ?? 'normal',
};

Map<String, String> noteFields(Map<String, String> from) => {
  'title': from['title'] ?? '',
  'text': from['text'] ?? '',
  'links': from['links'] ?? '',
  'pinned': from['pinned'] == 'true' ? 'true' : 'false',
  'files': from['files'] ?? '',
};

// The source.

/// A group's lists, tasks, notes, plans and repeating bills: everything its
/// tools keep, for a real profile or the demo. Every write goes through the
/// lists kind: a version check on edits, a tick that always applies.
abstract class GroupToolsSource extends ChangeNotifier {
  GroupToolsSource(this.groupId);
  final String groupId;
  List<ListDoc> _docs = const [];
  Map<String, List<ListItem>> _items = const {};
  List<ListCheck> _checks = const [];
  bool _ready = false, _disposed = false;

  bool get demo;
  bool get ready => _ready;

  /// Refused changes to this group's rows.
  List<ListCheck> get checks => _checks;

  /// Lists of [kind] that aren't deleted; archived ones only when asked.
  List<ListDoc> docs(String kind, {bool archived = false}) => [
    for (final d in _docs)
      if (d.kind == kind && (archived || !d.archived)) d,
  ];
  ListDoc? doc(String id) => _docs.where((d) => d.id == id).firstOrNull;
  List<ListItem> items(String listId) => _items[listId] ?? const [];
  ListItem? item(String id) {
    for (final list in _items.values) {
      for (final i in list) {
        if (i.id == id) return i;
      }
    }
    return null;
  }

  /// The group's one task list (made with the first task), and its tasks.
  ListDoc? get taskList => docs('groupTasks', archived: true).firstOrNull;

  /// The group's picture (Profile picture review 1): the newest one.
  ListDoc? get look => ([
    ...docs('groupLook'),
  ]..sort((a, b) => a.updatedAt.compareTo(b.updatedAt))).lastOrNull;
  List<GroupTask> get tasks => [
    for (final i in items(taskList?.id ?? ''))
      if (!i.archived) GroupTask(i),
  ];

  /// The group's one notes list, and its notes.
  ListDoc? get notesList => docs('groupNotes', archived: true).firstOrNull;
  List<ListItem> get notes => [
    for (final i in items(notesList?.id ?? ''))
      if (!i.archived) i,
  ];

  /// "Things to get" lists, archived ones too.
  List<ThingsList> get things => [
    for (final d in docs('groupList', archived: true))
      ThingsList(d, items(d.id)),
  ];

  /// Shopping lists, archived ones too.
  List<GroceryList> get shopping => [
    for (final d in docs('grocery', archived: true))
      GroceryList(d, items(d.id)),
  ];

  /// A plan's payment accounts and loans (R17), oldest first.
  List<ListDoc> planAccounts(String plan) => [
    for (final d in docs('groupPlanAccount'))
      if (d.fields['plan'] == plan) d,
  ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  /// Each person's pledge on a plan (R17): the newest item per person
  /// across the plan's pledge lists.
  Map<String, ListItem> pledges(String plan) {
    final out = <String, ListItem>{};
    for (final d in docs('groupPlanPledge', archived: true)) {
      if (d.fields['plan'] != plan) continue;
      for (final i in items(d.id)) {
        if (i.deleted || i.archived) continue;
        final p = i.fields['person'] ?? '';
        if (p.isEmpty) continue;
        final was = out[p];
        if (was == null || was.updatedAt.compareTo(i.updatedAt) < 0) {
          out[p] = i;
        }
      }
    }
    return out;
  }

  /// Sets a person's pledge month table, on the plan's pledge list (made
  /// with the first pledge).
  Future<void> savePledge(String plan, String person, String schedule) async {
    final was = pledges(plan)[person];
    final list =
        was?.listId ??
        docs(
          'groupPlanPledge',
          archived: true,
        ).where((d) => d.fields['plan'] == plan).firstOrNull?.id ??
        await writeList('groupPlanPledge', {'plan': plan});
    await saveItem(list, {'person': person, 'schedule': schedule}, was: was);
  }

  /// Ticks an account's month Paid or not (R17), making its row the first
  /// time; [bill] is the expense it was added as, if any.
  Future<void> tickMonth(
    ListDoc account,
    String month, {
    required bool paid,
    String? bill,
  }) async {
    final was = [
      for (final i in items(account.id))
        if (!i.deleted && i.fields['month'] == month) i,
    ].firstOrNull;
    var id = was?.id;
    if (was == null || (bill != null && was.fields['bill'] != bill)) {
      id = await writeItem(
        account.id,
        {'month': month, 'bill': bill ?? was?.fields['bill'] ?? ''},
        id: was?.id,
        version: was?.version ?? 0,
      );
    }
    await writeTick(id!, paid);
    await load();
  }

  /// Polls and questions, closed ones too (Simpler groups).
  List<ListDoc> get polls => docs('groupPoll', archived: true);
  List<ListDoc> get questions => docs('groupQuestion', archived: true);

  // What a subclass gives.

  Future<List<ListDoc>> readDocs();
  Future<List<ListItem>> readItems(String listId);
  Future<List<ListCheck>> readChecks();
  Future<String> writeList(
    String kind,
    Map<String, String> fields, {
    String? id,
    int version = 0,
  });
  Future<void> writeArchive(String id, bool archived, int version);
  Future<void> writeDeleteList(String id, int version);
  Future<String> writeItem(
    String listId,
    Map<String, String> fields, {
    String? id,
    int version = 0,
  });
  Future<void> writeDeleteItem(String id, int version);
  Future<void> writeTick(String id, bool done);

  Future<void>? _loading;

  /// Reads everything again. Loads never overlap.
  Future<void> load() {
    final next = (_loading ?? Future<void>.value())
        .catchError((Object _) {})
        .then((_) => _read());
    _loading = next;
    return next;
  }

  Future<void> _read() async {
    if (_disposed) return;
    final docs = await readDocs();
    final items = <String, List<ListItem>>{
      for (final d in docs) d.id: await readItems(d.id),
    };
    final checks = [
      for (final c in await readChecks())
        if (c.conflict.groupId == groupId) c,
    ];
    if (_disposed) return;
    _docs = docs;
    _items = items;
    _checks = checks;
    _ready = true;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  // Operations. Each reloads, so the screens show what was written.

  Future<String> saveList(
    String kind,
    Map<String, String> fields, {
    ListDoc? was,
  }) async {
    final id = await writeList(
      kind,
      fields,
      id: was?.id,
      version: was?.version ?? 0,
    );
    await load();
    return id;
  }

  Future<void> archive(ListDoc d, bool archived) async {
    await writeArchive(d.id, archived, d.version);
    await load();
  }

  /// A list is archived before it's deleted; its items go with it.
  Future<void> deleteList(ListDoc d) async {
    var at = d;
    if (!d.archived) {
      await writeArchive(d.id, true, d.version);
      at = (await readDocs()).firstWhere((x) => x.id == d.id);
    }
    await writeDeleteList(at.id, at.version);
    await load();
  }

  Future<String> saveItem(
    String listId,
    Map<String, String> fields, {
    ListItem? was,
  }) async {
    final id = await writeItem(
      listId,
      fields,
      id: was?.id,
      version: was?.version ?? 0,
    );
    await load();
    return id;
  }

  Future<void> deleteItem(ListItem i) async {
    await writeDeleteItem(i.id, i.version);
    await load();
  }

  Future<void> tick(ListItem i, bool done) async {
    await writeTick(i.id, done);
    await load();
  }

  /// A task on the group's task list, which the first task makes.
  Future<String> saveTask(Map<String, String> fields, {GroupTask? was}) async {
    final list =
        taskList?.id ?? await writeList('groupTasks', const {'name': 'Tasks'});
    return saveItem(list, taskFields(fields), was: was?.item);
  }

  /// A note on the group's notes list, which the first note makes.
  Future<String> saveNote(Map<String, String> fields, {ListItem? was}) async {
    final list =
        notesList?.id ?? await writeList('groupNotes', const {'name': 'Notes'});
    return saveItem(list, noteFields(fields), was: was);
  }

  /// Marks a "things to get" item bought, with the bill it was added as.
  Future<void> bought(ListItem i, String bill) async {
    final fresh = item(i.id) ?? i;
    await writeItem(
      fresh.listId,
      thingFields({...fresh.fields, 'status': 'bought', 'bill': bill}),
      id: fresh.id,
      version: fresh.version,
    );
    await load();
  }
}

/// A real profile's group lists, on the lists tables. Group rows need sync;
/// the service's copy comes back through the same tables, and a group the
/// user left loses its rows at the next complete download.
class LocalGroupTools extends GroupToolsSource {
  LocalGroupTools(this.store, super.groupId) {
    _watch = store.db
        .watch(
          '''SELECT id,version||':'||change_no||':'||archived||':'||deleted||':'||sync AS t FROM list_doc WHERE owner_id=?1 AND group_id=?2
          UNION ALL SELECT id,version||':'||change_no||':'||done||':'||coalesce(done_at,'')||':'||archived||':'||deleted||':'||sync FROM list_item WHERE owner_id=?1 AND group_id=?2
          UNION ALL SELECT id,coalesce(resolved_at,'') FROM list_conflict WHERE owner_id=?1 AND group_id=?2''',
          parameters: [store.owner, groupId],
        )
        .map(jsonEncode)
        .distinct()
        .listen((_) => unawaited(load()), onError: (Object _) {});
  }
  final LocalStore store;
  late final StreamSubscription<String> _watch;

  @override
  bool get demo => false;

  @override
  void dispose() {
    unawaited(_watch.cancel());
    super.dispose();
  }

  @override
  Future<List<ListDoc>> readDocs() =>
      store.lists(groupId: groupId, archived: true);
  @override
  Future<List<ListItem>> readItems(String listId) => store.listItems(listId);
  @override
  Future<List<ListCheck>> readChecks() => store.listChecks();
  @override
  Future<String> writeList(
    String kind,
    Map<String, String> fields, {
    String? id,
    int version = 0,
  }) => store.putList(
    kind: kind,
    fields: fields,
    id: id,
    expectedVersion: version,
    groupId: groupId,
  );
  @override
  Future<void> writeArchive(String id, bool archived, int version) =>
      store.archiveList(id, archived: archived, expectedVersion: version);
  @override
  Future<void> writeDeleteList(String id, int version) =>
      store.deleteList(id, expectedVersion: version);
  @override
  Future<String> writeItem(
    String listId,
    Map<String, String> fields, {
    String? id,
    int version = 0,
  }) => store.putItem(
    listId: listId,
    fields: fields,
    id: id,
    expectedVersion: version,
  );
  @override
  Future<void> writeDeleteItem(String id, int version) =>
      store.deleteItem(id, expectedVersion: version);
  @override
  Future<void> writeTick(String id, bool done) => store.tick(id, done);
}

/// The demo's group lists, and the widget tests': kept in memory with the
/// same version checks, so the screens behave as they do on a profile.
class MemoryGroupTools extends GroupToolsSource {
  MemoryGroupTools(super.groupId, {this.actor});

  /// Who the rows say made them.
  final String? actor;
  final _rows = <String, ListDoc>{};
  final _lines = <String, ListItem>{};
  var _clock = 0;
  final _start = DateTime.now().millisecondsSinceEpoch;

  String _now() => DateTime.fromMillisecondsSinceEpoch(
    _start + _clock++,
    isUtc: true,
  ).toIso8601String();

  @override
  bool get demo => true;

  /// Adds a row as it would come from the group, made by [by].
  String seedList(
    String kind,
    Map<String, String> fields, {
    String? by,
    String? id,
  }) {
    id ??= newLocalId();
    final at = _now();
    _rows[id] = ListDoc(
      id: id,
      scope: 'group',
      groupId: groupId,
      kind: kind,
      version: 1,
      changeNo: 1,
      fields: Map.unmodifiable(fields),
      archived: false,
      deleted: false,
      createdBy: by ?? actor,
      createdAt: at,
      updatedBy: by ?? actor,
      updatedAt: at,
      sync: 'synced',
    );
    return id;
  }

  String seedItem(
    String listId,
    Map<String, String> fields, {
    String? by,
    bool done = false,
    String? doneAt,
  }) {
    final id = newLocalId(), at = _now();
    _lines[id] = ListItem(
      id: id,
      listId: listId,
      scope: 'group',
      groupId: groupId,
      kind: _rows[listId]!.kind,
      version: 1,
      changeNo: 1,
      fields: Map.unmodifiable(fields),
      done: done,
      doneBy: done ? by ?? actor : null,
      doneAt: done ? doneAt ?? at : null,
      archived: false,
      deleted: false,
      createdBy: by ?? actor,
      createdAt: at,
      updatedBy: by ?? actor,
      updatedAt: doneAt ?? at,
      sync: 'synced',
    );
    return id;
  }

  Never _moved() => throw const LocalRuleException(
    'This changed since you opened it. Open it again to see the latest.',
  );
  Never _gone() =>
      throw const LocalRuleException('This was deleted, so nothing changed.');

  ListDoc _with(
    ListDoc d, {
    Map<String, String>? fields,
    bool? archived,
    bool? deleted,
  }) => ListDoc(
    id: d.id,
    scope: d.scope,
    groupId: d.groupId,
    kind: d.kind,
    version: d.version + 1,
    changeNo: d.changeNo + 1,
    fields: Map.unmodifiable(fields ?? d.fields),
    archived: archived ?? d.archived,
    deleted: deleted ?? d.deleted,
    createdBy: d.createdBy,
    createdAt: d.createdAt,
    updatedBy: actor,
    updatedAt: _now(),
    sync: 'synced',
  );

  ListItem _itemWith(
    ListItem i, {
    Map<String, String>? fields,
    bool? done,
    bool? deleted,
  }) {
    final ticked = done != null, at = _now();
    return ListItem(
      id: i.id,
      listId: i.listId,
      scope: i.scope,
      groupId: i.groupId,
      kind: i.kind,
      version: ticked ? i.version : i.version + 1,
      changeNo: i.changeNo + 1,
      fields: Map.unmodifiable(fields ?? i.fields),
      done: done ?? i.done,
      doneBy: ticked ? actor : i.doneBy,
      doneAt: ticked ? at : i.doneAt,
      archived: i.archived,
      deleted: deleted ?? i.deleted,
      createdBy: i.createdBy,
      createdAt: i.createdAt,
      updatedBy: ticked ? i.updatedBy : actor,
      updatedAt: ticked ? i.updatedAt : at,
      sync: 'synced',
    );
  }

  /// What the server writes around a poll or question (Simpler groups): a
  /// change row, and a new round when an edit changes what a vote means.
  void _changeRow(
    ListDoc l,
    String what, {
    String about = '',
    String before = '',
    String after = '',
  }) {
    seedItem(l.id, {
      if (l.kind == 'groupPoll') ...{
        'type': 'change',
        'name': '',
        'option': about,
        'round': '',
        'what': what,
        'before': before,
        'after': after,
        'position': '',
        'files': '',
      } else ...{
        'type': 'change',
        'text': '',
        'about': about,
        'what': what,
        'before': before,
        'after': after,
        'files': '',
      },
    });
  }

  bool _votesNow(ListDoc l) => _lines.values.any(
    (i) =>
        i.listId == l.id &&
        !i.deleted &&
        i.fields['type'] == 'vote' &&
        i.fields['round'] == l.fields['round'],
  );

  void _nextRound(String id) {
    final l = _rows[id]!;
    final n = (int.tryParse(l.fields['round'] ?? '') ?? 1) + 1;
    _rows[id] = ListDoc(
      id: l.id,
      scope: l.scope,
      groupId: l.groupId,
      kind: l.kind,
      version: l.version,
      changeNo: l.changeNo + 1,
      fields: Map.unmodifiable({...l.fields, 'round': '$n'}),
      archived: l.archived,
      deleted: l.deleted,
      createdBy: l.createdBy,
      createdAt: l.createdAt,
      updatedBy: l.updatedBy,
      updatedAt: l.updatedAt,
      sync: l.sync,
    );
  }

  @override
  Future<List<ListDoc>> readDocs() async => [
    for (final d in _rows.values)
      if (!d.deleted) d,
  ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  @override
  Future<List<ListItem>> readItems(String listId) async => [
    for (final i in _lines.values)
      if (i.listId == listId && !i.deleted) i,
  ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  @override
  Future<List<ListCheck>> readChecks() async => const [];

  @override
  Future<String> writeList(
    String kind,
    Map<String, String> fields, {
    String? id,
    int version = 0,
  }) async {
    final polls = kind == 'groupPoll' || kind == 'groupQuestion';
    if (version == 0) {
      var made = seedList(kind, {
        ...fields,
        if (kind == 'groupPoll') 'round': '1',
      });
      if (id != null) {
        final removed = _rows.remove(made)!;
        _rows[id] = _with(removed);
        made = id;
      }
      if (polls) {
        _changeRow(_rows[made]!, kind == 'groupPoll' ? 'started' : 'asked');
      }
      return made;
    }
    final d = _rows[id];
    if (d == null || d.deleted) _gone();
    if (d.version != version) _moved();
    var next = fields;
    if (kind == 'groupPoll') {
      var round = int.tryParse(d.fields['round'] ?? '') ?? 1;
      if (_votesNow(d) &&
          (d.fields['multi'] != fields['multi'] ||
              d.fields['shown'] != fields['shown'])) {
        round++;
      }
      next = {...fields, 'round': '$round'};
    }
    _rows[d.id] = _with(d, fields: next);
    if (polls) {
      for (final (key, what) in const [
        ('name', 'question'),
        ('details', 'details'),
        ('multi', 'choices'),
        ('shown', 'shown'),
        ('closes', 'closes'),
        ('answer', 'answer'),
      ]) {
        if (next.containsKey(key) && d.fields[key] != next[key]) {
          _changeRow(
            _rows[d.id]!,
            what,
            about: key == 'answer' ? next[key]! : '',
            before: d.fields[key] ?? '',
            after: next[key]!,
          );
        }
      }
    }
    return d.id;
  }

  @override
  Future<void> writeArchive(String id, bool archived, int version) async {
    final d = _rows[id];
    if (d == null || d.deleted) _gone();
    if (d.version != version) _moved();
    _rows[id] = _with(d, archived: archived);
    if ((d.kind == 'groupPoll' || d.kind == 'groupQuestion') &&
        d.archived != archived) {
      _changeRow(
        _rows[id]!,
        !archived
            ? 'reopened'
            : d.kind == 'groupPoll'
            ? 'closed'
            : 'answered',
      );
    }
  }

  @override
  Future<void> writeDeleteList(String id, int version) async {
    final d = _rows[id];
    if (d == null || d.deleted) _gone();
    if (d.version != version) _moved();
    if (!d.archived) {
      throw const LocalRuleException('Archive this list before deleting it.');
    }
    _rows[id] = _with(d, deleted: true);
    for (final i in _lines.values.where((i) => i.listId == id).toList()) {
      _lines[i.id] = _itemWith(i, deleted: true);
    }
  }

  @override
  Future<String> writeItem(
    String listId,
    Map<String, String> fields, {
    String? id,
    int version = 0,
  }) async {
    final list = _rows[listId];
    if (list == null || list.deleted) _gone();
    if (list.archived) _moved();
    final was = id == null ? null : _lines[id];
    final made = version == 0
        ? seedItem(listId, fields)
        : () {
            final i = was;
            if (i == null || i.deleted) _gone();
            if (i.version != version) _moved();
            _lines[i.id] = _itemWith(i, fields: fields);
            return i.id;
          }();
    _afterItem(list, made, was, fields);
    return made;
  }

  /// An option changed once people voted, or a reply was edited: history,
  /// and the round moves if anyone voted in it (the server does the same).
  void _afterItem(
    ListDoc list,
    String id,
    ListItem? was,
    Map<String, String>? fields,
  ) {
    final type = fields?['type'] ?? was?.fields['type'];
    if (list.kind == 'groupPoll' && type == 'option') {
      final anyVote = _lines.values.any(
        (x) => x.listId == list.id && !x.deleted && x.fields['type'] == 'vote',
      );
      final before = was == null || was.deleted ? '' : was.fields['name'] ?? '';
      final after = fields?['name'] ?? '';
      if (anyVote && before != after) {
        _changeRow(list, 'options', about: id, before: before, after: after);
        if (_votesNow(_rows[list.id]!)) _nextRound(list.id);
      }
    } else if (list.kind == 'groupQuestion' &&
        type == 'reply' &&
        was != null &&
        !was.deleted) {
      if (fields == null) {
        _changeRow(
          list,
          'deleted',
          about: id,
          before: was.fields['text'] ?? '',
        );
      } else if (was.fields['text'] != fields['text']) {
        _changeRow(
          list,
          'reply',
          about: id,
          before: was.fields['text'] ?? '',
          after: fields['text'] ?? '',
        );
      }
    }
  }

  @override
  Future<void> writeDeleteItem(String id, int version) async {
    final i = _lines[id];
    if (i == null || i.deleted) return;
    if (i.version != version) _moved();
    _lines[id] = _itemWith(i, deleted: true);
    final list = _rows[i.listId];
    if (list != null) _afterItem(list, id, i, null);
  }

  @override
  Future<void> writeTick(String id, bool done) async {
    final i = _lines[id];
    if (i == null || i.deleted) _gone();
    _lines[id] = _itemWith(i, done: done);
  }
}

/// A group's shopping lists in Life's shopping view: the same screens as
/// Groceries, reading and writing the group's `grocery` lists. Usual items
/// and price memory stay personal, so a group source has neither.
class GroupGroceries extends GroceriesSource {
  GroupGroceries(this.tools) {
    tools.addListener(_changed);
    unawaited(load());
  }
  final GroupToolsSource tools;

  void _changed() => unawaited(load());

  @override
  String? get groupId => tools.groupId;
  @override
  bool get demo => tools.demo;

  @override
  void dispose() {
    tools.removeListener(_changed);
    super.dispose();
  }

  @override
  Future<List<ListDoc>> readLists(String kind) async =>
      kind == 'grocery' ? tools.docs('grocery', archived: true) : const [];
  @override
  Future<List<ListItem>> readItems(String listId) async => tools.items(listId);
  @override
  Future<List<ListCheck>> readChecks() async => [
    for (final c in tools.checks)
      if (c.conflict.kind == 'grocery') c,
  ];
  @override
  Future<String> writeList(
    String kind,
    Map<String, String> fields, {
    String? id,
    int version = 0,
  }) => tools.saveList(
    kind,
    fields,
    was: id == null || version == 0 ? null : tools.doc(id),
  );
  @override
  Future<void> writeArchive(String id, bool archived, int version) async {
    await tools.writeArchive(id, archived, version);
    await tools.load();
  }

  @override
  Future<void> writeDeleteList(String id, int version) async {
    await tools.writeDeleteList(id, version);
    await tools.load();
  }

  @override
  Future<String> writeItem(
    String listId,
    Map<String, String> fields, {
    String? id,
    int version = 0,
  }) async {
    final made = await tools.writeItem(
      listId,
      fields,
      id: id,
      version: version,
    );
    await tools.load();
    return made;
  }

  @override
  Future<void> writeDeleteItem(String id, int version) async {
    await tools.writeDeleteItem(id, version);
    await tools.load();
  }

  @override
  Future<void> writeTick(String id, bool done) async {
    await tools.writeTick(id, done);
    await tools.load();
  }
}

/// A group's tool rows for its History (0.8): an item bought, a task
/// finished, a plan started. Lists keep no history of every change, so each
/// is one row from the item's current state, on the day of its last change.
List<HistoryRow> toolHistoryRows(
  GroupToolsSource tools,
  SharedGroup g,
  String? me,
) {
  final byUser = {
    for (final p in g.people.entries)
      if (p.value['user'] != null) p.value['user']: p.key,
  };
  String who(String? user) {
    final p = byUser[user];
    return p == null ? 'Someone' : personLabel(g, p, me);
  }

  return [
    for (final l in tools.things)
      for (final i in l.bought)
        HistoryRow(
          id: 'bought:${i.id}',
          kind: HistoryKind.tools,
          title: '${who(i.updatedBy)} bought ${i.title}',
          actor: byUser[i.updatedBy],
          date: civilDayOf(i.updatedAt),
          at: i.updatedAt,
          bill: g.bills.containsKey(i.fields['bill']) ? i.fields['bill'] : null,
        ),
    for (final t in tools.tasks)
      if (t.done)
        HistoryRow(
          id: 'task:${t.id}',
          kind: HistoryKind.tools,
          title: '${who(t.item.doneBy)} finished ${t.title}',
          actor: byUser[t.item.doneBy],
          date: civilDayOf(t.item.doneAt ?? t.item.updatedAt),
          at: t.item.doneAt ?? t.item.updatedAt,
        ),
    for (final d in tools.docs('groupPlan', archived: true))
      HistoryRow(
        id: 'plan:${d.id}',
        kind: HistoryKind.tools,
        title: '${who(d.createdBy)} started the plan ${d.title}',
        actor: byUser[d.createdBy],
        date: civilDayOf(d.createdAt),
        at: d.createdAt,
      ),
    // Polls & Questions: started, closed, asked and answered, from the rows
    // the server writes for each.
    for (final d in [...tools.polls, ...tools.questions])
      for (final c in tools.items(d.id))
        if (c.fields['type'] == 'change' &&
            const {
              'started',
              'closed',
              'asked',
              'answered',
            }.contains(c.fields['what']))
          HistoryRow(
            id: 'poll:${c.id}',
            kind: HistoryKind.tools,
            title: switch (c.fields['what']) {
              'started' => '${who(c.createdBy)} started a poll: ${d.title}',
              'closed' => '${who(c.createdBy)} closed the poll ${d.title}',
              'asked' => '${who(c.createdBy)} asked: ${d.title}',
              _ => '${who(c.createdBy)} marked answered: ${d.title}',
            },
            date: civilDayOf(c.createdAt),
            at: c.createdAt,
            actor: byUser[c.createdBy],
          ),
  ];
}

/// One of my group tasks with a due date, for Life (0.8).
class GroupTaskDue {
  const GroupTaskDue({
    required this.id,
    required this.groupId,
    required this.group,
    required this.title,
    required this.due,
    required this.version,
  });
  final String id, groupId, group, title, due;
  final int version;
}

/// My open group tasks with a due date, across every group I'm active in:
/// what Life's Calendar and reminders show under Group tasks. Read from the
/// lists tables and the groups' own copies, so it works without the Groups
/// screen open.
class GroupTaskDues extends ChangeNotifier {
  GroupTaskDues(this.store, this.actor) {
    _watch = store.db
        .watch(
          '''SELECT id,version||':'||done||':'||deleted||':'||archived AS t FROM list_item WHERE owner_id=?1 AND kind='groupTasks'
          UNION ALL SELECT group_id,version FROM shared_snapshot_cache''',
          parameters: [store.owner],
        )
        .map(jsonEncode)
        .distinct()
        .listen((_) => unawaited(load()), onError: (Object _) {});
  }
  final LocalStore store;

  /// The signed-in account, or null on a profile that doesn't sync.
  final String? Function() actor;
  late final StreamSubscription<String> _watch;
  bool _disposed = false;
  List<GroupTaskDue> dues = const [];
  bool get any => dues.isNotEmpty;

  Future<void> load() async {
    final user = actor();
    if (user == null || _disposed) return;
    try {
      final me = <String, (String, String)>{};
      for (final r in await store.db.getAll(
        'SELECT document FROM shared_snapshot_cache WHERE owner_id=?',
        [user],
      )) {
        final g = SharedGroup(object(jsonDecode(r['document'] as String)));
        final p = g.participant(user);
        if (p != null && g.active(p) && !g.archived) me[g.id] = (p, g.name);
      }
      final next = <GroupTaskDue>[];
      for (final r in await store.db.getAll(
        "SELECT * FROM list_item WHERE owner_id=? AND kind='groupTasks' AND scope='group' AND deleted=0 AND archived=0 AND done=0",
        [store.owner],
      )) {
        final i = ListItem.row(r);
        final g = me[i.groupId];
        final due = i.fields['due'] ?? '';
        if (g == null || due.isEmpty || i.fields['assignee'] != g.$1) continue;
        next.add(
          GroupTaskDue(
            id: i.id,
            groupId: i.groupId!,
            group: g.$2,
            title: i.title,
            due: due,
            version: i.version,
          ),
        );
      }
      if (_disposed) return;
      dues = next;
      notifyListeners();
    } catch (_) {
      // The Calendar keeps what it had; the next change reads again.
    }
  }

  /// As reminder sources: an all-day item on the due day, under the Group
  /// tasks type, which is off until turned on.
  List<AgendaItem> agenda(String from, String through) => [
    for (final d in dues)
      if (d.due.compareTo(from) >= 0 && d.due.compareTo(through) <= 0)
        AgendaItem(
          'group-task:${d.id}',
          d.id,
          'Group tasks',
          '${d.title} · ${d.group}',
          d.due,
          'All day',
          d.version,
          sourceGeneration: 'group-task:${d.id}:${d.due}:${d.version}',
        ),
  ];

  /// Stops watching before the profile's database closes. A load already
  /// running keeps what it had if the close cuts it off.
  Future<void> close() async {
    _disposed = true;
    await _watch.cancel();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_watch.cancel());
    super.dispose();
  }
}

/// I have group tasks with a due date: the Calendar's Group tasks switch and
/// the reminder type show only then (0.8).
bool groupTasksShown(PrototypeSession session) =>
    session is LocalSession && session.groupTasks.any;

/// Calendar's Group tasks source: while I have any, unless turned off in
/// Life preferences (`calendarOff`, kept out of `life:view` for 0.7).
bool groupTasksOnCalendar(PrototypeSession session) =>
    groupTasksShown(session) && !session.calendarOff.contains('groupTasks');
