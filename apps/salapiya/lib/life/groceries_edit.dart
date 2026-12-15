import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show TextInputFormatter;

import '../design_system/cue.dart';
import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../lists/list_kinds.dart' show listValueOk;
import '../local/finance_domain.dart' show LocalRuleException;
import '../local/local_store.dart' show ListItem;
import '../prototype/scenarios.dart';
import 'groceries_data.dart';
import 'groceries_forms.dart';
import 'groceries_source.dart';

String _problem(Object e) => e is LocalRuleException
    ? e.message
    : 'That didn’t save. Your lists are unchanged.';

/// Several items chosen (a long press, or Select items): Edit each steps
/// through them in the item sheet; Aisle, Unit and Delete act on all of them.
class GrocerySelectionBar extends StatelessWidget {
  const GrocerySelectionBar({
    super.key,
    required this.session,
    required this.source,
    required this.list,
    required this.order,
  });
  final PrototypeSession session;
  final GroceriesSource source;
  final GroceryList list;

  /// The items in the order the list shows them.
  final List<ListItem> order;

  List<ListItem> get chosen => [
    for (final i in order)
      if (source.selected.contains(i.id)) i,
  ];

  Future<void> setAll(
    BuildContext context,
    Map<String, String> change,
    String done,
  ) async {
    final items = chosen;
    try {
      await source.saveMany(list, edits: {for (final i in items) i: change});
      if (context.mounted) groceriesToast(context, done);
    } catch (e) {
      if (context.mounted) groceriesToast(context, _problem(e));
    }
  }

  Future<void> delete(BuildContext context) async {
    final items = chosen;
    final n = items.length;
    final yes = await showAdaptiveModal<bool>(
      context,
      title: n == 1 ? 'Delete 1 item?' : 'Delete $n items?',
      body: Text(
        'They go from ${list.name}, on every device. Nothing logged from it '
        'changes.',
      ),
      primary: ModalAction(
        n == 1 ? 'Delete item' : 'Delete items',
        value: true,
        destructive: true,
      ),
    );
    if (yes != true) return;
    try {
      await source.saveMany(list, deletes: items);
      source.stopSelecting();
      // Deleted (0.9, §10): the rows shrink out.
      if (context.mounted) Cue.softDown(context);
      if (context.mounted) {
        groceriesToast(context, n == 1 ? '1 item deleted' : '$n items deleted');
      }
    } catch (e) {
      if (context.mounted) groceriesToast(context, _problem(e));
    }
  }

  Widget menu(
    String label,
    IconData icon,
    Key key,
    List<(String, String)> options,
    void Function(String value, String label) onPick,
  ) => AppMenuAnchor(
    useRootOverlay: true,
    alignmentOffset: const Offset(0, Space.xs),
    menuChildren: [
      for (final (value, name) in options)
        MenuItemButton(
          key: ValueKey('$key-$value'),
          onPressed: () => onPick(value, name),
          child: Text(name),
        ),
    ],
    builder: (context, controller, _) => _BarAction(
      label,
      key: key,
      icon: icon,
      onPressed: () =>
          controller.isOpen ? controller.close() : controller.open(),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final n = source.selected.length;
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final all = n == order.length;
    String many(String what) =>
        n == 1 ? '$what for 1 item' : '$what for $n items';
    return SurfaceCard(
      key: const ValueKey('grocery-selection-bar'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppIconButton(
                key: const ValueKey('grocery-stop-selecting'),
                icon: Icons.close,
                tooltip: 'Stop choosing',
                onPressed: source.stopSelecting,
              ),
              const SizedBox(width: Space.xs),
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Text('$n selected', style: text.titleSmall),
                ),
              ),
              CardLink(
                all ? 'Select none' : 'Select all',
                key: const ValueKey('grocery-select-all'),
                chevron: false,
                onPressed: () => all
                    ? source.startSelecting(list.id)
                    : {for (final i in order) i.id}
                          .difference(source.selected)
                          .forEach(source.toggleSelected),
              ),
            ],
          ),
          Divider(height: Space.lg, color: c.divider),
          Text(
            n == 0
                ? 'Choose the items to change.'
                : 'What do you want to change?',
            style: text.bodySmall?.copyWith(color: c.secondary),
          ),
          if (n > 0) ...[
            const SizedBox(height: Space.xs),
            // Four equal actions, each a small icon over its word, so they
            // stay on one line on any phone.
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _BarAction(
                    'Edit each',
                    key: const ValueKey('grocery-edit-each'),
                    icon: Icons.edit_outlined,
                    onPressed: () => openItemForm(
                      context,
                      session: session,
                      source: source,
                      list: list,
                      item: chosen.first,
                      steps: chosen,
                    ),
                  ),
                ),
                Expanded(
                  child: menu(
                    'Aisle',
                    Icons.category_outlined,
                    const ValueKey('grocery-set-aisle'),
                    groceryAisles,
                    (value, name) => setAll(context, {
                      'aisle': value,
                    }, '${many('Aisle set')}: $name'),
                  ),
                ),
                Expanded(
                  child: menu(
                    'Unit',
                    Icons.straighten,
                    const ValueKey('grocery-set-unit'),
                    groceryUnits,
                    (value, name) => setAll(context, {
                      'unit': value,
                    }, '${many('Unit set')}: $name'),
                  ),
                ),
                Expanded(
                  child: _BarAction(
                    'Delete',
                    key: const ValueKey('grocery-delete-selected'),
                    icon: Icons.delete_outline,
                    destructive: true,
                    onPressed: () => delete(context),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// One of the selection bar's actions: a small icon over its word, a quarter
/// of the bar wide. Delete is in the error color.
class _BarAction extends StatelessWidget {
  const _BarAction(
    this.label, {
    super.key,
    required this.icon,
    required this.onPressed,
    this.destructive = false,
  });
  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final bool destructive;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final (error, _) = c.tone(NoticeTone.error);
    return Semantics(
      container: true,
      button: true,
      label: label,
      onTap: onPressed,
      excludeSemantics: true,
      child: Pressable(
        onTap: onPressed,
        padding: const EdgeInsets.symmetric(
          horizontal: Space.xxs,
          vertical: Space.xs,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Space.target - Space.sm),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: Space.lg,
                color: destructive ? error : c.primary,
              ),
              const SizedBox(height: Space.xxs),
              Text(
                label,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelMedium
                    ?.copyWith(color: destructive ? error : c.text),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditRow {
  _EditRow(this.item)
    : name = TextEditingController(text: item?.fields['name'] ?? ''),
      amount = TextEditingController(text: item?.fields['amount'] ?? ''),
      unit = TextEditingController(text: item?.fields['unit'] ?? ''),
      price = TextEditingController(text: item?.fields['price'] ?? ''),
      notes = TextEditingController(text: item?.fields['notes'] ?? ''),
      aisle = item?.fields['aisle'] ?? '';
  final ListItem? item;
  final TextEditingController name, amount, unit, price, notes;
  String aisle;
  bool deleted = false;

  bool get blank =>
      item == null &&
      [name, amount, unit, price, notes].every((c) => c.text.trim().isEmpty);

  Map<String, String> get fields => {
    'name': cleanName(name.text),
    'amount': amount.text.trim(),
    'unit': unit.text.trim(),
    'aisle': aisle,
    'price': price.text.trim(),
    'notes': notes.text.trim(),
  };

  void dispose() {
    for (final c in [name, amount, unit, price, notes]) {
      c.dispose();
    }
  }
}

/// Edit items: the list as a table of fields, every item at once, with new
/// rows at the end. Nothing is written until Save changes; Cancel leaves
/// the list as it was. For a wide window (Windows); a phone chooses items
/// and steps through them instead.
class GroceryEditTable extends StatefulWidget {
  const GroceryEditTable({
    super.key,
    required this.source,
    required this.list,
    required this.order,
  });
  final GroceriesSource source;
  final GroceryList list;
  final List<ListItem> order;
  @override
  State<GroceryEditTable> createState() => _GroceryEditTableState();
}

class _GroceryEditTableState extends State<GroceryEditTable> {
  late final rows = [for (final i in widget.order) _EditRow(i), _EditRow(null)];
  List<String> problems = const [];
  bool busy = false;

  /// The columns' shares of the width, and the delete button's.
  static const _flex = [6, 2, 2, 4, 3, 5];
  static const _minWidth = Space.xxxl * 16;

  @override
  void dispose() {
    for (final r in rows) {
      r.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    final found = <String>[];
    final edits = <ListItem, Map<String, String>>{};
    final deletes = <ListItem>[];
    final adds = <Map<String, String>>[];
    for (final (n, r) in rows.indexed) {
      if (r.blank) continue;
      if (r.deleted) {
        if (r.item != null) deletes.add(r.item!);
        continue;
      }
      final f = r.fields;
      final where = 'Row ${n + 1}';
      if (f['name']!.isEmpty) found.add('$where: give it a name.');
      if (!listValueOk('name', f['name']!) && f['name']!.isNotEmpty) {
        found.add('$where: keep the name under 200 characters.');
      }
      if (f['amount']!.isNotEmpty && quantityMilli(f['amount']!) == null) {
        found.add('$where: an amount like 1.5, up to three decimals.');
      }
      if (!listValueOk('unit', f['unit']!)) {
        found.add('$where: a unit is a short word, like kg.');
      }
      if (f['price']!.isNotEmpty && priceCentavos(f['price']!) == null) {
        found.add('$where: a price like 95.50.');
      }
      r.item == null ? adds.add(f) : edits[r.item!] = f;
    }
    setState(() => problems = found);
    if (found.isNotEmpty) return;
    // The same name on two rows, from a new row or a rename: ask, since a
    // second one with other details can be meant.
    final names = [
      for (final r in rows) r.blank || r.deleted ? '' : r.fields['name']!,
    ];
    final touched = {
      for (final (n, r) in rows.indexed)
        if (r.item == null ||
            cleanName(r.fields['name']!).toLowerCase() !=
                cleanName(r.item!.title).toLowerCase())
          n,
    };
    final repeated = repeatedNames(names, touched: touched);
    if (repeated.isNotEmpty) {
      String rowWords(List<int> rows) => rows.length == 2
          ? 'rows ${rows[0]} and ${rows[1]}'
          : 'rows ${rows.take(rows.length - 1).join(', ')} and ${rows.last}';
      final yes = await showAdaptiveModal<bool>(
        context,
        title: repeated.length == 1
            ? '${repeated.keys.single} is on the list twice'
            : 'Some names are on the list twice',
        body: Column(
          key: const ValueKey('grocery-same-name-rows'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'The same name can be meant, like a dozen eggs and a tray. '
              'Save them anyway?',
            ),
            const SizedBox(height: Space.sm),
            for (final MapEntry(key: name, value: at) in repeated.entries)
              Text('$name: ${rowWords(at)}'),
          ],
        ),
        primary: const ModalAction('Save anyway', value: true),
        secondary: const ModalAction<bool>.cancel(label: 'Keep editing'),
      );
      if (yes != true || !mounted) return;
    }
    setState(() => busy = true);
    try {
      await widget.source.saveMany(
        widget.list,
        edits: edits,
        deletes: deletes,
        adds: adds,
      );
      widget.source.setEditing(null);
      if (mounted) groceriesToast(context, 'Changes saved');
    } catch (e) {
      widget.source.setEditing(null);
      if (mounted) {
        groceriesToast(context, 'Some changes didn’t save. ${_problem(e)}');
      }
    }
  }

  Widget cell(int column, Widget child) =>
      Expanded(flex: _flex[column], child: child);

  Widget field(
    _EditRow r,
    TextEditingController c,
    String label, {
    FieldInput? input,
    String? hint,
    String? prefix,
    Widget? suffix,
  }) {
    final spoken = r.name.text.trim().isEmpty
        ? '$label, new item'
        : '$label for ${r.name.text.trim()}';
    Widget box(TextInputFormatter? guard) => TextField(
      controller: c,
      enabled: !r.deleted,
      inputFormatters: guard == null ? null : [guard],
      keyboardType: input == null
          ? null
          : const TextInputType.numberWithOptions(decimal: true),
      onChanged: (_) {
        // Typing in the last row opens another under it.
        if (identical(r, rows.last) && !r.blank) {
          setState(() => rows.add(_EditRow(null)));
        }
      },
      decoration: InputDecoration(
        isDense: true,
        hintText: hint,
        prefixText: prefix,
        suffixIcon: suffix,
      ),
    );
    return Semantics(
      label: spoken,
      child: input == null
          ? box(null)
          : InputGuard(input: input, builder: (_, guard) => box(guard)),
    );
  }

  Widget unitMenu(_EditRow r) => AppMenuAnchor(
    useRootOverlay: true,
    menuChildren: [
      for (final (value, label) in groceryUnits)
        MenuItemButton(
          onPressed: () => setState(() => r.unit.text = value),
          child: Text(label),
        ),
    ],
    builder: (context, controller, _) => AppIconButton(
      icon: Icons.arrow_drop_down,
      tooltip: 'Choose a unit',
      onPressed: r.deleted
          ? null
          : () => controller.isOpen ? controller.close() : controller.open(),
    ),
  );

  Widget row(int n, _EditRow r) {
    return Padding(
      key: ValueKey('grocery-edit-row-$n'),
      padding: const EdgeInsets.only(bottom: Space.xs),
      child: Row(
        children: [
          cell(
            0,
            field(
              r,
              r.name,
              'Item',
              hint: n == rows.length - 1 ? 'New item' : null,
            ),
          ),
          const SizedBox(width: Space.sm),
          cell(1, field(r, r.amount, 'Amount', input: FieldInput.quantity)),
          const SizedBox(width: Space.sm),
          cell(2, field(r, r.unit, 'Unit', suffix: unitMenu(r))),
          const SizedBox(width: Space.sm),
          cell(
            3,
            Semantics(
              label: 'Aisle',
              child: DropdownButtonFormField<String>(
                initialValue: r.aisle.isEmpty ? null : r.aisle,
                isExpanded: true,
                isDense: true,
                style: Theme.of(context).textTheme.bodyLarge,
                decoration: const InputDecoration(isDense: true),
                hint: const Text('Other'),
                items: [
                  for (final (key, label) in groceryAisles)
                    DropdownMenuItem(value: key, child: Text(label)),
                ],
                onChanged: r.deleted
                    ? null
                    : (v) => setState(() => r.aisle = v ?? ''),
              ),
            ),
          ),
          const SizedBox(width: Space.sm),
          cell(
            4,
            field(r, r.price, 'Price', input: FieldInput.amount, prefix: '₱ '),
          ),
          const SizedBox(width: Space.sm),
          cell(5, field(r, r.notes, 'Note')),
          SizedBox.square(
            dimension: Space.target,
            child: r.item == null && r.blank
                ? null
                : AppIconButton(
                    icon: r.deleted ? Icons.undo : Icons.delete_outline,
                    tooltip: r.deleted
                        ? 'Keep ${r.name.text.trim()}'
                        : 'Delete ${r.name.text.trim()}',
                    variant: r.deleted
                        ? AppIconButtonVariant.standard
                        : AppIconButtonVariant.destructive,
                    onPressed: () => setState(() => r.deleted = !r.deleted),
                  ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final head = Theme.of(context).textTheme.labelMedium
        ?.copyWith(color: c.secondary);
    final table = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.only(bottom: Space.xs),
            child: Row(
              children: [
                for (final (i, label) in const [
                  'Item',
                  'Amount',
                  'Unit',
                  'Aisle',
                  'Price',
                  'Note',
                ].indexed) ...[
                  if (i > 0) const SizedBox(width: Space.sm),
                  cell(i, Text(label, style: head)),
                ],
                const SizedBox(width: Space.target),
              ],
            ),
          ),
        ),
        for (final (n, r) in rows.indexed) row(n, r),
      ],
    );
    return CompactForm(
      child: Column(
        key: const ValueKey('grocery-edit-table'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, box) {
              final wanted =
                  _minWidth * MediaQuery.textScalerOf(context).scale(1);
              return box.maxWidth >= wanted
                  ? table
                  : SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(width: wanted, child: table),
                    );
            },
          ),
          if (problems.isNotEmpty) ...[
            const SizedBox(height: Space.sm),
            InlineNotice(
              problems.join('\n'),
              title: 'Some rows need a look',
              tone: NoticeTone.error,
              live: true,
            ),
          ],
          const SizedBox(height: Space.md),
          OverflowBar(
            alignment: MainAxisAlignment.end,
            spacing: Space.sm,
            overflowSpacing: Space.sm,
            children: [
              AppButton.tertiary(
                'Cancel',
                key: const ValueKey('grocery-edit-cancel'),
                onPressed: busy ? null : () => widget.source.setEditing(null),
              ),
              AppButton(
                'Save changes',
                key: const ValueKey('grocery-edit-save'),
                busy: busy,
                onPressed: busy ? null : save,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Add items on a wide window: one row of empty fields under the table's own
/// column names. A name alone is enough (price memory fills what it knows);
/// the rest can be filled in the same row. Enter in any field, or Add, puts
/// it on the list and clears the row for the next. Narrower than the row,
/// [narrow] shows instead (the quick field and Add with details).
class GroceryAddRow extends StatefulWidget {
  const GroceryAddRow({
    super.key,
    required this.session,
    required this.source,
    required this.list,
    required this.narrow,
  });
  final PrototypeSession session;
  final GroceriesSource source;
  final GroceryList list;
  final Widget narrow;
  @override
  State<GroceryAddRow> createState() => _GroceryAddRowState();
}

class _GroceryAddRowState extends State<GroceryAddRow> {
  final row = _EditRow(null);
  final focus = FocusNode();
  List<String> problems = const [];
  String? added;
  bool busy = false;

  static const _flex = [6, 2, 2, 4, 3, 5];
  static const _minWidth = Space.xxxl * 16;

  @override
  void dispose() {
    row.dispose();
    focus.dispose();
    super.dispose();
  }

  Future<void> add() async {
    if (busy) return;
    final f = row.fields;
    final found = <String>[
      if (f['name']!.isEmpty) 'Give it a name.',
      if (f['name']!.isNotEmpty && !listValueOk('name', f['name']!))
        'Keep the name under 200 characters.',
      if (f['amount']!.isNotEmpty && quantityMilli(f['amount']!) == null)
        'An amount like 1.5, up to three decimals.',
      if (!listValueOk('unit', f['unit']!)) 'A unit is a short word, like kg.',
      if (f['price']!.isNotEmpty && priceCentavos(f['price']!) == null)
        'A price like 95.50.',
    ];
    setState(() {
      problems = found;
      added = null;
    });
    if (found.isNotEmpty) return;
    final g = widget.source;
    // Already on the list: ask, showing both (the same name can be meant).
    final ok = await confirmSameName(
      context,
      session: widget.session,
      items: g.list(widget.list.id)?.items ?? widget.list.items,
      fields: withMemory(
        itemFields('grocery', f),
        priceMemory(g.foods, f['name']!),
      ),
      where: sameNameWhere(widget.list),
    );
    if (!mounted) return;
    if (!ok) {
      focus.requestFocus();
      return;
    }
    setState(() => busy = true);
    try {
      final nameOnly = [
        'amount',
        'unit',
        'aisle',
        'price',
        'notes',
      ].every((k) => f[k]!.isEmpty);
      if (nameOnly) {
        await g.addItem(widget.list, f['name']!);
      } else {
        await g.saveItem(
          widget.list,
          null,
          withMemory(
            itemFields('grocery', f),
            priceMemory(g.foods, f['name']!),
          ),
        );
      }
      if (!mounted) return;
      setState(() {
        added = f['name'];
        for (final c in [
          row.name,
          row.amount,
          row.unit,
          row.price,
          row.notes,
        ]) {
          c.clear();
        }
        row.aisle = '';
      });
    } catch (e) {
      if (mounted) setState(() => problems = [_problem(e)]);
    } finally {
      if (mounted) setState(() => busy = false);
      focus.requestFocus();
    }
  }

  Widget cell(int column, Widget child) =>
      Expanded(flex: _flex[column], child: child);

  Widget field(
    TextEditingController c,
    String label, {
    FieldInput? input,
    String? hint,
    String? prefix,
    Widget? suffix,
    FocusNode? node,
    bool required = false,
  }) {
    Widget box(TextInputFormatter? guard) => TextField(
      key: ValueKey('grocery-add-row-$label'),
      controller: c,
      focusNode: node,
      inputFormatters: guard == null ? null : [guard],
      keyboardType: input == null
          ? null
          : const TextInputType.numberWithOptions(decimal: true),
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => add(),
      decoration: InputDecoration(
        isDense: true,
        hintText: hint,
        prefixText: prefix,
        suffixIcon: suffix,
      ),
    );
    return Semantics(
      label: required
          ? '$label of the new item, required'
          : '$label of the new item',
      child: input == null
          ? box(null)
          : InputGuard(input: input, builder: (_, guard) => box(guard)),
    );
  }

  Widget unitMenu() => AppMenuAnchor(
    useRootOverlay: true,
    menuChildren: [
      for (final (value, label) in groceryUnits)
        MenuItemButton(
          onPressed: () => setState(() => row.unit.text = value),
          child: Text(label),
        ),
    ],
    builder: (context, controller, _) => AppIconButton(
      icon: Icons.arrow_drop_down,
      tooltip: 'Choose a unit',
      onPressed: () =>
          controller.isOpen ? controller.close() : controller.open(),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final head = text.labelMedium?.copyWith(color: c.secondary);
    const addButton = SizedBox(width: Space.xxxl * 2);
    return LayoutBuilder(
      builder: (context, box) {
        final wanted = _minWidth * MediaQuery.textScalerOf(context).scale(1);
        if (box.maxWidth < wanted) return widget.narrow;
        return CompactForm(
          child: Column(
            key: const ValueKey('grocery-add-row'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ExcludeSemantics(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: Space.xs),
                  child: Row(
                    children: [
                      // The name is the only field it needs: "Item *", the
                      // form's required mark (§5), the rest optional.
                      cell(
                        0,
                        Text.rich(
                          TextSpan(
                            text: 'Item',
                            children: [
                              TextSpan(
                                text: ' *',
                                style: head?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          style: head,
                        ),
                      ),
                      for (final (i, label) in const [
                        'Amount',
                        'Unit',
                        'Aisle',
                        'Price',
                        'Note',
                      ].indexed) ...[
                        const SizedBox(width: Space.sm),
                        cell(i + 1, Text(label, style: head)),
                      ],
                      const SizedBox(width: Space.sm),
                      addButton,
                    ],
                  ),
                ),
              ),
              Row(
                children: [
                  cell(
                    0,
                    field(
                      row.name,
                      'Name',
                      hint: 'Example: eggs',
                      node: focus,
                      required: true,
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  cell(
                    1,
                    field(row.amount, 'Amount', input: FieldInput.quantity),
                  ),
                  const SizedBox(width: Space.sm),
                  cell(2, field(row.unit, 'Unit', suffix: unitMenu())),
                  const SizedBox(width: Space.sm),
                  cell(
                    3,
                    Semantics(
                      label: 'Aisle of the new item',
                      child: DropdownButtonFormField<String>(
                        // A fresh field once the row clears.
                        key: ValueKey('grocery-add-aisle-${added ?? ''}'),
                        initialValue: row.aisle.isEmpty ? null : row.aisle,
                        isExpanded: true,
                        isDense: true,
                        // The text fields' size and height (CompactForm).
                        style: text.bodyLarge,
                        decoration: const InputDecoration(isDense: true),
                        hint: const Text('Other'),
                        items: [
                          for (final (key, label) in groceryAisles)
                            DropdownMenuItem(value: key, child: Text(label)),
                        ],
                        onChanged: (v) => setState(() => row.aisle = v ?? ''),
                      ),
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  cell(
                    4,
                    field(
                      row.price,
                      'Price',
                      input: FieldInput.amount,
                      prefix: '₱ ',
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  cell(5, field(row.notes, 'Note')),
                  const SizedBox(width: Space.sm),
                  SizedBox(
                    width: Space.xxxl * 2,
                    child: AppButton(
                      'Add',
                      key: const ValueKey('grocery-add-row-add'),
                      expand: true,
                      busy: busy,
                      onPressed: busy ? null : add,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Space.xs),
              if (problems.isNotEmpty)
                InlineNotice(
                  problems.join('\n'),
                  tone: NoticeTone.error,
                  live: true,
                )
              else
                Semantics(
                  liveRegion: true,
                  child: Text(
                    added == null
                        ? '* Required. A name is enough. A price is per kg '
                              'for g, per L for ml, else per unit.'
                        : '$added is on the list.',
                    style: text.bodySmall?.copyWith(color: c.secondary),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _ListRow {
  _ListRow(this.list)
    : name = TextEditingController(text: list.name),
      store = TextEditingController(text: list.store),
      notes = TextEditingController(text: list.notes),
      shown = TextEditingController(text: _shown(list.date)),
      date = list.date;
  final GroceryList list;

  /// [shown] is the date's words in its read-only field.
  final TextEditingController name, store, notes, shown;
  String date;

  static String _shown(String date) => switch (DateTime.tryParse(date)) {
    final d? when date.isNotEmpty => DateField.format(d),
    _ => '',
  };

  void setDate(String value) {
    date = value;
    shown.text = _shown(value);
  }

  void dispose() {
    for (final c in [name, store, notes, shown]) {
      c.dispose();
    }
  }
}

/// Edit lists (picked 23 November; a wide window): Your lists' open lists as
/// a table of fields, every list at once: Name, Store, Date and Notes, the
/// same as each list's Edit list. Nothing is written until Save changes,
/// which checks every row first and names the rows to fix; Cancel leaves
/// the lists as they were. Done and archived lists aren't in it: they keep
/// what they were, as their own menus do.
class GroceryListsEditTable extends StatefulWidget {
  const GroceryListsEditTable({
    super.key,
    required this.source,
    required this.lists,
  });
  final GroceriesSource source;
  final List<GroceryList> lists;
  @override
  State<GroceryListsEditTable> createState() => _GroceryListsEditTableState();
}

class _GroceryListsEditTableState extends State<GroceryListsEditTable> {
  late final rows = [for (final l in widget.lists) _ListRow(l)];
  List<String> problems = const [];
  bool busy = false;

  /// The columns' shares of the width: Name, Store, Date, Notes.
  static const _flex = [5, 4, 3, 6];
  static const _minWidth = Space.xxxl * 12;

  @override
  void dispose() {
    for (final r in rows) {
      r.dispose();
    }
    super.dispose();
  }

  static String _day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  Future<void> pickDate(_ListRow r) async {
    final was = r.date.isEmpty ? null : DateTime.tryParse(r.date);
    final picked = await showDatePicker(
      context: context,
      initialDate: was ?? DateUtils.dateOnly(DateTime.now()),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      initialEntryMode: DatePickerEntryMode.calendarOnly,
      helpText: 'Date for ${cleanName(r.name.text)}',
      confirmText: 'Choose date',
      cancelText: 'Cancel',
    );
    if (picked != null && mounted) setState(() => r.setDate(_day(picked)));
  }

  Future<void> save() async {
    final found = <String>[];
    final edits =
        <
          GroceryList,
          ({String name, String store, String date, String notes})
        >{};
    for (final (n, r) in rows.indexed) {
      final name = cleanName(r.name.text), store = r.store.text.trim();
      final where = 'Row ${n + 1}';
      if (name.isEmpty) found.add('$where: give the list a name.');
      if (name.isNotEmpty && !listValueOk('name', name)) {
        found.add('$where: keep the name under 200 characters.');
      }
      if (!listValueOk('label', store)) {
        found.add('$where: keep the store under 200 characters.');
      }
      if (!listDateOk(r.date)) found.add('$where: choose the date again.');
      edits[r.list] = (
        name: name,
        store: store,
        date: r.date,
        notes: r.notes.text.trim(),
      );
    }
    setState(() => problems = found);
    if (found.isNotEmpty) return;
    setState(() => busy = true);
    try {
      await widget.source.editLists(edits);
      widget.source.setEditingLists(false);
      if (mounted) groceriesToast(context, 'Changes saved');
    } catch (e) {
      widget.source.setEditingLists(false);
      if (mounted) {
        groceriesToast(context, 'Some changes didn’t save. ${_problem(e)}');
      }
    }
  }

  Widget cell(int column, Widget child) =>
      Expanded(flex: _flex[column], child: child);

  Widget field(
    _ListRow r,
    TextEditingController c,
    String label, {
    bool required = false,
  }) {
    final who = cleanName(r.list.name);
    return Semantics(
      label: required ? '$label for $who, required' : '$label for $who',
      child: TextField(
        controller: c,
        enabled: !busy,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(isDense: true),
      ),
    );
  }

  /// The date as a field that opens the calendar; × clears it.
  Widget dateCell(_ListRow r) {
    final picked = r.date.isEmpty ? null : DateTime.tryParse(r.date);
    // The field reads its own words; the label says whose date it is.
    return Semantics(
      label: 'Date for ${cleanName(r.list.name)}',
      child: TextField(
        key: ValueKey('grocery-edit-list-date-${r.list.id}'),
        controller: r.shown,
        readOnly: true,
        enabled: !busy,
        onTap: () => pickDate(r),
        decoration: InputDecoration(
          isDense: true,
          hintText: 'No date',
          suffixIcon: picked == null
              ? AppIconButton(
                  icon: Icons.calendar_today_outlined,
                  tooltip: 'Choose a date',
                  onPressed: () => pickDate(r),
                )
              : AppIconButton(
                  icon: Icons.close,
                  tooltip: 'Clear the date',
                  onPressed: () => setState(() => r.setDate('')),
                ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final head = Theme.of(context).textTheme.labelMedium
        ?.copyWith(color: c.secondary);
    final table = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.only(bottom: Space.xs),
            child: Row(
              children: [
                cell(
                  0,
                  Text.rich(
                    TextSpan(
                      text: 'List',
                      children: [
                        TextSpan(
                          text: ' *',
                          style: head?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    style: head,
                  ),
                ),
                for (final (i, label) in const [
                  'Store',
                  'Date',
                  'Notes',
                ].indexed) ...[
                  const SizedBox(width: Space.sm),
                  cell(i + 1, Text(label, style: head)),
                ],
              ],
            ),
          ),
        ),
        for (final r in rows)
          Padding(
            key: ValueKey('grocery-edit-list-${r.list.id}'),
            padding: const EdgeInsets.only(bottom: Space.xs),
            child: Row(
              children: [
                cell(0, field(r, r.name, 'Name', required: true)),
                const SizedBox(width: Space.sm),
                cell(1, field(r, r.store, 'Store')),
                const SizedBox(width: Space.sm),
                cell(2, dateCell(r)),
                const SizedBox(width: Space.sm),
                cell(3, field(r, r.notes, 'Notes')),
              ],
            ),
          ),
      ],
    );
    return CompactForm(
      child: Column(
        key: const ValueKey('grocery-edit-lists-table'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, box) {
              final wanted =
                  _minWidth * MediaQuery.textScalerOf(context).scale(1);
              return box.maxWidth >= wanted
                  ? table
                  : SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(width: wanted, child: table),
                    );
            },
          ),
          if (problems.isNotEmpty) ...[
            const SizedBox(height: Space.sm),
            InlineNotice(
              problems.join('\n'),
              title: 'Some rows need a look',
              tone: NoticeTone.error,
              live: true,
            ),
          ],
          const SizedBox(height: Space.md),
          OverflowBar(
            alignment: MainAxisAlignment.end,
            spacing: Space.sm,
            overflowSpacing: Space.sm,
            children: [
              AppButton.tertiary(
                'Cancel',
                key: const ValueKey('grocery-edit-lists-cancel'),
                onPressed: busy
                    ? null
                    : () => widget.source.setEditingLists(false),
              ),
              AppButton(
                'Save changes',
                key: const ValueKey('grocery-edit-lists-save'),
                busy: busy,
                onPressed: busy ? null : save,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
