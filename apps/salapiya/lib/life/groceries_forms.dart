import 'dart:async';

import 'package:flutter/material.dart';

import '../app/demo_routes.dart';
import '../app/getting_started.dart' show needAccount;
import '../app/overview_cards.dart' show civilLabel;
import '../app/tour_sample.dart' show TourSample;
import '../design_system/cue.dart';
import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../features/finance/contracts/financial_models.dart'
    show FinancialAction;
import '../finance/money_details.dart' show openMoneyRecord;
import '../finance/money_editor.dart';
import '../lists/list_kinds.dart' show listValueOk;
import '../local/finance_domain.dart' show LocalRuleException, civilToday;
import '../local/local_finance_controller.dart';
import '../local/local_store.dart' show ListItem;
import '../prototype/scenarios.dart';
import 'groceries_data.dart';
import 'life_formulas.dart';
import 'groceries_source.dart';
import 'meals_source.dart' show mealsOf;

/// "1.5 kg", "10 pc", or nothing.
String quantityWords(Map<String, String> f) => [
  if ((f['amount'] ?? '').isNotEmpty) f['amount']!,
  if ((f['unit'] ?? '').isNotEmpty) f['unit']!,
].join(' ');

/// A line's estimate as a row shows it: exact when it ends in centavos,
/// "about" when it had to round. Null without a price.
String? lineWords(PrototypeSession s, Map<String, String> f) {
  final line = lineEstimate(f);
  if (line == null) return null;
  final e = Estimate(line, lines: 1);
  if (TourSample.hides(s)) return 'Amount hidden';
  final words = TourSample.amount(s, e.centavos);
  return e.rounded ? 'about $words' : words;
}

/// A list's or a cart's estimate: "about ₱2,340.00".
String estimateWords(PrototypeSession s, Estimate e) =>
    TourSample.hides(s)
    ? 'Amount hidden'
    : 'about ${TourSample.amount(s, e.centavos)}';

/// How it's worked out for a list's Estimate and In the cart (14.5), with
/// its first priced item as the example. [seeAll] opens the list.
void showGroceryFormulas(
  BuildContext context,
  PrototypeSession s,
  GroceryList l, {
  required String title,
  VoidCallback? seeAll,
}) => showFormulas(
  context,
  title: title,
  hidden: TourSample.hides(s),
  seeAll: seeAll,
  lines: groceryLinesOf(s, l),
);

/// A list's Estimate and In the cart, with its first priced item.
List<FormulaLine> groceryLinesOf(PrototypeSession s, GroceryList l) {
  final priced = l.items
      .where((i) => lineEstimate(i.fields) != null)
      .firstOrNull;
  (String, String, BigInt)? example;
  if (priced != null) {
    final f = priced.fields;
    final amount = (f['amount'] ?? '').isEmpty ? '1' : f['amount']!;
    final unit = (f['unit'] ?? '').isEmpty ? '' : ' ${f['unit']}';
    example = (
      priced.title,
      '$amount$unit × ${TourSample.amount(s, priceCentavos(f['price']!)!)} ${perWords(f['unit'] ?? '')}',
      Estimate(lineEstimate(f)!).centavos,
    );
  }
  return groceryFormulas(
    (v) => TourSample.amount(s, v),
    estimate: l.estimate,
    cart: l.cart,
    example: example,
  );
}

/// "₱180.00 per kg": an item's price as it was given.
String? priceWords(PrototypeSession s, Map<String, String> f) {
  final c = priceCentavos(f['price'] ?? '');
  if (c == null) return null;
  return TourSample.hides(s)
      ? 'Amount hidden'
      : '${TourSample.amount(s, c)} ${perWords(f['unit'] ?? '')}';
}

/// "SM · Sat, 21 Nov": where and when, whichever the list has.
String listPlace(GroceryList l) => [
  if (l.store.isNotEmpty) l.store,
  if (l.date.isNotEmpty) civilLabel(l.date),
].join(' · ');

/// The expense a trip was logged as, read from the money records: its
/// current amount (a correction shows), or "reversed". Null when the trip
/// isn't logged; the record id to open, when it's here.
({String words, String? open})? loggedWords(PrototypeSession s, GroceryList l) {
  if (l.logged.isEmpty) return null;
  final finance = s.finance;
  if (finance is! LocalFinancialController) {
    return (words: 'Logged', open: null);
  }
  final snapshot = finance.snapshot;
  final now = snapshot.current.where((r) => r.actionId == l.logged).lastOrNull;
  if (now != null) {
    return (
      words: s.hideAmounts
          ? 'Logged · Amount hidden'
          : 'Logged · ${s.amount(now.amount.abs())}',
      open: now.id,
    );
  }
  final any = snapshot.revisions
      .where((r) => r.actionId == l.logged)
      .lastOrNull;
  return (words: any == null ? 'Logged' : 'Logged · reversed', open: any?.id);
}

void groceriesToast(BuildContext context, String message) =>
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));

String _problem(Object e) => e is LocalRuleException
    ? e.message
    : 'That didn’t save. Your lists are unchanged.';

// Same name.

/// One item's details as the same-name check names them: "1 dozen · ₱95.00
/// each · Dairy and eggs · Brown", or that it's only a name.
String _detailsOf(
  PrototypeSession s,
  Map<String, String> f, {
  bool inCart = false,
}) {
  final words = detailLine([
    if (quantityWords(f).isNotEmpty) quantityWords(f),
    ?priceWords(s, f),
    if ((f['aisle'] ?? '').isNotEmpty) aisleLabel(f['aisle']!),
    if ((f['notes'] ?? '').isNotEmpty) f['notes']!,
    if (inCart) 'In the cart',
  ]);
  return words.isEmpty ? 'Only the name' : words;
}

/// Before an item is added to [where] (or renamed, with [except] its id)
/// when [items] already has one by that name, ignoring case and spaces: a
/// warning that shows what's there beside what's being added, since the
/// same name with other details can be meant (a dozen eggs and a tray).
/// True to go ahead, without asking when nothing has the name.
Future<bool> confirmSameName(
  BuildContext context, {
  required PrototypeSession session,
  required Iterable<ListItem> items,
  required Map<String, String> fields,
  required String where,
  String? except,
}) async {
  final same = itemsNamed(items, fields['name'] ?? '', except: except);
  if (same.isEmpty) return true;
  final name = cleanName(fields['name']!);
  final editing = except != null;
  final alike = same.any((i) => sameDetails(i.fields, fields));
  Widget fact(BuildContext context, String label, String value) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: Space.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            label,
            style: text.labelMedium?.copyWith(
              color: CraftTheme.of(context).secondary,
            ),
          ),
          Text(value, style: text.bodyMedium),
        ],
      ),
    );
  }

  final yes = await showAdaptiveModal<bool>(
    context,
    title: '$name is already $where',
    body: Builder(
      builder: (context) => Column(
        key: const ValueKey('grocery-same-name'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            alike
                ? 'One with the same details is already there. '
                      '${editing ? 'Save this one too?' : 'Add it again?'}'
                : 'The name is the same, the details aren’t. '
                      '${editing ? 'Keep both?' : 'Add it as another item?'}',
          ),
          for (final i in same)
            fact(
              context,
              'Already there',
              _detailsOf(session, i.fields, inCart: i.done),
            ),
          fact(
            context,
            editing ? 'This one' : 'Adding',
            _detailsOf(session, fields),
          ),
        ],
      ),
    ),
    primary: ModalAction(editing ? 'Save anyway' : 'Add anyway', value: true),
    secondary: ModalAction<bool>.cancel(
      label: editing ? 'Go back' : 'Don’t add',
    ),
  );
  return yes == true;
}

/// "on Weekly groceries", or "in Usual items": where the check says it is.
String sameNameWhere(GroceryList? list) =>
    list == null ? 'in Usual items' : 'on ${list.name}';

// Item form: name first, the rest under More details.

/// Opens an item of a grocery list or of Usual items. With [steps] (the
/// list in the order shown, or a selection) the sheet has Previous and Save
/// and next, so I can go down the list without closing it. A price given is
/// remembered with the list's store (price memory).
Future<void> openItemForm(
  BuildContext context, {
  required PrototypeSession session,
  required GroceriesSource source,
  GroceryList? list,
  required ListItem item,
  List<ListItem> steps = const [],
}) async {
  var ids = [for (final s in steps) s.id];
  if (!ids.contains(item.id)) ids = [item.id];
  var i = ids.indexOf(item.id);
  ListItem? fresh(String id) => list == null
      ? source.usual.where((u) => u.id == id).firstOrNull
      : source.list(list.id)?.items.where((x) => x.id == id).firstOrNull;
  while (context.mounted && i >= 0 && i < ids.length) {
    final now = fresh(ids[i]);
    if (now == null) {
      ids.removeAt(i);
      continue;
    }
    final step = await _editItem(
      context,
      session: session,
      source: source,
      list: list,
      item: now,
      place: ids.length > 1 ? (i, ids.length) : null,
    );
    switch (step) {
      case 'next':
        i++;
      case 'previous':
        i--;
      case 'delete':
        // The next item takes its place.
        ids.removeAt(i);
        if (ids.length < 2) return;
      default:
        return;
    }
  }
}

Future<String?> _editItem(
  BuildContext context, {
  required PrototypeSession session,
  required GroceriesSource source,
  required GroceryList? list,
  required ListItem item,
  required (int, int)? place,
}) async {
  final key = GlobalKey<_ItemFormState>();
  final usual = list == null;
  Future<bool> save() async {
    final fields = key.currentState?.values();
    if (fields == null) return false;
    // A new name that another item already has asks first.
    final renamed =
        cleanName(fields['name'] ?? '').toLowerCase() !=
        cleanName(item.title).toLowerCase();
    if (renamed &&
        !await confirmSameName(
          context,
          session: session,
          items: list == null
              ? source.usual
              : source.list(list.id)?.items ?? const <ListItem>[],
          fields: fields,
          where: sameNameWhere(list),
          except: item.id,
        )) {
      return false;
    }
    try {
      if (usual) {
        await source.saveUsual(item, fields);
      } else {
        await source.saveItem(list, item, fields);
      }
      return true;
    } catch (e) {
      key.currentState?.fail(_problem(e));
      return false;
    }
  }

  final step = await showAdaptiveModal<String>(
    context,
    title: [
      usual ? 'Edit usual item' : 'Edit item',
      if (place != null) '${place.$1 + 1} of ${place.$2}',
    ].join(' · '),
    purpose: ModalPurpose.choice,
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CompactForm(
          child: _ItemForm(
            key: key,
            session: session,
            source: source,
            item: item,
            store: list?.store ?? '',
          ),
        ),
        if (place != null) ...[
          const SizedBox(height: Space.lg),
          Builder(
            builder: (context) => Row(
              children: [
                Expanded(
                  child: AppButton.secondary(
                    '‹ Previous',
                    key: const ValueKey('grocery-item-previous'),
                    expand: true,
                    onPressed: place.$1 == 0
                        ? null
                        : () async {
                            if (await save() && context.mounted) {
                              Navigator.of(context).pop('previous');
                            }
                          },
                  ),
                ),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: AppButton.secondary(
                    'Save and next ›',
                    key: const ValueKey('grocery-item-next'),
                    expand: true,
                    onPressed: place.$1 == place.$2 - 1
                        ? null
                        : () async {
                            if (await save() && context.mounted) {
                              Navigator.of(context).pop('next');
                            }
                          },
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    ),
    primary: ModalAction('Save item', value: 'save', onPressed: save),
    // As big as Save item and Cancel, beside them.
    extra: const ModalAction('Delete item', value: 'delete', destructive: true),
  );
  if (step == 'delete' && context.mounted) {
    try {
      if (usual) {
        await source.deleteUsual(item);
      } else {
        await source.deleteItem(item);
      }
      // Deleted (0.9, §10).
      if (context.mounted) Cue.softDown(context);
      if (context.mounted) groceriesToast(context, '${item.title} deleted');
    } catch (e) {
      if (context.mounted) groceriesToast(context, _problem(e));
      return null;
    }
  }
  return step;
}

/// Add with details: the whole item form at once, starting from what was
/// typed in the quick field. Add another saves it and clears the form for
/// the next; Add item saves and closes. [list] null adds to Usual items.
Future<void> openAddWithDetails(
  BuildContext context, {
  required PrototypeSession session,
  required GroceriesSource source,
  GroceryList? list,
  String name = '',
}) async {
  final key = GlobalKey<_ItemFormState>();
  Future<String?> add() async {
    final fields = key.currentState?.values();
    if (fields == null) return null;
    // Read afresh: Add another may have added one a moment ago.
    if (!context.mounted ||
        !await confirmSameName(
          context,
          session: session,
          items: list == null
              ? source.usual
              : source.list(list.id)?.items ?? const <ListItem>[],
          fields: fields,
          where: sameNameWhere(list),
        )) {
      return null;
    }
    try {
      if (list == null) {
        await source.saveUsual(null, fields);
      } else {
        await source.saveItem(list, null, fields);
      }
      return fields['name'];
    } catch (e) {
      key.currentState?.fail(_problem(e));
      return null;
    }
  }

  await showAdaptiveModal<void>(
    context,
    title: list == null ? 'Add a usual item' : 'Add an item',
    purpose: ModalPurpose.choice,
    body: CompactForm(
      child: _ItemForm(
        key: key,
        session: session,
        source: source,
        item: null,
        name: name,
        store: list?.store ?? '',
      ),
    ),
    primary: ModalAction(
      'Add item',
      onPressed: () async => await add() != null,
    ),
    secondary: ModalAction(
      'Add another',
      onPressed: () async {
        final added = await add();
        if (added != null) key.currentState?.reset(added);
        return false;
      },
    ),
    extra: const ModalAction<void>.cancel(),
  );
}

class _ItemForm extends StatefulWidget {
  const _ItemForm({
    super.key,
    required this.session,
    required this.source,
    required this.item,
    required this.store,
    this.name = '',
  });
  final PrototypeSession session;
  final GroceriesSource source;
  final ListItem? item;
  final String store;

  /// A new item's name, from the quick field.
  final String name;
  @override
  State<_ItemForm> createState() => _ItemFormState();
}

class _ItemFormState extends State<_ItemForm> {
  late final f = widget.item?.fields ?? const <String, String>{};
  late final name = TextEditingController(text: f['name'] ?? widget.name);
  final nameFocus = FocusNode();

  /// The last item Add another saved, said above the form.
  String? added;
  late final amount = TextEditingController(text: f['amount'] ?? '');
  late final unit = TextEditingController(text: f['unit'] ?? '');
  late final price = TextEditingController(text: f['price'] ?? '');
  late final notes = TextEditingController(text: f['notes'] ?? '');
  late String aisle = f['aisle'] ?? '';
  String? nameError, amountError, unitError, priceError, problem;

  @override
  void dispose() {
    for (final c in [name, amount, unit, price, notes]) {
      c.dispose();
    }
    nameFocus.dispose();
    super.dispose();
  }

  void fail(String message) => setState(() => problem = message);

  /// Empty again for the next item, after Add another.
  void reset(String saved) {
    setState(() {
      for (final c in [name, amount, unit, price, notes]) {
        c.clear();
      }
      aisle = '';
      added = saved;
      problem = null;
    });
    nameFocus.requestFocus();
  }

  /// The fields, or null with the errors on their fields.
  Map<String, String>? values() {
    final n = cleanName(name.text);
    final a = amount.text.trim(), u = unit.text.trim(), p = price.text.trim();
    setState(() {
      problem = null;
      nameError = n.isEmpty
          ? 'Give it a name.'
          : listValueOk('name', n)
          ? null
          : 'Keep it under 200 characters.';
      amountError = a.isEmpty || quantityMilli(a) != null
          ? null
          : 'An amount like 1.5, up to three decimals.';
      unitError = listValueOk('unit', u) ? null : 'A short word, like kg.';
      priceError = p.isEmpty || priceCentavos(p) != null
          ? null
          : 'A price like 95.50.';
    });
    if (nameError != null ||
        amountError != null ||
        unitError != null ||
        priceError != null) {
      return null;
    }
    return {
      'name': n,
      'amount': a,
      'unit': u,
      'aisle': aisle,
      'price': p,
      'notes': notes.text.trim(),
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final memory = priceMemory(widget.source.foods, name.text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (problem != null) ...[
          InlineNotice(problem!, tone: NoticeTone.error, live: true),
          SizedBox(height: CompactForm.fieldGap(context)),
        ] else if (added != null) ...[
          InlineNotice(
            '$added is on the list. Add the next one.',
            tone: NoticeTone.success,
            live: true,
          ),
          SizedBox(height: CompactForm.fieldGap(context)),
        ],
        HelpTextField(
          helper: 'What to buy.',
          key: const ValueKey('grocery-item-name'),
          label: 'Name',
          required: true,
          controller: name,
          focusNode: nameFocus,
          errorText: nameError,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => setState(() {}),
        ),
        // Meals' Add ingredients: the plan this item came from.
        if (mealsOf(widget.session).plan(f['from'] ?? '')?.name ??
                mealsOf(widget.session).dish(f['from'] ?? '')?.name
            case final from?)
          Padding(
            padding: const EdgeInsets.only(top: Space.xs),
            child: Text(
              'Added from $from',
              key: const ValueKey('grocery-item-from'),
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: c.secondary),
            ),
          ),
        // Opening an item shows all of it; More details folds it away.
        FormMoreDetails(
          open: true,
          children: [
            SizedBox(height: CompactForm.fieldGap(context)),
            QuantityField(
              amount: amount,
              unit: unit,
              units: groceryUnits,
              errorText: amountError,
              unitError: unitError,
              onChanged: () => setState(() {}),
            ),
            SizedBox(height: CompactForm.fieldGap(context)),
            OptionPicker<String>(
              key: const ValueKey('grocery-item-aisle'),
              label: 'Aisle',
              style: PickerStyle.dropdown,
              hintText: 'Other',
              options: [
                for (final (key, label) in groceryAisles)
                  PickerOption(value: key, label: label),
              ],
              value: aisle.isEmpty ? null : aisle,
              onChanged: (v) => setState(() => aisle = v),
            ),
            SizedBox(height: CompactForm.fieldGap(context)),
            HelpTextField(
              key: const ValueKey('grocery-item-price'),
              label: priceLabel(unit.text.trim()),
              amount: true,
              controller: price,
              errorText: priceError,
              helper: memory == null || widget.session.hideAmounts
                  ? 'An estimate. Nothing is logged from it.'
                  : [
                      'Last time ${widget.session.amount(priceCentavos(memory.price)!)} '
                          '${perWords(memory.unit)}',
                      if (memory.store.isNotEmpty) memory.store,
                    ].join(' · '),
              onChanged: (_) => setState(() {}),
            ),
            if (lineWords(widget.session, {
                  'amount': amount.text.trim(),
                  'unit': unit.text.trim(),
                  'price': price.text.trim(),
                })
                case final line? when amount.text.trim().isNotEmpty) ...[
              const SizedBox(height: Space.xs),
              Text(
                'This line: $line',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: c.secondary),
              ),
            ],
            SizedBox(height: CompactForm.fieldGap(context)),
            HelpTextField(
              helper: 'Optional. A brand or size, say.',
              key: const ValueKey('grocery-item-notes'),
              label: 'Note',
              controller: notes,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
            ),
          ],
        ),
      ],
    );
  }
}

// New list and Edit list.

/// New list (Start with: nothing, usual items, a past list) or Edit list.
/// The list's id, once saved.
Future<String?> openListForm(
  BuildContext context, {
  required GroceriesSource source,
  GroceryList? list,
}) async {
  final key = GlobalKey<_ListFormState>();
  String? made;
  await showAdaptiveModal<String>(
    context,
    title: list == null ? 'New list' : 'Edit list',
    purpose: ModalPurpose.choice,
    body: CompactForm(
      child: _ListForm(key: key, source: source, list: list),
    ),
    primary: ModalAction(
      list == null ? 'Make list' : 'Save list',
      value: 'save',
      onPressed: () async {
        final state = key.currentState;
        final v = state?.values();
        if (state == null || v == null) return false;
        try {
          if (list == null) {
            made = await source.newList(
              name: v.name,
              store: v.store,
              date: v.date,
              startWith: state.start,
              past: state.past,
            );
          } else {
            await source.editList(
              list,
              name: v.name,
              store: v.store,
              date: v.date,
              notes: v.notes,
            );
            made = list.id;
          }
          return true;
        } catch (e) {
          state.fail(_problem(e));
          return false;
        }
      },
    ),
  );
  return made;
}

class _ListForm extends StatefulWidget {
  const _ListForm({super.key, required this.source, required this.list});
  final GroceriesSource source;
  final GroceryList? list;
  @override
  State<_ListForm> createState() => _ListFormState();
}

class _ListFormState extends State<_ListForm> {
  late final l = widget.list;
  late final name = TextEditingController(text: l?.name ?? '');
  late final store = TextEditingController(text: l?.store ?? '');
  late final notes = TextEditingController(text: l?.notes ?? '');
  late String date = l?.date ?? '';
  late StartWith start = widget.source.usual.isEmpty
      ? StartWith.nothing
      : StartWith.usual;
  late GroceryList? past = pastLists.firstOrNull;
  String? nameError, storeError, problem;

  List<GroceryList> get pastLists => [
    ...widget.source.done,
    ...widget.source.open,
  ];

  @override
  void dispose() {
    name.dispose();
    store.dispose();
    notes.dispose();
    super.dispose();
  }

  void fail(String message) => setState(() => problem = message);

  ({String name, String store, String date, String notes})? values() {
    final n = cleanName(name.text), s = store.text.trim();
    setState(() {
      problem = null;
      nameError = n.isEmpty
          ? 'Give the list a name.'
          : listValueOk('name', n)
          ? null
          : 'Keep it under 200 characters.';
      storeError = listValueOk('label', s)
          ? null
          : 'Keep it under 200 characters.';
    });
    if (nameError != null || storeError != null) return null;
    return (name: n, store: s, date: date, notes: notes.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final usual = widget.source.usual.length;
    final picked = date.isEmpty ? null : DateTime.tryParse(date);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (problem != null) ...[
          InlineNotice(problem!, tone: NoticeTone.error, live: true),
          SizedBox(height: CompactForm.fieldGap(context)),
        ],
        HelpTextField(
          helper: 'What you’ll see it as, like "Weekly groceries".',
          key: const ValueKey('grocery-list-name'),
          label: 'Name',
          required: true,
          controller: name,
          errorText: nameError,
          hintText: 'Example: weekly groceries',
          textCapitalization: TextCapitalization.sentences,
        ),
        FormMoreDetails(
          open: l != null || storeError != null,
          children: [
            SizedBox(height: CompactForm.fieldGap(context)),
            HelpTextField(
              helper: 'Optional. Where you shop.',
              key: const ValueKey('grocery-list-store'),
              label: 'Store',
              controller: store,
              errorText: storeError,
              textCapitalization: TextCapitalization.words,
            ),
            SizedBox(height: CompactForm.fieldGap(context)),
            DateField(
              key: const ValueKey('grocery-list-date'),
              label: 'Date',
              helper: 'A list with a date shows on Life › Calendar.',
              value: picked,
              onChanged: (d) => setState(
                () => date = d == null
                    ? ''
                    : '${d.year.toString().padLeft(4, '0')}-'
                          '${d.month.toString().padLeft(2, '0')}-'
                          '${d.day.toString().padLeft(2, '0')}',
              ),
            ),
            if (l != null) ...[
              SizedBox(height: CompactForm.fieldGap(context)),
              HelpTextField(
                helper: 'Optional. Anything you want to remember about it.',
                key: const ValueKey('grocery-list-notes'),
                label: 'Notes',
                controller: notes,
                maxLines: 3,
              ),
            ],
          ],
        ),
        if (l == null) ...[
          SizedBox(height: CompactForm.groupGap(context)),
          OptionPicker<StartWith>(
            helper: 'An empty list, or one filled from your usual items.',
            key: const ValueKey('grocery-start-with'),
            label: 'Start with',
            style: PickerStyle.radio,
            options: [
              const PickerOption(
                value: StartWith.nothing,
                label: 'Nothing',
                description: 'An empty list to add to.',
              ),
              if (usual > 0)
                PickerOption(
                  value: StartWith.usual,
                  label: 'Usual items ($usual)',
                  description: 'Every usual item, ready to tick.',
                ),
              if (pastLists.isNotEmpty)
                const PickerOption(
                  value: StartWith.past,
                  label: 'A past list',
                  description: 'Its items, none ticked.',
                ),
            ],
            value: start,
            onChanged: (v) => setState(() => start = v),
          ),
          if (start == StartWith.past && pastLists.isNotEmpty) ...[
            SizedBox(height: CompactForm.fieldGap(context)),
            OptionPicker<String>(
              key: const ValueKey('grocery-start-past'),
              label: 'Which list',
              style: PickerStyle.dropdown,
              options: [
                for (final p in pastLists)
                  PickerOption(
                    value: p.id,
                    label: p.name,
                    description: [
                      if (listPlace(p).isNotEmpty) listPlace(p),
                      '${p.items.length} ${p.items.length == 1 ? 'item' : 'items'}',
                    ].join(' · '),
                  ),
              ],
              value: past?.id,
              onChanged: (v) =>
                  setState(() => past = pastLists.firstWhere((p) => p.id == v)),
            ),
          ],
        ],
      ],
    );
  }
}

// Add usual items.

Future<void> openAddUsual(
  BuildContext context, {
  required GroceriesSource source,
  required GroceryList list,
}) async {
  final fresh = usualNotOn(source.usual, list);
  final picked = {for (final u in fresh) u.id};
  final ready = ValueNotifier(picked.isNotEmpty);
  final count = ValueNotifier(picked.length);
  await showAdaptiveModal<void>(
    context,
    title: 'Add usual items',
    purpose: ModalPurpose.choice,
    body: StatefulBuilder(
      builder: (context, setSheet) {
        final c = CraftTheme.of(context);
        if (source.usual.isEmpty) {
          return const Text(
            'You have no usual items yet. Add them from Usual items.',
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final u in source.usual)
              CheckboxListTile(
                key: ValueKey('usual-pick-${u.id}'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: picked.contains(u.id),
                onChanged: fresh.contains(u)
                    ? (on) => setSheet(() {
                        on == true ? picked.add(u.id) : picked.remove(u.id);
                        ready.value = picked.isNotEmpty;
                        count.value = picked.length;
                      })
                    : null,
                title: Text(u.title),
                subtitle: Text(
                  fresh.contains(u)
                      ? quantityWords(u.fields)
                      : 'Already on this list',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: c.secondary),
                ),
              ),
          ],
        );
      },
    ),
    primary: source.usual.isEmpty
        ? null
        : ModalAction(
            'Add items',
            ready: ready,
            onPressed: () async {
              try {
                await source.addUsual(list, [
                  for (final u in fresh)
                    if (picked.contains(u.id)) u,
                ]);
                return true;
              } catch (e) {
                if (context.mounted) groceriesToast(context, _problem(e));
                return false;
              }
            },
          ),
  );
  ready.dispose();
  count.dispose();
}

// Done shopping.

/// Done shopping's sheet. True once the list is done.
Future<bool> openDoneShopping(
  BuildContext context, {
  required GroceriesSource source,
  required GroceryList list,
}) async {
  final left = list.toGet.length;
  var move = left > 0;
  final done = await showAdaptiveModal<bool>(
    context,
    title: 'Done shopping',
    purpose: ModalPurpose.choice,
    body: StatefulBuilder(
      builder: (context, setSheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('${list.count} in the cart'),
          if (left > 0)
            CheckboxListTile(
              key: const ValueKey('grocery-move-left'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: move,
              onChanged: (on) => setSheet(() => move = on ?? false),
              title: Text(
                left == 1
                    ? 'Move the 1 left to a new list'
                    : 'Move the $left left to a new list',
              ),
            )
          else
            const SizedBox(height: Space.xs),
          Text(
            'You can log this trip next. Nothing is logged by itself.',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: CraftTheme.of(context).secondary),
          ),
        ],
      ),
    ),
    primary: ModalAction(
      'Done shopping',
      value: true,
      onPressed: () async {
        try {
          await source.doneShopping(list, moveLeft: move);
          return true;
        } catch (e) {
          if (context.mounted) groceriesToast(context, _problem(e));
          return false;
        }
      },
    ),
  );
  return done ?? false;
}

// Log this trip.

/// Opens Log expense with Groceries, the store (or the list's name) as what
/// it was for and today's date. The amount stays empty, with the estimate
/// under it, because the receipt is the real figure. Once saved, the list
/// links the expense. Nothing posts by itself.
Future<void> logThisTrip(
  BuildContext context, {
  required PrototypeSession session,
  required GroceriesSource source,
  required GroceryList list,
}) async {
  final finance = session.finance;
  if (finance is! LocalFinancialController) {
    groceriesToast(context, 'This is the demo, so nothing was logged.');
    return;
  }
  final estimate = list.cart.any ? list.cart : list.estimate;
  final groceries = finance
      .categoryChoices('expense')
      .containsKey('category-groceries');
  Future<void> open() async {
    final editor = MoneyEditor(
      controller: finance,
      action: FinancialAction.expense,
      closeOnSave: true,
      initial: {
        'name': list.store.isNotEmpty ? list.store : list.name,
        if (groceries) 'category': 'category-groceries',
        'date': civilToday(),
      },
      amountHelper: estimate.any && !session.hideAmounts
          ? 'Your estimate: about ${session.amount(estimate.centavos)}. '
                'Enter the receipt’s total.'
          : 'Enter the receipt’s total.',
    );
    final id = await openDemoPage<String>(
      context,
      editor,
      'life/groceries/log',
      title: editor.title,
    );
    if (id == null || !context.mounted) return;
    try {
      await source.linkExpense(list.id, id);
    } catch (e) {
      if (context.mounted) {
        groceriesToast(
          context,
          'The expense is logged, but this list couldn’t link it. ${_problem(e)}',
        );
      }
    }
  }

  await needAccount(
    context,
    finance,
    () => unawaited(open()),
    complete: session.complete,
  );
}

/// Opens the expense a trip was logged as.
void openLogged(BuildContext context, PrototypeSession session, String id) {
  final finance = session.finance;
  if (finance is LocalFinancialController) {
    openMoneyRecord(context, finance, id, session: session);
  }
}

// Add to groceries.

/// The one-field sheet: what I need, added to the list Next trip shows
/// ([picked], the session's `groceryNext`, else the next trip), or to a new
/// list called Groceries.
Future<void> openAddToGroceries(
  BuildContext context, {
  required PrototypeSession session,
  required GroceriesSource source,
  String? picked,
  String initial = '',
}) async {
  final field = TextEditingController(text: initial);
  final ready = ValueNotifier(cleanName(initial).isNotEmpty);
  String? error;
  String? added;
  final next = source.shownFor(picked);
  await showAdaptiveModal<void>(
    context,
    title: 'Add to groceries',
    purpose: ModalPurpose.choice,
    body: StatefulBuilder(
      builder: (context, setSheet) => CompactForm(
        child: HelpTextField(
          helper: 'What to buy.',
          key: const ValueKey('add-to-groceries-field'),
          label: next == null
              ? 'Makes a list called Groceries.'
              : 'Adds to ${next.name}.',
          controller: field,
          errorText: error,
          hintText: 'Example: eggs',
          textCapitalization: TextCapitalization.sentences,
          onChanged: (v) => ready.value = cleanName(v).isNotEmpty,
        ),
      ),
    ),
    primary: ModalAction(
      'Add',
      ready: ready,
      onPressed: () async {
        final name = cleanName(field.text);
        if (!listValueOk('name', name)) {
          error = 'Keep it under 200 characters.';
          return false;
        }
        // Already on that list: ask, as adding from the list does.
        final into = source.shownFor(picked);
        if (into != null &&
            !await confirmSameName(
              context,
              session: session,
              items: into.items,
              fields: withMemory(
                itemFields('grocery', {'name': name}),
                priceMemory(source.foods, name),
              ),
              where: sameNameWhere(into),
            )) {
          return false;
        }
        try {
          added = await source.addToGroceries(name, picked: picked);
          return true;
        } catch (e) {
          if (context.mounted) groceriesToast(context, _problem(e));
          return false;
        }
      },
    ),
  );
  ready.dispose();
  field.dispose();
  if (added != null && context.mounted) {
    groceriesToast(context, 'Added to $added');
  }
}

/// A done trip's line on Your lists and its card: logged, or just done.
String doneWords(PrototypeSession s, GroceryList l) =>
    loggedWords(s, l)?.words ?? 'Done';

/// "Done · Sat, 21 Nov".
String tripWords(GroceryList l) =>
    l.tripDay.isEmpty ? 'Done' : 'Done · ${civilLabel(l.tripDay)}';
