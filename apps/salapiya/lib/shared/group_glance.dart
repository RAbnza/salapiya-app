import '../life/groceries_data.dart' show GroceryList;
import 'group_plan_data.dart';
import 'group_tools.dart';
import 'shared_data.dart';
import 'shared_domain.dart';

/// One of my current groups as the Windows Overview shows it (milestone 13).
/// Display only: it reads what the group's own pages read, through the
/// hub that already holds them, and never writes.
class GroupGlance {
  const GroupGlance(this.row, this.tools);
  final SharedGroupRow row;

  /// The group's lists, tasks and plans; null when it has no tools.
  final GroupToolsSource? tools;

  SharedGroup get group => row.group;
  String? get me => row.me;
  bool has(GroupTool tool) => tools != null && groupHas(group, tool);

  /// Open plans, as Plans lists them.
  List<GroupPlan> get plans {
    final t = tools;
    if (t == null || !has(GroupTool.plan)) return const [];
    return [for (final d in t.docs('groupPlan')) GroupPlan(d, t.items(d.id))];
  }

  /// A plan's figures, as its card on Plans works them out.
  PlanFigures figures(GroupPlan p) => planFigures(
    group,
    p,
    tools!.things,
    own: ownContributions(group, p, tools!.docs('groupPlanOwn'), tools!.items),
  );

  /// My open tasks: late first, then by date, undated last.
  List<GroupTask> get myTasks {
    final t = tools;
    if (t == null || !has(GroupTool.tasks) || me == null) return const [];
    return taskGroups(t.tasks, me).mine;
  }

  /// "Things to get" lists still open, and shopping lists not done yet.
  List<ThingsList> get things => [
    if (has(GroupTool.lists))
      for (final l in tools!.things)
        if (!l.archived) l,
  ];
  List<GroceryList> get shopping => [
    if (has(GroupTool.lists))
      for (final l in tools!.shopping)
        if (!l.done && !l.archived) l,
  ];
}

/// Every current group, in the order Groups lists them. Each group's money
/// stays its own: nothing here adds one group's figures to another's or to
/// personal money (PRODUCT §13).
class GroupsGlance {
  const GroupsGlance(this.source, this.groups);
  final SharedSource source;
  final List<GroupGlance> groups;

  bool get complete => source.complete;

  /// Payments waiting for me to confirm, across groups: a count.
  int get toConfirm => groups.fold(0, (n, g) => n + g.row.toConfirm);

  /// What I have to look at, across groups: changes the group refused or
  /// restored, and linked records of mine that changed. A count. Work still
  /// waiting for others isn't counted: there's nothing for me to do.
  int get toCheck => groups.fold(
    0,
    (n, g) =>
        n +
        [
          for (final scope in SharedTaskScope.values)
            for (final t in sharedTasks(source, g.group, scope: scope))
              if (const {
                SharedTaskKind.refused,
                SharedTaskKind.restored,
                SharedTaskKind.changed,
              }.contains(t.kind))
                t,
        ].length,
  );

  /// My open tasks, across groups: a count.
  int get myTasks => groups.fold(0, (n, g) => n + g.myTasks.length);

  /// Every open plan, with its group.
  List<(GroupGlance, GroupPlan)> get plans => [
    for (final g in groups)
      for (final p in g.plans) (g, p),
  ];
}
