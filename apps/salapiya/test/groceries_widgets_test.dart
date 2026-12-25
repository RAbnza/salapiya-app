import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/design_system/kit/kit.dart';
import 'package:salapiya/design_system/theme.dart';
import 'package:salapiya/features/finance/presentation/financial_widgets.dart';
import 'package:salapiya/features/life/presentation/life_screen.dart';
import 'package:salapiya/finance/money_editor.dart';
import 'package:salapiya/life/groceries_source.dart';
import 'package:salapiya/life/groceries_tab.dart';
import 'package:salapiya/life/meals_source.dart';
import 'package:salapiya/local/local_finance_controller.dart';
import 'package:salapiya/prototype/scenarios.dart';

import 'local_test_support.dart';
import 'p1_widgets_test.dart' show closeWithWidgetClock;

const windows = TargetPlatform.windows, android = TargetPlatform.android;

const sizes = [
  (android, 320.0),
  (android, 412.0),
  (windows, 720.0),
  (windows, 1440.0),
];

void main() {
  Future<void> app(
    WidgetTester tester,
    Widget child, {
    required TargetPlatform platform,
    required double width,
    double text = 1,
    Brightness brightness = Brightness.light,
    bool highContrast = false,
    double height = 3600,
  }) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        themeAnimationDuration: Duration.zero,
        theme: SalapiyaTheme.build(
          brightness,
          platform: platform,
          highContrast: highContrast,
        ),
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
    // The demo's lists load on microtasks.
    await tester.pump();
    await tester.pump();
  }

  Widget life(PrototypeSession session) => Scaffold(
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(Space.lg),
      child: LifeScreen(
        key: UniqueKey(),
        session: session,
        initial: 'Groceries',
      ),
    ),
  );

  Widget page(PrototypeSession session, String id) => Scaffold(
    body: GroceryListPage(session: session, id: id),
  );

  PrototypeSession groceries() {
    final session = PrototypeSession()..show = {'groceries'};
    addTearDown(session.dispose);
    return session;
  }

  void clean(WidgetTester tester, String label) {
    final error = tester.takeException();
    expect(error, isNull, reason: '$label: $error');
  }

  double top(WidgetTester tester, String text) =>
      tester.getTopLeft(find.text(text)).dy;

  testWidgets('Android opens on a card per open list, then the rest', (
    tester,
  ) async {
    final session = groceries();
    await app(tester, life(session), platform: android, width: 412);
    final g = groceriesOf(session);
    for (final l in g.open) {
      expect(find.byKey(ValueKey('grocery-card-${l.id}')), findsOneWidget);
    }
    expect(find.byKey(const ValueKey('grocery-closed-lists')), findsOneWidget);
    // No list is open yet: nothing to tick, and no tiles on a phone.
    expect(find.byType(CheckRow), findsNothing);
    expect(find.byType(KpiTile), findsNothing);
    expect(find.byKey(const ValueKey('grocery-next-trip')), findsNothing);
    clean(tester, 'android opening');
  });

  testWidgets('a card opens its list as a page, and Back comes to the cards', (
    tester,
  ) async {
    final session = groceries();
    await app(tester, life(session), platform: android, width: 412);
    final party = groceriesOf(session).open[1];
    await tester.tap(find.byKey(ValueKey('grocery-card-${party.id}')));
    await tester.pumpAndSettle();
    expect(find.byType(GroceryListPage), findsOneWidget);
    expect(find.byKey(const ValueKey('grocery-add-item')), findsOneWidget);
    Navigator.of(tester.element(find.byType(GroceryListPage))).pop();
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('grocery-card-${party.id}')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('grocery-usual-link')));
    await tester.pumpAndSettle();
    expect(find.byType(UsualItemsPage), findsOneWidget);
    clean(tester, 'cards');
  });

  testWidgets('aisles in store order, In the cart open at the bottom', (
    tester,
  ) async {
    final session = groceries();
    final g = groceriesOf(session);
    await g.load();
    await app(tester, page(session, g.next!.id), platform: android, width: 412);
    final order = [
      'PRODUCE',
      'MEAT AND SEAFOOD',
      'BAKERY',
      'PANTRY',
      'HOUSEHOLD',
      'IN THE CART · 4',
    ];
    for (var i = 1; i < order.length; i++) {
      expect(top(tester, order[i - 1]), lessThan(top(tester, order[i])));
    }
    // Open to start, so a tick shows where it went; a tap folds it.
    expect(find.text('Bananas'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('grocery-cart-toggle')));
    await tester.pump();
    expect(find.text('Bananas'), findsNothing);
    clean(tester, 'aisles');
  });

  testWidgets('a tick strikes the item and moves it to In the cart', (
    tester,
  ) async {
    final session = groceries();
    final g = groceriesOf(session);
    await g.load();
    await app(tester, page(session, g.next!.id), platform: android, width: 412);
    final onions = g.next!.toGet.firstWhere((i) => i.title == 'Onions');
    await tester.tap(find.byKey(ValueKey('grocery-tick-${onions.id}')));
    await tester.pump();
    await tester.pump();
    expect(g.next!.inCart.map((i) => i.title), contains('Onions'));
    expect(find.text('IN THE CART · 5'), findsOneWidget);
    final style = tester.widget<Text>(find.text('Onions')).style;
    expect(style?.decoration, TextDecoration.lineThrough);
    clean(tester, 'tick');
  });

  testWidgets('an item opens with everything showing; Delete is full size', (
    tester,
  ) async {
    final session = groceries();
    final g = groceriesOf(session);
    await g.load();
    await app(tester, page(session, g.next!.id), platform: android, width: 412);
    final onions = g.next!.toGet.firstWhere((i) => i.title == 'Onions');
    await tester.tap(find.byKey(ValueKey('grocery-row-${onions.id}')).last);
    await tester.pumpAndSettle();
    // More details starts open: the amount, its unit and the price show.
    expect(find.byKey(const ValueKey('quantity-amount')), findsOneWidget);
    expect(find.byKey(const ValueKey('grocery-item-price')), findsOneWidget);
    final delete = find.byKey(const ValueKey('modal-extra-Delete item'));
    final save = find.widgetWithText(AppButton, 'Save item');
    expect(delete, findsOneWidget);
    expect(tester.getSize(delete).width, tester.getSize(save).width);
    expect(tester.getSize(delete).height, tester.getSize(save).height);
    // The unit menu names each unit in full.
    await tester.ensureVisible(find.byTooltip('Choose a unit'));
    await tester.tap(find.byTooltip('Choose a unit'));
    await tester.pumpAndSettle();
    expect(find.text('Kilogram (kg)'), findsOneWidget);
    await tester.tap(find.text('Gram (g)'));
    await tester.pumpAndSettle();
    expect(find.text('Price per kg'), findsOneWidget);
    clean(tester, 'item sheet');
  });

  testWidgets('Windows: an item’s details sit in columns beside its name', (
    tester,
  ) async {
    final session = groceries();
    final g = groceriesOf(session);
    await g.load();
    final trip = g.next!;
    await app(tester, page(session, trip.id), platform: windows, width: 1440);
    final name = tester.getCenter(find.text('Chicken thighs'));
    final amount = tester.getCenter(find.text('1.5 kg'));
    final price = tester.getCenter(find.text('₱220.00 per kg'));
    expect((amount.dy - name.dy).abs(), lessThan(2));
    expect(amount.dx, greaterThan(name.dx));
    expect(price.dx, greaterThan(amount.dx));
    // Every row's amount starts at the same x.
    expect(
      tester.getTopLeft(find.text('1 kg').first).dx,
      tester.getTopLeft(find.text('1.5 kg')).dx,
    );
    clean(tester, 'columns');
  });

  Future<void> type(WidgetTester tester, Finder field, String text) async {
    final editable = find.descendant(
      of: field,
      matching: find.byType(EditableText),
    );
    await tester.ensureVisible(editable.first);
    await tester.enterText(editable.first, text);
    await tester.pump();
  }

  testWidgets('Windows: the list is a table with column names', (tester) async {
    final session = groceries();
    final g = groceriesOf(session);
    await g.load();
    await app(
      tester,
      page(session, g.next!.id),
      platform: windows,
      width: 1440,
    );
    final header = find.byKey(const ValueKey('grocery-columns'));
    expect(header, findsOneWidget);
    for (final label in ['Item', 'Amount', 'Price', 'Note', 'Estimate']) {
      expect(
        find.descendant(of: header, matching: find.text(label)),
        findsOneWidget,
      );
    }
    // Under its column name, and a row with no estimate keeps the column.
    expect(
      tester.getTopLeft(find.text('1.5 kg')).dx,
      tester
          .getTopLeft(
            find.descendant(of: header, matching: find.text('Amount')),
          )
          .dx,
    );
    expect(
      tester.getTopLeft(find.text('1 pc')).dx,
      tester.getTopLeft(find.text('1.5 kg')).dx,
    );
    clean(tester, 'table');
  });

  testWidgets('Add with details: Add another keeps the form for the next', (
    tester,
  ) async {
    final session = groceries();
    final g = groceriesOf(session);
    await g.load();
    await app(tester, page(session, g.next!.id), platform: android, width: 412);
    await type(tester, find.byKey(const ValueKey('grocery-add-item')), 'Tofu');
    await tester.tap(find.byKey(const ValueKey('grocery-add-details')));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppButton, 'Add another'), findsOneWidget);
    // What was typed carries over, and the details are already open.
    expect(find.byKey(const ValueKey('quantity-amount')), findsOneWidget);
    await type(tester, find.byKey(const ValueKey('quantity-amount')), '2');
    await type(tester, find.byKey(const ValueKey('grocery-item-price')), '35');
    await tester.tap(find.widgetWithText(AppButton, 'Add another'));
    await tester.pumpAndSettle();
    expect(find.text('Tofu is on the list. Add the next one.'), findsOneWidget);
    final tofu = g.next!.items.firstWhere((i) => i.title == 'Tofu');
    expect(tofu.fields['amount'], '2');
    expect(tofu.fields['price'], '35');
    await type(
      tester,
      find.byKey(const ValueKey('grocery-item-name')),
      'Kangkong',
    );
    await tester.tap(find.widgetWithText(AppButton, 'Add item'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppButton, 'Add another'), findsNothing);
    expect(g.next!.items.map((i) => i.title), contains('Kangkong'));
    clean(tester, 'add with details');
  });

  testWidgets('an item’s sheet steps down the list with Save and next', (
    tester,
  ) async {
    final session = groceries();
    final g = groceriesOf(session);
    await g.load();
    await app(tester, page(session, g.next!.id), platform: android, width: 412);
    final onions = g.next!.toGet.firstWhere((i) => i.title == 'Onions');
    await tester.tap(find.byKey(ValueKey('grocery-row-${onions.id}')).last);
    await tester.pumpAndSettle();
    expect(find.text('Edit item · 1 of 10'), findsOneWidget);
    await type(tester, find.byKey(const ValueKey('grocery-item-notes')), 'Red');
    await tester.ensureVisible(find.byKey(const ValueKey('grocery-item-next')));
    await tester.tap(find.byKey(const ValueKey('grocery-item-next')));
    await tester.pumpAndSettle();
    expect(find.text('Edit item · 2 of 10'), findsOneWidget);
    expect(
      g.next!.items.firstWhere((i) => i.title == 'Onions').fields['notes'],
      'Red',
    );
    clean(tester, 'stepping');
  });

  testWidgets('choose several: Aisle for all, then Edit each', (tester) async {
    final session = groceries();
    final g = groceriesOf(session);
    await g.load();
    final party = g.open[1];
    await app(tester, page(session, party.id), platform: android, width: 320);
    final ice = party.items.firstWhere((i) => i.title == 'Ice');
    final cups = party.items.firstWhere((i) => i.title == 'Cups');
    await tester.longPress(find.byKey(ValueKey('grocery-row-${ice.id}')).last);
    await tester.pump();
    expect(find.byKey(const ValueKey('grocery-selection-bar')), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('grocery-select-${cups.id}')));
    await tester.pump();
    expect(find.text('2 selected'), findsOneWidget);
    // Four actions on one line, even at 320.
    final edges = [
      for (final k in [
        'grocery-edit-each',
        'grocery-set-aisle',
        'grocery-set-unit',
        'grocery-delete-selected',
      ])
        tester.getTopLeft(find.byKey(ValueKey(k))).dy,
    ];
    expect(edges.toSet(), hasLength(1));
    await tester.tap(find.byKey(const ValueKey('grocery-set-aisle')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Frozen').last);
    await tester.pumpAndSettle();
    final now = g.list(party.id)!;
    expect(
      now.items.firstWhere((i) => i.title == 'Ice').fields['aisle'],
      'frozen',
    );
    expect(
      now.items.firstWhere((i) => i.title == 'Cups').fields['aisle'],
      'frozen',
    );
    expect(
      now.items.firstWhere((i) => i.title == 'Paper plates').fields['aisle'],
      '',
    );
    await tester.tap(find.byKey(const ValueKey('grocery-edit-each')));
    await tester.pumpAndSettle();
    expect(find.text('Edit item · 1 of 2'), findsOneWidget);
    clean(tester, 'selection');
  });

  testWidgets('Windows: Edit items edits every row and adds new ones', (
    tester,
  ) async {
    final session = groceries();
    final g = groceriesOf(session);
    await g.load();
    final party = g.open[1];
    await app(tester, page(session, party.id), platform: windows, width: 1440);
    await tester.tap(find.byKey(const ValueKey('grocery-edit-items')));
    await tester.pump();
    expect(find.byKey(const ValueKey('grocery-edit-table')), findsOneWidget);
    // Rows: the three items, then a blank one for a new item.
    Finder cellOf(int row, int n) => find
        .descendant(
          of: find.byKey(ValueKey('grocery-edit-row-$row')),
          matching: find.byType(TextField),
        )
        .at(n);
    await tester.enterText(cellOf(0, 1), '50');
    await tester.enterText(cellOf(3, 0), 'Napkins');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('grocery-edit-save')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('grocery-edit-table')), findsNothing);
    final now = g.list(party.id)!;
    final first = now.items.firstWhere((i) => i.title == 'Paper plates');
    expect(first.fields['amount'], '50');
    expect(now.items.map((i) => i.title), contains('Napkins'));
    clean(tester, 'edit items');
  });

  testWidgets('Windows: Add items is a row of fields over the table', (
    tester,
  ) async {
    final session = groceries();
    final g = groceriesOf(session);
    await g.load();
    final party = g.open[1];
    await app(tester, page(session, party.id), platform: windows, width: 1440);
    final adding = find.byKey(const ValueKey('grocery-add-items'));
    final table = find.byKey(const ValueKey('grocery-to-get'));
    // The name is marked as the one field it needs.
    expect(find.text('Item *', findRichText: true), findsOneWidget);
    expect(
      tester.getBottomLeft(adding).dy,
      lessThan(tester.getTopLeft(table).dy),
    );
    await tester.enterText(
      find.byKey(const ValueKey('grocery-add-row-Name')),
      'Napkins',
    );
    await tester.enterText(
      find.byKey(const ValueKey('grocery-add-row-Amount')),
      '3',
    );
    await tester.enterText(
      find.byKey(const ValueKey('grocery-add-row-Unit')),
      'pack',
    );
    await tester.enterText(
      find.byKey(const ValueKey('grocery-add-row-Price')),
      '45',
    );
    await tester.tap(find.byKey(const ValueKey('grocery-add-row-add')));
    await tester.pumpAndSettle();
    final napkins = g
        .list(party.id)!
        .items
        .firstWhere((i) => i.title == 'Napkins');
    expect(napkins.fields['amount'], '3');
    expect(napkins.fields['unit'], 'pack');
    expect(napkins.fields['price'], '45');
    expect(find.text('Napkins is on the list.'), findsOneWidget);
    // The row is clear for the next one, and the table shows the new item.
    final name = tester.widget<TextField>(
      find.byKey(const ValueKey('grocery-add-row-Name')),
    );
    expect(name.controller!.text, isEmpty);
    expect(
      find.descendant(of: table, matching: find.text('Napkins')),
      findsOneWidget,
    );
    clean(tester, 'add row');
  });

  testWidgets('a name already on the list asks first, showing both', (
    tester,
  ) async {
    final session = groceries();
    final g = groceriesOf(session);
    await g.load();
    final trip = g.next!.id;
    await app(tester, page(session, trip), platform: android, width: 412);
    int named(String name) =>
        g.list(trip)!.items.where((i) => i.title.toLowerCase() == name).length;
    await type(
      tester,
      find.byKey(const ValueKey('grocery-add-item')),
      'onions',
    );
    await tester.tap(find.byKey(const ValueKey('grocery-add-item-button')));
    await tester.pumpAndSettle();
    final warning = find.byKey(const ValueKey('grocery-same-name'));
    expect(warning, findsOneWidget);
    expect(find.text('onions is already on Weekly groceries'), findsOneWidget);
    // What's there beside what's being added: the same name, other details.
    expect(
      find.descendant(
        of: warning,
        matching: find.text(detailLine(['1 kg', '₱120.00 per kg', 'Produce'])),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: warning, matching: find.text('Only the name')),
      findsOneWidget,
    );
    // Don't add: nothing changes, and what I typed stays.
    await tester.tap(find.widgetWithText(AppButton, 'Don’t add'));
    await tester.pumpAndSettle();
    expect(named('onions'), 1);
    final field = tester.widget<EditableText>(
      find.descendant(
        of: find.byKey(const ValueKey('grocery-add-item')),
        matching: find.byType(EditableText),
      ),
    );
    expect(field.controller.text, 'onions');
    // Add anyway: a second one.
    await tester.tap(find.byKey(const ValueKey('grocery-add-item-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(AppButton, 'Add anyway'));
    await tester.pumpAndSettle();
    expect(named('onions'), 2);
    // A new name doesn't ask.
    await type(tester, find.byKey(const ValueKey('grocery-add-item')), 'Tofu');
    await tester.tap(find.byKey(const ValueKey('grocery-add-item-button')));
    await tester.pumpAndSettle();
    expect(warning, findsNothing);
    expect(named('tofu'), 1);
    clean(tester, 'same name');
  });

  testWidgets('Windows: Add items and Edit items ask about a name twice', (
    tester,
  ) async {
    final session = groceries();
    final g = groceriesOf(session);
    await g.load();
    final party = g.open[1];
    await app(tester, page(session, party.id), platform: windows, width: 1440);
    int named(String name) =>
        g.list(party.id)!.items.where((i) => i.title == name).length;
    await tester.enterText(
      find.byKey(const ValueKey('grocery-add-row-Name')),
      'Ice',
    );
    await tester.tap(find.byKey(const ValueKey('grocery-add-row-add')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('grocery-same-name')), findsOneWidget);
    await tester.tap(find.widgetWithText(AppButton, 'Add anyway'));
    await tester.pumpAndSettle();
    expect(named('Ice'), 2);
    // Edit items: renaming a row to a name another row has.
    await tester.tap(find.byKey(const ValueKey('grocery-edit-items')));
    await tester.pump();
    final cups = find
        .descendant(
          of: find.byKey(const ValueKey('grocery-edit-row-0')),
          matching: find.byType(TextField),
        )
        .first;
    await tester.enterText(cups, 'cups');
    await tester.tap(find.byKey(const ValueKey('grocery-edit-save')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('grocery-same-name-rows')),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(AppButton, 'Keep editing'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('grocery-edit-table')), findsOneWidget);
    expect(named('Paper plates'), 1, reason: 'nothing saved yet');
    await tester.tap(find.byKey(const ValueKey('grocery-edit-save')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(AppButton, 'Save anyway'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('grocery-edit-table')), findsNothing);
    expect(named('cups'), 1);
    clean(tester, 'same name on windows');
  });

  testWidgets('Done shopping moves what’s left and offers Log this trip', (
    tester,
  ) async {
    final session = groceries();
    final g = groceriesOf(session);
    await g.load();
    final trip = g.next!;
    await app(tester, page(session, trip.id), platform: windows, width: 1440);
    expect(find.byKey(const ValueKey('grocery-this-trip')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('grocery-done-shopping')));
    await tester.pumpAndSettle();
    expect(find.text('Move the 6 left to a new list'), findsOneWidget);
    // The dialog's title says it too; its button is the last.
    await tester.tap(
      find
          .descendant(
            of: find.byType(Dialog),
            matching: find.text('Done shopping'),
          )
          .last,
    );
    await tester.pumpAndSettle();
    expect(g.list(trip.id)!.done, isTrue);
    expect(g.next!.items, hasLength(6));
    expect(find.byKey(const ValueKey('grocery-done-card')), findsOneWidget);
    expect(find.byKey(const ValueKey('grocery-log-trip')), findsOneWidget);
    clean(tester, 'done shopping');
  });

  testWidgets(
    'Log this trip opens Log expense filled in, with the amount left empty',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final f = (await tester.runAsync(LocalFixture.open))!;
      late LocalFinancialController c;
      await tester.runAsync(() async {
        await f.account('Wallet', '5000.00', '2026-01-01');
        c = LocalFinancialController(f.store, await f.store.snapshot());
        await c.reload();
      });
      final session = PrototypeSession(financial: c, production: true)
        ..show = {'groceries'};
      final g = groceriesOf(session);
      await tester.runAsync(g.load);
      final last = g.done.single;
      await tester.pumpWidget(
        MaterialApp(
          themeAnimationDuration: Duration.zero,
          theme: SalapiyaTheme.build(Brightness.light, platform: windows),
          home: FinancialEnvironment(
            production: true,
            child: page(session, last.id),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('grocery-log-trip')));
      await tester.pump();
      // The form reads its saved draft before it shows.
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
      }
      expect(find.byType(MoneyEditor), findsOneWidget);
      final amount = tester.widget<AmountField>(
        find.byKey(const ValueKey('native-amount')),
      );
      expect(amount.controller.text, isEmpty);
      // Eggs 92, rice 5 kg × 55, coffee 210: what was in the cart.
      expect(
        amount.helper,
        'Your estimate: about ₱577.00. Enter the receipt’s total.',
      );
      final name = tester.widget<HelpTextField>(
        find.byKey(const ValueKey('native-name')),
      );
      expect(name.controller!.text, 'Puregold');
      final category = tester.widget<OptionPicker<String>>(
        find.byKey(const ValueKey('native-select-category')),
      );
      expect(category.value, 'category-groceries');
      clean(tester, 'log this trip');
      await tester.pumpWidget(const SizedBox.shrink());
      session.dispose();
      await closeWithWidgetClock(tester, f.close);
    },
  );

  testWidgets('Windows: a list with nothing priced on it shows a dash', (
    tester,
  ) async {
    final session = groceries();
    await groceriesOf(session).newList(name: 'Nothing on it yet');
    await app(
      tester,
      YourListsTable(session: session, source: groceriesOf(session)),
      platform: windows,
      width: 1440,
    );
    expect(find.text('Nothing on it yet'), findsOneWidget);
    // The sample has one of its own too.
    final unpriced = groceriesOf(session).lists
        .where((l) => !l.archived && !l.done && !l.estimate.any)
        .length;
    expect(find.text('—'), findsNWidgets(unpriced));
    expect(find.text('Not available yet'), findsNothing);
    clean(tester, 'a list with nothing priced');
  });

  testWidgets('Windows: Next trip beside Usual items, then Your lists', (
    tester,
  ) async {
    final session = groceries();
    await app(tester, life(session), platform: windows, width: 1440);
    final next = find.byKey(const ValueKey('grocery-next-trip'));
    final usual = find.byKey(const ValueKey('grocery-usual'));
    final lists = find.byKey(const ValueKey('grocery-your-lists'));
    expect(tester.getTopLeft(next).dy, tester.getTopLeft(usual).dy);
    expect(tester.getTopLeft(next).dx, lessThan(tester.getTopLeft(usual).dx));
    expect(
      tester.getTopLeft(lists).dy,
      greaterThan(tester.getBottomLeft(next).dy),
    );
    expect(find.textContaining('2 lists open'), findsWidgets);
    // Usual items adds to the list Next trip shows.
    expect(find.byKey(const ValueKey('grocery-usual-add')), findsOneWidget);
    // Usual items lists what fits beside Next trip, then a count of the rest,
    // and Next trip keeps its own height, with Start shopping at its end:
    // however many usual items there are.
    final g = groceriesOf(session);
    for (var i = 0; i < 12; i++) {
      await g.saveUsual(null, {'name': 'Extra $i'});
    }
    await tester.pump();
    final shown = find
        .descendant(
          of: usual,
          matching: find.byWidgetPredicate(
            (w) =>
                w.key is ValueKey<String> &&
                (w.key! as ValueKey<String>).value.startsWith(
                  'grocery-usual-line-',
                ),
          ),
        )
        .evaluate()
        .length;
    expect(shown, greaterThanOrEqualTo(2));
    expect(find.text('${g.usual.length - shown} more items'), findsOneWidget);
    expect(tester.getSize(usual).height, tester.getSize(next).height);
    final start = find.byKey(const ValueKey('grocery-start-shopping'));
    expect(
      tester.getBottomLeft(next).dy - tester.getBottomLeft(start).dy,
      lessThanOrEqualTo(Space.xl + 1),
    );
    // Next trip fills its height with the trip's figures and what's left.
    expect(
      find.descendant(of: next, matching: find.text('To get')),
      findsOneWidget,
    );
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('grocery-next-still')))
          .data,
      startsWith('Still to get: '),
    );
    clean(tester, 'windows');
  });

  testWidgets('Windows: Switch list picks what Next trip shows, and keeps it', (
    tester,
  ) async {
    final session = groceries();
    await app(tester, life(session), platform: windows, width: 1440);
    final party = groceriesOf(session).open[1];
    final next = find.byKey(const ValueKey('grocery-next-trip'));
    expect(
      find.descendant(of: next, matching: find.text('Weekly groceries')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('grocery-next-switch-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('grocery-next-pick-${party.id}')));
    await tester.pumpAndSettle();
    expect(session.groceryNext, party.id);
    expect(
      find.descendant(of: next, matching: find.text('Party supplies')),
      findsOneWidget,
    );
    expect(find.text('Add to Party supplies'), findsOneWidget);
    clean(tester, 'switch list');
  });

  testWidgets('Windows: Edit lists edits every open list at once', (
    tester,
  ) async {
    final session = groceries();
    final g = groceriesOf(session);
    await app(tester, life(session), platform: windows, width: 1440);
    final party = g.open[1];
    Finder nameOf() => find
        .descendant(
          of: find.byKey(ValueKey('grocery-edit-list-${party.id}')),
          matching: find.byType(TextField),
        )
        .first;
    await tester.tap(find.byKey(const ValueKey('grocery-edit-lists')));
    await tester.pump();
    expect(
      find.byKey(const ValueKey('grocery-edit-lists-table')),
      findsOneWidget,
    );
    await tester.enterText(nameOf(), 'Birthday party');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('grocery-edit-lists-save')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('grocery-edit-lists-table')),
      findsNothing,
    );
    expect(g.list(party.id)!.name, 'Birthday party');
    // An empty name is refused, and nothing is written.
    await tester.tap(find.byKey(const ValueKey('grocery-edit-lists')));
    await tester.pump();
    await tester.enterText(nameOf(), ' ');
    await tester.tap(find.byKey(const ValueKey('grocery-edit-lists-save')));
    await tester.pumpAndSettle();
    expect(find.text('Some rows need a look'), findsOneWidget);
    expect(g.list(party.id)!.name, 'Birthday party');
    clean(tester, 'edit lists');
  });

  testWidgets('every size, text size and theme; hidden amounts', (
    tester,
  ) async {
    final session = groceries();
    final g = groceriesOf(session);
    await g.load();
    final trip = g.next!.id, done = g.done.single.id;
    for (final (platform, width) in sizes) {
      for (final text in [1.0, 2.0]) {
        for (final (brightness, contrast) in [
          (Brightness.light, false),
          (Brightness.dark, false),
          (Brightness.light, true),
        ]) {
          for (final child in [
            life(session),
            page(session, trip),
            page(session, done),
          ]) {
            await app(
              tester,
              child,
              platform: platform,
              width: width,
              text: text,
              brightness: brightness,
              highContrast: contrast,
            );
            clean(tester, '$platform $width $text $brightness $contrast');
          }
        }
      }
    }
    session.togglePrivacy();
    for (final (platform, width) in sizes) {
      for (final child in [life(session), page(session, trip)]) {
        await app(tester, child, platform: platform, width: width);
        // No amount shows; an empty price field's ₱ mark isn't one.
        final shown = find
            .textContaining('₱')
            .evaluate()
            .where(
              (e) => e.findAncestorWidgetOfExactType<InputDecorator>() == null,
            );
        expect(shown, isEmpty);
        clean(tester, 'hidden $platform $width');
      }
    }
  });

  testWidgets('an item Meals added says which plan it came from', (
    tester,
  ) async {
    final session = PrototypeSession()..show = {'groceries', 'meals'};
    addTearDown(session.dispose);
    final g = groceriesOf(session), m = mealsOf(session);
    await app(tester, const SizedBox.shrink(), platform: windows, width: 1440);
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    final p = m.plans.single;
    final weekly = g.open.firstWhere((l) => l.name == 'Weekly groceries');
    // The demo's writes run on microtasks; pumping flushes them.
    var added = false;
    m
        .addToGroceries(p, m.reviewFor(p, weekly), list: weekly)
        .then((_) => added = true);
    for (var i = 0; i < 4 && !added; i++) {
      await tester.pump();
    }
    expect(added, isTrue);
    await app(tester, page(session, weekly.id), platform: windows, width: 1440);
    final vinegar = g
        .list(weekly.id)!
        .items
        .singleWhere((i) => i.title == 'Vinegar');
    expect(
      find.descendant(
        of: find.byKey(ValueKey('grocery-row-${vinegar.id}')),
        // A detail line keeps its words together (no-break spaces).
        matching: find.text(detailLine(['From ${p.name}'])),
      ),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(
        of: find.byKey(ValueKey('grocery-row-${vinegar.id}')),
        matching: find.text('Vinegar'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('grocery-item-from')), findsOneWidget);
    expect(find.text('Added from ${p.name}'), findsOneWidget);
    clean(tester, 'from plan');
  });
}
