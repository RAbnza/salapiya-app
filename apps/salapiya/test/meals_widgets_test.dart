import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/design_system/kit/kit.dart';
import 'package:salapiya/design_system/theme.dart';
import 'package:salapiya/features/finance/presentation/financial_widgets.dart';
import 'package:salapiya/features/life/presentation/life_screen.dart';
import 'package:salapiya/life/groceries_source.dart';
import 'package:salapiya/life/meals_source.dart';
import 'package:salapiya/life/meals_tab.dart';
import 'package:salapiya/local/finance_domain.dart' show civilToday;
import 'package:salapiya/prototype/scenarios.dart';

const windows = TargetPlatform.windows, android = TargetPlatform.android;

void main() {
  Future<void> app(
    WidgetTester tester,
    Widget child, {
    required TargetPlatform platform,
    required double width,
    double text = 1,
    Brightness brightness = Brightness.light,
    double height = 3600,
  }) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        themeAnimationDuration: Duration.zero,
        theme: SalapiyaTheme.build(brightness, platform: platform),
        home: FinancialEnvironment(
          production: true,
          child: MediaQuery(
            data: MediaQueryData(
              size: Size(width, height),
              textScaler: TextScaler.linear(text),
            ),
            child: child,
          ),
        ),
      ),
    );
    // The demo's sample is written on microtasks, one write after another.
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
  }

  Widget life(PrototypeSession session, [String initial = 'Meals']) => Scaffold(
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(Space.lg),
      child: LifeScreen(key: UniqueKey(), session: session, initial: initial),
    ),
  );

  PrototypeSession meals() {
    final session = PrototypeSession()..show = {'meals'};
    addTearDown(session.dispose);
    return session;
  }

  void clean(WidgetTester tester, String label) {
    final error = tester.takeException();
    expect(error, isNull, reason: '$label: $error');
  }

  String figure(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const ValueKey('meals-day-figure'))).data!;

  Finder tab(String label) => find.descendant(
    of: find.byKey(const ValueKey('life-tabs')),
    matching: find.text(label),
  );

  testWidgets('Meals is off until it is chosen', (tester) async {
    final session = PrototypeSession();
    addTearDown(session.dispose);
    await app(
      tester,
      life(session, 'Calendar'),
      platform: windows,
      width: 1440,
    );
    expect(tab('Meals'), findsNothing);
    session.setShow({'meals'});
    await tester.pump();
    await tester.pump();
    expect(tab('Meals'), findsOneWidget);
    clean(tester, 'off until chosen');
  });

  testWidgets('Windows opens on today, full width, then week, prep, dishes', (
    tester,
  ) async {
    final session = meals();
    await app(tester, life(session), platform: windows, width: 1440);
    for (final key in [
      'meals-today',
      'meals-week',
      'meals-prep',
      'meals-dishes',
      'meals-section-breakfast',
      'meals-section-lunch',
      'meals-section-dinner',
      'meals-section-snack',
    ]) {
      expect(find.byKey(ValueKey(key)), findsOneWidget, reason: key);
    }
    // 320 + 240.5, rounded only to show.
    expect(figure(tester), '561 of 1,800 kcal');
    // Four columns: the meals sit side by side.
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('meals-section-lunch'))).dy,
      tester
          .getTopLeft(find.byKey(const ValueKey('meals-section-breakfast')))
          .dy,
    );
    final today = tester.getRect(find.byKey(const ValueKey('meals-today')));
    final week = tester.getRect(find.byKey(const ValueKey('meals-week')));
    expect(week.top, greaterThan(today.bottom));
    expect(
      find.text('Log what you ate'),
      findsWidgets,
      reason: 'the header chip',
    );
    expect(find.text('What I ate today'), findsOneWidget);
    expect(find.text('Recipes'), findsWidgets);
    clean(tester, 'windows tab');
  });

  Future<void> type(WidgetTester tester, String key, String text) =>
      tester.enterText(
        find.descendant(
          of: find.byKey(ValueKey(key)),
          matching: find.byType(EditableText),
        ),
        text,
      );

  testWidgets('a phone logs something new by its name and calories', (
    tester,
  ) async {
    final session = meals();
    await app(tester, life(session), platform: android, width: 412);
    expect(find.byKey(const ValueKey('meals-prep-link')), findsOneWidget);
    expect(find.byKey(const ValueKey('meals-prep')), findsNothing);
    // No "quick", "food" or "dish" to choose: just what I ate.
    await type(tester, 'meals-what-did-you-eat', 'Banana');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('meals-suggest-new')));
    await tester.pumpAndSettle();
    expect(find.text('Not saved as a recipe or ingredient'), findsOneWidget);
    await type(tester, 'meals-log-calories', '105');
    await tester.tap(find.text('Log it'));
    await tester.pumpAndSettle();
    expect(figure(tester), '666 of 1,800 kcal');
    expect(find.text('Banana'), findsOneWidget);
    clean(tester, 'new name');
  });

  testWidgets('typing suggests my recipes; picking one asks only how much', (
    tester,
  ) async {
    final session = meals();
    await app(tester, life(session), platform: windows, width: 1440);
    final m = mealsOf(session);
    final rice = m.dishes.firstWhere((d) => d.name == 'Garlic rice');
    await type(tester, 'meals-what-did-you-eat', 'garlic');
    await tester.pump();
    expect(find.byKey(ValueKey('meals-suggest-${rice.id}')), findsOneWidget);
    expect(find.text('Recipe · 276 kcal a serving'), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('meals-suggest-${rice.id}')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('meals-log-servings')), findsOneWidget);
    expect(find.byKey(const ValueKey('meals-log-calories')), findsNothing);
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('meals-log-comes-to')))
          .data,
      contains('276'),
    );
    await tester.tap(find.text('Log it'));
    await tester.pumpAndSettle();
    // 560.5 + 276.
    expect(figure(tester), '837 of 1,800 kcal');
    clean(tester, 'suggestion');
  });

  testWidgets('a dish shows per serving, or says what it cannot add up', (
    tester,
  ) async {
    final session = meals();
    await app(tester, life(session), platform: windows, width: 1440);
    final m = mealsOf(session);
    final adobo = m.dishes.firstWhere((d) => d.name == 'Chicken adobo');
    await app(
      tester,
      Scaffold(
        body: DishPage(session: session, id: adobo.id),
      ),
      platform: windows,
      width: 1440,
    );
    expect(find.byKey(const ValueKey('meals-dish-incomplete')), findsOneWidget);
    expect(find.byKey(const ValueKey('meals-fix-Vinegar')), findsOneWidget);
    // Never a total that's too low.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('meals-per-serving')),
        matching: find.text('incomplete'),
      ),
      findsOneWidget,
    );

    final rice = m.dishes.firstWhere((d) => d.name == 'Garlic rice');
    await app(
      tester,
      Scaffold(
        body: DishPage(session: session, id: rice.id),
      ),
      platform: windows,
      width: 1440,
    );
    // 300 g of rice 390, 4 garlic 18, 2 eggs 144: 552 for 2 servings.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('meals-per-serving')),
        matching: find.text('276 kcal'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('meals-dish-incomplete')), findsNothing);
    // It works like a grocery list: type, then Add.
    await type(tester, 'meals-add-ingredient', 'Soy sauce');
    await type(tester, 'quantity-amount', '15');
    await type(tester, 'quantity-unit', 'ml');
    await tester.tap(find.byKey(const ValueKey('meals-add-ingredient-button')));
    await tester.pumpAndSettle();
    final soy = mealsOf(session)
        .dish(rice.id)!
        .ingredients
        .singleWhere((i) => i.title == 'Soy sauce');
    expect(
      find.descendant(
        of: find.byKey(ValueKey('meals-ingredient-${soy.id}')),
        matching: find.text('8 kcal'),
      ),
      findsOneWidget,
      reason: '53 kcal per 100 ml × 15 ml, rounded to show',
    );
    clean(tester, 'dish page');
  });

  testWidgets('a plan shows its week first, then servings made and needed', (
    tester,
  ) async {
    final session = meals();
    await app(tester, life(session), platform: windows, width: 1440);
    final p = mealsOf(session).plans.single;
    await app(
      tester,
      Scaffold(
        body: MealPlanPage(session: session, id: p.id),
      ),
      platform: windows,
      width: 1440,
    );
    expect(find.byKey(const ValueKey('meals-plan-grid')), findsOneWidget);
    expect(
      find.text(
        detailLine(['Cook 3 batches', '12 servings for 5 meals', '7 to spare']),
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        detailLine(['Cook 1 batch', '4 servings for 3 meals', '1 to spare']),
      ),
      findsOneWidget,
    );
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('meals-plan-week'))).dy,
      lessThan(
        tester.getTopLeft(find.byKey(const ValueKey('meals-plan-servings'))).dy,
      ),
    );
    clean(tester, 'plan page');
  });

  testWidgets('a plan fills by tapping meals; a new name makes a recipe', (
    tester,
  ) async {
    final session = meals();
    await app(tester, life(session), platform: windows, width: 1440);
    final m = mealsOf(session);
    final p = m.plans.single;
    final tue = shiftDay(p.start, 1);
    await app(
      tester,
      Scaffold(
        body: MealPlanPage(session: session, id: p.id),
      ),
      platform: windows,
      width: 1440,
    );
    // Tuesday's dinner is empty: plan Sinigang there, and on every weekday.
    await tester.tap(find.byKey(ValueKey('meals-plan-slot-$tue-dinner')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('meals-slot-weekdays')));
    await tester.pump();
    await type(tester, 'meals-slot-search', 'Sinigang');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('meals-suggest-new')));
    await tester.pumpAndSettle();
    final plan = mealsOf(session).plan(p.id)!;
    final sinigang = mealsOf(session).dishes
        .singleWhere((d) => d.name == 'Sinigang');
    final item = plan.dishes.singleWhere(
      (i) => i.fields['dish'] == sinigang.id,
    );
    // Mon to Fri dinners: sinigang joins tinola, which keeps its three.
    expect(item.fields['meals']!.split(','), hasLength(5));
    expect(item.fields['batches'], '2', reason: '5 meals, 4 a batch');
    final tinola = plan.dishes.singleWhere(
      (i) => m.dish(i.fields['dish'] ?? '')?.name == 'Tinola',
    );
    expect(tinola.fields['meals']!.split(','), hasLength(3));
    expect(m.inSlot(plan, p.start, 'dinner').map((x) => x.dish?.name), [
      'Tinola',
      'Sinigang',
    ], reason: 'a meal holds several recipes');
    expect(find.text('Sinigang'), findsWidgets);

    // A recipe in a meal comes out on its own.
    await tester.tap(
      find.byKey(ValueKey('meals-plan-slot-${p.start}-dinner-0')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove from this meal'));
    await tester.pumpAndSettle();
    expect(
      m.inSlot(m.plan(p.id)!, p.start, 'dinner').map((x) => x.dish?.name),
      ['Sinigang'],
    );
    clean(tester, 'fill the week');
  });

  CheckRow row(WidgetTester tester, String title) => tester.widget<CheckRow>(
    find.byWidgetPredicate((w) => w is CheckRow && w.title == title),
  );

  testWidgets('one sheet: the list as a dropdown, then everything ticked', (
    tester,
  ) async {
    final session = meals();
    await app(tester, life(session), platform: windows, width: 1440);
    final m = mealsOf(session);
    final p = m.plans.single;
    final g = groceriesOf(session);
    final weekly = g.open.firstWhere((l) => l.name == 'Weekly groceries');
    await app(
      tester,
      Scaffold(
        body: MealPlanPage(session: session, id: p.id),
      ),
      platform: windows,
      width: 1440,
    );
    await tester.tap(find.byKey(const ValueKey('meals-plan-add')));
    await tester.pumpAndSettle();
    expect(find.text('Add to a grocery list'), findsWidgets);
    expect(find.byKey(const ValueKey('meals-add-list')), findsOneWidget);
    expect(find.byType(RadioGroup<String>), findsNothing);
    // Chicken merges with the list's 1.5 kg; garlic (g there, pc here) and
    // soy sauce (pc there, ml here) stay separate lines.
    expect(find.text('1.5 kg + 3.75 kg → 5.25 kg'), findsOneWidget);
    expect(row(tester, 'Ginger').checked, isTrue);

    await tester.tap(find.text('By recipe'));
    await tester.pumpAndSettle();
    expect(find.text('CHICKEN ADOBO ×3'), findsOneWidget);
    expect(find.text('TINOLA ×1'), findsOneWidget);
    // Leave out the ginger here; the other view agrees.
    await tester.tap(
      find.byWidgetPredicate((w) => w is CheckRow && w.title == 'Ginger'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ingredients'));
    await tester.pumpAndSettle();
    expect(row(tester, 'Ginger').checked, isFalse);

    await tester.tap(find.text('Add to the list'));
    await tester.pumpAndSettle();
    final list = g.list(weekly.id)!;
    final chicken = list.items.where((i) => i.title == 'Chicken thighs');
    expect(chicken.single.fields['amount'], '5.25');
    expect(chicken.single.fields['unit'], 'kg');
    expect(chicken.single.fields['from'], '', reason: 'merged keeps its own');
    expect(list.items.where((i) => i.title == 'Ginger'), isEmpty);
    final vinegar = list.items.singleWhere((i) => i.title == 'Vinegar');
    expect(vinegar.fields['amount'], '300');
    expect(vinegar.fields['from'], p.id);
    expect(
      list.items.where((i) => i.title == 'Soy sauce').length,
      2,
      reason: 'the ml line sits beside the pc one',
    );
    clean(tester, 'merge');
  });

  testWidgets('a recipe goes to a list too, only what I tick', (tester) async {
    final session = meals();
    await app(tester, life(session), platform: windows, width: 1440);
    final m = mealsOf(session);
    final g = groceriesOf(session);
    final party = g.open.firstWhere((l) => l.name == 'Party supplies');
    final rice = m.dishes.firstWhere((d) => d.name == 'Garlic rice');
    await app(
      tester,
      Scaffold(
        body: DishPage(session: session, id: rice.id),
      ),
      platform: windows,
      width: 1440,
    );
    await tester.tap(find.byKey(const ValueKey('meals-dish-to-list')));
    await tester.pumpAndSettle();
    // Pick the party list from the dropdown.
    await tester.tap(find.byKey(const ValueKey('meals-add-list')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Party supplies').last);
    await tester.pumpAndSettle();
    // I have rice and eggs: none, then only the garlic.
    await tester.tap(find.byKey(const ValueKey('meals-merge-none')));
    await tester.pump();
    expect(row(tester, 'Rice').checked, isFalse);
    await tester.tap(
      find.byWidgetPredicate((w) => w is CheckRow && w.title == 'Garlic'),
    );
    await tester.pump();
    await tester.tap(find.text('Add to the list'));
    await tester.pumpAndSettle();
    final now = g.list(party.id)!;
    expect(now.items.map((i) => i.title), contains('Garlic'));
    expect(now.items.map((i) => i.title), isNot(contains('Rice')));
    final garlic = now.items.singleWhere((i) => i.title == 'Garlic');
    expect(garlic.fields['from'], rice.id);
    clean(tester, 'recipe to list');
  });

  testWidgets('steps one at a time, shown numbered', (tester) async {
    final session = meals();
    await app(tester, life(session), platform: windows, width: 1440);
    final m = mealsOf(session);
    final rice = m.dishes.firstWhere((d) => d.name == 'Garlic rice');
    await app(
      tester,
      Scaffold(
        body: DishPage(session: session, id: rice.id),
      ),
      platform: windows,
      width: 1440,
    );
    await tester.tap(find.byKey(const ValueKey('meals-edit-dish')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('meals-step-0')), findsOneWidget);
    await type(tester, 'meals-step-0', 'Fry the garlic');
    await tester.tap(find.byKey(const ValueKey('meals-step-add')));
    await tester.pump();
    await type(tester, 'meals-step-1', 'Add the rice');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(
      mealsOf(session).dish(rice.id)!.steps,
      'Fry the garlic\nAdd the rice',
    );
    expect(find.text('1.'), findsOneWidget);
    expect(find.text('2.'), findsOneWidget);
    expect(find.text('Add the rice'), findsOneWidget);
    clean(tester, 'steps');
  });

  testWidgets('a plan over custom dates', (tester) async {
    final session = meals();
    await app(tester, life(session), platform: windows, width: 1440);
    await app(
      tester,
      Scaffold(body: MealPrepPage(session: session)),
      platform: windows,
      width: 1440,
    );
    await tester.tap(find.byKey(const ValueKey('meals-new-plan')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Custom dates'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('meals-plan-from')), findsOneWidget);
    expect(find.byKey(const ValueKey('meals-plan-to')), findsOneWidget);
    await tester.tap(find.text('Make plan'));
    await tester.pumpAndSettle();
    final plans = mealsOf(session).plans;
    final made = plans.firstWhere((p) => p.days.length == 28);
    expect(made.name, contains('–'));
    // A long plan shows a week at a time.
    await app(
      tester,
      Scaffold(
        body: MealPlanPage(session: session, id: made.id),
      ),
      platform: windows,
      width: 1440,
    );
    expect(find.text('Week 1 of 4'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('meals-plan-week-next')));
    await tester.pump();
    expect(find.text('Week 2 of 4'), findsOneWidget);
    clean(tester, 'custom dates');
  });

  testWidgets('the week: day cards, then the chart beside the average', (
    tester,
  ) async {
    final session = meals();
    await app(tester, life(session), platform: windows, width: 1440);
    final today = civilToday();
    await app(
      tester,
      Scaffold(
        body: FoodWeekPage(session: session, day: today),
      ),
      platform: windows,
      width: 1440,
    );
    final monday = weekStart(today);
    for (var i = 0; i < 7; i++) {
      expect(
        find.byKey(ValueKey('meals-week-day-${shiftDay(monday, i)}')),
        findsOneWidget,
      );
    }
    expect(find.byKey(const ValueKey('meals-week-chart')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('meals-week-average-card')),
      findsOneWidget,
    );
    await app(
      tester,
      Scaffold(
        body: FoodWeekPage(session: session, day: today),
      ),
      platform: android,
      width: 412,
    );
    expect(find.byKey(const ValueKey('meals-week-chart')), findsNothing);
    clean(tester, 'week');
  });

  testWidgets('Other on a new ingredient opens its amount', (tester) async {
    final session = meals();
    await app(tester, life(session), platform: android, width: 412);
    await app(
      tester,
      Scaffold(body: FoodsPage(session: session)),
      platform: android,
      width: 412,
    );
    await tester.tap(find.byKey(const ValueKey('meals-add-food')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Other'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('meals-food-per')), findsOneWidget);
    clean(tester, 'other on a new ingredient');
  });

  testWidgets('a meal heading lines up with its entries', (tester) async {
    final session = meals();
    await app(tester, life(session), platform: windows, width: 1440);
    expect(
      tester.getTopLeft(find.text('BREAKFAST')).dx,
      tester.getTopLeft(find.text('Oatmeal with banana')).dx,
    );
    // The plan is a row in Meal prep, not a link on its own.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('meals-prep')),
        matching: find.byType(AdaptiveRow),
      ),
      findsOneWidget,
    );
    clean(tester, 'alignment');
  });

  testWidgets('a phone has a card of rows into the Meals pages', (
    tester,
  ) async {
    final session = meals();
    await app(tester, life(session), platform: android, width: 412);
    expect(find.byKey(const ValueKey('meals-places')), findsOneWidget);
    expect(find.text('3 recipes'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('meals-dishes-link')));
    await tester.pumpAndSettle();
    expect(find.byType(DishesPage), findsOneWidget);
    clean(tester, 'phone places');
  });

  testWidgets('every size, large text and dark: nothing overflows', (
    tester,
  ) async {
    for (final (platform, width) in const [
      (android, 320.0),
      (android, 412.0),
      (windows, 720.0),
      (windows, 1440.0),
    ]) {
      for (final text in const [1.0, 2.0]) {
        final session = meals();
        await app(
          tester,
          life(session),
          platform: platform,
          width: width,
          text: text,
          brightness: text == 2 ? Brightness.dark : Brightness.light,
        );
        expect(find.byKey(const ValueKey('meals-today')), findsOneWidget);
        clean(tester, '$platform $width ${text}x');
      }
    }
  });
}
