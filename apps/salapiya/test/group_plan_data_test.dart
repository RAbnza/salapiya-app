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
      sharesText(ShareMode.equal, equalPlanShares(p('500000.00'), [a, b, c]), const {}),
    );
    expect(saved.shares, {a: p('166666.67'), b: p('166666.67'), c: p('166666.66')});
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
    final thirds = percentPlanShares(p('0.10'), {a: '33.33', b: '33.33', c: '33.34'})!;
    expect(thirds.values.reduce((x, y) => x + y), p('0.10'));
    expect(thirds, {a: p('0.04'), b: p('0.03'), c: p('0.03')});
    final saved = plan('1000.01', 'percent', writeShares({a: '50', b: '50'}));
    expect(saved.shares, {a: p('500.01'), b: p('500.00')});
    expect(saved.extra, [a]);
    // Not 100.00, or not a percentage: no shares, nothing guessed.
    expect(percentPlanShares(p('100.00'), {a: '50', b: '49.99'}), isNull);
    expect(percentPlanShares(p('100.00'), {a: '50.001', b: '50'}), isNull);
    expect(plan('100', 'percent', writeShares({a: '60', b: '30'})).shares, isNull);
  });

  test('exact amounts count only when they add up to the target', () {
    expect(
      plan('300', 'exact', writeShares({a: '100', b: '200'})).shares,
      {a: p('100.00'), b: p('200.00')},
    );
    expect(plan('300', 'exact', writeShares({a: '100', b: '150'})).shares, isNull);
    expect(plan('300', 'exact', writeShares({a: '100', b: '200'})).extra, isEmpty);
    expect(plan('300', 'equal', '').shares, isEmpty);
  });

  test('spent and contributions come from tagged records only; an untagged bill doesn\'t count', () {
    Map<String, dynamic> bill(String total, {String? tag, List<String> refunds = const []}) => {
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
    Map<String, dynamic> payment(String sender, String amount, String state, {String? tag}) => {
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
        'elsewhere': bill('999900', tag: '30000000-0000-4000-8000-000000000002'),
      },
      'settlements': {
        's1': payment(b, '2000000', 'confirmed', tag: planId),
        's2': payment(b, '500000', 'pending', tag: planId),
        's3': payment(b, '100000', 'disputed', tag: planId),
        's4': payment(a, '700000', 'confirmed'),
        's5': payment(a, '300000', 'cancelled', tag: planId),
      },
    });
    final list = doc('groupList', {'name': 'Appliances', 'notes': '', 'plan': planId}, id: 'l1');
    final other = doc('groupList', {'name': 'Furniture', 'notes': '', 'plan': ''}, id: 'l2');
    Map<String, String> thing(String name, String price, String status, {String amount = ''}) =>
        thingFields({'name': name, 'price': price, 'status': status, 'amount': amount});
    final lists = [
      ThingsList(list, [
        item('l1', 'groupList', thing('Fridge', '45999', 'toBuy')),
        item('l1', 'groupList', thing('Fans', '1250.50', 'toBuy', amount: '2')),
        item('l1', 'groupList', thing('Aircon', '38000', 'bought')),
        item('l1', 'groupList', thing('Oven', '', 'toBuy')),
        item('l1', 'groupList', thing('TV', '30000', 'notDoing')),
      ]),
      ThingsList(other, [item('l2', 'groupList', thing('Sofa', '20000', 'toBuy'))]),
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
}
