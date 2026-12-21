import 'dart:async';

import 'package:flutter/foundation.dart';

import '../app/tour_sample.dart' show TourSample, sampleMeals;
import '../features/life/application/life_controller.dart' show AgendaItem;
import '../local/finance_domain.dart' show civilToday;
import '../local/local_runtime.dart' show LocalSession;
import '../local/local_store.dart';
import '../prototype/scenarios.dart';
import 'groceries_data.dart';
import 'groceries_source.dart';
import 'life_data.dart' show LifeRow;
import 'meals_math.dart';

/// A dish: its fields and its ingredients, in their order.
class Dish {
  Dish(this.doc, List<ListItem> items)
    : ingredients = [
        for (final i in items)
          if (!i.deleted && !i.archived) i,
      ]..sort(_byPosition);
  final ListDoc doc;
  final List<ListItem> ingredients;
  String get id => doc.id;
  String get name => doc.fields['name'] ?? 'Recipe';
  int get servings => int.tryParse(doc.fields['servings'] ?? '') ?? 1;
  String get steps => doc.fields['steps'] ?? '';
  String get notes => doc.fields['notes'] ?? '';
  List<String> get tags => [
    for (final t in (doc.fields['tags'] ?? '').split(','))
      if (t.isNotEmpty) t,
  ];
}

/// A meal prep plan: its dates, cook days and dishes.
class MealPlan {
  MealPlan(this.doc, List<ListItem> items)
    : dishes = [
        for (final i in items)
          if (!i.deleted && !i.archived) i,
      ]..sort(_byPosition);
  final ListDoc doc;
  final List<ListItem> dishes;
  String get id => doc.id;
  String get name => doc.fields['name'] ?? 'Meal prep';
  String get start => doc.fields['start'] ?? '';
  String get end => doc.fields['end'] ?? '';
  List<String> get cookDays => parseDays(doc.fields['cookDays'] ?? '');
  String get notes => doc.fields['notes'] ?? '';

  /// Whether [day] is inside the plan's dates.
  bool covers(String day) =>
      (start.isEmpty || day.compareTo(start) >= 0) &&
      (end.isEmpty || day.compareTo(end) <= 0);

  /// Every day the plan's dates take in, in order (empty without both).
  List<String> get days {
    if (start.isEmpty || end.isEmpty) return const [];
    final out = <String>[];
    var d = DateTime.parse(start);
    final last = DateTime.parse(end);
    while (!d.isAfter(last) && out.length < 62) {
      out.add(dayText(d));
      d = d.add(const Duration(days: 1));
    }
    return out;
  }
}

/// A month's food log (one list a month since Meals): its target and its
/// entries, each with its own day.
class FoodMonth {
  FoodMonth(this.doc, List<ListItem> items)
    : entries = [
        for (final i in items)
          if (!i.deleted && !i.archived) i,
      ];
  final ListDoc doc;
  final List<ListItem> entries;
  String get month => doc.fields['date'] ?? '';
}

int _byPosition(ListItem a, ListItem b) {
  final x = int.tryParse(a.fields['position'] ?? '') ?? 0;
  final y = int.tryParse(b.fields['position'] ?? '') ?? 0;
  return x != y ? x.compareTo(y) : a.createdAt.compareTo(b.createdAt);
}

String dayText(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// [day] moved by [days].
String shiftDay(String day, int days) =>
    dayText(DateTime.parse(day).add(Duration(days: days)));

/// The Monday of [day]'s week.
String weekStart(String day) {
  final d = DateTime.parse(day);
  return dayText(d.subtract(Duration(days: d.weekday - 1)));
}

/// A planned meal: a dish of a plan, in one slot on one day.
typedef PlannedMeal = ({MealPlan plan, ListItem item, Dish? dish, String meal});

/// What Meals reads and writes. It goes through Groceries' source, which
/// owns the lists tables for this profile (or the demo's memory), so a
/// write here is version-checked the same way and a change made elsewhere
/// reaches both. Nothing here is money (DOMAIN_RULES Lists §2).
class MealsSource extends ChangeNotifier {
  MealsSource(this.groceries) {
    groceries.addListener(_changed);
    if (groceries.ready) unawaited(load());
  }
  final GroceriesSource groceries;

  List<Dish> _dishes = const [];
  List<MealPlan> _plans = const [];
  List<FoodMonth> _months = const [];
  bool _ready = false, _disposed = false;
  int _seen = -1;

  bool get ready => _ready;
  bool get demo => groceries.demo;
  List<Dish> get dishes => _dishes;
  List<MealPlan> get plans => _plans;
  List<FoodMonth> get months => _months;

  /// The Foods catalog, shared with Groceries' price memory.
  List<ListItem> get foods => [
    for (final f in groceries.foods)
      if (!f.deleted && !f.archived) f,
  ]..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));

  /// Meals holds something: a dish, a plan or a food log entry. A catalog
  /// that price memory filled doesn't count.
  bool get inUse =>
      _dishes.isNotEmpty ||
      _plans.isNotEmpty ||
      _months.any((m) => m.entries.isNotEmpty);

  Dish? dish(String id) => _dishes.where((d) => d.id == id).firstOrNull;
  MealPlan? plan(String id) => _plans.where((p) => p.id == id).firstOrNull;
  ListItem? food(String id) =>
      groceries.foods.where((f) => f.id == id && !f.deleted).firstOrNull;

  /// An ingredient's food: by its reference, else by its name.
  ListItem? foodOf(Map<String, String> ingredient) {
    final ref = ingredient['food'] ?? '';
    return (ref.isEmpty ? null : food(ref)) ??
        foodNamed(groceries.foods, ingredient['name'] ?? '');
  }

  void _changed() {
    if (groceries.loads == _seen) return;
    _seen = groceries.loads;
    unawaited(load());
  }

  Future<void>? _loading;

  Future<void> load() {
    final next = (_loading ?? Future<void>.value())
        .catchError((Object _) {})
        .then((_) => _read());
    _loading = next;
    return next;
  }

  Future<void> _read() async {
    if (_disposed) return;
    final g = groceries;
    final dishes = [
      for (final d in await g.readLists('dish'))
        if (!d.archived) Dish(d, await g.readItems(d.id)),
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final plans = [
      for (final p in await g.readLists('mealPlan'))
        if (!p.archived) MealPlan(p, await g.readItems(p.id)),
    ]..sort((a, b) => b.start.compareTo(a.start));
    final months = [
      for (final m in await g.readLists('foodLog'))
        FoodMonth(m, await g.readItems(m.id)),
    ]..sort((a, b) => a.month.compareTo(b.month));
    if (_disposed) return;
    _dishes = dishes;
    _plans = plans;
    _months = months;
    _ready = true;
    notifyListeners();
  }

  /// Stops reading before the profile's database closes, letting a load
  /// that's already running finish (as Groceries' [GroceriesSource.close]).
  Future<void> close() async {
    _disposed = true;
    await (_loading ?? Future<void>.value()).catchError((Object _) {});
  }

  @override
  void dispose() {
    _disposed = true;
    groceries.removeListener(_changed);
    super.dispose();
  }

  // Reading.

  /// A dish's whole and per-serving nutrition, from the catalog as it is.
  ({Nutrition whole, Nutrition perServing}) nutritionOf(Dish d) =>
      dishNutrition(
        [
          for (final i in d.ingredients)
            (
              name: i.title,
              amount: i.fields['amount'] ?? '',
              unit: i.fields['unit'] ?? '',
              food: foodOf(i.fields)?.fields,
            ),
        ],
        d.servings,
        name: d.name,
      );

  /// One ingredient's nutrition.
  Nutrition ingredientNutrition(ListItem i) => partNutrition(
    i.title,
    foodOf(i.fields)?.fields,
    i.fields['amount'] ?? '',
    i.fields['unit'] ?? '',
  );

  FoodMonth? monthFor(String day) =>
      _months.where((m) => m.month == monthOf(day)).firstOrNull;

  /// [day]'s entries, by meal, then in the order logged.
  List<ListItem> entriesOn(String day) {
    final list = [
      for (final e in monthFor(day)?.entries ?? const <ListItem>[])
        if (e.fields['day'] == day) e,
    ];
    list.sort((a, b) {
      final m = mealKeys
          .indexOf(a.fields['meal'] ?? '')
          .compareTo(mealKeys.indexOf(b.fields['meal'] ?? ''));
      return m != 0 ? m : a.createdAt.compareTo(b.createdAt);
    });
    return list;
  }

  /// [day]'s figures added up, or null when nothing is logged.
  Nutrition? dayTotal(String day) {
    final e = entriesOn(day);
    if (e.isEmpty) return null;
    return Nutrition.sum([
      for (final x in e) entryNutrition(x.title, x.fields),
    ]);
  }

  /// The daily target in force on [day]: its month's, else the latest
  /// earlier month's. Each figure is null when none is set.
  Map<String, Exact?> targetOn(String day) {
    final month = monthOf(day);
    FoodMonth? source;
    for (final m in _months) {
      if (m.month.compareTo(month) > 0) break;
      if (_hasTarget(m.doc.fields)) source = m;
    }
    final f = source?.doc.fields ?? const <String, String>{};
    return {for (final k in figures) k: Exact.nutri(f[_targetKey(k)] ?? '')};
  }

  static String _targetKey(String figure) =>
      'target${figure[0].toUpperCase()}${figure.substring(1)}';

  static bool _hasTarget(Map<String, String> f) =>
      figures.any((k) => (f[_targetKey(k)] ?? '').isNotEmpty);

  /// The meals the plans put on [day], in meal order.
  List<PlannedMeal> plannedOn(String day) {
    final out = <PlannedMeal>[];
    for (final p in _plans) {
      for (final i in p.dishes) {
        for (final (d, meal) in parseMeals(i.fields['meals'] ?? '')) {
          if (d == day) {
            out.add((
              plan: p,
              item: i,
              dish: dish(i.fields['dish'] ?? ''),
              meal: meal,
            ));
          }
        }
      }
    }
    out.sort(
      (a, b) => mealKeys.indexOf(a.meal).compareTo(mealKeys.indexOf(b.meal)),
    );
    return out;
  }

  /// Planned meals on [day] not logged from their plan yet.
  List<PlannedMeal> toLogOn(String day) {
    final logged = entriesOn(day);
    return [
      for (final m in plannedOn(day))
        if (!logged.any(
          (e) =>
              e.fields['plan'] == m.plan.id &&
              e.fields['meal'] == m.meal &&
              e.fields['ref'] == (m.item.fields['dish'] ?? ''),
        ))
          m,
    ];
  }

  /// A plan's servings per dish: made (servings × batches) and needed (one
  /// per meal slot).
  ({int made, int needed}) servingsOf(MealPlan p, ListItem item) {
    final d = dish(item.fields['dish'] ?? '');
    final batches = int.tryParse(item.fields['batches'] ?? '') ?? 1;
    return (
      made: (d?.servings ?? 0) * batches,
      needed: parseMeals(item.fields['meals'] ?? '').length,
    );
  }

  /// What a plan needs: each dish's ingredients × its batches.
  List<Need> needsFor(MealPlan p) => [
    for (final item in p.dishes)
      if (dish(item.fields['dish'] ?? '') case final d?)
        for (final i in d.ingredients)
          Need(
            name: i.title,
            food: foodOf(i.fields)?.id ?? '',
            amount: switch (Exact.qty(i.fields['amount'] ?? '')) {
              final a? =>
                a *
                    Exact.whole(
                      int.tryParse(item.fields['batches'] ?? '') ?? 1,
                    ),
              null => null,
            },
            unit: i.fields['unit'] ?? '',
            dish: d.name,
          ),
  ];

  /// What one batch of a recipe needs: its ingredients as they are.
  List<Need> needsForDish(Dish d) => [
    for (final i in d.ingredients)
      Need(
        name: i.title,
        food: foodOf(i.fields)?.id ?? '',
        amount: Exact.qty(i.fields['amount'] ?? ''),
        unit: i.fields['unit'] ?? '',
        dish: d.name,
      ),
  ];

  /// The merge review for [p] against [list] (null: a new list).
  List<MergeLine> reviewFor(MealPlan p, GroceryList? list) =>
      reviewNeeds(needsFor(p), list);

  /// The merge review for [needs] against [list] (null: a new list).
  List<MergeLine> reviewNeeds(List<Need> needs, GroceryList? list) =>
      mergeReview(needs, [
        for (final i in list?.items ?? const <ListItem>[])
          ListLine(
            id: i.id,
            name: i.title,
            food: i.fields['food'] ?? '',
            amount: i.fields['amount'] ?? '',
            unit: i.fields['unit'] ?? '',
            price: i.fields['price'] ?? '',
            done: i.done,
          ),
      ], priced: (a, b) => pricedUnit(a) == pricedUnit(b));

  /// Cook days between two dates, for the Calendar and reminders.
  List<({MealPlan plan, String day})> cookDaysBetween(
    String from,
    String through,
  ) => [
    for (final p in _plans)
      for (final d in p.cookDays)
        if (d.compareTo(from) >= 0 && d.compareTo(through) <= 0)
          (plan: p, day: d),
  ];

  /// Planned meals between two dates, for the Calendar.
  List<({MealPlan plan, Dish? dish, String day, String meal})> mealsBetween(
    String from,
    String through,
  ) => [
    for (final p in _plans)
      for (final i in p.dishes)
        for (final (d, meal) in parseMeals(i.fields['meals'] ?? ''))
          if (d.compareTo(from) >= 0 && d.compareTo(through) <= 0)
            (plan: p, dish: dish(i.fields['dish'] ?? ''), day: d, meal: meal),
  ];

  /// The Calendar's Meals rows: cook days ("Cook · Week 48 prep") and
  /// planned meals ("Lunch · Chicken adobo").
  List<LifeRow> calendarRows(String from, String through, String today) => [
    for (final c in cookDaysBetween(from, through))
      LifeRow.meal(
        id: 'meals:cook:${c.plan.id}:${c.day}',
        plan: c.plan.id,
        title: 'Cook · ${c.plan.name}',
        date: c.day,
        today: today,
      ),
    for (final x in mealsBetween(from, through))
      LifeRow.meal(
        id: 'meals:${x.plan.id}:${x.day}:${x.meal}:${x.dish?.id ?? ''}',
        plan: x.plan.id,
        title:
            '${x.meal == 'snack' ? 'Snack' : mealLabels[x.meal]} · '
            '${x.dish?.name ?? 'A recipe that’s gone'}',
        date: x.day,
        today: today,
      ),
  ];

  /// Cook days as reminder sources: an all-day item on the day, under the
  /// Meals type, which is off until turned on.
  List<AgendaItem> agenda(String from, String through) => [
    for (final c in cookDaysBetween(from, through))
      AgendaItem(
        'meals:${c.plan.id}:${c.day}',
        c.plan.id,
        'Meals',
        'Cook · ${c.plan.name}',
        c.day,
        'All day',
        c.plan.doc.version,
        sourceGeneration: 'meals:${c.plan.id}:${c.day}',
      ),
  ];

  // Writing. Each write reloads Groceries' source, which this one follows.

  Future<String> saveFood(ListItem? food, Map<String, String> fields) =>
      groceries.saveFood(food, fields);

  /// A food for a new name, with no numbers yet; or the one already named.
  Future<String> foodFor(String name) async {
    final had = foodNamed(groceries.foods, name);
    if (had != null) return had.id;
    return groceries.saveFood(null, foodFields({'name': name}, ''));
  }

  Future<void> _sync(
    String listId,
    List<ListItem> had,
    List<Map<String, String>> rows,
  ) async {
    final keep = <String>{};
    for (final (n, row) in rows.indexed) {
      final id = row['id'];
      final fields = {...row}..remove('id');
      if (fields.containsKey('position')) fields['position'] = '$n';
      final was = id == null ? null : had.where((i) => i.id == id).firstOrNull;
      if (was != null) {
        keep.add(was.id);
        if (mapEquals(was.fields, fields)) continue;
      }
      await groceries.writeItem(
        listId,
        fields,
        id: was?.id,
        version: was?.version ?? 0,
      );
    }
    for (final i in had) {
      if (!keep.contains(i.id)) {
        await groceries.writeDeleteItem(i.id, i.version);
      }
    }
  }

  /// Saves a dish and its ingredients (each `food`, `name`, `amount`,
  /// `unit`, and its `id` when it was there). Its id.
  Future<String> saveDish(
    Dish? d, {
    required Map<String, String> fields,
    required List<Map<String, String>> ingredients,
  }) async {
    try {
      final id = await groceries.writeList(
        'dish',
        fields,
        id: d?.id,
        version: d?.doc.version ?? 0,
      );
      await _sync(id, d?.ingredients ?? const [], [
        for (final i in ingredients) {...i, 'position': ''},
      ]);
      return id;
    } finally {
      await groceries.load();
    }
  }

  /// Saves a plan and its dishes (each `dish`, `batches`, `meals`, and its
  /// `id` when it was there). Its id.
  Future<String> savePlan(
    MealPlan? p, {
    required Map<String, String> fields,
    required List<Map<String, String>> dishes,
  }) async {
    try {
      final id = await groceries.writeList(
        'mealPlan',
        fields,
        id: p?.id,
        version: p?.doc.version ?? 0,
      );
      await _sync(id, p?.dishes ?? const [], [
        for (final i in dishes) {...i, 'position': ''},
      ]);
      return id;
    } finally {
      await groceries.load();
    }
  }

  /// A list is archived before it's deleted (DOMAIN_RULES Lists §3).
  Future<void> _remove(String kind, ListDoc doc) async {
    try {
      if (!doc.archived) {
        await groceries.writeArchive(doc.id, true, doc.version);
      }
      final now = (await groceries.readLists(kind))
          .firstWhere((d) => d.id == doc.id);
      await groceries.writeDeleteList(now.id, now.version);
    } finally {
      await groceries.load();
    }
  }

  Future<void> deleteDish(Dish d) => _remove('dish', d.doc);
  Future<void> deletePlan(MealPlan p) => _remove('mealPlan', p.doc);

  // A recipe a line at a time (picked 24 November): the page works like a
  // grocery list, so nothing has to exist first.

  /// A new recipe with only its name; ingredients come on its page.
  Future<String> newRecipe(String name, {int servings = 4}) => saveDish(
    null,
    fields: {
      'name': cleanName(name),
      'servings': '$servings',
      'steps': '',
      'notes': '',
      'tags': '',
    },
    ingredients: const [],
  );

  /// The recipe's own fields: name, servings, tags, steps, notes.
  Future<void> saveRecipeDetails(Dish d, Map<String, String> changes) async {
    try {
      final next = {...d.doc.fields, ...changes};
      if (mapEquals(next, d.doc.fields)) return;
      await groceries.writeList('dish', next, id: d.id, version: d.doc.version);
    } finally {
      await groceries.load();
    }
  }

  /// Adds an ingredient by name: the catalog's when it has one (with its
  /// usual unit when none is given), else a new one with no numbers.
  Future<void> addIngredient(
    Dish d, {
    required String name,
    String amount = '',
    String unit = '',
  }) async {
    try {
      final id = await foodFor(name);
      final f = food(id);
      await groceries.writeItem(d.id, {
        'food': id,
        'name': f?.title ?? cleanName(name),
        'amount': amount,
        'unit': unit.isEmpty ? f?.fields['unit'] ?? '' : unit,
        'position': '${d.ingredients.length}',
      });
    } finally {
      await groceries.load();
    }
  }

  Future<void> saveIngredient(ListItem i, Map<String, String> changes) async {
    try {
      final next = {...i.fields, ...changes};
      if (mapEquals(next, i.fields)) return;
      await groceries.writeItem(i.listId, next, id: i.id, version: i.version);
    } finally {
      await groceries.load();
    }
  }

  Future<void> removeIngredient(ListItem i) async {
    try {
      await groceries.writeDeleteItem(i.id, i.version);
    } finally {
      await groceries.load();
    }
  }

  // Meal prep, by filling the week (picked 24 November).

  /// A plan from [start] (a week unless [end] is given, up to 62 days),
  /// cooked the day before it. A week from a Monday is "Week of 30 Nov";
  /// other dates are named by their range, "1 Dec – 31 Jan".
  Future<String> newPlan(String start, {String? end}) {
    final last = end ?? shiftDay(start, 6);
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    String day(String x) {
      final d = DateTime.parse(x);
      return '${d.day} ${months[d.month - 1]}';
    }

    final week =
        DateTime.parse(start).weekday == 1 && last == shiftDay(start, 6);
    return savePlan(
      null,
      fields: {
        'name': week ? 'Week of ${day(start)}' : '${day(start)} – ${day(last)}',
        'start': start,
        'end': last,
        'cookDays': shiftDay(start, -1),
        'notes': '',
      },
      dishes: const [],
    );
  }

  Future<void> savePlanDetails(MealPlan p, Map<String, String> changes) async {
    try {
      final next = {...p.doc.fields, ...changes};
      if (mapEquals(next, p.doc.fields)) return;
      await groceries.writeList(
        'mealPlan',
        next,
        id: p.id,
        version: p.doc.version,
      );
    } finally {
      await groceries.load();
    }
  }

  /// The recipes in a meal of [p] ([day]'s [meal]), in the plan's order. A
  /// meal can hold several (rice and a viand at lunch).
  List<({ListItem item, Dish? dish})> inSlot(
    MealPlan p,
    String day,
    String meal,
  ) => [
    for (final i in p.dishes)
      if (parseMeals(i.fields['meals'] ?? '').contains((day, meal)))
        (item: i, dish: dish(i.fields['dish'] ?? '')),
  ];

  /// Batches that cover [needed] servings of [d], at least one.
  static int batchesFor(Dish? d, int needed) {
    final s = d?.servings ?? 1;
    return needed <= 0 ? 1 : (needed + s - 1) ~/ s;
  }

  /// Changes [meal] on [days] of [p]: [add] puts a recipe in it, beside
  /// any already there; [remove] takes one out; both replace one with the
  /// other. Batches are worked out again for each recipe whose meals
  /// changed, enough servings for its meals; a recipe left with no meals
  /// leaves the plan.
  Future<void> changeSlots(
    MealPlan p,
    List<String> days,
    String meal, {
    String? add,
    String? remove,
  }) async {
    final slots = {for (final d in days) (d, meal)};
    // A recipe made a moment ago (a new name in a meal) has to be read
    // before its servings can count.
    if (add != null && dish(add) == null) await load();
    int order((String, String) x) =>
        DateTime.parse(x.$1).millisecondsSinceEpoch ~/ 1000 * 10 +
        mealKeys.indexOf(x.$2);
    try {
      var found = false;
      for (final i in p.dishes) {
        final id = i.fields['dish'] ?? '';
        final adds = id == add, drops = id == remove && id != add;
        found = found || adds;
        if (!adds && !drops) continue;
        final was = parseMeals(i.fields['meals'] ?? '');
        final next = {
          for (final x in was)
            if (!(drops && slots.contains(x))) x,
          if (adds) ...slots,
        }.toList()..sort((a, b) => order(a).compareTo(order(b)));
        if (listEquals(next, was)) continue;
        if (next.isEmpty) {
          await groceries.writeDeleteItem(i.id, i.version);
          continue;
        }
        await groceries.writeItem(
          p.id,
          {
            ...i.fields,
            'meals': mealsText(next),
            'batches': '${batchesFor(dish(id), next.length)}',
          },
          id: i.id,
          version: i.version,
        );
      }
      if (!found && add != null) {
        final next = slots.toList()
          ..sort((a, b) => order(a).compareTo(order(b)));
        await groceries.writeItem(p.id, {
          'dish': add,
          'batches': '${batchesFor(dish(add), next.length)}',
          'meals': mealsText(next),
          'position': '${p.dishes.length}',
        });
      }
    } finally {
      await groceries.load();
    }
  }

  Future<void> setBatches(ListItem item, int batches) async {
    try {
      await groceries.writeItem(
        item.listId,
        {...item.fields, 'batches': '$batches'},
        id: item.id,
        version: item.version,
      );
    } finally {
      await groceries.load();
    }
  }

  /// The month's log for [day], made the first time with the latest
  /// earlier target, so a new month keeps the target I set.
  Future<ListDoc> _monthDoc(String day) async {
    final had = monthFor(day)?.doc;
    if (had != null) return had;
    final month = monthOf(day);
    final fresh = (await groceries.readLists('foodLog'))
        .where((d) => d.fields['date'] == month)
        .firstOrNull;
    if (fresh != null) return fresh;
    final target = targetOn(day);
    final id = await groceries.writeList('foodLog', {
      'date': month,
      for (final k in figures) _targetKey(k): target[k]?.text(1) ?? '',
    });
    return (await groceries.readLists('foodLog')).firstWhere((d) => d.id == id);
  }

  /// Logs an entry on [day], or saves [was] with new fields.
  Future<void> logEntry(
    String day,
    Map<String, String> fields, {
    ListItem? was,
  }) async {
    try {
      final doc = await _monthDoc(day);
      await groceries.writeItem(
        doc.id,
        entryFields({...fields, 'day': day}),
        id: was?.id,
        version: was?.version ?? 0,
      );
    } finally {
      await groceries.load();
    }
  }

  Future<void> deleteEntry(ListItem e) async {
    try {
      await groceries.writeDeleteItem(e.id, e.version);
    } finally {
      await groceries.load();
    }
  }

  /// Sets the daily target for [day]'s month.
  Future<void> setTarget(String day, Map<String, String> targets) async {
    try {
      final doc = await _monthDoc(day);
      final next = {
        ...doc.fields,
        for (final k in figures) _targetKey(k): targets[k] ?? '',
      };
      if (!mapEquals(next, doc.fields)) {
        await groceries.writeList(
          'foodLog',
          next,
          id: doc.id,
          version: doc.version,
        );
      }
    } finally {
      await groceries.load();
    }
  }

  /// Logs a planned meal: one serving of its dish, with the figures worked
  /// out now.
  Future<void> logPlanned(String day, PlannedMeal m) {
    final d = m.dish;
    final figures = d == null ? null : storedFigures(nutritionOf(d).perServing);
    return logEntry(day, {
      'meal': m.meal,
      'type': 'dish',
      'ref': m.item.fields['dish'] ?? '',
      'servings': '1',
      'name': d?.name ?? 'Recipe',
      ...?figures,
      'plan': m.plan.id,
    });
  }

  /// Adds the ticked review lines to [list], or to a new list called
  /// [newName]. New items remember [p] in `from`; an item merged into keeps
  /// its own. The list's id.
  Future<String> addToGroceries(
    MealPlan p,
    List<MergeLine> lines, {
    GroceryList? list,
    String? newName,
  }) => addLines(
    from: p.id,
    lines: lines,
    list: list,
    newName: newName ?? p.name,
  );

  /// Adds the ticked review lines to [list], or to a new list called
  /// [newName]. New items remember [from] (a plan's or a recipe's id); an
  /// item merged into keeps its own. The list's id.
  Future<String> addLines({
    required String from,
    required List<MergeLine> lines,
    GroceryList? list,
    String newName = 'Groceries',
  }) async {
    final g = groceries;
    final id = list?.id ?? await g.newList(name: cleanName(newName));
    final target = g.list(id)!;
    final edits = <ListItem, Map<String, String>>{};
    final adds = <Map<String, String>>[];
    for (final l in lines) {
      final into = l.into == null
          ? null
          : target.items.where((i) => i.id == l.into!.id).firstOrNull;
      if (l.kind == MergeKind.merged && into != null) {
        edits[into] = {
          'amount': l.amount,
          'unit': l.unit,
          if ((into.fields['food'] ?? '').isEmpty) 'food': l.food,
        };
      } else {
        adds.add(
          withMemory(
            itemFields('grocery', {
              'name': l.name,
              'amount': l.amount,
              'unit': l.unit,
              'food': l.food,
              'from': from,
            }),
            priceMemory(g.foods, l.name),
          ),
        );
      }
    }
    await g.saveMany(target, edits: edits, adds: adds);
    return id;
  }
}

/// A food log entry's fields: exactly what the kind holds, missing ones
/// empty.
Map<String, String> entryFields(Map<String, String> from) => {
  for (final k in const [
    'day',
    'meal',
    'type',
    'ref',
    'servings',
    'amount',
    'unit',
    'name',
    'calories',
    'protein',
    'carbs',
    'fat',
    'plan',
  ])
    k: from[k] ?? '',
};

final _demo = Expando<MealsSource>();

/// The session's meals: the profile's, or the demo's sample; a section
/// tour's sample while it shows (1.0).
MealsSource mealsOf(PrototypeSession session) {
  if (TourSample.on) return sampleMeals;
  if (session is LocalSession) return session.meals;
  return _demo[session] ??= () {
    final m = MealsSource(groceriesOf(session));
    unawaited(seedMealsSample(m));
    return m;
  }();
}

/// Meals holds something on a real profile. The demo's sample doesn't count.
bool mealsInUse(PrototypeSession session) =>
    session is LocalSession && session.meals.inUse;

/// Life › Meals shows: chosen in What to show (`meals` in `show`) or
/// holding something. Off on a profile that never chose, like Groceries.
bool mealsShown(PrototypeSession session) =>
    (session.show?.contains('meals') ?? false) || mealsInUse(session);

/// Calendar's Meals source: while Meals shows, unless turned off in Life
/// preferences (`calendarOff`, kept out of `life:view` for 0.7).
bool mealsOnCalendar(PrototypeSession session) =>
    mealsShown(session) && !session.calendarOff.contains('meals');

/// The demo's sample, dated around today: foods with numbers, two dishes
/// (one missing a food's numbers), this week's plan and today's log.
Future<void> seedMealsSample(MealsSource m, [String? today]) async {
  final day = today ?? civilToday();
  final g = m.groceries;
  // Groceries' own sample loads first; its foods (and prices) are reused.
  if (!g.ready) await g.load();
  Future<String> food(
    String name,
    String unit,
    String basis,
    String kcal,
    String p,
    String c,
    String f,
  ) async {
    final had = foodNamed(g.foods, name);
    return g.saveFood(had, {
      ...had?.fields ?? foodFields({'name': name}, ''),
      'unit': unit,
      'basis': basis,
      'calories': kcal,
      'protein': p,
      'carbs': c,
      'fat': f,
    });
  }

  final chicken = await food(
    'Chicken thighs',
    'kg',
    '100g',
    '209',
    '26',
    '0',
    '10.9',
  );
  final soy = await food('Soy sauce', 'ml', '100ml', '53', '8.1', '4.9', '0.6');
  final garlic = await food('Garlic', 'pc', 'piece', '4.5', '0.2', '1', '0');
  final rice = await food('Rice', 'kg', '100g', '130', '2.7', '28', '0.3');
  final egg = await food('Eggs', 'pc', 'piece', '72', '6.3', '0.4', '4.8');
  final vinegar = await m.foodFor('Vinegar');
  final ginger = await food('Ginger', 'g', '100g', '80', '1.8', '18', '0.8');
  final papaya = await m.foodFor('Green papaya');
  Map<String, String> ing(
    String food,
    String name,
    String amount,
    String unit,
  ) => {'food': food, 'name': name, 'amount': amount, 'unit': unit};
  final adobo = await m.saveDish(
    null,
    fields: {
      'name': 'Chicken adobo',
      'servings': '4',
      'steps':
          'Marinate the chicken in soy sauce, vinegar and garlic. '
          'Simmer until tender, then reduce the sauce.',
      'notes': 'Keeps four days in the fridge.',
      'tags': 'ulam',
    },
    ingredients: [
      ing(chicken, 'Chicken thighs', '1', 'kg'),
      ing(soy, 'Soy sauce', '120', 'ml'),
      ing(vinegar, 'Vinegar', '100', 'ml'),
      ing(garlic, 'Garlic', '6', 'pc'),
    ],
  );
  final tinola = await m.saveDish(
    null,
    fields: {
      'name': 'Tinola',
      'servings': '4',
      'steps': '',
      'notes': '',
      'tags': 'soup',
    },
    ingredients: [
      ing(chicken, 'Chicken thighs', '750', 'g'),
      ing(ginger, 'Ginger', '30', 'g'),
      ing(papaya, 'Green papaya', '1', 'pc'),
    ],
  );
  await m.saveDish(
    null,
    fields: {
      'name': 'Garlic rice',
      'servings': '2',
      'steps': '',
      'notes': '',
      'tags': '',
    },
    ingredients: [
      ing(rice, 'Rice', '0.3', 'kg'),
      ing(garlic, 'Garlic', '4', 'pc'),
      ing(egg, 'Eggs', '2', 'pc'),
    ],
  );
  final monday = weekStart(day);
  String slots(List<int> days, String meal) =>
      [for (final d in days) '${shiftDay(monday, d)}:$meal'].join(',');
  await m.savePlan(
    null,
    fields: {
      'name': 'This week’s prep',
      'start': monday,
      'end': shiftDay(monday, 4),
      // Sunday for the first half of the week, Wednesday for the rest, so a
      // cook day falls inside the week on the Overview too (milestone 13).
      'cookDays': '${shiftDay(monday, -1)},${shiftDay(monday, 2)}',
      'notes': '',
    },
    dishes: [
      {
        'dish': adobo,
        'batches': '3',
        'meals': slots([0, 1, 2, 3, 4], 'lunch'),
      },
      {
        'dish': tinola,
        'batches': '1',
        'meals': slots([0, 2, 4], 'dinner'),
      },
    ],
  );
  await m.setTarget(day, {'calories': '1800', 'protein': '120'});
  await m.logEntry(day, {
    'meal': 'breakfast',
    'type': 'quick',
    'name': 'Oatmeal with banana',
    'calories': '320',
  });
  if (m.dish(adobo) case final d?) {
    await m.logEntry(day, {
      'meal': 'snack',
      'type': 'quick',
      'name': 'Turon',
      'calories': '240.5',
    });
    // Yesterday, from the plan, to fill the week a little.
    final y = shiftDay(day, -1);
    await m.logEntry(y, {
      'meal': 'lunch',
      'type': 'dish',
      'ref': d.id,
      'servings': '1',
      'name': d.name,
      ...?storedFigures(m.nutritionOf(d).perServing),
    });
    await m.logEntry(y, {
      'meal': 'dinner',
      'type': 'quick',
      'name': 'Pancit',
      'calories': '610',
      'protein': '22',
    });
  }
}
