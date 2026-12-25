import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/app/demo_routes.dart' show openDemoPage;
import 'package:salapiya/design_system/kit/kit.dart';
import 'package:salapiya/design_system/theme.dart';
import 'package:salapiya/features/finance/presentation/shared_screen.dart';
import 'package:salapiya/lists/list_model.dart';
import 'package:salapiya/local/finance_domain.dart';
import 'package:salapiya/prototype/scenarios.dart';
import 'package:salapiya/shared/group_lists_tab.dart';
import 'package:salapiya/finance/credit_data.dart' show payLaterProviders;
import 'package:salapiya/shared/group_plan_accounts.dart'
    show PlanMoney, showAccountMonths;
import 'package:salapiya/shared/group_plan_data.dart' show GroupPlan;
import 'package:salapiya/shared/group_plan_money.dart'
    show PlanAccount, PlanMonth, accountBase, accountFields;
import 'package:salapiya/shared/group_plan_pledge.dart' show PledgePage;
import 'package:salapiya/shared/group_plan_report.dart'
    show PlanReportPage, openPlanReport;
import 'package:salapiya/shared/group_plan_tab.dart' show GroupPlanPage;
import 'package:salapiya/shared/group_tool_forms.dart' show GroupToolFlows;
import 'package:salapiya/shared/group_polls_data.dart';
import 'package:salapiya/shared/group_templates.dart';
import 'package:salapiya/shared/group_tools.dart';
import 'package:salapiya/shared/shared_data.dart';
import 'package:salapiya/shared/shared_domain.dart';
import 'package:salapiya/shared/shared_hub.dart';
import 'package:salapiya/shared/shared_payment_form.dart';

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
  Future<SharedJson> lookUpCode(String code) async => {};
  @override
  Future<List<SharedJson>> placeClaims(String group) async => const [];
  @override
  Future<SharedJson> joinWithCode({
    required String id,
    required String code,
    required String display,
    required String participant,
  }) async => {};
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

  /// Hide amounts, turned on and off where the eye button does it: the hub
  /// has to pass it on to a page already open (1.0, milestone 5).
  bool get hidden => session.hideAmounts;
  void hide(bool value) {
    if (hidden != value) session.togglePrivacy();
  }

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
    hidden: hidden,
    amount: (v) => hidden ? 'Amount hidden' : '₱${phpDecimal(v)}',
    writer: writer,
    profileName: 'Ana',
    actor: 'me',
  );
}

void main() {
  group('tabs', () {
    test('a group that only splits bills has five tabs in two groups', () {
      expect(groupTabs(house(tools: const [])), [
        'Home',
        'Payments',
        'History',
        'My Records',
        'Manage Group',
      ]);
      expect(groupTabs(null), billTabs);
      expect(sharedTabs, billTabs);
      expect(groupTabBreaks(house(tools: const [])), {2});
    });

    test('tools are one group of tabs between the expenses and the group\'s '
        'own; Lists and Plan share Plans', () {
      expect(groupTabs(house(tools: const ['plan', 'lists'])), [
        'Home',
        'Payments',
        'Plans',
        'History',
        'My Records',
        'Manage Group',
      ]);
      expect(groupTabs(house(tools: const ['lists'])), contains('Shopping'));
      expect(
        groupTabs(
          house(
            tools: const [
              ...['lists', 'tasks', 'plan', 'notes'],
              'polls',
            ],
          ),
        ),
        [
          'Home',
          'Payments',
          'Plans',
          'Tasks',
          'Polls & Questions',
          'Notes',
          'History',
          'My Records',
          'Manage Group',
        ],
      );
      expect(groupTabBreaks(house()), {2, 5});
      // Someone who left keeps no tools.
      expect(groupTabs(house(), member: false), billTabs);
    });

    test('a tab from before lands where its content went', () {
      final tabs = groupTabs(house());
      expect(groupTabFor('Bills', tabs), 'Home');
      expect(groupTabFor('Balances', tabs), 'Home');
      expect(groupTabFor('People', tabs), 'Manage Group');
      expect(groupTabFor('Lists', tabs), 'Plans');
      expect(groupTabFor('Plan', tabs), 'Plans');
      expect(groupTabFor('Tasks', tabs), 'Tasks');
      expect(groupTabFor('Notes', groupTabs(house(tools: const []))), 'Home');
    });

    test('what each purpose starts with', () {
      expect(GroupPurpose.bills.tools, isEmpty);
      expect(GroupPurpose.household.tools, [
        GroupTool.lists,
        GroupTool.tasks,
        GroupTool.notes,
        GroupTool.polls,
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
        'notes': '',
      });
      await tools.saveList('groupQuestion', {
        'name': 'Who has the ladder?',
        'details': '',
        'answer': '',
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
    test(
      'mine first by date, then each person, then anyone; done kept apart',
      () async {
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
        expect(
          [for (final t in groups.mine) t.title],
          ['Late mine', 'Later mine', 'Undated mine'],
        );
        expect(
          [for (final (p, ts) in groups.others) '$p:${ts.length}'],
          ['$b:1'],
        );
        expect([for (final t in groups.anyone) t.title], ['Anyone’s']);
        expect([for (final t in groups.done) t.title], ['Lola’s']);
        expect(taskStatus(groups.mine.first, today), 'Overdue 4 days');
        expect(taskStatus(groups.anyone.first, today), 'Due');
        // One task list per group, made with the first task.
        expect(tools.docs('groupTasks'), hasLength(1));
      },
    );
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
      expect(
        [
          for (final r in readyToAdd([d], g, today)) r.due,
        ],
        ['2026-10-05'],
      );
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

    testWidgets('a group opens on Home; on a phone the summary leads, then the '
        'expenses, everyone, the tools and the charts', (tester) async {
      await pumpScreen(
        tester,
        group: house(
          tools: const [
            ...['lists', 'tasks', 'plan', 'notes'],
            'polls',
          ],
        ),
      );
      expect(find.byKey(const ValueKey('group-home-grid')), findsOneWidget);
      double top(String key) => tester.getTopLeft(find.byKey(ValueKey(key))).dy;
      expect(top('shared-standing'), lessThan(700));
      expect(top('shared-bills'), greaterThan(top('shared-standing')));
      expect(top('home-who-owes'), greaterThan(top('shared-bills')));
      expect(top('home-tools'), greaterThan(top('home-who-owes')));
      expect(top('bills-charts'), greaterThan(top('home-tools')));
      expect(find.byKey(const ValueKey('home-recent')), findsNothing);
      // Each tool is a row into its tab; every tool is on, so no Add a tool.
      for (final key in ['plans', 'tasks', 'polls', 'notes']) {
        expect(find.byKey(ValueKey('home-tool-$key')), findsOneWidget);
      }
      expect(find.byKey(const ValueKey('home-add-tool')), findsNothing);
    });

    testWidgets('a group that only splits bills opens on Home too', (
      tester,
    ) async {
      await pumpScreen(tester, group: house(tools: const []));
      expect(find.byKey(const ValueKey('group-home-grid')), findsOneWidget);
      expect(find.byKey(const ValueKey('home-tools')), findsNothing);
      expect(find.byKey(const ValueKey('shared-tabs')), findsOneWidget);
      expect(find.text('Balances'), findsNothing);
    });

    testWidgets(
      'an admin reaches a tool that’s off from Home; a member doesn’t',
      (tester) async {
        await pumpScreen(tester, group: house(tools: const ['lists']));
        expect(find.byKey(const ValueKey('home-add-tool')), findsOneWidget);
        expect(
          find.text('Tasks, Plan, Notes, Polls & Questions are off'),
          findsOneWidget,
        );
        await pumpScreen(
          tester,
          group: house(tools: const ['lists'], owner: b),
        );
        expect(find.byKey(const ValueKey('home-add-tool')), findsNothing);
      },
    );

    testWidgets(
      'Manage Group’s Tools card: admins switch, In use locks, members read',
      (tester) async {
        final (hub, tools) = await pumpScreen(tester, tab: 'Manage Group');
        await tools.saveTask({'title': 'Call the plumber'});
        await tester.pumpAndSettle();
        final tasks = find.byKey(const ValueKey('tool-switch-tasks'));
        final notes = find.byKey(const ValueKey('tool-switch-notes'));
        await tester.ensureVisible(notes);
        expect(find.textContaining('In use'), findsOneWidget);
        expect(
          tester
              .widget<Switch>(
                find.descendant(of: tasks, matching: find.byType(Switch)),
              )
              .onChanged,
          isNull,
        );
        await tester.tap(
          find.descendant(of: notes, matching: find.byType(Switch)),
        );
        await tester.pumpAndSettle();
        final sent = hub.writer.sent.single;
        expect(sent.$2, 'tools');
        expect(sent.$3['tools'], ['lists', 'tasks', 'plan']);
        expect(
          sent.$4,
          3,
          reason: 'It names the group version it started from',
        );
        await pumpScreen(
          tester,
          tab: 'Manage Group',
          group: house(owner: b),
        );
        await tester.ensureVisible(find.byKey(const ValueKey('manage-tools')));
        expect(find.text('Only admins change tools.'), findsOneWidget);
        expect(
          tester
              .widget<Switch>(
                find.descendant(
                  of: find.byKey(const ValueKey('tool-switch-notes')),
                  matching: find.byType(Switch),
                ),
              )
              .onChanged,
          isNull,
        );
      },
    );

    const all = ['lists', 'tasks', 'plan', 'notes', 'polls'];

    testWidgets('Plans: buttons, a card per plan and the lists outside a '
        'plan; a plan opens its page', (tester) async {
      final (_, tools) = await pumpScreen(
        tester,
        tab: 'Plans',
        platform: TargetPlatform.windows,
        width: 1200,
      );
      final plan = await tools.saveList('groupPlan', {
        'name': 'Renovation',
        'target': '',
        'shareMode': 'equal',
        'shares': '',
        'notes': 'Kitchen first.',
      });
      await tools.saveList('groupList', {
        'name': 'Appliances',
        'notes': '',
        'plan': plan,
      });
      await tools.saveList('groupList', {
        'name': 'Odds and ends',
        'notes': '',
        'plan': '',
      });
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('plans-new')), findsOneWidget);
      expect(find.byKey(const ValueKey('lists-new')), findsOneWidget);
      expect(find.byKey(const ValueKey('lists-move')), findsOneWidget);
      expect(find.byKey(ValueKey('plans-card-$plan')), findsOneWidget);
      expect(find.text('Lists outside a plan'), findsOneWidget);
      expect(find.text('Odds and ends'), findsOneWidget);
      expect(find.text('Appliances'), findsNothing, reason: 'It’s in its plan');
      expect(find.textContaining('No target yet'), findsOneWidget);
      await tester.tap(find.textContaining('No target yet'));
      await tester.pumpAndSettle();
      expect(find.text('Kitchen first.'), findsOneWidget);
      expect(find.byKey(const ValueKey('plan-set-target')), findsOneWidget);
      expect(find.text('Everything in this plan'), findsOneWidget);
      expect(find.text('Appliances'), findsOneWidget);
      expect(find.text('Planned spending'), findsOneWidget);
    });

    testWidgets('Tasks: an add row first, then by who or by date', (
      tester,
    ) async {
      final (_, tools) = await pumpScreen(
        tester,
        tab: 'Tasks',
        platform: TargetPlatform.windows,
        width: 1200,
      );
      await tools.saveTask({
        'title': 'Fix the gate',
        'assignee': b,
        'due': '2026-11-20',
      });
      await tools.saveTask({'title': 'Buy bulbs'});
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('task-quick')), findsOneWidget);
      expect(find.text('Assigned to'), findsWidgets);
      expect(find.text('BEN'), findsOneWidget);
      await tester.tap(find.text('By date'));
      await tester.pump();
      expect(find.text('LATE'), findsOneWidget);
      expect(find.text('NO DUE DATE'), findsOneWidget);
    });

    testWidgets('Notes: pages beside the open page, edited in place and '
        'saved after a pause; blocks render and a to-do ticks', (tester) async {
      final (_, tools) = await pumpScreen(
        tester,
        tab: 'Notes',
        platform: TargetPlatform.windows,
        width: 1440,
      );
      final id = await tools.saveNote({
        'title': 'Plumber',
        'text': '# Mang Ben\n- weekends\n[ ] Ask about the gate',
        'links': 'https://example.com/a',
        'pinned': 'true',
      });
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('notes-pages')), findsOneWidget);
      expect(find.byKey(const ValueKey('notes-new')), findsOneWidget);
      // The first page opens beside the list, as a page, not a dialog.
      expect(find.byKey(ValueKey('note-page-$id')), findsOneWidget);
      expect(find.text('Mang Ben'), findsOneWidget);
      expect(find.text('weekends'), findsOneWidget);
      expect(find.text('example.com'), findsOneWidget);
      // Ticking the to-do edits the text.
      await tester.tap(find.byType(Checkbox).last);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(
        tools.item(id)!.fields['text'],
        contains('[x] Ask about the gate'),
      );
      // Typing in the text saves a moment after typing stops.
      await tester.tap(find.byKey(const ValueKey('note-read')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('note-body')),
        'Free on weekends.',
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(tools.item(id)!.fields['text'], isNot('Free on weekends.'));
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(tools.item(id)!.fields['text'], 'Free on weekends.');
    });

    testWidgets('Notes: New page makes an Untitled page and opens it', (
      tester,
    ) async {
      final (_, tools) = await pumpScreen(
        tester,
        tab: 'Notes',
        platform: TargetPlatform.windows,
        width: 1440,
      );
      await tester.tap(find.byKey(const ValueKey('notes-new')));
      await tester.pumpAndSettle();
      final made = tools.notes.single;
      expect(made.title, 'Untitled');
      expect(find.byKey(ValueKey('note-page-${made.id}')), findsOneWidget);
    });

    testWidgets('Polls & Questions: Ask the group, the threads beside the '
        'open one, and voting there', (tester) async {
      final (_, tools) = await pumpScreen(
        tester,
        group: house(tools: all),
        tab: 'Polls & Questions',
        platform: TargetPlatform.windows,
        width: 1440,
      );
      final poll = await tools.saveList(
        'groupPoll',
        pollFields({'name': 'Pizza or pasta?'}),
      );
      final pizza = await tools.saveItem(poll, optionFields('Pizza', 0));
      await tools.saveItem(poll, optionFields('Pasta', 1));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('polls-composer')), findsOneWidget);
      expect(find.byKey(const ValueKey('polls-start')), findsOneWidget);
      expect(find.byKey(const ValueKey('polls-ask')), findsOneWidget);
      // The row says it needs my vote, and the thread is open beside it.
      expect(find.text('Vote'), findsWidgets);
      expect(find.byKey(ValueKey('thread-$poll')), findsOneWidget);
      await tester.tap(find.byKey(ValueKey('poll-option-$pizza')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('poll-vote')));
      await tester.pumpAndSettle();
      final p = GroupPoll(tools.doc(poll)!, tools.items(poll));
      expect(p.mine('me').single.fields['option'], pizza);
      expect(find.text('Change my vote'), findsOneWidget);
      // Ask the group fills the poll form with what was typed.
      await tester.enterText(
        find.byKey(const ValueKey('polls-ask-field')),
        'Beach or mountains?',
      );
      await tester.tap(find.byKey(const ValueKey('polls-start')));
      await tester.pumpAndSettle();
      expect(find.text('Start a poll'), findsWidgets);
      expect(
        tester
            .widget<TextField>(
              find.descendant(
                of: find.byKey(const ValueKey('poll-question')),
                matching: find.byType(TextField),
              ),
            )
            .controller!
            .text,
        'Beach or mountains?',
      );
    });

    testWidgets('a question’s replies are chat bubbles, mine on the '
        'right, and the reply box sends', (tester) async {
      final (_, tools) = await pumpScreen(
        tester,
        group: house(tools: all),
        tab: 'Polls & Questions',
        platform: TargetPlatform.windows,
        width: 1440,
      );
      final q = await tools.saveList(
        'groupQuestion',
        questionFields({'name': 'Who has the ladder?'}),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('question-reply')),
        'I do.',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('question-send')));
      await tester.pumpAndSettle();
      final reply = GroupQuestion(tools.doc(q)!, tools.items(q)).replies.single;
      expect(reply.fields['text'], 'I do.');
      final bubble = find.byKey(ValueKey('reply-${reply.id}'));
      expect(bubble, findsOneWidget);
      final thread = tester.getRect(find.byKey(ValueKey('thread-card-$q')));
      final mine = tester.getRect(find.text('I do.'));
      // Mine sits in the thread's right half.
      expect(mine.center.dx, greaterThan(thread.center.dx));
    });

    testWidgets(
      'Add as shared expense fills the bill, tags its plan, and marks the item Bought with the bill',
      (tester) async {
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
        expect(
          find.textContaining(RegExp(r'Ben\sis\shandling\sit')),
          findsOneWidget,
        );
        // No button under each row any more: tick it, then add the ticked
        // ones as one expense (review 1).
        expect(find.byKey(ValueKey('thing-bill-$fridge')), findsNothing);
        await tester.tap(find.byKey(ValueKey('thing-pick-$fridge')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('things-add-picked')));
        await tester.pumpAndSettle();
        // A plan's list is paid from the plan's money (review 4): no split.
        expect(find.text('Spend from the plan'), findsWidgets);
        final submit = find.byKey(const ValueKey('shared-submit'));
        await tester.ensureVisible(submit);
        await tester.tap(submit);
        await tester.pumpAndSettle();
        expect(find.text('Part of a plan'), findsOneWidget);
        expect(find.text('Renovation'), findsOneWidget);
        expect(find.byKey(const ValueKey('plan-spend-parts')), findsOneWidget);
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
      },
    );

    // Review 1 of Simpler groups: Plans, a plan's page and a list's page.
    Map<String, String> planFields(
      String name, {
      String target = '10000',
      String mode = 'equal',
      String keepers = '',
    }) => {
      'name': name,
      'target': target,
      'shareMode': mode,
      'shares': '',
      'notes': 'For the party.',
      'keepers': keepers,
      'keeperMode': 'equal',
    };

    testWidgets('Plans: the whole card opens the plan, New plan is a card, '
        'and the list buttons sit in their card', (tester) async {
      final (_, tools) = await pumpScreen(
        tester,
        platform: TargetPlatform.windows,
        width: 1440,
        tab: 'Plans',
      );
      final plan = await tools.saveList('groupPlan', planFields('Lola'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('plans-new')), findsOneWidget);
      final lists = find.byKey(const ValueKey('lists-table'));
      for (final key in ['lists-new', 'lists-move']) {
        expect(
          find.descendant(of: lists, matching: find.byKey(ValueKey(key))),
          findsOneWidget,
          reason: key,
        );
      }
      // The caption is part of the card, not the old tap area.
      await tester.tap(find.text('For the party.'));
      await tester.pumpAndSettle();
      expect(find.byType(GroupPlanPage), findsOneWidget);
      expect(find.byKey(const ValueKey('plan-keepers')), findsOneWidget);
      expect(tools.doc(plan), isNotNull);
    });

    testWidgets(
      'a plan’s page: who keeps the money, and shares not decided yet',
      (tester) async {
        final (hub, tools) = await pumpScreen(
          tester,
          platform: TargetPlatform.windows,
          width: 1440,
        );
        final plan = await tools.saveList(
          'groupPlan',
          planFields('House', target: '', mode: 'later', keepers: '$b=1'),
        );
        final context = tester.element(find.byType(SharedScreen));
        openDemoPage<void>(
          context,
          GroupPlanPage(hub: hub, group: hub.g, id: plan),
          'shared/plan',
          title: 'House',
        );
        await tester.pumpAndSettle();
        expect(find.text('Not decided yet'), findsWidgets);
        expect(
          find.byKey(const ValueKey('plan-decide-shares')),
          findsOneWidget,
        );
        final keepers = find.byKey(const ValueKey('plan-keepers'));
        expect(
          find.descendant(of: keepers, matching: find.textContaining('Ben')),
          findsWidgets,
        );
        // Ben keeps the money, so I can give him a contribution.
        expect(find.byKey(const ValueKey('plan-contribution')), findsOneWidget);
        expect(find.textContaining('keeps the money'), findsWidgets);
      },
    );

    testWidgets('a list’s page: Priority in the add row, a pill for High, '
        'and ticked items become one expense', (tester) async {
      final (hub, tools) = await pumpScreen(
        tester,
        platform: TargetPlatform.windows,
        width: 1440,
      );
      final list = await tools.saveList('groupList', {
        'name': 'Party',
        'notes': '',
        'plan': '',
      });
      final cake = await tools.saveItem(
        list,
        thingFields({'name': 'Cake', 'price': '1200', 'priority': 'high'}),
      );
      final lechon = await tools.saveItem(
        list,
        thingFields({'name': 'Lechon', 'price': '3500'}),
      );
      final context = tester.element(find.byType(SharedScreen));
      openDemoPage<void>(
        context,
        ThingsListPage(hub: hub, group: hub.g, id: list),
        'shared/list',
        title: 'Party',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('thing-add-priority')), findsOneWidget);
      expect(find.byKey(const ValueKey('thing-add-unit')), findsNothing);
      expect(find.text('High priority'), findsOneWidget);
      expect(find.byKey(const ValueKey('things-table-To buy')), findsOneWidget);
      expect(find.byKey(const ValueKey('things-add-picked')), findsNothing);
      await tester.tap(find.byKey(ValueKey('thing-pick-$cake')));
      await tester.tap(find.byKey(ValueKey('thing-pick-$lechon')));
      await tester.pumpAndSettle();
      expect(find.text('Add 2 as a shared expense'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('things-add-picked')));
      await tester.pumpAndSettle();
      final submit = find.byKey(const ValueKey('shared-submit'));
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      final (_, op, values, _, id) = hub.writer.sent.single;
      expect(op, 'bill');
      expect(values['name'], 'Cake, Lechon');
      expect(values['total'], '470000');
      for (final i in [cake, lechon]) {
        expect(tools.item(i)!.fields['status'], 'bought');
        expect(tools.item(i)!.fields['bill'], id);
      }
    });

    testWidgets('Log a contribution pays the keepers: one payment each, '
        'split to the centavo, tagged to the plan', (tester) async {
      final (hub, tools) = await pumpScreen(
        tester,
        platform: TargetPlatform.windows,
        width: 1440,
      );
      final plan = await tools.saveList(
        'groupPlan',
        planFields('Lola', keepers: '$b=1,$c=1'),
      );
      final context = tester.element(find.byType(SharedScreen));
      openDemoPage<void>(
        context,
        SharedPaymentForm(hub: hub, group: hub.g, plan: plan),
        'shared/editor',
        title: SharedPaymentForm.title,
      );
      await tester.pumpAndSettle();
      // Nobody to choose: the money goes to the keepers.
      expect(find.text('Goes to Ben and Lola'), findsOneWidget);
      expect(find.byKey(const ValueKey('native-recipient')), findsNothing);
      await tester.enterText(
        find.byKey(const ValueKey('native-amount')),
        '100.01',
      );
      await tester.pumpAndSettle();
      final submit = find.byKey(const ValueKey('shared-submit'));
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      final sent = hub.writer.sent;
      expect(sent, hasLength(2));
      expect(
        {for (final x in sent) x.$3['recipient']: x.$3['amount']},
        {b: '5001', c: '5000'},
      );
      for (final (_, op, values, _, id) in sent) {
        expect(op, 'report');
        expect(values['plan'], plan);
        expect(values['sender'], a);
        expect(id, isNotNull);
      }
      // One id per payment, so a repeat asks about the same two.
      expect(sent[0].$5, isNot(sent[1].$5));
    });

    // Review 3 of Simpler groups.
    testWidgets('who keeps the money is a table: each keeper, their share, '
        'what they received, spent and have now', (tester) async {
      final (hub, tools) = await pumpScreen(
        tester,
        platform: TargetPlatform.windows,
        width: 1440,
      );
      final plan = await tools.saveList(
        'groupPlan',
        planFields('Lola', keepers: '$a=1,$b=1'),
      );
      final context = tester.element(find.byType(SharedScreen));
      openDemoPage<void>(
        context,
        GroupPlanPage(hub: hub, group: hub.g, id: plan),
        'shared/plan',
        title: 'Lola',
      );
      await tester.pumpAndSettle();
      final table = find.byKey(const ValueKey('plan-keepers-table'));
      expect(table, findsOneWidget);
      for (final label in const [
        'Keeper',
        'Share',
        'Received',
        'Spent on the plan',
        'Has now',
        'Together',
      ]) {
        expect(
          find.descendant(of: table, matching: find.text(label)),
          findsOneWidget,
          reason: label,
        );
      }
      expect(
        find.descendant(of: table, matching: find.text('50%')),
        findsNWidgets(2),
      );
      expect(find.textContaining('split equally (50% each)'), findsOneWidget);
    });

    testWidgets('a contribution can go to one keeper only', (tester) async {
      final (hub, tools) = await pumpScreen(
        tester,
        platform: TargetPlatform.windows,
        width: 1440,
      );
      final plan = await tools.saveList(
        'groupPlan',
        planFields('Lola', keepers: '$b=1,$c=1'),
      );
      final context = tester.element(find.byType(SharedScreen));
      openDemoPage<void>(
        context,
        SharedPaymentForm(hub: hub, group: hub.g, plan: plan),
        'shared/editor',
        title: SharedPaymentForm.title,
      );
      await tester.pumpAndSettle();
      expect(find.text('Who gets it?'), findsOneWidget);
      await tester.tap(find.text('One of them'));
      await tester.pumpAndSettle();
      expect(find.text('Goes to Ben'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('native-amount')),
        '500',
      );
      await tester.pumpAndSettle();
      final submit = find.byKey(const ValueKey('shared-submit'));
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      final sent = hub.writer.sent.single;
      expect(sent.$3['recipient'], b);
      expect(sent.$3['amount'], '50000');
      expect(sent.$3['plan'], plan);
    });

    testWidgets(
      'Tasks: Priority and Status columns, lined up with the header',
      (tester) async {
        final (_, tools) = await pumpScreen(
          tester,
          tab: 'Tasks',
          platform: TargetPlatform.windows,
          width: 1440,
        );
        await tools.saveTask({
          'title': 'Call the plumber',
          'assignee': a,
          'due': '2026-11-20',
          'priority': 'high',
        });
        await tools.saveTask({'title': 'Order the cake', 'assignee': b});
        await tester.pumpAndSettle();
        expect(find.text('Priority'), findsWidgets);
        expect(find.text('Status'), findsOneWidget);
        expect(find.text('High'), findsOneWidget);
        expect(find.text('Medium'), findsWidgets);
        double left(Finder f) => tester.getTopLeft(f).dx;
        final header = left(find.text('Assigned to').last);
        expect(left(find.text('You').first), closeTo(header, 1));
        expect(left(find.text('Ben').first), closeTo(header, 1));
      },
    );

    testWidgets('Ask the group keeps what was typed when the form is '
        'cancelled, and a poll option can be removed', (tester) async {
      await pumpScreen(
        tester,
        group: house(tools: all),
        tab: 'Polls & Questions',
        platform: TargetPlatform.windows,
        width: 1440,
      );
      await tester.enterText(
        find.byKey(const ValueKey('polls-ask-field')),
        'Beach or mountains?',
      );
      await tester.tap(find.byKey(const ValueKey('polls-start')));
      await tester.pumpAndSettle();
      // A third option, then take it off again.
      await tester.tap(find.byKey(const ValueKey('poll-add-option')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('poll-option-field-2')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('poll-option-remove-2')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('poll-option-field-2')), findsNothing);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(
              find.descendant(
                of: find.byKey(const ValueKey('polls-ask-field')),
                matching: find.byType(TextField),
              ),
            )
            .controller!
            .text,
        'Beach or mountains?',
      );
    });

    testWidgets('a note shows a picture inside its text, and links, '
        'pictures and files under their own headings', (tester) async {
      final (_, tools) = await pumpScreen(
        tester,
        tab: 'Notes',
        platform: TargetPlatform.windows,
        width: 1440,
      );
      const gate = '40000000-0000-4000-8000-000000000001.png';
      const quote = '40000000-0000-4000-8000-000000000003.pdf';
      final id = await tools.saveNote({
        'title': 'Gate',
        'text': 'It sticks:\n[file:$gate]\nThat’s all.',
        'links': 'https://example.com/a',
        'files':
            '$gate|48000|Gate.png\n40000000-0000-4000-8000-000000000002.png|10|Other.png\n$quote|612|Quote.pdf',
      });
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('note-page-$id')), findsOneWidget);
      expect(find.byKey(const ValueKey('note-inline-$gate')), findsOneWidget);
      expect(find.text('LINKS'), findsOneWidget);
      expect(find.text('PICTURES'), findsOneWidget);
      expect(find.text('FILES'), findsOneWidget);
      // The picture in the text isn't shown again below it.
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('note-files')),
          matching: find.byKey(
            const ValueKey('file-40000000-0000-4000-8000-000000000001'),
          ),
        ),
        findsNothing,
      );
    });

    // Review 4: plan money.
    testWidgets('a keeper logs their own contribution, and the table shows '
        'what each should hold and what’s still to come', (tester) async {
      final (hub, tools) = await pumpScreen(
        tester,
        platform: TargetPlatform.windows,
        width: 1440,
      );
      final plan = await tools.saveList(
        'groupPlan',
        planFields('Lola', keepers: '$a=1,$b=1'),
      );
      final context = tester.element(find.byType(SharedScreen));
      openDemoPage<void>(
        context,
        GroupPlanPage(hub: hub, group: hub.g, id: plan),
        'shared/plan',
        title: 'Lola',
      );
      await tester.pumpAndSettle();
      final table = find.byKey(const ValueKey('plan-keepers-table'));
      for (final label in const ['Should hold', 'Still to come']) {
        expect(
          find.descendant(of: table, matching: find.text(label)),
          findsOneWidget,
          reason: label,
        );
      }
      // ₱10,000 split equally between two keepers: ₱5,000 each.
      expect(
        find.descendant(of: table, matching: find.text('₱5000.00')),
        findsNWidgets(4),
      );
      await tester.tap(find.byKey(const ValueKey('plan-own-add')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('tool-amount')),
          matching: find.byType(TextField),
        ),
        '2000',
      );
      await tester.tap(find.text('Log it'));
      await tester.pumpAndSettle();
      final own = tools.docs('groupPlanOwn').single;
      expect(own.fields['plan'], plan);
      expect(tools.items(own.id).single.fields['amount'], '2000.00');
      // Still to come for me: ₱5,000 less my own ₱2,000.
      expect(
        find.descendant(of: table, matching: find.text('₱3000.00')),
        findsOneWidget,
      );
    });

    testWidgets('Spend from the plan: one expense paid by the keeper, split '
        'by the planned shares, no split step', (tester) async {
      final (hub, tools) = await pumpScreen(
        tester,
        platform: TargetPlatform.windows,
        width: 1440,
      );
      final plan = await tools.saveList('groupPlan', {
        ...planFields('Lola', keepers: '$b=1'),
        'shares': '$a=3000.00,$b=2000.00,$c=5000.00',
        'shareMode': 'exact',
      });
      final context = tester.element(find.byType(SharedScreen));
      openDemoPage<void>(
        context,
        GroupPlanPage(hub: hub, group: hub.g, id: plan),
        'shared/plan',
        title: 'Lola',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('plan-spend')));
      await tester.pumpAndSettle();
      expect(find.text('Split between'), findsNothing);
      await tester.enterText(find.byKey(const ValueKey('native-name')), 'Cake');
      await tester.enterText(
        find.byKey(const ValueKey('native-total')),
        '1000',
      );
      await tester.pumpAndSettle();
      final submit = find.byKey(const ValueKey('shared-submit'));
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      final (_, op, values, _, _) = hub.writer.sent.single;
      expect(op, 'bill');
      expect(values['plan'], plan);
      expect(values['method'], 'exact');
      // Ben keeps the money, so Ben paid it all.
      expect((values['paid'] as Map)[b], '100000');
      expect(values['shares'], {a: '30000', b: '20000', c: '50000'});
    });

    // Plans paid over time (16.5, R17).
    Future<({String plan, String card, String loan, String list, String stove})>
    overTime(MemoryGroupTools tools) async {
      final plan = await tools.saveList('groupPlan', {
        ...planFields('Renovation', target: '300000', keepers: '$b=1'),
        'shares': '$a=100000.00,$b=100000.00,$c=100000.00',
        'start': '2026-11-01',
        'budget': '',
        'budgets': '',
      });
      final card = await tools.saveList(
        'groupPlanAccount',
        accountFields({
          'plan': plan,
          'type': 'later',
          'name': 'SPayLater 12 months',
          'holder': a,
          'months': '12',
          'budget': '50000',
        }),
      );
      final loan = await tools.saveList(
        'groupPlanAccount',
        accountFields({
          'plan': plan,
          'type': 'loan',
          'name': 'SB Ready Cash Loan',
          'holder': a,
          'amount': '80000',
          'received': '2026-11-01',
          'first': '2026-12-01',
          'months': '24',
          'monthly': '4133.32',
          'keeper': b,
        }),
      );
      final list = await tools.saveList('groupList', {
        'name': 'Kitchen',
        'notes': '',
        'plan': plan,
      });
      final stove = await tools.saveItem(
        list,
        thingFields({
          'name': 'Stove',
          'price': '3150.55',
          'account': card,
          'months': '12',
          'monthly': '355.29',
          'first': '2026-11-01',
          'store': 'Shopee',
          'phase': 'Pre-move',
        }),
      );
      return (plan: plan, card: card, loan: loan, list: list, stove: stove);
    }

    testWidgets('a plan paid over time: Payment accounts with this month, the '
        'loan counted for its keeper, a tick, and the monthly report', (
      tester,
    ) async {
      final (hub, tools) = await pumpScreen(
        tester,
        platform: TargetPlatform.windows,
        width: 1440,
      );
      final ids = await overTime(tools);
      final context = tester.element(find.byType(SharedScreen));
      openDemoPage<void>(
        context,
        GroupPlanPage(hub: hub, group: hub.g, id: ids.plan),
        'shared/plan',
        title: 'Renovation',
      );
      await tester.pumpAndSettle();
      final accounts = find.byKey(const ValueKey('plan-accounts'));
      expect(accounts, findsOneWidget);
      expect(
        find.descendant(
          of: accounts,
          matching: find.text('SPayLater 12 months'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: accounts, matching: find.text('₱355.29')),
        findsOneWidget,
      );
      // The loan's ₱80,000 is received by Ben, who keeps the money; the card
      // says what money it is (16.5 review).
      expect(
        find.text('Received: ₱0.00 from members · ₱80000.00 the loan'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('plan-keepers-what')), findsOneWidget);
      // Everything in this plan says how the stove is paid.
      expect(
        find.textContaining('SPayLater 12 months · 12 × ₱355.29'),
        findsOneWidget,
      );
      final tick = find.byKey(ValueKey('plan-account-paid-${ids.card}'));
      await tester.ensureVisible(tick);
      await tester.tap(tick);
      await tester.pumpAndSettle();
      expect(find.text('Mark Nov 2026 paid?'), findsOneWidget);
      await tester.tap(find.text('Only mark it paid'));
      await tester.pumpAndSettle();
      final month = tools.items(ids.card).single;
      expect(month.fields['month'], '2026-11-01');
      expect(month.done, isTrue);
      expect(hub.writer.sent, isEmpty);
      final report = find.byKey(const ValueKey('plan-report-open'));
      await tester.ensureVisible(report);
      await tester.tap(report);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('plan-report-table')), findsOneWidget);
      expect(find.text('Total expense'), findsOneWidget);
      expect(find.text('Running balance'), findsOneWidget);
      // Month 0 to the loan's last payment: Nov 2026 to Nov 2028.
      expect(find.text('Month 24'), findsOneWidget);
    });

    // 1.0 review: below 600 on Windows the table's fixed columns ran 120 px
    // past the page. The labels give up width first, while a month still
    // shows; narrower than that, the whole table scrolls.
    for (final width in [720.0, 560.0]) {
      testWidgets('the monthly report fits a ${width.round()} px Windows '
          'window', (tester) async {
        final (hub, tools) = await pumpScreen(
          tester,
          platform: TargetPlatform.windows,
          width: width,
        );
        final ids = await overTime(tools);
        final doc = tools.doc(ids.plan)!;
        openPlanReport(
          tester.element(find.byType(SharedScreen)),
          hub,
          hub.g,
          GroupPlan(doc, tools.items(doc.id)),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('wide-table')), findsWidgets);
        expect(tester.takeException(), isNull);
        final table = tester.getRect(
          find.byKey(const ValueKey('wide-table')).first,
        );
        final months = find.byKey(const ValueKey('wide-months')).first;
        if (width == 720) {
          // A month still shows between the labels and Total.
          expect(table.right, lessThanOrEqualTo(width));
          expect(tester.getSize(months).width, greaterThan(0));
        } else {
          expect(table.width, greaterThan(width));
        }
      });
    }

    // 1.0 milestone 5: it was one "Amounts hidden" card.
    for (final android in [false, true]) {
      testWidgets('with amounts hidden the monthly report keeps its rows and '
          'months, no figure and no Keeper covering '
          '(${android ? 'a phone' : 'Windows'})', (tester) async {
        final (hub, tools) = await pumpScreen(
          tester,
          platform: android ? TargetPlatform.android : TargetPlatform.windows,
          width: android ? 360 : 1440,
        );
        final ids = await overTime(tools);
        final doc = tools.doc(ids.plan)!;
        void hide(bool v) => hub.hide(v);
        hide(true);
        openPlanReport(
          tester.element(find.byType(SharedScreen)),
          hub,
          hub.g,
          GroupPlan(doc, tools.items(doc.id)),
        );
        await tester.pumpAndSettle();
        final money = find.textContaining('₱', skipOffstage: false);
        void expectHidden() {
          expect(money, findsNothing);
          expect(find.textContaining('Keeper'), findsNothing);
          expect(find.textContaining('below zero'), findsNothing);
          expect(find.textContaining('paid for as planned'), findsNothing);
          expect(find.text('Total expense'), findsOneWidget);
        }

        expectHidden();
        if (android) {
          expect(find.byKey(const ValueKey('report-month')), findsOneWidget);
          expect(find.text('Amount hidden'), findsWidgets);
          await tester.tap(find.byKey(const ValueKey('report-month-next')));
          await tester.pumpAndSettle();
          expectHidden();
          await tester.tap(find.byKey(const ValueKey('report-wide')));
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('plan-report-zoom')),
            findsOneWidget,
          );
          expectHidden();
        } else {
          expect(
            find.byKey(const ValueKey('plan-report-table')),
            findsOneWidget,
          );
          expect(find.text('Month 24'), findsOneWidget);
        }
        // Showing them again fills the figures in, and hiding clears them.
        // The report's own figures: the group behind it has some too.
        hide(false);
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byType(PlanReportPage).last,
            matching: money,
          ),
          findsWidgets,
        );
        hide(true);
        await tester.pumpAndSettle();
        expectHidden();
        expect(tester.takeException(), isNull);
      });
    }

    // Releasing 1.0: with amounts hidden these said "Not available yet".
    for (final android in [false, true]) {
      testWidgets('a plan’s accounts, keepers, months and pledges say '
          'Amount hidden (${android ? 'a phone' : 'Windows'})', (tester) async {
        final (hub, tools) = await pumpScreen(
          tester,
          platform: android ? TargetPlatform.android : TargetPlatform.windows,
          width: android ? 360 : 1440,
        );
        tester.view.physicalSize = Size(android ? 360 : 1440, 6000);
        final ids = await overTime(tools);
        final navigator = tester.state<NavigatorState>(find.byType(Navigator));
        void open(Widget page) => navigator.push(
          MaterialPageRoute<void>(builder: (_) => Scaffold(body: page)),
        );
        Future<void> check(Finder part, String name) async {
          // An empty amount field's ₱ mark isn't an amount.
          final peso = find.descendant(
            of: part,
            matching: find.byElementPredicate(
              (e) =>
                  e.widget is Text &&
                  ((e.widget as Text).data ?? '').contains('₱') &&
                  e.findAncestorWidgetOfExactType<InputDecorator>() == null,
            ),
          );
          final hidden = find.descendant(
            of: part,
            matching: find.text('Amount hidden'),
          );
          final unknown = find.descendant(
            of: part,
            matching: find.text('Not available yet'),
          );
          for (final hide in [true, false, true]) {
            hub.hide(hide);
            await tester.pumpAndSettle();
            expect(part, findsOneWidget, reason: name);
            expect(unknown, findsNothing, reason: '$name, hidden $hide');
            expect(hidden, hide ? findsWidgets : findsNothing, reason: name);
            expect(peso, hide ? findsNothing : findsWidgets, reason: name);
          }
          expect(tester.takeException(), isNull, reason: name);
        }

        open(GroupPlanPage(hub: hub, group: hub.g, id: ids.plan));
        await tester.pumpAndSettle();
        for (final id in ['plan-accounts', 'plan-keepers']) {
          await check(find.byKey(ValueKey(id)), id);
        }
        // Budgets is one Amounts hidden card. With them on, Cash has no
        // budget here: a dash on Windows, nothing at a phone row's end.
        final budgets = find.byKey(const ValueKey('plan-budgets'));
        Finder inBudgets(String text) =>
            find.descendant(of: budgets, matching: find.text(text));
        expect(inBudgets('Amounts hidden'), findsOneWidget);
        hub.hide(false);
        await tester.pumpAndSettle();
        expect(inBudgets('Not available yet'), findsNothing);
        expect(inBudgets('Cash'), findsOneWidget);
        open(PledgePage(hub: hub, group: hub.g, plan: ids.plan, person: a));
        await tester.pumpAndSettle();
        await check(find.byType(PledgePage), 'pledge');
        // The months of one account. The sheet covers the page, so it opens
        // once for each.
        final doc = tools.doc(ids.plan)!;
        for (final hide in [true, false]) {
          hub.hide(hide);
          await tester.pumpAndSettle();
          final flows = GroupToolFlows(hub, hub.g);
          final money = PlanMoney.of(
            tools: tools,
            group: hub.g,
            plan: GroupPlan(doc, tools.items(doc.id)),
            me: a,
            today: today,
          );
          final account = money.account(ids.card)!;
          final sheet = showAccountMonths(
            navigator.context,
            flows,
            money,
            account,
          );
          await tester.pumpAndSettle();
          final month = find.byKey(ValueKey('plan-month-${ids.card}-2026-11'));
          expect(
            find.descendant(
              of: month,
              matching: find.text(hide ? 'Amount hidden' : '₱355.29'),
            ),
            findsOneWidget,
          );
          navigator.pop();
          await sheet;
          await tester.pumpAndSettle();
        }
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('something with no price, or already bought, shows a dash on '
        'Windows, not Not available yet', (tester) async {
      final (hub, tools) = await pumpScreen(
        tester,
        platform: TargetPlatform.windows,
        width: 1440,
      );
      tester.view.physicalSize = const Size(1440, 6000);
      final ids = await overTime(tools);
      await tools.saveItem(ids.list, thingFields({'name': 'Curtains'}));
      await tools.saveItem(
        ids.list,
        thingFields({'name': 'Sink', 'price': '2998', 'status': 'bought'}),
      );
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      Future<void> open(Widget page) async {
        navigator.push(
          MaterialPageRoute<void>(builder: (_) => Scaffold(body: page)),
        );
        await tester.pumpAndSettle();
      }

      await open(ThingsListPage(hub: hub, group: hub.g, id: ids.list));
      expect(
        find.descendant(
          of: find.byType(ThingsListPage),
          matching: find.text('—'),
        ),
        findsOneWidget,
        reason: 'Only the curtains have no price',
      );
      expect(find.text('Not available yet'), findsNothing);
      await open(GroupPlanPage(hub: hub, group: hub.g, id: ids.plan));
      final table = find.byKey(const ValueKey('plan-table'));
      expect(
        find.descendant(of: table, matching: find.text('no price')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: table, matching: find.text('—')),
        findsOneWidget,
        reason: 'The sink is bought, so it has no estimate left',
      );
      expect(find.text('Not available yet'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Merge (16.7): two per-term accounts that look like one are '
        'suggested; merging keeps each item\'s months and its ticked month, and '
        'the report adds up the same', (tester) async {
      final (hub, tools) = await pumpScreen(
        tester,
        platform: TargetPlatform.windows,
        width: 1440,
      );
      final ids = await overTime(tools);
      final short = await tools.saveList(
        'groupPlanAccount',
        accountFields({
          'plan': ids.plan,
          'type': 'later',
          'name': 'SPayLater 3 months',
          'holder': a,
          'months': '3',
        }),
      );
      await tools.saveItem(
        ids.list,
        thingFields({
          'name': 'Fan',
          'price': '2999',
          'account': short,
          'months': '3',
          'monthly': '999.67',
          'first': '2026-12-01',
        }),
      );
      await tools.tickMonth(tools.doc(short)!, '2026-12-01', paid: true);
      List<BigInt?> totals() {
        final doc = tools.doc(ids.plan)!;
        final m = PlanMoney.of(
          tools: tools,
          group: hub.g,
          plan: GroupPlan(doc, tools.items(doc.id)),
          me: null,
          today: '2026-11-29',
        );
        return m.report.totalExpense.months;
      }

      final before = totals();
      expect(accountBase('SPayLater 12 months'), 'SPayLater');
      final context = tester.element(find.byType(SharedScreen));
      openDemoPage<void>(
        context,
        GroupPlanPage(hub: hub, group: hub.g, id: ids.plan),
        'shared/plan',
        title: 'Renovation',
      );
      await tester.pumpAndSettle();
      final merge = find.byKey(ValueKey('plan-merge-open-${ids.card}'));
      await tester.ensureVisible(merge);
      await tester.tap(merge);
      await tester.pumpAndSettle();
      expect(find.text('Merge accounts'), findsWidgets);
      expect(find.textContaining('The report stays the same'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Merge accounts'));
      await tester.pumpAndSettle();
      // The older account stays, named for its provider and offering both.
      final kept = PlanAccount(tools.doc(ids.card)!, tools.items(ids.card));
      expect(kept.name, 'SPayLater');
      expect(kept.terms, [3, 12]);
      expect(tools.doc(short)!.archived, isTrue);
      final fan = tools.things
          .firstWhere((l) => l.id == ids.list)
          .items
          .firstWhere((i) => i.fields['name'] == 'Fan');
      expect(fan.fields['account'], ids.card);
      expect(fan.fields['months'], '3');
      expect(kept.paid(kept.ticks.keys.single), isTrue);
      expect(totals(), before);
      expect(find.byKey(ValueKey('plan-merge-open-${ids.card}')), findsNothing);
    });

    testWidgets('Spend from the plan asks How it\'s paid (16.7 review): on '
        'an account it becomes an item with its months and spends nothing '
        'yet', (tester) async {
      final (hub, tools) = await pumpScreen(
        tester,
        platform: TargetPlatform.windows,
        width: 1440,
      );
      final ids = await overTime(tools);
      final context = tester.element(find.byType(SharedScreen));
      openDemoPage<void>(
        context,
        GroupPlanPage(hub: hub, group: hub.g, id: ids.plan),
        'shared/plan',
        title: 'Renovation',
      );
      await tester.pumpAndSettle();
      final spend = find.byKey(const ValueKey('plan-spend'));
      await tester.ensureVisible(spend);
      await tester.tap(spend);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('native-name')), 'Fan');
      await tester.enterText(
        find.byKey(const ValueKey('native-total')),
        '2999',
      );
      await tester.pumpAndSettle();
      tester
          .widget<OptionPicker<String>>(
            find.byKey(const ValueKey('native-select-paidWith')),
          )
          .onChanged!('account');
      await tester.pumpAndSettle();
      tester
          .widget<OptionPicker<String>>(
            find.byKey(const ValueKey('native-select-account')),
          )
          .onChanged!(ids.card);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('native-select-payer')), findsNothing);
      await tester.ensureVisible(find.byKey(ValueKey('plan-spend-months-3')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('plan-spend-months-3')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('native-monthly')),
        '999.67',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('plan-spend-total')), findsOneWidget);
      final submit = find.byKey(const ValueKey('shared-submit'));
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.textContaining('Nothing is spent yet'), findsWidgets);
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(hub.writer.sent, isEmpty);
      final fan = tools.things
          .expand((l) => l.items)
          .firstWhere((i) => i.fields['name'] == 'Fan');
      expect(fan.fields['account'], ids.card);
      expect(fan.fields['months'], '3');
      expect(fan.fields['monthly'], '999.67');
      expect(fan.fields['status'], 'bought');
      expect(fan.fields['bill'], '');
    });

    for (final mode in const ['each', 'all']) {
      testWidgets('Spend all on an account (16.7 review, $mode): each item '
          'becomes the account\'s with its months, nothing spent', (
        tester,
      ) async {
        final (hub, tools) = await pumpScreen(
          tester,
          platform: TargetPlatform.windows,
          width: 1440,
        );
        final ids = await overTime(tools);
        final sink = await tools.saveItem(
          ids.list,
          thingFields({'name': 'Sink', 'price': '2998'}),
        );
        final tap = await tools.saveItem(
          ids.list,
          thingFields({'name': 'Tap', 'price': '1200'}),
        );
        final l = tools.things.firstWhere((x) => x.id == ids.list);
        final items = [
          for (final i in l.items)
            if (i.id == sink || i.id == tap) i,
        ];
        final context = tester.element(find.byType(SharedScreen));
        GroupToolFlows(hub, hub.g).addAsExpense(context, l, items);
        await tester.pumpAndSettle();
        tester
            .widget<OptionPicker<String>>(
              find.byKey(const ValueKey('native-select-paidWith')),
            )
            .onChanged!('account');
        await tester.pumpAndSettle();
        tester
            .widget<OptionPicker<String>>(
              find.byKey(const ValueKey('native-select-account')),
            )
            .onChanged!(ids.card);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('native-total')), findsNothing);
        if (mode == 'all') {
          tester
              .widget<OptionPicker<String>>(
                find.byKey(const ValueKey('native-select-monthsMode')),
              )
              .onChanged!('all');
          await tester.pumpAndSettle();
          await tester.ensureVisible(
            find.byKey(ValueKey('plan-spend-months-3')),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(ValueKey('plan-spend-months-3')));
        } else {
          await tester.ensureVisible(
            find.byKey(ValueKey('plan-spend-months-$sink-3')),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(ValueKey('plan-spend-months-$sink-3')));
          await tester.pumpAndSettle();
          await tester.ensureVisible(
            find.byKey(ValueKey('plan-spend-months-$tap-6')),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(ValueKey('plan-spend-months-$tap-6')));
        }
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(ValueKey('native-monthly-$sink')),
          '999.34',
        );
        await tester.enterText(
          find.byKey(ValueKey('native-monthly-$tap')),
          mode == 'all' ? '400' : '200',
        );
        await tester.pumpAndSettle();
        final submit = find.byKey(const ValueKey('shared-submit'));
        await tester.ensureVisible(submit);
        await tester.tap(submit);
        await tester.pumpAndSettle();
        expect(find.textContaining('Nothing is spent yet'), findsWidgets);
        await tester.ensureVisible(submit);
        await tester.tap(submit);
        await tester.pumpAndSettle();
        expect(hub.writer.sent, isEmpty);
        final now = tools.things.firstWhere((x) => x.id == ids.list).items;
        final s2 = now.firstWhere((i) => i.id == sink);
        final t2 = now.firstWhere((i) => i.id == tap);
        expect(s2.fields['account'], ids.card);
        expect(t2.fields['account'], ids.card);
        expect(s2.fields['months'], '3');
        expect(t2.fields['months'], mode == 'all' ? '3' : '6');
        expect(s2.fields['status'], 'bought');
        expect(t2.fields['monthly'], mode == 'all' ? '400' : '200');
      });
    }

    testWidgets('the plan report folds an account to its terms, then items '
        '(16.7 review)', (tester) async {
      final (hub, tools) = await pumpScreen(
        tester,
        platform: TargetPlatform.windows,
        width: 1440,
      );
      final ids = await overTime(tools);
      final doc = tools.doc(ids.plan)!;
      final m = PlanMoney.of(
        tools: tools,
        group: hub.g,
        plan: GroupPlan(doc, tools.items(doc.id)),
        me: null,
        today: '2026-11-29',
      );
      final account = m.report.spending.firstWhere(
        (r) => r.id == 'account-${ids.card}',
      );
      expect([for (final t in account.children) t.label], ['12 months']);
      expect(account.children.single.children.single.label, 'Stove');
    });

    testWidgets('Spend from the plan, Spend all and an item\'s form offer '
        'only the account\'s months; no Custom (my review, 1 December)', (
      tester,
    ) async {
      final (hub, tools) = await pumpScreen(
        tester,
        platform: TargetPlatform.windows,
        width: 1440,
      );
      final ids = await overTime(tools);
      final context = tester.element(find.byType(SharedScreen));
      final flows = GroupToolFlows(hub, hub.g);
      Future<void> pick(String key, String value) async {
        tester
            .widget<OptionPicker<String>>(find.byKey(ValueKey(key)))
            .onChanged!(value);
        await tester.pumpAndSettle();
      }

      Future<void> chip(String key) async {
        await tester.ensureVisible(find.byKey(ValueKey(key)));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ValueKey(key)));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      Future<void> submit() async {
        final s = find.byKey(const ValueKey('shared-submit'));
        await tester.ensureVisible(s);
        await tester.tap(s);
        await tester.pumpAndSettle();
        await tester.ensureVisible(s);
        await tester.tap(s);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      // One purchase, from Progress.
      final doc = tools.doc(ids.plan)!;
      flows.spendFromPlan(
        context,
        GroupPlan(doc, tools.items(doc.id)),
        asItem: true,
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('native-name')), 'Fan');
      await tester.enterText(find.byKey(const ValueKey('native-total')), '700');
      await pick('native-select-paidWith', 'account');
      await pick('native-select-account', ids.card);
      expect(find.text('Custom'), findsNothing);
      // The account's lengths as chips, as in Log expense: the quick ones
      // and its older 12 (my review, 1 December).
      for (final t in [1, 3, 6, 12, 24]) {
        expect(find.byKey(ValueKey('plan-spend-months-$t')), findsOneWidget);
      }
      await chip('plan-spend-months-6');
      await tester.enterText(
        find.byKey(const ValueKey('native-monthly')),
        '100',
      );
      await tester.pumpAndSettle();
      await submit();
      final fan = tools.things
          .expand((l) => l.items)
          .firstWhere((i) => i.fields['name'] == 'Fan');
      expect(fan.fields['months'], '6');

      // Spend all, a row per item, once the saved form is closed.
      Navigator.of(tester.element(find.text('Added to the plan').first)).pop();
      await tester.pumpAndSettle();
      final sink = await tools.saveItem(
        ids.list,
        thingFields({'name': 'Sink', 'price': '2998'}),
      );
      final l = tools.things.firstWhere((x) => x.id == ids.list);
      flows.addAsExpense(context, l, [l.items.firstWhere((i) => i.id == sink)]);
      await tester.pumpAndSettle();
      await pick('native-select-paidWith', 'account');
      await pick('native-select-account', ids.card);
      await chip('plan-spend-months-$sink-24');
      await tester.enterText(
        find.byKey(ValueKey('native-monthly-$sink')),
        '400',
      );
      await tester.pumpAndSettle();
      await submit();
      expect(
        tools.things
            .firstWhere((x) => x.id == ids.list)
            .items
            .firstWhere((i) => i.id == sink)
            .fields['months'],
        '24',
      );

      // An item's own form.
      Navigator.of(tester.element(find.text('Added to the plan').first)).pop();
      await tester.pumpAndSettle();
      final l2 = tools.things.firstWhere((x) => x.id == ids.list);
      flows.thing(context, l2);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('tool-name')),
          matching: find.byType(EditableText),
        ),
        'Lamp',
      );
      await pick('tool-account-paid', 'account');
      await pick('tool-account', ids.card);
      // Months, Monthly payment, First payment, as in Log expense.
      final order = [
        for (final k in ['tool-months', 'tool-monthly', 'tool-first'])
          tester.getTopLeft(find.byKey(ValueKey(k))).dy,
      ];
      expect(order, [...order]..sort());
      await chip('tool-months-3');
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('tool-monthly')),
          matching: find.byType(EditableText),
        ),
        '100',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Add item'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final lamp = tools.things
          .expand((x) => x.items)
          .firstWhere((i) => i.fields['name'] == 'Lamp');
      expect(lamp.fields['months'], '3');
    });

    testWidgets('Add an account offers its months as toggles (16.7)', (
      tester,
    ) async {
      final (hub, tools) = await pumpScreen(
        tester,
        platform: TargetPlatform.windows,
        width: 1440,
      );
      final ids = await overTime(tools);
      final context = tester.element(find.byType(SharedScreen));
      openDemoPage<void>(
        context,
        GroupPlanPage(hub: hub, group: hub.g, id: ids.plan),
        'shared/plan',
        title: 'Renovation',
      );
      await tester.pumpAndSettle();
      final add = find.byKey(const ValueKey('plan-account-add'));
      await tester.ensureVisible(add);
      await tester.tap(add);
      await tester.pumpAndSettle();
      for (final t in [1, 3, 6, 12, 24]) {
        expect(find.byKey(ValueKey('tool-terms-$t')), findsOneWidget);
      }
      // Buy now, pay later picks its provider from the same list as Add a
      // pay-later account, in a dropdown (my review, 1 December); Another
      // provider… opens the name's field.
      final provider = find.byKey(const ValueKey('tool-name-pick'));
      expect(
        [
          for (final o in tester.widget<OptionPicker<String>>(provider).options)
            o.value,
        ],
        [...payLaterProviders, 'other'],
      );
      expect(find.byKey(const ValueKey('tool-name')), findsNothing);
      tester.widget<OptionPicker<String>>(provider).onChanged!('other');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('tool-name')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('tool-terms-24')));
      // Custom adds a length the account offers (my review, 1 December).
      await tester.tap(find.byKey(const ValueKey('tool-terms-custom')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('tool-terms-custom-number')),
          matching: find.byType(EditableText),
        ),
        '9',
      );
      await tester.tap(find.byKey(const ValueKey('tool-terms-custom-add')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('tool-terms-9')), findsOneWidget);
      tester.widget<OptionPicker<String>>(provider).onChanged!(
        'Lazada PayLater',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('tool-name')), findsNothing);
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('tool-billDay')),
          matching: find.byType(EditableText),
        ),
        '5',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Add account'));
      await tester.pumpAndSettle();
      final made = tools
          .planAccounts(ids.plan)
          .firstWhere((d) => d.fields['name'] == 'Lazada PayLater');
      expect(made.fields['terms'], '1,3,6,9,12');
      expect(made.fields['billDay'], '5');
      expect(
        PlanAccount(made, const []).dueOn(PlanMonth(2027, 2)),
        '2027-02-05',
      );
    });

    testWidgets('a plan’s list spends from the plan, leaving out what’s paid '
        'on an account or for one person', (tester) async {
      final (hub, tools) = await pumpScreen(
        tester,
        platform: TargetPlatform.windows,
        width: 1440,
      );
      final ids = await overTime(tools);
      await tools.saveItem(
        ids.list,
        thingFields({'name': 'Sink', 'price': '2998'}),
      );
      await tools.saveItem(
        ids.list,
        thingFields({'name': 'Her chair', 'price': '6400', 'person': c}),
      );
      final l = tools.things.firstWhere((x) => x.id == ids.list);
      final context = tester.element(find.byType(SharedScreen));
      openThingsList(context, hub, hub.g, l);
      await tester.pumpAndSettle();
      expect(find.text('Spend all from the plan'), findsOneWidget);
      expect(find.text('Add all as a shared expense'), findsNothing);
      expect(
        find.text(
          'Not spent from here: 1 paid on an account (tick their months Paid '
          'instead), 1 for one person.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a loan’s months are picked as a month and a year, with the '
        'plan’s month number under them', (tester) async {
      final (hub, tools) = await pumpScreen(
        tester,
        platform: TargetPlatform.windows,
        width: 1440,
      );
      final ids = await overTime(tools);
      final context = tester.element(find.byType(SharedScreen));
      openDemoPage<void>(
        context,
        GroupPlanPage(hub: hub, group: hub.g, id: ids.plan),
        'shared/plan',
        title: 'Renovation',
      );
      await tester.pumpAndSettle();
      final add = find.byKey(const ValueKey('plan-loan-add'));
      await tester.ensureVisible(add);
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(find.text('Year'), findsWidgets);
      expect(
        find.text(
          'Month 0 of this plan, which starts in Nov 2026. It counts as '
          'money in that month.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('Spend from the plan in Progress also adds the item to a '
        'list, Bought and linked to the expense', (tester) async {
      final (hub, tools) = await pumpScreen(
        tester,
        platform: TargetPlatform.windows,
        width: 1440,
      );
      final ids = await overTime(tools);
      final food = await tools.saveItem(ids.plan, {
        'name': 'Food',
        'amount': '5000',
        'position': '0',
      });
      final context = tester.element(find.byType(SharedScreen));
      openDemoPage<void>(
        context,
        GroupPlanPage(hub: hub, group: hub.g, id: ids.plan),
        'shared/plan',
        title: 'Renovation',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('plan-spend')));
      await tester.pumpAndSettle();
      expect(find.text('Goes on the list'), findsOneWidget);
      expect(find.text('Planned spending'), findsWidgets);
      await tester.enterText(
        find.byKey(const ValueKey('native-name')),
        'Snacks for the workers',
      );
      await tester.enterText(find.byKey(const ValueKey('native-total')), '300');
      await tester.pumpAndSettle();
      final submit = find.byKey(const ValueKey('shared-submit'));
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      final (_, op, values, _, id) = hub.writer.sent.single;
      expect(op, 'bill');
      expect(values['plan'], ids.plan);
      final added = tools
          .items(ids.list)
          .where((i) => i.fields['name'] == 'Snacks for the workers')
          .single;
      expect(added.fields['status'], 'bought');
      expect(added.fields['bill'], id);
      expect(added.fields['price'], '300.00');
      expect(added.fields['line'], '');
      expect(food, isNotEmpty);
    });

    testWidgets('a phone’s report opens a wide view: the Windows table in '
        'a zoomable view, prepared first', (tester) async {
      final (hub, tools) = await pumpScreen(tester);
      final ids = await overTime(tools);
      final context = tester.element(find.byType(SharedScreen));
      openDemoPage<void>(
        context,
        GroupPlanPage(hub: hub, group: hub.g, id: ids.plan),
        'shared/plan',
        title: 'Renovation',
      );
      await tester.pumpAndSettle();
      final report = find.byKey(const ValueKey('plan-report-open'));
      await tester.ensureVisible(report);
      await tester.tap(report);
      await tester.pumpAndSettle();
      final wide = find.byKey(const ValueKey('report-wide'));
      expect(wide, findsOneWidget);
      await tester.tap(wide);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('plan-report-zoom')), findsOneWidget);
      expect(find.byKey(const ValueKey('plan-report-table')), findsOneWidget);
      expect(find.text('Total expense'), findsOneWidget);

      // The orientation button (16.6): landscape, then the phone's own
      // rotation again on leaving.
      final calls = <List<Object?>>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemChrome.setPreferredOrientations') {
            calls.add(List<Object?>.from(call.arguments as List));
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final turn = find.byKey(const ValueKey('report-turn'));
      expect(turn, findsOneWidget);
      expect(find.byTooltip('Turn to landscape'), findsOneWidget);
      await tester.tap(turn);
      await tester.pump();
      expect(calls, [
        ['DeviceOrientation.landscapeLeft', 'DeviceOrientation.landscapeRight'],
      ]);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(calls.last, isEmpty);
    });

    testWidgets('a pledge: Spread evenly fills its months, and each month '
        'says where it stands', (tester) async {
      final (hub, tools) = await pumpScreen(tester);
      final ids = await overTime(tools);
      final context = tester.element(find.byType(SharedScreen));
      openDemoPage<void>(
        context,
        GroupPlanPage(hub: hub, group: hub.g, id: ids.plan),
        'shared/plan',
        title: 'Renovation',
      );
      await tester.pumpAndSettle();
      final mine = find.byKey(ValueKey('plan-share-$a-open'));
      await tester.ensureVisible(mine);
      await tester.tap(mine);
      await tester.pumpAndSettle();
      expect(find.text('Your share'), findsOneWidget);
      await tester.tap(find.text('Spread evenly'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('pledge-spread-months')),
          matching: find.byType(TextField),
        ),
        '10',
      );
      final fill = find.byKey(const ValueKey('pledge-spread-fill'));
      await tester.ensureVisible(fill);
      await tester.tap(fill);
      await tester.pumpAndSettle();
      final pledge = tools.pledges(ids.plan)[a]!;
      final months = pledge.fields['schedule']!.split(',');
      expect(months.length, 10);
      expect(months.first, '2026-11=10000');
      // Nov 2026 is this month and nothing's logged: Due; December waits.
      expect(find.textContaining('Due'), findsWidgets);
      expect(find.textContaining('Coming'), findsWidgets);
    });

    testWidgets('an item paid over time shows its total and interest as '
        'it’s typed', (tester) async {
      final (hub, tools) = await pumpScreen(
        tester,
        platform: TargetPlatform.windows,
        width: 1440,
      );
      final ids = await overTime(tools);
      final l = tools.things.firstWhere((x) => x.id == ids.list);
      final context = tester.element(find.byType(SharedScreen));
      GroupToolFlows(
        hub,
        hub.g,
      ).thing(context, l, item: tools.item(ids.stove), details: true);
      await tester.pumpAndSettle();
      expect(
        find.text('Total ₱4263.48 · Interest and fees ₱1112.93'),
        findsOneWidget,
      );
    });

    testWidgets('Budgets: by account, then by person', (tester) async {
      final (hub, tools) = await pumpScreen(
        tester,
        platform: TargetPlatform.windows,
        width: 1440,
      );
      final ids = await overTime(tools);
      final context = tester.element(find.byType(SharedScreen));
      openDemoPage<void>(
        context,
        GroupPlanPage(hub: hub, group: hub.g, id: ids.plan),
        'shared/plan',
        title: 'Renovation',
      );
      await tester.pumpAndSettle();
      final table = find.byKey(const ValueKey('plan-budgets-table'));
      await tester.ensureVisible(table);
      await tester.pumpAndSettle();
      // ₱50,000 less the stove's ₱3,150.55.
      expect(
        find.descendant(of: table, matching: find.text('₱46849.45')),
        findsOneWidget,
      );
      await tester.tap(find.text('By person'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: table, matching: find.text('Everyone')),
        findsOneWidget,
      );
    });

    // Review 5: how it's worked out, the plan table's swipe, the note
    // toolbar and phone buttons.
    testWidgets(
      'an ⓘ opens how it’s worked out, with Why? and See every step',
      (tester) async {
        await pumpScreen(tester);
        final info = find.byKey(const ValueKey('formula-info-Where you stand'));
        await tester.ensureVisible(info);
        await tester.tap(info);
        await tester.pumpAndSettle();
        expect(
          find.text('How it’s worked out · Where you stand'),
          findsOneWidget,
        );
        expect(find.text('Owed to you − You owe'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('formula-why-Overall')));
        await tester.pumpAndSettle();
        expect(find.text('Hide why'), findsOneWidget);
        final all = find.byKey(const ValueKey('formula-see-all'));
        await tester.ensureVisible(all);
        await tester.tap(all);
        await tester.pumpAndSettle();
        expect(
          find.text('How it’s worked out · Where you stand'),
          findsNothing,
        );
      },
    );

    testWidgets('a plan’s Progress explains itself, and a swipe on its table '
        'changes the view', (tester) async {
      final (hub, tools) = await pumpScreen(tester);
      final plan = await tools.saveList('groupPlan', planFields('Lola'));
      final context = tester.element(find.byType(SharedScreen));
      openDemoPage<void>(
        context,
        GroupPlanPage(hub: hub, group: hub.g, id: plan),
        'shared/plan',
        title: 'Lola',
      );
      await tester.pumpAndSettle();
      final info = find.byKey(const ValueKey('formula-info-Progress'));
      await tester.ensureVisible(info);
      await tester.tap(info);
      await tester.pumpAndSettle();
      expect(find.text('How it’s worked out · Progress'), findsOneWidget);
      expect(
        find.text('Confirmed contributions + keepers’ own'),
        findsOneWidget,
      );
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      const split = 'What’s still to buy, and what’s been spent';
      const every = 'Every item on its lists, and its expenses';
      final empty = find.text('Nothing in it yet');
      await tester.ensureVisible(empty);
      await tester.pumpAndSettle();
      expect(find.text(split), findsOneWidget);
      await tester.fling(empty, const Offset(-Space.xxxl * 2, 0), 1000);
      await tester.pumpAndSettle();
      expect(find.text(every), findsOneWidget);
      await tester.fling(
        find.text('Nothing in it yet'),
        const Offset(Space.xxxl * 2, 0),
        1000,
      );
      await tester.pumpAndSettle();
      expect(find.text(split), findsOneWidget);
    });

    testWidgets('the note toolbar keeps writing going when pressed, with a '
        'picture already in the note', (tester) async {
      final (_, tools) = await pumpScreen(
        tester,
        tab: 'Notes',
        platform: TargetPlatform.windows,
        width: 1440,
      );
      const gate = '40000000-0000-4000-8000-000000000001.png';
      await tools.saveNote({
        'title': 'Gate',
        'text': 'It sticks:\n[file:$gate]',
        'files': '$gate|48000|Gate.png',
      });
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('note-read')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('note-body')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('note-tool-heading')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('note-tool-bullet')));
      await tester.pumpAndSettle();
      // Still writing: the toolbar is part of the text's tap region.
      final body = tester.widget<TextField>(
        find.byKey(const ValueKey('note-body')),
      );
      // The picture's line stays whole, and the bullet took the heading's
      // place: one mark per line.
      final lines = body.controller!.text.split('\n');
      expect(lines, contains('[file:$gate]'));
      expect(lines.where((l) => l.startsWith('- ')), hasLength(1));
      expect(lines.where((l) => l.startsWith('# ')), isEmpty);
      final insert = tester.widget<AppIconButton>(
        find.byKey(const ValueKey('note-insert-file')),
      );
      expect(insert.onPressed, isNotNull);
    });

    testWidgets('a phone’s group buttons are at most 40 tall', (tester) async {
      Iterable<double> heights() => [
        for (final m
            in find
                .descendant(
                  of: find.byType(SharedScreen),
                  matching: find.byWidgetPredicate(
                    (w) => w is ButtonStyleButton,
                  ),
                )
                .evaluate())
          tester
              .getSize(
                find
                    .descendant(
                      of: find.byWidget(m.widget),
                      matching: find.byType(Material),
                    )
                    .first,
              )
              .height,
      ];
      await pumpScreen(tester, tab: 'Plans');
      final phone = heights();
      expect(phone, isNotEmpty);
      for (final h in phone) {
        expect(h, lessThanOrEqualTo(Space.xxxl - Space.sm));
      }
    });

    // Review 6.
    testWidgets('a phone puts New plan first, tinted', (tester) async {
      final (_, tools) = await pumpScreen(tester, tab: 'Plans');
      final plan = await tools.saveList('groupPlan', planFields('Lola'));
      await tester.pumpAndSettle();
      double top(String key) => tester.getTopLeft(find.byKey(ValueKey(key))).dy;
      expect(top('plans-new'), lessThan(top('plans-card-$plan')));
      expect(
        tester
            .widget<OverviewCard>(find.byKey(const ValueKey('plans-new')))
            .accent,
        isTrue,
      );
    });
  });
}
