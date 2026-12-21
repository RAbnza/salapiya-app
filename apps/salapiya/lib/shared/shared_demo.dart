import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../app/overview_data.dart' show addCivilDays;
import '../app/overview_demo.dart' show demoSample;
import '../local/finance_domain.dart';
import '../p0/exact_money.dart';
import '../profile/picture_data.dart' show ProfilePicture;
import '../prototype/scenarios.dart';
import 'group_files.dart';
import 'group_polls_data.dart';
import 'group_plan_money.dart';
import 'group_tools.dart';
import 'shared_data.dart';
import 'shared_domain.dart';

/// The demo build's groups: synthetic documents in the server's shape, built
/// with the real split and payment rules and dated relative to today. Nothing
/// is stored, and saving a form here doesn't change the sample.

const demoActor = '00000000-0000-4000-8000-00000000a000';
const _amihan = '10000000-0000-4000-8000-000000000001';
const _nico = '10000000-0000-4000-8000-000000000002';
const _tala = '10000000-0000-4000-8000-000000000003';
const _lola = '10000000-0000-4000-8000-000000000004';
const _marco = '10000000-0000-4000-8000-000000000005';
const _rosa = '10000000-0000-4000-8000-000000000006';
const _jun = '10000000-0000-4000-8000-000000000007';

/// The group the shell's "1 payment to confirm" sits in.
const demoHouseholdId = '20000000-0000-4000-8000-000000000001';

/// The Household's plan and repeating bill (0.8, Groups as a shared space).
const demoPlanId = '30000000-0000-4000-8000-000000000001';
const demoTemplateId = '30000000-0000-4000-8000-000000000002';

/// A group's tools in the demo: the Household's lists, tasks, notes, plan
/// and repeating bill, dated around [today]; the other groups have none.
/// Kept in memory until the app closes, like Groceries' sample.
MemoryGroupTools demoGroupTools(String groupId, String today) {
  final m = MemoryGroupTools(groupId, actor: demoActor);
  if (groupId != demoHouseholdId) return m;
  String user(String person) => person == _amihan ? demoActor : '$person-user';
  String day(int offset) => addCivilDays(today, offset);
  m.seedList(
    'groupPlan',
    {
      'name': 'Lola’s birthday',
      'target': '10000',
      'shareMode': 'equal',
      'shares': '$_amihan=3333.34,$_nico=3333.33,$_tala=3333.33',
      'notes': 'Dinner and a small party at Tita Rosa’s for Lola’s 80th.',
      // You and Nico keep the money, split evenly (R13).
      'keepers': '$_amihan=1,$_nico=1',
      'keeperMode': 'equal',
    },
    id: demoPlanId,
    by: user(_nico),
  );
  // My own contribution as one of its keepers (review 4, R16): already with
  // me, so it's a record on the plan, not a payment.
  final ownList = m.seedList('groupPlanOwn', {
    'plan': demoPlanId,
  }, by: user(_amihan));
  m.seedItem(ownList, {
    'amount': '2000',
    'date': day(-6),
    'notes': 'From my November salary',
  }, by: user(_amihan));
  // A plan still being worked out: no target, shares not decided (R13).
  m.seedList('groupPlan', {
    'name': 'House repairs',
    'target': '',
    'shareMode': 'later',
    'shares': '',
    'notes': 'The roof and the gate, before the rains.',
    'keepers': '$_nico=1',
    'keeperMode': 'equal',
  }, by: user(_nico));
  final lines = <String, String>{};
  for (final (i, (name, amount)) in const [
    ('Food', '6500'),
    ('Venue and chairs', '2000'),
    ('Decorations', '1500'),
  ].indexed) {
    lines[name] = m.seedItem(demoPlanId, {
      'name': name,
      'amount': amount,
      'position': '$i',
    }, by: user(_nico));
  }
  final party = m.seedList('groupList', {
    'name': 'For Lola’s party',
    'notes': '',
    'plan': demoPlanId,
  }, by: user(_tala));
  for (final (name, price, status, handler, priority, line) in const [
    ('Cake', '1200', 'toBuy', _tala, 'high', 'Food'),
    ('Lechon', '3500', 'toBuy', _nico, 'normal', 'Food'),
    ('Balloons', '450', 'bought', _amihan, 'low', 'Decorations'),
    ('Chair rental', '800', 'notDoing', '', 'normal', 'Venue and chairs'),
    ('Candles', '', 'toBuy', '', 'low', 'Decorations'),
  ]) {
    m.seedItem(
      party,
      thingFields({
        'name': name,
        'amount': '1',
        'unit': 'pc',
        'price': price,
        'status': status,
        'handler': handler,
        'priority': priority,
        // Its Planned spending line (16.5 review).
        'line': lines[line]!,
      }),
      by: user(_tala),
    );
  }
  final house = m.seedList('groupList', {
    'name': 'For the house',
    'notes': '',
    'plan': '',
  });
  m.seedItem(
    house,
    thingFields({
      'name': 'Range hood',
      'price': '8500',
      'handler': _nico,
      'link': 'https://example.com/range-hood',
    }),
    by: user(_nico),
  );
  final shop = m.seedList('grocery', {
    'name': 'Weekly groceries',
    'store': 'Puregold',
    'date': day(2),
    'notes': '',
    'status': 'open',
    'source': '',
  }, by: user(_tala));
  for (final (name, amount, unit, price, done) in const [
    ('Rice', '5', 'kg', '56', false),
    ('Eggs', '1', 'dozen', '95', true),
    ('Cooking oil', '1', 'L', '120', false),
  ]) {
    m.seedItem(
      shop,
      {
        'name': name,
        'amount': amount,
        'unit': unit,
        'aisle': '',
        'notes': '',
        'price': price,
        'food': '',
        'from': '',
        'position': '',
      },
      by: user(_tala),
      done: done,
    );
  }
  final tasks = m.seedList('groupTasks', const {'name': 'Tasks'});
  for (final (title, who, due, done, priority) in [
    ('Call the plumber', _amihan, day(-1), false, 'high'),
    ('Order the cake', _tala, day(2), false, 'normal'),
    ('Pick up Lola', '', day(5), false, 'low'),
    ('Book the venue', _nico, day(-2), true, 'normal'),
  ]) {
    m.seedItem(
      tasks,
      taskFields({
        'title': title,
        'assignee': who,
        'due': due,
        'priority': priority,
      }),
      by: user(_nico),
      done: done,
    );
  }
  final notes = m.seedList('groupNotes', const {'name': 'Notes'});
  m.seedItem(
    notes,
    noteFields({
      'title': 'Plumber',
      'text':
          '# Mang Ben\n0917 555 0134. Free on weekends.\n- Fixed the sink in March\n\n# The gate\nIt sticks at the bottom hinge:\n[file:${_gate.object}]\n[ ] Ask about the gate\n[x] Get a quote',
      'links': 'https://example.com/mang-ben',
      'pinned': 'true',
      'files': writeFiles([_gate, _quote]),
    }),
    by: user(_nico),
  );
  m.seedItem(
    notes,
    noteFields({
      'title': 'Party guest list',
      'text': 'Tita Rosa, Tito Jun, the Santos family, Lola’s church friends.',
    }),
    by: user(_tala),
  );
  // Polls & Questions (Simpler groups): a poll Amihan hasn't voted on, so it
  // shows in Needs you, and a question Tala answered. Their change rows are
  // seeded as the server writes them.
  final poll = m.seedList('groupPoll', {
    'name': 'Where do we hold Lola’s party?',
    'details': 'Saturday the 12th, lunch.',
    'multi': 'false',
    'shown': 'true',
    'closes': day(5),
    'round': '1',
    'files': '',
  }, by: user(_nico));
  m.seedItem(poll, {
    'type': 'change',
    'name': '',
    'option': '',
    'round': '',
    'what': 'started',
    'before': '',
    'after': '',
    'position': '',
    'files': '',
  }, by: user(_nico));
  final rosa = m.seedItem(
    poll,
    optionFields('Tita Rosa’s house', 0, files: _venue.line),
    by: user(_nico),
  );
  m.seedItem(poll, optionFields('A restaurant', 1), by: user(_nico));
  m.seedItem(poll, voteFields(rosa, '1'), by: user(_nico));
  m.seedItem(poll, voteFields(rosa, '1'), by: user(_tala));
  final ladder = m.seedList('groupQuestion', {
    'name': 'Who has the ladder?',
    'details': '',
    'answer': '',
    'files': '',
  }, by: user(_tala));
  m.seedItem(ladder, {
    'type': 'change',
    'text': '',
    'about': '',
    'what': 'asked',
    'before': '',
    'after': '',
    'files': '',
  }, by: user(_tala));
  m.seedItem(
    ladder,
    replyFields('It’s at Tita Rosa’s, behind the gate.', files: _gate.line),
    by: user(_nico),
  );
  _seedRenovation(m, today, user);
  m.seedList('billTemplate', {
    'title': 'Home internet',
    'amount': '1699',
    'payer': _amihan,
    'split': 'exact',
    'repeat': 'monthly',
    'day': '${int.parse(day(-30).substring(8))}',
    'category': '',
    'notes': '',
    'start': day(-90),
    'shares': '$_amihan=699.00,$_nico=500.00,$_tala=500.00',
  }, id: demoTemplateId);
  return m;
}

/// Plans paid over time (16.5, R17) in the demo: the renovation from my
/// family's sheet, started two months before [today], with its accounts, the
/// loan, items paid over months, each pledge and a few ticked months. No bill
/// or payment is added, so every balance elsewhere stays as it was.
void _seedRenovation(
  MemoryGroupTools m,
  String today,
  String Function(String) user,
) {
  final start = (PlanMonth.parse(today) ?? const PlanMonth(2026, 11)).plus(-2);
  String month(int n) => start.plus(n).day;
  const stoves = '30000000-0000-4000-8000-0000000000a1';
  final plan = m.seedList('groupPlan', {
    'name': 'House renovation',
    'target': '270000',
    'shareMode': 'equal',
    'shares': '$_amihan=90000.00,$_nico=90000.00,$_tala=90000.00',
    'notes': 'Moving into the new house: the kitchen, the gate and what we need on moving day.',
    'keepers': '$_amihan=1',
    'keeperMode': 'equal',
    'start': start.day,
    'budget': '300000',
    'budgets': '$_tala=20000.00',
  }, by: user(_amihan));
  String account(Map<String, String> f) => m.seedList(
    'groupPlanAccount',
    accountFields({'plan': plan, ...f}),
    by: user(_amihan),
  );
  final card = account({
    'type': 'card',
    'name': 'Card paid in full',
    'holder': _tala,
    'budget': '10000',
  });
  final bnpl = account({
    'type': 'later',
    'name': 'Card buy now, pay later',
    'holder': _nico,
    'months': '3',
    'budget': '50000',
  });
  final spay = account({
    'type': 'later',
    'name': 'SPayLater 12 months',
    'holder': _amihan,
    'months': '12',
    'budget': '50000',
  });
  final loan = account({
    'type': 'loan',
    'name': 'Ready Cash Loan',
    'holder': _tala,
    'amount': '80000',
    'received': month(0),
    'first': month(1),
    'months': '24',
    'monthly': '4133.32',
    'split': 'equal',
    'keeper': _amihan,
  });
  account({'type': 'cash', 'name': 'Cash', 'budget': '200000'});
  final kitchen = m.seedList('groupList', {
    'name': 'Kitchen and the gate',
    'notes': '',
    'plan': plan,
  }, by: user(_amihan));
  final moving = m.seedList('groupList', {
    'name': 'Moving day',
    'notes': '',
    'plan': plan,
  }, by: user(_tala));
  // Its Planned spending lines (16.5 review), each item on one.
  final lines = <String, String>{};
  for (final (i, (name, amount)) in const [
    ('Kitchen and the gate', '200000'),
    ('Furniture', '60000'),
    ('Utilities and fees', '25000'),
    ('Moving day', '20000'),
  ].indexed) {
    lines[name] = m.seedItem(plan, {
      'name': name,
      'amount': amount,
      'position': '$i',
    }, by: user(_amihan));
  }
  String lineOf(String name) =>
      lines[switch (name) {
        'Meralco' ||
        'Association dues' ||
        'Internet connection' ||
        'Processing fee' => 'Utilities and fees',
        'Dining set' ||
        'Sofa bed' ||
        'Living room cabinet' ||
        'Kitchen mirror' ||
        'Lamp stand' => 'Furniture',
        'Aircon transfer' ||
        'Trash can' ||
        'Wall clock' ||
        'Lalamove' ||
        'Delivery fee' ||
        'Toothbrush rack' ||
        'Solignum' => 'Moving day',
        _ => 'Kitchen and the gate',
      }]!;
  void item(String list, Map<String, String> f, {String status = 'toBuy'}) =>
      m.seedItem(
        list,
        thingFields({
          'status': status,
          'date': month(0),
          'line': lineOf(f['name']!),
          ...f,
        }),
        by: user(_amihan),
      );
  for (final (name, price, phase) in const [
    ('Kitchen renovation', '90000', 'Pre-move'),
    ('Front gate renovation', '50000', 'Pre-move'),
    ('Kitchen extension', '20000', 'Pre-move'),
    ('Meralco', '10500', 'Pre-move'),
    ('Association dues', '5785.31', 'Pre-move'),
    ('Internet connection', '2800', 'Pre-move'),
    ('Processing fee', '2500', 'Pre-move'),
    ('Door hamba', '3000', 'Pre-move'),
    ('Screen door', '8500', 'Pre-move'),
    ('Miscellaneous', '7000', 'Pre-move'),
  ]) {
    item(kitchen, {
      'name': name,
      'price': price,
      'phase': phase,
      'store': 'Others',
    });
  }
  for (final (name, price, store) in const [
    ('Aircon transfer', '14000', 'Others'),
    ('Dining set', '18000', 'Rosario Store 1'),
    ('Trash can', '780', 'Emporium'),
    ('Wall clock', '465', 'Emporium'),
    ('Lalamove', '1198', 'Others'),
    ('Delivery fee', '300', 'Rosario Store 1'),
    ('Toothbrush rack', '218', 'Shopee'),
    ('Solignum', '700', 'Shopee'),
  ]) {
    item(moving, {
      'name': name,
      'price': price,
      'store': store,
      'phase': 'Moving day',
    });
  }
  for (final (name, price) in const [
    ('Address plate', '1241'),
    ('Gate lamp', '1152'),
    ('Door bell', '742'),
  ]) {
    item(kitchen, {
      'name': name,
      'price': price,
      'account': card,
      'store': 'Shopee',
      'phase': 'Pre-move',
    });
  }
  for (final (name, price, monthly) in const [
    ('Sofa bed', '14999', '4999.67'),
    ('Living room cabinet', '8999', '2999.67'),
    ('Kitchen mirror', '1596', '532'),
  ]) {
    item(moving, {
      'name': name,
      'price': price,
      'account': bnpl,
      'months': '3',
      'monthly': monthly,
      'first': month(3),
      'store': 'IKEA',
      'phase': 'Post-move essentials',
    });
  }
  for (final (name, price, monthly) in const [
    ('Shower heater', '4541.61', '512.16'),
    ('Stove', '3150.55', '355.29'),
    ('Dish rack', '2426.93', '273.69'),
    ('CCTV', '2072.88', '233.76'),
    ('Lamp stand', '1699', '191.60'),
  ]) {
    item(kitchen, {
      'name': name,
      'price': price,
      'account': spay,
      'months': '12',
      'monthly': monthly,
      'store': 'Shopee',
      'phase': 'Pre-move',
      if (name == 'Stove') 'options': stoves,
      if (name == 'Stove') 'final': 'true',
    });
  }
  // Two stoves compared, the Shopee one chosen; and Tala's own bed frame.
  m.seedItem(
    kitchen,
    thingFields({
      'name': 'Stove',
      'price': '4100',
      'store': 'Emporium',
      'status': 'toBuy',
      'phase': 'Pre-move',
      'options': stoves,
    }),
    by: user(_amihan),
  );
  m.seedItem(
    moving,
    thingFields({
      'name': 'Bed frame',
      'price': '5999',
      'store': 'IKEA',
      'person': _tala,
      'phase': 'Post-move essentials',
      'status': 'toBuy',
    }),
    by: user(_tala),
  );
  // Each pledge: mine and Tala's typed, Nico's spread over months.
  final pledges = m.seedList('groupPlanPledge', {
    'plan': plan,
  }, by: user(_amihan));
  void pledge(String who, Map<PlanMonth, BigInt> months) => m.seedItem(
    pledges,
    {'person': who, 'schedule': writeSchedule(months)},
    by: user(who),
  );
  BigInt pesos(int v) => BigInt.from(v) * BigInt.from(100);
  pledge(_amihan, {
    start: pesos(58000),
    start.plus(1): pesos(20000),
    start.plus(3): pesos(12000),
  });
  pledge(_nico, {
    start: pesos(40000),
    ...spreadEvenly(pesos(40000), start.plus(2), 10),
    ...spreadEvenly(pesos(10000), start.plus(12), 5),
  });
  pledge(_tala, {
    start: pesos(50000),
    start.plus(2): pesos(30000),
    start.plus(6): pesos(10000),
  });
  // What I've put in as its keeper, and the months already handed over.
  final own = m.seedList('groupPlanOwn', {'plan': plan}, by: user(_amihan));
  for (final (amount, n) in const [('58000', 0), ('21377.78', 1)]) {
    m.seedItem(own, {
      'amount': amount,
      'date': addCivilDays(month(n), 3),
      'notes': '',
    }, by: user(_amihan));
  }
  for (final a in [spay, loan]) {
    m.seedItem(
      a,
      {'month': month(1), 'bill': ''},
      by: user(_amihan),
      done: true,
    );
  }
}

const demoNewGroupId = '20000000-0000-4000-8000-000000000005';

// The demo's attachments (R14): two pictures drawn on first read and a
// small PDF, kept in memory like the rest of the sample.
const _gate = GroupFile(
  id: '40000000-0000-4000-8000-000000000001',
  ext: 'png',
  bytes: 48000,
  name: 'Gate.png',
);
const _venue = GroupFile(
  id: '40000000-0000-4000-8000-000000000002',
  ext: 'png',
  bytes: 52000,
  name: 'Tita Rosa’s garden.png',
);
const _quote = GroupFile(
  id: '40000000-0000-4000-8000-000000000003',
  ext: 'pdf',
  bytes: 612,
  name: 'Quote from Mang Ben.pdf',
);

/// The demo's store, with its sample files.
MemoryAttachments demoAttachments() => MemoryAttachments(
  seeded: {
    _gate.object: () => _drawn(0xFF6B8F71, 0xFF2F4A35),
    _venue.object: () => _drawn(0xFFE0A458, 0xFF8C5A2B),
    _quote.object: () async => Uint8List.fromList(utf8.encode(_samplePdf)),
  },
);

/// A plain sample picture: a band of two colours and a circle.
Future<Uint8List> _drawn(int top, int bottom) async {
  const w = 480.0, h = 320.0;
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  final paint = ui.Paint()
    ..shader = ui.Gradient.linear(
      const ui.Offset(0, 0),
      const ui.Offset(0, h),
      [ui.Color(top), ui.Color(bottom)],
    );
  canvas.drawRect(const ui.Rect.fromLTWH(0, 0, w, h), paint);
  canvas.drawCircle(
    const ui.Offset(w * 0.7, h * 0.35),
    h * 0.18,
    ui.Paint()..color = ui.Color(top).withValues(alpha: 0.6),
  );
  final image = await recorder.endRecording().toImage(w.toInt(), h.toInt());
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

const _samplePdf = '''%PDF-1.4
1 0 obj << /Type /Catalog /Pages 2 0 R >> endobj
2 0 obj << /Type /Pages /Kids [3 0 R] /Count 1 >> endobj
3 0 obj << /Type /Page /Parent 2 0 R /MediaBox [0 0 300 144] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >> endobj
4 0 obj << /Length 58 >> stream
BT /F1 18 Tf 24 72 Td (Quote: gate repair, P4,500) Tj ET
endstream endobj
5 0 obj << /Type /Font /Subtype /Type1 /BaseFont /Helvetica >> endobj
trailer << /Root 1 0 R >>
%%EOF
''';

class _Group {
  _Group(
    this.today,
    this.id,
    String name,
    Map<String, (String, String)> people, {
    bool archived = false,
    this.owner = _amihan,
    int started = -240,
  }) : data = {
         'id': id,
         'name': name,
         'owner': owner,
         'version': 1,
         'complete': true,
         'archived': archived,
         'people': {
           for (final p in people.entries)
             p.key: {
               'name': p.value.$1,
               'user': _user(p.key, p.value.$2),
               'kind': p.value.$2,
               'active': true,
               'intervals': <SharedJson>[],
               'entitled': const [],
             },
         },
         'bills': <String, dynamic>{},
         'settlements': <String, dynamic>{},
         'activity': <Map<String, dynamic>>[],
       } {
    log('create', started, nextId, by: owner);
    _interval(owner, {'joined': at(started), 'role': 'owner'});
    for (final p in people.entries) {
      if (p.key == owner) continue;
      if (p.value.$2 == 'manual') {
        log('manual', started + 1, nextId, by: owner);
      } else {
        log('invite', started, nextId, by: owner);
        log('accept', started + 1, nextId, by: p.key);
        _interval(p.key, {
          'joined': at(started + 1),
          'role': 'member',
          'historyPolicy': 1,
        });
      }
    }
  }
  final String today, id, owner;
  final SharedJson data;
  var n = 0;

  static String? _user(String person, String kind) => kind == 'manual'
      ? null
      : person == _amihan
      ? demoActor
      : '$person-user';

  void _interval(String person, SharedJson entry) =>
      ((data['people'] as Map)[person]['intervals'] as List).add(entry);

  String get nextId =>
      '${id.substring(0, 24)}${(++n).toRadixString(16).padLeft(12, '0')}';
  String day(int offset) => addCivilDays(today, offset);
  String at(int offset) => '${day(offset)} 09:00:00+08';
  SharedGroup get group => SharedGroup(data);

  /// One line of the group's history, by the person who did it.
  void log(String op, int offset, String id, {String? reason, String? by}) {
    (data['activity'] as List).add({
      'id': id,
      'op': op,
      'actor': (data['people'] as Map)[by ?? owner]?['user'],
      'at': at(offset),
      'reason': reason,
    });
    data['version'] = (data['version'] as int) + 1;
  }

  /// [person] leaves. Their history and balance stay (DOMAIN_RULES §51).
  void leave(String person, int offset, String reason) {
    final p = (data['people'] as Map)[person] as Map;
    p['active'] = false;
    p['entitled'] = (data['bills'] as Map).keys.toList();
    _interval(person, {
      'left': at(offset),
      'actor': p['user'],
      'reason': reason,
    });
    log('leave', offset, nextId, reason: reason, by: person);
  }

  /// The account behind [person] was deleted, as the server records it: the
  /// bills and the balance stay, and only the name and access change.
  void deleteAccount(String person, int offset) {
    final p = (data['people'] as Map)[person] as Map;
    p
      ..['name'] = 'Deleted participant'
      ..['user'] = null
      ..['kind'] = 'deleted'
      ..['active'] = false
      ..['entitled'] = (data['bills'] as Map).keys.toList();
    _interval(person, {
      'left': at(offset),
      'reason': 'Provider identity deleted',
    });
    log(
      'identity_deleted',
      offset,
      nextId,
      reason: 'Shared evidence retained; ownerless administration archived',
    );
  }

  /// [next] becomes the owner, and the owner before them a member.
  void transfer(String next, int offset, String reason) {
    final was = data['owner'] as String;
    data['owner'] = next;
    final actor = (data['people'] as Map)[was]['user'];
    _interval(was, {
      'role': 'member',
      'changedAt': at(offset),
      'actor': actor,
      'reason': reason,
    });
    _interval(next, {
      'role': 'owner',
      'changedAt': at(offset),
      'actor': actor,
      'reason': reason,
    });
    log('transfer', offset, nextId, reason: reason, by: was);
  }

  /// Puts the history in order: each line was added as the sample was built.
  void finish() {
    (data['activity'] as List).sort(
      (a, b) => (a['at'] as String).compareTo(b['at'] as String),
    );
  }

  /// One revision through the rules: both axes must equal the total, and an
  /// equal split is the rule's own.
  SharedJson revision(
    String name,
    int offset,
    String total,
    Map<String, String> paid, {
    Iterable<String>? equal,
    Map<String, String>? exact,
    String? reason,
  }) {
    final minor = parsePhp(total);
    final people = group.people;
    final payers = <String, String>{
      for (final p in people.keys) p: '${parsePhp(paid[p] ?? '0')}',
    };
    final shares = exact == null
        ? equalShares(minor, equal ?? people.keys)
        : {for (final e in exact.entries) e.key: '${parsePhp(e.value)}'};
    validateSharedAxis(payers, people, minor);
    validateSharedAxis(shares, people, minor);
    return {
      'id': nextId,
      'name': name,
      'date': day(offset),
      'total': '$minor',
      'paid': payers,
      'shares': shares,
      'method': exact == null ? 'equal' : 'exact',
      'reason': reason,
      'actor': demoActor,
      'at': at(offset),
    };
  }

  String bill(
    String name,
    int offset,
    String total,
    Map<String, String> paid, {
    Iterable<String>? equal,
    Map<String, String>? exact,
    String creator = _amihan,
  }) {
    final first = revision(
      name,
      offset,
      total,
      paid,
      equal: equal,
      exact: exact,
    );
    final id = first['id'] as String;
    (data['bills'] as Map)[id] = {
      'creator': creator,
      'revisions': [first],
      'refunds': <SharedJson>[],
    };
    log('bill', offset, id, by: creator);
    return id;
  }

  void correct(String bill, SharedJson next, int offset, {String? by}) {
    ((data['bills'] as Map)[bill]['revisions'] as List).add(next);
    log(
      'correct',
      offset,
      next['id'] as String,
      reason: next['reason'] as String?,
      by: by,
    );
  }

  void refund(
    String bill,
    int offset,
    String total,
    Map<String, String> received,
    Map<String, String> credits,
    String reason,
  ) {
    final minor = parsePhp(total);
    final back = {
      for (final e in received.entries) e.key: '${parsePhp(e.value)}',
    };
    final parts = {
      for (final e in credits.entries) e.key: '${parsePhp(e.value)}',
    };
    validateSharedAxis(back, group.people, minor);
    validateSharedAxis(parts, group.people, minor);
    final id = nextId;
    ((data['bills'] as Map)[bill]['refunds'] as List).add({
      'id': id,
      'date': day(offset),
      'total': '$minor',
      'received': back,
      'credits': parts,
      'reason': reason,
      'actor': demoActor,
      'at': at(offset),
    });
    log('refund', offset, id, reason: reason);
  }

  /// A logged payment, applied by the rule, then taken through [states].
  String payment(
    String sender,
    String recipient,
    int offset,
    String amount, {
    List<(String state, String? reason)> states = const [],
    bool manual = false,
    String? confirmedFor,
  }) {
    final minor = parsePhp(amount);
    final applied = group.settlementAllocation(sender, recipient, minor);
    final id = nextId;
    final people = data['people'] as Map;
    // The owner logs and answers for someone who isn't registered.
    String? user(String person) => people[person]['kind'] == 'registered'
        ? people[person]['user'] as String?
        : people[owner]['user'] as String?;
    final events = <SharedJson>[
      {'state': 'pending', 'actor': user(sender), 'at': at(offset)},
    ];
    log(
      'report',
      offset,
      id,
      by: people[sender]['kind'] == 'registered' ? sender : owner,
    );
    for (final (state, reason) in states) {
      // [confirmedFor] is an admin who confirmed it for the recipient.
      final behalf = state == 'confirmed' ? confirmedFor : null;
      final by = state == 'cancelled' ? sender : behalf ?? recipient;
      final event = nextId;
      events.add({
        'id': event,
        'state': state,
        'actor': user(by),
        'reason': reason,
        'at': at(offset),
        'manual': manual,
        if (behalf != null) ...{
          'onBehalf': recipient,
          'by': behalf,
          'as': 'admin',
        },
      });
      log(
        'resolve',
        offset,
        event,
        reason: reason,
        by: people[by]['kind'] == 'registered' ? by : owner,
      );
    }
    (data['settlements'] as Map)[id] = {
      'id': id,
      'sender': sender,
      'recipient': recipient,
      'amount': '$minor',
      'date': day(offset),
      'allocations': applied['allocations'],
      'advance': applied['advance'],
      'acknowledge': applied['advance'] != '0' || applied['overNet'] == true,
      'state': states.isEmpty ? 'pending' : states.last.$1,
      'manual': manual,
      'events': events,
    };
    return id;
  }
}

/// Everyone's records, oldest first, so each payment applies to what was
/// owed when it was logged.
List<SharedGroup> demoSharedGroups(String today, {bool empty = false}) {
  if (empty) return const [];
  final home = _Group(today, demoHouseholdId, 'Household', {
    _amihan: ('Amihan', 'registered'),
    _nico: ('Nico', 'registered'),
    _tala: ('Tala', 'registered'),
    _lola: ('Lola Ines', 'manual'),
    _rosa: ('Rosa', 'registered'),
  });
  // Nico helps run it: an admin, so the roles show. No money changes.
  home.data['admins'] = [_nico];
  home._interval(_nico, {'adminAt': home.at(-200), 'admin': true});
  const adults = [_amihan, _nico, _tala];
  const everyone = [_amihan, _nico, _tala, _lola];
  // Rosa left with a balance: leaving doesn't forgive it.
  home.bill(
    'Moving truck',
    -44,
    '1500.00',
    {_amihan: '1500.00'},
    equal: const [_amihan, _rosa],
  );
  home.leave(_rosa, -42, 'Moved out in September');
  home.bill('Electricity', -40, '3100.00', {
    _amihan: '3100.00',
  }, equal: everyone);
  home.bill(
    'Groceries',
    -33,
    '2450.75',
    {_tala: '2450.75'},
    equal: adults,
    creator: _tala,
  );
  home.bill(
    'Home internet',
    -30,
    '1699.00',
    {_amihan: '1699.00'},
    exact: {_amihan: '699.00', _nico: '500.00', _tala: '500.00'},
  );
  // Nico, an admin, confirmed this one for the user, who hasn't yet.
  home.payment(
    _tala,
    _amihan,
    -25,
    '400.00',
    states: [('confirmed', 'Tala showed me the GCash receipt')],
    confirmedFor: _nico,
  );
  home.payment(
    _nico,
    _amihan,
    -22,
    '100.00',
    states: [('confirmed', null), ('reversed', 'Sent it to the wrong person')],
  );
  home.bill('Dinner for Lola', -20, '4000.00', {
    _amihan: '1500.00',
    _nico: '2500.00',
  }, equal: everyone);
  home.payment(
    _lola,
    _amihan,
    -18,
    '775.00',
    states: [('confirmed', null)],
    manual: true,
  );
  home.payment(
    _tala,
    _nico,
    -16,
    '150.00',
    states: [('cancelled', 'Logged the wrong amount')],
  );
  home.payment(
    _nico,
    _amihan,
    -14,
    '200.00',
    states: [('disputed', 'Nothing arrived in my account')],
  );
  final water = home.bill('Water bill', -12, '980.00', {
    _amihan: '980.00',
  }, equal: adults);
  home.correct(
    water,
    home.revision(
      'Water bill',
      -12,
      '1080.00',
      {_amihan: '1080.00'},
      equal: adults,
      reason: 'Typed the wrong amount',
    ),
    -11,
  );
  final party = home.bill('Party supplies', -9, '1800.00', {
    _amihan: '1800.00',
  }, equal: adults);
  home.refund(
    party,
    -5,
    '300.00',
    {_amihan: '300.00'},
    {_amihan: '100.00', _nico: '100.00', _tala: '100.00'},
    'Returned the balloons',
  );
  // Corrected after the user added them to Money, so My Records has one to
  // look at and one the user decided to keep. The amounts stay the same.
  for (final (name, total, reason) in const [
    ('Weekly market', '1000.00', 'Added the store’s name'),
    ('Car repair', '6000.00', 'Added the shop’s receipt'),
  ]) {
    final id = home.bill(
      name,
      -3,
      total,
      {_nico: total},
      equal: adults,
      creator: _nico,
    );
    home.correct(
      id,
      home.revision(
        name,
        -3,
        total,
        {_nico: total},
        equal: adults,
        reason: reason,
      ),
      -2,
      by: _nico,
    );
  }
  // The Overview's "Tala reported a payment".
  home.payment(_tala, _amihan, -2, '500.00');
  home.payment(_amihan, _nico, -1, '150.00');
  // One invitation still open, one long past its seven days.
  home.log('invite', -2, home.nextId);
  home.log('invite', -30, home.nextId);
  // A shared space (0.8): every tool on, and Lola's party as a plan with two
  // of its bills and Tala's ₱400 tagged to it. Tags change no balance.
  home.data['tools'] = ['lists', 'tasks', 'plan', 'notes', 'polls'];
  for (final b in (home.data['bills'] as Map).values) {
    final last = (b['revisions'] as List).last as Map;
    if (const ['Dinner for Lola', 'Party supplies'].contains(last['name'])) {
      last['plan'] = demoPlanId;
    }
  }
  for (final s in (home.data['settlements'] as Map).values) {
    if (s['sender'] == _tala && s['amount'] == '40000') s['plan'] = demoPlanId;
  }

  final trip = _Group(
    today,
    '20000000-0000-4000-8000-000000000002',
    'Boracay trip',
    {
      _amihan: ('Amihan', 'registered'),
      _tala: ('Tala', 'registered'),
      _marco: ('Marco', 'registered'),
      _jun: ('Jun', 'registered'),
    },
    // The user is a member here, not the owner.
    owner: _marco,
  );
  const friends = [_amihan, _tala, _marco];
  trip.bill(
    'Hotel, two nights',
    -60,
    '8400.00',
    {_marco: '8400.00'},
    equal: friends,
    creator: _marco,
  );
  trip.bill(
    'Island hopping',
    -59,
    '3600.00',
    {_tala: '1800.00', _marco: '1800.00'},
    equal: friends,
    creator: _tala,
  );
  trip.bill('Dinner by the beach', -58, '2760.00', {
    _amihan: '2760.00',
  }, equal: friends);
  trip.bill(
    'Van rental',
    -57,
    '1200.00',
    {_tala: '1200.00'},
    equal: const [_amihan, _tala, _jun],
    creator: _tala,
  );
  // Jun's account was deleted later. The bill and his balance stay.
  trip.deleteAccount(_jun, -40);

  final reunion = _Group(
    today,
    '20000000-0000-4000-8000-000000000003',
    'Reunion 2025',
    {_amihan: ('Amihan', 'registered'), _nico: ('Nico', 'registered')},
    archived: true,
    owner: _nico,
  );
  reunion.transfer(_amihan, -210, 'Amihan is keeping the records now');
  reunion.bill(
    'Venue',
    -200,
    '5000.00',
    {_amihan: '5000.00'},
    equal: const [_amihan, _nico],
  );
  reunion.payment(
    _nico,
    _amihan,
    -190,
    '2500.00',
    states: [('confirmed', null)],
  );
  reunion.log('archive', -180, reunion.nextId, reason: 'Reunion is over');

  // Left: a partial copy, as the server keeps it for a former member.
  final left = _Group(
    today,
    '20000000-0000-4000-8000-000000000004',
    'Old apartment',
    {_amihan: ('Amihan', 'registered'), _tala: ('Tala', 'registered')},
  );
  left.bill(
    'Move-out cleaning',
    -120,
    '1600.00',
    {_tala: '1600.00'},
    equal: const [_amihan, _tala],
    creator: _tala,
  );
  left.data
    ..['complete'] = false
    ..['version'] = null
    ..['owner'] = _tala
    ..['activity'] = const <SharedJson>[];
  (left.data['people'] as Map)[_amihan]['active'] = false;

  final fresh = _Group(today, demoNewGroupId, 'New group', {
    _amihan: ('Amihan', 'registered'),
  });
  home.finish();
  trip.finish();
  reunion.finish();
  fresh.finish();
  return [
    for (final g in [home, trip, reunion, left, fresh]) g.group,
  ];
}

/// The bill a queued or refused sample command adds.
String _demoCommand(String group, String name, String today) => jsonEncode({
  'contract': 3,
  'group': group,
  'op': 'bill',
  'version': 1,
  'values': {
    'name': name,
    'date': today,
    'total': '180000',
    'paid': {_amihan: '180000'},
    'shares': {_amihan: '60000', _nico: '60000', _tala: '60000'},
    'method': 'equal',
  },
});

/// [pictureOf] gives a group's own picture (Profile picture review 1).
SharedSource demoSharedSource(
  PrototypeSession session, {
  ProfilePicture? Function(SharedGroup g)? pictureOf,
}) {
  final today = civilToday();
  final empty = session.empty;
  final groups = demoSharedGroups(today, empty: empty);
  final sample = demoSample(today, empty: empty);
  final current = [
    for (final r in sample.current)
      if (r.values.containsKey('sharedGroup')) r,
  ];
  return SharedSource(
    today: today,
    groups: groups,
    groupPictures: {
      if (pictureOf != null)
        for (final g in groups) g.id: ?pictureOf(g),
    },
    current: current,
    reviews: empty ? const [] : demoSharedReviews(today, current),
    accountName: (id) =>
        sample.accounts.where((a) => a.id == id).firstOrNull?.name,
    loaded: true,
    connected: true,
    online: session.scenario != OverviewScenario.waiting,
    complete: session.complete,
    hidden: session.hideAmounts,
    amount: session.amount,
    writer: const DemoSharedWriter(),
    profileName: session.profile.name,
    actor: demoActor,
    pendingCount: session.pending ? 1 : 0,
    needsReview: session.needsReview,
    syncLabel: session.syncLabel,
    demo: true,
    drafts: empty
        ? const []
        : [
            {
              'id': 'demo-draft',
              'group_id': demoHouseholdId,
              'payload': jsonEncode({
                'title': 'Add shared expense',
                'op': 'bill',
                'fields': {'name': 'Gas refill', 'total': '950.00'},
              }),
            },
          ],
    intents: [
      if (session.pending)
        {
          'id': 'demo-queued',
          'group_id': demoHouseholdId,
          'state': 'pending',
          'payload': _demoCommand(demoHouseholdId, 'Birthday cake', today),
        },
      if (session.needsReview)
        {
          'id': 'demo-refused',
          'group_id': demoHouseholdId,
          'state': 'review',
          'reason': 'Group changed; refresh and review',
          'payload': _demoCommand(demoHouseholdId, 'Birthday cake', today),
        },
    ],
  );
}

/// The demo's forms run the same checks and save nothing.
class DemoSharedWriter implements SharedWriter {
  const DemoSharedWriter();
  @override
  String? get actor => demoActor;
  @override
  bool get online => true;
  @override
  Future<String> submit(
    String group,
    String op,
    SharedJson values, {
    int version = 0,
    String? id,
  }) async => id ?? newLocalId();
  @override
  Future<void> retry(String id) async {}
  @override
  Future<SharedJson> reviewInvitation(String code) async =>
      reject('The demo can’t join a group. Try this in the real app.');
  @override
  Future<SharedJson> lookUpCode(String code) async =>
      reject('The demo can’t join a group. Try this in the real app.');
  @override
  Future<List<SharedJson>> placeClaims(String group) async => const [];
  @override
  Future<SharedJson> joinWithCode({
    required String id,
    required String code,
    required String display,
    required String participant,
  }) async => reject('The demo can’t join a group. Try this in the real app.');
  @override
  Future<void> draft(String id, String group, SharedJson values) async {}
  @override
  Future<SharedJson?> readDraft(String id) async => id == 'demo-draft'
      ? {
          'title': 'Add shared expense',
          'op': 'bill',
          'fields': {'name': 'Gas refill', 'total': '950.00'},
        }
      : null;
  @override
  Future<void> discardDraft(String id) async {}
  @override
  Future<void> keepRecord({
    required String id,
    required String group,
    required String bill,
    required String record,
    required String stamp,
    required String reason,
  }) async {}
}

/// The bill the sample's own record is linked to: the user paid it from the
/// bank, so Money, the record page and Bills all show the same bill.
SharedDemoLink demoLinkedBill(String today) {
  final g = demoSharedGroups(today).first;
  final me = g.participant(demoActor)!;
  final bill = g.bills.keys.firstWhere(
    (b) => g.revision(b)['name'] == 'Water bill',
  );
  final r = g.revision(bill);
  return (
    group: g.id,
    bill: bill,
    revision: r['id'] as String,
    name: r['name'] as String,
    date: r['date'] as String,
    paid: phpDecimal(sharedMinor(r['paid'][me])),
    part: phpDecimal(sharedMinor(r['shares'][me])),
  );
}

typedef SharedDemoLink = ({
  String group,
  String bill,
  String revision,
  String name,
  String date,
  String paid,
  String part,
});

/// The user's own record of a bill, as it was when they added it: the first
/// version, so a later correction shows in My Records.
Map<String, String> demoPrivateBill(String today, String name) {
  final g = demoSharedGroups(today).first;
  final me = g.participant(demoActor)!;
  final id = g.bills.keys.firstWhere((b) => g.revision(b)['name'] == name);
  final first = object((g.bills[id]['revisions'] as List).first);
  return {
    'name': 'Shared bill · $name',
    'date': first['date'] as String,
    'sharedMode': 'bill',
    'sharedAccounting': '2',
    'sharedGroup': g.id,
    'sharedKey': id,
    'sharedRevision': first['id'] as String,
    'fundingAmount': phpDecimal(sharedMinor(first['paid'][me])),
    'shareAmount': phpDecimal(sharedMinor(first['shares'][me])),
    'account': '',
    'category': 'category-food',
    'reason': '',
    'funding': 'cash',
    'acknowledgeFunding': 'false',
  };
}

/// The user's own record of a confirmed payment they received.
Map<String, String> demoPrivatePayment(String today, String amount) {
  final g = demoSharedGroups(today).first;
  final minor = '${parsePhp(amount)}';
  final s = object(
    g.settlements.values.firstWhere(
      (p) => p['amount'] == minor && p['state'] == 'confirmed',
    ),
  );
  return {
    'name': 'Shared payment · ${g.name}',
    'date': s['date'] as String,
    'sharedMode': 'payment',
    'sharedAccounting': '2',
    'sharedGroup': g.id,
    'sharedKey': s['id'] as String,
    'sharedRevision': s['id'] as String,
    'fundingAmount': amount,
    'shareAmount': '0.00',
    'category': 'category-food',
    'reason': '',
    'funding': 'cash',
    'acknowledgeFunding': 'false',
    'direction': 'in',
  };
}

/// The checks the user made in the sample: one that still holds, and one
/// that came back from a backup.
/// The demo's checks against my records: one now, one from before a
/// backup was restored. The tour's sample uses them too (1.0).
List<SharedJson> demoSharedReviews(String today, List<LocalRevision> current) {
  final g = demoSharedGroups(today).first;
  String bill(String name) =>
      g.bills.keys.firstWhere((b) => g.revision(b)['name'] == name);
  final repair = bill('Car repair');
  final record = current.firstWhere((r) => r.values['sharedKey'] == repair);
  return [
    {
      'id': 'demo-review',
      'group_id': g.id,
      'bill_id': repair,
      'private_revision': record.id,
      'source_stamp': sharedSourceStamp(object(g.bills[repair])),
      'reason': 'The amount didn’t change, so my record is right',
      'recorded_at': '${addCivilDays(today, -1)} 01:00:00+00',
    },
    {
      'id': 'demo-review-backup',
      'group_id': g.id,
      'bill_id': bill('Water bill'),
      'private_revision': 'earlier',
      'source_stamp': 'earlier',
      'reason': 'Checked before I restored a backup',
      'recorded_at': '${addCivilDays(today, -20)} 01:00:00+00',
      'historicalOnly': true,
    },
  ];
}

/// The Overview's Shared row, from the same payment Payments lists.
String demoToConfirmLine(String today, String Function(BigInt) amount) {
  final g = demoSharedGroups(today).first;
  final waiting = sharedPaymentRows(
    g,
    g.participant(demoActor),
    today,
  ).firstWhere((p) => p.status == PaymentStatus.toConfirm);
  return '${waiting.from} logged ${amount(waiting.amount)} · ${g.name}';
}
