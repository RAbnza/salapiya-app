import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app/demo_routes.dart';
import '../design_system/cue.dart';
import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../app/overview_cards.dart' show civilLabel;
import '../local/finance_domain.dart' show LocalRuleException;
import '../local/local_store.dart' show ListItem;
import '../prototype/scenarios.dart';
import 'groceries_data.dart';
import 'groceries_edit.dart';
import 'groceries_forms.dart';
import 'groceries_source.dart';
import 'life_hub.dart';
import 'meals_source.dart' show mealsOf;

/// Opens one list: the shopping view while it's open, the trip once done.
Future<void> openGroceryList(
  BuildContext context,
  PrototypeSession session,
  String id, {
  GroceriesSource? source,
}) {
  final g = source ?? groceriesOf(session);
  return openDemoPage<void>(
    context,
    GroceryListPage(session: session, id: id, source: source),
    'life/groceries/list',
    title: g.list(id)?.name ?? 'List',
  );
}

void openUsualItems(BuildContext context, PrototypeSession session) =>
    openDemoPage<void>(
      context,
      UsualItemsPage(session: session),
      'life/groceries/usual',
      title: 'Usual items',
    );

Future<void> newGroceryList(
  BuildContext context,
  PrototypeSession session,
) async {
  final id = await openListForm(context, source: groceriesOf(session));
  if (id == null || !context.mounted) return;
  unawaited(openGroceryList(context, session, id));
}

/// "2 lists open": the header's caption on Groceries.
String groceriesCaption(GroceriesSource g) {
  final n = g.open.length;
  return n == 0 ? 'No lists open' : '$n ${n == 1 ? 'list' : 'lists'} open';
}

/// An eyebrow over a group of rows: an aisle, In the cart.
class _Eyebrow extends StatelessWidget {
  const _Eyebrow(this.label, {this.trailing});
  final String label;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final words = Semantics(
      header: true,
      child: Text(
        label.toUpperCase(),
        semanticsLabel: label,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: c.secondary),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: Space.md, bottom: Space.xxs),
      child: trailing == null
          ? Align(alignment: AlignmentDirectional.centerStart, child: words)
          // Large text on a narrow phone: the total goes under the words.
          : LabelAmount(label: words, amount: trailing!),
    );
  }
}

/// Add an item: type a name, Enter adds it and keeps the field for the next
/// one. Price memory fills what it knows.
class _AddItemField extends StatefulWidget {
  const _AddItemField({
    required this.onAdd,
    required this.onDetails,
    this.label = 'Add an item',
  });

  /// Null once it's added; a message when it wasn't; empty when I chose not
  /// to (the same-name check), so the field keeps what I typed.
  final Future<String?> Function(String name) onAdd;

  /// Add with details, starting from what's typed.
  final void Function(String typed) onDetails;
  final String label;
  @override
  State<_AddItemField> createState() => _AddItemFieldState();
}

class _AddItemFieldState extends State<_AddItemField> {
  final text = TextEditingController();
  final focus = FocusNode();
  String? problem;
  bool busy = false;

  @override
  void dispose() {
    text.dispose();
    focus.dispose();
    super.dispose();
  }

  Future<void> add() async {
    final name = cleanName(text.text);
    if (name.isEmpty || busy) return;
    setState(() => busy = true);
    final error = await widget.onAdd(name);
    if (!mounted) return;
    setState(() {
      busy = false;
      problem = error == null || error.isEmpty ? null : error;
      if (error == null) text.clear();
    });
    focus.requestFocus();
  }

  void details() {
    final typed = cleanName(text.text);
    text.clear();
    widget.onDetails(typed);
  }

  @override
  Widget build(BuildContext context) => CompactForm(
    child: field(
      beside: [
        const SizedBox(width: Space.sm),
        if (isDesktop(context))
          AppButton.secondary(
            'Add with details',
            key: const ValueKey('grocery-add-details'),
            onPressed: details,
          )
        else
          AppIconButton(
            key: const ValueKey('grocery-add-details'),
            icon: Icons.post_add,
            tooltip: 'Add with details',
            onPressed: details,
          ),
      ],
    ),
  );

  Widget field({List<Widget> beside = const []}) => HelpTextField(
    key: const ValueKey('grocery-add-item'),
    label: widget.label,
    controller: text,
    focusNode: focus,
    hintText: 'Example: eggs',
    errorText: problem,
    textInputAction: TextInputAction.done,
    textCapitalization: TextCapitalization.sentences,
    onSubmitted: (_) => add(),
    suffix: AppIconButton(
      key: const ValueKey('grocery-add-item-button'),
      icon: Icons.add,
      tooltip: 'Add',
      onPressed: add,
    ),
    beside: beside,
  );
}

String _problem(Object e) => e is LocalRuleException
    ? e.message
    : 'That didn’t save. Your lists are unchanged.';

/// An item's note column: the plan it came from, if Meals added it
/// ("From This week's prep"), then its own note.
String noteWords(PrototypeSession s, Map<String, String> f) {
  final from = f['from'] ?? '';
  final m = mealsOf(s);
  final name = from.isEmpty ? null : m.plan(from)?.name ?? m.dish(from)?.name;
  return detailLine([
    if (name != null) 'From $name',
    if ((f['notes'] ?? '').isNotEmpty) f['notes']!,
  ]);
}

/// One item while shopping: the tick, then the row that opens it.
class GroceryRow extends StatelessWidget {
  const GroceryRow({
    super.key,
    required this.session,
    required this.source,
    required this.list,
    required this.item,
    this.estimateWidth,
    this.steps = const [],
  });
  final PrototypeSession session;
  final GroceriesSource source;
  final GroceryList list;
  final ListItem item;

  /// The list in the order shown, for the sheet's Previous and Next.
  final List<ListItem> steps;

  /// The estimate column's width, the same on every row of the list.
  final double? estimateWidth;
  @override
  Widget build(BuildContext context) {
    final f = item.fields;
    final line = lineWords(session, f);
    final editable = !list.done && !list.archived;
    if (source.selectingIn(list.id)) {
      final chosen = source.selected.contains(item.id);
      return CheckRow(
        key: ValueKey('grocery-row-${item.id}'),
        checkKey: ValueKey('grocery-select-${item.id}'),
        checkLabel: 'Choose ${item.title}',
        title: item.title,
        details: [
          quantityWords(f),
          priceWords(session, f) ?? '',
          noteWords(session, f),
        ],
        trailingWidth: estimateWidth,
        checked: chosen,
        struck: item.done,
        trailing: line == null ? null : MoneyAmount(line),
        onChanged: (_) => source.toggleSelected(item.id),
        onTap: () => source.toggleSelected(item.id),
      );
    }
    return CheckRow(
      key: ValueKey('grocery-row-${item.id}'),
      checkKey: ValueKey('grocery-tick-${item.id}'),
      title: item.title,
      // Columns on a wide row (Windows), one line under the name otherwise:
      // the amount, the price as given, the note.
      details: [
        quantityWords(f),
        priceWords(session, f) ?? '',
        noteWords(session, f),
      ],
      trailingWidth: estimateWidth,
      checked: item.done,
      trailing: line == null ? null : MoneyAmount(line),
      onChanged: editable
          ? (on) async {
              try {
                await source.tick(item, on);
              } catch (e) {
                if (context.mounted) {
                  groceriesToast(context, _problem(e));
                }
              }
            }
          : null,
      onTap: editable
          ? () => openItemForm(
              context,
              session: session,
              source: source,
              list: list,
              item: item,
              steps: steps,
            )
          : null,
      onLongPress: editable
          ? () => source.startSelecting(list.id, item.id)
          : null,
    );
  }
}

/// The shopping view: what's left by aisle, then In the cart, folded, with
/// its count and total. Ticks write on this device first, so they're
/// instant offline; the last tick to reach the service wins.
class GroceryShopping extends StatefulWidget {
  const GroceryShopping({
    super.key,
    required this.session,
    required this.source,
    required this.list,
    this.footer = true,
    this.addField = true,
  });
  final PrototypeSession session;
  final GroceriesSource source;
  final GroceryList list;

  /// The totals and Done shopping under the items (a phone). Windows has
  /// them in the This trip card.
  final bool footer;

  /// The quick field over the items (a phone). Windows has its own Add
  /// items card above the table.
  final bool addField;
  @override
  State<GroceryShopping> createState() => _GroceryShoppingState();
}

class _GroceryShoppingState extends State<GroceryShopping> {
  /// Open to start, so a tick shows where it went; it folds on a tap.
  bool cartOpen = true;

  @override
  Widget build(BuildContext context) {
    final l = widget.list;
    final s = widget.session, g = widget.source;
    final open = !l.done && !l.archived;
    final estimates = moneyColumnWidth(context, [
      'Estimate',
      for (final i in l.items) lineWords(s, i.fields),
    ]);
    final groups = byAisle(l.toGet);
    final cart = l.inCart;
    // The order the list shows, for stepping and for a selection.
    final order = [for (final (_, rows) in groups) ...rows, ...cart];
    if (open && g.editing == l.id) {
      return GroceryEditTable(source: g, list: l, order: order);
    }
    final selecting = open && g.selectingIn(l.id);
    final c = CraftTheme.of(context);
    Widget row(ListItem i) => GroceryRow(
      session: s,
      source: g,
      list: l,
      item: i,
      estimateWidth: estimates,
      steps: order,
    );
    return LayoutBuilder(
      builder: (context, box) {
        // A wide list (Windows) is a table: column names over a hairline,
        // and full-width hairlines between rows. Otherwise the hairlines
        // start at the text, as in any list (§4).
        final table =
            l.items.isNotEmpty && checkRowColumns(context, box.maxWidth);
        final line = Divider(
          height: 1,
          color: c.divider,
          indent: table ? 0 : Space.target,
        );
        // List insert and remove (0.9, §10): an item I add grows in, and
        // one I tick leaves its group and grows into the cart.
        Widget rowsOf(String group, List<ListItem> items) => AnimatedEntries(
          key: ValueKey('grocery-group-$group'),
          children: [
            for (final (n, i) in items.indexed)
              KeyedSubtree(
                key: ValueKey('grocery-entry-${i.id}'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [if (n > 0) line, row(i)],
                ),
              ),
          ],
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (selecting) ...[
              GrocerySelectionBar(session: s, source: g, list: l, order: order),
              const SizedBox(height: Space.xs),
            ] else if (open && widget.addField) ...[
              quickAdd(context, s, g, l),
              const SizedBox(height: Space.xs),
            ],
            if (table) ...[
              CheckRowHeader(
                key: const ValueKey('grocery-columns'),
                title: 'Item',
                details: const ['Amount', 'Price', 'Note'],
                trailing: 'Estimate',
                trailingWidth: estimates,
                chevron: open && !selecting,
              ),
              Divider(height: 1, color: c.divider),
            ],
            if (l.items.isEmpty)
              const EmptyState(
                icon: Icons.shopping_basket_outlined,
                title: 'Nothing on this list yet',
                message: 'Add what you need. Only a name is needed.',
              ),
            for (final (label, rows) in groups) ...[
              if (label != null) _Eyebrow(label),
              rowsOf(label ?? '', rows),
            ],
            if (cart.isNotEmpty) ...[
              Semantics(
                button: true,
                expanded: cartOpen,
                child: Pressable(
                  key: const ValueKey('grocery-cart-toggle'),
                  onTap: () => setState(() => cartOpen = !cartOpen),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: hitTarget(context)),
                    child: _Eyebrow(
                      'In the cart · ${cart.length}',
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: MoneyAmount(estimateWords(s, l.cart)),
                          ),
                          const SizedBox(width: Space.xs),
                          Icon(
                            cartOpen ? Icons.expand_less : Icons.expand_more,
                            size: Space.lg,
                            color: c.secondary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (cartOpen || l.toGet.isEmpty) rowsOf('in the cart', cart),
            ],
            if (widget.footer && l.items.isNotEmpty && !selecting) ...[
              const SizedBox(height: Space.sm),
              Divider(height: 1, color: c.divider),
              const SizedBox(height: Space.sm),
              TripTotals(session: s, list: l),
              if (open) ...[
                const SizedBox(height: Space.md),
                AppButton(
                  'Done shopping',
                  key: const ValueKey('grocery-done-shopping'),
                  expand: true,
                  onPressed: () =>
                      openDoneShopping(context, source: g, list: l),
                ),
              ],
            ],
          ],
        );
      },
    );
  }
}

/// The quick field with Add with details beside it.
Widget quickAdd(
  BuildContext context,
  PrototypeSession s,
  GroceriesSource g,
  GroceryList l,
) => _AddItemField(
  onAdd: (name) async {
    // Already on the list: ask, showing both (the same name can be meant).
    final ok = await confirmSameName(
      context,
      session: s,
      items: g.list(l.id)?.items ?? l.items,
      fields: withMemory(
        itemFields('grocery', {'name': name}),
        priceMemory(g.foods, name),
      ),
      where: sameNameWhere(l),
    );
    if (!ok) return '';
    try {
      await g.addItem(l, name);
      return null;
    } catch (e) {
      return _problem(e);
    }
  },
  onDetails: (typed) =>
      openAddWithDetails(context, session: s, source: g, list: l, name: typed),
);

/// In the cart and the estimate, with what the estimate leaves out.
class TripTotals extends StatelessWidget {
  const TripTotals({super.key, required this.session, required this.list});
  final PrototypeSession session;
  final GroceryList list;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final e = list.estimate;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LabelAmount(
          label: Text('In the cart', style: text.bodyMedium),
          amount: MoneyAmount(estimateWords(session, list.cart)),
        ),
        const SizedBox(height: Space.xs),
        LabelAmount(
          label: Text('Estimate', style: text.bodyMedium),
          amount: MoneyAmount(estimateWords(session, e)),
        ),
        if (e.unpriced > 0) ...[
          const SizedBox(height: Space.xxs),
          Text(
            e.unpriced == 1
                ? '1 item has no price, so the estimate leaves it out.'
                : '${e.unpriced} items have no price, so the estimate leaves them out.',
            style: text.bodySmall?.copyWith(color: c.secondary),
          ),
        ],
      ],
    );
  }
}

/// A refused change to this list, with the way to Connection's check.
Widget? _conflictNotice(
  BuildContext context,
  PrototypeSession session,
  GroceriesSource g,
  GroceryList l,
) {
  final mine = g.checks.where((c) => c.conflict.listId == l.id).length;
  if (mine == 0) return null;
  final open = lifeHubOf(session).openProfile;
  return InlineNotice(
    mine == 1
        ? 'One of your changes to this list didn’t go through. You choose what happens.'
        : '$mine of your changes to this list didn’t go through. You choose what happens.',
    title: 'Someone changed this first',
    tone: NoticeTone.warning,
    action: open == null
        ? null
        : AppButton.secondary(
            'Check them',
            key: const ValueKey('grocery-open-checks'),
            onPressed: () => open('Connection'),
          ),
  );
}

/// The list's ⋯: only what applies.
CardMenu listMenu(
  BuildContext context,
  PrototypeSession session,
  GroceriesSource g,
  GroceryList l,
) {
  Future<void> run(Future<void> Function() action, [String? done]) async {
    try {
      await action();
      if (done != null && context.mounted) groceriesToast(context, done);
    } catch (e) {
      if (context.mounted) groceriesToast(context, _problem(e));
    }
  }

  return CardMenu(
    key: ValueKey('grocery-list-menu-${l.id}'),
    tooltip: 'More for ${l.name}',
    items: [
      if (!l.done && !l.archived) ...[
        // Usual items are mine, so a group's list doesn't offer them.
        if (g.groupId == null)
          MenuItemButton(
            onPressed: () => openAddUsual(context, source: g, list: l),
            child: const Text('Add usual items'),
          ),
        if (l.items.isNotEmpty)
          MenuItemButton(
            onPressed: () => g.startSelecting(l.id),
            child: const Text('Select items'),
          ),
        MenuItemButton(
          onPressed: () => openListForm(context, source: g, list: l),
          child: const Text('Edit list'),
        ),
      ],
      if (!l.archived)
        MenuItemButton(
          onPressed: () => run(() => g.copyList(l), 'Copied to a new list'),
          child: const Text('Copy list'),
        ),
      // A group's list can be copied into mine (S8).
      if (g.groupId != null && !l.archived)
        MenuItemButton(
          key: ValueKey('grocery-copy-mine-${l.id}'),
          onPressed: () => run(
            () => groceriesOf(session).copyList(l),
            'Copied to your lists',
          ),
          child: const Text('Copy to my lists'),
        ),
      if (l.done && !l.archived)
        MenuItemButton(
          onPressed: () => run(() => g.reopen(l), 'Opened again'),
          child: const Text('Open again'),
        ),
      MenuItemButton(
        onPressed: () => run(
          () => g.archive(l, !l.archived),
          l.archived ? 'List restored' : 'List archived',
        ),
        child: Text(l.archived ? 'Restore list' : 'Archive list'),
      ),
      if (l.archived)
        DeleteMenuItem(
          label: 'Delete list',
          icon: null,
          onPressed: () async {
            final yes = await showAdaptiveModal<bool>(
              context,
              title: 'Delete ${l.name}?',
              body: const Text(
                'The list and its items go, on every device. Nothing logged '
                'from it changes.',
              ),
              primary: const ModalAction(
                'Delete list',
                value: true,
                destructive: true,
              ),
            );
            if (yes == true && context.mounted) {
              await run(() async {
                await g.delete(l);
                // Deleted (0.9, §10).
                if (context.mounted) Cue.softDown(context);
              }, 'List deleted');
              if (context.mounted) Navigator.of(context).maybePop();
            }
          },
        ),
    ],
  );
}

/// A done trip: when, what was in the cart, and Log this trip until it's
/// logged; then "Logged · ₱…", which opens the expense.
class DoneTripCard extends StatelessWidget {
  const DoneTripCard({
    super.key,
    required this.session,
    required this.source,
    required this.list,
  });
  final PrototypeSession session;
  final GroceriesSource source;
  final GroceryList list;
  @override
  Widget build(BuildContext context) {
    final l = list;
    final logged = loggedWords(session, l);
    final text = Theme.of(context).textTheme;
    return OverviewCard(
      key: const ValueKey('grocery-done-card'),
      title: tripWords(l),
      caption: l.store.isEmpty ? null : l.store,
      accent: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LabelAmount(
            label: Text('In the cart', style: text.bodyMedium),
            amount: MoneyAmount(estimateWords(session, l.cart)),
          ),
          const SizedBox(height: Space.md),
          if (logged != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: CardLink(
                logged.words,
                key: const ValueKey('grocery-logged'),
                onPressed: logged.open == null
                    ? () {}
                    : () => openLogged(context, session, logged.open!),
              ),
            )
          // Logging is personal money: a group's list never holds a record
          // of mine, so a shared trip is added as a shared expense instead.
          else if (source.groupId != null)
            Text(
              'If you shared the cost, add it on Bills as a shared expense.',
              style: text.bodySmall?.copyWith(
                color: CraftTheme.of(context).secondary,
              ),
            )
          else if (session.complete)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppButton(
                'Log this trip',
                key: const ValueKey('grocery-log-trip'),
                expand: !isDesktop(context),
                onPressed: () => logThisTrip(
                  context,
                  session: session,
                  source: source,
                  list: l,
                ),
              ),
            )
          else
            Text(
              'You can log this trip once your records have finished '
              'downloading.',
              style: text.bodySmall?.copyWith(
                color: CraftTheme.of(context).secondary,
              ),
            ),
        ],
      ),
    );
  }
}

/// One list, as a page: shopping while it's open, the trip once done.
class GroceryListPage extends StatelessWidget {
  const GroceryListPage({
    super.key,
    required this.session,
    required this.id,
    this.source,
  });
  final PrototypeSession session;
  final String id;

  /// A group's shopping lists (0.8); my own by default.
  final GroceriesSource? source;
  @override
  Widget build(BuildContext context) {
    final g = source ?? groceriesOf(session);
    return ListenableBuilder(
      listenable: Listenable.merge([session, g]),
      builder: (context, _) {
        final l = g.list(id);
        if (l == null) {
          return const SectionPage(
            title: 'List',
            child: EmptyState(
              title: 'This list is gone',
              message: 'It was deleted, here or on another device.',
            ),
          );
        }
        final notice = _conflictNotice(context, session, g, l);
        final caption = detailLine([
          if (listPlace(l).isNotEmpty) listPlace(l),
          if (l.archived) 'Archived',
          if (!l.done) l.count,
        ]);
        final windows = isDesktop(context);
        final shopping = GroceryShopping(
          session: session,
          source: g,
          list: l,
          footer: !windows,
          addField: !windows,
        );
        final trip = OverviewCard(
          key: const ValueKey('grocery-this-trip'),
          title: 'This trip',
          caption: l.count,
          info: l.items.isEmpty
              ? null
              : () => showGroceryFormulas(
                  context,
                  session,
                  l,
                  title: 'This trip',
                ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentBar(done: l.inCart.length, total: l.items.length),
              const SizedBox(height: Space.md),
              TripTotals(session: session, list: l),
              if (!l.done && !l.archived && l.items.isNotEmpty) ...[
                const SizedBox(height: Space.md),
                AppButton(
                  'Done shopping',
                  key: const ValueKey('grocery-done-shopping'),
                  expand: true,
                  onPressed: () =>
                      openDoneShopping(context, source: g, list: l),
                ),
              ],
            ],
          ),
        );
        final open = !l.done && !l.archived;
        // Windows: adding has its own card, the accent, with the table's
        // column names over one row of empty fields; the table is below.
        final adding = OverviewCard(
          key: const ValueKey('grocery-add-items'),
          title: 'Add items',
          caption: 'Type a name and press Enter, or fill in the rest too.',
          accent: true,
          // Beside the taller This trip: title and fields centered together.
          middle: true,
          child: GroceryAddRow(
            session: session,
            source: g,
            list: l,
            narrow: quickAdd(context, session, g, l),
          ),
        );
        final items = OverviewCard(
          key: const ValueKey('grocery-to-get'),
          title: g.editing == l.id
              ? 'Edit items'
              : l.done
              ? 'In the cart'
              : 'To get',
          caption: l.done ? null : '${l.toGet.length} left',
          trailing: open && g.editing != l.id && l.items.isNotEmpty
              ? CardLink(
                  'Edit items',
                  key: const ValueKey('grocery-edit-items'),
                  onPressed: () => g.setEditing(l.id),
                )
              : null,
          child: shopping,
        );
        return SectionPage(
          title: l.name,
          caption: caption.isEmpty ? null : caption,
          actions: [listMenu(context, session, g, l)],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (notice != null) ...[
                notice,
                SizedBox(height: Space.cardGapOf(context)),
              ],
              if (l.done) ...[
                DoneTripCard(session: session, source: g, list: l),
                SizedBox(height: Space.cardGapOf(context)),
              ],
              if (windows)
                DashboardGrid(
                  cards: open
                      ? [(adding, 8, 12), (trip, 4, 12), (items, 12, 12)]
                      : [(items, 12, 12)],
                  stacked: open ? [adding, items, trip] : [items],
                )
              else
                shopping,
              const ListEnd(),
            ],
          ),
        );
      },
    );
  }
}

/// "1 dozen · Dairy and eggs", or null.
String? usualLine(ListItem u) {
  final details = [
    if (quantityWords(u.fields).isNotEmpty) quantityWords(u.fields),
    if ((u.fields['aisle'] ?? '').isNotEmpty) aisleLabel(u.fields['aisle']!),
  ];
  return details.isEmpty ? null : detailLine(details);
}

/// Usual items: one list per profile I start trips from.
class UsualItemsPage extends StatelessWidget {
  const UsualItemsPage({super.key, required this.session});
  final PrototypeSession session;
  @override
  Widget build(BuildContext context) {
    final g = groceriesOf(session);
    return ListenableBuilder(
      listenable: Listenable.merge([session, g]),
      builder: (context, _) => SectionPage(
        title: 'Usual items',
        caption:
            '${g.usual.length} ${g.usual.length == 1 ? 'item' : 'items'} '
            '· New list can start with them',
        child: OverviewCard(
          key: const ValueKey('grocery-usual-page'),
          title: 'Usual items',
          caption: 'Things you buy most trips.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _AddItemField(
                label: 'Add a usual item',
                onDetails: (typed) => openAddWithDetails(
                  context,
                  session: session,
                  source: g,
                  name: typed,
                ),
                onAdd: (name) async {
                  final ok = await confirmSameName(
                    context,
                    session: session,
                    items: g.usual,
                    fields: {'name': name},
                    where: sameNameWhere(null),
                  );
                  if (!ok) return '';
                  try {
                    await g.saveUsual(null, {'name': name});
                    return null;
                  } catch (e) {
                    return _problem(e);
                  }
                },
              ),
              if (g.usual.isEmpty)
                const EmptyState(
                  icon: Icons.playlist_add_outlined,
                  title: 'No usual items yet',
                  message:
                      'Add what you buy most trips, then start a list '
                      'from them.',
                )
              else
                ListGroup(
                  animate: true,
                  children: [
                    for (final u in g.usual)
                      AdaptiveRow(
                        key: ValueKey('grocery-usual-${u.id}'),
                        title: u.title,
                        subtitle: usualLine(u),
                        trailing: switch (priceWords(session, u.fields)) {
                          final p? => MoneyAmount(p),
                          null => null,
                        },
                        onTap: () => openItemForm(
                          context,
                          session: session,
                          source: g,
                          item: u,
                          steps: g.usual,
                        ),
                      ),
                  ],
                ),
              const ListEnd(),
            ],
          ),
        ),
      ),
    );
  }
}

/// Your lists: open ones, then done trips, then archived. One-line rows.
class YourListsTable extends StatelessWidget {
  const YourListsTable({
    super.key,
    required this.session,
    required this.source,
    this.showOpen = true,
  });
  final PrototypeSession session;
  final GroceriesSource source;

  /// False on a phone's Done and archived card, under the open lists' cards.
  final bool showOpen;
  @override
  Widget build(BuildContext context) {
    final g = source;
    final archived = [
      for (final l in g.lists)
        if (l.archived) l,
    ];
    AppTableRow row(GroceryList l) {
      final place = listPlace(l);
      final status = l.done ? doneWords(session, l) : l.count;
      final estimate = estimateWords(session, l.done ? l.cart : l.estimate);
      final shown = l.done || l.estimate.any;
      void open() => openGroceryList(context, session, l.id);
      return AppTableRow(
        id: 'grocery-list-${l.id}',
        onTap: open,
        spoken: detailLine([
          l.name,
          if (place.isNotEmpty) place,
          status,
          if (shown) estimate,
        ]),
        cells: [
          Text(l.name, style: Theme.of(context).textTheme.titleSmall),
          Text(l.store),
          Text(
            l.done
                ? civilLabel(l.tripDay)
                : l.date.isEmpty
                ? ''
                : civilLabel(l.date),
          ),
          Text(status),
        ],
        // Nothing priced on it, not an unknown estimate.
        money: [shown ? estimate : '—'],
        narrow: AdaptiveRow(
          key: ValueKey('grocery-list-row-${l.id}'),
          title: l.name,
          subtitle: detailLine([if (place.isNotEmpty) place, status]),
          trailing: shown ? MoneyAmount(estimate) : null,
          onTap: open,
        ),
      );
    }

    Widget head(String label) => Text(
      label,
      style: Theme.of(context).textTheme.labelMedium
          ?.copyWith(color: CraftTheme.of(context).secondary),
    );
    final rows = [
      if (showOpen && g.open.isNotEmpty) ...[
        AppTableRow.header('open', head('Open')),
        for (final l in g.open) row(l),
      ],
      if (g.done.isNotEmpty) ...[
        AppTableRow.header('done', head('Done')),
        for (final l in g.done) row(l),
      ],
      if (archived.isNotEmpty) ...[
        AppTableRow.header('archived', head('Archived')),
        for (final l in archived) row(l),
      ],
    ];
    if (rows.isEmpty) {
      return EmptyState(
        icon: Icons.shopping_basket_outlined,
        title: 'No grocery lists yet',
        message: 'Make a list, then tick things off as you shop.',
        action: AppButton(
          'New list',
          onPressed: () => newGroceryList(context, session),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTable(
          animate: true,
          dense: true,
          columns: const [
            (label: 'List', flex: 3, width: null),
            (label: 'Store', flex: 2, width: null),
            (label: 'Date', flex: 2, width: null),
            (label: 'Items', flex: 2, width: null),
          ],
          moneyColumns: const ['Estimate'],
          rows: rows,
        ),
        const ListEnd(),
      ],
    );
  }
}

/// Life › Groceries. Windows: Next trip (the accent) beside Usual items,
/// then Your lists. A phone opens on a card per open list, which opens it,
/// then Done and archived; no tiles.
class LifeGroceriesTab extends StatelessWidget {
  const LifeGroceriesTab({super.key, required this.session});
  final PrototypeSession session;
  @override
  Widget build(BuildContext context) {
    final g = groceriesOf(session);
    return ListenableBuilder(
      listenable: Listenable.merge([session, g]),
      builder: (context, _) {
        if (!g.ready) {
          return const LoadingSkeleton.card(label: 'your grocery lists');
        }
        return isDesktop(context)
            ? _WindowsGroceries(session: session, source: g)
            : _PhoneGroceries(session: session, source: g);
      },
    );
  }
}

/// "2 of 4 in the cart · about ₱340.00".
String _cartLine(PrototypeSession s, GroceryList l) => detailLine([
  '${l.count} in the cart',
  if (l.estimate.any) estimateWords(s, l.estimate),
]);

/// "Still to get: Eggs, rice, chicken and 2 more", for Next trip.
String _stillToGet(GroceryList l) {
  final left = l.toGet;
  if (l.items.isEmpty) return 'Nothing on this list yet.';
  if (left.isEmpty) return 'Everything is in the cart.';
  final names = [for (final i in left.take(3)) i.title].join(', ');
  final more = left.length - 3;
  return more > 0
      ? 'Still to get: $names and $more more'
      : 'Still to get: $names';
}

/// Next trip's figures: To get, In the cart and the estimate, side by side,
/// or one under another when they don't fit.
class _TripFigures extends StatelessWidget {
  const _TripFigures({required this.session, required this.trip});
  final PrototypeSession session;
  final GroceryList trip;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    Widget figure(String label, Widget value) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: text.bodySmall?.copyWith(color: c.secondary)),
        const SizedBox(height: Space.xxs),
        value,
      ],
    );
    // The estimate's own size (`MoneySize.tile`), so the three line up.
    final count = text.headlineMedium;
    return Wrap(
      key: const ValueKey('grocery-next-figures'),
      spacing: Space.xxl,
      runSpacing: Space.sm,
      children: [
        figure('To get', Text('${trip.toGet.length}', style: count)),
        figure('In the cart', Text('${trip.inCart.length}', style: count)),
        figure(
          'Estimate',
          trip.estimate.any
              ? MoneyAmount(
                  estimateWords(session, trip.estimate),
                  size: MoneySize.tile,
                  textAlign: TextAlign.start,
                )
              : Text('No prices yet', style: text.titleMedium),
        ),
      ],
    );
  }
}

class _WindowsGroceries extends StatelessWidget {
  const _WindowsGroceries({required this.session, required this.source});
  final PrototypeSession session;
  final GroceriesSource source;

  /// Next trip's Switch list: every open list, the one shown ticked. The
  /// pick is kept with the profile's settings on this device.
  Widget switcher(GroceryList shown) => AppMenuAnchor(
    key: const ValueKey('grocery-next-switch'),
    alignmentOffset: const Offset(0, Space.xs),
    menuChildren: [
      for (final l in source.open)
        MenuItemButton(
          key: ValueKey('grocery-next-pick-${l.id}'),
          leadingIcon: Icon(
            l.id == shown.id ? Icons.check : Icons.shopping_basket_outlined,
          ),
          onPressed: () => session.setGroceryNext(l.id),
          child: Text(l.name),
        ),
    ],
    builder: (context, controller, _) => CardLink(
      'Switch list',
      key: const ValueKey('grocery-next-switch-button'),
      icon: Icons.swap_horiz,
      onPressed: () =>
          controller.isOpen ? controller.close() : controller.open(),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final g = source;
    final trip = g.shownFor(session.groceryNext);
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final place = trip == null ? '' : listPlace(trip);
    final next = OverviewCard(
      key: const ValueKey('grocery-next-trip'),
      title: 'Next trip',
      caption: place.isEmpty ? null : place,
      info: trip == null || trip.items.isEmpty
          ? null
          : () => showGroceryFormulas(
              context,
              session,
              trip,
              title: 'Next trip',
              seeAll: () => openGroceryList(context, session, trip.id),
            ),
      trailing: trip != null && g.open.length > 1 ? switcher(trip) : null,
      accent: true,
      child: trip == null
          ? EmptyState(
              icon: Icons.shopping_basket_outlined,
              title: 'No list open',
              message: 'Make one for your next trip.',
              action: AppButton(
                'New list',
                key: const ValueKey('grocery-new-list'),
                onPressed: () => newGroceryList(context, session),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(trip.name, style: text.titleMedium),
                    const SizedBox(height: Space.sm),
                    SegmentBar(
                      done: trip.inCart.length,
                      total: trip.items.length,
                      track: c.surface,
                    ),
                  ],
                ),
                // The trip in figures, then what's still to get, at fixed
                // gaps: Usual items fits beside it, so nothing stretches it.
                Padding(
                  padding: const EdgeInsets.only(top: Space.md),
                  child: _TripFigures(session: session, trip: trip),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: Space.md),
                  child: Text(
                    _stillToGet(trip),
                    key: const ValueKey('grocery-next-still'),
                    style: text.bodyMedium?.copyWith(color: c.secondary),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: Space.md),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: AppButton(
                      'Start shopping',
                      key: const ValueKey('grocery-start-shopping'),
                      onPressed: () =>
                          openGroceryList(context, session, trip.id),
                    ),
                  ),
                ),
              ],
            ),
    );
    final usual = OverviewCard(
      key: const ValueKey('grocery-usual'),
      title: 'Usual items',
      caption: g.usual.isEmpty
          ? null
          : '${g.usual.length} ${g.usual.length == 1 ? 'item' : 'items'}',
      trailing: CardLink(
        g.usual.isEmpty ? 'Add' : 'Edit',
        key: const ValueKey('grocery-usual-edit'),
        onPressed: () => openUsualItems(context, session),
      ),
      // Add to ‹list› sits at the bottom of a card its row made taller.
      fill: g.usual.isNotEmpty,
      child: g.usual.isEmpty
          ? const EmptyState(
              icon: Icons.playlist_add_outlined,
              title: 'No usual items yet',
              message: 'What you buy most trips, to start a list from.',
            )
          : _UsualFit(session: session, source: g, trip: trip),
    );
    final editing = g.editingLists && g.open.isNotEmpty;
    final lists = OverviewCard(
      key: const ValueKey('grocery-your-lists'),
      title: editing ? 'Edit lists' : 'Your lists',
      caption: editing ? 'Open lists. Done ones keep what they were.' : null,
      trailing: editing
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (g.open.isNotEmpty) ...[
                  CardLink(
                    'Edit lists',
                    key: const ValueKey('grocery-edit-lists'),
                    onPressed: () => g.setEditingLists(true),
                  ),
                  const SizedBox(width: Space.sm),
                ],
                CardLink(
                  'New list',
                  key: const ValueKey('grocery-your-lists-new'),
                  onPressed: () => newGroceryList(context, session),
                ),
              ],
            ),
      child: editing
          ? GroceryListsEditTable(source: g, lists: g.open)
          : YourListsTable(session: session, source: g),
    );
    // The Life tour's steps (1.0), each named as its card's key is.
    Widget target(Widget card) =>
        TourTarget(id: (card.key! as ValueKey<String>).value, child: card);
    final cards = [target(next), target(usual), target(lists)];
    return DashboardGrid(
      cards: [(cards[0], 8, 12), (cards[1], 4, 12), (cards[2], 12, 12)],
      stacked: cards,
    );
  }
}

/// Windows' Usual items: as many lines as fit beside Next trip, at least
/// two, then "N more items", and Add to ‹list› at the bottom. Next trip sets
/// the row's height, so however many usual items there are, neither card
/// stretches. Every line is one fixed height, so what fits is exact.
class _UsualFit extends StatelessWidget {
  const _UsualFit({
    required this.session,
    required this.source,
    required this.trip,
  });
  final PrototypeSession session;
  final GroceriesSource source;
  final GroceryList? trip;

  /// Shown even when Next trip is shorter, or the card is on its own.
  static const _least = 2;

  @override
  Widget build(BuildContext context) {
    final g = source;
    final c = CraftTheme.of(context);
    final painter = TextPainter(
      text: TextSpan(text: 'Ag', style: Theme.of(context).textTheme.bodyMedium),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final line = math
        .max(Space.compactRow, painter.height + Space.xs * 2)
        .ceilToDouble();
    painter.dispose();
    final total = g.usual.length;
    final least = math.min(_least, total);

    /// The lines, the hairlines between them, and the count of the rest.
    double heightOf(int shown) =>
        shown * line + math.max(0, shown - 1) + (shown < total ? line : 0);
    Widget lines(int shown) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (n, u) in g.usual.take(shown).indexed) ...[
          if (n > 0) Divider(height: 1, color: c.divider),
          SizedBox(
            height: line,
            child: _UsualLine(
              key: ValueKey('grocery-usual-line-${u.id}'),
              item: u,
            ),
          ),
        ],
        if (shown < total)
          SizedBox(
            height: line,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: CardLink(
                switch (total - shown) {
                  1 => '1 more item',
                  final more => '$more more items',
                },
                key: const ValueKey('grocery-usual-more'),
                onPressed: () => openUsualItems(context, session),
              ),
            ),
          ),
      ],
    );
    final list = trip;
    final add = list == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(top: Space.md),
            child: AppButton.secondary(
              'Add to ${list.name}',
              key: const ValueKey('grocery-usual-add'),
              expand: true,
              onPressed: () => openAddUsual(context, source: g, list: list),
            ),
          );
    return LayoutBuilder(
      builder: (context, box) {
        // Measured on its own first: the fewest lines. Then given the
        // row's height, it fills what's left under the header with lines.
        if (box.minHeight <= 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [lines(least), ?add],
          );
        }
        return SizedBox(
          height: box.minHeight,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, area) {
                    var shown = total;
                    while (shown > least &&
                        heightOf(shown) > area.maxHeight + Space.xxs) {
                      shown--;
                    }
                    return ClipRect(
                      child: OverflowBox(
                        alignment: AlignmentDirectional.topStart,
                        maxHeight: double.infinity,
                        child: lines(shown),
                      ),
                    );
                  },
                ),
              ),
              ?add,
            ],
          ),
        );
      },
    );
  }
}

/// One usual item on Windows' card: its name, and its amount at the end.
class _UsualLine extends StatelessWidget {
  const _UsualLine({super.key, required this.item});
  final ListItem item;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final amount = quantityWords(item.fields);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: Space.compactRow),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.xs),
        child: Row(
          children: [
            Expanded(
              child: Text(
                item.title,
                style: text.bodyMedium,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (amount.isNotEmpty) ...[
              const SizedBox(width: Space.sm),
              Text(amount, style: text.bodySmall?.copyWith(color: c.secondary)),
            ],
          ],
        ),
      ),
    );
  }
}

/// One open list on a phone's Groceries: its name, where and when, how far
/// through it is, and its ⋯. The card opens the list.
class GroceryListCard extends StatelessWidget {
  const GroceryListCard({
    super.key,
    required this.session,
    required this.source,
    required this.list,
  });
  final PrototypeSession session;
  final GroceriesSource source;
  final GroceryList list;
  @override
  Widget build(BuildContext context) {
    final l = list;
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final place = listPlace(l);
    final mine = source.checks.where((x) => x.conflict.listId == l.id).length;
    return SurfaceCard(
      key: ValueKey('grocery-card-${l.id}'),
      onTap: () => openGroceryList(context, session, l.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l.name, style: text.titleMedium),
                    if (place.isNotEmpty)
                      Text(
                        place,
                        style: text.bodySmall?.copyWith(color: c.secondary),
                      ),
                  ],
                ),
              ),
              listMenu(context, session, source, l),
            ],
          ),
          const SizedBox(height: Space.md),
          SegmentBar(done: l.inCart.length, total: l.items.length),
          const SizedBox(height: Space.xs),
          Text(
            _cartLine(session, l),
            style: text.bodySmall?.copyWith(color: c.secondary),
          ),
          if (mine > 0) ...[
            const SizedBox(height: Space.sm),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: StatusPill(
                mine == 1 ? '1 change to check' : '$mine changes to check',
                icon: Icons.sync_problem_outlined,
                tone: PillTone.warning,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A phone's Groceries (picked 23 November): New list and Usual items as a
/// card of rows on top (picked 24 November), then a card per open list,
/// which opens it as its own page, so Back comes here; then Done and
/// archived.
class _PhoneGroceries extends StatelessWidget {
  const _PhoneGroceries({required this.session, required this.source});
  final PrototypeSession session;
  final GroceriesSource source;

  @override
  Widget build(BuildContext context) {
    final g = source;
    final gap = SizedBox(height: Space.cardGapOf(context));
    final closed = g.lists.length - g.open.length;
    final usual = g.usual.length;
    final places = PlacesCard(
      key: const ValueKey('grocery-places'),
      places: [
        (
          key: const ValueKey('grocery-new-list-link'),
          icon: Icons.add_shopping_cart_outlined,
          title: 'New list',
          line: 'For your next trip, empty or from usual items',
          onTap: () => newGroceryList(context, session),
        ),
        (
          key: const ValueKey('grocery-usual-link'),
          icon: Icons.replay_outlined,
          title: 'Usual items',
          line: usual == 0
              ? 'What you buy every time'
              : '$usual ${usual == 1 ? 'item' : 'items'}',
          onTap: () => openUsualItems(context, session),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The Life tour's steps (1.0): Groceries' pages, the first list and
        // Done and archived.
        TourTarget(id: 'grocery-places', child: places),
        gap,
        if (g.open.isEmpty) ...[
          SurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                EmptyState(
                  key: const ValueKey('grocery-empty'),
                  icon: Icons.shopping_basket_outlined,
                  title: g.lists.isEmpty
                      ? 'No grocery lists yet'
                      : 'No list open',
                  message:
                      'Make a list with New list above, then tick '
                      'things off as you shop.',
                ),
              ],
            ),
          ),
        ] else ...[
          for (final (n, l) in g.open.indexed) ...[
            if (n > 0) gap,
            if (n == 0)
              TourTarget(
                id: 'grocery-list',
                child: GroceryListCard(session: session, source: g, list: l),
              )
            else
              GroceryListCard(session: session, source: g, list: l),
          ],
        ],
        if (closed > 0) ...[
          gap,
          TourTarget(
            id: 'grocery-closed-lists',
            child: OverviewCard(
              key: const ValueKey('grocery-closed-lists'),
              title: 'Done and archived',
              caption: '$closed ${closed == 1 ? 'list' : 'lists'}',
              child: YourListsTable(
                session: session,
                source: g,
                showOpen: false,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
