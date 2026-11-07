import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../local/finance_domain.dart' show LocalRuleException, civilToday;
import '../local/local_store.dart';

/// Debug builds only, at the end of Profile › Connection: writes a test
/// grocery list through the real store, so I can watch it sync between
/// devices and make a conflict on purpose. Its one caller checks
/// `kDebugMode`, which is a constant false in release builds.
class ListsDebugCard extends StatefulWidget {
  const ListsDebugCard({super.key, required this.store});
  final LocalStore store;
  @override
  State<ListsDebugCard> createState() => _ListsDebugCardState();
}

class _ListsDebugCardState extends State<ListsDebugCard> {
  ({int lists, int items, int waiting, int toCheck})? counts;
  bool busy = false;
  String? message;

  LocalStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(ListsDebugCard old) {
    super.didUpdateWidget(old);
    load();
  }

  Future<void> load() async {
    final next = await store.listCounts();
    if (mounted) setState(() => counts = next);
  }

  String stamp() => TimeOfDay.now().format(context);

  Future<ListDoc?> latest() async =>
      (await store.lists(kind: 'grocery'))
          .where((l) => l.fields['name']!.startsWith('Test list'))
          .lastOrNull;

  Future<void> run(Future<String> Function() action) async {
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final done = await action();
      if (mounted) setState(() => message = done);
    } on LocalRuleException catch (e) {
      if (mounted) setState(() => message = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
      await load();
    }
  }

  Future<String> add() async {
    final list = await store.putList(
      kind: 'grocery',
      fields: {
        'name': 'Test list ${stamp()}',
        'store': '',
        'date': civilToday(),
        'notes': '',
        'status': 'open',
        'source': '',
      },
    );
    for (final (i, name) in ['Eggs', 'Rice', 'Milk'].indexed) {
      await store.putItem(
        listId: list,
        fields: {
          'name': name,
          'amount': '1',
          'unit': 'pc',
          'aisle': '',
          'notes': '',
          'price': '',
          'food': '',
          'from': '',
          'position': '$i',
        },
      );
    }
    return 'Added a test list with 3 items.';
  }

  Future<String> rename() async {
    final list = await latest();
    if (list == null) return 'Add a test list first.';
    await store.putList(
      kind: 'grocery',
      id: list.id,
      expectedVersion: list.version,
      fields: {...list.fields, 'name': 'Test list renamed ${stamp()}'},
    );
    return 'Renamed the latest test list.';
  }

  Future<String> tick() async {
    final list = await latest();
    final item = list == null
        ? null
        : (await store.listItems(list.id)).firstOrNull;
    if (item == null) return 'Add a test list first.';
    await store.tick(item.id, !item.done);
    return item.done ? 'Unticked ${item.title}.' : 'Ticked ${item.title}.';
  }

  @override
  Widget build(BuildContext context) {
    final n = counts;
    final text = Theme.of(context).textTheme;
    final c = CraftTheme.of(context);
    return OverviewCard(
      key: const ValueKey('connection-lists-debug'),
      title: 'Lists sync test (debug)',
      caption: 'Debug builds only. It writes real test lists',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            n == null
                ? 'Counting…'
                : detailLine([
                    n.lists == 1 ? '1 list' : '${n.lists} lists',
                    n.items == 1 ? '1 item' : '${n.items} items',
                    if (n.waiting > 0) '${n.waiting} waiting',
                    if (n.toCheck > 0) '${n.toCheck} to check',
                  ]),
            style: text.bodyMedium?.copyWith(color: c.secondary),
          ),
          if (message != null) ...[
            const SizedBox(height: Space.sm),
            InlineNotice(message!, live: true),
          ],
          const SizedBox(height: Space.md),
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              AppButton.secondary(
                'Add a test list',
                key: const ValueKey('lists-debug-add'),
                busy: busy,
                icon: Icons.add,
                onPressed: busy ? null : () => run(add),
              ),
              AppButton.secondary(
                'Rename it',
                key: const ValueKey('lists-debug-rename'),
                onPressed: busy ? null : () => run(rename),
              ),
              AppButton.secondary(
                'Tick one',
                key: const ValueKey('lists-debug-tick'),
                onPressed: busy ? null : () => run(tick),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
