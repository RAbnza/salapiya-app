import 'package:flutter/material.dart';

import '../app/demo_routes.dart' show openDemoPage;
import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../life/groceries_data.dart';
import '../life/groceries_tab.dart' show openGroceryList;
import '../lists/list_model.dart';
import 'group_plan_data.dart' show GroupPlan;
import 'group_tool_forms.dart';
import 'group_tools.dart';
import 'shared_data.dart';
import 'shared_domain.dart';
import 'shared_hub.dart';

/// "About ₱184,500.00", "₱450.00", or that it's hidden: an estimate, never a
/// record of money.
String estimateText(SharedSource s, Estimate e) => s.hidden
    ? 'Amount hidden'
    : '${e.rounded ? 'about ' : ''}${s.amount(e.centavos)}';

/// Groups › Lists (0.8): "What do we still need to get, and who's on it?"
/// A card per open list on a phone, each opening as its own page; on
/// Windows a table of the lists. "Things to get" lists hold prices, who's
/// handling it and a status; shopping lists open in Life's shopping view.
class GroupListsTab extends StatelessWidget {
  const GroupListsTab({
    super.key,
    required this.hub,
    required this.source,
    required this.group,
    required this.flows,
  });
  final SharedHub hub;
  final SharedSource source;
  final SharedGroup group;
  final GroupToolFlows flows;

  void openThings(BuildContext context, ThingsList l) => openDemoPage<void>(
    context,
    ThingsListPage(hub: hub, group: group, id: l.id),
    'shared/list',
    title: l.name,
  );

  void openShopping(BuildContext context, GroceryList l) => openGroceryList(
    context,
    hub.session,
    l.id,
    source: hub.groceriesFor(group),
  );

  @override
  Widget build(BuildContext context) {
    final tools = flows.tools, rights = flows.rights;
    final android = !isDesktop(context);
    final plans = {
      for (final d in tools.docs('groupPlan', archived: true))
        d.id: GroupPlan(d, const []).name,
    };
    final things = [
      for (final l in tools.things)
        if (!l.archived) l,
    ];
    final shops = [
      for (final l in tools.shopping)
        if (!l.done && !l.archived) l,
    ];
    final earlier = [
      for (final l in tools.things)
        if (l.archived) ('things', l.id, l.name, 'Finished'),
      for (final l in tools.shopping)
        if (l.done || l.archived)
          ('shop', l.id, l.name, l.archived ? 'Archived' : 'Done'),
    ];
    final doors = PlacesCard(
      key: const ValueKey('lists-doors'),
      places: [
        if (rights.add) ...[
          (
            key: const ValueKey('lists-new'),
            icon: Icons.add,
            title: 'New list',
            line: 'Things to get, or a shopping list',
            onTap: () => flows.newList(context),
          ),
          (
            key: const ValueKey('lists-move'),
            icon: Icons.drive_file_move_outline,
            title: 'Move a list here',
            line: 'One of your shopping lists',
            onTap: () => flows.moveHere(context),
          ),
        ],
        if (earlier.isNotEmpty)
          (
            key: const ValueKey('lists-earlier'),
            icon: Icons.inventory_2_outlined,
            title: 'Done and finished',
            line: '${earlier.length} ${earlier.length == 1 ? 'list' : 'lists'}',
            onTap: () => openDemoPage<void>(
              context,
              _EarlierLists(tab: this),
              'shared/lists/earlier',
              title: 'Done and finished',
            ),
          ),
      ],
    );
    Widget thingsCard(ThingsList l) => OverviewCard(
      key: ValueKey('lists-card-${l.id}'),
      title: l.name,
      caption: [
        'Things to get',
        if (l.plan.isNotEmpty) plans[l.plan] ?? 'A plan',
      ].join(' · '),
      corner: _ThingsMenu(flows: flows, list: l),
      child: Pressable(
        onTap: () => openThings(context, l),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentBar(done: l.bought.length, total: l.counted),
            const SizedBox(height: Space.sm),
            Text(
              l.counted == 0
                  ? 'Nothing on it yet'
                  : [
                      '${l.bought.length} of ${l.counted} bought',
                      if (l.still.any)
                        '${estimateText(source, l.still)} to buy',
                    ].join(' · '),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
    Widget shopCard(GroceryList l) => OverviewCard(
      key: ValueKey('lists-card-${l.id}'),
      title: l.name,
      caption: ['Shopping list', if (l.store.isNotEmpty) l.store].join(' · '),
      child: Pressable(
        onTap: () => openShopping(context, l),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentBar(done: l.inCart.length, total: l.items.length),
            const SizedBox(height: Space.sm),
            Text(
              '${l.count} in the cart'
              '${l.estimate.any ? ' · ${estimateText(source, l.estimate)}' : ''}',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
    final empty = SurfaceCard(
      key: const ValueKey('lists-empty'),
      child: EmptyState(
        icon: Icons.checklist_outlined,
        title: 'No lists yet',
        message: rights.add
            ? 'New list is above: things to get with prices, or a shopping list.'
            : 'Lists the group makes show here.',
      ),
    );
    if (android) {
      final gap = SizedBox(height: Space.cardGapOf(context));
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (doors.places.isNotEmpty) ...[doors, gap],
          if (things.isEmpty && shops.isEmpty) empty,
          for (final l in things) ...[thingsCard(l), gap],
          for (final l in shops) ...[shopCard(l), gap],
        ],
      );
    }
    // Windows: the lists as a table, the doors in its header.
    final table = OverviewCard(
      key: const ValueKey('lists-table'),
      title: 'Your lists',
      caption: '${things.length + shops.length} open',
      trailing: rights.add
          ? Wrap(
              spacing: Space.md,
              children: [
                CardLink(
                  'New list',
                  key: const ValueKey('lists-new'),
                  onPressed: () => flows.newList(context),
                ),
                CardLink(
                  'Move a list here',
                  key: const ValueKey('lists-move'),
                  onPressed: () => flows.moveHere(context),
                ),
              ],
            )
          : null,
      child: things.isEmpty && shops.isEmpty
          ? const EmptyState(
              icon: Icons.checklist_outlined,
              title: 'No lists yet',
              message: 'Things to get with prices, or a shopping list.',
            )
          : ListGroup(
              leading: true,
              children: [
                for (final l in things)
                  AdaptiveRow(
                    key: ValueKey('lists-row-${l.id}'),
                    leading: Icons.checklist_outlined,
                    title: l.name,
                    subtitle: [
                      'Things to get',
                      if (l.plan.isNotEmpty) plans[l.plan] ?? 'A plan',
                      '${l.toBuy.length} to buy',
                      '${l.bought.length} bought',
                    ].join(' · '),
                    trailing: l.still.any
                        ? MoneyAmount(estimateText(source, l.still))
                        : null,
                    onTap: () => openThings(context, l),
                  ),
                for (final l in shops)
                  AdaptiveRow(
                    key: ValueKey('lists-row-${l.id}'),
                    leading: Icons.shopping_basket_outlined,
                    title: l.name,
                    subtitle: [
                      'Shopping list',
                      if (l.store.isNotEmpty) l.store,
                      '${l.count} in the cart',
                    ].join(' · '),
                    trailing: l.estimate.any
                        ? MoneyAmount(estimateText(source, l.estimate))
                        : null,
                    onTap: () => openShopping(context, l),
                  ),
              ],
            ),
    );
    return DashboardGrid(
      key: const ValueKey('group-lists-grid'),
      cards: [(table, 12, 12), if (earlier.isNotEmpty) (doors, 12, 12)],
      stacked: [table, if (earlier.isNotEmpty) doors],
    );
  }
}

/// A "things to get" list's menu: edit, finish or bring back, delete.
class _ThingsMenu extends StatelessWidget {
  const _ThingsMenu({required this.flows, required this.list});
  final GroupToolFlows flows;
  final ThingsList list;
  @override
  Widget build(BuildContext context) {
    final mine = flows.rights.owns(list.doc.createdBy);
    return CardMenu(
      key: ValueKey('lists-menu-${list.id}'),
      tooltip: 'More for ${list.name}',
      items: [
        MenuItemButton(
          key: ValueKey('lists-edit-${list.id}'),
          onPressed: mine ? () => flows.editList(context, list) : null,
          child: const Text('Edit list'),
        ),
        MenuItemButton(
          key: ValueKey('lists-archive-${list.id}'),
          onPressed: mine
              ? () => flows.archive(context, list.doc, !list.archived)
              : null,
          child: Text(list.archived ? 'Bring back' : 'Finish this list'),
        ),
        if (list.archived)
          DeleteMenuItem(
            label: 'Delete list',
            icon: null,
            onPressed: mine ? () => flows.delete(context, list.doc) : null,
          ),
      ],
    );
  }
}

/// Done shopping lists and finished "things to get" lists.
class _EarlierLists extends StatelessWidget {
  const _EarlierLists({required this.tab});
  final GroupListsTab tab;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: tab.hub,
    builder: (context, _) {
      final tools = tab.flows.tools;
      return SectionPage(
        title: 'Done and finished',
        child: SurfaceCard(
          child: ListGroup(
            children: [
              for (final l in tools.things)
                if (l.archived)
                  AdaptiveRow(
                    key: ValueKey('earlier-${l.id}'),
                    title: l.name,
                    subtitle: 'Finished · ${l.bought.length} bought',
                    onTap: () => tab.openThings(context, l),
                  ),
              for (final l in tools.shopping)
                if (l.done || l.archived)
                  AdaptiveRow(
                    key: ValueKey('earlier-${l.id}'),
                    title: l.name,
                    subtitle: l.archived ? 'Archived' : 'Done',
                    onTap: () => tab.openShopping(context, l),
                  ),
            ],
          ),
        ),
      );
    },
  );
}

/// One "things to get" list: what's to buy (with Add as shared expense),
/// then bought, then not doing.
class ThingsListPage extends StatelessWidget {
  const ThingsListPage({
    super.key,
    required this.hub,
    required this.group,
    required this.id,
  });
  final SharedHub hub;
  final SharedGroup group;
  final String id;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: hub,
    builder: (context, _) {
      final source = hub.source();
      final g = source.group(group.id) ?? group;
      final flows = GroupToolFlows(hub, g);
      final l = flows.tools.things.where((x) => x.id == id).firstOrNull;
      if (l == null) {
        return const SectionPage(
          title: 'List',
          child: EmptyState(
            title: 'This list is gone',
            message: 'It was deleted, here or on another device.',
          ),
        );
      }
      final me = g.participant(source.actor ?? '');
      final rights = flows.rights;
      final c = CraftTheme.of(context);
      final canBill = rights.add && source.connected && !l.archived;
      Widget row(ListItem i) {
        final f = i.fields;
        final est = lineEstimate(f);
        final handler = f['handler'] ?? '';
        final status = f['status'] ?? 'toBuy';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AdaptiveRow(
              key: ValueKey('thing-${i.id}'),
              amountUp: true,
              title: i.title,
              status: thingStatus(status),
              statusColor: status == 'bought' ? c.owedToYou.$1 : null,
              subtitle: [
                if (handler.isNotEmpty)
                  '${personLabel(g, handler, me)} ${handler == me ? 'are' : 'is'} handling it',
                if ((f['priority'] ?? 'normal') != 'normal')
                  '${priorityLabel(f['priority']!)} priority',
                if ((f['amount'] ?? '').isNotEmpty)
                  '${f['amount']} ${f['unit'] ?? ''}'.trim(),
              ].join(' · '),
              trailing: est == null
                  ? null
                  : MoneyAmount(estimateText(source, Estimate(est))),
              onTap: rights.add ? () => flows.thing(context, l, item: i) : null,
            ),
            if (status == 'toBuy' && canBill)
              Padding(
                padding: const EdgeInsetsDirectional.only(
                  start: Space.md,
                  bottom: Space.xs,
                ),
                child: CardLink(
                  'Add as shared expense',
                  key: ValueKey('thing-bill-${i.id}'),
                  alignment: AlignmentDirectional.centerStart,
                  onPressed: () => flows.addAsExpense(context, l, i),
                ),
              ),
          ],
        );
      }

      Widget section(String title, List<ListItem> items, {String? caption}) =>
          OverviewCard(
            key: ValueKey('things-$title'),
            title: title,
            caption: caption ?? '${items.length}',
            child: items.isEmpty
                ? Text(
                    'Nothing here.',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: c.secondary),
                  )
                : ListGroup(children: [for (final i in items) row(i)]),
          );
      final gap = SizedBox(height: Space.cardGapOf(context));
      return SectionPage(
        title: l.name,
        caption: [
          if (l.archived) 'Finished',
          '${l.bought.length} of ${l.counted} bought',
          if (l.still.any) '${estimateText(source, l.still)} to buy',
        ].join(' · '),
        actions: [_ThingsMenu(flows: flows, list: l)],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (rights.add && !l.archived) ...[
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: AppButton(
                  'Add an item',
                  key: const ValueKey('thing-add'),
                  icon: Icons.add,
                  expand: !isDesktop(context),
                  onPressed: () => flows.thing(context, l),
                ),
              ),
              gap,
            ],
            section(
              'To buy',
              l.toBuy,
              caption: l.still.unpriced > 0
                  ? '${l.toBuy.length} · ${l.still.unpriced} with no price'
                  : '${l.toBuy.length}',
            ),
            gap,
            section('Bought', l.bought),
            if (l.withStatus('notDoing').isNotEmpty) ...[
              gap,
              section('Not doing', l.withStatus('notDoing')),
            ],
            const ListEnd(),
          ],
        ),
      );
    },
  );
}
