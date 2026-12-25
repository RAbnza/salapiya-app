import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../app/tour_sample.dart' show TourSample, sampleGroceries;
import '../local/finance_domain.dart'
    show LocalRuleException, civilToday, newLocalId;
import '../local/local_runtime.dart' show LocalSession;
import '../local/local_store.dart';
import '../prototype/scenarios.dart';
import 'groceries_data.dart';

/// How a new list starts (New list's "Start with").
enum StartWith { nothing, usual, past }

/// What Groceries reads and writes, for a real profile or the demo. Every
/// write goes through the lists kind (rule R1): a version check on edits, a
/// tick that always applies, nothing posted as money. The screens only call
/// the operations at the bottom; each subclass gives the six writes and a
/// load.
abstract class GroceriesSource extends ChangeNotifier {
  List<GroceryList> _lists = const [];
  ListDoc? _usualDoc, _foodDoc;
  List<ListItem> _usual = const [], _foods = const [];
  List<ListCheck> _checks = const [], _mealChecks = const [];
  bool _ready = false;
  bool _disposed = false;
  int _loads = 0;

  /// Counts finished loads, so Meals (which reads the same tables through
  /// this source) reloads only when the lists did, not when a screen's
  /// choosing changed.
  int get loads => _loads;

  /// The demo: nothing is kept past this session.
  bool get demo;

  /// A group's shopping lists (Groups as a shared space), or null for mine.
  /// A group's source has no usual items and remembers no prices: both stay
  /// personal.
  String? get groupId => null;
  bool get ready => _ready;

  /// Every grocery list that isn't deleted, archived ones too.
  List<GroceryList> get lists => _lists;
  List<ListItem> get usual => _usual;
  List<ListItem> get foods => _foods;

  /// Refused changes to a grocery list, usual items or the catalog.
  List<ListCheck> get checks => _checks;

  /// Refused changes to Meals' lists (recipes, plans, the food log) and the
  /// catalog, which Meals shares: what Meals' notice counts.
  List<ListCheck> get mealChecks => _mealChecks;

  /// Groceries holds something: a list, or a usual item (What to show).
  bool get inUse => _lists.isNotEmpty || _usual.isNotEmpty;

  GroceryList? list(String id) => _lists.where((l) => l.id == id).firstOrNull;
  List<GroceryList> get open => openLists(_lists);
  List<GroceryList> get done => doneLists(_lists);
  GroceryList? get next => nextTrip(_lists);

  /// The list Next trip shows: [picked] (the session's `groceryNext`) while
  /// it's still open, else the next trip.
  GroceryList? shownFor(String? picked) {
    final l = picked == null ? null : list(picked);
    return l != null && !l.done && !l.archived ? l : next;
  }

  bool _editingLists = false;

  /// Whether Your lists is in Edit lists (a wide table).
  bool get editingLists => _editingLists;

  void setEditingLists(bool on) {
    _editingLists = on;
    notifyListeners();
  }

  // Choosing several items, and Edit items: what the screens are doing,
  // kept here so a list's menu and its rows agree.

  Set<String>? _selected;
  String? _selecting;

  /// The items chosen on the list being chosen from (Select items, or a long
  /// press); empty otherwise.
  Set<String> get selected => _selected ?? const {};

  /// Whether several items are being chosen on [listId].
  bool selectingIn(String listId) => _selected != null && _selecting == listId;

  void startSelecting(String listId, [String? id]) {
    _selecting = listId;
    _selected = {?id};
    notifyListeners();
  }

  void toggleSelected(String id) {
    final now = {...?_selected};
    now.contains(id) ? now.remove(id) : now.add(id);
    _selected = now;
    notifyListeners();
  }

  void stopSelecting() {
    _selected = null;
    notifyListeners();
  }

  String? _editing;

  /// The list in Edit items (a wide table), or null.
  String? get editing => _editing;

  void setEditing(String? listId) {
    _editing = listId;
    _selected = null;
    notifyListeners();
  }

  // What a subclass gives.

  Future<List<ListDoc>> readLists(String kind);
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

  /// Reads everything again. Loads never overlap; a load asked for while one
  /// runs follows it.
  Future<void> load() {
    final next = (_loading ?? Future<void>.value())
        .catchError((Object _) {})
        .then((_) => _read());
    _loading = next;
    return next;
  }

  Future<void> _read() async {
    if (_disposed) return;
    final groceries = <GroceryList>[];
    for (final doc in await readLists('grocery')) {
      groceries.add(GroceryList(doc, await readItems(doc.id)));
    }
    final usualDoc = (await readLists('usual')).firstOrNull;
    final foodDoc = (await readLists('food')).firstOrNull;
    final usual = usualDoc == null
        ? const <ListItem>[]
        : [
            for (final i in await readItems(usualDoc.id))
              if (!i.archived) i,
          ];
    final foods = foodDoc == null
        ? const <ListItem>[]
        : await readItems(foodDoc.id);
    final all = await readChecks();
    final checks = [
      for (final c in all)
        if (const {'grocery', 'usual', 'food'}.contains(c.conflict.kind)) c,
    ];
    final mealChecks = [
      for (final c in all)
        if (const {
          'food',
          'dish',
          'mealPlan',
          'foodLog',
        }.contains(c.conflict.kind))
          c,
    ];
    if (_disposed) return;
    _lists = groceries;
    _usualDoc = usualDoc;
    _foodDoc = foodDoc;
    _usual = usual;
    _foods = foods;
    _checks = checks;
    _mealChecks = mealChecks;
    _ready = true;
    _loads++;
    notifyListeners();
  }

  /// Stops reading before the profile's database closes: no load starts
  /// after this, and one already running finishes first, so its read isn't
  /// cut off by the close.
  Future<void> close() async {
    _disposed = true;
    await (_loading ?? Future<void>.value()).catchError((Object _) {});
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  // Operations.

  /// A new list, started from nothing, my usual items or a past list. Its
  /// id.
  Future<String> newList({
    required String name,
    String store = '',
    String date = '',
    StartWith startWith = StartWith.nothing,
    GroceryList? past,
  }) async {
    final id = await writeList(
      'grocery',
      groceryListFields(name: cleanName(name), store: store.trim(), date: date),
    );
    final copied = switch (startWith) {
      StartWith.nothing => const <ListItem>[],
      StartWith.usual => _usual,
      StartWith.past => past?.items ?? const <ListItem>[],
    };
    for (final i in copied) {
      await writeItem(id, itemFields('grocery', i.fields));
    }
    await load();
    return id;
  }

  /// A new open list with [from]'s items, none ticked.
  Future<String> copyList(GroceryList from) => newList(
    name: from.name,
    store: from.store,
    startWith: StartWith.past,
    past: from,
  );

  Future<void> editList(
    GroceryList l, {
    required String name,
    required String store,
    required String date,
    required String notes,
  }) async {
    await writeList(
      'grocery',
      {
        ...l.doc.fields,
        'name': cleanName(name),
        'store': store.trim(),
        'date': date,
        'notes': notes,
      },
      id: l.id,
      version: l.doc.version,
    );
    await load();
  }

  /// Edit lists: each list's new name, store, date and notes. A list that
  /// didn't change isn't written; everything reloads once at the end, even
  /// when one write is refused part-way.
  Future<void> editLists(
    Map<GroceryList, ({String name, String store, String date, String notes})>
    edits,
  ) async {
    try {
      for (final MapEntry(key: l, value: v) in edits.entries) {
        final fields = {
          ...l.doc.fields,
          'name': cleanName(v.name),
          'store': v.store.trim(),
          'date': v.date,
          'notes': v.notes,
        };
        if (mapEquals(fields, l.doc.fields)) continue;
        await writeList('grocery', fields, id: l.id, version: l.doc.version);
      }
    } finally {
      await load();
    }
  }

  /// Adds [name] to [l], with what price memory knows.
  Future<String> addItem(GroceryList l, String name) async {
    final fields = withMemory(
      itemFields('grocery', {'name': cleanName(name)}),
      priceMemory(_foods, name),
    );
    final id = await writeItem(l.id, fields);
    await load();
    return id;
  }

  /// Saves an item from its form. A price given is remembered in the Foods
  /// catalog with its unit and the list's store.
  Future<void> saveItem(
    GroceryList l,
    ListItem? item,
    Map<String, String> fields,
  ) async {
    final next = itemFields('grocery', {...?item?.fields, ...fields});
    // Stepping through items saves each one; an unchanged one isn't written.
    if (item != null && mapEquals(next, item.fields)) return;
    await writeItem(l.id, next, id: item?.id, version: item?.version ?? 0);
    await _remember(next, l.store);
    await load();
  }

  /// Several changes at once (Edit items, and the actions on a selection):
  /// [edits] by item, [deletes], and new items from [adds]. Each write still
  /// names its own version, so one refused item doesn't stop the rest
  /// reaching this device; what's refused comes back as the error. A price
  /// given is remembered as one item's is.
  Future<void> saveMany(
    GroceryList l, {
    Map<ListItem, Map<String, String>> edits = const {},
    List<ListItem> deletes = const [],
    List<Map<String, String>> adds = const [],
  }) async {
    Object? first;
    Future<void> each(Future<void> Function() write) async {
      try {
        await write();
      } catch (e) {
        first ??= e;
      }
    }

    try {
      for (final MapEntry(key: item, value: change) in edits.entries) {
        final next = itemFields('grocery', {...item.fields, ...change});
        if (mapEquals(next, item.fields)) continue;
        await each(() async {
          await writeItem(l.id, next, id: item.id, version: item.version);
          await _remember(next, l.store);
        });
      }
      for (final item in deletes) {
        await each(() => writeDeleteItem(item.id, item.version));
      }
      for (final fields in adds) {
        final next = itemFields('grocery', fields);
        await each(() async {
          await writeItem(l.id, next);
          await _remember(next, l.store);
        });
      }
    } finally {
      await load();
    }
    if (first != null) throw first!;
  }

  Future<void> deleteItem(ListItem item) async {
    await writeDeleteItem(item.id, item.version);
    await load();
  }

  /// Ticks or unticks: always applies, last tick wins.
  Future<void> tick(ListItem item, bool done) async {
    await writeTick(item.id, done);
    await load();
  }

  Future<void> addUsual(GroceryList l, List<ListItem> picked) async {
    for (final u in picked) {
      await writeItem(l.id, itemFields('grocery', u.fields));
    }
    await load();
  }

  /// Marks [l] done. With [moveLeft], what's still to get goes to a new open
  /// list with the same name and store; its id.
  Future<String?> doneShopping(GroceryList l, {bool moveLeft = false}) async {
    final left = l.toGet;
    String? moved;
    if (moveLeft && left.isNotEmpty) {
      moved = await writeList(
        'grocery',
        groceryListFields(name: l.name, store: l.store),
      );
      for (final i in left) {
        await writeItem(moved, itemFields('grocery', i.fields));
        await writeDeleteItem(i.id, i.version);
      }
    }
    final now = await _fresh(l.id);
    await writeList(
      'grocery',
      {...now.fields, 'status': 'done'},
      id: now.id,
      version: now.version,
    );
    await load();
    return moved;
  }

  /// Back to open, for a trip marked done by mistake.
  Future<void> reopen(GroceryList l) async {
    await writeList(
      'grocery',
      {...l.doc.fields, 'status': 'open'},
      id: l.id,
      version: l.doc.version,
    );
    await load();
  }

  /// Links the expense Log this trip saved (its record id).
  Future<void> linkExpense(String listId, String recordId) async {
    final now = await _fresh(listId);
    await writeList(
      'grocery',
      {...now.fields, 'source': recordId},
      id: now.id,
      version: now.version,
    );
    await load();
  }

  Future<void> archive(GroceryList l, bool archived) async {
    await writeArchive(l.id, archived, l.doc.version);
    await load();
  }

  /// Archived lists only: a list is archived before it's deleted.
  Future<void> delete(GroceryList l) async {
    await writeDeleteList(l.id, l.doc.version);
    await load();
  }

  /// Add to groceries: [name] onto the list Next trip shows ([picked], else
  /// the next trip), or onto a new list called Groceries when none is open.
  /// The list's name.
  Future<String> addToGroceries(String name, {String? picked}) async {
    final trip = shownFor(picked);
    if (trip != null) {
      await addItem(trip, name);
      return trip.name;
    }
    final id = await newList(name: 'Groceries');
    await addItem(list(id)!, name);
    return 'Groceries';
  }

  /// Saves a usual item; the list is made the first time.
  Future<void> saveUsual(ListItem? item, Map<String, String> fields) async {
    final doc =
        _usualDoc ??
        await _single('usual', const {'name': 'Usual items'}, (d) {
          _usualDoc = d;
        });
    final next = itemFields('usual', {...?item?.fields, ...fields});
    if (item != null && mapEquals(next, item.fields)) return;
    await writeItem(doc.id, next, id: item?.id, version: item?.version ?? 0);
    await load();
  }

  Future<void> deleteUsual(ListItem item) async {
    await writeDeleteItem(item.id, item.version);
    await load();
  }

  /// Saves a food in the catalog (Meals' numbers, or a new name an
  /// ingredient needs); the catalog is made the first time. Its id.
  Future<String> saveFood(ListItem? food, Map<String, String> fields) async {
    final doc =
        _foodDoc ??
        await _single('food', const {'name': 'Foods'}, (d) => _foodDoc = d);
    if (food != null && mapEquals(food.fields, fields)) return food.id;
    final id = await writeItem(
      doc.id,
      fields,
      id: food?.id,
      version: food?.version ?? 0,
    );
    await load();
    return id;
  }

  Future<ListDoc> _fresh(String id) async =>
      (await readLists('grocery')).firstWhere((d) => d.id == id);

  Future<ListDoc> _single(
    String kind,
    Map<String, String> fields,
    void Function(ListDoc) keep,
  ) async {
    final had = (await readLists(kind)).firstOrNull;
    if (had != null) {
      keep(had);
      return had;
    }
    final id = await writeList(kind, fields);
    final made = (await readLists(kind)).firstWhere((d) => d.id == id);
    keep(made);
    return made;
  }

  /// Price memory: the catalog keeps the last price, the unit it's per and
  /// the store. Nothing is written without a price.
  Future<void> _remember(Map<String, String> item, String store) async {
    if (groupId != null) return;
    if ((item['price'] ?? '').isEmpty ||
        cleanName(item['name'] ?? '').isEmpty) {
      return;
    }
    final doc =
        _foodDoc ??
        await _single('food', const {'name': 'Foods'}, (d) => _foodDoc = d);
    // Read afresh: several items can be remembered before the next load.
    final had = foodNamed(await readItems(doc.id), item['name']!);
    final next = foodFields(item, store, was: had?.fields);
    if (had != null && mapEquals(had.fields, next)) return;
    await writeItem(doc.id, next, id: had?.id, version: had?.version ?? 0);
  }
}

/// A real profile's groceries, on the lists tables. A profile that doesn't
/// sync keeps them on the device; a connected one queues them for the
/// service, and the service's copy comes back through the same tables.
class LocalGroceries extends GroceriesSource {
  LocalGroceries(this.store) {
    _watch = store.db
        .watch(
          '''SELECT id,version||':'||change_no||':'||archived||':'||deleted||':'||sync AS t FROM list_doc WHERE owner_id=?1
          UNION ALL SELECT id,version||':'||change_no||':'||done||':'||coalesce(done_at,'')||':'||archived||':'||deleted||':'||sync FROM list_item WHERE owner_id=?1
          UNION ALL SELECT id,coalesce(resolved_at,'') FROM list_conflict WHERE owner_id=?1''',
          parameters: [store.owner],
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
  Future<void> close() async {
    await _watch.cancel();
    await super.close();
  }

  @override
  void dispose() {
    unawaited(_watch.cancel());
    super.dispose();
  }

  @override
  Future<List<ListDoc>> readLists(String kind) =>
      store.lists(kind: kind, archived: true);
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

/// The demo's groceries, and the widget tests': kept in memory with the
/// same version checks, so the screens behave as they do on a profile.
class MemoryGroceries extends GroceriesSource {
  MemoryGroceries();

  /// A sample dated around [today]: a trip tomorrow half in the cart, a list
  /// with no date or prices yet, last week's done trip and usual items.
  factory MemoryGroceries.sample([String? today]) {
    final m = MemoryGroceries();
    final day = today ?? civilToday();
    String shift(int days) {
      final d = DateTime.parse(day).add(Duration(days: days));
      return '${d.year.toString().padLeft(4, '0')}-'
          '${d.month.toString().padLeft(2, '0')}-'
          '${d.day.toString().padLeft(2, '0')}';
    }

    Map<String, String> item(
      String name, {
      String amount = '',
      String unit = '',
      String aisle = '',
      String price = '',
    }) => itemFields('grocery', {
      'name': name,
      'amount': amount,
      'unit': unit,
      'aisle': aisle,
      'price': price,
    });
    final weekly = m._addList(
      'grocery',
      groceryListFields(name: 'Weekly groceries', store: 'SM', date: shift(1)),
    );
    for (final (fields, done) in [
      (
        item('Onions', amount: '1', unit: 'kg', aisle: 'produce', price: '120'),
        false,
      ),
      (
        item(
          'Garlic',
          amount: '250',
          unit: 'g',
          aisle: 'produce',
          price: '140',
        ),
        false,
      ),
      (
        item('Bananas', amount: '1', unit: 'kg', aisle: 'produce', price: '90'),
        true,
      ),
      (
        item(
          'Chicken thighs',
          amount: '1.5',
          unit: 'kg',
          aisle: 'meat',
          price: '220',
        ),
        false,
      ),
      (
        item('Eggs', amount: '1', unit: 'dozen', aisle: 'dairy', price: '95'),
        true,
      ),
      (
        item('Milk', amount: '2', unit: 'L', aisle: 'dairy', price: '105.50'),
        true,
      ),
      (
        item('Pandesal', amount: '10', unit: 'pc', aisle: 'bakery', price: '5'),
        false,
      ),
      (
        item('Rice', amount: '5', unit: 'kg', aisle: 'pantry', price: '56'),
        true,
      ),
      (item('Soy sauce', amount: '1', unit: 'pc', aisle: 'pantry'), false),
      (item('Dish soap', aisle: 'household', price: '89'), false),
    ]) {
      m._addItem(weekly, 'grocery', fields, done: done);
    }
    final party = m._addList(
      'grocery',
      groceryListFields(name: 'Party supplies'),
    );
    for (final name in ['Paper plates', 'Cups', 'Ice']) {
      m._addItem(party, 'grocery', item(name));
    }
    final last = m._addList(
      'grocery',
      groceryListFields(
        name: 'Last week',
        store: 'Puregold',
        date: shift(-6),
        status: 'done',
      ),
    );
    for (final fields in [
      item('Eggs', amount: '1', unit: 'dozen', aisle: 'dairy', price: '92'),
      item('Rice', amount: '5', unit: 'kg', aisle: 'pantry', price: '55'),
      item('Coffee', amount: '1', unit: 'pack', aisle: 'pantry', price: '210'),
    ]) {
      m._addItem(last, 'grocery', fields, done: true);
    }
    final usual = m._addList('usual', const {'name': 'Usual items'});
    for (final fields in [
      item('Eggs', amount: '1', unit: 'dozen', aisle: 'dairy', price: '95'),
      item('Rice', amount: '5', unit: 'kg', aisle: 'pantry', price: '56'),
      item('Milk', amount: '2', unit: 'L', aisle: 'dairy', price: '105.50'),
      item('Bread', aisle: 'bakery', price: '75'),
      item('Coffee', amount: '1', unit: 'pack', aisle: 'pantry', price: '210'),
    ]) {
      m._addItem(usual, 'usual', itemFields('usual', fields));
    }
    final foods = m._addList('food', const {'name': 'Foods'});
    m._addItem(
      foods,
      'food',
      foodFields(item('Eggs', unit: 'dozen', price: '95'), 'SM'),
    );
    m._addItem(
      foods,
      'food',
      foodFields(item('Chicken thighs', unit: 'kg', price: '220'), 'SM'),
    );
    m._addItem(
      foods,
      'food',
      foodFields(item('Rice', unit: 'kg', price: '56'), 'SM'),
    );
    unawaited(m.load());
    return m;
  }

  final _docs = <String, ListDoc>{};
  final _items = <String, ListItem>{};
  var _clock = 0;
  final _start = DateTime.now().millisecondsSinceEpoch;

  /// Rows made one after another sort in that order: a millisecond apart,
  /// always written to the millisecond, so the text sorts as the time does.
  String _now() => DateTime.fromMillisecondsSinceEpoch(
    _start + _clock++,
    isUtc: true,
  ).toIso8601String();

  @override
  bool get demo => true;

  String _addList(String kind, Map<String, String> fields, {String? id}) {
    final key = id ?? newLocalId();
    final at = _now();
    _docs[key] = ListDoc(
      id: key,
      scope: 'personal',
      groupId: null,
      kind: kind,
      version: 1,
      changeNo: 0,
      fields: Map.unmodifiable(fields),
      archived: false,
      deleted: false,
      createdBy: null,
      createdAt: at,
      updatedBy: null,
      updatedAt: at,
      sync: 'local',
    );
    return key;
  }

  String _addItem(
    String listId,
    String kind,
    Map<String, String> fields, {
    bool done = false,
    String? id,
  }) {
    final key = id ?? newLocalId();
    final at = _now();
    _items[key] = ListItem(
      id: key,
      listId: listId,
      scope: 'personal',
      groupId: null,
      kind: kind,
      version: 1,
      changeNo: 0,
      fields: Map.unmodifiable(fields),
      done: done,
      doneBy: null,
      doneAt: done ? at : null,
      archived: false,
      deleted: false,
      createdBy: null,
      createdAt: at,
      updatedBy: null,
      updatedAt: at,
      sync: 'local',
    );
    return key;
  }

  Never _moved() => throw const LocalRuleException(
    'This changed since you opened it. Open it again to see the latest.',
  );

  ListDoc _doc(String id) {
    final d = _docs[id];
    if (d == null || d.deleted) {
      throw const LocalRuleException('This was deleted, so nothing changed.');
    }
    return d;
  }

  ListDoc _docWith(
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
    updatedBy: d.updatedBy,
    updatedAt: _now(),
    sync: 'local',
  );

  ListItem _itemWith(
    ListItem i, {
    Map<String, String>? fields,
    bool? done,
    bool? deleted,
  }) {
    final ticked = done != null;
    final at = _now();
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
      doneBy: i.doneBy,
      doneAt: ticked ? at : i.doneAt,
      archived: i.archived,
      deleted: deleted ?? i.deleted,
      createdBy: i.createdBy,
      createdAt: i.createdAt,
      updatedBy: i.updatedBy,
      updatedAt: ticked ? i.updatedAt : at,
      sync: 'local',
    );
  }

  @override
  Future<List<ListDoc>> readLists(String kind) async => [
    for (final d in _docs.values)
      if (d.kind == kind && !d.deleted) d,
  ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  @override
  Future<List<ListItem>> readItems(String listId) async => [
    for (final i in _items.values)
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
    if (version == 0) return _addList(kind, fields, id: id);
    final d = _doc(id!);
    if (d.version != version) _moved();
    _docs[d.id] = _docWith(d, fields: fields);
    return d.id;
  }

  @override
  Future<void> writeArchive(String id, bool archived, int version) async {
    final d = _doc(id);
    if (d.version != version) _moved();
    _docs[id] = _docWith(d, archived: archived);
  }

  @override
  Future<void> writeDeleteList(String id, int version) async {
    final d = _doc(id);
    if (d.version != version) _moved();
    if (!d.archived) {
      throw const LocalRuleException('Archive this list before deleting it.');
    }
    _docs[id] = _docWith(d, deleted: true);
    for (final i in _items.values.where((i) => i.listId == id).toList()) {
      _items[i.id] = _itemWith(i, deleted: true);
    }
  }

  @override
  Future<String> writeItem(
    String listId,
    Map<String, String> fields, {
    String? id,
    int version = 0,
  }) async {
    final list = _doc(listId);
    if (version == 0) return _addItem(listId, list.kind, fields, id: id);
    final i = _items[id];
    if (i == null || i.deleted) {
      throw const LocalRuleException('This was deleted, so nothing changed.');
    }
    if (i.version != version) _moved();
    _items[i.id] = _itemWith(i, fields: fields);
    return i.id;
  }

  @override
  Future<void> writeDeleteItem(String id, int version) async {
    final i = _items[id];
    if (i == null || i.deleted) return;
    if (i.version != version) _moved();
    _items[id] = _itemWith(i, deleted: true);
  }

  @override
  Future<void> writeTick(String id, bool done) async {
    final i = _items[id];
    if (i == null || i.deleted) {
      throw const LocalRuleException('This was deleted, so nothing changed.');
    }
    _items[id] = _itemWith(i, done: done);
  }
}

final _demo = Expando<GroceriesSource>();

/// The session's groceries: the profile's lists, or the demo's sample; a
/// section tour's sample while it shows (1.0).
GroceriesSource groceriesOf(PrototypeSession session) => TourSample.on
    ? sampleGroceries
    : session is LocalSession
    ? session.groceries
    : _demo[session] ??= MemoryGroceries.sample();

/// Groceries holds something on a real profile, so its tab shows whatever
/// the switch says (What to show). The demo's sample doesn't count.
bool groceriesInUse(PrototypeSession session) =>
    session is LocalSession && session.groceries.inUse;

/// Life › Groceries shows: chosen in What to show (`groceries` in `show`)
/// or holding something. Unlike Money's topics, a profile that never chose
/// (`show` null) has it off, so nothing appears on one from before it.
bool groceriesShown(PrototypeSession session) =>
    (session.show?.contains('groceries') ?? false) || groceriesInUse(session);

/// Calendar's Groceries source: while Groceries shows, unless turned off in
/// Life preferences (`calendarOff`, kept out of `life:view` for 0.7).
bool groceriesOnCalendar(PrototypeSession session) =>
    groceriesShown(session) && !session.calendarOff.contains('groceries');
