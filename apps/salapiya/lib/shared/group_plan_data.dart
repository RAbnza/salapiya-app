import '../life/groceries_data.dart' show Estimate, priceCentavos, pesoText;
import '../lists/list_model.dart';
import '../local/finance_domain.dart' show sumMinor;
import 'group_tools.dart' show ThingsList;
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
  percent('Percentages', 'Each person’s part of the target, to two decimals.');

  const ShareMode(this.label, this.line);
  final String label, line;
  static ShareMode of(String? stored) =>
      values.where((m) => m.name == stored).firstOrNull ?? equal;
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
    ShareMode.exact => const [],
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
    if (stored.isEmpty) return const {};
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
  Iterable<ThingsList> lists,
) {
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
  final recorded = <String, BigInt>{}, waiting = <String, BigInt>{};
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
        for (final i in l.toBuy) i.fields,
  ]);
  return PlanFigures(
    spent: spent,
    spentBills: bills,
    recorded: recorded,
    waiting: waiting,
    still: still,
  );
}

/// A plan's progress as a fraction of its target, for a bar: spent, then
/// spent and still planned.
(double spent, double committed) planProgress(GroupPlan p, PlanFigures f) {
  final t = p.target;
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
