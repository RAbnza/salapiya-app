import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../finance/debt_cards.dart' show civilDay;
import '../life/groceries_data.dart' show priceCentavos;
import 'group_home_tab.dart' show PlanProgressCard;
import 'group_plan_data.dart';
import 'group_tool_forms.dart';
import 'shared_data.dart';
import 'shared_domain.dart';

/// Groups › Plan (0.8): "How far along is the plan, and has everyone put in
/// their share?" A plan is planned shares and the group's own tagged
/// records; it never holds money. Admins add and change it; everyone reads.
class GroupPlanTab extends StatefulWidget {
  const GroupPlanTab({
    super.key,
    required this.source,
    required this.group,
    required this.flows,
    required this.onBill,
  });
  final SharedSource source;
  final SharedGroup group;
  final GroupToolFlows flows;

  /// A bill tagged to the plan.
  final ValueChanged<String> onBill;
  @override
  State<GroupPlanTab> createState() => _GroupPlanTabState();
}

class _GroupPlanTabState extends State<GroupPlanTab> {
  /// The plan on show; the first open one until another is picked.
  String? shown;

  @override
  Widget build(BuildContext context) {
    final s = widget.source, g = widget.group, flows = widget.flows;
    final tools = flows.tools, rights = flows.rights;
    final me = g.participant(s.actor ?? '');
    final amount = s.amount;
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final all = [
      for (final d in tools.docs('groupPlan', archived: true))
        GroupPlan(d, tools.items(d.id)),
    ];
    final open = [
      for (final p in all)
        if (!p.archived) p,
    ];
    final plan =
        all.where((p) => p.id == shown).firstOrNull ??
        open.firstOrNull ??
        all.firstOrNull;
    if (plan == null) {
      return SurfaceCard(
        key: const ValueKey('plan-empty'),
        child: EmptyState(
          icon: Icons.flag_outlined,
          title: 'No plan yet',
          message: rights.admin
              ? 'A target and each person’s planned share. Bills and payments tagged to it show how far along it is.'
              : 'An admin can start one. It shows here once there is.',
          action: rights.admin
              ? AppButton(
                  'New plan',
                  key: const ValueKey('plan-new'),
                  icon: Icons.add,
                  onPressed: () => flows.plan(context),
                )
              : null,
        ),
      );
    }
    final whole = s.complete && g.complete;
    final f = whole ? planFigures(g, plan, tools.things) : null;
    final shares = plan.shares;

    // The plan's name, with a ⌄ to switch when there's more than one, and
    // its menu for admins.
    final header = Row(
      children: [
        Expanded(
          child: all.length < 2
              ? Text(plan.name, style: text.titleMedium)
              : MenuAnchor(
                  useRootOverlay: true,
                  menuChildren: [
                    for (final p in all)
                      MenuItemButton(
                        key: ValueKey('plan-pick-${p.id}'),
                        trailingIcon: p.id == plan.id
                            ? const Icon(Icons.check)
                            : null,
                        onPressed: () => setState(() => shown = p.id),
                        child: Text(
                          p.archived ? '${p.name} · finished' : p.name,
                        ),
                      ),
                    if (rights.admin)
                      MenuItemButton(
                        key: const ValueKey('plan-new-menu'),
                        leadingIcon: const Icon(Icons.add),
                        onPressed: () => flows.plan(context),
                        child: const Text('New plan'),
                      ),
                  ],
                  builder: (context, controller, _) => Pressable(
                    key: const ValueKey('plan-switch'),
                    onTap: () => controller.isOpen
                        ? controller.close()
                        : controller.open(),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(plan.name, style: text.titleMedium),
                        ),
                        const SizedBox(width: Space.xs),
                        Icon(Icons.expand_more, color: c.primary),
                      ],
                    ),
                  ),
                ),
        ),
        if (rights.admin)
          CardMenu(
            key: const ValueKey('plan-menu'),
            tooltip: 'More for ${plan.name}',
            items: [
              MenuItemButton(
                key: const ValueKey('plan-edit'),
                onPressed: () => flows.plan(context, p: plan),
                child: const Text('Edit plan'),
              ),
              MenuItemButton(
                key: const ValueKey('plan-add-line'),
                onPressed: () => flows.line(context, plan),
                child: const Text('Add a line'),
              ),
              if (all.length < 2)
                MenuItemButton(
                  key: const ValueKey('plan-new-2'),
                  onPressed: () => flows.plan(context),
                  child: const Text('New plan'),
                ),
            ],
          ),
      ],
    );

    final progress = PlanProgressCard(
      key: const ValueKey('plan-progress'),
      plan: plan,
      figures: f,
      amount: amount,
      hidden: s.hidden,
      accent: true,
    );

    // Each person's planned share against what's recorded.
    final people = OverviewCard(
      key: const ValueKey('plan-shares'),
      title: 'Planned shares',
      caption: plan.mode.label,
      child: shares == null
          ? Text(
              plan.mode == ShareMode.percent
                  ? 'The percentages don’t add up to 100. An admin can fix them in Edit plan.'
                  : 'The shares don’t add up to the target. An admin can fix them in Edit plan.',
              style: text.bodyMedium?.copyWith(color: c.secondary),
            )
          : shares.isEmpty
          ? Text(
              'Nobody has a planned share yet.',
              style: text.bodyMedium?.copyWith(color: c.secondary),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final e in shares.entries) ...[
                  _ShareRow(
                    key: ValueKey('plan-share-${e.key}'),
                    name: personLabel(g, e.key, me),
                    planned: e.value,
                    recorded: f?.recorded[e.key],
                    waiting: f?.waiting[e.key],
                    amount: amount,
                    hidden: s.hidden,
                  ),
                  const SizedBox(height: Space.sm),
                ],
                if (plan.extra.isNotEmpty)
                  Text(
                    'The extra ${plan.extra.length == 1 ? 'centavo goes' : 'centavos go'} to ${plan.extra.map((p) => personLabel(g, p, me)).join(' and ')}.',
                    style: text.bodySmall?.copyWith(color: c.secondary),
                  ),
                if (rights.add && !plan.archived && s.connected) ...[
                  const SizedBox(height: Space.sm),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: AppButton(
                      'Log a contribution',
                      key: const ValueKey('plan-contribution'),
                      variant: AppButtonVariant.secondary,
                      expand: !isDesktop(context),
                      onPressed: () => flows.contribution(context, plan),
                    ),
                  ),
                ],
              ],
            ),
    );

    final lines = OverviewCard(
      key: const ValueKey('plan-lines'),
      title: 'Lines',
      caption: plan.lines.isEmpty || s.hidden
          ? null
          : '${amount(plan.linesTotal)} of ${plan.target == null ? 'the target' : amount(plan.target!)}',
      trailing: rights.admin && !plan.archived
          ? CardLink(
              'Add a line',
              key: const ValueKey('plan-line-add'),
              onPressed: () => flows.line(context, plan),
            )
          : null,
      child: plan.lines.isEmpty
          ? Text(
              'No lines. A plan can be split into lines like materials and labor.',
              style: text.bodyMedium?.copyWith(color: c.secondary),
            )
          : ListGroup(
              children: [
                for (final l in plan.lines)
                  AdaptiveRow(
                    key: ValueKey('plan-line-${l.id}'),
                    title: l.title,
                    trailing: MoneyAmount(
                      s.hidden
                          ? null
                          : amount(
                              priceCentavos(l.fields['amount'] ?? '') ??
                                  BigInt.zero,
                            ),
                    ),
                    onTap: rights.admin
                        ? () => flows.line(context, plan, line: l)
                        : null,
                  ),
              ],
            ),
    );

    final spentBills = f?.spentBills ?? const <String>[];
    final spent = FoldCard(
      key: const ValueKey('plan-spent-fold'),
      icon: Icons.receipt_long_outlined,
      title: 'Spent on the plan',
      summary: f == null
          ? 'Not available yet'
          : '${spentBills.length} ${spentBills.length == 1 ? 'bill' : 'bills'}',
      children: [
        OverviewCard(
          key: const ValueKey('plan-spent-bills'),
          title: 'Bills tagged to ${plan.name}',
          child: spentBills.isEmpty
              ? Text(
                  'No bills yet. Choose this plan under More details on Add shared expense.',
                  style: text.bodyMedium?.copyWith(color: c.secondary),
                )
              : ListGroup(
                  children: [
                    for (final id in spentBills)
                      AdaptiveRow(
                        key: ValueKey('plan-bill-$id'),
                        title: g.revision(id)['name'] as String,
                        subtitle: civilDay(g.revision(id)['date'] as String),
                        trailing: MoneyAmount(
                          s.hidden
                              ? null
                              : amount(sharedMinor(g.revision(id)['total'])),
                        ),
                        onTap: () => widget.onBill(id),
                      ),
                  ],
                ),
        ),
      ],
    );

    final gap = SizedBox(height: Space.cardGapOf(context));
    final notice = plan.archived
        ? const InlineNotice(
            'This plan is finished. Its figures stay; nothing new can be tagged to it.',
          )
        : null;
    if (!isDesktop(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          gap,
          if (notice != null) ...[notice, gap],
          progress,
          gap,
          people,
          gap,
          lines,
          gap,
          spent,
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        gap,
        if (notice != null) ...[notice, gap],
        DashboardGrid(
          key: const ValueKey('group-plan-grid'),
          cards: [
            (progress, 8, 12),
            (people, 4, 12),
            (lines, 6, 12),
            (spent, 6, 12),
          ],
          stacked: [progress, people, lines, spent],
        ),
      ],
    );
  }
}

/// One person: what's recorded of their planned share, with a bar.
class _ShareRow extends StatelessWidget {
  const _ShareRow({
    super.key,
    required this.name,
    required this.planned,
    required this.recorded,
    required this.waiting,
    required this.amount,
    required this.hidden,
  });
  final String name;
  final BigInt planned;
  final BigInt? recorded, waiting;
  final String Function(BigInt) amount;
  final bool hidden;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final got = recorded ?? BigInt.zero;
    final words = hidden
        ? 'Amounts hidden'
        : '${amount(got)} recorded of ${amount(planned)}';
    return Semantics(
      label:
          '$name, $words${waiting == null || hidden ? '' : ', ${amount(waiting!)} waiting'}',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(name, style: text.titleSmall)),
              Text(words, style: text.bodySmall),
            ],
          ),
          const SizedBox(height: Space.xxs),
          SlimBar(
            fraction: planned == BigInt.zero || hidden
                ? 0
                : (got * BigInt.from(1000) ~/ planned).toInt() / 1000,
          ),
          if (waiting != null && !hidden)
            Text(
              '${amount(waiting!)} waiting to be confirmed',
              style: text.bodySmall?.copyWith(color: c.secondary),
            ),
        ],
      ),
    );
  }
}
