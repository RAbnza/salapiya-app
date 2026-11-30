import 'dart:async';

import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../lists/list_kinds.dart' show listValueOk;
import '../local/finance_domain.dart' show LocalRuleException, civilToday;
import '../local/local_store.dart' show ListItem;
import '../prototype/scenarios.dart';
import 'groceries_data.dart';
import 'meals_math.dart';
import 'meals_source.dart';

// Words (picked 24 November): what I cook is a recipe; what it's made of,
// or one thing I eat on its own, is an ingredient. The kinds keep their
// names (`dish`, `food`); only the screens say these.

String _problem(Object e) => e is LocalRuleException
    ? e.message
    : 'That didn’t save. Your meals are unchanged.';

void mealsToast(BuildContext context, String message) =>
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));

/// A number typed for nutrition: empty, or up to one decimal.
String? _nutriError(String v) => v.isEmpty || Exact.nutri(v) != null
    ? null
    : 'A number like 209 or 10.9, one decimal at most.';

Widget _gap(BuildContext context) =>
    SizedBox(height: CompactForm.fieldGap(context));

Widget _notice(String? problem) => problem == null
    ? const SizedBox.shrink()
    : Padding(
        padding: const EdgeInsets.only(bottom: Space.sm),
        child: InlineNotice(problem, tone: NoticeTone.error, live: true),
      );

Text _muted(BuildContext context, String words, {Key? key}) => Text(
  words,
  key: key,
  style: Theme.of(context).textTheme.bodySmall
      ?.copyWith(color: CraftTheme.of(context).secondary),
);

/// "209 kcal per 100 g", "72 kcal each", "205 kcal per 1 cup", or that it
/// has none yet.
String ingredientLine(Map<String, String> f) {
  final kcal = Exact.nutri(f['calories'] ?? '');
  final per = basisWords(f['basis'] ?? '');
  if (per.isEmpty || kcal == null) return 'No calories yet';
  return '${kcalText(kcal)} kcal $per';
}

/// What an ingredient's numbers are most likely per, from a unit it's used
/// in: grams per 100 g, millilitres per 100 ml, anything else per piece.
String basisFor(String unit) => switch (unitOf(unit).family) {
  UnitFamily.mass => '100g',
  UnitFamily.volume => '100ml',
  _ => 'piece',
};

// An ingredient's calories.

/// "Calories for Vinegar": what they're per, the calories, and protein,
/// carbs and fat under More details. Typed once, used everywhere.
Future<String?> openIngredientNumbers(
  BuildContext context, {
  required MealsSource meals,
  ListItem? food,
  String name = '',
  String unit = '',
}) async {
  final key = GlobalKey<_NumbersFormState>();
  String? saved;
  final title = food?.title ?? cleanName(name);
  await showAdaptiveModal<String>(
    context,
    title: title.isEmpty ? 'Add an ingredient' : 'Calories for $title',
    purpose: ModalPurpose.choice,
    body: CompactForm(
      child: _NumbersForm(key: key, food: food, name: name, unit: unit),
    ),
    primary: ModalAction(
      'Save',
      onPressed: () async {
        final state = key.currentState;
        final v = state?.values();
        if (state == null || v == null) return false;
        try {
          saved = await meals.saveFood(food, v);
          return true;
        } catch (e) {
          state.fail(_problem(e));
          return false;
        }
      },
    ),
  );
  return saved;
}

class _NumbersForm extends StatefulWidget {
  const _NumbersForm({
    super.key,
    required this.food,
    required this.name,
    required this.unit,
  });
  final ListItem? food;
  final String name, unit;
  @override
  State<_NumbersForm> createState() => _NumbersFormState();
}

class _NumbersFormState extends State<_NumbersForm> {
  late final f = widget.food?.fields ?? const <String, String>{};
  late final name = TextEditingController(text: f['name'] ?? widget.name);
  late final unit = TextEditingController(text: f['unit'] ?? widget.unit);
  late final numbers = {
    for (final k in figures) k: TextEditingController(text: f[k] ?? ''),
  };
  late final saved = basisOf(f['basis'] ?? '');
  late String basis = switch (f['basis'] ?? '') {
    '100g' || '100ml' || 'piece' => f['basis']!,
    _ when saved != null => 'other',
    _ => basisFor(widget.unit.isEmpty ? f['unit'] ?? '' : widget.unit),
  };
  // Read only when Other is first shown, which can be after a tap on it
  // with nothing saved yet (a new ingredient): start from "1", no unit.
  late final perAmount = TextEditingController(
    text: saved?.amount.text(3) ?? '1',
  );
  late final perUnit = TextEditingController(text: saved?.unit ?? '');
  String? nameError, unitError, perError, perUnitError, problem;
  final errors = <String, String?>{};

  @override
  void dispose() {
    for (final c in [name, unit, perAmount, perUnit, ...numbers.values]) {
      c.dispose();
    }
    super.dispose();
  }

  void fail(String message) => setState(() => problem = message);

  Map<String, String>? values() {
    final n = cleanName(name.text), u = unit.text.trim();
    final typed = {for (final k in figures) k: numbers[k]!.text.trim()};
    final pa = perAmount.text.trim(), pu = perUnit.text.trim();
    setState(() {
      problem = null;
      nameError = n.isEmpty
          ? 'Give it a name.'
          : listValueOk('name', n)
          ? null
          : 'Keep it under 200 characters.';
      unitError = listValueOk('unit', u) ? null : 'A short word, like kg.';
      perError = basis != 'other' || (Exact.qty(pa)?.isZero == false)
          ? null
          : 'An amount like 1 or 30.';
      perUnitError =
          basis != 'other' || (pu.isNotEmpty && listValueOk('unit', pu))
          ? null
          : 'A unit, like g, cup or slice.';
      for (final k in figures) {
        errors[k] = _nutriError(typed[k]!);
      }
    });
    if ([
      nameError,
      unitError,
      perError,
      perUnitError,
      ...errors.values,
    ].any((e) => e != null)) {
      return null;
    }
    final any = typed.values.any((v) => v.isNotEmpty);
    return {
      // Groceries' remembered price stays as it was.
      ...foodFields({'name': n}, '', was: f),
      'name': n,
      'unit': u,
      'basis': !any
          ? ''
          : basis == 'other'
          ? basisText(Exact.qty(pa)!.text(3), pu)
          : basis,
      ...typed,
      'price': f['price'] ?? '',
      'priceUnit': f['priceUnit'] ?? '',
      'store': f['store'] ?? '',
    };
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _notice(problem),
      if (widget.food == null) ...[
        HelpTextField(
          helper: 'What it is, like "Chicken thigh".',
          key: const ValueKey('meals-food-name'),
          label: 'Ingredient',
          required: true,
          controller: name,
          errorText: nameError,
          textCapitalization: TextCapitalization.sentences,
        ),
        _gap(context),
      ],
      OptionPicker<String>(
        key: const ValueKey('meals-food-basis'),
        label: 'The numbers are for',
        style: PickerStyle.segmented,
        options: const [
          PickerOption(value: '100g', label: '100 g'),
          PickerOption(value: '100ml', label: '100 ml'),
          PickerOption(value: 'piece', label: '1 piece'),
          PickerOption(value: 'other', label: 'Other'),
        ],
        value: basis,
        onChanged: (v) => setState(() => basis = v),
        helper: basis == 'other'
            ? 'Any amount: 30 g, 250 ml, 1 cup, 2 slices.'
            : 'As the package or your notes give them.',
      ),
      if (basis == 'other') ...[
        _gap(context),
        QuantityField(
          key: const ValueKey('meals-food-per'),
          label: 'For',
          amount: perAmount,
          unit: perUnit,
          units: groceryUnits,
          errorText: perError,
          unitError: perUnitError,
          helper:
              'Grams, millilitres and pieces convert; your own word, like '
              'cup, only matches the same word.',
        ),
      ],
      _gap(context),
      HelpTextField(
        helper: 'For the amount above.',
        key: const ValueKey('meals-food-calories'),
        label: 'Calories (kcal)',
        controller: numbers['calories'],
        errorText: errors['calories'],
        input: FieldInput.quantity,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
      ),
      FormMoreDetails(
        open: figures.skip(1).any((k) => (f[k] ?? '').isNotEmpty),
        children: [
          for (final k in figures.skip(1)) ...[
            _gap(context),
            HelpTextField(
              helper: 'Optional. For the amount above.',
              key: ValueKey('meals-food-$k'),
              label: '${figureLabels[k]} (g)',
              controller: numbers[k],
              errorText: errors[k],
              input: FieldInput.quantity,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),
          ],
          if (widget.food != null) ...[
            _gap(context),
            HelpTextField(
              helper: 'What you’ll see it as.',
              key: const ValueKey('meals-food-name'),
              label: 'Name',
              controller: name,
              errorText: nameError,
              textCapitalization: TextCapitalization.sentences,
            ),
          ],
          _gap(context),
          HelpTextField(
            key: const ValueKey('meals-food-unit'),
            label: 'Usual unit',
            controller: unit,
            errorText: unitError,
            hintText: 'Example: g, kg, pc',
            helper: 'What a recipe or a grocery list starts it with.',
          ),
        ],
      ),
    ],
  );
}

// Recipes.

/// Add a recipe: just its name and servings; its page takes the rest.
/// Its id.
Future<String?> openNewRecipe(
  BuildContext context, {
  required MealsSource meals,
  String name = '',
}) async {
  final n = TextEditingController(text: name);
  final s = TextEditingController(text: '4');
  String? nameError, servingsError, problem, made;
  StateSetter? redraw;
  await showAdaptiveModal<String>(
    context,
    title: 'Add a recipe',
    purpose: ModalPurpose.choice,
    body: _Owns(
      [n, s],
      StatefulBuilder(
        builder: (context, setState) => CompactForm(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Redraw(setState, (x) => redraw = x),
              _notice(problem),
              HelpTextField(
                helper: 'Its name, like "Chicken adobo".',
                key: const ValueKey('meals-recipe-name'),
                label: 'Recipe',
                required: true,
                controller: n,
                errorText: nameError,
                hintText: 'Example: chicken adobo',
                textCapitalization: TextCapitalization.sentences,
              ),
              _gap(context),
              HelpTextField(
                helper: 'How many servings the whole recipe makes.',
                key: const ValueKey('meals-recipe-servings'),
                label: 'Servings it makes',
                controller: s,
                errorText: servingsError,
                input: FieldInput.wholeNumber,
                keyboardType: TextInputType.number,
              ),
              _gap(context),
              _muted(context, 'You add the ingredients on its page next.'),
            ],
          ),
        ),
      ),
    ),
    primary: ModalAction(
      'Add recipe',
      onPressed: () async {
        final name = cleanName(n.text), servings = s.text.trim();
        nameError = name.isEmpty
            ? 'Give the recipe a name.'
            : listValueOk('name', name)
            ? null
            : 'Keep it under 200 characters.';
        servingsError = listValueOk('count', servings)
            ? null
            : 'How many servings, from 1.';
        redraw?.call(() {});
        if (nameError != null || servingsError != null) return false;
        try {
          made = await meals.newRecipe(name, servings: int.parse(servings));
          return true;
        } catch (e) {
          problem = _problem(e);
          redraw?.call(() {});
          return false;
        }
      },
    ),
  );
  return made;
}

/// A recipe's details: name, servings, steps (written out, or one at a
/// time), notes and tags.
Future<void> openRecipeDetails(
  BuildContext context, {
  required MealsSource meals,
  required Dish dish,
}) async {
  final key = GlobalKey<_DetailsFormState>();
  await showAdaptiveModal<void>(
    context,
    title: 'Recipe details',
    purpose: ModalPurpose.choice,
    body: CompactForm(
      child: _DetailsForm(key: key, dish: dish),
    ),
    primary: ModalAction(
      'Save',
      onPressed: () async {
        final state = key.currentState;
        final v = state?.values();
        if (state == null || v == null) return false;
        try {
          await meals.saveRecipeDetails(dish, v);
          return true;
        } catch (e) {
          state.fail(_problem(e));
          return false;
        }
      },
    ),
  );
}

/// A recipe's steps, one per line: what step by step edits and what the
/// page numbers.
List<String> stepLines(String steps) => [
  for (final l in steps.split('\n'))
    if (l.trim().isNotEmpty) l.trim(),
];

class _DetailsForm extends StatefulWidget {
  const _DetailsForm({super.key, required this.dish});
  final Dish dish;
  @override
  State<_DetailsForm> createState() => _DetailsFormState();
}

class _DetailsFormState extends State<_DetailsForm> {
  late final d = widget.dish;
  late final name = TextEditingController(text: d.name);
  late final servings = TextEditingController(text: '${d.servings}');
  late final tags = TextEditingController(text: d.tags.join(', '));
  late final notes = TextEditingController(text: d.notes);
  late final written = TextEditingController(text: d.steps);

  /// Step by step when the steps are already lines, or there are none.
  late bool oneByOne = d.steps.isEmpty || stepLines(d.steps).length > 1;
  late final steps = [
    for (final l in stepLines(d.steps)) TextEditingController(text: l),
    if (d.steps.isEmpty) TextEditingController(),
  ];
  String? nameError, servingsError, tagsError, stepsError, problem;

  @override
  void dispose() {
    for (final c in [name, servings, tags, notes, written, ...steps]) {
      c.dispose();
    }
    super.dispose();
  }

  void fail(String message) => setState(() => problem = message);

  /// Switching keeps what's typed: the lines become steps, and back.
  void mode(bool byStep) => setState(() {
    if (byStep == oneByOne) return;
    if (byStep) {
      for (final c in steps) {
        c.dispose();
      }
      steps
        ..clear()
        ..addAll([
          for (final l in stepLines(written.text))
            TextEditingController(text: l),
        ]);
      if (steps.isEmpty) steps.add(TextEditingController());
    } else {
      written.text = [
        for (final c in steps)
          if (c.text.trim().isNotEmpty) c.text.trim(),
      ].join('\n');
    }
    oneByOne = byStep;
  });

  Map<String, String>? values() {
    final n = cleanName(name.text), s = servings.text.trim();
    final t = [
      for (final x in tags.text.split(','))
        if (cleanName(x).isNotEmpty) cleanName(x),
    ].join(',');
    final text = oneByOne
        ? [
            for (final c in steps)
              if (c.text.trim().isNotEmpty) c.text.trim(),
          ].join('\n')
        : written.text.trim();
    setState(() {
      problem = null;
      nameError = n.isEmpty
          ? 'Give the recipe a name.'
          : listValueOk('name', n)
          ? null
          : 'Keep it under 200 characters.';
      servingsError = listValueOk('count', s)
          ? null
          : 'How many servings, from 1.';
      tagsError = listValueOk('tags', t)
          ? null
          : 'Up to 20 short words, with commas between.';
      stepsError = listValueOk('long', text)
          ? null
          : 'Steps hold up to 5,000 characters.';
    });
    if ([
      nameError,
      servingsError,
      tagsError,
      stepsError,
    ].any((e) => e != null)) {
      return null;
    }
    return {
      'name': n,
      'servings': s,
      'tags': t,
      'steps': text,
      'notes': notes.text.trim(),
    };
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _notice(problem),
      HelpTextField(
        helper: 'Its name, like "Chicken adobo".',
        key: const ValueKey('meals-recipe-name'),
        label: 'Recipe',
        required: true,
        controller: name,
        errorText: nameError,
        textCapitalization: TextCapitalization.sentences,
      ),
      _gap(context),
      HelpTextField(
        helper: 'How many servings the whole recipe makes.',
        key: const ValueKey('meals-recipe-servings'),
        label: 'Servings it makes',
        required: true,
        controller: servings,
        errorText: servingsError,
        input: FieldInput.wholeNumber,
        keyboardType: TextInputType.number,
      ),
      _gap(context),
      LabelAmount(
        label: Text('Steps', style: Theme.of(context).textTheme.titleSmall),
        amount: MiniSegmented<bool>(
          key: const ValueKey('meals-steps-mode'),
          label: 'How to write the steps',
          options: const [(true, 'Step by step'), (false, 'Write it out')],
          selected: oneByOne,
          onSelected: mode,
        ),
      ),
      if (stepsError != null) _notice(stepsError),
      if (oneByOne) ...[
        for (final (n, c) in steps.indexed) ...[
          _gap(context),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: HelpTextField(
                  key: ValueKey('meals-step-$n'),
                  label: 'Step ${n + 1}',
                  controller: c,
                  // One line that grows as it's typed, so the remove
                  // button lines up with the field, not below it.
                  maxLines: null,
                  textCapitalization: TextCapitalization.sentences,
                ),
              ),
              if (steps.length > 1)
                AppIconButton(
                  key: ValueKey('meals-step-remove-$n'),
                  variant: AppIconButtonVariant.destructive,
                  icon: Icons.close,
                  tooltip: 'Remove step ${n + 1}',
                  onPressed: () => setState(() => steps.removeAt(n).dispose()),
                ),
            ],
          ),
        ],
        _gap(context),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: CardLink(
            'Add step ${steps.length + 1}',
            key: const ValueKey('meals-step-add'),
            icon: Icons.add,
            chevron: false,
            onPressed: () => setState(() => steps.add(TextEditingController())),
          ),
        ),
      ] else ...[
        _gap(context),
        HelpTextField(
          key: const ValueKey('meals-recipe-steps'),
          label: 'All the steps',
          controller: written,
          maxLines: 8,
          helper: 'Paste them in. Each line becomes a step.',
          textCapitalization: TextCapitalization.sentences,
        ),
      ],
      _gap(context),
      HelpTextField(
        helper: 'Optional. Anything you want to remember about it.',
        key: const ValueKey('meals-recipe-notes'),
        label: 'Notes',
        controller: notes,
        maxLines: 3,
        textCapitalization: TextCapitalization.sentences,
      ),
      _gap(context),
      HelpTextField(
        helper: 'Optional. Like "breakfast" or "quick", separated by commas.',
        key: const ValueKey('meals-recipe-tags'),
        label: 'Tags',
        controller: tags,
        errorText: tagsError,
        hintText: 'Example: diet, ulam',
      ),
    ],
  );
}

/// One ingredient of a recipe: its amount and unit, its calories, Remove.
Future<void> openIngredientSheet(
  BuildContext context, {
  required MealsSource meals,
  required ListItem item,
}) async {
  final amount = TextEditingController(text: item.fields['amount'] ?? '');
  final unit = TextEditingController(text: item.fields['unit'] ?? '');
  String? amountError, unitError, problem;
  StateSetter? redraw;
  await showAdaptiveModal<void>(
    context,
    title: item.title,
    purpose: ModalPurpose.choice,
    body: _Owns(
      [amount, unit],
      StatefulBuilder(
        builder: (context, setState) {
          final food = meals.foodOf(item.fields);
          return CompactForm(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Redraw(setState, (x) => redraw = x),
                _notice(problem),
                QuantityField(
                  amount: amount,
                  unit: unit,
                  units: groceryUnits,
                  errorText: amountError,
                  unitError: unitError,
                  onChanged: () => setState(() {}),
                ),
                _gap(context),
                _muted(context, ingredientLine(food?.fields ?? const {})),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: CardLink(
                    food != null && (food.fields['basis'] ?? '').isNotEmpty
                        ? 'Change its calories'
                        : 'Add its calories',
                    key: const ValueKey('meals-ingredient-numbers'),
                    onPressed: () async {
                      await openIngredientNumbers(
                        context,
                        meals: meals,
                        food: food,
                        name: item.title,
                        unit: unit.text.trim(),
                      );
                      setState(() {});
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ),
    primary: ModalAction(
      'Save',
      onPressed: () async {
        final a = amount.text.trim(), u = unit.text.trim();
        amountError = a.isEmpty || Exact.qty(a) != null
            ? null
            : 'An amount like 1.5, up to three decimals.';
        unitError = listValueOk('unit', u) ? null : 'A short word, like kg.';
        redraw?.call(() {});
        if (amountError != null || unitError != null) return false;
        try {
          await meals.saveIngredient(item, {'amount': a, 'unit': u});
          return true;
        } catch (e) {
          problem = _problem(e);
          redraw?.call(() {});
          return false;
        }
      },
    ),
    extra: ModalAction(
      'Remove',
      destructive: true,
      onPressed: () async {
        try {
          await meals.removeIngredient(item);
          return true;
        } catch (e) {
          problem = _problem(e);
          redraw?.call(() {});
          return false;
        }
      },
    ),
  );
}

// What I ate.

/// Something to log: a recipe, an ingredient, or just a name.
typedef MealPick = ({String type, String ref, String name});

/// Suggestions for what's typed: my recipes, then my ingredients, each
/// with its calories; empty text suggests a few recipes.
List<({MealPick pick, String detail})> suggestionsFor(
  MealsSource m,
  String text, {
  int max = 5,
  bool ingredients = true,
}) {
  final t = cleanName(text).toLowerCase();
  // Nothing typed, nothing suggested: the list never grows with the
  // collection (picked 24 November).
  if (t.isEmpty) return const [];
  bool hit(String name) => name.toLowerCase().contains(t);
  final out = <({MealPick pick, String detail})>[
    for (final d in m.dishes)
      if (hit(d.name))
        (
          pick: (type: 'dish', ref: d.id, name: d.name),
          detail: d.ingredients.isEmpty
              ? 'Recipe · no ingredients yet'
              : switch (m.nutritionOf(d).perServing['calories'].value) {
                  final v? => 'Recipe · ${kcalText(v)} kcal a serving',
                  null => 'Recipe · calories incomplete',
                },
        ),
    if (ingredients)
      for (final f in m.foods)
        if (hit(f.title))
          (
            pick: (type: 'food', ref: f.id, name: f.title),
            detail: 'Ingredient · ${ingredientLine(f.fields)}',
          ),
  ];
  return out.take(max).toList();
}

/// The suggestion rows, then "“…”: type its calories" for anything new.
class Suggestions extends StatelessWidget {
  const Suggestions({
    super.key,
    required this.meals,
    required this.text,
    required this.onPick,
    this.ingredients = true,
    this.newWords = 'Not saved yet · type its calories',
  });
  final MealsSource meals;
  final String text;
  final ValueChanged<MealPick> onPick;
  final bool ingredients;
  final String newWords;
  @override
  Widget build(BuildContext context) {
    final typed = cleanName(text);
    final rows = suggestionsFor(meals, text, ingredients: ingredients);
    final exact = rows.any(
      (r) => r.pick.name.toLowerCase() == typed.toLowerCase(),
    );
    return ListGroup(
      key: const ValueKey('meals-suggestions'),
      children: [
        for (final r in rows)
          AdaptiveRow(
            key: ValueKey('meals-suggest-${r.pick.ref}'),
            title: r.pick.name,
            subtitle: r.detail,
            onTap: () => onPick(r.pick),
          ),
        if (typed.isNotEmpty && !exact)
          AdaptiveRow(
            key: const ValueKey('meals-suggest-new'),
            title: '“$typed”',
            subtitle: newWords,
            onTap: () => onPick((type: 'quick', ref: '', name: typed)),
          ),
      ],
    );
  }
}

/// "What did you eat?": a field that suggests as I type, right in the
/// day's card (picked 24 November). A pick opens Log what you ate at "how
/// much"; Enter on a new name opens it at the calories.
class WhatDidYouEat extends StatefulWidget {
  const WhatDidYouEat({super.key, required this.session, required this.day});
  final PrototypeSession session;
  final String day;
  @override
  State<WhatDidYouEat> createState() => _WhatDidYouEatState();
}

class _WhatDidYouEatState extends State<WhatDidYouEat> {
  final text = TextEditingController();

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<void> pick(MealPick p) async {
    text.clear();
    setState(() {});
    await openLogFood(
      context,
      session: widget.session,
      day: widget.day,
      pick: p,
    );
  }

  void submit() {
    final m = mealsOf(widget.session);
    final typed = cleanName(text.text);
    if (typed.isEmpty) {
      unawaited(openLogFood(context, session: widget.session, day: widget.day));
      return;
    }
    final match = suggestionsFor(m, typed, max: 50)
        .where((r) => r.pick.name.toLowerCase() == typed.toLowerCase())
        .firstOrNull;
    unawaited(pick(match?.pick ?? (type: 'quick', ref: '', name: typed)));
  }

  @override
  Widget build(BuildContext context) => CompactForm(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HelpTextField(
          helper: 'A recipe, an ingredient, or anything you type.',
          key: const ValueKey('meals-what-did-you-eat'),
          label: 'What did you eat?',
          controller: text,
          hintText: 'Example: chicken adobo, a banana',
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => submit(),
          suffix: AppIconButton(
            key: const ValueKey('meals-what-did-you-eat-add'),
            icon: Icons.add,
            tooltip: 'Log what you ate',
            onPressed: submit,
          ),
        ),
        if (cleanName(text.text).isNotEmpty)
          Suggestions(
            meals: mealsOf(widget.session),
            text: text.text,
            onPick: pick,
          ),
      ],
    ),
  );
}

/// Log what you ate (picked 24 November): "What did you eat?" with
/// suggestions, then only how much, the meal and the day, with the
/// calories worked out; something new asks for its calories. The kind of
/// entry is never asked. [entry] edits one; [pick] starts at how much.
Future<void> openLogFood(
  BuildContext context, {
  required PrototypeSession session,
  String? day,
  String? meal,
  ListItem? entry,
  MealPick? pick,
}) async {
  final meals = mealsOf(session);
  final key = GlobalKey<_LogFormState>();
  final ready = ValueNotifier<bool>(entry != null || pick != null);
  await showAdaptiveModal<String>(
    context,
    title: entry == null ? 'Log what you ate' : 'Edit what you ate',
    purpose: ModalPurpose.choice,
    body: _Owns(
      [ready],
      CompactForm(
        child: _LogForm(
          key: key,
          meals: meals,
          entry: entry,
          pick: pick,
          ready: ready,
          day: entry?.fields['day'] ?? day ?? civilToday(),
          meal: entry?.fields['meal'] ?? meal ?? _mealNow(),
        ),
      ),
    ),
    primary: ModalAction(
      entry == null ? 'Log it' : 'Save',
      ready: ready,
      onPressed: () async {
        final state = key.currentState;
        final v = state?.values();
        if (state == null || v == null) return false;
        try {
          await meals.logEntry(v.day, v.fields, was: entry);
          return true;
        } catch (e) {
          state.fail(_problem(e));
          return false;
        }
      },
    ),
    extra: entry == null
        ? null
        : ModalAction(
            'Delete',
            destructive: true,
            onPressed: () async {
              try {
                await meals.deleteEntry(entry);
                return true;
              } catch (e) {
                key.currentState?.fail(_problem(e));
                return false;
              }
            },
          ),
  );
}

/// The meal it probably is, by the clock in Manila.
String _mealNow() {
  final h = DateTime.now().toUtc().add(const Duration(hours: 8)).hour;
  return h < 10
      ? 'breakfast'
      : h < 15
      ? 'lunch'
      : h < 21
      ? 'dinner'
      : 'snack';
}

class _LogForm extends StatefulWidget {
  const _LogForm({
    super.key,
    required this.meals,
    required this.entry,
    required this.pick,
    required this.ready,
    required this.day,
    required this.meal,
  });
  final MealsSource meals;
  final ListItem? entry;
  final MealPick? pick;
  final ValueNotifier<bool> ready;
  final String day, meal;
  @override
  State<_LogForm> createState() => _LogFormState();
}

class _LogFormState extends State<_LogForm> {
  late final f = widget.entry?.fields ?? const <String, String>{};
  late MealPick? chosen =
      widget.pick ??
      (widget.entry == null
          ? null
          : (
              type: (f['type'] ?? '').isEmpty ? 'quick' : f['type']!,
              ref: f['ref'] ?? '',
              name: widget.entry!.title,
            ));
  late String meal = widget.meal;
  late String day = widget.day;
  final search = TextEditingController();
  late final numbers = {
    for (final k in figures)
      k: TextEditingController(text: chosen?.type == 'quick' ? f[k] ?? '' : ''),
  };
  late final amount = TextEditingController(text: f['amount'] ?? '');
  late final unit = TextEditingController(
    text:
        f['unit'] ??
        (chosen?.type == 'food'
            ? widget.meals.food(chosen!.ref)?.fields['unit'] ?? ''
            : ''),
  );
  late final servings = TextEditingController(
    text: (f['servings'] ?? '').isEmpty ? '1' : f['servings']!,
  );
  String? amountError, unitError, servingsError, problem;
  final errors = <String, String?>{};

  @override
  void dispose() {
    for (final c in [search, amount, unit, servings, ...numbers.values]) {
      c.dispose();
    }
    super.dispose();
  }

  void fail(String message) => setState(() => problem = message);

  void choose(MealPick? p) {
    setState(() {
      chosen = p;
      if (p?.type == 'food') {
        unit.text = widget.meals.food(p!.ref)?.fields['unit'] ?? '';
        amount.clear();
      }
    });
    widget.ready.value = p != null;
  }

  /// What a recipe or an ingredient comes to, worked out now.
  Nutrition? get worked {
    final m = widget.meals, p = chosen;
    if (p == null) return null;
    if (p.type == 'food') {
      final food = m.food(p.ref);
      if (food == null) return null;
      return partNutrition(
        food.title,
        food.fields,
        amount.text.trim(),
        unit.text.trim(),
      );
    }
    if (p.type == 'dish') {
      final d = m.dish(p.ref);
      final s = Exact.qty(servings.text.trim());
      if (d == null || s == null) return null;
      return m.nutritionOf(d).perServing.times(s);
    }
    return null;
  }

  ({String day, Map<String, String> fields})? values() {
    final p = chosen;
    if (p == null) return null;
    setState(() {
      problem = null;
      amountError = unitError = servingsError = null;
      errors.clear();
      switch (p.type) {
        case 'quick':
          for (final k in figures) {
            final v = numbers[k]!.text.trim();
            errors[k] = k == 'calories' && v.isEmpty
                ? 'How many calories it was.'
                : _nutriError(v);
          }
        case 'food':
          amountError = Exact.qty(amount.text.trim()) == null
              ? 'How much: 150, or 1.5.'
              : null;
          unitError = listValueOk('unit', unit.text.trim())
              ? null
              : 'A short word, like g.';
        case _:
          final s = Exact.qty(servings.text.trim());
          servingsError = s == null || s.isZero
              ? 'Servings like 1 or 1.5.'
              : null;
      }
    });
    if ([
      amountError,
      unitError,
      servingsError,
      ...errors.values,
    ].any((e) => e != null)) {
      return null;
    }
    if (p.type == 'quick') {
      if (!listValueOk('label', p.name)) {
        setState(() => problem = 'Keep the name under 200 characters.');
        return null;
      }
      return (
        day: day,
        fields: {
          'meal': meal,
          'type': 'quick',
          'name': p.name,
          for (final k in figures) k: numbers[k]!.text.trim(),
          'plan': f['plan'] ?? '',
        },
      );
    }
    final n = worked;
    final stored = n == null ? null : storedFigures(n);
    if (stored == null) {
      setState(() => problem = 'That comes to more than an entry can hold.');
      return null;
    }
    return (
      day: day,
      fields: {
        'meal': meal,
        'type': p.type,
        'ref': p.ref,
        'name': p.name,
        if (p.type == 'food') ...{
          'amount': amount.text.trim(),
          'unit': unit.text.trim(),
        } else
          'servings': servings.text.trim(),
        ...stored,
        'plan': f['plan'] ?? '',
      },
    );
  }

  Widget comesTo(BuildContext context) {
    final n = worked;
    if (n == null) return const SizedBox.shrink();
    final kcal = n['calories'];
    final words = kcal.value != null
        ? detailLine([
            '= ${kcalText(kcal.value!)} kcal',
            for (final k in figures.skip(1))
              if (n[k].value case final v?)
                '${figureLabels[k]} ${gramsText(v)} g',
          ])
        : chosen?.type == 'dish'
        ? 'Calories can’t be added up: '
              '${{for (final (name, _) in kcal.gaps) name}.join(', ')} '
              '${kcal.gaps.length == 1 ? 'has' : 'have'} none. '
              'It’s logged without them.'
        : kcal.gaps.any((g) => g.$2 == Gap.unit)
        ? 'That unit doesn’t match what its calories are per.'
        : kcal.gaps.any((g) => g.$2 == Gap.amount)
        ? 'Say how much to work out the calories.'
        : '${chosen!.name} has no calories yet.';
    return Padding(
      padding: const EdgeInsets.only(top: Space.xs),
      child: _muted(context, words, key: const ValueKey('meals-log-comes-to')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.meals;
    final p = chosen;
    final text = Theme.of(context).textTheme;
    if (p == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HelpTextField(
            key: const ValueKey('meals-log-search'),
            label: 'What did you eat?',
            controller: search,
            hintText: 'Example: chicken adobo, a banana',
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) {
              final typed = cleanName(search.text);
              if (typed.isNotEmpty) {
                choose((type: 'quick', ref: '', name: typed));
              }
            },
          ),
          if (cleanName(search.text).isEmpty) ...[
            _muted(context, 'Start typing a recipe or an ingredient.'),
            if (m.dishes.isNotEmpty) ...[
              _gap(context),
              SearchPickerField(
                key: const ValueKey('meals-log-browse'),
                label: 'Or pick from your recipes',
                value: null,
                hintText: 'Your recipes',
                options: [for (final d in m.dishes) (d.id, d.name)],
                onChanged: (id) => choose((
                  type: 'dish',
                  ref: id,
                  name: m.dish(id)?.name ?? 'Recipe',
                )),
              ),
            ],
          ] else
            Suggestions(meals: m, text: search.text, onPick: choose),
        ],
      );
    }
    final food = p.type == 'food' ? m.food(p.ref) : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _notice(problem),
        LabelAmount(
          label: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(p.name, style: text.titleMedium),
              _muted(context, switch (p.type) {
                'dish' => 'Recipe',
                'food' => 'Ingredient',
                _ => 'Not saved as a recipe or ingredient',
              }),
            ],
          ),
          amount: CardLink(
            'Change',
            key: const ValueKey('meals-log-change'),
            chevron: false,
            onPressed: () => choose(null),
          ),
        ),
        _gap(context),
        if (p.type == 'dish') ...[
          HelpTextField(
            helper: 'How many servings you had.',
            key: const ValueKey('meals-log-servings'),
            label: 'How many servings',
            controller: servings,
            errorText: servingsError,
            input: FieldInput.quantity,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
          ),
          comesTo(context),
        ] else if (p.type == 'food') ...[
          QuantityField(
            label: 'How much',
            amount: amount,
            unit: unit,
            units: groceryUnits,
            errorText: amountError,
            unitError: unitError,
            onChanged: () => setState(() {}),
          ),
          comesTo(context),
          if (food != null && (food.fields['basis'] ?? '').isEmpty)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: CardLink(
                'Add its calories',
                key: const ValueKey('meals-log-add-calories'),
                onPressed: () async {
                  await openIngredientNumbers(
                    context,
                    meals: m,
                    food: food,
                    unit: unit.text.trim(),
                  );
                  if (mounted) setState(() {});
                },
              ),
            ),
        ] else ...[
          HelpTextField(
            helper: 'Optional. Leave it blank to work it out.',
            key: const ValueKey('meals-log-calories'),
            label: 'Calories (kcal)',
            required: true,
            controller: numbers['calories'],
            errorText: errors['calories'],
            input: FieldInput.quantity,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          FormMoreDetails(
            open: figures.skip(1).any((k) => (f[k] ?? '').isNotEmpty),
            children: [
              for (final k in figures.skip(1)) ...[
                _gap(context),
                HelpTextField(
                  helper: 'Optional. For what you ate.',
                  key: ValueKey('meals-log-$k'),
                  label: '${figureLabels[k]} (g)',
                  controller: numbers[k],
                  errorText: errors[k],
                  input: FieldInput.quantity,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                ),
              ],
            ],
          ),
        ],
        _gap(context),
        OptionPicker<String>(
          key: const ValueKey('meals-log-meal'),
          label: 'Meal',
          style: PickerStyle.segmented,
          options: [
            for (final k in mealKeys)
              PickerOption(value: k, label: mealLabels[k]!),
          ],
          value: meal,
          onChanged: (v) => setState(() => meal = v),
        ),
        _gap(context),
        DateField(
          helper: 'The day you ate it.',
          key: const ValueKey('meals-log-day'),
          label: 'Day',
          value: DateTime.parse(day),
          onChanged: (v) => setState(() => day = v == null ? day : dayText(v)),
        ),
      ],
    );
  }
}

/// The daily target for [day]'s month: calories, and protein, carbs and fat
/// if I want them. Plain numbers to compare against; nothing is judged.
Future<void> openTargetForm(
  BuildContext context, {
  required MealsSource meals,
  required String day,
}) async {
  final now = meals.targetOn(day);
  final controllers = {
    for (final k in figures)
      k: TextEditingController(text: now[k]?.text(1) ?? ''),
  };
  final errors = <String, String?>{};
  final month = DateField.monthName(DateTime.parse(day).month);
  String? problem;
  StateSetter? redraw;
  await showAdaptiveModal<void>(
    context,
    title: 'Daily target for $month',
    purpose: ModalPurpose.choice,
    body: _Owns(
      [...controllers.values],
      StatefulBuilder(
        builder: (context, setState) => CompactForm(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Redraw(setState, (s) => redraw = s),
              _notice(problem),
              _muted(
                context,
                'Numbers a day is shown against. Leave any empty.',
              ),
              for (final k in figures) ...[
                _gap(context),
                HelpTextField(
                  helper: 'Your daily goal.',
                  key: ValueKey('meals-target-$k'),
                  label: k == 'calories'
                      ? 'Calories (kcal)'
                      : '${figureLabels[k]} (g)',
                  controller: controllers[k],
                  errorText: errors[k],
                  input: FieldInput.quantity,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
    primary: ModalAction(
      'Save target',
      onPressed: () async {
        for (final k in figures) {
          errors[k] = _nutriError(controllers[k]!.text.trim());
        }
        redraw?.call(() {});
        if (errors.values.any((e) => e != null)) return false;
        try {
          await meals.setTarget(day, {
            for (final k in figures) k: controllers[k]!.text.trim(),
          });
          return true;
        } catch (e) {
          problem = _problem(e);
          redraw?.call(() {});
          return false;
        }
      },
    ),
  );
}

// Meal prep.

/// New meal prep (picked 24 November): which dates (this week, next week,
/// or my own, up to 62 days); the plan's page is where they get filled.
/// Its id.
Future<String?> openNewPlan(
  BuildContext context, {
  required MealsSource meals,
}) async {
  final today = civilToday();
  final thisWeek = weekStart(today), nextWeek = shiftDay(thisWeek, 7);
  var pick = nextWeek;
  var from = shiftDay(nextWeek, 7), to = shiftDay(nextWeek, 34);
  String? made, problem, rangeError;
  StateSetter? redraw;
  String range(String a, String b) => '${_short(a)} – ${_short(b)}';
  int days(String a, String b) =>
      DateTime.parse(b).difference(DateTime.parse(a)).inDays + 1;
  await showAdaptiveModal<String>(
    context,
    title: 'New meal prep',
    purpose: ModalPurpose.choice,
    body: StatefulBuilder(
      builder: (context, setState) => CompactForm(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Redraw(setState, (s) => redraw = s),
            _notice(problem),
            OptionPicker<String>(
              helper: 'The days you’re cooking for.',
              key: const ValueKey('meals-plan-week'),
              label: 'Which dates?',
              style: PickerStyle.radio,
              options: [
                PickerOption(
                  value: thisWeek,
                  label: 'This week',
                  description: range(thisWeek, shiftDay(thisWeek, 6)),
                ),
                PickerOption(
                  value: nextWeek,
                  label: 'Next week',
                  description: range(nextWeek, shiftDay(nextWeek, 6)),
                ),
                const PickerOption(
                  value: 'custom',
                  label: 'Custom dates',
                  description: 'From one day to another, up to 62 days.',
                ),
              ],
              value: pick,
              onChanged: (v) => setState(() => pick = v),
            ),
            if (pick == 'custom') ...[
              _gap(context),
              DateField(
                helper: 'The first day it covers.',
                key: const ValueKey('meals-plan-from'),
                label: 'From',
                value: DateTime.parse(from),
                onChanged: (v) => setState(() {
                  if (v != null) from = dayText(v);
                }),
              ),
              _gap(context),
              DateField(
                key: const ValueKey('meals-plan-to'),
                label: 'To',
                value: DateTime.parse(to),
                errorText: rangeError,
                helper: '${days(from, to).clamp(0, 9999)} days',
                onChanged: (v) => setState(() {
                  if (v != null) to = dayText(v);
                }),
              ),
            ],
            _gap(context),
            _muted(
              context,
              'Next you fill in the days: tap a meal and type or pick a '
              'recipe.',
            ),
          ],
        ),
      ),
    ),
    primary: ModalAction(
      'Make plan',
      onPressed: () async {
        final custom = pick == 'custom';
        rangeError = !custom
            ? null
            : to.compareTo(from) < 0
            ? 'Ends on or after the day it starts.'
            : days(from, to) > 62
            ? 'Up to 62 days. Make another plan for the rest.'
            : null;
        redraw?.call(() {});
        if (rangeError != null) return false;
        try {
          made = custom
              ? await meals.newPlan(from, end: to)
              : await meals.newPlan(pick);
          return true;
        } catch (e) {
          problem = _problem(e);
          redraw?.call(() {});
          return false;
        }
      },
    ),
  );
  return made;
}

String _short(String day) {
  final d = DateTime.parse(day);
  const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  return '${names[d.weekday - 1]} ${d.day}';
}

String _weekday(String day) => _short(day).split(' ').first;

/// One meal of a plan: "What's for lunch?" with my recipes suggested and a
/// new name made into a recipe on the spot. A meal holds several recipes:
/// from +, a pick goes beside what's there; from a recipe already in it
/// ([current]), a pick replaces it, or Remove from this meal takes it out.
/// Same for Mon–Fri does the same on every weekday. With no [meal] (a
/// phone's Add a meal), it asks which meal first.
Future<void> openSlot(
  BuildContext context, {
  required PrototypeSession session,
  required MealPlan plan,
  required String day,
  String? meal,
  Dish? current,
}) async {
  final meals = mealsOf(session);
  var which = meal ?? 'lunch';
  var weekdays = false;
  final text = TextEditingController();
  String? problem;
  final weekdaysInPlan = [
    for (final d in plan.days)
      if (DateTime.parse(d).weekday <= 5) d,
  ];
  Future<void> put(
    BuildContext context,
    StateSetter setState,
    MealPick p,
  ) async {
    try {
      final id = p.type == 'dish' ? p.ref : await meals.newRecipe(p.name);
      await meals.changeSlots(
        plan,
        weekdays ? weekdaysInPlan : [day],
        which,
        add: id,
        remove: current?.id,
      );
      if (context.mounted) Navigator.of(context).pop();
    } catch (e) {
      setState(() => problem = _problem(e));
    }
  }

  String mealWord(String k) =>
      k == 'snack' ? 'a snack' : mealLabels[k]!.toLowerCase();
  await showAdaptiveModal<void>(
    context,
    title: [
      _short(day),
      if (meal == null)
        'add a meal'
      else
        meal == 'snack' ? 'snack' : mealLabels[meal]!.toLowerCase(),
      ?current?.name,
    ].join(' · '),
    purpose: ModalPurpose.choice,
    primary: null,
    body: _Owns(
      [text],
      StatefulBuilder(
        builder: (context, setState) {
          final others = [
            for (final x in meals.inSlot(plan, day, which))
              if (x.dish != null && x.dish!.id != current?.id) x.dish!.name,
          ];
          return CompactForm(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _notice(problem),
                if (meal == null) ...[
                  OptionPicker<String>(
                    key: const ValueKey('meals-slot-meal'),
                    label: 'Meal',
                    style: PickerStyle.segmented,
                    options: [
                      for (final k in mealKeys)
                        PickerOption(value: k, label: mealLabels[k]!),
                    ],
                    value: which,
                    onChanged: (v) => setState(() => which = v),
                  ),
                  _gap(context),
                ],
                if (others.isNotEmpty) ...[
                  _muted(context, 'Also in this meal: ${others.join(', ')}'),
                  _gap(context),
                ],
                HelpTextField(
                  key: const ValueKey('meals-slot-search'),
                  label: current == null
                      ? 'What’s for ${mealWord(which)}?'
                      : 'Swap ${current.name} for',
                  controller: text,
                  hintText: 'Example: chicken adobo',
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) {
                    final typed = cleanName(text.text);
                    if (typed.isEmpty) return;
                    final match = meals.dishes
                        .where(
                          (d) => d.name.toLowerCase() == typed.toLowerCase(),
                        )
                        .firstOrNull;
                    put(
                      context,
                      setState,
                      match == null
                          ? (type: 'quick', ref: '', name: typed)
                          : (type: 'dish', ref: match.id, name: match.name),
                    );
                  },
                ),
                if (weekdaysInPlan.length > 1 &&
                    DateTime.parse(day).weekday <= 5) ...[
                  _gap(context),
                  SwitchRow(
                    label: weekdaysInPlan.length > 5
                        ? 'Same for every weekday'
                        : 'Same for ${_weekday(weekdaysInPlan.first)}–'
                              '${_weekday(weekdaysInPlan.last)}',
                    switchKey: const ValueKey('meals-slot-weekdays'),
                    note: 'One choice fills each of these days.',
                    value: weekdays,
                    onChanged: (v) => setState(() => weekdays = v),
                  ),
                ],
                if (cleanName(text.text).isEmpty &&
                    meals.dishes.isNotEmpty) ...[
                  _gap(context),
                  SearchPickerField(
                    key: const ValueKey('meals-slot-browse'),
                    label: 'Or pick from your recipes',
                    value: null,
                    hintText: 'Your recipes',
                    options: [for (final d in meals.dishes) (d.id, d.name)],
                    onChanged: (id) => put(context, setState, (
                      type: 'dish',
                      ref: id,
                      name: meals.dish(id)?.name ?? 'Recipe',
                    )),
                  ),
                ] else
                  Suggestions(
                    meals: meals,
                    text: text.text,
                    ingredients: false,
                    newWords: 'A new recipe · add its ingredients later',
                    onPick: (p) => put(context, setState, p),
                  ),
              ],
            ),
          );
        },
      ),
    ),
    extra: current == null
        ? null
        : ModalAction(
            'Remove from this meal',
            destructive: true,
            onPressed: () async {
              await meals.changeSlots(plan, [day], meal!, remove: current.id);
              return true;
            },
          ),
  );
}

/// How many batches of a recipe a plan cooks.
Future<void> openBatches(
  BuildContext context, {
  required MealsSource meals,
  required MealPlan plan,
  required ListItem item,
}) async {
  final d = meals.dish(item.fields['dish'] ?? '');
  final c = TextEditingController(text: item.fields['batches'] ?? '1');
  String? error;
  StateSetter? redraw;
  final s = meals.servingsOf(plan, item);
  await showAdaptiveModal<void>(
    context,
    title: 'Batches of ${d?.name ?? 'this recipe'}',
    purpose: ModalPurpose.choice,
    body: _Owns(
      [c],
      StatefulBuilder(
        builder: (context, setState) => CompactForm(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Redraw(setState, (x) => redraw = x),
              HelpTextField(
                key: const ValueKey('meals-batches'),
                label: 'How many batches',
                controller: c,
                errorText: error,
                input: FieldInput.wholeNumber,
                keyboardType: TextInputType.number,
                helper:
                    '${d?.servings ?? 1} servings a batch · '
                    '${s.needed} ${s.needed == 1 ? 'meal' : 'meals'} planned',
              ),
            ],
          ),
        ),
      ),
    ),
    primary: ModalAction(
      'Save',
      onPressed: () async {
        final v = c.text.trim();
        error = listValueOk('count', v) ? null : 'From 1.';
        redraw?.call(() {});
        if (error != null) return false;
        await meals.setBatches(item, int.parse(v));
        return true;
      },
    ),
  );
}

/// The plan's name and cook day.
Future<void> openPlanDetails(
  BuildContext context, {
  required MealsSource meals,
  required MealPlan plan,
}) async {
  final name = TextEditingController(text: plan.name);
  var cook = plan.cookDays.firstOrNull ?? shiftDay(plan.start, -1);
  String? error;
  StateSetter? redraw;
  await showAdaptiveModal<void>(
    context,
    title: 'Plan details',
    purpose: ModalPurpose.choice,
    body: _Owns(
      [name],
      StatefulBuilder(
        builder: (context, setState) => CompactForm(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Redraw(setState, (x) => redraw = x),
              HelpTextField(
                helper: 'What you’ll see it as.',
                key: const ValueKey('meals-plan-name'),
                label: 'Name',
                controller: name,
                errorText: error,
                textCapitalization: TextCapitalization.sentences,
              ),
              _gap(context),
              DateField(
                key: const ValueKey('meals-plan-cook'),
                label: 'Cook on',
                value: DateTime.parse(cook),
                helper: 'It shows on the Calendar, and can remind you.',
                onChanged: (v) => setState(() {
                  if (v != null) cook = dayText(v);
                }),
              ),
            ],
          ),
        ),
      ),
    ),
    primary: ModalAction(
      'Save',
      onPressed: () async {
        final n = cleanName(name.text);
        error = n.isEmpty
            ? 'Give the plan a name.'
            : listValueOk('name', n)
            ? null
            : 'Keep it under 200 characters.';
        redraw?.call(() {});
        if (error != null) return false;
        await meals.savePlanDetails(plan, {'name': n, 'cookDays': cook});
        return true;
      },
    ),
  );
}

// Adding ingredients to a grocery list (picked 24 November): one sheet,
// the list as a dropdown, then every ingredient ticked, to untick what's
// already at home.

/// A plan's ingredients onto a grocery list.
Future<void> openAddIngredients(
  BuildContext context, {
  required PrototypeSession session,
  required MealPlan plan,
}) => openAddToGroceryList(context, session: session, plan: plan);

/// A plan's (× batches) or one recipe's ingredients onto a grocery list.
Future<void> openAddToGroceryList(
  BuildContext context, {
  required PrototypeSession session,
  MealPlan? plan,
  Dish? dish,
}) async {
  final meals = mealsOf(session);
  final needs = plan != null ? meals.needsFor(plan) : meals.needsForDish(dish!);
  if (needs.isEmpty) {
    mealsToast(
      context,
      plan != null
          ? 'Nothing to add yet: this plan’s recipes have no ingredients.'
          : 'Nothing to add yet: this recipe has no ingredients.',
    );
    return;
  }
  final key = GlobalKey<_AddToListState>();
  await showAdaptiveModal<void>(
    context,
    title: 'Add to a grocery list',
    purpose: ModalPurpose.choice,
    body: _AddToList(
      key: key,
      session: session,
      plan: plan,
      dish: dish,
      needs: needs,
    ),
    primary: ModalAction(
      'Add to the list',
      onPressed: () async => await key.currentState?.add() ?? false,
    ),
  );
}

class _AddToList extends StatefulWidget {
  const _AddToList({
    super.key,
    required this.session,
    required this.plan,
    required this.dish,
    required this.needs,
  });
  final PrototypeSession session;
  final MealPlan? plan;
  final Dish? dish;
  final List<Need> needs;
  @override
  State<_AddToList> createState() => _AddToListState();
}

class _AddToListState extends State<_AddToList> {
  MealsSource get meals => mealsOf(widget.session);
  String get from => widget.plan?.id ?? widget.dish!.id;
  String get what => widget.plan?.name ?? widget.dish!.name;

  /// The open list chosen, or '' for a new one.
  late String pick = () {
    final g = meals.groceries;
    return g.open.isEmpty
        ? ''
        : g.shownFor(widget.session.groceryNext)?.id ?? g.open.first.id;
  }();
  late final newName = TextEditingController(text: what);

  /// Lines left out, by their place in the review. Both views share it.
  final off = <int>{};
  bool byRecipe = false;
  String? problem, nameError;

  @override
  void dispose() {
    newName.dispose();
    super.dispose();
  }

  List<MergeLine> get lines => meals.reviewNeeds(
    widget.needs,
    pick.isEmpty ? null : meals.groceries.list(pick),
  );

  bool _tooBig(MergeLine l) =>
      l.note?.endsWith('too large an amount to add') == true;

  List<MergeLine> ticked(List<MergeLine> all) => [
    for (final (n, l) in all.indexed)
      if (!off.contains(n) && !_tooBig(l)) l,
  ];

  Future<bool> add() async {
    final all = lines;
    final chosen = ticked(all);
    final name = cleanName(newName.text);
    setState(() {
      problem = null;
      nameError = pick.isNotEmpty || listValueOk('name', name)
          ? null
          : 'Give the new list a name.';
    });
    if (nameError != null) return false;
    if (chosen.isEmpty) {
      setState(() => problem = 'Tick at least one ingredient, or Cancel.');
      return false;
    }
    try {
      final g = meals.groceries;
      final id = await meals.addLines(
        from: from,
        lines: chosen,
        list: pick.isEmpty ? null : g.list(pick),
        newName: name,
      );
      if (mounted) {
        mealsToast(
          context,
          '${chosen.length} ${chosen.length == 1 ? 'item' : 'items'} on '
          '${g.list(id)?.name ?? 'the list'}.',
        );
      }
      return true;
    } catch (e) {
      setState(() => problem = _problem(e));
      return false;
    }
  }

  void toggle(int n) =>
      setState(() => off.contains(n) ? off.remove(n) : off.add(n));

  /// What happens to a line, in words.
  String happens(MergeLine l) => switch (l.kind) {
    MergeKind.merged when l.into != null && l.amount.isNotEmpty =>
      '${amountWords(l.into!.amount, l.into!.unit)} + ${l.added} → '
          '${amountWords(l.amount, l.unit)}',
    MergeKind.merged => 'Already on the list',
    MergeKind.separate => detailLine([
      if (amountWords(l.amount, l.unit).isNotEmpty)
        amountWords(l.amount, l.unit),
      'a separate line: the list has it in another unit',
    ]),
    MergeKind.added => detailLine([
      if (amountWords(l.amount, l.unit).isNotEmpty)
        amountWords(l.amount, l.unit),
      'added',
    ]),
  };

  Widget row(
    MergeLine l,
    int n,
    String title,
    String details, {
    String where = 'line',
  }) => CheckRow(
    key: ValueKey('meals-merge-$where-$n'),
    checkKey: ValueKey('meals-merge-tick-$where-$n'),
    title: title,
    details: [details, l.note ?? ''],
    checked: !off.contains(n) && !_tooBig(l),
    // Ticked means "add it", not "done": nothing is struck through.
    struck: false,
    onChanged: _tooBig(l) ? null : (_) => toggle(n),
    onTap: _tooBig(l) ? null : () => toggle(n),
  );

  Widget eyebrow(BuildContext context, String label) => Padding(
    padding: const EdgeInsets.only(top: Space.md, bottom: Space.xxs),
    child: Semantics(
      header: true,
      child: Text(
        label.toUpperCase(),
        semanticsLabel: label,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: CraftTheme.of(context).secondary),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final g = meals.groceries;
    final all = lines;
    // Merged first, then added, then separate lines.
    final order = [
      for (final k in const [
        MergeKind.merged,
        MergeKind.added,
        MergeKind.separate,
      ])
        for (final (n, l) in all.indexed)
          if (l.kind == k) n,
    ];
    final recipes = widget.plan == null
        ? const <(ListItem, Dish)>[]
        : [
            for (final i in widget.plan!.dishes)
              if (meals.dish(i.fields['dish'] ?? '') case final d?) (i, d),
          ];
    final chosen = ticked(all).length;
    return CompactForm(
      key: const ValueKey('meals-merge-review'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _notice(problem),
          OptionPicker<String>(
            key: const ValueKey('meals-add-list'),
            label: 'Grocery list',
            style: PickerStyle.dropdown,
            options: [
              for (final l in g.open)
                PickerOption(
                  value: l.id,
                  label: l.name,
                  description: '${l.items.length} items',
                ),
              const PickerOption(value: '', label: 'A new list'),
            ],
            value: pick,
            onChanged: (v) => setState(() {
              pick = v;
              off.clear();
            }),
          ),
          if (pick.isEmpty) ...[
            _gap(context),
            HelpTextField(
              helper: 'What you’ll see it as, like "Weekly groceries".',
              key: const ValueKey('meals-add-new-name'),
              label: 'New list’s name',
              controller: newName,
              errorText: nameError,
              textCapitalization: TextCapitalization.sentences,
            ),
          ],
          _gap(context),
          _muted(
            context,
            'From $what · $chosen of ${all.length} ticked. Untick what you '
            'already have at home.',
          ),
          Wrap(
            spacing: Space.md,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              CardLink(
                'Select all',
                key: const ValueKey('meals-merge-all'),
                chevron: false,
                onPressed: () => setState(off.clear),
              ),
              CardLink(
                'Select none',
                key: const ValueKey('meals-merge-none'),
                chevron: false,
                onPressed: () => setState(
                  () => off.addAll([for (var n = 0; n < all.length; n++) n]),
                ),
              ),
              if (recipes.length > 1)
                MiniSegmented<bool>(
                  key: const ValueKey('meals-merge-view'),
                  label: 'Show',
                  options: const [(false, 'Ingredients'), (true, 'By recipe')],
                  selected: byRecipe,
                  onSelected: (v) => setState(() => byRecipe = v),
                ),
            ],
          ),
          if (!byRecipe || recipes.length < 2)
            for (final n in order) row(all[n], n, all[n].name, happens(all[n]))
          else
            for (final (item, d) in recipes) ...[
              eyebrow(context, '${d.name} ×${item.fields['batches'] ?? '1'}'),
              for (final (n, l) in all.indexed)
                for (final (k, need) in l.needs.indexed)
                  if (need.dish == d.name)
                    row(
                      l,
                      n,
                      need.name,
                      where: '${item.id}-$k',
                      detailLine([
                        if (need.amount != null)
                          amountWords(need.amount!.text(3), need.unit),
                        switch (l.kind) {
                          MergeKind.merged when l.amount.isNotEmpty =>
                            'merges: ${amountWords(l.amount, l.unit)}',
                          MergeKind.merged => 'already on the list',
                          MergeKind.added =>
                            l.needs.length > 1
                                ? 'added: ${amountWords(l.amount, l.unit)} in all'
                                : 'added',
                          MergeKind.separate => 'a separate line',
                        },
                      ]),
                    ),
            ],
        ],
      ),
    );
  }
}

/// Hands a [StatefulBuilder]'s setState to code outside it (a modal's
/// action), so errors set there show.
class _Redraw extends StatelessWidget {
  const _Redraw(this.setState, this.keep);
  final StateSetter setState;
  final void Function(StateSetter) keep;
  @override
  Widget build(BuildContext context) {
    keep(setState);
    return const SizedBox.shrink();
  }
}

/// Owns a sheet's controllers and disposes them when the sheet is really
/// gone, after its closing animation, not when its result comes back.
class _Owns extends StatefulWidget {
  const _Owns(this.notifiers, this.child);
  final List<ChangeNotifier> notifiers;
  final Widget child;
  @override
  State<_Owns> createState() => _OwnsState();
}

class _OwnsState extends State<_Owns> {
  @override
  void dispose() {
    for (final n in widget.notifiers) {
      n.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
