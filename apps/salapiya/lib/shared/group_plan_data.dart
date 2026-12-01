import '../life/groceries_data.dart' show Estimate, priceCentavos, pesoText;
import '../lists/list_model.dart';
import '../local/finance_domain.dart' show sumMinor;
import 'group_tools.dart' show ThingsList, thingCounts;
import 'shared_domain.dart';

/// A group's plan (0.8, rule R9): a target, each person's planned share and
/// what the group's own records say about it. Plans are plain numbers on the
/// lists kind; the figures come only from bills and payments tagged to the
/// plan. Nothing here posts, moves or holds money, and every figure is exact
/// centavos (DOMAIN_RULES Shared §49).

final _hundred = BigInt.from(100);
final _wholePercent = BigInt.from(10000);

/// How the planned shares were set.
enum ShareMode {
  equal('Equal', 'Everyone chosen plans the same, to the centavo.'),
  exact('Exact amounts', 'Enter each person’s planned share yourself.'),
  percent('Percentages', 'Each person’s part of the target, to two decimals.'),

  /// Shares not decided yet (R13): contributions are still recorded, by
  /// person, with nothing to measure them against.
  later(
    'Not decided yet',
    'Decide later. What each person puts in is still recorded.',
  );

  const ShareMode(this.label, this.line);
  final String label, line;
  static ShareMode of(String? stored) =>
      values.where((m) => m.name == stored).firstOrNull ?? equal;

  /// How the money is split between keepers: never "later".
  static const keeperModes = [equal, exact, percent];
}

/// "participant=amount,…" as the kind stores it, in its stored order.
Map<String, String> parseShares(String raw) => {
  for (final part in raw.split(','))
    if (part.contains('='))
      part.substring(0, part.indexOf('=')): part.substring(
        part.indexOf('=') + 1,
      ),
};

String writeShares(Map<String, String> shares) =>
    [for (final e in shares.entries) '${e.key}=${e.value}'].join(',');

/// A percentage to two decimals in hundredths of a percent ("33.33" is
/// 3333), or null when it isn't one.
BigInt? percentHundredths(String value) {
  final m = RegExp(r'^(0|[1-9][0-9]{0,2})(\.([0-9]{1,2}))?$').firstMatch(value);
  if (m == null) return null;
  return BigInt.parse(m.group(1)!) * _hundred +
      BigInt.parse((m.group(3) ?? '').padRight(2, '0'));
}

/// Equal shares of [target] among [people]: each gets the same, and the
/// first `target % n` people in canonical order (sorted ids, as a bill's
/// equal split) get one centavo more.
Map<String, BigInt> equalPlanShares(BigInt target, Iterable<String> people) {
  final ids = people.toSet().toList()..sort();
  if (ids.isEmpty) return const {};
  final n = BigInt.from(ids.length);
  return {
    for (var i = 0; i < ids.length; i++)
      ids[i]:
          target ~/ n +
          (BigInt.from(i) < target % n ? BigInt.one : BigInt.zero),
  };
}

/// Percentages of [target]: each share is the target × its percentage,
/// rounded down to the centavo, and the centavos left over (fewer than the
/// number of people) go one each in canonical order. Null unless the
/// percentages are valid and add up to exactly 100.00.
Map<String, BigInt>? percentPlanShares(
  BigInt target,
  Map<String, String> percents,
) {
  final parts = <String, BigInt>{};
  for (final e in percents.entries) {
    final p = percentHundredths(e.value);
    if (p == null) return null;
    parts[e.key] = p;
  }
  if (parts.isEmpty || sumMinor(parts.values) != _wholePercent) return null;
  final ids = parts.keys.toList()..sort();
  final out = {for (final id in ids) id: target * parts[id]! ~/ _wholePercent};
  var left = target - sumMinor(out.values);
  for (final id in ids) {
    if (left <= BigInt.zero) break;
    out[id] = out[id]! + BigInt.one;
    left -= BigInt.one;
  }
  return out;
}

/// Who got a centavo more than the rule's plain share: the people the extra
/// centavos went to, named under the shares (§49: saved and explained).
List<String> extraCentavos(
  ShareMode mode,
  BigInt target,
  Map<String, BigInt> shares,
  Map<String, String> stored,
) {
  if (shares.isEmpty) return const [];
  final ids = shares.keys.toList()..sort();
  return switch (mode) {
    ShareMode.exact || ShareMode.later => const [],
    ShareMode.equal => () {
      final low = target ~/ BigInt.from(ids.length);
      return [
        for (final id in ids)
          if (shares[id]! > low) id,
      ];
    }(),
    ShareMode.percent => [
      for (final id in ids)
        if (shares[id]! >
            target *
                (percentHundredths(stored[id] ?? '') ?? BigInt.zero) ~/
                _wholePercent)
          id,
    ],
  };
}

/// One plan as the screens read it.
class GroupPlan {
  GroupPlan(this.doc, List<ListItem> items)
    : lines = [
        for (final i in items)
          if (!i.deleted && !i.archived) i,
      ]..sort((a, b) => _position(a).compareTo(_position(b)));
  static int _position(ListItem i) =>
      int.tryParse(i.fields['position'] ?? '') ?? 1 << 30;
  final ListDoc doc;
  final List<ListItem> lines;
  String get id => doc.id;
  String get name => doc.fields['name'] ?? 'Plan';
  bool get archived => doc.archived;

  /// In centavos; null when it isn't a valid amount.
  BigInt? get target => priceCentavos(doc.fields['target'] ?? '');
  ShareMode get mode => ShareMode.of(doc.fields['shareMode']);

  /// What was saved: amounts for Equal and Exact, percentages for
  /// Percentages.
  Map<String, String> get stored => parseShares(doc.fields['shares'] ?? '');

  /// Each person's planned share in centavos, or null when what's saved
  /// doesn't add up to the target (it's said, never guessed).
  Map<String, BigInt>? get shares {
    final t = target;
    if (t == null) return null;
    if (stored.isEmpty || mode == ShareMode.later) return const {};
    if (mode == ShareMode.percent) return percentPlanShares(t, stored);
    final out = <String, BigInt>{};
    for (final e in stored.entries) {
      final v = priceCentavos(e.value);
      if (v == null) return null;
      out[e.key] = v;
    }
    return sumMinor(out.values) == t ? out : null;
  }

  /// The people the extra centavos went to.
  List<String> get extra {
    final s = shares, t = target;
    return s == null || t == null
        ? const []
        : extraCentavos(mode, t, s, stored);
  }

  /// Shares not decided yet (R13).
  bool get undecided => mode == ShareMode.later;

  /// Month 0 (R17): as set, or the month the plan was made.
  String get start {
    final s = doc.fields['start'] ?? '';
    return s.isNotEmpty ? s : '${doc.createdAt.substring(0, 7)}-01';
  }

  /// Budgets (R17): Everyone's items, and each person's own.
  BigInt? get budget => priceCentavos(doc.fields['budget'] ?? '');
  Map<String, BigInt> get budgets => {
    for (final e in parseShares(doc.fields['budgets'] ?? '').entries)
      e.key: ?priceCentavos(e.value),
  };

  /// Who keeps the plan's money (R13), in their saved order, with their
  /// weights: 1 each for Equal, amounts for Exact, percentages for
  /// Percentages.
  Map<String, String> get keeperWeights =>
      parseShares(doc.fields['keepers'] ?? '');
  List<String> get keepers => keeperWeights.keys.toList();
  ShareMode get keeperMode {
    final m = ShareMode.of(doc.fields['keeperMode']);
    return m == ShareMode.later ? ShareMode.equal : m;
  }

  /// The lines' sum: shown against the target, never forced to match it.
  BigInt get linesTotal => sumMinor(
    lines.map((l) => priceCentavos(l.fields['amount'] ?? '') ?? BigInt.zero),
  );
}

/// What a plan's tagged records say, in exact centavos.
class PlanFigures {
  const PlanFigures({
    required this.spent,
    required this.spentBills,
    required this.recorded,
    required this.waiting,
    required this.still,
  });

  /// Bills tagged to the plan, after refunds, as `SharedGroup.spending`.
  final BigInt spent;
  final List<String> spentBills;

  /// Confirmed payments tagged as contributions, by the person who sent them.
  final Map<String, BigInt> recorded;

  /// Tagged payments still waiting to be confirmed: listed, never counted.
  final Map<String, BigInt> waiting;

  /// To buy items on lists that count toward the plan, at their estimates.
  final Estimate still;

  BigInt get recordedTotal => sumMinor(recorded.values);

  /// Spent and still planned, rounded to the centavo only to be shown.
  BigInt get committed => spent + still.centavos;
}

/// A bill counts while its current version carries the plan; a payment
/// counts once it's confirmed. Untagged records never count.
PlanFigures planFigures(
  SharedGroup g,
  GroupPlan plan,
  Iterable<ThingsList> lists, {
  Map<String, BigInt> own = const {},
}) {
  var spent = BigInt.zero;
  final bills = <String>[];
  for (final id in g.bills.keys) {
    final r = g.revision(id);
    if (r['plan'] != plan.id) continue;
    bills.add(id);
    spent +=
        sharedMinor(r['total']) -
        sumMinor(
          (g.bills[id]['refunds'] as List).map((f) => sharedMinor(f['total'])),
        );
  }
  // A keeper's own contributions count as recorded (review 4, R16).
  final recorded = <String, BigInt>{...own}, waiting = <String, BigInt>{};
  for (final s in g.settlements.values) {
    if (s['plan'] != plan.id) continue;
    final sender = s['sender'] as String, amount = sharedMinor(s['amount']);
    if (s['state'] == 'confirmed') {
      recorded[sender] = (recorded[sender] ?? BigInt.zero) + amount;
    } else if (s['state'] == 'pending') {
      waiting[sender] = (waiting[sender] ?? BigInt.zero) + amount;
    }
  }
  final still = Estimate.of([
    for (final l in lists)
      if (l.plan == plan.id && !l.archived)
        for (final i in l.toBuy)
          if (thingCounts(i.fields)) i.fields,
  ]);
  return PlanFigures(
    spent: spent,
    spentBills: bills,
    recorded: recorded,
    waiting: waiting,
    still: still,
  );
}

/// A contribution of [amount] split between a plan's keepers (R13), leaving
/// out [from] (a keeper's own money is already with them). Equal splits as a
/// bill does, the extra centavo first in canonical order; Exact and
/// Percentages split in proportion, rounded down, and the centavos left go
/// one each in canonical order. The parts always add up to [amount]; null
/// when no keeper is left or the saved weights aren't valid.
Map<String, BigInt>? contributionSplit(
  BigInt amount,
  GroupPlan plan, {
  String? from,
  Set<String>? to,
}) {
  // [to] keeps only the keepers this contribution goes to (review 3): the
  // plan's split between them.
  final weights = {
    for (final e in plan.keeperWeights.entries)
      if (e.key != from && (to == null || to.contains(e.key))) e.key: e.value,
  };
  if (weights.isEmpty || amount <= BigInt.zero) return null;
  if (plan.keeperMode == ShareMode.equal) {
    final split = equalPlanShares(amount, weights.keys);
    return {for (final k in weights.keys) k: split[k]!};
  }
  final parts = <String, BigInt>{};
  for (final e in weights.entries) {
    final w = plan.keeperMode == ShareMode.percent
        ? percentHundredths(e.value)
        : priceCentavos(e.value);
    if (w == null || w <= BigInt.zero) return null;
    parts[e.key] = w;
  }
  final whole = sumMinor(parts.values);
  final ids = parts.keys.toList()..sort();
  final out = {for (final id in ids) id: amount * parts[id]! ~/ whole};
  var left = amount - sumMinor(out.values);
  for (final id in ids) {
    if (left <= BigInt.zero) break;
    out[id] = out[id]! + BigInt.one;
    left -= BigInt.one;
  }
  return {for (final k in weights.keys) k: out[k]!};
}

/// What one keeper holds of a plan's money (R13), from the group's own
/// records: confirmed contributions they received, less what they paid on
/// the plan's bills (refunds they got back taken off). Waiting
/// contributions are listed, never counted.
class KeeperHolds {
  const KeeperHolds({
    required this.received,
    required this.paid,
    required this.waiting,
  });
  final BigInt received, paid, waiting;

  /// Can be below zero: the keeper put in more than they received.
  BigInt get holds => received - paid;
}

Map<String, KeeperHolds> keeperHolds(
  SharedGroup g,
  GroupPlan plan, {
  Map<String, BigInt> own = const {},
}) {
  final received = <String, BigInt>{}, waiting = <String, BigInt>{};
  final paid = <String, BigInt>{};
  for (final k in plan.keepers) {
    received[k] = own[k] ?? BigInt.zero;
    waiting[k] = paid[k] = BigInt.zero;
  }
  for (final s in g.settlements.values) {
    if (s['plan'] != plan.id) continue;
    final to = s['recipient'] as String;
    if (!received.containsKey(to)) continue;
    final amount = sharedMinor(s['amount']);
    if (s['state'] == 'confirmed') {
      received[to] = received[to]! + amount;
    } else if (s['state'] == 'pending') {
      waiting[to] = waiting[to]! + amount;
    }
  }
  for (final id in g.bills.keys) {
    final r = g.revision(id);
    if (r['plan'] != plan.id) continue;
    final payers = r['paid'] as Map;
    for (final k in plan.keepers) {
      var v = sharedMinor(payers[k] ?? '0');
      for (final f in g.bills[id]['refunds'] as List) {
        v -= sharedMinor((f['received'] as Map)[k] ?? '0');
      }
      paid[k] = paid[k]! + v;
    }
  }
  return {
    for (final k in plan.keepers)
      k: KeeperHolds(
        received: received[k]!,
        paid: paid[k]!,
        waiting: waiting[k]!,
      ),
  };
}

/// What I gave [keeper] for open plans they keep the money of: my confirmed
/// contributions to them, by plan name, for a line under our pair.
List<(String plan, BigInt amount)> contributionsTo(
  SharedGroup g,
  Iterable<GroupPlan> plans,
  String me,
  String keeper,
) => [
  for (final p in plans)
    if (!p.archived && p.keepers.contains(keeper))
      if (sumMinor([
            for (final s in g.settlements.values)
              if (s['plan'] == p.id &&
                  s['state'] == 'confirmed' &&
                  s['sender'] == me &&
                  s['recipient'] == keeper)
                sharedMinor(s['amount']),
          ])
          case final sum when sum > BigInt.zero)
        (p.name, sum),
];

/// A plan's progress as a fraction of its target, for a bar: spent, then
/// spent and still planned.
(double spent, double committed) planProgress(GroupPlan p, PlanFigures f) =>
    planProgressOf(p.target, f);

/// The same against any whole: the target, or with a loan what comes in
/// (R17).
(double spent, double committed) planProgressOf(BigInt? t, PlanFigures f) {
  if (t == null || t == BigInt.zero) return (0, 0);
  double of(BigInt v) => (v * BigInt.from(10000) ~/ t).toInt() / 10000;
  return (of(f.spent), of(f.committed));
}

/// Whole percent of the target spent, rounded down: "62%".
String planPercent(GroupPlan p, PlanFigures f) {
  final t = p.target;
  if (t == null || t == BigInt.zero) return '';
  return '${f.spent * _hundred ~/ t}%';
}

/// What a share form saves: Equal and Exact as amounts, Percentages as typed.
String sharesText(
  ShareMode mode,
  Map<String, BigInt> amounts,
  Map<String, String> percents,
) => mode == ShareMode.percent
    ? writeShares(percents)
    : writeShares({for (final e in amounts.entries) e.key: pesoText(e.value)});

/// Keepers' own contributions to [plan] (review 4, R16), by the person
/// who made each: the group's `groupPlanOwn` items, their creator read as
/// the group's person. Only current keepers count.
Map<String, BigInt> ownContributions(
  SharedGroup g,
  GroupPlan plan,
  Iterable<ListDoc> lists,
  List<ListItem> Function(String list) items,
) {
  final out = <String, BigInt>{};
  for (final l in lists) {
    if (l.deleted || l.fields['plan'] != plan.id) continue;
    for (final i in items(l.id)) {
      if (i.deleted) continue;
      final who = g.participant(i.createdBy ?? '');
      final v = priceCentavos(i.fields['amount'] ?? '');
      if (who == null || v == null || !plan.keepers.contains(who)) continue;
      out[who] = (out[who] ?? BigInt.zero) + v;
    }
  }
  return out;
}

/// What each keeper should end up holding: their part of the target by the
/// keepers' split (review 4). Null without a target, or when a saved split
/// doesn't add up.
Map<String, BigInt>? keeperShould(GroupPlan plan, {BigInt? whole}) {
  // With a loan (R17) the keepers share what comes in, not the target.
  final t = whole ?? plan.target;
  final keepers = plan.keepers;
  if (t == null || keepers.isEmpty) return null;
  if (keepers.length == 1) return {keepers.single: t};
  final split = switch (plan.keeperMode) {
    ShareMode.percent => percentPlanShares(t, plan.keeperWeights),
    ShareMode.exact => () {
      final out = <String, BigInt>{};
      for (final k in keepers) {
        final v = priceCentavos(plan.keeperWeights[k] ?? '');
        if (v == null) return null;
        out[k] = v;
      }
      if (sumMinor(out.values) != (plan.target ?? t)) return null;
      if (whole == null) return out;
      // Exact parts of the target: the whole in the same proportion.
      return contributionSplit(t, plan);
    }(),
    _ => equalPlanShares(t, keepers),
  };
  return split == null ? null : {for (final k in keepers) k: split[k]!};
}

/// How [amount] spent from a plan is split between people (review 4): by
/// the planned shares, in proportion and to the centavo (the centavos left
/// go one each in canonical order); equally among the plan's people, or
/// everyone [active], while shares aren't decided or are Equal. Returns the
/// bill's method and each person's part.
(String method, Map<String, BigInt> parts) splitByShares(
  BigInt amount,
  GroupPlan plan,
  Iterable<String> active,
) {
  final shares = plan.undecided ? null : plan.shares;
  final people = [
    for (final p in plan.stored.keys)
      if (active.contains(p)) p,
  ];
  if (shares == null ||
      shares.isEmpty ||
      plan.mode == ShareMode.equal ||
      sumMinor(shares.values) == BigInt.zero) {
    final who = people.isEmpty ? active.toList() : people;
    return ('equal', equalPlanShares(amount, who));
  }
  final weights = {
    for (final e in shares.entries)
      if (active.contains(e.key) && e.value > BigInt.zero) e.key: e.value,
  };
  if (weights.isEmpty) return ('equal', equalPlanShares(amount, active));
  final whole = sumMinor(weights.values);
  final ids = weights.keys.toList()..sort();
  final out = {for (final id in ids) id: amount * weights[id]! ~/ whole};
  var left = amount - sumMinor(out.values);
  for (final id in ids) {
    if (left <= BigInt.zero) break;
    out[id] = out[id]! + BigInt.one;
    left -= BigInt.one;
  }
  return ('exact', out);
}

/// Each expense tagged to a plan, refunds taken off: the parts of Spent on
/// the plan, for "How it's worked out" (review 5).
List<BigInt> spentAmounts(SharedGroup g, PlanFigures f) => [
  for (final id in f.spentBills)
    sharedMinor(g.revision(id)['total']) -
        sumMinor(
          (g.bills[id]['refunds'] as List).map((x) => sharedMinor(x['total'])),
        ),
];
