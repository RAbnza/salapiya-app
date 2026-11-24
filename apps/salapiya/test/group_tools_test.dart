import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/app/demo_routes.dart' show openDemoPage;
import 'package:salapiya/design_system/theme.dart';
import 'package:salapiya/features/finance/presentation/shared_screen.dart';
import 'package:salapiya/lists/list_model.dart';
import 'package:salapiya/local/finance_domain.dart';
import 'package:salapiya/prototype/scenarios.dart';
import 'package:salapiya/shared/group_lists_tab.dart';
import 'package:salapiya/shared/group_templates.dart';
import 'package:salapiya/shared/group_tools.dart';
import 'package:salapiya/shared/shared_data.dart';
import 'package:salapiya/shared/shared_domain.dart';
import 'package:salapiya/shared/shared_hub.dart';

// Groups as a shared space (0.8): tabs per tools, what each role may do,
// tasks and repeating bills, and Add as shared expense linking an item.

const a = '10000000-0000-4000-8000-000000000001';
const b = '10000000-0000-4000-8000-000000000002';
const c = '10000000-0000-4000-8000-000000000003';
const today = '2026-11-24';

SharedJson person(String name, {String? user, bool active = true}) => {
  'name': name,
  'user': user,
  'kind': user == null ? 'manual' : 'registered',
  'active': active,
};

/// Ana (me) is the main admin; Ben a member; Lola isn't registered.
SharedGroup house({
  List<String> tools = const ['lists', 'tasks', 'plan', 'notes'],
  String owner = a,
  bool archived = false,
  bool meActive = true,
  SharedJson bills = const {},
}) => SharedGroup({
  'id': 'g1',
  'name': 'Household',
  'owner': owner,
  'version': 3,
  'complete': true,
  'archived': archived,
  'tools': tools,
  'people': {
    a: person('Ana', user: 'me', active: meActive),
    b: person('Ben', user: 'ben'),
    c: person('Lola'),
  },
  'bills': bills,
  'settlements': <String, dynamic>{},
  'activity': const [],
});

class FakeWriter implements SharedWriter {
  final sent = <(String, String, SharedJson, int, String?)>[];
  @override
  String? get actor => 'me';
  @override
  bool online = true;
  @override
  Future<String> submit(
    String group,
    String op,
    SharedJson values, {
    int version = 0,
    String? id,
  }) async {
    sent.add((group, op, values, version, id));
    return id ?? 'new';
  }

  @override
  Future<void> retry(String id) async {}
  @override
  Future<SharedJson> reviewInvitation(String code) async => {};
  @override
  Future<void> draft(String id, String group, SharedJson values) async {}
  @override
  Future<SharedJson?> readDraft(String id) async => null;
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

/// A hub over one group and a memory copy of its tools.
class FakeHub extends SharedHub {
  FakeHub(super.session, this.writer, this.g, this.tools) {
    selected = g.id;
    // As the real hub does: a change to the group's lists rebuilds.
    tools.addListener(notifyListeners);
  }
  final FakeWriter writer;
  SharedGroup g;
  final MemoryGroupTools tools;
  @override
  GroupToolsSource toolsFor(SharedGroup group) => tools;
  @override
  SharedSource source() => SharedSource(
    today: today,
    groups: [g],
    loaded: true,
    connected: true,
    online: writer.online,
    complete: true,
    hidden: false,
    amount: (v) => '₱${phpDecimal(v)}',
    writer: writer,
    profileName: 'Ana',
    actor: 'me',
  );
}

void main() {
  group('tabs', () {
    test('a group that only splits bills keeps its seven tabs', () {
      expect(groupTabs(house(tools: const [])), billTabs);
      expect(groupTabs(null), billTabs);
      expect(sharedTabs, billTabs);
    });

    test('tools add Home and a tab each, in order, whatever order they’re stored in', () {
      expect(groupTabs(house(tools: const ['plan', 'lists'])), [
        'Home',
        'Bills',
        'Payments',
        'Balances',
        'Lists',
        'Plan',
        'People',
        'My Records',
        'History',
        'Manage Group',
      ]);
      expect(groupTabs(house()).length, 12);
      // Someone who left keeps only the money tabs.
      expect(groupTabs(house(), member: false), billTabs);
    });

    test('what each purpose starts with', () {
      expect(GroupPurpose.bills.tools, isEmpty);
      expect(GroupPurpose.household.tools, [
        GroupTool.lists,
        GroupTool.tasks,
        GroupTool.notes,
      ]);
      expect(GroupPurpose.project.tools, GroupTool.values);
    });
  });

  group('roles (DOMAIN_RULES Shared §50, Lists §4)', () {
    test('admins switch tools; members add and edit, and delete only what they made', () {
      final g = house();
      expect(canChangeTools(g, a), isTrue);
      expect(canChangeTools(g, b), isFalse);
      expect(canChangeTools(house(owner: b), a), isFalse);
      expect(canChangeTools(house(archived: true), a), isFalse);
      final member = ToolRights(house(owner: b), a, 'me');
      expect(member.add, isTrue);
      expect(member.admin, isFalse);
      expect(member.owns('me'), isTrue);
      expect(member.owns('ben'), isFalse);
      final admin = ToolRights(g, a, 'me');
      expect(admin.owns('ben'), isTrue, reason: 'Admins delete anyone’s');
      // An archived group reads only; someone who left does nothing.
      expect(ToolRights(house(archived: true), a, 'me').add, isFalse);
      expect(ToolRights(house(meActive: false), a, 'me').add, isFalse);
      // Lola isn't registered: she can be named, never act.
      expect(ToolRights(g, c, null).owns(null), isFalse);
    });

    test('a tool holding something stays on', () async {
      final tools = MemoryGroupTools('g1', actor: 'me');
      for (final t in GroupTool.values) {
        expect(toolInUse(tools, t), isFalse, reason: t.name);
      }
      await tools.saveTask({'title': 'Call the plumber'});
      await tools.saveNote({'title': 'Plumber'});
      await tools.saveList('groupList', {
        'name': 'Appliances',
        'notes': '',
        'plan': '',
      });
      final plan = await tools.saveList('groupPlan', {
        'name': 'Renovation',
        'target': '500000',
        'shareMode': 'equal',
        'shares': '',
      });
      for (final t in GroupTool.values) {
        expect(toolInUse(tools, t), isTrue, reason: t.name);
      }
      // A finished task and a finished plan free their tools.
      await tools.tick(tools.tasks.single.item, true);
      expect(toolInUse(tools, GroupTool.tasks), isFalse);
      await tools.archive(tools.doc(plan)!, true);
      expect(toolInUse(tools, GroupTool.plan), isFalse);
    });
  });

  group('tasks', () {
    test('mine first by date, then each person, then anyone; done kept apart', () async {
      final tools = MemoryGroupTools('g1', actor: 'me');
      for (final (title, who, due) in const [
        ('Undated mine', a, ''),
        ('Later mine', a, '2026-11-30'),
        ('Late mine', a, '2026-11-20'),
        ('Ben’s', b, '2026-11-25'),
        ('Lola’s', c, ''),
        ('Anyone’s', '', '2026-11-26'),
      ]) {
        await tools.saveTask({'title': title, 'assignee': who, 'due': due});
      }
      await tools.tick(
        tools.tasks.firstWhere((t) => t.title == 'Lola’s').item,
        true,
      );
      final groups = taskGroups(tools.tasks, a);
      expect([for (final t in groups.mine) t.title], [
        'Late mine',
        'Later mine',
        'Undated mine',
      ]);
      expect([for (final (p, ts) in groups.others) '$p:${ts.length}'], [
        '$b:1',
      ]);
      expect([for (final t in groups.anyone) t.title], ['Anyone’s']);
      expect([for (final t in groups.done) t.title], ['Lola’s']);
      expect(taskStatus(groups.mine.first, today), 'Overdue 4 days');
      expect(taskStatus(groups.anyone.first, today), 'Due');
      // One task list per group, made with the first task.
      expect(tools.docs('groupTasks'), hasLength(1));
    });
  });

  group('repeating bills', () {
    ListDoc template(Map<String, String> f) => ListDoc(
      id: '30000000-0000-4000-8000-000000000002',
      scope: 'group',
      groupId: 'g1',
      kind: 'billTemplate',
      version: 1,
      changeNo: 1,
      fields: {
        'title': 'Rent',
        'amount': '18000',
        'payer': a,
        'split': 'equal',
        'repeat': 'monthly',
        'day': '31',
        'category': '',
        'notes': '',
        'start': '2026-01-01',
        'shares': '',
        ...f,
      },
      archived: false,
      deleted: false,
      createdBy: 'me',
      createdAt: '2026-01-01T00:00:00Z',
      updatedBy: 'me',
      updatedAt: '2026-01-01T00:00:00Z',
      sync: 'synced',
    );

    test('a monthly day past a month’s end is its last day; current and previous only', () {
      final t = BillTemplate(template(const {}));
      expect(t.dueThrough('2026-03-05'), ['2026-02-28', '2026-01-31']);
      expect(t.dueThrough('2026-03-31'), ['2026-03-31', '2026-02-28']);
      expect(t.periodTitle('2026-02-28'), 'Rent for February');
      expect(t.dueThrough('2025-12-31'), isEmpty, reason: 'Before it starts');
      final weekly = BillTemplate(
        template(const {'repeat': 'weekly', 'day': '1', 'start': '2026-11-01'}),
      );
      expect(weekly.dueThrough(today), ['2026-11-23', '2026-11-16']);
      expect(weekly.periodTitle('2026-11-23'), 'Rent for the week of 23 Nov');
      expect(weekly.repeats, 'Every week on Monday');
    });

    test('a period with a bill, or one waiting to reach the group, isn’t ready; nothing adds itself', () {
      final d = template(const {'day': '5'});
      final t = BillTemplate(d);
      final g = house(
        bills: {
          'x': {
            'creator': a,
            'revisions': [
              {
                'id': 'r1',
                'name': 'Rent',
                'date': '2026-11-05',
                'total': '1800000',
                'paid': {a: '1800000'},
                'shares': {a: '900000', b: '900000'},
                'method': 'equal',
                'template': t.tag('2026-11-05'),
              },
            ],
            'refunds': <dynamic>[],
          },
        },
      );
      expect([for (final r in readyToAdd([d], g, today)) r.due], ['2026-10-05']);
      expect(
        readyToAdd([d], g, today, waiting: [t.tag('2026-10-05')]),
        isEmpty,
      );
      expect(g.bills, hasLength(1), reason: 'Working it out adds nothing');
    });
  });

  group('screens', () {
    Future<(FakeHub, MemoryGroupTools)> pumpScreen(
      WidgetTester tester, {
      TargetPlatform platform = TargetPlatform.android,
      double width = 412,
      SharedGroup? group,
      String? tab,
    }) async {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      final tools = MemoryGroupTools('g1', actor: 'me');
      final writer = FakeWriter();
      final hub = FakeHub(session, writer, group ?? house(), tools);
      addTearDown(hub.dispose);
      await tools.load();
      tester.view.physicalSize = Size(width, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          themeAnimationDuration: Duration.zero,
          theme: SalapiyaTheme.build(Brightness.light, platform: platform),
          home: Scaffold(
            body: SingleChildScrollView(
              child: SharedScreen(session: session, hub: hub, initial: tab),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return (hub, tools);
    }

    testWidgets('a group with tools opens on Home; on a phone where I stand leads, who owes whom, then the tools', (
      tester,
    ) async {
      await pumpScreen(tester);
      expect(find.byKey(const ValueKey('group-home-grid')), findsOneWidget);
      double top(String key) => tester.getTopLeft(find.byKey(ValueKey(key))).dy;
      expect(top('shared-standing'), lessThan(700));
      expect(top('home-who-owes'), greaterThan(top('shared-standing')));
      expect(top('home-tools'), greaterThan(top('home-who-owes')));
      expect(top('home-recent'), greaterThan(top('home-tools')));
      // Each tool is a row into its tab; every tool is on, so no Add a tool.
      for (final t in GroupTool.values) {
        expect(find.byKey(ValueKey('home-tool-${t.name}')), findsOneWidget);
      }
      expect(find.byKey(const ValueKey('home-add-tool')), findsNothing);
    });

    testWidgets('an admin reaches a tool that’s off from Home; a member doesn’t', (
      tester,
    ) async {
      await pumpScreen(tester, group: house(tools: const ['lists']));
      expect(find.byKey(const ValueKey('home-add-tool')), findsOneWidget);
      expect(find.text('Tasks, Plan, Notes are off'), findsOneWidget);
      await pumpScreen(tester, group: house(tools: const ['lists'], owner: b));
      expect(find.byKey(const ValueKey('home-add-tool')), findsNothing);
    });

    testWidgets('Manage Group’s Tools card: admins switch, In use locks, members read', (
      tester,
    ) async {
      final (hub, tools) = await pumpScreen(tester, tab: 'Manage Group');
      await tools.saveTask({'title': 'Call the plumber'});
      await tester.pumpAndSettle();
      final tasks = find.byKey(const ValueKey('tool-switch-tasks'));
      final notes = find.byKey(const ValueKey('tool-switch-notes'));
      await tester.ensureVisible(notes);
      expect(find.textContaining('In use'), findsOneWidget);
      expect(tester.widget<Switch>(find.descendant(of: tasks, matching: find.byType(Switch))).onChanged, isNull);
      await tester.tap(find.descendant(of: notes, matching: find.byType(Switch)));
      await tester.pumpAndSettle();
      final sent = hub.writer.sent.single;
      expect(sent.$2, 'tools');
      expect(sent.$3['tools'], ['lists', 'tasks', 'plan']);
      expect(sent.$4, 3, reason: 'It names the group version it started from');
      await pumpScreen(tester, tab: 'Manage Group', group: house(owner: b));
      await tester.ensureVisible(find.byKey(const ValueKey('manage-tools')));
      expect(find.text('Only admins change tools.'), findsOneWidget);
      expect(
        tester.widget<Switch>(find.descendant(of: find.byKey(const ValueKey('tool-switch-notes')), matching: find.byType(Switch))).onChanged,
        isNull,
      );
    });

    testWidgets('Add as shared expense fills the bill, tags its plan, and marks the item Bought with the bill', (
      tester,
    ) async {
      final (hub, tools) = await pumpScreen(tester, tab: 'Bills');
      final plan = await tools.saveList('groupPlan', {
        'name': 'Renovation',
        'target': '500000',
        'shareMode': 'equal',
        'shares': '',
      });
      final list = await tools.saveList('groupList', {
        'name': 'Appliances',
        'notes': '',
        'plan': plan,
      });
      final fridge = await tools.saveItem(
        list,
        thingFields({'name': 'Fridge', 'price': '45999', 'handler': b}),
      );
      final context = tester.element(find.byType(SharedScreen));
      openDemoPage<void>(
        context,
        ThingsListPage(hub: hub, group: hub.g, id: list),
        'shared/list',
        title: 'Appliances',
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Ben is handling it'), findsOneWidget);
      await tester.tap(find.byKey(ValueKey('thing-bill-$fridge')));
      await tester.pumpAndSettle();
      expect(find.text('Add shared expense'), findsWidgets);
      final submit = find.byKey(const ValueKey('shared-submit'));
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.text('Part of a plan'), findsOneWidget);
      expect(find.text('Renovation'), findsOneWidget);
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      final (_, op, values, _, id) = hub.writer.sent.single;
      expect(op, 'bill');
      expect(values['name'], 'Fridge');
      expect(values['total'], '4599900');
      expect(values['plan'], plan);
      expect(values.containsKey('template'), isFalse);
      final item = tools.item(fridge)!;
      expect(item.fields['status'], 'bought');
      expect(item.fields['bill'], id);
    });
  });
}
