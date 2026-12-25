import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../finance/debt_cards.dart' show civilDay;
import '../life/groceries_tab.dart' show openGroceryList;
import '../shared/group_glance.dart';
import '../shared/group_home_tab.dart' show HomeNeed, groupNeeds;
import '../shared/group_lists_tab.dart' show openPlanPage, openThingsList;
import '../shared/group_plan_data.dart';
import '../shared/group_tool_forms.dart' show GroupToolFlows;
import '../shared/group_tools.dart';
import '../shared/shared_header.dart' show standingLine;
import '../shared/shared_hub.dart';
import 'overview_formulas.dart';
import 'overview_home.dart';

/// The Overview's Groups tab on Windows (milestone 13, the audit's layout):
/// Your groups (7) beside Needs you (5); Plan progress (6) beside Group tasks
/// and lists (6). Each group's standing is its own: nothing here adds one
/// group's money to another's or to personal money (PRODUCT §13). It reads
/// the hub the shell already holds, through `SharedHub.overview()`.
class OverviewGroups {
  OverviewGroups(
    this.context,
    this.hub,
    this.glance, {
    required this.onGroup,
    this.onCreate,
    this.onJoin,
  });
  final BuildContext context;
  final SharedHub hub;
  final GroupsGlance glance;

  /// Opens a group's own Home.
  final ValueChanged<String> onGroup;

  /// A groups-only setup's way in with no group yet (16.6).
  final VoidCallback? onCreate, onJoin;

  bool get complete => glance.complete;
  String Function(BigInt) get amount => glance.source.amount;
  bool get hidden => glance.source.hidden;

  (List<GridCard>, List<Widget>) cards() {
    if (glance.groups.isEmpty) {
      final none = OverviewCard(
        key: const ValueKey('overview-groups-none'),
        title: 'Your groups',
        child: EmptyState(
          icon: Icons.groups_outlined,
          title: 'No groups yet',
          message: 'Groups you start or join show here, each on its own.',
          action: onCreate == null && onJoin == null
              ? null
              : Wrap(
                  alignment: WrapAlignment.center,
                  spacing: Space.sm,
                  runSpacing: Space.sm,
                  children: [
                    if (onCreate != null)
                      AppButton(
                        'Create a group',
                        key: const ValueKey('overview-groups-create'),
                        icon: Icons.group_add_outlined,
                        onPressed: onCreate,
                      ),
                    if (onJoin != null)
                      AppButton.secondary(
                        'Join with a code',
                        key: const ValueKey('overview-groups-join'),
                        icon: Icons.link,
                        onPressed: onJoin,
                      ),
                  ],
                ),
        ),
      );
      return ([(none, 12, 12)], [none]);
    }
    // The Overview tour's steps (1.0), named as the cards' keys are.
    Widget target(String id, Widget card) => TourTarget(id: id, child: card);
    final groups = target('overview-groups-list', groupsCard());
    final needs = target('overview-groups-needs', needsCard());
    final plans = glance.plans.isEmpty
        ? null
        : target('overview-groups-plans', plansCard());
    final list = thingsCard();
    final things = list == null ? null : target('overview-groups-things', list);
    final last = [?plans, ?things];
    return (
      [
        (groups, 7, 12),
        (needs, 5, 12),
        for (final c in last) (c, last.length == 1 ? 12 : 6, 12),
      ],
      [groups, needs, ...last],
    );
  }

  Widget groupsCard() => OverviewCard(
    key: const ValueKey('overview-groups-list'),
    title: 'Your groups',
    caption: 'Where you stand in each, on its own',
    info: () => showFormulas(
      context,
      title: 'Your groups',
      hidden: hidden,
      unavailable: !complete,
      seeAll: glance.groups.length == 1
          ? () => onGroup(glance.groups.single.group.id)
          : null,
      lines: [
        for (final g in glance.groups)
          standingGlanceFormula(
            g.group.name,
            standingLine(g.row.standing, amount),
          ),
        ...planGlanceLines([
          for (final g in glance.groups)
            if (g.plans.firstOrNull case final p?) (g, p),
        ], amount),
      ],
    ),
    rowsFirst: complete,
    child: !complete
        ? const NotAvailable('Your groups show once your records are complete.')
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ListGroup(
                leading: true,
                children: [for (final g in glance.groups) _group(g)],
              ),
              const ListEnd(),
            ],
          ),
  );

  Widget _group(GroupGlance g) {
    final plan = g.plans.firstOrNull;
    final f = plan == null || !g.group.complete ? null : g.figures(plan);
    final confirm = g.row.toConfirm;
    return Column(
      key: ValueKey('overview-group-${g.group.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdaptiveRow(
          leading: Icons.groups_outlined,
          title: g.group.name,
          subtitle: detailLine([
            standingLine(g.row.standing, amount),
            confirm == 0
                ? 'Nothing to confirm'
                : confirm == 1
                ? '1 payment to confirm'
                : '$confirm payments to confirm',
            if (plan != null)
              f == null || hidden || plan.target == null
                  ? plan.name
                  : '${plan.name} ${planPercent(plan, f)}',
          ]),
          onTap: () => onGroup(g.group.id),
        ),
        if (plan != null && f != null && plan.target != null && !hidden)
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: Space.xxxl,
              end: Space.md,
              bottom: Space.sm,
            ),
            child: PlanBar(plan: plan, figures: f),
          ),
      ],
    );
  }

  Widget needsCard() {
    final rows = !complete
        ? const <(GroupGlance, HomeNeed)>[]
        : [
            for (final g in glance.groups)
              for (final n in groupNeeds(context, hub, g.group)) (g, n),
          ];
    const limit = 6;
    final shown = rows.take(limit).toList();
    return OverviewCard(
      key: const ValueKey('overview-groups-needs'),
      title: 'Needs you',
      caption: rows.isEmpty ? null : 'In every group, most pressing first',
      rowsFirst: rows.isNotEmpty,
      child: !complete
          ? const NotAvailable(
              'What needs you shows once your records are complete.',
            )
          : rows.isEmpty
          ? const EmptyState(
              icon: Icons.check_circle_outline,
              title: 'Nothing needs you',
              message: 'Payments to confirm, your tasks and polls show here.',
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListGroup(
                  leading: true,
                  children: [
                    for (final (g, n) in shown)
                      AdaptiveRow(
                        key: n.key,
                        leading: n.icon,
                        title: n.title,
                        subtitle: detailLine([g.group.name, ?n.subtitle]),
                        pill: n.pill,
                        onTap: n.onTap,
                      ),
                  ],
                ),
                rows.length > shown.length
                    ? ListEnd(
                        label:
                            '${rows.length - shown.length} more in your groups',
                        onPressed: () => onGroup(rows[limit].$1.group.id),
                      )
                    : const ListEnd(),
              ],
            ),
    );
  }

  Widget plansCard() {
    final plans = glance.plans;
    return OverviewCard(
      key: const ValueKey('overview-groups-plans'),
      title: 'Plan progress',
      caption: 'Target, spent and recorded, plan by plan',
      info: () => showFormulas(
        context,
        title: 'Plan progress',
        hidden: hidden,
        unavailable: !complete,
        seeAll: plans.length == 1
            ? () => openPlanPage(
                context,
                hub,
                plans.single.$1.group,
                plans.single.$2,
              )
            : null,
        lines: planGlanceLines(plans, amount),
      ),
      rowsFirst: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListGroup(
            leading: true,
            children: [
              for (final (g, p) in plans)
                planRow(
                  context,
                  g,
                  p,
                  complete: complete,
                  hidden: hidden,
                  amount: amount,
                  recorded: true,
                  onTap: () => openPlanPage(context, hub, g.group, p),
                ),
            ],
          ),
          const ListEnd(),
        ],
      ),
    );
  }

  Widget? thingsCard() {
    final today = glance.source.today;
    final tasks = [
      for (final g in glance.groups)
        for (final t in g.myTasks) (g, t),
    ];
    final lists = [
      for (final g in glance.groups)
        for (final l in g.things) (g, l),
    ];
    final shops = [
      for (final g in glance.groups)
        for (final l in g.shopping) (g, l),
    ];
    final anyTools = glance.groups.any(
      (g) => g.has(GroupTool.tasks) || g.has(GroupTool.lists),
    );
    if (!anyTools) return null;
    final empty = tasks.isEmpty && lists.isEmpty && shops.isEmpty;
    return OverviewCard(
      key: const ValueKey('overview-groups-things'),
      title: 'Group tasks and lists',
      caption: tasks.isEmpty
          ? 'Lists still open'
          : '${tasks.length} ${tasks.length == 1 ? 'task is' : 'tasks are'} yours',
      rowsFirst: !empty,
      child: empty
          ? const EmptyState(
              icon: Icons.task_alt_outlined,
              title: 'Nothing open',
              message: 'Tasks given to you and open lists show here.',
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListGroup(
                  leading: true,
                  children: [
                    for (final (g, t) in tasks.take(4))
                      AdaptiveRow(
                        key: ValueKey('overview-group-task-${t.id}'),
                        leading: Icons.task_alt_outlined,
                        title: t.title,
                        subtitle: detailLine([
                          g.group.name,
                          if (t.due.isNotEmpty) civilDay(t.due),
                        ]),
                        pill: t.due.isNotEmpty && t.due.compareTo(today) < 0
                            ? StatusPill(
                                taskStatus(t, today),
                                icon: Icons.error_outline,
                                tone: PillTone.error,
                              )
                            : null,
                        onTap: () =>
                            GroupToolFlows(hub, g.group).task(context, t: t),
                      ),
                    for (final (g, l) in lists.take(3))
                      AdaptiveRow(
                        key: ValueKey('overview-group-list-${l.doc.id}'),
                        leading: Icons.checklist_outlined,
                        title: l.name,
                        subtitle: detailLine([
                          g.group.name,
                          l.toBuy.isEmpty
                              ? 'Nothing left to buy'
                              : '${l.toBuy.length} to buy',
                        ]),
                        onTap: () => openThingsList(context, hub, g.group, l),
                      ),
                    for (final (g, l) in shops.take(2))
                      AdaptiveRow(
                        key: ValueKey('overview-group-shop-${l.id}'),
                        leading: Icons.shopping_basket_outlined,
                        title: l.name,
                        subtitle: detailLine([
                          g.group.name,
                          '${l.count} in the cart',
                        ]),
                        onTap: () => openGroceryList(
                          context,
                          hub.session,
                          l.id,
                          source: hub.groceriesFor(g.group),
                        ),
                      ),
                  ],
                ),
                tasks.length > 4 || lists.length > 3 || shops.length > 2
                    ? ListEnd(
                        label: 'More in your groups',
                        onPressed: () => onGroup(
                          (tasks.firstOrNull?.$1 ?? lists.first.$1).group.id,
                        ),
                      )
                    : const ListEnd(),
              ],
            ),
    );
  }
}
