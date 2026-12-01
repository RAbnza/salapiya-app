import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/lists/list_model.dart';
import 'package:salapiya/shared/group_plan_data.dart';
import 'package:salapiya/shared/group_tools.dart';
import 'package:salapiya/shared/shared_domain.dart';

// A plan's shares and figures (0.8, Groups as a shared space): exact
// centavos with §49's remainder rule, and only tagged records count.

const a = '10000000-0000-4000-8000-00000000000a';
const b = '10000000-0000-4000-8000-00000000000b';
const c = '10000000-0000-4000-8000-00000000000c';
const planId = '30000000-0000-4000-8000-000000000001';

ListDoc doc(String kind, Map<String, String> fields, {String id = planId}) =>
    ListDoc(
      id: id,
      scope: 'group',
      groupId: 'g',
      kind: kind,
      version: 1,
      changeNo: 1,
      fields: fields,
      archived: false,
      deleted: false,
      createdBy: null,
      createdAt: '2026-11-24T00:00:00Z',
      updatedBy: null,
      updatedAt: '2026-11-24T00:00:00Z',
      sync: 'synced',
    );

ListItem item(String list, String kind, Map<String, String> fields) => ListItem(
  id: '${fields['name']}-$list',
  listId: list,
  scope: 'group',
  groupId: 'g',
  kind: kind,
  version: 1,
  changeNo: 1,
  fields: fields,
  done: false,
  doneBy: null,
  doneAt: null,
  archived: false,
  deleted: false,
  createdBy: null,
  createdAt: '2026-11-24T00:00:00Z',
  updatedBy: null,
  updatedAt: '2026-11-24T00:00:00Z',
  sync: 'synced',
);

GroupPlan plan(String target, String mode, String shares) => GroupPlan(
  doc('groupPlan', {
    'name': 'Renovation',
    'target': target,
    'shareMode': mode,
    'shares': shares,
  }),
  const [],
);

BigInt p(String pesos) => BigInt.parse(pesos.replaceAll('.', ''));

void main() {
  test('equal shares: ₱500,000.00 three ways and ₱100.00 three ways, the extra centavo by canonical order', () {
    expect(equalPlanShares(p('500000.00'), [c, a, b]), {
      a: p('166666.67'),
      b: p('166666.67'),
      c: p('166666.66'),
    });
    final hundred = equalPlanShares(p('100.00'), [b, c, a]);
    expect(hundred, {a: p('33.34'), b: p('33.33'), c: p('33.33')});
    expect(hundred.values.reduce((x, y) => x + y), p('100.00'));
    // Saved as amounts, then read back with who got the extra centavo.
    final saved = plan(
      '500000',
      'equal',
      sharesText(
        ShareMode.equal,
        equalPlanShares(p('500000.00'), [a, b, c]),
        const {},
      ),
    );
    expect(saved.shares, {
      a: p('166666.67'),
      b: p('166666.67'),
      c: p('166666.66'),
    });
    expect(saved.extra, [a, b]);
  });

  test('percentages: rounded down to the centavo, the leftover one each in canonical order, exactly the target', () {
    final shares = percentPlanShares(p('500000.00'), {
      c: '33.34',
      a: '33.33',
      b: '33.33',
    })!;
    expect(shares, {a: p('166650.00'), b: p('166650.00'), c: p('166700.00')});
    final odd = percentPlanShares(p('1000.01'), {a: '50', b: '50'})!;
    expect(odd, {a: p('500.01'), b: p('500.00')});
    expect(odd.values.reduce((x, y) => x + y), p('1000.01'));
    final thirds = percentPlanShares(p('0.10'), {
      a: '33.33',
      b: '33.33',
      c: '33.34',
    })!;
    expect(thirds.values.reduce((x, y) => x + y), p('0.10'));
    expect(thirds, {a: p('0.04'), b: p('0.03'), c: p('0.03')});
    final saved = plan('1000.01', 'percent', writeShares({a: '50', b: '50'}));
    expect(saved.shares, {a: p('500.01'), b: p('500.00')});
    expect(saved.extra, [a]);
    // Not 100.00, or not a percentage: no shares, nothing guessed.
    expect(percentPlanShares(p('100.00'), {a: '50', b: '49.99'}), isNull);
    expect(percentPlanShares(p('100.00'), {a: '50.001', b: '50'}), isNull);
    expect(
      plan('100', 'percent', writeShares({a: '60', b: '30'})).shares,
      isNull,
    );
  });

  test('exact amounts count only when they add up to the target', () {
    expect(plan('300', 'exact', writeShares({a: '100', b: '200'})).shares, {
      a: p('100.00'),
      b: p('200.00'),
    });
    expect(
      plan('300', 'exact', writeShares({a: '100', b: '150'})).shares,
      isNull,
    );
    expect(
      plan('300', 'exact', writeShares({a: '100', b: '200'})).extra,
      isEmpty,
    );
    expect(plan('300', 'equal', '').shares, isEmpty);
  });

  test('spent and contributions come from tagged records only; an untagged bill doesn\'t count', () {
    Map<String, dynamic> bill(
      String total, {
      String? tag,
      List<String> refunds = const [],
    }) => {
      'creator': a,
      'revisions': [
        {
          'id': 'r-$total',
          'total': total,
          'paid': {a: total},
          'shares': {a: total},
          'method': 'exact',
          'plan': ?tag,
        },
      ],
      'refunds': [
        for (final f in refunds) {'total': f},
      ],
    };
    Map<String, dynamic> payment(
      String sender,
      String amount,
      String state, {
      String? tag,
    }) => {
      'sender': sender,
      'recipient': a,
      'amount': amount,
      'state': state,
      'plan': ?tag,
    };
    final g = SharedGroup({
      'id': 'g',
      'name': 'Renovation',
      'people': {
        a: {'name': 'Ate', 'active': true},
        b: {'name': 'Kuya', 'active': true},
      },
      'bills': {
        'tiles': bill('3000000', tag: planId, refunds: ['50000']),
        'paint': bill('450075', tag: planId),
        'groceries': bill('250000'),
        'elsewhere': bill(
          '999900',
          tag: '30000000-0000-4000-8000-000000000002',
        ),
      },
      'settlements': {
        's1': payment(b, '2000000', 'confirmed', tag: planId),
        's2': payment(b, '500000', 'pending', tag: planId),
        's3': payment(b, '100000', 'disputed', tag: planId),
        's4': payment(a, '700000', 'confirmed'),
        's5': payment(a, '300000', 'cancelled', tag: planId),
      },
    });
    final list = doc('groupList', {
      'name': 'Appliances',
      'notes': '',
      'plan': planId,
    }, id: 'l1');
    final other = doc('groupList', {
      'name': 'Furniture',
      'notes': '',
      'plan': '',
    }, id: 'l2');
    Map<String, String> thing(
      String name,
      String price,
      String status, {
      String amount = '',
    }) => thingFields({
      'name': name,
      'price': price,
      'status': status,
      'amount': amount,
    });
    final lists = [
      ThingsList(list, [
        item('l1', 'groupList', thing('Fridge', '45999', 'toBuy')),
        item('l1', 'groupList', thing('Fans', '1250.50', 'toBuy', amount: '2')),
        item('l1', 'groupList', thing('Aircon', '38000', 'bought')),
        item('l1', 'groupList', thing('Oven', '', 'toBuy')),
        item('l1', 'groupList', thing('TV', '30000', 'notDoing')),
      ]),
      ThingsList(other, [
        item('l2', 'groupList', thing('Sofa', '20000', 'toBuy')),
      ]),
    ];
    final f = planFigures(g, plan('500000', 'equal', ''), lists);
    expect(f.spent, BigInt.from(2950000 + 450075));
    expect(f.spentBills, unorderedEquals(['tiles', 'paint']));
    expect(f.recorded, {b: BigInt.from(2000000)});
    expect(f.recordedTotal, BigInt.from(2000000));
    expect(f.waiting, {b: BigInt.from(500000)});
    expect(f.still.centavos, p('48500.00'));
    expect(f.still.unpriced, 1);
    expect(f.committed, BigInt.from(2950000 + 450075) + p('48500.00'));
    final pl = plan('500000', 'equal', '');
    expect(planPercent(pl, f), '6%');
  });

  // Keepers and shares not decided yet (review 1 of Simpler groups, R13).
  GroupPlan kept(String keepers, String mode, {String shareMode = 'equal'}) =>
      GroupPlan(
        doc('groupPlan', {
          'name': 'Lola',
          'target': '10000',
          'shareMode': shareMode,
          'shares': '',
          'keepers': keepers,
          'keeperMode': mode,
        }),
        const [],
      );

  test('a contribution split between keepers always adds up to the amount, to the centavo', () {
    final even = kept(writeShares({a: '1', b: '1'}), 'equal');
    expect(contributionSplit(p('100.01'), even), {
      a: p('50.01'),
      b: p('50.00'),
    });
    // A keeper's own money is already with them: only the others get a part.
    expect(contributionSplit(p('100.01'), even, from: a), {b: p('100.01')});
    // Given to some keepers only: the plan's split between them (review 3).
    final three0 = kept(writeShares({a: '1', b: '1', c: '1'}), 'equal');
    expect(contributionSplit(p('100.01'), three0, to: {a, c}), {
      a: p('50.01'),
      c: p('50.00'),
    });
    expect(contributionSplit(p('100.00'), three0, to: {b}), {b: p('100.00')});
    final pct = kept(writeShares({b: '60', a: '40'}), 'percent');
    expect(contributionSplit(p('1000.01'), pct), {
      b: p('600.00'),
      a: p('400.01'),
    });
    final exact = kept(writeShares({a: '7500', b: '2500'}), 'exact');
    expect(contributionSplit(p('100.00'), exact), {
      a: p('75.00'),
      b: p('25.00'),
    });
    final three = kept(writeShares({a: '1', b: '1', c: '1'}), 'equal');
    for (final plan in [even, pct, exact, three]) {
      for (final cents in [1, 2, 3, 99, 100, 101, 333333, 1000001]) {
        final split = contributionSplit(BigInt.from(cents), plan)!;
        expect(split.values.reduce((x, y) => x + y), BigInt.from(cents));
        expect(split.keys.toList(), plan.keepers);
      }
    }
    // No keeper left, nothing to split, or weights that aren't valid.
    expect(
      contributionSplit(
        p('100.00'),
        kept(writeShares({a: '1'}), 'equal'),
        from: a,
      ),
      isNull,
    );
    expect(contributionSplit(BigInt.zero, even), isNull);
    expect(
      contributionSplit(
        p('1.00'),
        kept(writeShares({a: '0', b: '5'}), 'exact'),
      ),
      isNull,
    );
  });

  test('not decided yet: no shares and no extra centavo, and it never splits keepers', () {
    final later = kept('', 'equal', shareMode: 'later');
    expect(later.undecided, isTrue);
    expect(later.shares, isEmpty);
    expect(later.extra, isEmpty);
    expect(ShareMode.keeperModes, isNot(contains(ShareMode.later)));
    expect(kept(writeShares({a: '1'}), 'later').keeperMode, ShareMode.equal);
  });

  test('what a keeper holds: confirmed contributions they got, less what they paid on the plan', () {
    Map<String, dynamic> bill(
      String total,
      Map<String, String> paid, {
      String? tag,
      Map<String, String> back = const {},
    }) => {
      'creator': a,
      'revisions': [
        {
          'id': 'r-$total',
          'total': total,
          'paid': paid,
          'shares': {a: total},
          'method': 'exact',
          'plan': ?tag,
        },
      ],
      'refunds': [
        if (back.isNotEmpty)
          {
            'total': back.values.first,
            'received': back,
            'credits': <String, String>{},
          },
      ],
    };
    Map<String, dynamic> pay(
      String from,
      String to,
      String amount,
      String state, {
      String? tag,
    }) => {
      'sender': from,
      'recipient': to,
      'amount': amount,
      'state': state,
      'plan': ?tag,
    };
    final g = SharedGroup({
      'id': 'g',
      'name': 'Lola',
      'people': {
        a: {'name': 'Ate', 'active': true},
        b: {'name': 'Kuya', 'active': true},
        c: {'name': 'Bunso', 'active': true},
      },
      'bills': {
        'cake': bill('120000', {b: '120000'}, tag: planId, back: {b: '20000'}),
        'lechon': bill('350000', {a: '350000'}, tag: planId),
        'groceries': bill('90000', {b: '90000'}),
      },
      'settlements': {
        's1': pay(c, b, '300000', 'confirmed', tag: planId),
        's2': pay(a, b, '50000', 'pending', tag: planId),
        's3': pay(c, b, '70000', 'confirmed'),
        's4': pay(c, a, '10000', 'confirmed', tag: planId),
      },
    });
    final plan = kept(writeShares({b: '1', a: '1'}), 'equal');
    final h = keeperHolds(g, plan);
    expect(h[b]!.received, p('3000.00'));
    expect(h[b]!.paid, p('1000.00'));
    expect(h[b]!.waiting, p('500.00'));
    expect(h[b]!.holds, p('2000.00'));
    // Ate paid more on the plan than she got: below zero, said, not hidden.
    expect(h[a]!.holds, p('100.00') - p('3500.00'));
    // What Bunso gave Kuya for this plan, for the line under their pair.
    expect(contributionsTo(g, [plan], c, b), [('Lola', p('3000.00'))]);
    expect(contributionsTo(g, [plan], c, a), [('Lola', p('100.00'))]);
    expect(contributionsTo(g, [plan], a, b), isEmpty);
  });

  // Review 4: what each keeper should hold, and spending split by shares.
  test('what each keeper should hold adds up to the target', () {
    final even = kept(writeShares({a: '1', b: '1'}), 'equal');
    expect(keeperShould(even), {a: p('5000.00'), b: p('5000.00')});
    final pct = kept(writeShares({a: '60', b: '40'}), 'percent');
    expect(keeperShould(pct), {a: p('6000.00'), b: p('4000.00')});
    final exact = kept(writeShares({a: '7000', b: '3000'}), 'exact');
    expect(keeperShould(exact), {a: p('7000.00'), b: p('3000.00')});
    expect(keeperShould(kept(writeShares({a: '1', b: '2'}), 'exact')), isNull);
    final three = kept(writeShares({a: '1', b: '1', c: '1'}), 'equal');
    expect(keeperShould(three)!.values.reduce((x, y) => x + y), p('10000.00'));
  });

  test(
    'spending from a plan is split by the planned shares, to the centavo',
    () {
      GroupPlan shares(String mode, String stored) => GroupPlan(
        doc('groupPlan', {
          'name': 'Lola',
          'target': '100',
          'shareMode': mode,
          'shares': stored,
        }),
        const [],
      );
      final exact = shares('exact', writeShares({a: '30', b: '20', c: '50'}));
      final (m1, parts1) = splitByShares(p('10.01'), exact, [a, b, c]);
      expect(m1, 'exact');
      expect(parts1.values.reduce((x, y) => x + y), p('10.01'));
      expect(parts1, {a: p('3.01'), b: p('2.00'), c: p('5.00')});
      // Equal, or not decided yet: equally between the plan's people.
      final (m2, parts2) = splitByShares(p('10.00'), shares('later', ''), [
        a,
        b,
      ]);
      expect(m2, 'equal');
      expect(parts2, {a: p('5.00'), b: p('5.00')});
    },
  );
}
