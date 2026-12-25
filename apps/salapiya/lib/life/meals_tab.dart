import 'dart:async';

import 'package:flutter/material.dart';

import '../app/demo_routes.dart';
import '../app/overview_cards.dart' show civilLabel;
import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../lists/list_kinds.dart' show listValueOk;
import '../local/finance_domain.dart' show LocalRuleException, civilToday;
import '../local/local_store.dart' show ListItem;
import '../prototype/scenarios.dart';
import 'groceries_data.dart' show cleanName, groceryUnits, foodNamed;
import 'meals_forms.dart';
import 'meals_math.dart';
import 'life_hub.dart' show lifeHubOf;
import 'meals_source.dart';
import 'life_formulas.dart';

// Ways in. The screens say Recipe and Ingredient (picked 24 November); the
// code keeps the kinds' names, Dish and Food.

Future<void> openMealPlan(
  BuildContext context,
  PrototypeSession session,
  String id,
) => openDemoPage<void>(
  context,
  MealPlanPage(session: session, id: id),
  'life/meals/plan',
  title: mealsOf(session).plan(id)?.name ?? 'Meal prep',
);

Future<void> openDish(
  BuildContext context,
  PrototypeSession session,
  String id,
) => openDemoPage<void>(
  context,
  DishPage(session: session, id: id),
  'life/meals/recipe',
  title: mealsOf(session).dish(id)?.name ?? 'Recipe',
);

void openDishes(BuildContext context, PrototypeSession session) => unawaited(
  openDemoPage<void>(
    context,
    DishesPage(session: session),
    'life/meals/recipes',
    title: 'Recipes',
  ),
);

void openFoods(BuildContext context, PrototypeSession session) => unawaited(
  openDemoPage<void>(
    context,
    FoodsPage(session: session),
    'life/meals/ingredients',
    title: 'Your ingredients',
  ),
);

void openMealPrep(BuildContext context, PrototypeSession session) => unawaited(
  openDemoPage<void>(
    context,
    MealPrepPage(session: session),
    'life/meals/prep',
    title: 'Meal prep',
  ),
);

void openFoodWeek(
  BuildContext context,
  PrototypeSession session, {
  String? day,
}) => unawaited(
  openDemoPage<void>(
    context,
    FoodWeekPage(session: session, day: day ?? civilToday()),
    'life/meals/week',
    title: 'What I ate',
  ),
);

void openFoodDay(BuildContext context, PrototypeSession session, String day) =>
    unawaited(
      openDemoPage<void>(
        context,
        FoodDayPage(session: session, day: day),
        'life/meals/day',
        title: civilLabel(day),
      ),
    );

/// Add a recipe (New, the Recipes card): its name, then its page.
Future<void> addDish(BuildContext context, PrototypeSession session) async {
  final id = await openNewRecipe(context, meals: mealsOf(session));
  if (id == null || !context.mounted) return;
  unawaited(openDish(context, session, id));
}

/// New meal prep: which week, then its page to fill in.
Future<void> newMealPlan(BuildContext context, PrototypeSession session) async {
  final id = await openNewPlan(context, meals: mealsOf(session));
  if (id == null || !context.mounted) return;
  unawaited(openMealPlan(context, session, id));
}

/// The header's caption on Meals: today in calories, in arithmetic only.
String mealsCaption(MealsSource m, String today) {
  final total = m.dayTotal(today);
  if (total == null) return 'Nothing logged today';
  final kcal = total['calories'].value;
  if (kcal == null) return 'Today’s total is incomplete';
  final target = m.targetOn(today)['calories'];
  return target == null
      ? '${kcalText(kcal)} kcal today'
      : '${targetWords(kcal, target).used} today';
}

String _problem(Object e) => e is LocalRuleException
    ? e.message
    : 'That didn’t save. Your meals are unchanged.';

/// "Mon 23".
String shortDay(String day) {
  final d = DateTime.parse(day);
  const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  return '${names[d.weekday - 1]} ${d.day}';
}

/// "23–29 Nov", "30 Nov – 6 Dec".
String weekWords(String monday) {
  final a = DateTime.parse(monday), b = DateTime.parse(shiftDay(monday, 6));
  String m(DateTime d) => DateField.monthName(d.month);
  return a.month == b.month
      ? '${a.day}–${b.day} ${m(b)}'
      : '${a.day} ${m(a)} – ${b.day} ${m(b)}';
}

/// "520 kcal a serving", or that it can't be added up yet.
String perServingWords(MealsSource m, Dish d) {
  if (d.ingredients.isEmpty) return 'No ingredients yet';
  final v = m.nutritionOf(d).perServing['calories'].value;
  return v == null ? 'Calories incomplete' : '${kcalText(v)} kcal a serving';
}

Widget _eyebrow(BuildContext context, String label, {Widget? trailing}) {
  final words = Semantics(
    header: true,
    child: Text(
      label.toUpperCase(),
      semanticsLabel: label,
      style: Theme.of(context).textTheme.labelSmall
          ?.copyWith(color: CraftTheme.of(context).secondary),
    ),
  );
  return Padding(
    padding: const EdgeInsets.only(top: Space.md, bottom: Space.xxs),
    child: trailing == null
        ? Align(alignment: AlignmentDirectional.centerStart, child: words)
        : LabelAmount(label: words, amount: trailing),
  );
}

Text _muted(BuildContext context, String words, {Key? key}) => Text(
  words,
  key: key,
  style: Theme.of(context).textTheme.bodySmall
      ?.copyWith(color: CraftTheme.of(context).secondary),
);

/// The plan Meal prep shows: the one covering today, else the next to
/// start, else the latest.
MealPlan? currentPlan(MealsSource m, String today) =>
    m.plans.where((p) => p.covers(today) && p.start.isNotEmpty).firstOrNull ??
    (m.plans.where((p) => p.start.compareTo(today) > 0).toList()
          ..sort((a, b) => a.start.compareTo(b.start)))
        .firstOrNull ??
    m.plans.firstOrNull;

/// A plan's dates: "23–29 Nov" for a week from a Monday, else the whole
/// range, "7 Dec – 3 Jan".
String planRange(MealPlan p) {
  if (p.start.isEmpty || p.end.isEmpty) return '';
  if (DateTime.parse(p.start).weekday == 1 && p.end == shiftDay(p.start, 6)) {
    return weekWords(p.start);
  }
  String day(String x) {
    final d = DateTime.parse(x);
    return '${d.day} ${DateField.monthName(d.month)}';
  }

  return '${day(p.start)} – ${day(p.end)}';
}

/// "23–29 Nov · cook Sun 22".
String planWhen(MealPlan p) => detailLine([
  if (planRange(p).isNotEmpty) planRange(p),
  if (p.cookDays.isNotEmpty) 'cook ${p.cookDays.map(shortDay).join(', ')}',
]);

/// "Cook 3 batches · 12 servings for 10 meals · 2 to spare".
String cookWords(MealsSource m, MealPlan p, ListItem item) {
  final d = m.dish(item.fields['dish'] ?? '');
  final batches = int.tryParse(item.fields['batches'] ?? '') ?? 1;
  final s = m.servingsOf(p, item);
  final spare = s.made - s.needed;
  return detailLine([
    'Cook $batches ${batches == 1 ? 'batch' : 'batches'}',
    if (d != null)
      '${s.made} ${s.made == 1 ? 'serving' : 'servings'} for '
          '${s.needed} ${s.needed == 1 ? 'meal' : 'meals'}',
    if (spare > 0) '$spare to spare',
    if (spare < 0) '${-spare} short',
  ]);
}

Widget _pageAction(
  BuildContext context,
  String label,
  IconData icon,
  Key key,
  VoidCallback onPressed,
) => isDesktop(context)
    ? AppButton.secondary(label, key: key, onPressed: onPressed)
    : AppIconButton(key: key, icon: icon, tooltip: label, onPressed: onPressed);

// How it's worked out (14.5). Calories aren't amounts, so Hide amounts
// leaves them; a day or week that doesn't add up has nothing to explain.

/// A day's calories against its target; null when they don't add up.
List<FormulaLine>? dayLinesOf(MealsSource m, String day) {
  final total = m.dayTotal(day)?['calories'].value;
  if (total == null) return null;
  return dayFormulas(
    entries: [
      for (final e in m.entriesOn(day))
        entryNutrition(e.title, e.fields)['calories'].value ?? Exact.zero,
    ],
    total: total,
    target: m.targetOn(day)['calories'],
  );
}

/// Opens a day's lines; null when they don't add up.
VoidCallback? dayFormulasOf(
  BuildContext context,
  MealsSource m,
  String day, {
  required String title,
  VoidCallback? seeAll,
}) {
  final lines = dayLinesOf(m, day);
  if (lines == null) return null;
  return () =>
      showFormulas(context, title: title, seeAll: seeAll, lines: lines);
}

/// A week's average over the days that add up; null with none.
VoidCallback? weekFormulasOf(
  BuildContext context,
  Iterable<FigureTotal?> days, {
  required String title,
  VoidCallback? seeAll,
}) {
  final avg = averageOf(days);
  final average = avg.average;
  if (average == null) return null;
  return () => showFormulas(
    context,
    title: title,
    seeAll: seeAll,
    lines: weekFormulas(
      counted: [for (final d in days) ?d?.value],
      average: average,
      leftOut: avg.leftOut,
    ),
  );
}

// A day's log.

/// A day of what I ate: where it stands against the target, the "What did
/// you eat?" field, then Breakfast, Lunch, Dinner and Snacks with their
/// entries and anything a plan puts there, to log in one tap. Four columns
/// when wide.
class DayLog extends StatelessWidget {
  const DayLog({super.key, required this.session, required this.day});
  final PrototypeSession session;
  final String day;

  @override
  Widget build(BuildContext context) {
    final m = mealsOf(session);
    final text = Theme.of(context).textTheme;
    final c = CraftTheme.of(context);
    final total = m.dayTotal(day);
    final target = m.targetOn(day);
    final kcal = total?['calories'];
    final kcalTarget = target['calories'];
    final head = <Widget>[];
    if (total == null) {
      head.add(
        Text(
          kcalTarget == null
              ? 'Nothing logged yet'
              : 'Nothing logged yet · target ${kcalText(kcalTarget)} kcal',
          key: const ValueKey('meals-day-figure'),
          style: text.titleMedium,
        ),
      );
    } else if (kcal!.value case final used?) {
      final w = kcalTarget == null ? null : targetWords(used, kcalTarget);
      head.add(
        LabelAmount(
          label: Text(
            w?.used ?? '${kcalText(used)} kcal',
            key: const ValueKey('meals-day-figure'),
            style: text.titleMedium,
          ),
          amount: w == null
              ? const SizedBox.shrink()
              : Text(w.left!, style: text.bodyMedium),
        ),
      );
      if (kcalTarget != null && !kcalTarget.isZero) {
        final fraction =
            used.scaled(1).toDouble() / kcalTarget.scaled(1).toDouble();
        head
          ..add(const SizedBox(height: Space.xs))
          ..add(
            Semantics(
              label: w!.used,
              child: SlimBar(fraction: fraction, track: c.surface),
            ),
          );
      }
    } else {
      head
        ..add(
          Text(
            'Incomplete',
            key: const ValueKey('meals-day-figure'),
            style: text.titleMedium,
          ),
        )
        ..add(
          _muted(context, incompleteWords('calories', kcal, part: 'entry')),
        );
    }
    if (total != null) {
      final macros = [
        for (final k in figures.skip(1))
          if (target[k] != null ||
              m.entriesOn(day).any((e) => (e.fields[k] ?? '').isNotEmpty))
            switch (total[k].value) {
              final v? =>
                '${figureLabels[k]} ${gramsText(v)} g'
                    '${target[k] == null ? '' : ' of ${gramsText(target[k]!)} g'}',
              null => '${figureLabels[k]}: incomplete',
            },
      ];
      if (macros.isNotEmpty) {
        head
          ..add(const SizedBox(height: Space.xs))
          ..add(
            _muted(
              context,
              detailLine(macros),
              key: const ValueKey('meals-day-macros'),
            ),
          );
      }
    }

    final entries = m.entriesOn(day);
    final planned = m.toLogOn(day);
    Widget section(String meal) {
      final mine = [
        for (final e in entries)
          if (e.fields['meal'] == meal) e,
      ];
      final plan = [
        for (final p in planned)
          if (p.meal == meal) p,
      ];
      // Rows are inset by their own padding; everything else in the meal
      // takes the same inset, so the heading sits over the names.
      Widget inset(Widget child) => Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: ListRow.horizontalPadding,
        ),
        child: child,
      );
      return Column(
        key: ValueKey('meals-section-$meal'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          inset(_eyebrow(context, mealLabels[meal]!)),
          for (final e in mine) EntryRow(session: session, entry: e),
          for (final p in plan)
            inset(
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: CardLink(
                  'I ate the planned ${p.dish?.name ?? 'recipe'}',
                  key: ValueKey('meals-log-plan-$meal-${p.item.id}'),
                  onPressed: () async {
                    try {
                      await m.logPlanned(day, p);
                    } catch (e) {
                      if (context.mounted) mealsToast(context, _problem(e));
                    }
                  },
                ),
              ),
            ),
          if (mine.isEmpty && plan.isEmpty)
            inset(_muted(context, 'Nothing yet')),
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, box) {
        final wide = !narrowAt(
          context,
          box.maxWidth,
          tableBase + Space.xxxl * 5,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...head,
            const SizedBox(height: Space.md),
            WhatDidYouEat(session: session, day: day),
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (n, meal) in mealKeys.indexed) ...[
                    if (n > 0) const SizedBox(width: Space.lg),
                    Expanded(child: section(meal)),
                  ],
                ],
              )
            else
              for (final meal in mealKeys) section(meal),
          ],
        );
      },
    );
  }
}

/// One thing I ate: what, how much, and its calories; a tap edits it.
class EntryRow extends StatelessWidget {
  const EntryRow({super.key, required this.session, required this.entry});
  final PrototypeSession session;
  final ListItem entry;
  @override
  Widget build(BuildContext context) {
    final f = entry.fields;
    final servings = f['servings'] ?? '';
    final detail = switch (f['type']) {
      'dish' => servings == '1' ? '1 serving' : '$servings servings',
      'food' => amountWords(f['amount'] ?? '', f['unit'] ?? ''),
      _ => '',
    };
    final kcal = Exact.nutri(f['calories'] ?? '');
    return AdaptiveRow(
      key: ValueKey('meals-entry-${entry.id}'),
      title: entry.title,
      subtitle: detail.isEmpty ? null : detail,
      // A meal is a quarter of the card on Windows: the calories stay on
      // the name's line there, and drop under it only with large text.
      narrowBelow: Space.xxxl * 4,
      trailing: Text(
        kcal == null ? 'No calories' : '${kcalText(kcal)} kcal',
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
      ),
      onTap: () => openLogFood(context, session: session, entry: entry),
    );
  }
}

// The tab.

/// Life › Meals: what I ate today first, full width, with its "What did you
/// eat?" field, then This week, Meal prep and Recipes. A phone shows the
/// day, This week's average, then the rest as links to their pages.
class LifeMealsTab extends StatelessWidget {
  const LifeMealsTab({super.key, required this.session});
  final PrototypeSession session;
  @override
  Widget build(BuildContext context) {
    final m = mealsOf(session);
    return ListenableBuilder(
      listenable: Listenable.merge([session, m]),
      builder: (context, _) {
        if (!m.ready) return const LoadingSkeleton.card(label: 'your meals');
        final today = civilToday();
        final windows = isDesktop(context);
        final checks = m.groceries.mealChecks.length;
        final open = lifeHubOf(session).openProfile;
        final notice = checks == 0
            ? null
            : InlineNotice(
                checks == 1
                    ? 'One change didn’t reach your account, so it isn’t '
                          'shown here. It’s kept on this device; you choose '
                          'what happens.'
                    : '$checks changes didn’t reach your account, so they '
                          'aren’t shown here. They’re kept on this device; you '
                          'choose what happens.',
                key: const ValueKey('meals-checks'),
                title: 'Changes to check',
                tone: NoticeTone.warning,
                action: open == null
                    ? null
                    : AppButton.secondary(
                        'Check them',
                        key: const ValueKey('meals-open-checks'),
                        onPressed: () => open('Connection'),
                      ),
              );
        // The Life tour's steps (1.0), named as the cards' keys are.
        Widget target(String id, Widget card) =>
            TourTarget(id: id, child: card);
        final todayCard = target(
          'meals-today',
          OverviewCard(
            key: const ValueKey('meals-today'),
            title: 'What I ate today',
            caption: civilLabel(today),
            accent: true,
            info: dayFormulasOf(
              context,
              m,
              today,
              title: 'What I ate today',
              seeAll: () => openFoodDay(context, session, today),
            ),
            trailing: CardLink(
              'Daily target',
              key: const ValueKey('meals-target'),
              onPressed: () => openTargetForm(context, meals: m, day: today),
            ),
            child: DayLog(session: session, day: today),
          ),
        );
        final week = target(
          'meals-week',
          _WeekCard(session: session, today: today, lines: windows),
        );
        if (!windows) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (notice != null) ...[
                notice,
                SizedBox(height: Space.cardGapOf(context)),
              ],
              todayCard,
              SizedBox(height: Space.cardGapOf(context)),
              week,
              SizedBox(height: Space.cardGapOf(context)),
              target(
                'meals-places',
                _MealsPlaces(session: session, today: today),
              ),
            ],
          );
        }
        final prep = target(
          'meals-prep',
          _PrepCard(session: session, today: today),
        );
        final dishes = target('meals-dishes', _DishesCard(session: session));
        final grid = DashboardGrid(
          cards: [
            (todayCard, 12, 12),
            (week, 4, 12),
            (prep, 4, 12),
            (dishes, 4, 12),
          ],
          stacked: [todayCard, week, prep, dishes],
        );
        return notice == null
            ? grid
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  notice,
                  SizedBox(height: Space.cardGapOf(context)),
                  grid,
                ],
              );
      },
    );
  }
}

/// This week: the average over the days that add up, and on Windows each
/// day's calories.
class _WeekCard extends StatelessWidget {
  const _WeekCard({
    required this.session,
    required this.today,
    required this.lines,
  });
  final PrototypeSession session;
  final String today;
  final bool lines;
  @override
  Widget build(BuildContext context) {
    final m = mealsOf(session);
    final monday = weekStart(today);
    final days = [for (var i = 0; i < 7; i++) shiftDay(monday, i)];
    final totals = {for (final d in days) d: m.dayTotal(d)?['calories']};
    final avg = averageOf(totals.values);
    final text = Theme.of(context).textTheme;
    return OverviewCard(
      key: const ValueKey('meals-week'),
      title: 'This week',
      caption: weekWords(monday),
      info: weekFormulasOf(
        context,
        totals.values,
        title: 'This week',
        seeAll: () => openFoodWeek(context, session, day: today),
      ),
      trailing: CardLink(
        'See week',
        key: const ValueKey('meals-see-week'),
        onPressed: () => openFoodWeek(context, session, day: today),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            avg.average == null
                ? 'No full days yet'
                : '${kcalText(avg.average!)} kcal a day',
            key: const ValueKey('meals-week-average'),
            style: text.titleMedium,
          ),
          _muted(context, averageWords(avg)),
          if (lines) ...[
            const SizedBox(height: Space.sm),
            for (final d in days)
              if (d.compareTo(today) <= 0)
                LabelAmount(
                  label: Text(shortDay(d), style: text.bodyMedium),
                  amount: Text(switch (totals[d]) {
                    null => '—',
                    final t => switch (t.value) {
                      final v? => kcalText(v),
                      null => 'Incomplete',
                    },
                  }, style: text.bodyMedium),
                ),
          ],
        ],
      ),
    );
  }
}

/// "over 4 days · 1 incomplete day left out".
String averageWords(({Exact? average, int counted, int leftOut}) a) =>
    detailLine([
      if (a.counted > 0) 'over ${a.counted} ${a.counted == 1 ? 'day' : 'days'}',
      if (a.counted == 0 && a.leftOut == 0)
        'Log what you eat to see a day’s total',
      if (a.leftOut > 0)
        '${a.leftOut} incomplete ${a.leftOut == 1 ? 'day' : 'days'} left out',
    ]);

class _PrepCard extends StatelessWidget {
  const _PrepCard({required this.session, required this.today});
  final PrototypeSession session;
  final String today;
  @override
  Widget build(BuildContext context) {
    final m = mealsOf(session);
    final p = currentPlan(m, today);
    final text = Theme.of(context).textTheme;
    final make = AppButton.secondary(
      'New meal prep',
      key: const ValueKey('meals-prep-new'),
      expand: true,
      onPressed: () => newMealPlan(context, session),
    );
    return OverviewCard(
      key: const ValueKey('meals-prep'),
      title: 'Meal prep',
      rowsFirst: p != null,
      trailing: m.plans.length < 2
          ? null
          : CardLink(
              'All plans',
              key: const ValueKey('meals-prep-all'),
              onPressed: () => openMealPrep(context, session),
            ),
      child: p == null
          ? EmptyState(
              icon: Icons.kitchen_outlined,
              title: 'No meal prep yet',
              message:
                  'Pick the days, then fill their meals with what you’ll cook.',
              action: AppButton(
                'New meal prep',
                key: const ValueKey('meals-prep-new'),
                onPressed: () => newMealPlan(context, session),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListGroup(
                  children: [
                    AdaptiveRow(
                      key: const ValueKey('meals-prep-open'),
                      title: p.name,
                      subtitle: planWhen(p),
                      onTap: () => openMealPlan(context, session, p.id),
                    ),
                  ],
                ),
                _eyebrow(context, 'To cook'),
                // The eyebrow sits close to rows; plain lines need air.
                const SizedBox(height: Space.xs),
                if (p.dishes.isEmpty)
                  _muted(
                    context,
                    'Nothing planned yet. Open the plan to fill it.',
                  ),
                for (final i in p.dishes)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Space.xs),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          m.dish(i.fields['dish'] ?? '')?.name ?? 'A recipe',
                          style: text.bodyMedium,
                        ),
                        _muted(context, cookWords(m, p, i)),
                      ],
                    ),
                  ),
                const SizedBox(height: Space.sm),
                make,
              ],
            ),
    );
  }
}

/// A phone's ways into Meals' pages (picked 24 November): a card of rows,
/// each with an icon, what's there and a chevron, so they can't be missed.
class _MealsPlaces extends StatelessWidget {
  const _MealsPlaces({required this.session, required this.today});
  final PrototypeSession session;
  final String today;
  @override
  Widget build(BuildContext context) {
    final m = mealsOf(session);
    final p = currentPlan(m, today);
    String count(int n, String one, String many) => '$n ${n == 1 ? one : many}';
    return PlacesCard(
      key: const ValueKey('meals-places'),
      places: [
        (
          key: const ValueKey('meals-prep-link'),
          icon: Icons.kitchen_outlined,
          title: 'Meal prep',
          line: p == null
              ? 'Plan the cooking for a week or more'
              : detailLine([p.name, planWhen(p)]),
          onTap: () => openMealPrep(context, session),
        ),
        (
          key: const ValueKey('meals-dishes-link'),
          icon: Icons.menu_book_outlined,
          title: 'Recipes',
          line: m.dishes.isEmpty
              ? 'What you cook, with its calories added up'
              : count(m.dishes.length, 'recipe', 'recipes'),
          onTap: () => openDishes(context, session),
        ),
        (
          key: const ValueKey('meals-foods-link'),
          icon: Icons.egg_outlined,
          title: 'Your ingredients',
          line: m.foods.isEmpty
              ? 'Each with its calories, typed once'
              : count(m.foods.length, 'ingredient', 'ingredients'),
          onTap: () => openFoods(context, session),
        ),
      ],
    );
  }
}

class _DishesCard extends StatelessWidget {
  const _DishesCard({required this.session});
  final PrototypeSession session;
  @override
  Widget build(BuildContext context) {
    final m = mealsOf(session);
    return OverviewCard(
      key: const ValueKey('meals-dishes'),
      title: 'Recipes',
      rowsFirst: m.dishes.isNotEmpty,
      caption: m.dishes.isEmpty
          ? null
          : '${m.dishes.length} ${m.dishes.length == 1 ? 'recipe' : 'recipes'}',
      trailing: CardLink(
        m.dishes.isEmpty ? 'Add a recipe' : 'All recipes',
        key: const ValueKey('meals-dishes-all'),
        onPressed: () => m.dishes.isEmpty
            ? addDish(context, session)
            : openDishes(context, session),
      ),
      child: m.dishes.isEmpty
          ? const EmptyState(
              icon: Icons.menu_book_outlined,
              title: 'No recipes yet',
              message: 'A recipe adds up its ingredients’ calories for you.',
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListGroup(
                  children: [
                    for (final d in m.dishes.take(4))
                      AdaptiveRow(
                        key: ValueKey('meals-dish-row-${d.id}'),
                        title: d.name,
                        subtitle: perServingWords(m, d),
                        onTap: () => openDish(context, session, d.id),
                      ),
                  ],
                ),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: CardLink(
                    'Your ingredients',
                    key: const ValueKey('meals-dishes-foods'),
                    onPressed: () => openFoods(context, session),
                  ),
                ),
              ],
            ),
    );
  }
}

// Pages.

/// Every recipe, with its calories a serving.
class DishesPage extends StatelessWidget {
  const DishesPage({super.key, required this.session});
  final PrototypeSession session;
  @override
  Widget build(BuildContext context) {
    final m = mealsOf(session);
    return ListenableBuilder(
      listenable: Listenable.merge([session, m]),
      builder: (context, _) => SectionPage(
        title: 'Recipes',
        caption:
            '${m.dishes.length} ${m.dishes.length == 1 ? 'recipe' : 'recipes'}',
        actions: [
          _pageAction(
            context,
            'Add a recipe',
            Icons.add,
            const ValueKey('meals-add-dish'),
            () => addDish(context, session),
          ),
        ],
        child: OverviewCard(
          key: const ValueKey('meals-dishes-page'),
          title: 'Your recipes',
          caption: 'What you cook. Each adds up its ingredients.',
          trailing: CardLink(
            'Your ingredients',
            key: const ValueKey('meals-dishes-page-foods'),
            onPressed: () => openFoods(context, session),
          ),
          child: m.dishes.isEmpty
              ? const EmptyState(
                  icon: Icons.menu_book_outlined,
                  title: 'No recipes yet',
                  message:
                      'A recipe adds up its ingredients’ calories for you.',
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ListGroup(
                      children: [
                        for (final d in m.dishes)
                          AdaptiveRow(
                            key: ValueKey('meals-dishes-row-${d.id}'),
                            title: d.name,
                            subtitle: detailLine([
                              'Makes ${d.servings}',
                              perServingWords(m, d),
                              ...d.tags,
                            ]),
                            onTap: () => openDish(context, session, d.id),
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

/// Your ingredients: each with its calories, typed once.
class FoodsPage extends StatelessWidget {
  const FoodsPage({super.key, required this.session});
  final PrototypeSession session;
  @override
  Widget build(BuildContext context) {
    final m = mealsOf(session);
    return ListenableBuilder(
      listenable: Listenable.merge([session, m.groceries]),
      builder: (context, _) {
        final foods = m.foods;
        return SectionPage(
          title: 'Your ingredients',
          caption:
              '${foods.length} ${foods.length == 1 ? 'ingredient' : 'ingredients'}',
          actions: [
            _pageAction(
              context,
              'Add an ingredient',
              Icons.add,
              const ValueKey('meals-add-food'),
              () => openIngredientNumbers(context, meals: m),
            ),
          ],
          child: OverviewCard(
            key: const ValueKey('meals-foods-page'),
            title: 'Your ingredients',
            caption:
                'What recipes are made of, or what you eat on its own. '
                'Groceries remembers their prices here too.',
            child: foods.isEmpty
                ? const EmptyState(
                    icon: Icons.egg_outlined,
                    title: 'No ingredients yet',
                    message:
                        'They come with your recipes, or add one with its '
                        'calories.',
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ListGroup(
                        children: [
                          for (final f in foods)
                            AdaptiveRow(
                              key: ValueKey('meals-food-row-${f.id}'),
                              title: f.title,
                              subtitle: ingredientLine(f.fields),
                              onTap: () => openIngredientNumbers(
                                context,
                                meals: m,
                                food: f,
                              ),
                            ),
                        ],
                      ),
                      const ListEnd(),
                    ],
                  ),
          ),
        );
      },
    );
  }
}

/// A recipe (picked 24 November) works like a grocery list: Add an
/// ingredient first (Enter adds and keeps the field), then a row per
/// ingredient with its calories or "Add calories", then the whole recipe
/// and a serving. Steps and notes under it.
class DishPage extends StatelessWidget {
  const DishPage({super.key, required this.session, required this.id});
  final PrototypeSession session;
  final String id;
  @override
  Widget build(BuildContext context) {
    final m = mealsOf(session);
    return ListenableBuilder(
      listenable: Listenable.merge([session, m]),
      builder: (context, _) {
        final d = m.dish(id);
        if (d == null) {
          return const SectionPage(
            title: 'Recipe',
            child: EmptyState(
              title: 'This recipe is gone',
              message: 'It was deleted, here or on another device.',
            ),
          );
        }
        final text = Theme.of(context).textTheme;
        final n = m.nutritionOf(d);
        final whole = n.whole['calories'].value;
        final serving = n.perServing['calories'].value;
        final ingredients = OverviewCard(
          key: const ValueKey('meals-dish-ingredients'),
          title: 'Ingredients',
          // Only once the calories add up; until then the card names what's
          // missing.
          info: whole == null || serving == null || d.ingredients.isEmpty
              ? null
              : () => showFormulas(
                  context,
                  title: 'Ingredients',
                  lines: recipeFormulas(
                    ingredients: d.ingredients.length,
                    whole: figureText('calories', whole),
                    serving: figureText('calories', serving),
                    servings: d.servings,
                  ),
                ),
          trailing: d.ingredients.isEmpty
              ? null
              : CardLink(
                  'Add to a grocery list',
                  key: const ValueKey('meals-dish-to-list'),
                  onPressed: () =>
                      openAddToGroceryList(context, session: session, dish: d),
                ),
          caption:
              'Makes ${d.servings} '
              '${d.servings == 1 ? 'serving' : 'servings'}',
          accent: true,
          child: _RecipeIngredients(session: session, dish: d),
        );
        final steps = OverviewCard(
          key: const ValueKey('meals-dish-steps'),
          title: 'Steps and notes',
          trailing: CardLink(
            d.steps.isEmpty && d.notes.isEmpty ? 'Add' : 'Edit',
            key: const ValueKey('meals-dish-steps-edit'),
            onPressed: () => openRecipeDetails(context, meals: m, dish: d),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (stepLines(d.steps).isEmpty)
                Text('No steps yet.', style: text.bodyMedium)
              else
                for (final (n, line) in stepLines(d.steps).indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Space.xs),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: Space.xl,
                          child: Text('${n + 1}.', style: text.titleSmall),
                        ),
                        Expanded(child: Text(line, style: text.bodyMedium)),
                      ],
                    ),
                  ),
              if (d.notes.isNotEmpty) ...[
                const SizedBox(height: Space.sm),
                _muted(context, d.notes),
              ],
            ],
          ),
        );
        return SectionPage(
          title: d.name,
          caption: detailLine(['Recipe', ...d.tags]),
          actions: [
            _pageAction(
              context,
              'Recipe details',
              Icons.edit_outlined,
              const ValueKey('meals-edit-dish'),
              () => openRecipeDetails(context, meals: m, dish: d),
            ),
            CardMenu(
              tooltip: 'More for this recipe',
              items: [
                DeleteMenuItem(
                  key: const ValueKey('meals-delete-dish'),
                  label: 'Delete recipe',
                  onPressed: () => _deleteDish(context, m, d),
                ),
              ],
            ),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ingredients,
              SizedBox(height: Space.cardGapOf(context)),
              steps,
              const ListEnd(),
            ],
          ),
        );
      },
    );
  }
}

Future<void> _deleteDish(BuildContext context, MealsSource m, Dish d) async {
  final used = m.plans.where(
    (p) => p.dishes.any((i) => i.fields['dish'] == d.id),
  );
  final yes = await showAppDialog<bool>(
    context,
    title: 'Delete ${d.name}?',
    body: Text(
      used.isEmpty
          ? 'Your ingredients and what you ate stay.'
          : 'It’s planned in ${used.map((p) => p.name).join(', ')}, which '
                'will show it as a recipe that’s gone. Your ingredients and '
                'what you ate stay.',
    ),
    primary: const ModalAction('Delete recipe', value: true, destructive: true),
  );
  if (yes != true || !context.mounted) return;
  try {
    await m.deleteDish(d);
    if (context.mounted) Navigator.of(context).maybePop();
  } catch (e) {
    if (context.mounted) mealsToast(context, _problem(e));
  }
}

/// The recipe's add row, its ingredients and its totals.
class _RecipeIngredients extends StatefulWidget {
  const _RecipeIngredients({required this.session, required this.dish});
  final PrototypeSession session;
  final Dish dish;
  @override
  State<_RecipeIngredients> createState() => _RecipeIngredientsState();
}

class _RecipeIngredientsState extends State<_RecipeIngredients> {
  final name = TextEditingController();
  final amount = TextEditingController();
  final unit = TextEditingController();
  final focus = FocusNode();
  String? nameError, amountError, unitError;
  bool busy = false;

  @override
  void dispose() {
    name.dispose();
    amount.dispose();
    unit.dispose();
    focus.dispose();
    super.dispose();
  }

  MealsSource get m => mealsOf(widget.session);

  Future<void> add() async {
    final n = cleanName(name.text);
    final a = amount.text.trim(), u = unit.text.trim();
    setState(() {
      nameError = n.isEmpty
          ? 'Type an ingredient.'
          : listValueOk('name', n)
          ? null
          : 'Keep it under 200 characters.';
      amountError = a.isEmpty || Exact.qty(a) != null
          ? null
          : 'Like 1.5, up to three decimals.';
      unitError = listValueOk('unit', u) ? null : 'A short word, like kg.';
    });
    if (busy || nameError != null || amountError != null || unitError != null) {
      return;
    }
    setState(() => busy = true);
    try {
      await m.addIngredient(widget.dish, name: n, amount: a, unit: u);
      name.clear();
      amount.clear();
      unit.clear();
    } catch (e) {
      if (mounted) setState(() => nameError = _problem(e));
    }
    if (!mounted) return;
    setState(() => busy = false);
    focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.dish;
    final text = Theme.of(context).textTheme;
    final n = m.nutritionOf(d);
    final nameField = HelpTextField(
      key: const ValueKey('meals-add-ingredient'),
      label: 'Ingredient',
      required: true,
      controller: name,
      focusNode: focus,
      errorText: nameError,
      hintText: 'Example: chicken thighs',
      textCapitalization: TextCapitalization.sentences,
      textInputAction: TextInputAction.done,
      onChanged: (v) {
        // A known ingredient brings its usual unit.
        final known = foodNamed(m.foods, v);
        if (known != null && unit.text.isEmpty) {
          unit.text = known.fields['unit'] ?? '';
        }
      },
      onSubmitted: (_) => add(),
    );
    final qty = QuantityField(
      amount: amount,
      unit: unit,
      units: groceryUnits,
      errorText: amountError,
      unitError: unitError,
    );
    final button = AppButton(
      'Add',
      key: const ValueKey('meals-add-ingredient-button'),
      onPressed: add,
    );
    String figure(String k, FigureTotal t) => switch (t.value) {
      final v? => figureText(k, v),
      null => 'incomplete',
    };
    final missing = {
      for (final k in figures)
        for (final (name, gap) in n.whole[k].gaps)
          if (gap != Gap.numbers || k == 'calories') name: gapWords(gap, k),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CompactForm(
          child: LayoutBuilder(
            builder: (context, box) =>
                narrowAt(context, box.maxWidth, tableBase)
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      nameField,
                      SizedBox(height: CompactForm.fieldGap(context)),
                      qty,
                      SizedBox(height: CompactForm.fieldGap(context)),
                      button,
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 3, child: nameField),
                      const SizedBox(width: Space.md),
                      Expanded(flex: 3, child: qty),
                      const SizedBox(width: Space.md),
                      BesideFields(child: button),
                    ],
                  ),
          ),
        ),
        if (d.ingredients.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: Space.md),
            child: _muted(
              context,
              'Type each ingredient with how much the recipe uses. Its '
              'calories are asked once, then reused.',
            ),
          )
        else ...[
          const SizedBox(height: Space.sm),
          ListGroup(
            children: [
              for (final i in d.ingredients)
                _IngredientRow(session: widget.session, item: i),
            ],
          ),
          const SizedBox(height: Space.sm),
          LabelAmount(
            label: Text('Whole recipe', style: text.bodyMedium),
            amount: Text(
              figure('calories', n.whole['calories']),
              style: text.bodyMedium,
            ),
          ),
          LabelAmount(
            key: const ValueKey('meals-per-serving'),
            label: Text('A serving', style: text.titleSmall),
            amount: Text(
              figure('calories', n.perServing['calories']),
              style: text.titleSmall,
            ),
          ),
          if (n.perServing['calories'].complete)
            _muted(
              context,
              detailLine([
                for (final k in figures.skip(1))
                  if (n.perServing[k].value case final v?)
                    '${figureLabels[k]} ${gramsText(v)} g',
              ]),
            ),
          if (missing.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: Space.sm),
              child: _muted(
                context,
                key: const ValueKey('meals-dish-incomplete'),
                'Calories can’t be added up until '
                '${missing.length == 1 ? 'this has' : 'these have'} them: '
                '${[for (final e in missing.entries) '${e.key} (${e.value})'].join(', ')}.',
              ),
            ),
        ],
      ],
    );
  }
}

/// One ingredient: its amount, and its calories in the recipe, or a link
/// to add them. A tap opens it.
class _IngredientRow extends StatelessWidget {
  const _IngredientRow({required this.session, required this.item});
  final PrototypeSession session;
  final ListItem item;
  @override
  Widget build(BuildContext context) {
    final m = mealsOf(session);
    final n = m.ingredientNutrition(item);
    final kcal = n['calories'];
    final food = m.foodOf(item.fields);
    final noNumbers = food == null || (food.fields['basis'] ?? '').isEmpty;
    final amount = amountWords(
      item.fields['amount'] ?? '',
      item.fields['unit'] ?? '',
    );
    return AdaptiveRow(
      key: ValueKey('meals-ingredient-${item.id}'),
      title: item.title,
      subtitle: amount.isEmpty ? 'How much? Tap to add' : amount,
      narrowBelow: titleBase,
      trailing: noNumbers
          ? CardLink(
              'Add calories',
              key: ValueKey('meals-fix-${item.title}'),
              onPressed: () => openIngredientNumbers(
                context,
                meals: m,
                food: food,
                name: item.title,
                unit: item.fields['unit'] ?? '',
              ),
            )
          : Text(switch (kcal.value) {
              final v? => '${kcalText(v)} kcal',
              null =>
                kcal.gaps.first.$2 == Gap.unit ? 'Unit doesn’t match' : '—',
            }),
      onTap: () => openIngredientSheet(context, meals: m, item: item),
    );
  }
}

/// All meal prep plans, the latest first.
class MealPrepPage extends StatelessWidget {
  const MealPrepPage({super.key, required this.session});
  final PrototypeSession session;
  @override
  Widget build(BuildContext context) {
    final m = mealsOf(session);
    return ListenableBuilder(
      listenable: Listenable.merge([session, m]),
      builder: (context, _) => SectionPage(
        title: 'Meal prep',
        caption: '${m.plans.length} ${m.plans.length == 1 ? 'plan' : 'plans'}',
        actions: [
          _pageAction(
            context,
            'New meal prep',
            Icons.add,
            const ValueKey('meals-new-plan'),
            () => newMealPlan(context, session),
          ),
        ],
        child: OverviewCard(
          key: const ValueKey('meals-plans-page'),
          title: 'Your plans',
          child: m.plans.isEmpty
              ? const EmptyState(
                  icon: Icons.kitchen_outlined,
                  title: 'No meal prep yet',
                  message:
                      'Pick a week, then fill its meals with what you’ll cook.',
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ListGroup(
                      children: [
                        for (final p in m.plans)
                          AdaptiveRow(
                            key: ValueKey('meals-plan-row-${p.id}'),
                            title: p.name,
                            subtitle: planWhen(p),
                            onTap: () => openMealPlan(context, session, p.id),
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

/// A meal prep plan (picked 24 November) is its days, to fill in: tap a
/// meal and type or pick a recipe; a meal holds several. A plan longer than
/// a week shows one week at a time (third review), with ‹ › between them.
/// Then what to cook, with batches worked out, and Add to a grocery list.
class MealPlanPage extends StatefulWidget {
  const MealPlanPage({super.key, required this.session, required this.id});
  final PrototypeSession session;
  final String id;
  @override
  State<MealPlanPage> createState() => _MealPlanPageState();
}

class _MealPlanPageState extends State<MealPlanPage> {
  /// The week on show; null until the plan is read (then the one with
  /// today in it, else the first).
  int? onWeek;

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final m = mealsOf(session);
    return ListenableBuilder(
      listenable: Listenable.merge([session, m]),
      builder: (context, _) {
        final p = m.plan(widget.id);
        if (p == null) {
          return const SectionPage(
            title: 'Meal prep',
            child: EmptyState(
              title: 'This plan is gone',
              message: 'It was deleted, here or on another device.',
            ),
          );
        }
        final all = p.days;
        final weeks = [
          for (var i = 0; i < all.length; i += 7)
            all.sublist(i, (i + 7).clamp(0, all.length)),
        ];
        final today = civilToday();
        final now =
            (onWeek ??
                    weeks.indexWhere((w) => w.contains(today)).clamp(0, 9999))
                .clamp(0, weeks.isEmpty ? 0 : weeks.length - 1);
        final shown = weeks.isEmpty ? const <String>[] : weeks[now];
        final many = weeks.length > 1;
        final cook = p.cookDays.firstOrNull;
        String day(String x) {
          final d = DateTime.parse(x);
          return '${d.day} ${DateField.monthName(d.month)}';
        }

        final span = shown.isEmpty
            ? ''
            : shown.length == 1
            ? day(shown.first)
            : DateTime.parse(shown.first).month ==
                  DateTime.parse(shown.last).month
            ? '${DateTime.parse(shown.first).day}–${day(shown.last)}'
            : '${day(shown.first)} – ${day(shown.last)}';
        final week = OverviewCard(
          key: const ValueKey('meals-plan-week'),
          title: many ? 'Week ${now + 1} of ${weeks.length}' : 'The week',
          caption: detailLine([if (many) span, 'Tap a meal to plan it']),
          accent: true,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (many) ...[
                AppIconButton(
                  key: const ValueKey('meals-plan-week-previous'),
                  icon: Icons.chevron_left,
                  tooltip: 'Previous week',
                  onPressed: now == 0
                      ? null
                      : () => setState(() => onWeek = now - 1),
                ),
                AppIconButton(
                  key: const ValueKey('meals-plan-week-next'),
                  icon: Icons.chevron_right,
                  tooltip: 'Next week',
                  onPressed: now == weeks.length - 1
                      ? null
                      : () => setState(() => onWeek = now + 1),
                ),
                const SizedBox(width: Space.sm),
              ],
              CardLink(
                cook == null ? 'Set a cook day' : 'Cook on ${shortDay(cook)}',
                key: const ValueKey('meals-plan-cook-day'),
                onPressed: () => openPlanDetails(context, meals: m, plan: p),
              ),
            ],
          ),
          child: _PlanWeek(session: session, plan: p, days: shown),
        );
        final add = AppButton(
          'Add to a grocery list',
          key: const ValueKey('meals-plan-add'),
          expand: !isDesktop(context),
          onPressed: () =>
              openAddIngredients(context, session: session, plan: p),
        );
        final cooking = OverviewCard(
          key: const ValueKey('meals-plan-servings'),
          title: 'What to cook',
          caption: 'For the whole plan. Batches are worked out from the meals.',
          info: p.dishes.isEmpty
              ? null
              : () => showFormulas(
                  context,
                  title: 'What to cook',
                  lines: cookFormulas([
                    for (final i in p.dishes)
                      if (m.dish(i.fields['dish'] ?? '') case final d?)
                        (
                          d.name,
                          d.servings,
                          int.tryParse(i.fields['batches'] ?? '') ?? 1,
                          m.servingsOf(p, i).made,
                          m.servingsOf(p, i).needed,
                        ),
                  ]),
                ),
          child: p.dishes.isEmpty
              ? _muted(context, 'Plan a meal above and it shows here.')
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ListGroup(
                      children: [
                        for (final i in p.dishes)
                          AdaptiveRow(
                            key: ValueKey('meals-plan-dish-${i.id}'),
                            title:
                                m.dish(i.fields['dish'] ?? '')?.name ??
                                'A recipe that’s gone',
                            subtitle: cookWords(m, p, i),
                            narrowBelow: titleBase,
                            trailing: CardLink(
                              'Change',
                              key: ValueKey('meals-plan-batches-${i.id}'),
                              onPressed: () => openBatches(
                                context,
                                meals: m,
                                plan: p,
                                item: i,
                              ),
                            ),
                            onTap: m.dish(i.fields['dish'] ?? '') == null
                                ? null
                                : () => openDish(
                                    context,
                                    session,
                                    i.fields['dish']!,
                                  ),
                          ),
                      ],
                    ),
                    const SizedBox(height: Space.md),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: add,
                    ),
                  ],
                ),
        );
        return SectionPage(
          title: p.name,
          caption: detailLine([
            'Meal prep',
            if (planRange(p).isNotEmpty) planRange(p),
            if (many) '${weeks.length} weeks',
          ]),
          actions: [
            CardMenu(
              tooltip: 'More for this plan',
              items: [
                MenuItemButton(
                  key: const ValueKey('meals-edit-plan'),
                  leadingIcon: const Icon(Icons.edit_outlined),
                  onPressed: () => openPlanDetails(context, meals: m, plan: p),
                  child: const Text('Name and cook day'),
                ),
                DeleteMenuItem(
                  key: const ValueKey('meals-delete-plan'),
                  label: 'Delete plan',
                  onPressed: () => _deletePlan(context, m, p),
                ),
              ],
            ),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              week,
              SizedBox(height: Space.cardGapOf(context)),
              cooking,
              const ListEnd(),
            ],
          ),
        );
      },
    );
  }
}

Future<void> _deletePlan(
  BuildContext context,
  MealsSource m,
  MealPlan p,
) async {
  final yes = await showAppDialog<bool>(
    context,
    title: 'Delete ${p.name}?',
    body: const Text(
      'Your recipes, grocery lists and what you ate stay. Items it added to '
      'a list stay there too.',
    ),
    primary: const ModalAction('Delete plan', value: true, destructive: true),
  );
  if (yes != true || !context.mounted) return;
  try {
    await m.deletePlan(p);
    if (context.mounted) Navigator.of(context).maybePop();
  } catch (e) {
    if (context.mounted) mealsToast(context, _problem(e));
  }
}

/// A week of a plan to fill in: days across and meals down when wide, each
/// meal its recipes and a + for another; a day at a time on a phone, a row
/// per recipe under its meal, with Add a meal.
class _PlanWeek extends StatelessWidget {
  const _PlanWeek({
    required this.session,
    required this.plan,
    required this.days,
  });
  final PrototypeSession session;
  final MealPlan plan;
  final List<String> days;
  @override
  Widget build(BuildContext context) {
    final m = mealsOf(session);
    final text = Theme.of(context).textTheme;
    final c = CraftTheme.of(context);
    String label(String k) => k == 'snack' ? 'Snack' : mealLabels[k]!;
    void open(String d, [String? meal, Dish? current]) => unawaited(
      openSlot(
        context,
        session: session,
        plan: plan,
        day: d,
        meal: meal,
        current: current,
      ),
    );
    return LayoutBuilder(
      builder: (context, box) {
        if (narrowAt(context, box.maxWidth, Space.xxxl * 2.5 * 8)) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final d in days) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: ListRow.horizontalPadding,
                  ),
                  child: _eyebrow(
                    context,
                    shortDay(d),
                    trailing: CardLink(
                      'Add a meal',
                      key: ValueKey('meals-plan-add-$d'),
                      icon: Icons.add,
                      chevron: false,
                      onPressed: () => open(d),
                    ),
                  ),
                ),
                ListGroup(
                  children: [
                    for (final k in mealKeys)
                      for (final (n, x) in m.inSlot(plan, d, k).indexed)
                        AdaptiveRow(
                          key: ValueKey('meals-plan-slot-$d-$k-$n'),
                          title: x.dish?.name ?? 'A recipe that’s gone',
                          subtitle: label(k),
                          onTap: () => open(d, k, x.dish),
                        ),
                  ],
                ),
              ],
            ],
          );
        }
        return Table(
          key: const ValueKey('meals-plan-grid'),
          defaultVerticalAlignment: TableCellVerticalAlignment.top,
          border: TableBorder(horizontalInside: BorderSide(color: c.divider)),
          columnWidths: const {0: IntrinsicColumnWidth()},
          children: [
            TableRow(
              children: [
                const SizedBox.shrink(),
                for (final d in days)
                  Padding(
                    padding: const EdgeInsets.all(Space.xs),
                    child: Text(
                      shortDay(d),
                      style: text.labelMedium?.copyWith(color: c.secondary),
                    ),
                  ),
              ],
            ),
            for (final k in mealKeys)
              TableRow(
                children: [
                  Padding(
                    padding: const EdgeInsetsDirectional.only(
                      top: Space.sm,
                      end: Space.md,
                    ),
                    child: Text(label(k), style: text.labelMedium),
                  ),
                  for (final d in days)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: Space.xxs),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final (n, x) in m.inSlot(plan, d, k).indexed)
                            CardLink(
                              x.dish?.name ?? 'A recipe that’s gone',
                              key: ValueKey('meals-plan-slot-$d-$k-$n'),
                              chevron: false,
                              onPressed: () => open(d, k, x.dish),
                            ),
                          AppIconButton(
                            key: ValueKey('meals-plan-slot-$d-$k'),
                            icon: Icons.add,
                            tooltip:
                                'Add to ${label(k).toLowerCase()} on '
                                '${shortDay(d)}',
                            onPressed: () => open(d, k),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
          ],
        );
      },
    );
  }
}

/// One day of what I ate, as a page, from the week.
class FoodDayPage extends StatelessWidget {
  const FoodDayPage({super.key, required this.session, required this.day});
  final PrototypeSession session;
  final String day;
  @override
  Widget build(BuildContext context) {
    final m = mealsOf(session);
    return ListenableBuilder(
      listenable: Listenable.merge([session, m]),
      builder: (context, _) => SectionPage(
        title: civilLabel(day),
        caption: 'What I ate',
        child: OverviewCard(
          key: const ValueKey('meals-day-page'),
          title: 'What I ate',
          accent: true,
          info: dayFormulasOf(context, m, day, title: 'What I ate'),
          trailing: CardLink(
            'Daily target',
            key: const ValueKey('meals-day-target'),
            onPressed: () => openTargetForm(context, meals: m, day: day),
          ),
          child: DayLog(session: session, day: day),
        ),
      ),
    );
  }
}

/// The week of what I ate (picked 23 November): a card per day, then the
/// week as bars against the target beside the average. A phone has the
/// cards two by two, then the average, and no chart.
class FoodWeekPage extends StatefulWidget {
  const FoodWeekPage({super.key, required this.session, required this.day});
  final PrototypeSession session;
  final String day;
  @override
  State<FoodWeekPage> createState() => _FoodWeekPageState();
}

class _FoodWeekPageState extends State<FoodWeekPage> {
  late String monday = weekStart(widget.day);

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final m = mealsOf(session);
    return ListenableBuilder(
      listenable: Listenable.merge([session, m]),
      builder: (context, _) {
        final today = civilToday();
        final days = [for (var i = 0; i < 7; i++) shiftDay(monday, i)];
        final totals = {for (final d in days) d: m.dayTotal(d)};
        final avg = averageOf([for (final d in days) totals[d]?['calories']]);
        final target = m.targetOn(today)['calories'];
        final windows = isDesktop(context);
        final text = Theme.of(context).textTheme;
        Widget dayCard(String d) {
          final t = totals[d];
          final kcal = t?['calories'].value;
          final tgt = m.targetOn(d)['calories'];
          return SurfaceCard(
            key: ValueKey('meals-week-day-$d'),
            onTap: () => openFoodDay(context, session, d),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  shortDay(d),
                  style: text.labelMedium?.copyWith(
                    color: CraftTheme.of(context).secondary,
                  ),
                ),
                const SizedBox(height: Space.xxs),
                Text(
                  t == null
                      ? '—'
                      : kcal == null
                      ? 'Incomplete'
                      : kcalText(kcal),
                  style: text.titleSmall,
                ),
                if (kcal != null && tgt != null && !tgt.isZero) ...[
                  const SizedBox(height: Space.xs),
                  SlimBar(
                    fraction:
                        kcal.scaled(1).toDouble() / tgt.scaled(1).toDouble(),
                  ),
                ],
                if (t != null)
                  for (final k in figures.skip(1))
                    if (t[k].value case final v?)
                      _muted(context, '${figureLabels[k]![0]} ${gramsText(v)}'),
              ],
            ),
          );
        }

        final cards = LayoutBuilder(
          builder: (context, box) {
            final gap = Space.cardGapOf(context);
            final perRow = narrowAt(context, box.maxWidth, Space.xxxl * 2.5 * 7)
                ? 2
                : 7;
            final rows = <List<String>>[
              for (var i = 0; i < 7; i += perRow)
                days.sublist(i, (i + perRow).clamp(0, 7)),
            ];
            return Column(
              key: const ValueKey('meals-week-days'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (n, row) in rows.indexed) ...[
                  if (n > 0) SizedBox(height: gap),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < perRow; i++) ...[
                          if (i > 0) SizedBox(width: gap),
                          Expanded(
                            child: i < row.length
                                ? dayCard(row[i])
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            );
          },
        );
        final average = OverviewCard(
          key: const ValueKey('meals-week-average-card'),
          title: 'Average',
          accent: true,
          info: weekFormulasOf(context, [
            for (final d in days) totals[d]?['calories'],
          ], title: 'Average'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                avg.average == null
                    ? 'No full days yet'
                    : '${kcalText(avg.average!)} kcal a day',
                style: text.titleMedium,
              ),
              _muted(context, averageWords(avg)),
              if (avg.counted > 0) ...[
                const SizedBox(height: Space.sm),
                for (final k in figures.skip(1))
                  if (averageOf([
                        for (final d in days)
                          if (totals[d]?['calories'].complete ?? false)
                            totals[d]![k],
                      ])
                      case (average: final v?, counted: final n, leftOut: _)
                      when n == avg.counted)
                    Text(
                      '${figureLabels[k]} ${gramsText(v)} g a day',
                      style: text.bodyMedium,
                    ),
              ],
            ],
          ),
        );
        final chart = OverviewCard(
          key: const ValueKey('meals-week-chart'),
          title: 'The week',
          caption: target == null
              ? 'Calories a day'
              : 'Calories a day · the line is ${kcalText(target)} kcal',
          child: OverviewBarChart(
            values: [
              for (final d in days)
                (totals[d]?['calories'].value ?? Exact.zero).scaled(2),
            ],
            target: target?.scaled(2),
            label: (i) => shortDay(days[i]).substring(0, 3),
            tooltip: (i) => switch (totals[days[i]]) {
              null => '${shortDay(days[i])}: nothing logged',
              final t => switch (t['calories'].value) {
                final v? => '${shortDay(days[i])}: ${kcalText(v)} kcal',
                null => '${shortDay(days[i])}: incomplete',
              },
            },
            semanticsLabel:
                'Calories each day of the week'
                '${target == null ? '' : ', against a target of ${kcalText(target)} kcal'}',
          ),
        );
        return SectionPage(
          title: 'What I ate',
          caption: weekWords(monday),
          actions: [
            AppIconButton(
              key: const ValueKey('meals-week-previous'),
              icon: Icons.chevron_left,
              tooltip: 'Previous week',
              onPressed: () => setState(() => monday = shiftDay(monday, -7)),
            ),
            AppIconButton(
              key: const ValueKey('meals-week-next'),
              icon: Icons.chevron_right,
              tooltip: 'Next week',
              onPressed: () => setState(() => monday = shiftDay(monday, 7)),
            ),
            _pageAction(
              context,
              'Log what you ate',
              Icons.add,
              const ValueKey('meals-week-log'),
              () => openLogFood(context, session: session),
            ),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              cards,
              SizedBox(height: Space.cardGapOf(context)),
              if (windows)
                DashboardGrid(
                  cards: [(chart, 8, 12), (average, 4, 12)],
                  stacked: [chart, average],
                )
              else
                average,
              const ListEnd(),
            ],
          ),
        );
      },
    );
  }
}
