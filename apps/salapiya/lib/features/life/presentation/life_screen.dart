import 'package:flutter/material.dart';

import '../../../life/calendar_tab.dart';
import '../../../life/career_pages.dart';
import '../../../life/career_tab.dart';
import '../../../life/groceries_forms.dart' show openAddToGroceries;
import '../../../life/groceries_source.dart' show groceriesOf, groceriesShown;
import '../../../life/groceries_tab.dart';
import '../../../life/meals_forms.dart' show openLogFood;
import '../../../life/meals_source.dart' show mealsOf, mealsShown;
import '../../../life/meals_tab.dart';
import '../../../life/life_data.dart';
import '../../../life/life_domain.dart';
import '../../../life/life_forms.dart';
import '../../../life/life_header.dart';
import '../../../life/life_hub.dart';
import '../../../life/life_pages_detail.dart';
import '../../../life/progress_forms.dart';
import '../../../life/progress_pages.dart';
import '../../../life/progress_tab.dart';
import '../../../life/tasks_tab.dart';
import '../../../local/finance_domain.dart' show civilToday;
import '../../../local/local_runtime.dart';

import '../../../app/app_tour.dart' show SectionTourOffer;
import '../../../app/demo_routes.dart';
import '../../../app/overview_data.dart' show monthStart;
import '../../../app/shell_navigation.dart';
import '../../../app/tour_sample.dart' show TourSample;
import '../../../design_system/kit/kit.dart';
import '../../../design_system/theme.dart';
import '../../../prototype/scenarios.dart';
import '../../finance/presentation/financial_widgets.dart';
import '../application/life_controller.dart';

Future<void> editLifeEntry(
  BuildContext context,
  PrototypeSession s,
  LifeKind kind, {
  LifeEntry? entry,
}) => kind == LifeKind.task
    ? openTaskForm(context, s, id: entry?.id)
    : openEntryForm(
        context,
        s,
        LifeType.values.byName(kind.name),
        id: entry?.id,
      );
Future<void> editPersonalEvent(
  BuildContext context,
  PrototypeSession s, {
  PersonalEvent? event,
}) => openEventForm(context, s, id: event?.id);

/// Life's tabs, in order. Any can be hidden, as long as one stays.
/// Reminders moved to Settings › Notifications.
const lifeTabs = [
  'Calendar',
  'Tasks',
  'Groceries',
  'Meals',
  'Learning',
  'Books',
  'Career',
];

/// The tabs Life shows on this device, in order: the ones turned on in What
/// to show and the ones that hold records. Never empty: one always stays on,
/// and if a saved value hides them all, Calendar shows. Groceries' switch is
/// in `show`, not `life:view` ([groceriesShown]), and it's off on a profile
/// that never chose it.
List<String> lifeShownTabs(LifeHub hub) {
  final inUse = hub.tabsInUse;
  final shown = [
    for (final t in lifeTabs)
      if (t == 'Groceries'
          ? groceriesShown(hub.session)
          : t == 'Meals'
          ? mealsShown(hub.session)
          : hub.tabShown(t) || inUse.contains(t))
        t,
  ];
  return shown.isEmpty ? const ['Calendar'] : shown;
}

class LifeScreen extends StatefulWidget {
  const LifeScreen({
    super.key,
    required this.session,
    this.initial = 'Calendar',
    this.actions = const [],
  });
  final PrototypeSession session;
  final String initial;

  /// Quick actions in the header: the shell's New items.
  final List<QuickAction> actions;
  @override
  State<LifeScreen> createState() => _LifeScreenState();
}

class _LifeScreenState extends State<LifeScreen> {
  late String tab = widget.initial;
  PrototypeSession get s => widget.session;
  LifeHub get hub => lifeHubOf(s);

  final _tabs = GlobalKey();

  void selectTab(String t) {
    ShellNavigation.reportTab(context, t, of: AppDestination.life);
    // A phone's page scrolls under the pinned tabs: the new tab opens at its
    // top, not at the last tab's scroll position (0.9, §7).
    if (t != tab) PinnedTabs.settle(_tabs);
    setState(() => tab = t);
  }

  List<String> get visibleTabs => lifeShownTabs(hub);

  // A section tour's sample (1.0) comes and goes: Groceries' and Meals'
  // sources change with it, so the listenable below is built anew.
  void _sample() => setState(() {});

  @override
  void initState() {
    super.initState();
    TourSample.listenable.addListener(_sample);
  }

  @override
  void dispose() {
    TourSample.listenable.removeListener(_sample);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    // Groceries' lists feed its tab, its caption and the Calendar's rows.
    // Meals' too: its tab, its caption and its Calendar rows.
    listenable: Listenable.merge([s, hub, groceriesOf(s), mealsOf(s)]),
    builder: (context, _) {
      final source = lifeSource(context, s);
      final android = !isDesktop(context);
      // A hidden tab, or one that's gone, falls back to the first one shown.
      final shown = visibleTabs;
      final current = shown.contains(tab) ? tab : shown.first;
      final today = source.today;
      final calendar = LifeCalendar(
        source.rowsThrough(lifeWindowEnd(today, today)),
        today,
        monthStart(today),
        today,
        now: source.now,
      );
      // The header counts what the tab counts, so the two never disagree.
      final tasks = TaskCounts(taskRows(source.records, today));
      final onTasks = current == 'Tasks';
      final entryType = switch (current) {
        'Learning' => LifeType.learning,
        'Books' => LifeType.book,
        _ => null,
      };
      final entries = entryType == null
          ? null
          : ProgressCounts(progressRows(source.records, entryType, today));
      final onCareer = current == 'Career';
      final onGroceries = current == 'Groceries';
      final onMeals = current == 'Meals';
      final career = CareerCounts(
        applicationRows(source.records, today, source.timezone),
        nextSteps(careerRows(source.records, today, source.timezone)),
      );
      final late =
          entries?.overdue ??
          (onTasks
              ? tasks.overdue
              : onCareer
              ? career.overdue.length
              : calendar.late.length);
      final on =
          entries?.dueToday ??
          (onTasks
              ? tasks.dueToday
              : onCareer
              ? career.dueToday
              : calendar.onToday.length);
      final week = calendar.thisWeek.length;
      // The Calendar's counts include money dues, which an unfinished
      // download leaves out, so its tiles read "Not available yet" and the
      // header counts nothing either.
      final unknown =
          !source.complete &&
          !onTasks &&
          entries == null &&
          !onCareer &&
          !onGroceries &&
          !onMeals;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LifeHeader(
            today: today,
            caption: onTasks
                ? '${tasks.toDo} to do'
                : entries != null
                ? entryType == LifeType.book
                      ? '${entries.inProgress.length} reading'
                      : '${entries.inProgress.length} in progress'
                : onCareer
                ? '${career.active.length} active'
                : onGroceries
                ? groceriesCaption(groceriesOf(s))
                : onMeals
                ? mealsCaption(mealsOf(s), civilToday())
                : unknown
                ? null
                : '$week ${week == 1 ? 'thing' : 'things'} this week',
            actions: entryType != null
                ? [
                    (
                      label: ProgressWords.of(entryType).adding,
                      icon: Icons.add,
                      onSelected: () => source.actions.addEntry(entryType),
                    ),
                  ]
                : onCareer
                ? [
                    (
                      label: 'Add an application',
                      icon: Icons.add,
                      onSelected: source.actions.addApplication,
                    ),
                  ]
                : onGroceries
                ? [
                    (
                      label: 'Add to groceries',
                      icon: Icons.add_shopping_cart_outlined,
                      onSelected: () => openAddToGroceries(
                        context,
                        session: s,
                        source: groceriesOf(s),
                        picked: s.groceryNext,
                      ),
                    ),
                  ]
                : onMeals
                ? [
                    (
                      label: 'Log what you ate',
                      icon: Icons.restaurant_outlined,
                      onSelected: () => openLogFood(context, session: s),
                    ),
                  ]
                : widget.actions,
            pill: unknown || onGroceries || onMeals
                ? null
                : late > 0
                ? StatusPill(
                    '$late overdue',
                    icon: Icons.error_outline,
                    tone: PillTone.overdue,
                  )
                : on > 0
                ? StatusPill(
                    '$on today',
                    icon: Icons.today_outlined,
                    tone: PillTone.information,
                  )
                : null,
            onPill:
                onTasks || entries != null || onCareer || onGroceries || onMeals
                ? null
                // Only the Calendar is left here, and it shows today.
                : () => hub.select(today),
          ),
          // Android's header row is already a 48 target; keep the tabs close.
          SizedBox(height: android ? Space.xs : Space.lg),
          // Swiping skips a tab turned off in What to show.
          PinnedTabs(
            key: _tabs,
            tabs: TourTarget(
              id: 'life-tabs',
              child: AppTabs<String>(
                key: const ValueKey('life-tabs'),
                tabs: [for (final t in visibleTabs) (t, t)],
                selected: current,
                onSelected: selectTab,
                tourIds: (t) => 'life-tab-$t',
              ),
            ),
            gap: Space.cardGapOf(context) + Space.xs,
            child: SwipeTabs<String>(
              tabs: shown,
              selected: current,
              onSelected: selectTab,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final n in [
                    // The tour's first-time offer (1.0) heads the notices.
                    ?SectionTourOffer.of(context, AppDestination.life),
                    ...lifeNotices(source),
                  ]) ...[
                    n,
                    SizedBox(height: Space.cardGapOf(context)),
                  ],
                  if (source.reviews.isNotEmpty) ...[
                    InlineNotice(
                      '${source.reviews.length} ${source.reviews.length == 1 ? 'edit' : 'edits'} couldn’t be saved. You choose what happens.',
                      title: 'Changes to check',
                      tone: NoticeTone.warning,
                      action: AppButton.secondary(
                        'Check them',
                        key: const ValueKey('life-open-checks'),
                        onPressed: () => openLifeChecks(context, s),
                      ),
                    ),
                    SizedBox(height: Space.cardGapOf(context)),
                  ],
                  if (source.restoring > 0) ...[
                    InlineNotice(
                      '${source.restoring} ${source.restoring == 1 ? 'edit' : 'edits'} from a backup will be checked once your connection is finished.',
                    ),
                    SizedBox(height: Space.cardGapOf(context)),
                  ],
                  if (hub.problem != null) ...[
                    InlineNotice(hub.problem!, live: true),
                    SizedBox(height: Space.cardGapOf(context)),
                  ],
                  if (current == 'Tasks')
                    LifeTasksTab(
                      source: source,
                      hub: hub,
                      listenable: Listenable.merge([s, hub]),
                      live: (context) => lifeSource(context, s),
                    )
                  else if (entryType != null)
                    LifeProgressTab(
                      type: entryType,
                      source: source,
                      hub: hub,
                      listenable: Listenable.merge([s, hub]),
                      live: (context) => lifeSource(context, s),
                    )
                  else if (onGroceries)
                    LifeGroceriesTab(session: s)
                  else if (onMeals)
                    LifeMealsTab(session: s)
                  else if (onCareer)
                    LifeCareerTab(
                      source: source,
                      hub: hub,
                      listenable: Listenable.merge([s, hub]),
                      live: (context) => lifeSource(context, s),
                    )
                  else
                    LifeCalendarTab(
                      source: source,
                      hub: hub,
                      listenable: Listenable.merge([s, hub]),
                      live: (context) => lifeSource(context, s),
                    ),
                ],
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// An agenda item's own page.
Future<void> openLifeSource(
  BuildContext context,
  PrototypeSession session,
  AgendaItem? item,
) async {
  if (item != null && const ['Learning', 'Books'].contains(item.kind)) {
    openLifeEntry(context, session, item.sourceId);
    return;
  }
  if (item?.kind == 'Meals') {
    await openMealPlan(context, session, item!.sourceId);
    return;
  }
  if (item?.kind == 'Career') {
    openCareerItem(context, session, item!.id, item.sourceId);
    return;
  }
  if (item != null && session is LocalSession) {
    final today = civilToday();
    if (item.kind == 'Personal') {
      openLifeEvent(context, session, item.sourceId);
      return;
    }
    if (item.kind == 'Tasks') {
      openLifeTask(context, session, item.sourceId);
      return;
    }
    if (['Debts', 'Cards', 'Recurring'].contains(item.kind)) {
      openLifeRow(
        context,
        session,
        LifeRow(
          id: item.id,
          sourceId: item.sourceId,
          module: item.kind,
          title: item.title,
          date: item.date,
          time: item.time,
          type: LifeRowType.money,
          today: today,
          item: item,
        ),
      );
      return;
    }
  }
  await openDemoPage<void>(
    context,
    FinancePage(
      title: 'Life',
      child: LifeScreen(
        session: session,
        initial: item?.kind == 'Tasks' ? 'Tasks' : 'Calendar',
      ),
    ),
    'life/source',
  );
}
