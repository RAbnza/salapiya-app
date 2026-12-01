/// Meals (0.8, Life): the exact arithmetic of units and nutrition.
///
/// Everything here is pure. Amounts and nutrition are exact decimals stored
/// as text (DOMAIN_RULES Lists §2); here they become exact fractions, so a
/// dish divided into three servings stays a third, and nothing passes
/// through floating point. Rounding happens only where a figure is shown,
/// half up, and where a log entry stores its copy at the kind's one decimal.
///
/// The rule this file keeps: never a total it can't add up. A figure is a
/// sum only when every part has it, in a unit that converts; otherwise it's
/// incomplete and says which parts are missing and why.
library;

import 'groceries_data.dart' show cleanName;

// Exact numbers.

/// An exact, non-negative fraction, always reduced.
class Exact implements Comparable<Exact> {
  Exact._(this.top, this.bottom);

  factory Exact(BigInt top, [BigInt? bottom]) {
    var b = bottom ?? BigInt.one;
    var t = top;
    if (b == BigInt.zero) throw ArgumentError('Division by zero');
    if (b.isNegative) {
      b = -b;
      t = -t;
    }
    final g = t.gcd(b);
    return g == BigInt.zero || g == BigInt.one
        ? Exact._(t, b)
        : Exact._(t ~/ g, b ~/ g);
  }

  factory Exact.whole(int n) => Exact(BigInt.from(n));

  static final zero = Exact(BigInt.zero);
  static final one = Exact(BigInt.one);

  final BigInt top, bottom;

  static final _decimal = RegExp(r'^([0-9]+)(\.([0-9]+))?$');
  static final _qty = RegExp(r'^(0|[1-9][0-9]{0,8})(\.[0-9]{1,3})?$');
  static final _nutri = RegExp(r'^(0|[1-9][0-9]{0,5})(\.[0-9])?$');

  /// A plain decimal ("1.25"), or null when [text] isn't one.
  static Exact? parse(String text) {
    final m = _decimal.firstMatch(text.trim());
    if (m == null) return null;
    final frac = m.group(3) ?? '';
    return Exact(
      BigInt.parse('${m.group(1)}$frac'),
      BigInt.from(10).pow(frac.length),
    );
  }

  /// An amount as the lists kind stores it (up to three decimals), or null.
  static Exact? qty(String text) => _qty.hasMatch(text) ? parse(text) : null;

  /// A nutrition figure as the kind stores it (one decimal), or null.
  static Exact? nutri(String text) =>
      _nutri.hasMatch(text) ? parse(text) : null;

  Exact operator +(Exact o) =>
      Exact(top * o.bottom + o.top * bottom, bottom * o.bottom);
  Exact operator -(Exact o) =>
      Exact(top * o.bottom - o.top * bottom, bottom * o.bottom);
  Exact operator *(Exact o) => Exact(top * o.top, bottom * o.bottom);
  Exact operator /(Exact o) => Exact(top * o.bottom, bottom * o.top);

  bool get isZero => top == BigInt.zero;
  bool get isNegative => top.isNegative;

  @override
  int compareTo(Exact other) =>
      (top * other.bottom).compareTo(other.top * bottom);
  bool operator >(Exact o) => compareTo(o) > 0;
  bool operator <(Exact o) => compareTo(o) < 0;

  @override
  bool operator ==(Object other) =>
      other is Exact && other.top == top && other.bottom == bottom;
  @override
  int get hashCode => Object.hash(top, bottom);

  /// Scaled by 10^[places] and rounded half up (away from zero at a half).
  BigInt scaled(int places) {
    final n = top.abs() * BigInt.from(10).pow(places);
    final q = n ~/ bottom, r = n % bottom;
    final rounded = r * BigInt.two >= bottom ? q + BigInt.one : q;
    return top.isNegative ? -rounded : rounded;
  }

  /// Whether this is exactly a decimal with at most [places] places.
  bool fits(int places) =>
      (top * BigInt.from(10).pow(places)) % bottom == BigInt.zero;

  /// Half up to [places], with no trailing zeros: "1.5", "1240".
  String text(int places) {
    final s = scaled(places);
    final neg = s.isNegative;
    final digits = s.abs().toString().padLeft(places + 1, '0');
    final whole = digits.substring(0, digits.length - places);
    var frac = places == 0 ? '' : digits.substring(digits.length - places);
    frac = frac.replaceAll(RegExp(r'0+$'), '');
    return '${neg ? '-' : ''}$whole${frac.isEmpty ? '' : '.$frac'}';
  }

  @override
  String toString() => '$top/$bottom';
}

final _thousands = RegExp(r'\B(?=(\d{3})+(?!\d))');

String _grouped(String n) {
  final dot = n.indexOf('.');
  final whole = dot < 0 ? n : n.substring(0, dot);
  final rest = dot < 0 ? '' : n.substring(dot);
  return whole.replaceAll(_thousands, ',') + rest;
}

/// Calories to show: whole kcal, half up, with thousands ("1,240").
String kcalText(Exact v) => _grouped(v.text(0));

/// Grams to show: one decimal, half up, none when whole ("38.5", "38").
String gramsText(Exact v) => _grouped(v.text(1));

/// A figure as words, with its unit: "520 kcal", "38.5 g".
String figureText(String figure, Exact v) =>
    figure == 'calories' ? '${kcalText(v)} kcal' : '${gramsText(v)} g';

// Units.

/// What a unit measures. Units in one family convert exactly; anything else
/// only matches the same word.
enum UnitFamily { mass, volume, count, other }

/// A unit's family and how many of the family's smallest unit it is (g, ml
/// or pc). No unit counts as pieces, as Groceries' "each".
({UnitFamily family, Exact factor, String word}) unitOf(String unit) {
  final u = unit.trim();
  return switch (u.toLowerCase()) {
    'g' => (family: UnitFamily.mass, factor: Exact.one, word: 'g'),
    'kg' => (family: UnitFamily.mass, factor: Exact.whole(1000), word: 'kg'),
    'ml' => (family: UnitFamily.volume, factor: Exact.one, word: 'ml'),
    'l' => (family: UnitFamily.volume, factor: Exact.whole(1000), word: 'L'),
    '' || 'pc' => (family: UnitFamily.count, factor: Exact.one, word: 'pc'),
    'dozen' => (
      family: UnitFamily.count,
      factor: Exact.whole(12),
      word: 'dozen',
    ),
    _ => (family: UnitFamily.other, factor: Exact.one, word: u),
  };
}

/// Two units add up: the same family, or the same word.
bool unitsAdd(String a, String b) {
  final x = unitOf(a), y = unitOf(b);
  return x.family == y.family &&
      (x.family != UnitFamily.other ||
          x.word.toLowerCase() == y.word.toLowerCase());
}

/// A family's units, smallest first.
List<String> familyUnits(UnitFamily f, String word) => switch (f) {
  UnitFamily.mass => const ['g', 'kg'],
  UnitFamily.volume => const ['ml', 'L'],
  UnitFamily.count => const ['pc', 'dozen'],
  UnitFamily.other => [word],
};

/// [base] (in g, ml or pc) as an amount the lists kind can hold in [unit]:
/// at most three decimals and nine whole digits. Null when it can't.
String? amountIn(Exact base, String unit) {
  final v = base / unitOf(unit).factor;
  if (!v.fits(3)) return null;
  final t = v.text(3);
  return Exact.qty(t) == null ? null : t;
}

// Nutrition.

/// Calories and the three macros, in the order they're shown.
const figures = ['calories', 'protein', 'carbs', 'fat'];
const figureLabels = {
  'calories': 'Calories',
  'protein': 'Protein',
  'carbs': 'Carbs',
  'fat': 'Fat',
};

/// A food's numbers are per 100 g, per 100 ml or per piece.
const bases = [
  ('100g', 'Per 100 g'),
  ('100ml', 'Per 100 ml'),
  ('piece', 'Per piece'),
];

/// Why a part has no figure.
enum Gap {
  /// It has no amount (or one that isn't a number).
  amount,

  /// Its food has no numbers for this figure, or no basis.
  numbers,

  /// Its unit doesn't convert to the food's basis (grams for a food per
  /// piece, say). Nothing is guessed.
  unit,
}

/// One figure added up: exact when nothing is missing, else what's missing.
class FigureTotal {
  const FigureTotal(this.sum, [this.gaps = const []]);
  static final none = FigureTotal(Exact.zero);

  /// The parts that have it, added. Only a total when [complete].
  final Exact sum;

  /// The parts that don't, by name, and why.
  final List<(String, Gap)> gaps;

  bool get complete => gaps.isEmpty;

  /// The total, or null when it can't be added up.
  Exact? get value => complete ? sum : null;

  FigureTotal operator +(FigureTotal o) =>
      FigureTotal(sum + o.sum, [...gaps, ...o.gaps]);

  FigureTotal times(Exact by) => FigureTotal(sum * by, gaps);
}

/// Calories and the macros, each on its own: calories can add up while
/// protein can't.
class Nutrition {
  Nutrition(this.byFigure);

  factory Nutrition.empty() =>
      Nutrition({for (final f in figures) f: FigureTotal.none});

  /// Every figure missing for the same reason.
  factory Nutrition.gap(String name, Gap why) => Nutrition({
    for (final f in figures) f: FigureTotal(Exact.zero, [(name, why)]),
  });

  final Map<String, FigureTotal> byFigure;

  FigureTotal operator [](String figure) => byFigure[figure]!;

  Nutrition operator +(Nutrition o) =>
      Nutrition({for (final f in figures) f: this[f] + o[f]});

  Nutrition times(Exact by) =>
      Nutrition({for (final f in figures) f: this[f].times(by)});

  Nutrition dividedBy(Exact by) => times(Exact.one / by);

  static Nutrition sum(Iterable<Nutrition> parts) =>
      parts.fold(Nutrition.empty(), (a, b) => a + b);

  /// Every figure adds up.
  bool get complete => figures.every((f) => this[f].complete);

  /// Some part has at least one figure to show.
  bool get anyNumbers => figures.any((f) => this[f].complete);
}

/// How many of a food's basis an amount is: grams ÷ 100 for per 100 g,
/// millilitres ÷ 100 for per 100 ml, pieces for per piece. Null when the
/// unit doesn't convert.
Exact? basisCount(String basis, Exact amount, String unit) {
  final b = basisOf(basis);
  if (b == null || !unitsAdd(unit, b.unit)) return null;
  return (amount * unitOf(unit).factor) / (b.amount * unitOf(b.unit).factor);
}

/// What a food's numbers are per, as an amount and a unit: "100g" is 100 g,
/// "100ml" 100 ml, "piece" 1 pc, and since Meals' review anything typed as
/// "‹amount› ‹unit›" ("30 g", "1 cup", "2 slices"). Null when there's none,
/// or it isn't one.
({Exact amount, String unit})? basisOf(String basis) {
  switch (basis) {
    case '100g':
      return (amount: Exact.whole(100), unit: 'g');
    case '100ml':
      return (amount: Exact.whole(100), unit: 'ml');
    case 'piece':
      return (amount: Exact.one, unit: 'pc');
  }
  final m = RegExp(r'^(\S+)\s+(.+)$').firstMatch(basis.trim());
  final a = m == null ? null : Exact.qty(m.group(1)!);
  if (a == null || a.isZero) return null;
  return (amount: a, unit: m!.group(2)!.trim());
}

/// A basis as words: "per 100 g", "each", "per 1 cup".
String basisWords(String basis) {
  if (basis == 'piece') return 'each';
  final b = basisOf(basis);
  if (b == null) return '';
  return 'per ${b.amount.text(3)} ${b.unit}';
}

/// A typed amount and unit as a basis, the way the kind stores it.
String basisText(String amount, String unit) => switch ((amount, unit)) {
  ('100', 'g') => '100g',
  ('100', 'ml') => '100ml',
  ('1', 'pc') => 'piece',
  _ => '$amount $unit',
};

/// One ingredient's (or one food entry's) nutrition: the food's numbers ×
/// how many of its basis the amount is. [food] is the catalog entry's
/// fields, or null when it isn't in the catalog.
Nutrition partNutrition(
  String name,
  Map<String, String>? food,
  String amount,
  String unit,
) {
  final basis = food?['basis'] ?? '';
  if (food == null || basis.isEmpty) return Nutrition.gap(name, Gap.numbers);
  final qty = Exact.qty(amount);
  if (qty == null) return Nutrition.gap(name, Gap.amount);
  final count = basisCount(basis, qty, unit);
  if (count == null) return Nutrition.gap(name, Gap.unit);
  return Nutrition({
    for (final f in figures)
      f: switch (Exact.nutri(food[f] ?? '')) {
        final per? => FigureTotal(per * count),
        null => FigureTotal(Exact.zero, [(name, Gap.numbers)]),
      },
  });
}

/// Figures as a log entry stores them: each one rounded half up to the
/// kind's one decimal, or empty when it can't be worked out. Null when a
/// figure is beyond what the kind can hold.
Map<String, String>? storedFigures(Nutrition n) {
  final out = <String, String>{};
  for (final f in figures) {
    final v = n[f].value;
    final t = v == null ? '' : v.text(1);
    if (t.isNotEmpty && Exact.nutri(t) == null) return null;
    out[f] = t;
  }
  return out;
}

/// A stored entry's figures, read back. An empty one is a gap named [name].
Nutrition entryNutrition(String name, Map<String, String> fields) => Nutrition({
  for (final f in figures)
    f: switch (Exact.nutri(fields[f] ?? '')) {
      final v? => FigureTotal(v),
      null => FigureTotal(Exact.zero, [(name, Gap.numbers)]),
    },
});

/// "Incomplete: 2 ingredients have no calories", in words that say why.
/// [part] is the word for one part ("ingredient", "entry").
String incompleteWords(
  String figure,
  FigureTotal t, {
  String part = 'ingredient',
}) {
  final names = {for (final (n, _) in t.gaps) n};
  final whys = {for (final (_, g) in t.gaps) g};
  final n = names.length;
  final parts = n == 1
      ? '1 $part'
      : '$n ${part == 'entry' ? 'entries' : '${part}s'}';
  final has = n == 1 ? 'has' : 'have';
  final word = figure == 'calories'
      ? 'calories'
      : figureLabels[figure]!.toLowerCase();
  if (whys.length == 1) {
    return switch (whys.single) {
      Gap.numbers => 'Incomplete: $parts $has no $word',
      Gap.amount => 'Incomplete: $parts $has no amount',
      Gap.unit => 'Incomplete: $parts $has a unit that doesn’t convert',
    };
  }
  return 'Incomplete: $parts can’t be added up';
}

/// Why one part is missing, for the line naming it.
String gapWords(Gap g, String figure) => switch (g) {
  Gap.numbers =>
    'no ${figure == 'calories' ? 'calories' : figureLabels[figure]!.toLowerCase()}',
  Gap.amount => 'no amount',
  Gap.unit => 'a unit that doesn’t convert',
};

// Dishes and plans.

/// A dish's whole and per-serving nutrition.
({Nutrition whole, Nutrition perServing}) dishNutrition(
  Iterable<
    ({String name, String amount, String unit, Map<String, String>? food})
  >
  ingredients,
  int servings, {
  String name = 'This recipe',
}) {
  // No ingredients is nothing to add up, not zero.
  if (ingredients.isEmpty) {
    final none = Nutrition.gap(name, Gap.numbers);
    return (whole: none, perServing: none);
  }
  final whole = Nutrition.sum([
    for (final i in ingredients)
      partNutrition(i.name, i.food, i.amount, i.unit),
  ]);
  return (
    whole: whole,
    perServing: whole.dividedBy(Exact.whole(servings < 1 ? 1 : servings)),
  );
}

/// The meal slots a plan item covers: "2026-11-24:lunch,…" as (day, meal).
List<(String, String)> parseMeals(String meals) => [
  for (final m in meals.split(','))
    if (m.length > 11) (m.substring(0, 10), m.substring(11)),
];

String mealsText(Iterable<(String, String)> slots) =>
    [for (final (d, m) in slots) '$d:$m'].join(',');

/// Days in a "2026-11-23,2026-11-26" field.
List<String> parseDays(String days) => [
  for (final d in days.split(','))
    if (d.isNotEmpty) d,
];

/// The meals of a day, in order, with the words a log and a plan use.
const mealKeys = ['breakfast', 'lunch', 'dinner', 'snack'];
const mealLabels = {
  'breakfast': 'Breakfast',
  'lunch': 'Lunch',
  'dinner': 'Dinner',
  'snack': 'Snacks',
};

/// Servings made against needed, in words: "12 made · 10 needed · 2 to
/// spare", "4 made · 5 needed · 1 short", "6 made · 6 needed".
String servingsWords(int made, int needed) {
  final head = '$made made · $needed needed';
  if (made == needed || needed == 0) return head;
  return made > needed
      ? '$head · ${made - needed} to spare'
      : '$head · ${needed - made} short';
}

// The food log.

/// The calories a day adds up to (or not), against a target.
({String used, String? left}) targetWords(Exact used, Exact target) {
  final u = kcalText(used);
  final diff = target - used;
  return (
    used: '$u of ${kcalText(target)} kcal',
    left: diff.isNegative
        ? '${kcalText(used - target)} over'
        : '${kcalText(diff)} left',
  );
}

/// The average of the days whose total adds up, and how many incomplete
/// days it left out. Days with no entries aren't counted at all.
({Exact? average, int counted, int leftOut}) averageOf(
  Iterable<FigureTotal?> days,
) {
  var sum = Exact.zero;
  var counted = 0, leftOut = 0;
  for (final d in days) {
    if (d == null) continue;
    final v = d.value;
    if (v == null) {
      leftOut++;
    } else {
      sum += v;
      counted++;
    }
  }
  return (
    average: counted == 0 ? null : sum / Exact.whole(counted),
    counted: counted,
    leftOut: leftOut,
  );
}

/// The first day of [day]'s month: the food log list that holds it.
String monthOf(String day) => '${day.substring(0, 7)}-01';

// Adding a plan's ingredients to a grocery list.

/// One ingredient a plan needs: a dish's ingredient × its batches.
class Need {
  const Need({
    required this.name,
    required this.food,
    required this.amount,
    required this.unit,
    required this.dish,
  });

  /// The ingredient's name, and its food in the catalog ('' when none).
  final String name, food;

  /// Null when the ingredient has no amount.
  final Exact? amount;
  final String unit;

  /// The dish it's for, by name ("from Chicken adobo").
  final String dish;
}

/// What the review does with a line.
enum MergeKind {
  /// Added to an item still to get on the list, in a unit that adds up.
  merged,

  /// A new item.
  added,

  /// A new item, because the same food is there in a unit that doesn't add
  /// up with this one.
  separate,
}

/// An item already on the list, as the review sees it.
class ListLine {
  const ListLine({
    required this.id,
    required this.name,
    required this.food,
    required this.amount,
    required this.unit,
    required this.price,
    required this.done,
  });
  final String id, name, food, amount, unit, price;
  final bool done;
}

/// One line of the review.
class MergeLine {
  const MergeLine({
    required this.kind,
    required this.name,
    required this.food,
    required this.amount,
    required this.unit,
    required this.needs,
    this.into,
    this.added,
    this.note,
  });
  final MergeKind kind;
  final String name, food;

  /// What the item will hold: its whole amount after merging.
  final String amount, unit;

  /// The plan's lines that make it up.
  final List<Need> needs;

  /// The item it merges into, and what's added to it ("1 kg").
  final ListLine? into;
  final String? added;

  /// Why it's where it is: "Chicken thighs is in the cart already".
  final String? note;

  /// The dishes it's for, in order: "Chicken adobo, Tinola".
  String get dishes => {for (final n in needs) n.dish}.join(', ');
}

String _key(String name) => cleanName(name).toLowerCase();

String _familyKey(String unit) {
  final u = unitOf(unit);
  return u.family == UnitFamily.other
      ? 'other:${u.word.toLowerCase()}'
      : u.family.name;
}

/// The unit a summed amount is written in. With every part in one unit,
/// that unit; mixed, the larger unit when it fits, else the smaller. [keep]
/// limits the choice to units priced the same way as the item merged into.
String? _unitFor(Exact base, List<String> units, bool Function(String)? keep) {
  final f = unitOf(units.first);
  // One unit throughout (no unit included) stays as it is.
  final raw = {for (final u in units) u.trim()};
  final order = raw.length == 1
      ? [raw.single, ...familyUnits(f.family, f.word).reversed]
      : familyUnits(f.family, f.word).reversed.toList();
  for (final u in order) {
    if (keep != null && !keep(u)) continue;
    if (amountIn(base, u) != null) return u;
  }
  return null;
}

/// The review: the plan's [needs] against the list's [items].
///
/// Lines for the same food (by name, ignoring case and spaces) in units that
/// add up become one line, summed exactly. That line merges into an item
/// still to get with the same food or name in a unit that adds up; an item
/// in the cart is never merged into. A food that's on the list or in the
/// plan in a unit that doesn't add up stays a separate line. [priced]
/// says whether two units are priced the same way, so a merged item's price
/// still means what it did.
List<MergeLine> mergeReview(
  List<Need> needs,
  List<ListLine> items, {
  required bool Function(String a, String b) priced,
}) {
  // Group by name, then by what the unit measures, in the order first met.
  final groups = <String, Map<String, List<Need>>>{};
  final noAmount = <String, List<Need>>{};
  for (final n in needs) {
    final k = _key(n.name);
    if (k.isEmpty) continue;
    if (n.amount == null) {
      (noAmount[k] ??= []).add(n);
      continue;
    }
    ((groups[k] ??= {})[_familyKey(n.unit)] ??= []).add(n);
  }
  // A line with no amount joins its name's first group and adds nothing.
  for (final MapEntry(key: k, value: ns) in noAmount.entries) {
    final g = groups[k];
    if (g != null) {
      g.values.first.addAll(ns);
    } else {
      groups[k] = {'none': ns};
    }
  }

  final out = <MergeLine>[];
  for (final MapEntry(key: name, value: byFamily) in groups.entries) {
    var first = true;
    for (final MapEntry(key: family, value: ns) in byFamily.entries) {
      final display = cleanName(ns.first.name);
      final food = ns
          .map((n) => n.food)
          .firstWhere((f) => f.isNotEmpty, orElse: () => '');
      final withAmount = [
        for (final n in ns)
          if (n.amount != null) n,
      ];
      final base = withAmount.fold(
        Exact.zero,
        (a, n) => a + n.amount! * unitOf(n.unit).factor,
      );
      final units = [for (final n in withAmount) n.unit];

      bool sameFood(ListLine i) =>
          (food.isNotEmpty && i.food == food) || _key(i.name) == name;
      final onList = [
        for (final i in items)
          if (sameFood(i)) i,
      ];
      // Merge into an item still to get, with an amount in a unit that
      // adds up (or, with no amounts on either side, the same bare name).
      final target = onList.where((i) {
        if (i.done) return false;
        if (family == 'none') return i.amount.isEmpty;
        return i.amount.isNotEmpty && _familyKey(i.unit) == family;
      }).firstOrNull;
      if (target != null) {
        if (family == 'none') {
          out.add(
            MergeLine(
              kind: MergeKind.merged,
              name: target.name,
              food: food,
              amount: '',
              unit: target.unit,
              needs: ns,
              into: target,
              added: '',
            ),
          );
          first = false;
          continue;
        }
        final had = Exact.qty(target.amount)!;
        final total = had * unitOf(target.unit).factor + base;
        final unit = _unitFor(total, [
          target.unit,
          ...units,
        ], target.price.isEmpty ? null : (u) => priced(u, target.unit));
        if (unit != null) {
          out.add(
            MergeLine(
              kind: MergeKind.merged,
              name: target.name,
              food: food,
              amount: amountIn(total, unit)!,
              unit: unit,
              needs: ns,
              into: target,
              added: _amountWords(base, units),
            ),
          );
          first = false;
          continue;
        }
      }
      final inCart = onList.any((i) => i.done);
      final clash =
          !first ||
          onList.any(
            (i) =>
                !i.done &&
                (family == 'none'
                    ? i.amount.isNotEmpty
                    : i.amount.isEmpty || _familyKey(i.unit) != family),
          );
      final unit = family == 'none' ? '' : _unitFor(base, units, null);
      out.add(
        MergeLine(
          kind: clash ? MergeKind.separate : MergeKind.added,
          name: display,
          food: food,
          amount: family == 'none' || unit == null ? '' : amountIn(base, unit)!,
          unit: unit ?? '',
          needs: ns,
          note: unit == null && family != 'none'
              ? '$display is too large an amount to add'
              : inCart
              ? '$display is in the cart already'
              : null,
        ),
      );
      first = false;
    }
  }
  return out;
}

/// What a merge adds, as words: "1 kg", "1.25 kg", "3".
String _amountWords(Exact base, List<String> units) {
  final u = _unitFor(base, units, null) ?? unitOf(units.first).word;
  return amountWords(amountIn(base, u) ?? base.text(3), u);
}

/// An amount and unit as a line shows them: "1.5 kg", "2 pc", "3".
String amountWords(String amount, String unit) =>
    amount.isEmpty ? '' : (unit.isEmpty ? amount : '$amount $unit');
