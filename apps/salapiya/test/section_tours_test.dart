import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/app/app_tour.dart';
import 'package:salapiya/app/history_data.dart' show HistoryPart;
import 'package:salapiya/app/history_page.dart' show historyParts;
import 'package:salapiya/app/overview_dashboard.dart' show OverviewTab;
import 'package:salapiya/app/section_tours.dart';
import 'package:salapiya/app/tour_sample.dart';
import 'package:salapiya/design_system/kit/kit.dart';
import 'package:salapiya/features/life/presentation/life_screen.dart'
    show lifeTabs;
import 'package:salapiya/local/finance_domain.dart' show financeType;
import 'package:salapiya/profile/what_to_show.dart' show groupsOnlyKeys;
import 'package:salapiya/prototype/scenarios.dart';
import 'package:salapiya/shared/shared_demo.dart' show demoHouseholdId;

import 'app_tour_test.dart'
    show androidTest, card, key, next, pumpApp, shellOf, titles, walk;

// 1.0 milestones 3 and 4: the Money, Debts, Overview, History, Groups and
// Life tours, through every tab and card on the sample; the tour button
// starting each section's own; and the first-time offer (DESIGN_SYSTEM §5
// Guided tour).

void windowsTest(String name, WidgetTesterCallback body) => testWidgets(
  name,
  body,
  variant: TargetPlatformVariant.only(TargetPlatform.windows),
);

const wide = Size(1440, 900), rail = Size(800, 800), narrow = Size(560, 800);
const phone = Size(360, 780);

/// Starts [section]'s tour from its button.
Future<void> tourOf(WidgetTester tester, AppDestination section) async {
  await shellOf(tester).select(section);
  await tester.pumpAndSettle();
  await tester.tap(key('tour-button-${section.name}'));
  await tester.pumpAndSettle();
}

Finder offerOf(AppDestination section) => key('tour-offer-${section.name}');

typedef Seen = ({
  String? chapter,
  String title,
  String body,
  String target,
  int position,
  int count,
  String? label,
});

/// Walks a tour of any length to its end, pressing the card's own button.
Future<List<Seen>> walkAll(
  WidgetTester tester, {
  Future<void> Function(TourStep step)? at,
}) async {
  final seen = <Seen>[];
  for (var i = 0; i < 150; i++) {
    final c = card(tester);
    if (c == null) break;
    seen.add((
      chapter: c.step.chapter,
      title: c.step.title,
      body: c.step.body,
      target: c.step.target,
      position: c.position,
      count: c.count,
      label: c.label,
    ));
    await at?.call(c.step);
    // [at] may have moved on itself, by tapping the real tab.
    if (card(tester)?.step != c.step) continue;
    final label = c.step.action ?? (c.last == true ? 'Done' : 'Next');
    await tester.tap(
      find.descendant(of: find.byType(TourCard), matching: find.text(label)),
    );
    await tester.pumpAndSettle();
  }
  return seen;
}

/// Each chapter's steps count 1 to n, its own n on every step; and every
/// card carries the sample's tag.
void expectCounted(List<Seen> seen) {
  final chapters = <String?, List<Seen>>{};
  for (final s in seen) {
    (chapters[s.chapter] ??= []).add(s);
  }
  for (final MapEntry(key: chapter, value: steps) in chapters.entries) {
    expect(
      [for (final s in steps) '${s.position} of ${s.count}'],
      [for (var i = 1; i <= steps.length; i++) '$i of ${steps.length}'],
      reason: '$chapter',
    );
  }
  expect({for (final s in seen) s.label}, {sampleLabel});
}

List<String> targets(List<Seen> seen) => [for (final s in seen) s.target];

/// Presses a lead's Show me.
Future<void> showMe(WidgetTester tester) async {
  await tester.tap(
    find.descendant(of: find.byType(TourCard), matching: find.text('Show me')),
  );
  await tester.pumpAndSettle();
}

List<String?> chapters(List<Seen> seen) => [
  for (var i = 0; i < seen.length; i++)
    if (i == 0 || seen[i - 1].chapter != seen[i].chapter) seen[i].chapter,
];

const moneyWindows = [
  'money-tabs', 'money-actions',
  // Accounts.
  'money-available', 'money-in', 'money-out', 'money-due', 'money-accounts',
  'money-attention', 'money-balance', 'money-recent',
  // Activity.
  'money-tab-Activity', 'activity-filters', 'activity-type',
  'activity-totals', 'money-activity',
  // Credit & Installments.
  'money-tab-Cards', 'money-actions', 'cards-debt', 'cards-due-next',
  'cards-still-due', 'cards-available', 'cards-yours', 'cards-dues',
  'cards-debt-chart', 'cards-attention', 'cards-recent',
  // Planning.
  'money-tab-Planning', 'money-actions', 'planning-budgets', 'planning-aside',
  'planning-upcoming', 'planning-forecast', 'planning-budgets-card',
  'planning-upcoming-card', 'planning-goals-card', 'planning-forecast-card',
  'planning-recurring-card',
  // Reports.
  'money-tab-Reports', 'money-actions', 'report-filters', 'report-spending',
  'report-income', 'report-in', 'report-out', 'report-where',
  'report-categories', 'report-over-time', 'report-debts-cards',
  'report-budgets', 'report-records',
  // Import.
  'money-tab-Import', 'money-actions', 'import-waiting', 'import-last',
  'import-history', 'import-supported',
  // Files.
  'money-tab-Files', 'money-actions', 'files-attached', 'files-here',
  'files-missing', 'files-checked', 'files-list', 'files-attention',
  'files-backups',
];
const moneyPhone = [
  'money-tabs',
  'money-available',
  'money-accounts',
  'money-card-debt',
  'money-recent',
  'money-places',
  'money-charts',
  'money-tab-Activity',
  'activity-filters',
  'activity-type',
  'activity-totals',
  'money-activity',
  'money-tab-Cards',
  'cards-report',
  'cards-debt',
  'cards-due-next',
  'cards-still-due',
  'cards-available',
  'cards-yours',
  'cards-dues',
  'cards-debt-chart',
  'cards-attention',
  'cards-recent',
  'money-tab-Planning',
  'planning-budgets',
  'planning-aside',
  'planning-upcoming',
  'planning-forecast',
  'planning-budgets-card',
  'planning-upcoming-card',
  'planning-goals-card',
  'planning-forecast-card',
  'planning-recurring-card',
  'money-tab-Reports',
  'report-filters',
  'report-spending',
  'report-income',
  'report-in',
  'report-out',
  'report-where',
  'report-categories',
  'report-over-time',
  'report-debts-cards',
  'report-budgets',
  'report-records',
  'money-tab-Import',
  'import-waiting',
  'import-last',
  'import-history',
  'import-supported',
  'money-tab-Files',
  'files-attached',
  'files-here',
  'files-missing',
  'files-checked',
  // On a phone Needs attention comes first, and the tour follows the page.
  'files-attention',
  'files-list',
  'files-backups',
];
const debtsWindows = [
  'debts-tabs',
  'debts-quick-actions',
  'debts-owed',
  'debts-overdue',
  'debts-next',
  'debts-month',
  'debts-needs',
  'debts-yours',
  'debts-due-next',
  'debts-owed-trend',
  'debts-tab-Schedule',
  'debts-dues',
  'debts-by-month',
  'debts-tab-Payments',
  'debts-paid',
  'debts-breakdowns',
  'debts-payments',
];
const debtsPhone = [
  'debts-tabs',
  'debts-owed',
  'debts-actions',
  'debts-needs',
  'debts-yours',
  'debts-places',
  'debts-charts',
  'debts-tab-Schedule',
  'debts-dues',
  'debts-by-month',
];
const overviewWindows = [
  'overview-tabs',
  'overview-actions',
  'overview-available',
  'overview-spent',
  'overview-income',
  'overview-owed',
  'overview-spending',
  'overview-dues',
  'overview-insights',
  'overview-recent',
  'overview-today',
  'overview-groups',
  'overview-tab-Spending',
  'overview-categories',
  'overview-budgets',
  'overview-largest',
  'overview-tab-Debts & Dues',
  'overview-dues',
  'overview-owed-trend',
  'overview-debts',
  'overview-tab-Accounts & Activity',
  'overview-account',
  'overview-activity',
  ...overviewLife,
  'overview-tab-Groups',
  'overview-groups-list',
  'overview-groups-needs',
  'overview-groups-plans',
  'overview-groups-things',
];

/// The Overview's Life tab on a profile with Groceries and Meals off.
const overviewLife = [
  'overview-tab-Life',
  'overview-life-today',
  'overview-life-this-week',
  'overview-life-overdue',
  'overview-life-next',
  'overview-life-week',
  'overview-life-tasks',
  'overview-life-progress',
  'overview-life-career',
  'overview-life-reminders',
];

/// Groups on the sample: its groups, then its Household, wide and the
/// rail; then below 600 and a phone, which stack.
const groupsChooser = ['groups-start', 'groups-earlier', 'groups-open'];
const groupsWindows = [
  ...groupsChooser,
  'groups-tabs',
  'groups-switcher',
  'groups-actions',
  'group-standing',
  'group-needs',
  'group-expenses',
  'group-everyone',
  'group-tools',
  'group-over-time',
  'groups-tab-Payments',
  'group-waiting',
  'group-waiting-others',
  'group-payments',
  'groups-tab-Plans',
  'group-plan',
  'group-new-plan',
  'group-lists',
  'group-plan-months',
  ...planWindows,
  'groups-tab-Tasks',
  'group-tasks-add',
  'group-tasks-week',
  'group-tasks',
  'groups-tab-Polls & Questions',
  'group-ask',
  'group-threads',
  'group-thread',
  'groups-tab-Notes',
  'group-pages',
  'group-page',
  'groups-tab-History',
  'group-history',
  'groups-tab-My Records',
  'group-compare',
  'group-look',
  'group-records',
  'group-earlier',
  'groups-tab-Manage Group',
  'group-invite',
  'group-add-person',
  'group-people',
  'group-about',
  'group-admins',
  'group-roles',
  'group-tools-card',
  'group-can',
  'group-invitations',
];
const groupsNarrow = [
  ...groupsChooser,
  'groups-tabs',
  'groups-switcher',
  'groups-actions',
  'group-standing',
  'group-needs',
  'group-everyone',
  'group-expenses',
  'group-tools',
  'group-over-time',
  'groups-tab-Payments',
  'group-waiting',
  'group-waiting-others',
  'group-payments',
  'groups-tab-Plans',
  'group-plan',
  'group-new-plan',
  'group-lists',
  'group-plan-months',
  ...planNarrow,
  'groups-tab-Tasks',
  'group-tasks-add',
  'group-tasks-week',
  'group-tasks',
  'groups-tab-Polls & Questions',
  'group-ask',
  'group-threads',
  'groups-tab-Notes',
  'group-pages',
  'groups-tab-History',
  'group-history',
  'groups-tab-My Records',
  'group-compare',
  'group-look',
  'group-records',
  'group-earlier',
  'groups-tab-Manage Group',
  'group-people',
  'group-roles',
  'group-invitations',
  'group-about',
  'group-admins',
  'group-tools-card',
  'group-can',
];
const groupsPhone = [
  ...groupsChooser,
  'groups-tabs',
  'groups-switcher',
  'group-standing',
  'group-expenses',
  'group-everyone',
  'group-tools',
  'group-charts',
  'groups-tab-Payments',
  'group-waiting',
  'group-waiting-others',
  'group-payments',
  'groups-tab-Plans',
  'group-new-plan',
  'group-plan',
  'group-lists',
  'group-plan-months',
  ...planPhone,
  'groups-tab-Tasks',
  'group-tasks-add',
  'group-tasks',
  'groups-tab-Polls & Questions',
  'group-ask',
  'group-threads',
  'groups-tab-Notes',
  'group-pages',
  'groups-tab-History',
  'group-history',
  'groups-tab-My Records',
  'group-compare',
  'group-look',
  'group-records',
  'group-earlier',
  'groups-tab-Manage Group',
  'group-invite-add',
  'group-people',
  'group-roles',
  'group-invitations',
  'group-about',
  'group-admins',
  'group-tools-card',
  'group-can',
];

/// Life with Groceries and Meals off, wide and the rail; below 600 stacks
/// a few cards in a phone's order.
const lifeTasks = [
  'life-tab-Tasks',
  'life-tasks-todo',
  'life-tasks-overdue',
  'life-tasks-today',
  'life-tasks-week',
  'life-tasks-next',
  'life-tasks-priority',
  'life-tasks-list',
];
const lifeWindows = [
  'life-tabs',
  'life-actions',
  'life-today',
  'life-week',
  'life-overdue',
  'life-next',
  'life-month',
  'life-day',
  'life-overdue-card',
  'life-coming',
  ...lifeTasks,
  'life-tab-Learning',
  'life-actions',
  'life-learning-doing',
  'life-learning-next',
  'life-learning-waiting',
  'life-learning-finished',
  'life-learning-now',
  'life-learning-up-next',
  'life-learning-list',
  'life-tab-Books',
  'life-actions',
  'life-books-doing',
  'life-books-waiting',
  'life-books-finished',
  'life-books-now',
  'life-books-up-next',
  'life-books-list',
  'life-tab-Career',
  'life-actions',
  'life-career-active',
  'life-career-interviewing',
  'life-career-next',
  'life-career-followups',
  'life-career-stands',
  'life-career-steps',
  'life-career-list',
];
const lifeNarrow = [
  'life-tabs',
  'life-actions',
  'life-today',
  'life-week',
  'life-overdue',
  'life-next',
  'life-overdue-card',
  'life-month',
  'life-day',
  'life-coming',
  ...lifeTasks,
  'life-tab-Learning',
  'life-actions',
  'life-learning-doing',
  'life-learning-next',
  'life-learning-waiting',
  'life-learning-finished',
  'life-learning-up-next',
  'life-learning-now',
  'life-learning-list',
  'life-tab-Books',
  'life-actions',
  'life-books-doing',
  'life-books-waiting',
  'life-books-finished',
  'life-books-now',
  'life-books-up-next',
  'life-books-list',
  'life-tab-Career',
  'life-actions',
  'life-career-active',
  'life-career-interviewing',
  'life-career-next',
  'life-career-followups',
  'life-career-steps',
  'life-career-stands',
  'life-career-list',
];
const lifePhone = [
  'life-tabs',
  'life-pill',
  'life-today',
  'life-month',
  'life-day',
  'life-overdue-card',
  'life-coming',
  'life-places',
  ...lifeTasks,
  'life-tab-Learning',
  'life-learning-doing',
  'life-learning-next',
  'life-learning-waiting',
  'life-learning-finished',
  'life-learning-up-next',
  'life-learning-now',
  'life-learning-list',
  'life-tab-Books',
  'life-books-doing',
  'life-books-waiting',
  'life-books-finished',
  'life-books-now',
  'life-books-up-next',
  'life-books-list',
  'life-tab-Career',
  'life-career-active',
  'life-career-interviewing',
  'life-career-next',
  'life-career-followups',
  'life-career-steps',
  'life-career-stands',
  'life-career-list',
];

/// What Life's Groceries and Meals add, by platform.
const foodWindows = [
  'life-tab-Groceries',
  'life-actions',
  'grocery-next-trip',
  'grocery-usual',
  'grocery-your-lists',
  'life-tab-Meals',
  'life-actions',
  'meals-today',
  'meals-week',
  'meals-prep',
  'meals-dishes',
];
const foodPhone = [
  'life-tab-Groceries',
  'grocery-places',
  'grocery-list',
  'grocery-closed-lists',
  'life-tab-Meals',
  'meals-today',
  'meals-week',
  'meals-places',
];
const historyAll = ['Search', 'Parts', 'By day or by part', 'What you did'];

/// A plan's own steps (revised 22 Dec), as a plan's compass tours them:
/// House renovation's page and its monthly report. The Groups tour's Plans
/// chapter has the same, after opening the plan (`group-plan-months`).
const planPage = [
  'plan-progress',
  'plan-shares',
  'plan-accounts',
  'plan-keepers',
  'plan-budgets',
  'plan-lists',
];
const planWindows = [
  ...planPage,
  'plan-lines',
  'plan-table',
  'plan-edit',
  'plan-report-open',
  'plan-report',
];
const planNarrow = [
  ...planPage,
  'plan-table',
  'plan-lines',
  'plan-edit',
  'plan-report-open',
  'plan-report',
];
const planPhone = [
  ...planPage,
  'plan-table',
  'plan-lines',
  'plan-edit',
  'plan-report-open',
  'report-switcher',
  'report-wide',
  'report-spending',
  'report-money-in',
  'report-remaining',
];

/// The profile's own Household's Plans tab.
Future<void> openPlans(WidgetTester tester) async {
  await shellOf(tester).select(AppDestination.shared);
  await tester.pumpAndSettle();
  if (key('group-card-$demoHouseholdId').evaluate().isNotEmpty) {
    await tester.tap(key('group-card-$demoHouseholdId'));
    await tester.pumpAndSettle();
  }
  await tester.tap(
    find.descendant(of: key('shared-tabs'), matching: find.text('Plans')),
  );
  await tester.pumpAndSettle();
}

/// The profile's own House renovation, from its Plans tab.
Future<void> openRenovation(WidgetTester tester) async {
  final plan = find.text('House renovation').first;
  await Scrollable.ensureVisible(tester.element(plan), alignment: .5);
  await tester.pumpAndSettle();
  await tester.tap(plan);
  await tester.pumpAndSettle();
}

Future<void> back(WidgetTester tester) async {
  await tester.tap(
    find.descendant(of: find.byType(TourCard), matching: find.text('Back')),
  );
  await tester.pumpAndSettle();
}

void main() {
  tearDown(() {
    expect(TourGate.running, isFalse);
    // However a tour ended, the profile's own records are back.
    expect(TourSample.on, isFalse);
  });

  group('each tour', () {
    for (final (name, size) in [
      ('wide', wide),
      ('the rail', rail),
      ('below 600', narrow),
    ]) {
      windowsTest('Windows $name: every tab and card, counted per tab', (
        tester,
      ) async {
        final stacked = size == narrow;
        final session = await pumpApp(tester, size: size, frame: true);
        final nav = shellOf(tester);
        await tourOf(tester, AppDestination.overview);
        final overview = await walkAll(tester);
        expect(targets(overview), overviewWindows);
        expect(chapters(overview), [
          'Overview',
          'Summary',
          'Spending',
          'Debts & Dues',
          'Accounts & Activity',
          'Life',
          'Groups',
        ]);
        expectCounted(overview);
        await tourOf(tester, AppDestination.shared);
        final groups = await walkAll(tester);
        expect(targets(groups), stacked ? groupsNarrow : groupsWindows);
        expect(chapters(groups), [
          'Your groups',
          'Groups',
          'Home',
          'Payments',
          'Plans',
          'Tasks',
          'Polls & Questions',
          'Notes',
          'History',
          'My Records',
          'Manage Group',
        ]);
        expectCounted(groups);
        expect(nav.tab, 'Home');
        await tourOf(tester, AppDestination.life);
        final life = await walkAll(tester);
        expect(targets(life), stacked ? lifeNarrow : lifeWindows);
        expect(chapters(life), [
          'Life',
          'Calendar',
          'Tasks',
          'Learning',
          'Books',
          'Career',
        ]);
        expectCounted(life);
        expect(nav.tab, 'Calendar');
        await tourOf(tester, AppDestination.money);
        final money = await walkAll(tester);
        expect(targets(money), moneyWindows);
        expect(chapters(money), [
          'Money',
          'Accounts',
          'Activity',
          'Credit & Installments',
          'Planning',
          'Reports',
          'Import',
          'Files',
        ]);
        expectCounted(money);
        expect(nav.tab, 'Accounts');
        await tourOf(tester, AppDestination.debts);
        final debts = await walkAll(tester);
        expect(targets(debts), debtsWindows);
        expectCounted(debts);
        expect(nav.tab, 'Summary');
        await tourOf(tester, AppDestination.history);
        final history = await walkAll(tester);
        expect([for (final s in history) s.title], historyAll);
        expect(history.last.count, 4);
        expect(session.toursSeen, {
          'overview',
          'groups',
          'life',
          'money',
          'debts',
          'history',
        });
        expect(nav.tab, 'All');
        expect(tester.takeException(), isNull);
      });
    }

    androidTest('a phone: Groups and Life, in a phone\'s own steps', (
      tester,
    ) async {
      final session = await pumpApp(tester, size: phone);
      await tourOf(tester, AppDestination.shared);
      final groups = await walkAll(tester);
      expect(targets(groups), groupsPhone);
      expectCounted(groups);
      await tourOf(tester, AppDestination.life);
      final life = await walkAll(tester);
      expect(targets(life), lifePhone);
      expectCounted(life);
      expect(session.toursSeen, {'groups', 'life'});
      expect(tester.takeException(), isNull);
    });

    for (final android in [false, true]) {
      (android ? androidTest : windowsTest)(
        'Life with Groceries and Meals on (${android ? 'a phone' : 'Windows'})',
        (tester) async {
          await pumpApp(
            tester,
            size: android ? phone : wide,
            frame: !android,
            session: PrototypeSession()
              ..select(OverviewScenario.local)
              ..show = {
                'Cards',
                'Planning',
                'debts',
                'groups',
                'groceries',
                'meals',
              },
          );
          await tourOf(tester, AppDestination.life);
          expect(
            card(tester)!.step.body,
            startsWith(lifeTabsSentence(lifeTabs)),
          );
          final life = await walkAll(tester);
          expect([
            for (final s in life)
              if (s.chapter == 'Groceries' || s.chapter == 'Meals') s.target,
          ], android ? foodPhone : foodWindows);
          expectCounted(life);
          if (!android) {
            await tourOf(tester, AppDestination.overview);
            final overview = targets(await walkAll(tester));
            expect(overview, contains('overview-home'));
            expect(
              overview,
              containsAll(['overview-life-groceries', 'overview-life-meals']),
            );
          }
          expect(tester.takeException(), isNull);
        },
      );
    }

    // 1.0 milestone 5: the sample is made up, so its figures show whatever
    // Hide amounts says, and every step is there; the profile's own stay
    // hidden before and after.
    for (final (name, android, sections) in [
      (
        'Windows: Money, Debts',
        false,
        const [AppDestination.money, AppDestination.debts],
      ),
      (
        'Windows: the Overview, Life, History',
        false,
        const [
          AppDestination.overview,
          AppDestination.life,
          AppDestination.history,
        ],
      ),
      ('Windows: Groups', false, const [AppDestination.shared]),
      (
        'a phone: Money, Debts',
        true,
        const [AppDestination.money, AppDestination.debts],
      ),
      (
        'a phone: Life, History',
        true,
        const [AppDestination.life, AppDestination.history],
      ),
      ('a phone: Groups', true, const [AppDestination.shared]),
    ]) {
      (android ? androidTest : windowsTest)(
        'with Hide amounts on, every step shows the sample\'s figures ($name)',
        (tester) async {
          final session = PrototypeSession()
            ..select(OverviewScenario.local)
            ..show = {
              'Cards',
              'Planning',
              'debts',
              'groups',
              'groceries',
              'meals',
              'Reports',
              'Import',
              'Files',
            }
            ..hideAmounts = true;
          await pumpApp(
            tester,
            size: android ? phone : wide,
            frame: !android,
            session: session,
          );
          final hidden = find.textContaining(RegExp('Amounts? hidden'));
          final expected = {
            AppDestination.money: android ? moneyPhone : moneyWindows,
            AppDestination.debts: android ? debtsPhone : debtsWindows,
            AppDestination.shared: android ? groupsPhone : groupsWindows,
          };
          for (final section in sections) {
            await tourOf(tester, section);
            final seen = await walkAll(
              tester,
              at: (step) async =>
                  expect(hidden, findsNothing, reason: step.target),
            );
            if (expected[section] case final steps?) {
              expect(targets(seen), steps);
            }
            expect(seen.length, greaterThan(3), reason: section.label);
            if (section != AppDestination.history) expectCounted(seen);
          }
          expect(session.hideAmounts, isTrue);
          await shellOf(tester).select(AppDestination.money);
          await tester.pumpAndSettle();
          expect(hidden, findsWidgets);
          expect(find.textContaining('₱'), findsNothing);
          expect(tester.takeException(), isNull);
        },
      );
    }

    androidTest('a phone: Money, Debts and History; no Overview', (
      tester,
    ) async {
      final session = await pumpApp(tester, size: phone);
      expect(shellOf(tester).shown, isNot(contains(AppDestination.overview)));
      await tourOf(tester, AppDestination.money);
      final money = await walkAll(tester);
      expect(targets(money), moneyPhone);
      expect(chapters(money), contains('Credit'));
      expectCounted(money);
      await tourOf(tester, AppDestination.debts);
      final debts = await walkAll(tester);
      // No quick actions, one tile and no Payments tab on a phone.
      expect(targets(debts), debtsPhone);
      expectCounted(debts);
      await tourOf(tester, AppDestination.history);
      expect(titles(await walk(tester)), historyAll);
      expect(session.toursSeen, {'money', 'debts', 'history'});
      expect(tester.takeException(), isNull);
    });

    windowsTest('the first step names the tabs on show and the sample', (
      tester,
    ) async {
      await pumpApp(tester, size: wide, frame: true);
      await tourOf(tester, AppDestination.money);
      expect(
        card(tester)!.step.body,
        'Accounts has your balances and Activity everything you’ve logged. '
        'Credit & Installments has your cards and pay-later accounts, '
        'Planning your budgets and goals, Reports where your money went, '
        'Import bank files, and Files your statements and receipts. '
        '$sampleSentence',
      );
      expect(card(tester)!.label, sampleLabel);
      expect(find.text(sampleLabel), findsOneWidget);
      expect(find.text('MONEY · 1\u00A0OF\u00A02'), findsOneWidget);
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      await tourOf(tester, AppDestination.overview);
      expect(
        card(tester)!.step.body,
        'Summary is where things stand at a glance. Spending is where '
        'money went this month, Debts & Dues what’s due and what you owe, '
        'and Accounts & Activity each balance and what’s new. Life and '
        'Groups sum up those sections. $sampleSentence',
      );
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      // A profile with groups of its own has no lead; the tour opens on the
      // sample's groups.
      await tourOf(tester, AppDestination.shared);
      expect(card(tester)!.step.title, 'Create or join');
      expect(card(tester)!.step.body, endsWith(sampleSentence));
      expect(find.text('YOUR GROUPS · 1\u00A0OF\u00A03'), findsOneWidget);
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      await tourOf(tester, AppDestination.life);
      expect(
        card(tester)!.step.body,
        'Calendar has your days at a glance, Tasks what you need to do, '
        'Learning what you’re learning, Books what you’re reading, and '
        'Career your job applications. $sampleSentence',
      );
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
    });

    test('the sentences, built from what\'s shown', () {
      expect(
        moneyTabsSentence(const ['Accounts', 'Activity'], desktop: true),
        'Accounts has your balances and Activity everything you’ve logged.',
      );
      expect(
        moneyTabsSentence(const [
          'Accounts',
          'Activity',
          'Cards',
          'Planning',
        ], desktop: false),
        endsWith(
          'Credit has your cards and pay-later accounts and Planning your '
          'budgets and goals.',
        ),
      );
      expect(
        overviewTabsSentence(const ['Life', 'Groups']),
        'Life and Groups sum up those sections.',
      );
      expect(
        historyPartsSentence(const [], desktop: false),
        'All shows everything.',
      );
      expect(
        historyPartsSentence(HistoryPart.values, desktop: true),
        'All shows everything. Money, Debts, Groups and Life show only '
        'theirs.',
      );
      expect(
        lifeTabsSentence(lifeTabs),
        'Calendar has your days at a glance, Tasks what you need to do, '
        'Groceries your shopping lists, Meals what you eat and cook, '
        'Learning what you’re learning, Books what you’re reading, and '
        'Career your job applications.',
      );
      expect(
        lifeTabsSentence(const ['Tasks', 'Books']),
        'Tasks has what you need to do and Books what you’re reading.',
      );
      // Groups opens on the sample's groups; a profile with none has a
      // lead first, its words by where it stands.
      expect(
        groupsTour(desktop: true).steps.first.body,
        endsWith(sampleSentence),
      );
      TourStep groupsLead(GroupsStart start) =>
          sectionLead(AppDestination.shared, start: start, onShow: () {});
      expect(groupsLead(GroupsStart.none).title, 'No groups yet');
      expect(
        groupsLead(GroupsStart.signIn).title,
        'Groups need a Google sign-in',
      );
      for (final s in AppDestination.values) {
        final lead = sectionLead(s, onShow: () {});
        expect(lead.lead, isTrue);
        expect(lead.action, 'Show me');
        expect(lead.target, '${SectionTours.of(s)}-lead');
        expect(lead.body, contains('looks like this tour’s sample'));
      }
      // Groups-only: the groups' quick actions, and the sample said on
      // Log from here when there's no tab row.
      final only = overviewTour(shown: const ['Groups'], moneyOff: true);
      expect(
        only.steps[1].body,
        'Split a bill, add a shared expense, or log a payment between '
        'members. Each opens the same form as New. $sampleSentence',
      );
      expect(
        SectionTourOffer.bodyOf(AppDestination.overview, single: true),
        'A tour with sample records shows what each card is for.',
      );
    });

    androidTest('a tab turned off is left out, with its cards', (tester) async {
      // What to show with Planning off (and nothing in it).
      final session = PrototypeSession()
        ..select(OverviewScenario.local)
        ..show = {'Cards', 'Reports', 'debts', 'groups'};
      await pumpApp(tester, size: phone, session: session);
      await tourOf(tester, AppDestination.money);
      expect(card(tester)!.step.body, isNot(contains('Planning')));
      final steps = await walkAll(tester);
      expect(chapters(steps), [
        'Money',
        'Accounts',
        'Activity',
        'Credit',
        'Reports',
      ]);
      expect(targets(steps), isNot(contains('planning-budgets')));
      expectCounted(steps);
    });
  });

  group('the sample', () {
    test('it covers every Money tab, and its actions do nothing', () {
      final session = PrototypeSession()..select(OverviewScenario.empty);
      addTearDown(session.dispose);
      final money = sampleMoneySource(session);
      final types = {for (final r in money.snapshot.current) financeType(r)};
      expect(money.snapshot.accounts, hasLength(4));
      expect(
        types,
        containsAll([
          'creditCard',
          'budget',
          'savingsGoal',
          'recurrence',
          'cashImport',
          'financialFile',
          'debtImport',
        ]),
      );
      expect(money.complete, isTrue);
      expect(money.pending || money.needsReview, isFalse);
      expect(money.draftCount, isNull);
      // Nothing to save to: each action is a no-op.
      money.actions.logExpense(null);
      money.actions.addAccount();
      sampleDebtsSource(session).actions.addDebt();
      // The same records for Debts and the Overview.
      expect(
        identical(sampleDebtsSource(session).snapshot, money.snapshot),
        isTrue,
      );
      expect(sampleOverviewSource(session).available, isNotNull);
    });

    test('Hide amounts leaves the sample\'s amounts showing', () {
      final session = PrototypeSession()..hideAmounts = true;
      addTearDown(session.dispose);
      final money = sampleMoneySource(session);
      expect(money.hidden, isFalse);
      expect(money.amount(BigInt.from(12345)), '₱123.45');
      expect(sampleDebtsSource(session).hidden, isFalse);
      expect(sampleSharedSource(session).hidden, isFalse);
      final overview = sampleOverviewSource(session);
      expect(overview.hidden, isFalse);
      expect(overview.recent.first.amount, startsWith('₱'));
      // The session's own stay hidden, and a widget reading it follows the
      // sample only while that shows.
      expect(session.amount(BigInt.from(12345)), 'Amount hidden');
      expect(TourSample.hides(session), isTrue);
      expect(TourSample.amount(session, BigInt.from(12345)), 'Amount hidden');
      TourSample.show();
      expect(TourSample.hides(session), isFalse);
      expect(TourSample.amount(session, BigInt.from(12345)), '₱123.45');
      TourSample.hide();
    });

    for (final android in [false, true]) {
      (android ? androidTest : windowsTest)(
        'a new empty profile tours on the sample, saves nothing, and gets '
        'its own screens back (${android ? 'a phone' : 'Windows'})',
        (tester) async {
          final session = await pumpApp(
            tester,
            size: android ? phone : wide,
            frame: !android,
            session: PrototypeSession()..select(OverviewScenario.empty),
          );
          final started = session.started, skipped = session.startedSkip;
          final show = session.show, hidden = session.hideAmounts;
          if (!android) {
            await shellOf(tester).select(AppDestination.overview);
            await tester.pumpAndSettle();
            expect(key('overview-start'), findsOneWidget);
            await tourOf(tester, AppDestination.overview);
            // The lead on Getting started first; then Getting started and
            // What you chose give way to the sample.
            expect(card(tester)!.step.target, 'overview-lead');
            expect(key('overview-start'), findsOneWidget);
            await showMe(tester);
            expect(key('overview-start'), findsNothing);
            expect(key('overview-chose'), findsNothing);
            expect(targets(await walkAll(tester)), overviewWindows);
            expect(key('overview-start'), findsOneWidget);
          }
          await shellOf(tester).select(AppDestination.money);
          await tester.pumpAndSettle();
          final own = android ? 'money-start' : 'money-empty';
          expect(key(own), findsOneWidget);
          await tourOf(tester, AppDestination.money);
          expect(card(tester)!.step.target, 'money-lead');
          expect(TourSample.on, isFalse);
          await showMe(tester);
          expect(TourSample.on, isTrue);
          expect(key(own), findsNothing);
          expect(key('money-accounts'), findsOneWidget);
          expect(
            targets(await walkAll(tester)),
            android ? moneyPhone : moneyWindows,
          );
          // Back to the profile's own, empty Money.
          expect(key(own), findsOneWidget);
          expect(key('money-accounts'), findsNothing);
          await tourOf(tester, AppDestination.debts);
          expect(key('debts-empty'), findsOneWidget);
          await showMe(tester);
          expect(key('debts-empty'), findsNothing);
          expect(
            targets(await walkAll(tester)),
            android ? debtsPhone : debtsWindows,
          );
          expect(key('debts-empty'), findsOneWidget);
          // Nothing saved: Getting started isn't marked done by the
          // sample's accounts, and the rest is as it was.
          expect(session.started, started);
          expect(session.startedSkip, skipped);
          expect(session.show, show);
          expect(session.hideAmounts, hidden);
          expect(tester.takeException(), isNull);
        },
      );
    }

    windowsTest('Life and Groups in the Overview and History show the '
        'sample too, and the profile\'s own after', (tester) async {
      final session = await pumpApp(tester, size: wide, frame: true);
      Finder tab(String label) =>
          find.descendant(of: key('overview-tabs'), matching: find.text(label));
      await tourOf(tester, AppDestination.overview);
      expect(tab('Life'), findsOneWidget);
      expect(tab('Groups'), findsOneWidget);
      expect(key('overview-today'), findsOneWidget);
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      final parts = historyParts(session);
      expect(parts, containsAll([HistoryPart.life, HistoryPart.groups]));
      await tourOf(tester, AppDestination.history);
      expect(historyParts(session), parts);
      await next(tester);
      expect(card(tester)!.step.title, 'Parts');
      expect(
        card(tester)!.step.body,
        'All shows everything. Money, Debts, Groups and Life show only '
        'theirs.',
      );
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(historyParts(session), parts);
    });

    for (final android in [false, true]) {
      (android ? androidTest : windowsTest)(
        'a new profile with no group starts on its own Groups, tours the '
        'sample\'s groups and Household, saves nothing, and gets its own '
        'Groups and Life back '
        '(${android ? 'a phone' : 'Windows'})',
        (tester) async {
          final session = await pumpApp(
            tester,
            size: android ? phone : wide,
            frame: !android,
            session: PrototypeSession()..select(OverviewScenario.empty),
          );
          final show = session.show, hidden = session.hideAmounts;
          await shellOf(tester).select(AppDestination.shared);
          await tester.pumpAndSettle();
          final own = key('shared-connect').evaluate().isNotEmpty
              ? 'shared-connect'
              : 'shared-empty';
          expect(key(own), findsOneWidget);
          await tourOf(tester, AppDestination.shared);
          // The lead first, on the profile's own Groups, its words by where
          // it stands; Show me turns the sample on.
          expect(TourSample.on, isFalse);
          expect(key(own), findsOneWidget);
          final lead = card(tester)!;
          expect(lead.step.target, 'groups-lead');
          expect(lead.label, isNull);
          expect(
            lead.step.title,
            own == 'shared-connect'
                ? 'Groups need a Google sign-in'
                : 'No groups yet',
          );
          await showMe(tester);
          expect(TourSample.on, isTrue);
          expect(key(own), findsNothing);
          expect(
            targets(await walkAll(tester)),
            android ? groupsPhone : groupsWindows,
          );
          expect(key(own), findsOneWidget);
          await tourOf(tester, AppDestination.life);
          expect(card(tester)!.step.target, 'life-lead');
          await showMe(tester);
          final life = await walkAll(tester);
          expectCounted(life);
          expect(life.length, greaterThan(30));
          expect(session.show, show);
          expect(session.hideAmounts, hidden);
          expect(session.toursSeen, {'groups', 'life'});
          expect(tester.takeException(), isNull);
        },
      );
    }

    windowsTest('a groups-only Overview tours the sample\'s groups, then '
        'shows the profile\'s own', (tester) async {
      await pumpApp(
        tester,
        size: wide,
        frame: true,
        session: PrototypeSession()..show = {'groups', ...groupsOnlyKeys},
      );
      final nav = shellOf(tester);
      await nav.select(AppDestination.overview);
      await tester.pumpAndSettle();
      await tourOf(tester, AppDestination.overview);
      expect(TourSample.on, isTrue);
      final steps = await walkAll(tester);
      expect(steps.first.title, 'Log from here');
      expect(
        steps.first.body,
        'Split a bill, add a shared expense, or log a payment between '
        'members. Each opens the same form as New. $sampleSentence',
      );
      expect(targets(steps).skip(1), [
        'overview-groups-list',
        'overview-groups-needs',
        'overview-groups-plans',
        'overview-groups-things',
      ]);
      expectCounted(steps);
      expect(TourSample.on, isFalse);
      expect(tester.takeException(), isNull);
    });

    androidTest('Skip partway through hides the sample', (tester) async {
      await pumpApp(
        tester,
        size: phone,
        session: PrototypeSession()..select(OverviewScenario.empty),
      );
      await tourOf(tester, AppDestination.money);
      await next(tester);
      await next(tester);
      expect(TourSample.on, isTrue);
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(TourSample.on, isFalse);
      expect(key('money-start'), findsOneWidget);
    });
  });

  group('tap-through', () {
    windowsTest('the tabs switch, by the card or the tab itself, nothing '
        'opens or saves, and the tour ends on the first tab', (tester) async {
      final session = await pumpApp(tester, size: wide, frame: true);
      final nav = shellOf(tester);
      final show = session.show, hidden = session.hideAmounts;
      await tourOf(tester, AppDestination.money);
      expect(nav.tab, 'Accounts');
      final tabs = <String?>{};
      await walkAll(
        tester,
        at: (step) async {
          tabs.add(nav.tab);
          if (step.target == SectionTourTargets.moneyActions &&
              nav.tab == 'Accounts') {
            // A quick action under the dim opens no form.
            await tester.tap(
              find.text('Log expense').first,
              warnIfMissed: false,
            );
            await tester.pumpAndSettle();
            expect(card(tester)!.step.title, 'Log from here');
            expect(shellOf(tester).hasPages, isFalse);
          }
          if (step.target == SectionTourTargets.moneyPlanning) {
            expect(nav.tab, 'Planning');
          }
          if (step.target == SectionTourTargets.moneyTab('Planning')) {
            // The real tab takes the tap; the tour carries on.
            await tester.tap(
              find.descendant(
                of: key('money-tabs'),
                matching: find.byKey(const ValueKey('Planning')),
              ),
            );
            await tester.pumpAndSettle();
            expect(nav.tab, 'Planning');
            expect(card(tester)!.step.chapter, 'Planning');
            expect(card(tester)!.position, 2);
          }
        },
      );
      expect(tabs, {
        'Accounts',
        'Activity',
        'Cards',
        'Planning',
        'Reports',
        'Import',
        'Files',
      });
      expect(nav.tab, 'Accounts');
      expect(session.show, show);
      expect(session.hideAmounts, hidden);
      expect(session.toursSeen, {'money'});
      expect(tester.takeException(), isNull);
    });

    windowsTest('Debts and the Overview tap through and come back', (
      tester,
    ) async {
      await pumpApp(tester, size: wide, frame: true);
      final nav = shellOf(tester);
      await tourOf(tester, AppDestination.debts);
      final tabs = <String?>[];
      await walkAll(tester, at: (_) async => tabs.add(nav.tab));
      expect(tabs.toSet(), {'Summary', 'Schedule', 'Payments'});
      expect(nav.tab, 'Summary');
      await tourOf(tester, AppDestination.overview);
      var spending = false;
      await walkAll(
        tester,
        at: (step) async {
          if (step.target == SectionTourTargets.overviewCategories) {
            spending = find
                .byKey(const ValueKey('overview-categories'))
                .evaluate()
                .isNotEmpty;
          }
        },
      );
      expect(spending, isTrue);
      // Back on Summary: its tiles show again.
      expect(key('overview-available'), findsOneWidget);
    });

    windowsTest('a tour leaves Back and Forward as they were: the tabs it '
        'opened aren\'t in them', (tester) async {
      await pumpApp(tester, size: wide, frame: true);
      final nav = shellOf(tester);
      List<String> crumbs() => [for (final c in nav.breadcrumb) c.label];
      // The Overview as the app opens: nothing to go back to, before or
      // after its tour.
      expect(nav.canGoBack, isFalse);
      final overview = crumbs();
      await tester.tap(key('tour-button-overview'));
      await tester.pumpAndSettle();
      await next(tester);
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(nav.canGoBack, isFalse);
      expect(crumbs(), overview);
      await nav.select(AppDestination.debts);
      await nav.select(AppDestination.life);
      await nav.select(AppDestination.history);
      await nav.goBack();
      await tester.pumpAndSettle();
      expect(nav.destination, AppDestination.life);
      final first = nav.tab;
      expect(nav.canGoForward, isTrue);
      await tester.tap(key('tour-button-life'));
      await tester.pumpAndSettle();
      // On to the second tab, then out.
      while (nav.tab == first) {
        await next(tester);
      }
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(nav.destination, AppDestination.life);
      expect(nav.tab, first);
      expect(nav.canGoForward, isTrue);
      await nav.goBack();
      expect(nav.destination, AppDestination.debts);
      await tester.pumpAndSettle();
      nav.goForward();
      nav.goForward();
      expect(nav.destination, AppDestination.history);
      await tester.pumpAndSettle();
    });

    androidTest('a tour started on another tab starts from the first and '
        'ends back on mine', (tester) async {
      await pumpApp(tester, size: phone);
      final nav = shellOf(tester);
      await nav.select(AppDestination.money, tab: 'Activity');
      await tester.pumpAndSettle();
      await tester.tap(key('tour-button-money'));
      await tester.pumpAndSettle();
      expect(nav.tab, 'Accounts');
      expect(card(tester)!.step.title, 'Money’s tabs');
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(nav.tab, 'Activity');
    });
  });

  group('the lead', () {
    for (final android in [false, true]) {
      (android ? androidTest : windowsTest)(
        'an empty profile: each tour starts on the section as it is, '
        'uncounted and untagged, and Show me turns the sample on '
        '(${android ? 'a phone' : 'Windows'})',
        (tester) async {
          await pumpApp(
            tester,
            size: android ? phone : wide,
            frame: !android,
            session: PrototypeSession()..select(OverviewScenario.empty),
          );
          final inCard = find.byType(TourCard);
          for (final section in shellOf(tester).shown) {
            await tourOf(tester, section);
            final lead = card(tester)!;
            expect(
              lead.step.target,
              '${SectionTours.of(section)}-lead',
              reason: section.label,
            );
            expect(lead.step.lead, isTrue);
            expect(lead.label, isNull);
            expect(lead.canGoBack, isFalse);
            expect(TourSample.on, isFalse, reason: section.label);
            expect(
              find.descendant(of: inCard, matching: find.text(sampleLabel)),
              findsNothing,
            );
            expect(
              find.descendant(of: inCard, matching: find.textContaining('OF')),
              findsNothing,
            );
            await showMe(tester);
            expect(TourSample.on, isTrue, reason: section.label);
            final first = card(tester)!;
            expect(first.label, sampleLabel);
            expect(first.position, 1, reason: section.label);
            // Past the lead, it can't be gone back to.
            expect(first.canGoBack, isFalse, reason: section.label);
            await tester.tap(find.text('Skip'));
            await tester.pumpAndSettle();
            expect(TourSample.on, isFalse);
          }
          expect(tester.takeException(), isNull);
        },
      );
    }
  });

  group('the plan tour', () {
    for (final android in [false, true]) {
      (android ? androidTest : windowsTest)(
        'a plan\'s compass tours the sample\'s House renovation and its '
        'monthly report, then the profile\'s own plan is open again '
        '(${android ? 'a phone' : 'Windows'})',
        (tester) async {
          final session = await pumpApp(
            tester,
            size: android ? phone : wide,
            frame: !android,
          );
          await openPlans(tester);
          await openRenovation(tester);
          await tester.tap(key('tour-button-plan'));
          await tester.pumpAndSettle();
          expect(TourSample.on, isTrue);
          // It starts inside the sample's plan, with no step back out to
          // the list (22 Dec).
          expect(card(tester)!.step.target, 'plan-progress');
          expect(card(tester)!.canGoBack, isFalse);
          final seen = await walkAll(tester);
          expect(targets(seen), android ? planPhone : planWindows);
          expect(chapters(seen), ['Plans']);
          expectCounted(seen);
          expect(TourSample.on, isFalse);
          // Back where it started (22 Dec): the group's Plans tab, the
          // plan's page open again, the report closed.
          expect(shellOf(tester).destination, AppDestination.shared);
          expect(shellOf(tester).tab, 'Plans');
          expect(key('plan-progress'), findsOneWidget);
          expect(key('plan-report'), findsNothing);
          expect(session.toursSeen, {'plan'});
          expect(tester.takeException(), isNull);
        },
      );
    }

    // 1.0 milestone 5: with Hide amounts on the report drew no step, so the
    // tour waited on "Open the report" and then ended.
    for (final android in [false, true]) {
      (android ? androidTest : windowsTest)(
        'with Hide amounts on, a plan\'s compass and the Plans tab go through '
        'the monthly report too (${android ? 'a phone' : 'Windows'})',
        (tester) async {
          final session = PrototypeSession()
            ..select(OverviewScenario.local)
            ..hideAmounts = true;
          await pumpApp(
            tester,
            size: android ? phone : wide,
            frame: !android,
            session: session,
          );
          final steps = android ? planPhone : planWindows;
          await openPlans(tester);
          AppTourScope.maybeOf(
            tester.element(find.text('House renovation').first),
          )!.startPlan!();
          await tester.pumpAndSettle();
          final tab = await walkAll(
            tester,
            at: (step) async {
              if (step.target != 'group-plan-months') return;
              // A phone's half is too narrow for it: two centred lines.
              final label = tester.widget<Text>(
                find.descendant(
                  of: find.byType(TourCard),
                  matching: find.text('Open House renovation'),
                ),
              );
              expect(label.textAlign, TextAlign.center);
            },
          );
          expect(targets(tab).sublist(5), steps);
          expectCounted(tab);
          await openRenovation(tester);
          await tester.tap(key('tour-button-plan'));
          await tester.pumpAndSettle();
          final plan = await walkAll(tester);
          expect(targets(plan), steps);
          expectCounted(plan);
          expect(session.hideAmounts, isTrue);
          expect(tester.takeException(), isNull);
        },
      );
    }

    androidTest('Back on the first step in a page closes it, back to the step '
        'that opened it; the phone\'s Back does the same', (tester) async {
      await pumpApp(tester, size: phone);
      await openPlans(tester);
      await openRenovation(tester);
      await tester.tap(key('tour-button-plan'));
      await tester.pumpAndSettle();
      while (card(tester)!.step.target != 'report-switcher') {
        await next(tester);
      }
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(card(tester)!.step.target, 'plan-report-open');
      expect(key('report-month'), findsNothing);
      expect(key('plan-progress'), findsOneWidget);
      await next(tester);
      expect(card(tester)!.step.target, 'report-switcher');
      await back(tester);
      expect(card(tester)!.step.target, 'plan-report-open');
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(TourSample.on, isFalse);
      expect(TourGate.running, isFalse);
      expect(key('plan-progress'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    windowsTest('from the Plans tab it\'s the tab\'s own tour, the Groups '
        'tour\'s Plans steps, and it ends there, the group still open', (
      tester,
    ) async {
      final session = PrototypeSession()..select(OverviewScenario.local);
      await pumpApp(tester, size: wide, frame: true, session: session);
      await openPlans(tester);
      final nav = shellOf(tester);
      AppTourScope.maybeOf(tester.element(find.text('House renovation').first))!
          .startPlan!();
      await tester.pumpAndSettle();
      final seen = await walkAll(tester);
      expect(targets(seen), [
        'groups-tab-Plans',
        'group-plan',
        'group-new-plan',
        'group-lists',
        'group-plan-months',
        ...planWindows,
      ]);
      expect(chapters(seen), ['Plans']);
      expectCounted(seen);
      expect(nav.destination, AppDestination.shared);
      expect(nav.tab, 'Plans');
      expect(find.text('House renovation'), findsWidgets);
      expect(key('plan-progress'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('a tab’s own tour', () {
    androidTest('the compass tours all of a section the first time; once '
        'seen, it offers this tab or all of it, and this tab\'s tour stays '
        'on it', (tester) async {
      final session = await pumpApp(tester, size: phone);
      final nav = shellOf(tester);
      await nav.select(AppDestination.money, tab: 'Activity');
      await tester.pumpAndSettle();
      await tester.tap(key('tour-button-money'));
      await tester.pumpAndSettle();
      expect(key('tour-menu-tab'), findsNothing);
      expect(card(tester), isNotNull);
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(session.toursSeen, contains('money'));
      await tester.tap(key('tour-button-money'));
      await tester.pumpAndSettle();
      expect(find.text('Tour this tab: Activity'), findsOneWidget);
      expect(find.text('Tour all of Money'), findsOneWidget);
      await tester.tap(key('tour-menu-tab'));
      await tester.pumpAndSettle();
      expect(TourSample.on, isTrue);
      expect(nav.tab, 'Activity');
      // It starts on the tab, so its first step points rather than opens.
      expect(card(tester)!.step.tapThrough, isFalse);
      final seen = await walkAll(tester);
      expect(chapters(seen), ['Activity']);
      expectCounted(seen);
      expect(nav.tab, 'Activity');
      expect(TourSample.on, isFalse);
      expect(tester.takeException(), isNull);
    });

    windowsTest('Tour all of Money starts on the first tab and ends on mine', (
      tester,
    ) async {
      final session = PrototypeSession()
        ..select(OverviewScenario.local)
        ..toursSeen = {'money'};
      await pumpApp(tester, size: wide, frame: true, session: session);
      final nav = shellOf(tester);
      await nav.select(AppDestination.money, tab: 'Planning');
      await tester.pumpAndSettle();
      await tester.tap(key('tour-button-money'));
      await tester.pumpAndSettle();
      expect(find.text('Tour this tab: Planning'), findsOneWidget);
      await tester.tap(key('tour-menu-all'));
      await tester.pumpAndSettle();
      expect(nav.tab, 'Accounts');
      expect(card(tester)!.step.title, 'Money’s tabs');
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(nav.tab, 'Planning');
      expect(tester.takeException(), isNull);
    });

    windowsTest('a group\'s tab and an Overview tab tour on their own and end '
        'where they started', (tester) async {
      final session = PrototypeSession()
        ..select(OverviewScenario.local)
        ..toursSeen = {'groups', 'overview'};
      await pumpApp(tester, size: wide, frame: true, session: session);
      final nav = shellOf(tester);
      await openPlans(tester);
      await tester.tap(key('tour-button-shared'));
      await tester.pumpAndSettle();
      expect(find.text('Tour this tab: Plans'), findsOneWidget);
      await tester.tap(key('tour-menu-tab'));
      await tester.pumpAndSettle();
      final plans = await walkAll(tester);
      expect(chapters(plans), ['Plans']);
      expectCounted(plans);
      expect(nav.tab, 'Plans');
      expect(find.text('House renovation'), findsWidgets);
      await nav.select(AppDestination.overview);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: key('overview-tabs'),
          matching: find.text('Spending'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(key('tour-button-overview'));
      await tester.pumpAndSettle();
      expect(find.text('Tour this tab: Spending'), findsOneWidget);
      expect(find.text('Tour all of the Overview'), findsOneWidget);
      await tester.tap(key('tour-menu-tab'));
      await tester.pumpAndSettle();
      final spending = await walkAll(tester);
      expect(chapters(spending), ['Spending']);
      expectCounted(spending);
      expect(
        tester.widget<AppTabs<OverviewTab>>(key('overview-tabs')).selected,
        OverviewTab.spending,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('the tour button', () {
    windowsTest('every section\'s button starts its own tour on the sample', (
      tester,
    ) async {
      await pumpApp(tester, size: wide, frame: true);
      for (final section in shellOf(tester).shown) {
        await tourOf(tester, section);
        expect(
          card(tester)!.step.title,
          isNot('Your sections'),
          reason: section.label,
        );
        expect(TourSample.on, isTrue, reason: section.label);
        await tester.tap(find.text('Skip'));
        await tester.pumpAndSettle();
        expect(TourSample.on, isFalse, reason: section.label);
      }
    });
  });

  group('offered the first time', () {
    PrototypeSession made() => PrototypeSession()
      ..select(OverviewScenario.local)
      // Made on 1.0: the first-run question was answered.
      ..toursSeen = {tourAskedMark};

    windowsTest('once per section, saved as it shows, gone on the next visit', (
      tester,
    ) async {
      final session = await pumpApp(
        tester,
        size: wide,
        frame: true,
        session: made(),
      );
      final nav = shellOf(tester);
      expect(offerOf(AppDestination.overview), findsOneWidget);
      expect(find.text('New to the Overview?'), findsOneWidget);
      expect(
        find.text(
          'A tour with sample records shows what each tab and card is for.',
        ),
        findsOneWidget,
      );
      expect(session.toursSeen, {tourAskedMark, 'overview'});
      await nav.select(AppDestination.money);
      await tester.pumpAndSettle();
      expect(offerOf(AppDestination.money), findsOneWidget);
      expect(session.toursSeen, {tourAskedMark, 'overview', 'money'});
      await nav.select(AppDestination.overview);
      await tester.pumpAndSettle();
      expect(offerOf(AppDestination.overview), findsNothing);
      await nav.select(AppDestination.history);
      await tester.pumpAndSettle();
      expect(
        find.text('A tour with sample records shows how to find what you did.'),
        findsOneWidget,
      );
      // Groups and Life have their own since milestone 4.
      await nav.select(AppDestination.life);
      await tester.pumpAndSettle();
      expect(offerOf(AppDestination.life), findsOneWidget);
      expect(find.text('New to Life?'), findsOneWidget);
      await nav.select(AppDestination.shared);
      await tester.pumpAndSettle();
      expect(offerOf(AppDestination.shared), findsOneWidget);
      expect(find.text('New to Groups?'), findsOneWidget);
      expect(
        find.text(
          'A tour with sample records shows what each tab and card is for.',
        ),
        findsOneWidget,
      );
      expect(session.toursSeen, {
        tourAskedMark,
        'overview',
        'money',
        'history',
        'life',
        'groups',
      });
    });

    windowsTest('the Plan tour is offered the first time Plans opens, saved as '
        'it shows, and stays on a plan\'s page until it\'s answered', (
      tester,
    ) async {
      final session = await pumpApp(
        tester,
        size: wide,
        frame: true,
        session: made(),
      );
      await openPlans(tester);
      expect(key('tour-offer-plan'), findsOneWidget);
      expect(find.text(PlanTourOffer.title), findsOneWidget);
      expect(find.text(PlanTourOffer.body), findsOneWidget);
      expect(session.toursSeen, contains('plan'));
      await openRenovation(tester);
      expect(key('tour-offer-plan'), findsWidgets);
      await tester.tap(key('tour-offer-show-plan').last);
      await tester.pumpAndSettle();
      expect(TourSample.on, isTrue);
      // On a plan's page it starts inside the plan.
      expect(card(tester)!.step.target, 'plan-progress');
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(key('plan-progress'), findsOneWidget);
      expect(key('tour-offer-plan'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    androidTest('Show me starts the section\'s tour; Not now just hides it', (
      tester,
    ) async {
      final session = await pumpApp(tester, size: phone, session: made());
      expect(offerOf(AppDestination.money), findsOneWidget);
      await tester.tap(key('tour-offer-show-money'));
      await tester.pumpAndSettle();
      expect(offerOf(AppDestination.money), findsNothing);
      expect(card(tester)!.step.title, 'Money’s tabs');
      expect(targets(await walkAll(tester)), moneyPhone);
      // No offer comes back while the sample goes away.
      expect(offerOf(AppDestination.money), findsNothing);
      await shellOf(tester).select(AppDestination.debts);
      await tester.pumpAndSettle();
      await tester.tap(key('tour-offer-not-now-debts'));
      await tester.pumpAndSettle();
      expect(offerOf(AppDestination.debts), findsNothing);
      expect(card(tester), isNull);
      expect(session.toursSeen, {tourAskedMark, 'money', 'debts'});
    });

    androidTest('a new profile: never over the first-run question or the app '
        'tour, then right after it', (tester) async {
      final session = await pumpApp(
        tester,
        size: phone,
        session: PrototypeSession()..select(OverviewScenario.empty),
      );
      // Not made on 1.0 yet, so nothing is offered.
      expect(offerOf(AppDestination.money), findsNothing);
      session.askAboutTour();
      await tester.pumpAndSettle();
      expect(find.text('Want a quick look around?'), findsOneWidget);
      expect(offerOf(AppDestination.money), findsNothing);
      await tester.tap(find.text('Show me'));
      await tester.pumpAndSettle();
      expect(card(tester)!.step.title, 'Your sections');
      expect(offerOf(AppDestination.money), findsNothing);
      expect(session.tourSeen('money'), isFalse);
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(offerOf(AppDestination.money), findsOneWidget);
      expect(session.toursSeen, {tourAskedMark, appTourId, 'money'});
    });

    windowsTest('never under a page or What\'s new: it waits until it closes', (
      tester,
    ) async {
      final session = PrototypeSession()..select(OverviewScenario.local);
      await pumpApp(tester, size: wide, frame: true, session: session);
      final root = tester.state<NavigatorState>(find.byType(Navigator).first);
      // What's new is a dialog over the shell.
      root.push(
        DialogRoute<void>(
          context: root.context,
          builder: (_) => const Dialog(child: Text('What’s new')),
        ),
      );
      await tester.pumpAndSettle();
      session.markTourSeen(tourAskedMark);
      await tester.pumpAndSettle();
      expect(offerOf(AppDestination.overview), findsNothing);
      expect(session.tourSeen('overview'), isFalse);
      root.pop();
      await tester.pumpAndSettle();
      expect(offerOf(AppDestination.overview), findsOneWidget);
      // A page in the content area: a section opened under it waits too.
      await tester.tap(find.text('Help').last);
      await tester.pumpAndSettle();
      expect(shellOf(tester).hasPages, isTrue);
      expect(session.tourSeen('money'), isFalse);
    });

    androidTest('a restored, downloaded or updated profile isn\'t offered, but '
        'its buttons work', (tester) async {
      // No `ask` in its marks: it wasn't made on 1.0 on this device.
      final session = await pumpApp(tester, size: phone);
      final nav = shellOf(tester);
      for (final section in nav.shown) {
        await nav.select(section);
        await tester.pumpAndSettle();
        expect(find.textContaining('New to'), findsNothing);
      }
      expect(session.toursSeen, isEmpty);
      await tourOf(tester, AppDestination.history);
      expect(card(tester)!.step.title, 'Search');
      await next(tester);
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(session.toursSeen, {'history'});
    });
  });
}
