/// Groceries (0.8, Life): display-only derivations over the lists kind.
///
/// Everything here is pure: lists and items in, words and exact figures out.
/// Quantities and prices are exact decimals stored as text; they become
/// whole numbers here and never pass through floating point. Nothing in a
/// list is money: an estimate is a plan, and the expense a trip was logged
/// as is a real record, made through its own form (DOMAIN_RULES Lists §2).
library;

import '../lists/list_kinds.dart' show listDay;
import '../lists/list_model.dart';

/// Aisles in store order: the key the kind stores and its words. An item
/// with no aisle sits under Other.
const groceryAisles = <(String, String)>[
  ('produce', 'Produce'),
  ('meat', 'Meat and seafood'),
  ('dairy', 'Dairy and eggs'),
  ('bakery', 'Bakery'),
  ('pantry', 'Pantry'),
  ('frozen', 'Frozen'),
  ('drinks', 'Drinks'),
  ('household', 'Household'),
  ('personalCare', 'Personal care'),
  ('other', 'Other'),
];

String aisleLabel(String key) =>
    groceryAisles.where((a) => a.$1 == key).firstOrNull?.$2 ?? 'Other';

/// The units offered, with their names for the menu; any other short word
/// can be typed. The list stores the short word.
const groceryUnits = [
  ('pc', 'Piece (pc)'),
  ('g', 'Gram (g)'),
  ('kg', 'Kilogram (kg)'),
  ('ml', 'Millilitre (ml)'),
  ('L', 'Litre (L)'),
  ('pack', 'Pack'),
  ('dozen', 'Dozen'),
];

/// What an item's price is per: g and ml are priced per kg and per L, so a
/// price stays readable; any other unit is priced per itself, and no unit
/// means each.
String pricedUnit(String unit) => switch (unit) {
  'g' || 'kg' => 'kg',
  'ml' || 'L' => 'L',
  _ => unit,
};

/// "Price per kg", "Price each".
String priceLabel(String unit) {
  final per = pricedUnit(unit);
  return per.isEmpty || per == 'pc' ? 'Price each' : 'Price per $per';
}

/// "per kg", "each": after an amount, as in "₱180.00 per kg".
String perWords(String unit) {
  final per = pricedUnit(unit);
  return per.isEmpty || per == 'pc' ? 'each' : 'per $per';
}

// Exact figures.

/// An estimate's unit is a hundred-millionth of a peso, so a quantity to
/// three decimals times a price to the centavo, even per kg of grams, is a
/// whole number. A centavo is a million of them.
final _perCentavo = BigInt.from(1000000);
final _thousand = BigInt.from(1000);

/// A quantity in thousandths ("1.5" is 1500), or null when it isn't one.
BigInt? quantityMilli(String value) {
  final m = RegExp(r'^(0|[1-9][0-9]{0,8})(\.([0-9]{1,3}))?$').firstMatch(value);
  if (m == null) return null;
  return BigInt.parse(m.group(1)!) * _thousand +
      BigInt.parse((m.group(3) ?? '').padRight(3, '0'));
}

/// A price in centavos ("95.5" is 9550), or null when it isn't one.
BigInt? priceCentavos(String value) {
  final m = RegExp(r'^(0|[1-9][0-9]{0,11})(\.([0-9]{1,2}))?$')
      .firstMatch(value);
  if (m == null) return null;
  return BigInt.parse(m.group(1)!) * BigInt.from(100) +
      BigInt.parse((m.group(3) ?? '').padRight(2, '0'));
}

/// What one line comes to, in hundred-millionths of a peso: amount × price, with g and
/// ml priced per kg and per L. No amount counts as one. Null without a
/// price: that line has no estimate, and nothing is guessed for it.
BigInt? lineEstimate(Map<String, String> fields) {
  final price = priceCentavos(fields['price'] ?? '');
  if (price == null) return null;
  final amount = fields['amount'] ?? '';
  final qty = amount.isEmpty ? _thousand : quantityMilli(amount);
  if (qty == null) return null;
  final unit = fields['unit'] ?? '';
  // qty/1000 × price/100 pesos is qty × price × 1000 units; per kg of grams
  // divides by a thousand more.
  final perThousand = unit == 'g' || unit == 'ml';
  return qty * price * (perThousand ? BigInt.one : _thousand);
}

/// A sum of estimates: exact underneath, and in centavos to show.
class Estimate {
  const Estimate(this.exact, {this.unpriced = 0, this.lines = 0});
  static final zero = Estimate(BigInt.zero);

  /// In hundred-millionths of a peso.
  final BigInt exact;

  /// Lines with no price, which the sum leaves out.
  final int unpriced;

  /// Lines with a price.
  final int lines;

  /// Rounded half up to the centavo, only to be shown.
  BigInt get centavos {
    final q = exact ~/ _perCentavo, r = exact % _perCentavo;
    return r * BigInt.two >= _perCentavo ? q + BigInt.one : q;
  }

  /// Whether showing it in centavos rounded anything.
  bool get rounded => exact % _perCentavo != BigInt.zero;

  bool get any => lines > 0;

  static Estimate of(Iterable<Map<String, String>> items) {
    var sum = BigInt.zero;
    var unpriced = 0, lines = 0;
    for (final f in items) {
      final line = lineEstimate(f);
      if (line == null) {
        unpriced++;
      } else {
        sum += line;
        lines++;
      }
    }
    return Estimate(sum, unpriced: unpriced, lines: lines);
  }
}

/// Pesos as the kind stores them ("2340.5" → "2340.50" is fine either way),
/// from centavos: for the form's helper, never for saving.
String pesoText(BigInt centavos) {
  final whole = centavos ~/ BigInt.from(100);
  final cents = (centavos % BigInt.from(100)).toString().padLeft(2, '0');
  return '$whole.$cents';
}

// Lists and items.

/// One grocery list with its items, as the screens read it.
class GroceryList {
  GroceryList(this.doc, List<ListItem> items)
    : items = [
        for (final i in items)
          if (!i.deleted && !i.archived) i,
      ];
  final ListDoc doc;
  final List<ListItem> items;

  String get id => doc.id;
  String get name => doc.fields['name'] ?? 'List';
  String get store => doc.fields['store'] ?? '';
  String get date => doc.fields['date'] ?? '';
  String get notes => doc.fields['notes'] ?? '';
  bool get done => doc.fields['status'] == 'done';
  bool get archived => doc.archived;

  /// The expense this trip was logged as: its record id, kept in `source`.
  String get logged => doc.fields['source'] ?? '';

  List<ListItem> get toGet => [
    for (final i in items)
      if (!i.done) i,
  ];
  List<ListItem> get inCart => [
    for (final i in items)
      if (i.done) i,
  ];

  Estimate get estimate => Estimate.of(items.map((i) => i.fields));
  Estimate get cart => Estimate.of(inCart.map((i) => i.fields));

  /// "12 of 20".
  String get count => '${inCart.length} of ${items.length}';

  /// The day of the last tick: when the trip happened. Lists keep no "done
  /// at", so a list with no ticks falls back to its last change.
  String get tripDay {
    String? last;
    for (final i in items) {
      final at = i.doneAt;
      if (i.done && at != null && (last == null || at.compareTo(last) > 0)) {
        last = at;
      }
    }
    return civilDay(last ?? doc.updatedAt) ?? '';
  }

  /// Words a search looks through: the name, the store and every item.
  String get searchWords =>
      [name, store, for (final i in items) i.title].join(' ').toLowerCase();
}

/// The day in Manila of a stored UTC time.
String? civilDay(String at) {
  final t = DateTime.tryParse(at);
  if (t == null) return null;
  final m = t.toUtc().add(const Duration(hours: 8));
  return '${m.year.toString().padLeft(4, '0')}-'
      '${m.month.toString().padLeft(2, '0')}-'
      '${m.day.toString().padLeft(2, '0')}';
}

/// Items grouped by aisle in store order, Other last. With no aisle on any
/// item the list is one group with no heading.
List<(String?, List<ListItem>)> byAisle(List<ListItem> items) {
  if (items.every((i) => (i.fields['aisle'] ?? '').isEmpty)) {
    return items.isEmpty ? const [] : [(null, items)];
  }
  final groups = <String, List<ListItem>>{};
  for (final i in items) {
    final a = i.fields['aisle'] ?? '';
    (groups[a.isEmpty ? 'other' : a] ??= []).add(i);
  }
  return [
    for (final (key, label) in groceryAisles)
      if (groups[key] case final rows?) (label, rows),
  ];
}

/// Open lists, the next trip first: dated ones by date (nearest first), then
/// undated, newest first.
List<GroceryList> openLists(Iterable<GroceryList> lists) {
  final open = [
    for (final l in lists)
      if (!l.done && !l.archived) l,
  ];
  open.sort((a, b) {
    if (a.date.isNotEmpty && b.date.isNotEmpty) {
      final byDate = a.date.compareTo(b.date);
      if (byDate != 0) return byDate;
    }
    if (a.date.isNotEmpty != b.date.isNotEmpty) {
      return a.date.isNotEmpty ? -1 : 1;
    }
    return b.doc.createdAt.compareTo(a.doc.createdAt);
  });
  return open;
}

GroceryList? nextTrip(Iterable<GroceryList> lists) =>
    openLists(lists).firstOrNull;

/// Done lists, the latest trip first.
List<GroceryList> doneLists(Iterable<GroceryList> lists) => [
  for (final l in lists)
    if (l.done && !l.archived) l,
]..sort((a, b) => b.tripDay.compareTo(a.tripDay));

// Fields.

/// A new grocery list's fields.
Map<String, String> groceryListFields({
  required String name,
  String store = '',
  String date = '',
  String notes = '',
  String status = 'open',
  String source = '',
}) => {
  'name': name,
  'store': store,
  'date': date,
  'notes': notes,
  'status': status,
  'source': source,
};

/// An item's fields for [kind] (`grocery` or `usual`), from what a form or a
/// copy gives. Keys the kind doesn't hold are dropped, missing ones are
/// empty, so a write always carries exactly the kind's fields.
Map<String, String> itemFields(String kind, Map<String, String> from) => {
  'name': from['name'] ?? '',
  'amount': from['amount'] ?? '',
  'unit': from['unit'] ?? '',
  'aisle': from['aisle'] ?? '',
  'notes': from['notes'] ?? '',
  'price': from['price'] ?? '',
  'food': from['food'] ?? '',
  if (kind == 'grocery') 'from': from['from'] ?? '',
  'position': from['position'] ?? '',
};

/// The name a person typed, as a list stores it: trimmed, inner runs of
/// space as one.
String cleanName(String value) => value.trim().replaceAll(RegExp(r'\s+'), ' ');

String _key(String name) => cleanName(name).toLowerCase();

// Price memory (S6): the Foods catalog remembers the last price, unit and
// store I gave an item.

/// What the catalog remembers about one item.
class PriceMemory {
  const PriceMemory({
    required this.foodId,
    required this.price,
    required this.priceUnit,
    required this.unit,
    required this.store,
  });
  final String foodId, price, priceUnit, unit, store;
}

/// The food in [foods] with [name], ignoring case and spaces.
ListItem? foodNamed(Iterable<ListItem> foods, String name) {
  final key = _key(name);
  if (key.isEmpty) return null;
  return foods.where((f) => !f.deleted && _key(f.title) == key).firstOrNull;
}

PriceMemory? priceMemory(Iterable<ListItem> foods, String name) {
  final f = foodNamed(foods, name);
  if (f == null || (f.fields['price'] ?? '').isEmpty) return null;
  return PriceMemory(
    foodId: f.id,
    price: f.fields['price']!,
    priceUnit: f.fields['priceUnit'] ?? '',
    unit: f.fields['unit'] ?? '',
    store: f.fields['store'] ?? '',
  );
}

/// A food's fields after [item] was given a price at [store]: the price, the
/// unit it's per, the item's unit and the store. Nutrition and its basis
/// stay as they were (empty for a new one: groceries never guess them).
Map<String, String> foodFields(
  Map<String, String> item,
  String store, {
  Map<String, String>? was,
}) => {
  'name': was?['name'] ?? cleanName(item['name'] ?? ''),
  'unit': item['unit'] ?? '',
  'basis': was?['basis'] ?? '',
  'calories': was?['calories'] ?? '',
  'protein': was?['protein'] ?? '',
  'carbs': was?['carbs'] ?? '',
  'fat': was?['fat'] ?? '',
  'price': item['price'] ?? '',
  'priceUnit': pricedUnit(item['unit'] ?? ''),
  'store': store,
};

/// An item named [name] with what memory knows: its unit and price. Only
/// empty fields are filled, so nothing I typed is replaced.
Map<String, String> withMemory(Map<String, String> fields, PriceMemory? m) {
  if (m == null) return fields;
  final unit = (fields['unit'] ?? '').isEmpty ? m.unit : fields['unit']!;
  // A remembered price only fits a unit priced the same way.
  final fits = pricedUnit(unit) == m.priceUnit;
  return {
    ...fields,
    'unit': unit,
    if ((fields['price'] ?? '').isEmpty && fits) 'price': m.price,
    if ((fields['food'] ?? '').isEmpty) 'food': m.foodId,
  };
}

/// The items in [items] named [name], ignoring case and spaces, leaving out
/// [except] (the item being edited): what the same-name check warns about.
List<ListItem> itemsNamed(
  Iterable<ListItem> items,
  String name, {
  String? except,
}) {
  final key = _key(name);
  if (key.isEmpty) return const [];
  return [
    for (final i in items)
      if (!i.deleted && i.id != except && _key(i.title) == key) i,
  ];
}

/// Whether two items say the same apart from their name: amount, unit,
/// aisle, price and note.
bool sameDetails(Map<String, String> a, Map<String, String> b) => const [
  'amount',
  'unit',
  'aisle',
  'price',
  'notes',
].every((k) => (a[k] ?? '').trim() == (b[k] ?? '').trim());

/// Names given to more than one row, ignoring case and spaces, as each
/// name's row numbers (from 1): for Edit items' check before it saves.
/// Only names that [touched] rows (new or renamed) share count, so two
/// items that already had one name don't ask again.
Map<String, List<int>> repeatedNames(
  List<String> names, {
  required Set<int> touched,
}) {
  final rows = <String, List<int>>{};
  for (final (n, name) in names.indexed) {
    final key = _key(name);
    if (key.isNotEmpty) (rows[key] ??= []).add(n);
  }
  return {
    for (final e in rows.entries)
      if (e.value.length > 1 && e.value.any(touched.contains))
        cleanName(names[e.value.first]): [for (final n in e.value) n + 1],
  };
}

/// Usual items not already on [list], by name.
List<ListItem> usualNotOn(Iterable<ListItem> usual, GroceryList list) {
  final have = {for (final i in list.items) _key(i.title)};
  return [
    for (final u in usual)
      if (!u.deleted && !u.archived && !have.contains(_key(u.title))) u,
  ];
}

/// Whether [date] is a list date the kind can hold.
bool listDateOk(String date) => date.isEmpty || listDay(date);
