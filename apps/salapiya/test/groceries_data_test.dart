import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/app/history_data.dart';
import 'package:salapiya/features/life/presentation/life_screen.dart'
    show lifeShownTabs;
import 'package:salapiya/life/groceries_data.dart';
import 'package:salapiya/life/groceries_source.dart';
import 'package:salapiya/life/life_hub.dart';
import 'package:salapiya/life/meals_math.dart' show MergeKind;
import 'package:salapiya/life/meals_source.dart';
import 'package:salapiya/lists/list_kinds.dart';
import 'package:salapiya/onboarding/onboarding_data.dart';
import 'package:salapiya/prototype/scenarios.dart';

/// Hundred-millionths of a peso, as an estimate counts them.
BigInt units(String pesos) => priceCentavos(pesos)! * BigInt.from(1000000);

Map<String, String> item(
  String name, {
  String amount = '',
  String unit = '',
  String aisle = '',
  String price = '',
}) => itemFields('grocery', {
  'name': name,
  'amount': amount,
  'unit': unit,
  'aisle': aisle,
  'price': price,
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('exact amounts', () {
    test('quantities and prices are whole numbers underneath', () {
      expect(quantityMilli('1.5'), BigInt.from(1500));
      expect(quantityMilli('0.25'), BigInt.from(250));
      expect(quantityMilli('2'), BigInt.from(2000));
      expect(quantityMilli('1.2345'), isNull);
      expect(quantityMilli('-1'), isNull);
      expect(quantityMilli('01'), isNull);
      expect(priceCentavos('95.5'), BigInt.from(9550));
      expect(priceCentavos('180'), BigInt.from(18000));
      expect(priceCentavos('1.005'), isNull);
      // Big figures stay exact: no floating point anywhere.
      expect(
        lineEstimate(
          item('Bulk', amount: '999999999.999', price: '999999999999.99'),
        ),
        BigInt.parse('999999999999') *
            BigInt.parse('99999999999999') *
            BigInt.from(1000),
      );
    });

    test('a line is amount × price; no amount counts as one', () {
      expect(
        lineEstimate(item('Chicken', amount: '2', unit: 'kg', price: '180')),
        units('360'),
      );
      expect(lineEstimate(item('Soap', price: '89')), units('89'));
      expect(
        lineEstimate(item('Eggs', amount: '1', unit: 'dozen', price: '95')),
        units('95'),
      );
      expect(
        lineEstimate(item('Milk', amount: '1.5', unit: 'L', price: '105.50')),
        units('158.25'),
      );
    });

    test('g and ml are priced per kg and per L', () {
      expect(pricedUnit('g'), 'kg');
      expect(pricedUnit('ml'), 'L');
      expect(pricedUnit('pack'), 'pack');
      expect(priceLabel('g'), 'Price per kg');
      expect(priceLabel(''), 'Price each');
      expect(priceLabel('pc'), 'Price each');
      expect(
        lineEstimate(item('Garlic', amount: '250', unit: 'g', price: '140')),
        units('35'),
      );
      expect(
        lineEstimate(item('Cream', amount: '250', unit: 'ml', price: '200')),
        units('50'),
      );
    });

    test('no price, no estimate; nothing is guessed', () {
      expect(lineEstimate(item('Ice')), isNull);
      expect(lineEstimate(item('Ice', amount: '2')), isNull);
    });

    test('totals add exactly and round only to show', () {
      final e = Estimate.of([
        item('A', amount: '0.333', price: '99.99'),
        item('B', amount: '0.333', price: '99.99'),
        item('C'),
      ]);
      // 0.333 × 99.99 = 33.29667, twice: 66.59334 exactly.
      expect(e.exact, BigInt.from(6659334000));
      expect(e.centavos, BigInt.from(6659));
      expect(e.rounded, isTrue);
      expect(e.unpriced, 1);
      expect(e.lines, 2);
      final half = Estimate(BigInt.from(500000));
      expect(half.centavos, BigInt.one, reason: 'half a centavo rounds up');
      final exact = Estimate.of([
        item('Rice', amount: '5', unit: 'kg', price: '56'),
      ]);
      expect(exact.centavos, BigInt.from(28000));
      expect(exact.rounded, isFalse);
      expect(Estimate.of(const []).any, isFalse);
    });
  });

  group('lists', () {
    late MemoryGroceries g;
    setUp(() async {
      g = MemoryGroceries.sample('2026-11-20');
      await g.load();
    });
    tearDown(() => g.dispose());

    test('the sample: a trip tomorrow first, then an undated list', () {
      expect(g.open.map((l) => l.name), ['Weekly groceries', 'Party supplies']);
      expect(g.next!.name, 'Weekly groceries');
      expect(g.done.single.name, 'Last week');
      expect(g.usual, hasLength(5));
      expect(g.inUse, isTrue);
    });

    test('estimate and cart total of the next trip', () {
      final l = g.next!;
      expect(l.count, '4 of 10');
      // In the cart: bananas 90, eggs 95, milk 2 L × 105.50, rice 5 kg × 56.
      expect(l.cart.centavos, priceCentavos('676'));
      expect(l.cart.rounded, isFalse);
      // Everything priced: + onions 120, garlic 250 g at 140/kg, chicken
      // 1.5 kg × 220, pandesal 10 × 5, dish soap 89. Soy sauce has none.
      expect(l.estimate.centavos, priceCentavos('1300'));
      expect(l.estimate.unpriced, 1);
    });

    test('by aisle in store order; no aisle sits under Other', () {
      final groups = byAisle(g.next!.toGet);
      expect(groups.map((x) => x.$1), [
        'Produce',
        'Meat and seafood',
        'Bakery',
        'Pantry',
        'Household',
      ]);
      final party = byAisle(g.open[1].items);
      expect(party.single.$1, isNull, reason: 'no aisles, no headings');
    });

    test('a tick always applies and moves the item to the cart', () async {
      final l = g.next!;
      final onions = l.toGet.firstWhere((i) => i.title == 'Onions');
      final version = onions.version;
      await g.tick(onions, true);
      final now = g.next!.inCart.firstWhere((i) => i.title == 'Onions');
      expect(now.done, isTrue);
      expect(now.version, version, reason: 'a tick moves no version');
      await g.tick(now, false);
      expect(g.next!.toGet.map((i) => i.title), contains('Onions'));
    });

    test('a stale edit is refused; the tick still applies', () async {
      final l = g.next!;
      final eggs = l.items.firstWhere((i) => i.title == 'Eggs');
      await g.saveItem(l, eggs, {'notes': 'Brown'});
      expect(
        () => g.saveItem(l, eggs, {'notes': 'White'}),
        throwsA(isA<Object>()),
      );
      await g.tick(eggs, false);
    });

    test('new list from usual items, and Copy list', () async {
      final id = await g.newList(
        name: ' Next  week ',
        startWith: StartWith.usual,
      );
      final made = g.list(id)!;
      expect(made.name, 'Next week');
      expect(made.items.map((i) => i.title), g.usual.map((u) => u.title));
      expect(made.items.every((i) => !i.done), isTrue);
      final copy = g.list(await g.copyList(g.done.single))!;
      expect(copy.name, 'Last week');
      expect(copy.store, 'Puregold');
      expect(copy.done, isFalse);
      expect(copy.items.map((i) => i.title), ['Eggs', 'Rice', 'Coffee']);
      expect(copy.items.every((i) => !i.done), isTrue);
    });

    test('Add usual items skips what is already on the list', () {
      final picks = usualNotOn(g.usual, g.next!);
      expect(picks.map((u) => u.title), ['Bread', 'Coffee']);
    });

    test('Done shopping moves what is left to a new list', () async {
      final l = g.next!;
      final moved = await g.doneShopping(l, moveLeft: true);
      final done = g.list(l.id)!;
      expect(done.done, isTrue);
      expect(done.items, hasLength(4));
      expect(done.items.every((i) => i.done), isTrue);
      final rest = g.list(moved!)!;
      expect(rest.done, isFalse);
      expect(rest.name, 'Weekly groceries');
      expect(rest.items, hasLength(6));
      expect(g.next!.id, rest.id);
    });

    test('Log this trip links the saved expense in source', () async {
      final l = g.done.single;
      expect(l.logged, isEmpty);
      const record = '0f1e2d3c-4b5a-4968-8776-655443322110';
      await g.linkExpense(l.id, record);
      expect(g.list(l.id)!.logged, record);
      expect(listFieldsOk('grocery', 'list', g.list(l.id)!.doc.fields), isTrue);
    });

    test('Add to groceries goes on the next trip, or a new list', () async {
      expect(await g.addToGroceries('Vinegar'), 'Weekly groceries');
      final empty = MemoryGroceries();
      addTearDown(empty.dispose);
      await empty.load();
      expect(await empty.addToGroceries('Vinegar'), 'Groceries');
      expect(empty.next!.items.single.title, 'Vinegar');
    });

    test('the same-name check: case and spaces aside, other details too', () {
      final l = g.next!;
      final onions = l.items.firstWhere((i) => i.title == 'Onions');
      expect(itemsNamed(l.items, '  oNIONS ').map((i) => i.id), [onions.id]);
      expect(itemsNamed(l.items, 'Onions', except: onions.id), isEmpty);
      expect(itemsNamed(l.items, 'Onion'), isEmpty, reason: 'exact names');
      expect(
        sameDetails(onions.fields, {...onions.fields, 'name': 'x'}),
        isTrue,
      );
      expect(sameDetails(onions.fields, {'name': 'Onions'}), isFalse);
      // Edit items: only a name a new or renamed row shares counts.
      expect(repeatedNames(['Eggs', 'Milk', 'eggs ', ''], touched: {2}), {
        'Eggs': [1, 3],
      });
      expect(repeatedNames(['Eggs', 'eggs'], touched: const {}), isEmpty);
    });

    test('Next trip shows the picked list while it is open', () async {
      final party = g.open[1];
      expect(g.shownFor(null)!.id, g.next!.id);
      expect(g.shownFor(party.id)!.id, party.id);
      expect(await g.addToGroceries('Ice', picked: party.id), 'Party supplies');
      // A done, archived or missing pick falls back to the next trip.
      expect(g.shownFor('gone')!.id, g.next!.id);
      expect(g.shownFor(g.done.single.id)!.id, g.next!.id);
      await g.archive(g.list(party.id)!, true);
      expect(g.shownFor(party.id)!.id, g.next!.id);
    });

    test('Edit lists writes only the lists that changed', () async {
      final weekly = g.next!, party = g.open[1];
      final version = party.doc.version;
      await g.editLists({
        weekly: (
          name: 'Weekly',
          store: ' SM ',
          date: weekly.date,
          notes: 'Use the green bags',
        ),
        party: (
          name: party.name,
          store: party.store,
          date: party.date,
          notes: party.notes,
        ),
      });
      final now = g.list(weekly.id)!;
      expect(now.name, 'Weekly');
      expect(now.store, 'SM');
      expect(now.notes, 'Use the green bags');
      expect(listFieldsOk('grocery', 'list', now.doc.fields), isTrue);
      expect(g.list(party.id)!.doc.version, version);
    });

    test('every write carries exactly the kind’s fields', () {
      for (final l in g.lists) {
        expect(listFieldsOk('grocery', 'list', l.doc.fields), isTrue);
        for (final i in l.items) {
          expect(
            listFieldsOk('grocery', 'item', i.fields),
            isTrue,
            reason: i.title,
          );
        }
      }
      for (final u in g.usual) {
        expect(listFieldsOk('usual', 'item', u.fields), isTrue);
      }
      for (final f in g.foods) {
        expect(listFieldsOk('food', 'item', f.fields), isTrue, reason: f.title);
      }
    });
  });

  group('price memory', () {
    late MemoryGroceries g;
    setUp(() async {
      g = MemoryGroceries.sample('2026-11-20');
      await g.load();
    });
    tearDown(() => g.dispose());

    test('the catalog finds a name whatever its case and spaces', () {
      final m = priceMemory(g.foods, '  chicken   THIGHS ');
      expect(m, isNotNull);
      expect(m!.price, '220');
      expect(m.priceUnit, 'kg');
      expect(m.store, 'SM');
      expect(priceMemory(g.foods, 'Durian'), isNull);
    });

    test(
      'adding it again fills the unit and the price, which I can change',
      () async {
        final l = g.open[1];
        await g.addItem(l, 'eggs');
        final eggs = g.list(l.id)!.items.firstWhere((i) => i.title == 'eggs');
        expect(eggs.fields['unit'], 'dozen');
        expect(eggs.fields['price'], '95');
        expect(eggs.fields['food'], isNotEmpty);
        // Only empty fields fill, and a price only for a unit priced the same way.
        expect(
          withMemory({
            ...item('Eggs'),
            'price': '90',
          }, priceMemory(g.foods, 'Eggs'))['price'],
          '90',
        );
        expect(
          withMemory(
            item('Eggs', unit: 'pc'),
            priceMemory(g.foods, 'Eggs'),
          )['price'],
          '',
        );
      },
    );

    test(
      'a price given is remembered with its unit and the list’s store',
      () async {
        final l = g.next!;
        final soy = l.items.firstWhere((i) => i.title == 'Soy sauce');
        await g.saveItem(l, soy, {'price': '48.75'});
        final m = priceMemory(g.foods, 'Soy sauce')!;
        expect(m.price, '48.75');
        expect(m.priceUnit, 'pc');
        expect(m.store, 'SM');
        final food = foodNamed(g.foods, 'Soy sauce')!;
        expect(
          food.fields['basis'],
          '',
          reason: 'groceries never guess nutrition',
        );
        expect(listFieldsOk('food', 'item', food.fields), isTrue);
      },
    );

    test('no price, nothing remembered', () async {
      final l = g.open[1];
      final ice = l.items.firstWhere((i) => i.title == 'Ice');
      await g.saveItem(l, ice, {'amount': '2', 'unit': 'pack'});
      expect(foodNamed(g.foods, 'Ice'), isNull);
    });

    test('an empty basis is a food the kind can hold now', () {
      // Free text since Meals' second review: empty, the old values and
      // any amount typed.
      expect(listKinds['food']!.item['basis'], 'label');
      for (final v in ['', '100g', 'piece', '30 g', '1 cup']) {
        expect(listValueOk('label', v), isTrue, reason: v);
      }
    });
  });

  group('What to show', () {
    test('a profile that never chose has Groceries off', () {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      expect(session.show, isNull);
      expect(groceriesShown(session), isFalse);
      expect(lifeShownTabs(lifeHubOf(session)), isNot(contains('Groceries')));
    });

    test('chosen, it shows after Tasks', () {
      final session = PrototypeSession()..show = {'groceries'};
      addTearDown(session.dispose);
      expect(groceriesShown(session), isTrue);
      final tabs = lifeShownTabs(lifeHubOf(session));
      expect(tabs.indexOf('Groceries'), tabs.indexOf('Tasks') + 1);
      // Its switch never lands in life:view, which 0.7 checks key by key.
      expect(
        (lifeHubOf(session).view['tabs'] as Map).containsKey('Groceries'),
        isFalse,
      );
    });

    test('the Calendar source has its own switch, off the life:view keys', () {
      final session = PrototypeSession()..show = {'groceries'};
      addTearDown(session.dispose);
      expect(groceriesOnCalendar(session), isTrue);
      session.setCalendarOff({'groceries'});
      expect(groceriesOnCalendar(session), isFalse);
      expect(
        (lifeHubOf(session).view['calendar'] as Map).containsKey('Groceries'),
        isFalse,
      );
    });

    test('the setup question can turn it on', () {
      const off = StartChoices();
      expect(off.show, isNot(contains('groceries')));
      expect(off.lifeTabs.containsKey('Groceries'), isFalse);
      final on = off.copyWith(groceries: true);
      expect(on.show, contains('groceries'));
      expect(on.lifeShown, ['Calendar', 'Tasks', 'Groceries']);
      expect(on.lifeTabs.containsKey('Groceries'), isFalse);
    });
  });

  group('Meals on a grocery list', () {
    Future<(MemoryGroceries, MealsSource, MealPlan)> planned() async {
      final g = MemoryGroceries.sample('2026-11-23');
      await g.load();
      final m = MealsSource(g);
      addTearDown(m.dispose);
      final chicken = await m.foodFor('Chicken thighs');
      final soy = await m.foodFor('Soy sauce');
      final dish = await m.saveDish(
        null,
        fields: {
          'name': 'Chicken adobo',
          'servings': '4',
          'steps': '',
          'notes': '',
          'tags': '',
        },
        ingredients: [
          {
            'food': chicken,
            'name': 'Chicken thighs',
            'amount': '1',
            'unit': 'kg',
          },
          {'food': soy, 'name': 'Soy sauce', 'amount': '120', 'unit': 'ml'},
          {'food': '', 'name': 'Bay leaves', 'amount': '3', 'unit': 'pc'},
        ],
      );
      final plan = await m.savePlan(
        null,
        fields: {
          'name': 'Week 48 prep',
          'start': '2026-11-23',
          'end': '2026-11-27',
          'cookDays': '',
          'notes': '',
        },
        dishes: [
          {'dish': dish, 'batches': '2', 'meals': ''},
        ],
      );
      await m.load();
      return (g, m, m.plan(plan)!);
    }

    test(
      'merged amounts keep their item; new items remember the plan',
      () async {
        final (g, m, p) = await planned();
        final weekly = g.open.firstWhere((l) => l.name == 'Weekly groceries');
        final review = m.reviewFor(p, weekly);
        final chicken = review.firstWhere((l) => l.name == 'Chicken thighs');
        expect(chicken.kind, MergeKind.merged);
        expect((chicken.amount, chicken.unit), ('3.5', 'kg'));
        expect(
          review.firstWhere((l) => l.name == 'Soy sauce').kind,
          MergeKind.separate,
          reason: 'the list has it in pc',
        );
        await m.addToGroceries(p, review, list: weekly);
        final now = g.list(weekly.id)!;
        final merged = now.items.singleWhere(
          (i) => i.title == 'Chicken thighs',
        );
        expect(merged.fields['amount'], '3.5');
        expect(merged.fields['from'], '', reason: 'it was on the list first');
        expect(merged.fields['price'], '220', reason: 'per kg, as before');
        final bay = now.items.singleWhere((i) => i.title == 'Bay leaves');
        expect(bay.fields['from'], p.id);
        expect((bay.fields['amount'], bay.fields['unit']), ('6', 'pc'));
        for (final i in now.items) {
          expect(
            listFieldsOk('grocery', 'item', i.fields),
            isTrue,
            reason: i.title,
          );
        }
      },
    );

    test('a new list gets every line, priced from memory', () async {
      final (g, m, p) = await planned();
      final id = await m.addToGroceries(
        p,
        m.reviewFor(p, null),
        newName: 'Prep shop',
      );
      final l = g.list(id)!;
      expect(l.name, 'Prep shop');
      final chicken = l.items.singleWhere((i) => i.title == 'Chicken thighs');
      expect((chicken.fields['amount'], chicken.fields['unit']), ('2', 'kg'));
      expect(chicken.fields['price'], '220', reason: 'price memory');
      expect(l.items.every((i) => i.fields['from'] == p.id), isTrue);
    });

    test('Meals is off until chosen, with its own Calendar switch', () {
      final session = PrototypeSession();
      addTearDown(session.dispose);
      expect(mealsShown(session), isFalse);
      expect(lifeShownTabs(lifeHubOf(session)), isNot(contains('Meals')));
      session.setShow({'meals'});
      final tabs = lifeShownTabs(lifeHubOf(session));
      expect(tabs.indexOf('Meals'), tabs.indexOf('Tasks') + 1);
      expect(mealsOnCalendar(session), isTrue);
      session.setCalendarOff({'meals'});
      expect(mealsOnCalendar(session), isFalse);
      final view = lifeHubOf(session).view;
      expect((view['tabs'] as Map).containsKey('Meals'), isFalse);
      expect((view['calendar'] as Map).containsKey('Meals'), isFalse);
      const on = StartChoices(meals: true);
      expect(on.show, contains('meals'));
      expect(on.lifeTabs.containsKey('Meals'), isFalse);
    });
  });

  group('History', () {
    test(
      'a finished trip is one row under Life, on its last tick’s day',
      () async {
        final g = MemoryGroceries.sample('2026-11-20');
        addTearDown(g.dispose);
        await g.load();
        final rows = groceryHistory(g.lists, logged: (_) => '₱2,345.60');
        final row = rows.single;
        expect(row.part, HistoryPart.life);
        expect(row.words.what, 'Finished shopping');
        expect(row.words.title, 'Last week · Puregold');
        expect(row.words.amount, '₱2,345.60');
        expect(row.target, isA<GroceryTarget>());
        expect(row.day, g.done.single.tripDay);
        // Search looks through the items, never the amount.
        expect(row.matches(['coffee']), isTrue);
        expect(row.matches(['2,345']), isFalse);
      },
    );

    test('open lists and their ticks aren’t rows', () async {
      final g = MemoryGroceries.sample('2026-11-20');
      addTearDown(g.dispose);
      await g.load();
      await g.tick(g.next!.toGet.first, true);
      expect(
        groceryHistory(g.lists, logged: (_) => null).map((r) => r.words.title),
        ['Last week · Puregold'],
      );
    });
  });
}
