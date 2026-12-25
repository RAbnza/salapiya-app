import 'package:flutter/material.dart';

import '../app/app_tour.dart' show PlanTourButton, PlanTourOffer;
import '../app/demo_routes.dart' show openDemoPage;
import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../life/groceries_data.dart';
import '../life/groceries_tab.dart' show openGroceryList;
import '../lists/list_model.dart';
import '../local/finance_domain.dart' show LocalRuleException, phpDecimal;
import 'group_plan_data.dart';
import 'group_plan_tab.dart' show GroupPlanPage;
import 'group_tool_forms.dart';
import 'group_tools.dart';
import 'shared_data.dart';
import 'shared_domain.dart';
import 'shared_hub.dart';
import 'group_page.dart';
import 'group_formulas.dart';

/// "About ₱184,500.00", "₱450.00", or that it's hidden: an estimate, never a
/// record of money.
String estimateText(SharedSource s, Estimate e) => s.hidden
    ? 'Amount hidden'
    : '${e.rounded ? 'about ' : ''}${s.amount(e.centavos)}';

/// A "things to buy" list's own page.
void openThingsList(
  BuildContext context,
  SharedHub hub,
  SharedGroup g,
  ThingsList l,
) => openDemoPage<void>(
  context,
  ThingsListPage(hub: hub, group: g, id: l.id),
  'shared/list',
  title: l.name,
);

/// [g]'s first open plan paid over months, the one with a monthly report:
/// the plan the Plan tour opens (1.0).
GroupPlan? planOverMonths(SharedHub hub, SharedGroup g) {
  final tools = hub.toolsFor(g);
  for (final d in tools.docs('groupPlan', archived: true)) {
    final p = GroupPlan(d, tools.items(d.id));
    if (!p.archived && (d.fields['start'] ?? '').isNotEmpty) return p;
  }
  return null;
}

/// A plan's own page.
void openPlanPage(
  BuildContext context,
  SharedHub hub,
  SharedGroup g,
  GroupPlan p,
) => openDemoPage<void>(
  context,
  GroupPlanPage(hub: hub, group: g, id: p.id),
  'shared/plan',
  title: p.name,
);

/// Groups › Plans (Simpler groups, picked 25 November): Lists and Plan in one
/// tab, because a plan is mostly what the group will buy and what it costs,
/// and its lists are where that lives. It opens on a choice, like choosing a
/// group: a card per plan, then the lists outside a plan (the weekly
/// groceries). A plan opens as its own page. With Plan off it's Shopping and
/// holds only the lists. Lists and Plan stay two tools in Manage Group.
class GroupPlansTab extends StatelessWidget {
  const GroupPlansTab({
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

  void openShopping(BuildContext context, GroceryList l) => openGroceryList(
    context,
    hub.session,
    l.id,
    source: hub.groceriesFor(group),
  );

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final tools = flows.tools, rights = flows.rights;
    final on = groupTools(group);
    final planOn = on.contains(GroupTool.plan);
    final listsOn = on.contains(GroupTool.lists);
    final whole = source.complete && group.complete;
    final plans = [
      for (final d in tools.docs('groupPlan', archived: true))
        GroupPlan(d, tools.items(d.id)),
    ];
    final openPlans = [
      for (final p in plans)
        if (!p.archived) p,
    ];
    final finished = [
      for (final p in plans)
        if (p.archived) p,
    ];
    final planIds = {for (final p in plans) p.id};
    final things = [
      for (final l in tools.things)
        if (!l.archived && (!planOn || !planIds.contains(l.plan))) l,
    ];
    final shops = [
      for (final l in tools.shopping)
        if (!l.done && !l.archived) l,
    ];
    final earlier = [
      for (final l in tools.things)
        if (l.archived && !planIds.contains(l.plan)) ('things', l),
      for (final l in tools.shopping)
        if (l.done || l.archived) ('shop', l),
    ];
    final gap = SizedBox(height: Space.cardGapOf(context));

    // The tab's important actions are buttons (picked 25 November), in the
    // cards they belong to (review 1).
    final listButtons = listsOn && rights.add
        ? Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              AppButton(
                'New list',
                key: const ValueKey('lists-new'),
                icon: Icons.add,
                onPressed: () => flows.newList(context),
              ),
              AppButton.secondary(
                'Move a list here',
                key: const ValueKey('lists-move'),
                icon: Icons.drive_file_move_outline,
                onPressed: () => flows.moveHere(context),
              ),
            ],
          )
        : null;
    final newPlan = planOn && rights.admin
        ? Semantics(
            button: true,
            label: 'New plan',
            excludeSemantics: true,
            child: OverviewCard(
              key: const ValueKey('plans-new'),
              title: 'New plan',
              // Tinted so it stands apart from the plans (review 6).
              accent: true,
              caption: 'What the group wants to spend on',
              onTap: () => flows.plan(context),
              child: Row(
                children: [
                  Icon(Icons.add_circle_outline, color: c.primary),
                  const SizedBox(width: Space.sm),
                  Expanded(
                    child: Text(
                      'Its lists, planned spending, who keeps the money and each person\u2019s share. A target can come later.',
                      style: text.bodySmall?.copyWith(color: c.secondary),
                    ),
                  ),
                ],
              ),
            ),
          )
        : null;

    Widget planCard(GroupPlan p) {
      final f = whole
          ? planFigures(
              group,
              p,
              tools.things,
              own: ownContributions(
                group,
                p,
                tools.docs('groupPlanOwn'),
                tools.items,
              ),
            )
          : null;
      final mine = [
        for (final l in tools.things)
          if (l.plan == p.id && !l.archived) l,
      ];
      final toBuy = mine.fold(0, (n, l) => n + l.toBuy.length);
      final t = p.target;
      final (spent, committed) = f == null ? (0.0, 0.0) : planProgress(p, f);
      final description = (p.doc.fields['notes'] ?? '').split('\n').first;
      // The whole card opens the plan (review 1).
      return Semantics(
        button: true,
        child: OverviewCard(
          key: ValueKey('plans-card-${p.id}'),
          info: () => showFormulas(
            context,
            title: p.name,
            hidden: source.hidden,
            unavailable: f == null,
            lines: f == null
                ? const []
                : progressFormulas(
                    source.amount,
                    spent: f.spent,
                    bills: spentAmounts(group, f),
                    still: f.still.centavos,
                    unpriced: f.still.unpriced,
                    recorded: f.recordedTotal,
                    target: p.target,
                  ),
          ),
          title: p.name,
          caption: description.isEmpty ? null : description,
          onTap: () => openPlanPage(context, hub, group, p),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                f == null
                    ? 'Not available yet'
                    : source.hidden
                    ? 'Amounts hidden'
                    : t == null
                    ? 'No target yet · about ${source.amount(f.committed)}'
                    : '${source.amount(f.spent)} spent of ${source.amount(t)}',
                style: text.titleSmall,
              ),
              if (t != null && f != null && !source.hidden) ...[
                const SizedBox(height: Space.xs),
                ExcludeSemantics(
                  child: Stack(
                    children: [
                      SlimBar(fraction: committed, color: c.selection),
                      SlimBar(fraction: spent, track: Colors.transparent),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: Space.xs),
              DetailText(
                detailLine([
                  '${mine.length} ${mine.length == 1 ? 'list' : 'lists'}',
                  if (toBuy > 0) '$toBuy to buy',
                  if (p.undecided) 'shares not decided yet',
                  if (f != null &&
                      !source.hidden &&
                      f.recordedTotal > BigInt.zero)
                    '${source.amount(f.recordedTotal)} recorded',
                ]),
                style: text.bodySmall?.copyWith(color: c.secondary),
              ),
            ],
          ),
        ),
      );
    }

    Widget listRow({
      required Key key,
      required IconData icon,
      required String title,
      required String line,
      required int done,
      required int total,
      required VoidCallback onTap,
    }) => Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdaptiveRow(leading: icon, title: title, subtitle: line, onTap: onTap),
        if (total > 0)
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: Space.xxxl,
              end: Space.md,
              bottom: Space.sm,
            ),
            child: SegmentBar(done: done, total: total),
          ),
      ],
    );

    final listsCard = !listsOn
        ? null
        : OverviewCard(
            key: const ValueKey('lists-table'),
            title: planOn ? 'Lists outside a plan' : 'Lists',
            caption: '${things.length + shops.length} open',
            trailing: listButtons,
            stackBelow: rowBase * 2,
            child: things.isEmpty && shops.isEmpty
                ? EmptyState(
                    icon: Icons.checklist_outlined,
                    title: 'No lists yet',
                    message: rights.add
                        ? 'Things to buy with prices, or a shopping list for a store run.'
                        : 'Lists the group makes show here.',
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ListGroup(
                        leading: true,
                        children: [
                          for (final l in things)
                            listRow(
                              key: ValueKey('lists-row-${l.id}'),
                              icon: Icons.checklist_outlined,
                              title: l.name,
                              line: detailLine([
                                'Things to buy',
                                l.counted == 0
                                    ? 'nothing on it yet'
                                    : '${l.bought.length} of ${l.counted} bought',
                                if (l.still.any)
                                  '${estimateText(source, l.still)} to buy',
                              ]),
                              done: l.bought.length,
                              total: l.counted,
                              onTap: () =>
                                  openThingsList(context, hub, group, l),
                            ),
                          for (final l in shops)
                            listRow(
                              key: ValueKey('lists-row-${l.id}'),
                              icon: Icons.shopping_basket_outlined,
                              title: l.name,
                              line: detailLine([
                                'Shopping list',
                                if (l.store.isNotEmpty) l.store,
                                '${l.inCart.length} of ${l.items.length} in the cart',
                              ]),
                              done: l.inCart.length,
                              total: l.items.length,
                              onTap: () => openShopping(context, l),
                            ),
                        ],
                      ),
                      const ListEnd(),
                    ],
                  ),
          );

    final done = [
      for (final p in finished)
        AdaptiveRow(
          key: ValueKey('plans-finished-${p.id}'),
          leading: Icons.flag_outlined,
          title: p.name,
          subtitle: 'Finished plan',
          onTap: () => openPlanPage(context, hub, group, p),
        ),
      for (final (kind, l) in earlier)
        if (kind == 'things')
          AdaptiveRow(
            key: ValueKey('earlier-${(l as ThingsList).id}'),
            leading: Icons.checklist_outlined,
            title: l.name,
            subtitle: 'Finished · ${l.bought.length} bought',
            onTap: () => openThingsList(context, hub, group, l),
          )
        else
          AdaptiveRow(
            key: ValueKey('earlier-${(l as GroceryList).id}'),
            leading: Icons.shopping_basket_outlined,
            title: l.name,
            subtitle: l.archived ? 'Archived' : 'Done',
            onTap: () => openShopping(context, l),
          ),
    ];
    final doneFold = done.isEmpty
        ? null
        : FoldCard(
            key: const ValueKey('lists-earlier'),
            icon: Icons.inventory_2_outlined,
            title: 'Done and finished · ${done.length}',
            summary: 'Finished plans and lists',
            children: [
              OverviewCard(
                title: 'Done and finished',
                child: ListGroup(leading: true, children: done),
              ),
            ],
          );

    // Windows puts New plan in the grid's next slot; a phone puts it first,
    // so it's never below a long run of plans (review 6).
    // The Groups tour's steps (1.0): the first plan stands for them all.
    // The Plan tour opens the first one paid over months, which has a
    // monthly report.
    final months = openPlans
        .where((p) => (p.doc.fields['start'] ?? '').isNotEmpty)
        .firstOrNull;
    Widget lit(GroupPlan p) => p == months
        ? TourTarget(
            id: 'group-plan-months',
            onActivate: () => openPlanPage(context, hub, group, p),
            child: planCard(p),
          )
        : planCard(p);
    final shown = [
      for (final (i, p) in openPlans.indexed)
        i == 0 ? TourTarget(id: 'group-plan', child: lit(p)) : lit(p),
    ];
    final adding = newPlan == null
        ? null
        : TourTarget(id: 'group-new-plan', child: newPlan);
    final planCards = isDesktop(context)
        ? [...shown, ?adding]
        : [?adding, ...shown];
    final tour = PlanTourButton.start(context);
    final noPlans = planOn && planCards.isEmpty
        ? SurfaceCard(
            key: const ValueKey('plan-empty'),
            child: EmptyState(
              icon: Icons.flag_outlined,
              title: 'No plan yet',
              message: rights.admin
                  ? 'A plan is what the group wants to spend on: its lists, planned spending and each person’s share. A target can come later.'
                  : 'An admin can start one. It shows here once there is.',
              // No plan to open yet: the Plan tour from here (1.0).
              action: tour == null
                  ? null
                  : AppButton.secondary(
                      'Tour a sample plan',
                      key: const ValueKey('plan-empty-tour'),
                      icon: Icons.explore_outlined,
                      onPressed: tour,
                    ),
            ),
          )
        : null;
    final offer = planOn ? PlanTourOffer.of(context) : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (offer != null) ...[offer, gap],
        if (planOn) ...[
          if (noPlans != null)
            noPlans
          else
            DashboardGrid(
              key: const ValueKey('plans-grid'),
              cards: isDesktop(context)
                  ? [for (final card in planCards) (card, 4, 12)]
                  : null,
              stacked: planCards,
            ),
          gap,
        ],
        if (listsCard != null) TourTarget(id: 'group-lists', child: listsCard),
        if (doneFold != null) ...[
          gap,
          TourTarget(id: 'group-finished', child: doneFold),
        ],
      ],
    );
  }
}

/// A "things to buy" list's menu: edit, finish or bring back, delete.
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

/// One "things to buy" list: an add row first (like Groceries), then what's
/// to buy (with Add as shared expense), then bought, then not doing.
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
        return const GroupPage(
          title: 'List',
          child: EmptyState(
            title: 'This list is gone',
            message: 'It was deleted, here or on another device.',
          ),
        );
      }
      final me = g.participant(source.actor ?? '');
      final rights = flows.rights;
      final canBill = rights.add && source.connected && !l.archived;
      final windows = isDesktop(context);
      Widget section(String title, List<ListItem> items, {String? caption}) =>
          ThingsCard(
            key: ValueKey('things-$title'),
            title: title,
            caption: caption ?? '${items.length}',
            group: g,
            me: me,
            source: source,
            items: items,
            onOpen: rights.add ? (i) => flows.thing(context, l, item: i) : null,
            onAdd: title == 'To buy' && canBill && items.isNotEmpty
                ? (picked) => flows.addAsExpense(context, l, picked)
                : null,
            inPlan: l.plan.isNotEmpty,
          );
      final add = rights.add && !l.archived
          ? OverviewCard(
              key: const ValueKey('thing-add-card'),
              title: 'Add items',
              caption: 'Type and press Enter; details are optional',
              accent: windows,
              child: _AddThing(flows: flows, list: l),
            )
          : null;
      final summary = OverviewCard(
        key: const ValueKey('thing-summary'),
        title: 'This list',
        info: () => showFormulas(
          context,
          title: 'This list',
          hidden: source.hidden,
          lines: [
            listFormula(
              source.amount,
              l.still.centavos,
              l.toBuy.length,
              l.still.unpriced,
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FactRow('To buy', '${l.toBuy.length}'),
            FactRow(
              'Still to buy',
              l.still.any ? estimateText(source, l.still) : '—',
            ),
            if (l.still.unpriced > 0)
              FactRow('No price yet', '${l.still.unpriced}'),
            FactRow('Bought', '${l.bought.length}'),
          ],
        ),
      );
      final toBuy = section(
        'To buy',
        l.toBuy,
        caption: l.still.unpriced > 0
            ? '${l.toBuy.length} · ${l.still.unpriced} with no price'
            : '${l.toBuy.length}',
      );
      final bought = section('Bought', l.bought);
      final notDoing = l.withStatus('notDoing').isEmpty
          ? null
          : section('Not doing', l.withStatus('notDoing'));
      return GroupPage(
        title: l.name,
        caption: [
          if (l.archived) 'Finished',
          '${l.bought.length} of ${l.counted} bought',
          if (l.still.any) '${estimateText(source, l.still)} to buy',
        ].join(' · '),
        actions: [_ThingsMenu(flows: flows, list: l)],
        child: DashboardGrid(
          cards: windows
              ? [
                  if (add != null) ...[(add, 8, 12), (summary, 4, 12)],
                  (toBuy, 12, 12),
                  (bought, 12, 12),
                  ?(notDoing == null ? null : (notDoing, 12, 12)),
                ]
              : null,
          stacked: [?add, toBuy, bought, ?notDoing],
        ),
      );
    },
  );
}

/// The add row (picked 25 November, like Groceries'): on Windows one row of
/// fields, Item, Amount, Unit, Estimated price and Who's handling it, and
/// Add; Enter adds it and clears the row. On a phone one field and Add, with
/// Add with details beside it.
class _AddThing extends StatefulWidget {
  const _AddThing({required this.flows, required this.list});
  final GroupToolFlows flows;
  final ThingsList list;
  @override
  State<_AddThing> createState() => _AddThingState();
}

class _AddThingState extends State<_AddThing> {
  final name = TextEditingController(), amount = TextEditingController();
  final price = TextEditingController();
  final focus = FocusNode();
  String handler = '', priority = 'normal';
  String? error;

  @override
  void dispose() {
    for (final x in [name, amount, price]) {
      x.dispose();
    }
    focus.dispose();
    super.dispose();
  }

  Future<void> add() async {
    final n = cleanName(name.text);
    if (n.isEmpty) {
      setState(() => error = 'Name the item first.');
      return;
    }
    final cents = price.text.trim().isEmpty ? null : typedAmount(price.text);
    if (price.text.trim().isNotEmpty &&
        (cents == null || cents < BigInt.zero)) {
      setState(() => error = 'Enter the price like 1250.00.');
      return;
    }
    if (amount.text.trim().isNotEmpty &&
        quantityMilli(amount.text.trim()) == null) {
      setState(() => error = 'Enter an amount like 2 or 1.5.');
      return;
    }
    final tools = widget.flows.tools;
    try {
      await tools.saveItem(
        widget.list.id,
        thingFields({
          'name': n,
          'amount': amount.text.trim(),
          'price': cents == null ? '' : phpDecimal(cents),
          'handler': handler,
          'priority': priority,
        }),
      );
      if (!mounted) return;
      setState(() {
        error = null;
        name.clear();
        amount.clear();
        price.clear();
        priority = 'normal';
      });
      focus.requestFocus();
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text('$n is on the list.')));
    } on LocalRuleException catch (e) {
      setState(() => error = e.message);
    }
  }

  // The compact form scale, as Tasks' add row: a phone's field is 48 tall
  // with its border inside, level with the + and details buttons (review 6).
  @override
  Widget build(BuildContext context) =>
      CompactForm(child: Builder(builder: body));

  Widget body(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final flows = widget.flows;
    HelpTextField nameField({List<Widget> beside = const []}) => HelpTextField(
      helper: 'What it is.',
      key: const ValueKey('thing-add-name'),
      label: 'Item',
      required: true,
      controller: name,
      focusNode: focus,
      hintText: 'Example: refrigerator',
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => add(),
      beside: beside,
    );
    final note = error == null
        ? null
        : Text(
            error!,
            style: text.bodySmall?.copyWith(color: c.tone(NoticeTone.error).$1),
          );
    if (!isDesktop(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          nameField(
            beside: [
              const SizedBox(width: Space.xs),
              AppIconButton(
                key: const ValueKey('thing-add'),
                icon: Icons.add,
                tooltip: 'Add',
                onPressed: add,
              ),
              AppIconButton(
                key: const ValueKey('thing-add-details'),
                icon: Icons.tune,
                tooltip: 'Add with details',
                onPressed: () =>
                    flows.thing(context, widget.list, details: true),
              ),
            ],
          ),
          ?note,
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 4, child: nameField()),
            const SizedBox(width: Space.sm),
            Expanded(
              flex: 2,
              child: HelpTextField(
                helper: 'Optional. How many.',
                key: const ValueKey('thing-add-amount'),
                label: 'Amount',
                controller: amount,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onSubmitted: (_) => add(),
              ),
            ),
            const SizedBox(width: Space.sm),
            Expanded(
              flex: 3,
              child: OptionPicker<String>(
                helper: 'High ones show first.',
                key: const ValueKey('thing-add-priority'),
                label: 'Priority',
                style: PickerStyle.dropdown,
                value: priority,
                options: const [
                  PickerOption(value: 'high', label: 'High'),
                  PickerOption(value: 'normal', label: 'Medium'),
                  PickerOption(value: 'low', label: 'Low'),
                ],
                onChanged: (v) => setState(() => priority = v),
              ),
            ),
            const SizedBox(width: Space.sm),
            Expanded(
              flex: 3,
              child: HelpTextField(
                helper: 'Optional. About how much for one, an estimate.',
                key: const ValueKey('thing-add-price'),
                label: 'Estimated price',
                controller: price,
                amount: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onSubmitted: (_) => add(),
              ),
            ),
            const SizedBox(width: Space.sm),
            Expanded(
              flex: 3,
              child: OptionPicker<String>(
                key: const ValueKey('thing-add-handler'),
                label: 'Who’s handling it',
                style: PickerStyle.dropdown,
                value: handler,
                options: [
                  for (final e in flows.people('Nobody yet').entries)
                    PickerOption(value: e.key, label: e.value),
                ],
                onChanged: (v) => setState(() => handler = v),
              ),
            ),
            const SizedBox(width: Space.sm),
            BesideFields(
              child: AppButton(
                'Add',
                key: const ValueKey('thing-add'),
                icon: Icons.add,
                onPressed: add,
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.xs),
        Row(
          children: [
            Expanded(
              child:
                  note ??
                  Text(
                    '* Required. The price is for one, an estimate, never a record of money.',
                    style: text.bodySmall?.copyWith(color: c.secondary),
                  ),
            ),
            CardLink(
              'Add with details',
              key: const ValueKey('thing-add-details'),
              onPressed: () => flows.thing(context, widget.list, details: true),
            ),
          ],
        ),
      ],
    );
  }
}

/// A list's To buy, Bought or Not doing (review 1 of Simpler groups). On
/// Windows a table: a tick, Item, Who's handling it, Priority, Amount and
/// the estimate; a phone has rows with the tick first and the amount in the
/// row's middle. A priority shows as a pill: High in the error tone, Low
/// plain, Normal with none. Where [onAdd] is given (To buy), ticked items go
/// into one shared expense together, or all of them do.
class ThingsCard extends StatefulWidget {
  const ThingsCard({
    super.key,
    required this.title,
    required this.caption,
    required this.group,
    required this.me,
    required this.source,
    required this.items,
    this.onOpen,
    this.onAdd,
    this.inPlan = false,
  });
  final String title, caption;
  final SharedGroup group;
  final String? me;
  final SharedSource source;
  final List<ListItem> items;
  final ValueChanged<ListItem>? onOpen;
  final ValueChanged<List<ListItem>>? onAdd;

  /// A plan's list (16.5 review): its buttons spend from the plan, and leave
  /// out what isn't the plan's cash to spend.
  final bool inPlan;
  @override
  State<ThingsCard> createState() => _ThingsCardState();
}

/// High in the error tone, Low plain, Normal none: never color alone.
StatusPill? priorityPill(String priority) => switch (priority) {
  'high' => const StatusPill(
    'High priority',
    icon: Icons.priority_high,
    tone: PillTone.error,
  ),
  'low' => const StatusPill('Low priority', icon: Icons.low_priority),
  _ => null,
};

class _ThingsCardState extends State<ThingsCard> {
  final picked = <String>{};

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final g = widget.group, me = widget.me, source = widget.source;
    final items = widget.items;
    picked.removeWhere((id) => !items.any((i) => i.id == id));
    final onAdd = widget.onAdd;
    final ticks = onAdd != null;
    final muted = text.bodySmall?.copyWith(color: c.secondary);
    String handler(ListItem i) {
      final h = i.fields['handler'] ?? '';
      if (h.isEmpty) return 'Nobody yet';
      return '${personLabel(g, h, me)} ${h == me ? 'are' : 'is'} handling it';
    }

    String quantity(ListItem i) =>
        '${i.fields['amount'] ?? ''} ${i.fields['unit'] ?? ''}'.trim();
    String? estimate(ListItem i) {
      final e = lineEstimate(i.fields);
      return e == null ? null : estimateText(source, Estimate(e));
    }

    Widget tick(ListItem i) => Semantics(
      label: 'Choose ${i.title}',
      child: Checkbox(
        key: ValueKey('thing-pick-${i.id}'),
        value: picked.contains(i.id),
        onChanged: (yes) => setState(
          () => yes == true ? picked.add(i.id) : picked.remove(i.id),
        ),
      ),
    );

    final rows = [
      for (final i in items)
        AppTableRow(
          id: 'thing-${i.id}',
          lead: ticks ? tick(i) : null,
          // No price yet, not an unknown one.
          money: [estimate(i) ?? '—'],
          spoken: [
            i.title,
            handler(i),
            if (priorityPill(i.fields['priority'] ?? '') != null)
              '${priorityLabel(i.fields['priority']!)} priority',
            if (quantity(i).isNotEmpty) quantity(i),
            estimate(i) ?? 'No price yet',
          ].join(', '),
          onTap: widget.onOpen == null ? null : () => widget.onOpen!(i),
          cells: [
            Text(i.title, style: text.titleSmall),
            Text(handler(i), style: muted),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child:
                  priorityPill(i.fields['priority'] ?? '') ??
                  const SizedBox.shrink(),
            ),
            Text(quantity(i), style: muted),
          ],
          // A tick row as Tasks and Groceries have: the amount on the
          // title's line, level with the chevron (review 6).
          narrow: ticks
              ? CheckRow(
                  key: ValueKey('thing-${i.id}'),
                  checkKey: ValueKey('thing-pick-${i.id}'),
                  checkLabel: 'Choose ${i.title}',
                  struck: false,
                  title: i.title,
                  subtitle: detailLine([
                    handler(i),
                    if (quantity(i).isNotEmpty) quantity(i),
                    if (priorityPill(i.fields['priority'] ?? '') != null)
                      '${priorityLabel(i.fields['priority']!)} priority',
                  ]),
                  checked: picked.contains(i.id),
                  onChanged: (yes) => setState(
                    () => yes ? picked.add(i.id) : picked.remove(i.id),
                  ),
                  trailing: estimate(i) == null
                      ? null
                      : MoneyAmount(estimate(i)),
                  onTap: widget.onOpen == null ? null : () => widget.onOpen!(i),
                )
              : AdaptiveRow(
                  key: ValueKey('thing-${i.id}'),
                  title: i.title,
                  subtitle: detailLine([
                    handler(i),
                    if (quantity(i).isNotEmpty) quantity(i),
                  ]),
                  pill: priorityPill(i.fields['priority'] ?? ''),
                  trailing: estimate(i) == null
                      ? null
                      : MoneyAmount(estimate(i)),
                  onTap: widget.onOpen == null ? null : () => widget.onOpen!(i),
                ),
        ),
    ];
    // On a plan's list only the plan's own cash purchases are spent from
    // here: an item paid on an account is ticked Paid month by month, an
    // item for one person is theirs, and an option counts once chosen.
    bool spendable(ListItem i) =>
        !widget.inPlan ||
        ((i.fields['account'] ?? '').isEmpty && thingCounts(i.fields));
    final open = [
      for (final i in items)
        if (spendable(i)) i,
    ];
    final chosen = [
      for (final i in open)
        if (picked.contains(i.id)) i,
    ];
    final onAccount = items
        .where((i) => (i.fields['account'] ?? '').isNotEmpty)
        .length;
    final forOne = items
        .where(
          (i) =>
              (i.fields['account'] ?? '').isEmpty &&
              (i.fields['person'] ?? '').isNotEmpty,
        )
        .length;
    final notChosen = items
        .where(
          (i) =>
              (i.fields['account'] ?? '').isEmpty &&
              (i.fields['person'] ?? '').isEmpty &&
              !thingCounts(i.fields),
        )
        .length;
    final leftOut = !widget.inPlan || !ticks
        ? null
        : [
            if (onAccount > 0)
              '$onAccount paid on an account (tick their months Paid instead)',
            if (forOne > 0) '$forOne for one person',
            if (notChosen > 0)
              '$notChosen ${notChosen == 1 ? 'option' : 'options'} not chosen',
          ];
    final spend = widget.inPlan ? 'from the plan' : 'as a shared expense';
    final buttons = !ticks || open.isEmpty
        ? null
        : Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              if (chosen.isNotEmpty)
                AppButton(
                  widget.inPlan
                      ? 'Spend ${chosen.length} $spend'
                      : 'Add ${chosen.length} $spend',
                  key: const ValueKey('things-add-picked'),
                  icon: Icons.receipt_long_outlined,
                  onPressed: () => onAdd(chosen),
                ),
              AppButton.secondary(
                widget.inPlan ? 'Spend all $spend' : 'Add all $spend',
                key: const ValueKey('things-add-all'),
                onPressed: () => onAdd(open),
              ),
            ],
          );
    return OverviewCard(
      title: widget.title,
      caption: widget.caption,
      trailing: buttons,
      stackBelow: rowBase * 2,
      child: items.isEmpty
          ? Text('Nothing here.', style: muted)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppTable(
                  key: ValueKey('things-table-${widget.title}'),
                  leadWidth: ticks ? Space.target : null,
                  columns: const [
                    (label: 'Item', flex: 4, width: null),
                    (label: 'Who\u2019s handling it', flex: 3, width: null),
                    (label: 'Priority', flex: 2, width: null),
                    (label: 'Amount', flex: 1, width: null),
                  ],
                  moneyColumns: const ['Estimate'],
                  rows: rows,
                ),
                if (leftOut != null && leftOut.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: Space.xs),
                    child: Text(
                      'Not spent from here: ${leftOut.join(', ')}.',
                      key: const ValueKey('things-left-out'),
                      style: muted,
                    ),
                  ),
              ],
            ),
    );
  }
}
