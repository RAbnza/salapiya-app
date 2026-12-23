import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../life/groceries_source.dart';
import '../life/life_cards.dart';
import '../life/life_data.dart';
import '../life/life_hub.dart';
import '../life/meals_math.dart' show kcalText, targetWords;
import '../life/meals_source.dart';
import '../life/meals_tab.dart' show mealsCaption, shortDay;
import '../prototype/scenarios.dart';
import '../shared/group_glance.dart';
import '../shared/group_plan_data.dart';
import '../life/groceries_forms.dart' show groceryLinesOf;
import '../life/meals_tab.dart' show dayLinesOf;
import 'overview_formulas.dart';
import 'tour_sample.dart' show TourSample;

/// Summary's fourth row on the Windows Overview (milestone 13): Today,
/// Groups and At home, each only for what I chose in What to show.

/// A Life tab is chosen in What to show or holds records. It's
/// `lifeShownTabs` without its fallback to Calendar, so a profile that
/// tracks only spending gets no Life cards.
bool lifeChosen(PrototypeSession session, String tab) {
  if (tab == 'Groceries') return groceriesShown(session);
  if (tab == 'Meals') return mealsShown(session);
  final hub = lifeHubOf(session);
  return hub.tabShown(tab) || hub.tabsInUse.contains(tab);
}

/// What's on today and what's late in Life: tasks, events, cook days and
/// my group tasks. Money dues are left out, because Due and overdue, the
/// card above, lists them.
List<LifeRow> todayRows(LifeSource s) => [
  for (final r in s.rowsThrough(s.today))
    if (!r.money && (r.date == s.today || r.late)) r,
];

/// Today: what's on today, late things first.
class TodayCard extends StatelessWidget {
  const TodayCard({super.key, required this.source, required this.onCalendar});
  final LifeSource source;

  /// Life › Calendar, on today.
  final VoidCallback onCalendar;

  @override
  Widget build(BuildContext context) {
    final rows = todayRows(source);
    final late = rows.where((r) => r.late).length;
    return LifeRowsCard(
      title: 'Today',
      caption: late == 0
          ? 'Tasks, events and cook days'
          : '${rows.length - late} today · $late late',
      rows: rows,
      amount: source.amount,
      onOpen: source.actions.openRow,
      limit: 4,
      onMore: onCalendar,
      empty: const EmptyState(
        icon: Icons.event_available_outlined,
        title: 'Nothing today',
        message: 'Tasks, events and cook days for today show here.',
      ),
    );
  }
}

/// A plan's bar as its card on Plans draws it: what's planned to spend
/// behind what's spent, against the target.
class PlanBar extends StatelessWidget {
  const PlanBar({super.key, required this.plan, required this.figures});
  final GroupPlan plan;
  final PlanFigures figures;
  @override
  Widget build(BuildContext context) {
    final (spent, committed) = planProgress(plan, figures);
    return ExcludeSemantics(
      child: Stack(
        children: [
          SlimBar(fraction: committed, color: CraftTheme.of(context).selection),
          SlimBar(fraction: spent, track: Colors.transparent),
        ],
      ),
    );
  }
}

/// A plan in a row: its name, its group and how far along it is, with
/// its bar under it. A plan without a target has no bar.
Widget planRow(
  BuildContext context,
  GroupGlance g,
  GroupPlan p, {
  required bool complete,
  required bool hidden,
  required String Function(BigInt) amount,
  required VoidCallback onTap,
  bool recorded = false,
}) {
  final f = complete && g.group.complete ? g.figures(p) : null;
  final t = p.target;
  final line = f == null
      ? 'Not available yet'
      : hidden
      ? 'Amounts hidden'
      : t == null
      ? 'No target yet · ${amount(f.spent)} spent'
      : '${amount(f.spent)} spent of ${amount(t)} · ${planPercent(p, f)}';
  return Column(
    key: ValueKey('overview-plan-${p.id}'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AdaptiveRow(
        leading: Icons.flag_outlined,
        title: p.name,
        subtitle: detailLine([
          g.group.name,
          line,
          if (recorded && f != null && !hidden && f.recordedTotal > BigInt.zero)
            '${amount(f.recordedTotal)} recorded',
        ]),
        onTap: onTap,
      ),
      if (f != null && t != null && !hidden)
        Padding(
          padding: const EdgeInsetsDirectional.only(
            start: Space.xxxl,
            end: Space.md,
            bottom: Space.sm,
          ),
          child: PlanBar(plan: p, figures: f),
        ),
    ],
  );
}

/// How it's worked out for plans in rows (14.5): each plan's spent of its
/// target, from the same figures its row shows.
List<FormulaLine> planGlanceLines(
  List<(GroupGlance, GroupPlan)> plans,
  String Function(BigInt) amount,
) => [
  for (final (g, p) in plans)
    if (g.group.complete)
      planGlanceFormula(
        amount,
        name: p.name,
        spent: g.figures(p).spent,
        target: p.target,
        percent: planPercent(p, g.figures(p)),
      ),
];

/// Groups: payments to confirm, each plan's progress and my open tasks.
/// Counts and each plan's own figures only: one group's money is never
/// added to another's, or to mine.
class GroupsSummaryCard extends StatelessWidget {
  const GroupsSummaryCard({
    super.key,
    required this.glance,
    required this.onConfirm,
    required this.onPlan,
    required this.onAll,
  });
  final GroupsGlance glance;
  final VoidCallback onConfirm;
  final void Function(GroupGlance g, GroupPlan p) onPlan;

  /// The Overview's Groups tab: every group, what needs me, every plan.
  final VoidCallback onAll;

  @override
  Widget build(BuildContext context) {
    final s = glance.source;
    final confirm = glance.toConfirm, tasks = glance.myTasks;
    final check = glance.toCheck;
    final plans = glance.plans;
    final shown = plans.take(2).toList();
    return OverviewCard(
      title: 'Groups',
      caption: glance.groups.length == 1
          ? glance.groups.single.group.name
          : '${glance.groups.length} groups',
      // The rest of the card is counts; the plans are worked out.
      info: shown.isEmpty
          ? null
          : () => showFormulas(
              context,
              title: 'Groups',
              hidden: s.hidden,
              unavailable: !glance.complete,
              seeAll: shown.length == 1
                  ? () => onPlan(shown.single.$1, shown.single.$2)
                  : null,
              lines: planGlanceLines(shown, s.amount),
            ),
      rowsFirst: glance.complete,
      child: !glance.complete
          ? const NotAvailable(
              'Your groups show once your records are complete.',
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListGroup(
                  leading: true,
                  children: [
                    AdaptiveRow(
                      key: const ValueKey('overview-groups-confirm'),
                      leading: Icons.how_to_reg_outlined,
                      title: confirm == 0
                          ? 'Nothing to confirm'
                          : confirm == 1
                          ? '1 payment to confirm'
                          : '$confirm payments to confirm',
                      onTap: confirm == 0 ? null : onConfirm,
                    ),
                    if (check > 0)
                      AdaptiveRow(
                        key: const ValueKey('overview-groups-check'),
                        leading: Icons.fact_check_outlined,
                        title: check == 1
                            ? '1 change to check'
                            : '$check changes to check',
                        subtitle:
                            'Refused or restored, or a linked record changed',
                        onTap: onAll,
                      ),
                    for (final (g, p) in shown)
                      planRow(
                        context,
                        g,
                        p,
                        complete: s.complete,
                        hidden: s.hidden,
                        amount: s.amount,
                        onTap: () => onPlan(g, p),
                      ),
                    AdaptiveRow(
                      key: const ValueKey('overview-groups-tasks'),
                      leading: Icons.task_alt_outlined,
                      title: tasks == 0
                          ? 'No group tasks are yours'
                          : tasks == 1
                          ? '1 task is yours'
                          : '$tasks tasks are yours',
                      onTap: onAll,
                    ),
                  ],
                ),
                ListEnd(
                  label: plans.length > shown.length
                      ? '${plans.length - shown.length} more ${plans.length - shown.length == 1 ? 'plan' : 'plans'} · See your groups'
                      : 'See your groups',
                  onPressed: onAll,
                ),
              ],
            ),
    );
  }
}

/// At home: the next grocery trip, and today's food against my target.
/// Each line only for its own tab (What to show).
class AtHomeCard extends StatelessWidget {
  const AtHomeCard({
    super.key,
    required this.session,
    required this.today,
    required this.groceries,
    required this.meals,
    required this.onGroceries,
    required this.onMeals,
  });
  final PrototypeSession session;
  final String today;
  final bool groceries, meals;
  final VoidCallback onGroceries, onMeals;

  /// Today's food against my daily target, with a bar when there's one.
  static Widget foodRow(
    BuildContext context,
    PrototypeSession session,
    String today,
    VoidCallback onTap,
  ) {
    final m = mealsOf(session);
    final total = m.dayTotal(today);
    final used = total?['calories'].value;
    final target = m.targetOn(today)['calories'];
    final words = used != null && target != null
        ? targetWords(used, target)
        : null;
    return Column(
      key: const ValueKey('overview-home-food'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdaptiveRow(
          leading: Icons.restaurant_outlined,
          title: 'Food today',
          subtitle: words != null
              ? '${words.used} · ${words.left}'
              : total == null && target != null
              ? 'Nothing logged yet · target ${kcalText(target)} kcal'
              : mealsCaption(m, today),
          onTap: onTap,
        ),
        if (used != null && target != null && !target.isZero)
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: Space.xxxl,
              end: Space.md,
              bottom: Space.sm,
            ),
            child: SlimBar(
              fraction: used.scaled(1).toDouble() / target.scaled(1).toDouble(),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    if (groceries) {
      final g = groceriesOf(session);
      final next = g.shownFor(session.groceryNext);
      final estimate = next?.estimate;
      rows.add(
        AdaptiveRow(
          key: const ValueKey('overview-home-trip'),
          leading: Icons.shopping_cart_outlined,
          title: next == null
              ? 'No trip planned'
              : next.date.isEmpty
              ? next.name
              : '${next.name} · ${shortDay(next.date)}',
          subtitle: next == null
              ? 'Start a list in Groceries'
              : detailLine([
                  '${next.count} in the cart',
                  if (estimate != null && estimate.any)
                    'about ${TourSample.amount(session, estimate.centavos)}',
                ]),
          onTap: onGroceries,
        ),
      );
    }
    if (meals) rows.add(foodRow(context, session, today, onMeals));
    final trip = groceries
        ? groceriesOf(session).shownFor(session.groceryNext)
        : null;
    final food = meals ? dayLinesOf(mealsOf(session), today) : null;
    final lines = [
      if (trip != null && trip.items.isNotEmpty)
        ...groceryLinesOf(session, trip),
      ...?food,
    ];
    return OverviewCard(
      title: 'At home',
      info: lines.isEmpty
          ? null
          : () => showFormulas(
              context,
              title: 'At home',
              // Calories aren't amounts: only the trip's lines are hidden.
              hidden: TourSample.hides(session) && food == null,
              lines: TourSample.hides(session) && food != null ? food : lines,
            ),
      caption: groceries && meals
          ? 'Groceries and food'
          : groceries
          ? 'Groceries'
          : 'Food',
      rowsFirst: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListGroup(leading: true, children: rows),
          const ListEnd(),
        ],
      ),
    );
  }
}
