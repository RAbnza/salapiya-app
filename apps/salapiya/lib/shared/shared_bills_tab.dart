import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../finance/debt_cards.dart' show civilDay, civilMonth;
import '../local/finance_domain.dart' show sumMinor;
import 'group_templates.dart' show ReadyBill;
import 'shared_cards.dart' show monthHeading;
import 'shared_data.dart';
import 'shared_domain.dart';
import 'group_formulas.dart';

/// Shared expenses, the master list (Simpler groups): every expense the group
/// shared, newest first, with who paid and each person's part. It's the list
/// every balance in the group comes from, so it's on Home, under the summary.
///
/// Windows: a table with a column per person (their part after refunds; you
/// first) and a totals row that matches the group's own figures. When the
/// people don't fit, it shows your part only. A phone: two-line rows, the
/// total up and your part in words.
enum ExpenseFilter {
  all('All'),
  mine('I’m in'),
  iPaid('I paid');

  const ExpenseFilter(this.label);
  final String label;
}

class SharedExpensesCard extends StatefulWidget {
  const SharedExpensesCard({
    super.key,
    required this.source,
    required this.group,
    required this.onOpen,
    required this.empty,
    this.onPage,
    this.onRepeating,
    this.ready = const [],
    this.onReady,
    this.pageSize = 25,
  });
  final SharedSource source;
  final SharedGroup group;
  final ValueChanged<SharedBillRow> onOpen;

  /// What shows when there's nothing yet.
  final Widget empty;

  /// The shareable list, and the Repeating bills page.
  final VoidCallback? onPage, onRepeating;

  /// Repeating bills' periods ready to add: never added by themselves.
  final List<ReadyBill> ready;
  final ValueChanged<ReadyBill>? onReady;
  final int pageSize;

  @override
  State<SharedExpensesCard> createState() => _SharedExpensesCardState();
}

class _SharedExpensesCardState extends State<SharedExpensesCard> {
  var filter = ExpenseFilter.all;
  String? payer;
  late int shown = widget.pageSize;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final source = widget.source, g = widget.group, amount = source.amount;
    final me = g.participant(source.actor ?? '');
    final loaded = source.complete;
    final all = loaded
        ? sharedBillRows(g, me, intents: source.intents)
        : const <SharedBillRow>[];
    final rows = [
      for (final r in all)
        if (switch (filter) {
              ExpenseFilter.all => true,
              ExpenseFilter.mine =>
                me != null &&
                    (r.parts.containsKey(me) || r.payers.contains(me)),
              ExpenseFilter.iPaid => me != null && r.payers.contains(me),
            } &&
            (payer == null || r.payers.contains(payer)))
          r,
    ];
    final visible = rows.take(shown).toList();

    // A column per person who has a part anywhere: you first, then by name.
    final people = <String>[
      ?me,
      ...[
        for (final p in {for (final r in all) ...r.parts.keys})
          if (p != me) p,
      ]..sort(
        (a, b) => personLabel(
          g,
          a,
          me,
        ).toLowerCase().compareTo(personLabel(g, b, me).toLowerCase()),
      ),
    ];
    if (me != null && !all.any((r) => r.parts.containsKey(me))) {
      people.remove(me);
    }
    String name(String p) => personLabel(g, p, me);
    String? money(BigInt? v) => !loaded || v == null ? null : amount(v);

    // What paid anything, for Paid by's menu.
    final payers = {for (final r in all) ...r.payers}.toList()
      ..sort(
        (a, b) => a == me ? -1 : (b == me ? 1 : name(a).compareTo(name(b))),
      );

    final readyRows = widget.ready.isEmpty
        ? null
        : ListGroup(
            leading: true,
            children: [
              for (final r in widget.ready)
                AdaptiveRow(
                  key: ValueKey('bills-ready-${r.template.id}-${r.due}'),
                  leading: Icons.event_repeat_outlined,
                  title: '${r.template.periodTitle(r.due)} is ready to add',
                  subtitle: 'Due ${civilDay(r.due)} · nothing adds itself',
                  onTap: widget.onReady == null
                      ? null
                      : () => widget.onReady!(r),
                ),
            ],
          );

    void pick(ExpenseFilter f) => setState(() {
      filter = f;
      shown = widget.pageSize;
    });

    final controls = Wrap(
      spacing: Space.sm,
      runSpacing: Space.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        MiniSegmented<ExpenseFilter>(
          key: const ValueKey('expenses-filter'),
          label: 'Which expenses',
          options: [for (final f in ExpenseFilter.values) (f, f.label)],
          selected: filter,
          onSelected: pick,
        ),
        if (payers.length > 1)
          AppMenuAnchor(
            builder: (context, menu, _) => ChipButton(
              payer == null ? 'Paid by' : 'Paid by ${name(payer!)}',
              key: const ValueKey('expenses-paid-by'),
              icon: Icons.expand_more,
              onPressed: () => menu.isOpen ? menu.close() : menu.open(),
            ),
            menuChildren: [
              MenuItemButton(
                onPressed: () => setState(() => payer = null),
                child: const Text('Anyone'),
              ),
              for (final p in payers)
                MenuItemButton(
                  key: ValueKey('expenses-paid-by-$p'),
                  onPressed: () => setState(() => payer = p),
                  child: Text(name(p)),
                ),
            ],
          ),
      ],
    );

    // Every row's amounts measure the columns, not only the rows a filter
    // shows, so nothing moves when the filter changes (review 1).
    Widget table(double width) {
      final scale = MediaQuery.textScalerOf(context).scale(1);
      // The totals row's sums too: it shows only under All, and nothing
      // may move when it goes.
      final counted = [
        for (final r in all)
          if (!r.waiting) r,
      ];
      final totalCol = [
        'Total',
        for (final r in all) money(r.total),
        money(sumMinor(counted.map((r) => r.total))),
      ];
      final personCols = [
        for (final p in people)
          [
            name(p),
            for (final r in all) money(r.parts[p]) ?? '—',
            money(
              sumMinor([for (final r in counted) r.parts[p] ?? BigInt.zero]),
            ),
          ],
      ];
      final personWidth = personCols.fold<double>(
        0,
        (n, col) => n > moneyColumnWidth(context, col)
            ? n
            : moneyColumnWidth(context, col),
      );
      final need =
          dateColumn +
          Space.xxxl * 7 * scale +
          moneyColumnWidth(context, totalCol) +
          (personWidth + Space.md) * people.length +
          Space.md * 2 +
          1;
      final wide = width >= need && people.length > 1;
      // Each person's part, then Total at the end after a rule.
      final columns = wide
          ? [for (final p in people) name(p), 'Total']
          : const ['Your part', 'Total'];
      // Totals need the whole group: a group I left is a partial copy.
      final grand =
          filter == ExpenseFilter.all && payer == null && loaded && g.complete;
      final settled = [
        for (final r in all)
          if (!r.waiting) r,
      ];
      return AppTable(
        key: const ValueKey('shared-bills-table'),
        columns: const [
          (label: 'Date', flex: 0, width: dateColumn),
          (label: 'What', flex: 3, width: null),
          (label: 'Paid by', flex: 2, width: null),
        ],
        moneyColumns: columns,
        equalMoney: true,
        ruleBefore: columns.length - 1,
        measure: wide
            ? [for (final col in personCols) col.skip(1).toList(), totalCol]
            : [
                [
                  for (final r in all) r.part == null ? '—' : money(r.part),
                  if (me != null)
                    money(
                      sumMinor([
                        for (final r in counted) r.parts[me] ?? BigInt.zero,
                      ]),
                    ),
                ],
                totalCol,
              ],
        rows: [
          for (final (i, r) in visible.indexed) ...[
            if (i == 0 || monthOf(visible[i - 1].date) != monthOf(r.date))
              AppTableRow.header(
                'month-${monthOf(r.date)}',
                Text(
                  monthHeading(r.date),
                  style: text.labelMedium?.copyWith(color: c.text),
                ),
              ),
            AppTableRow(
              id: r.id,
              money: wide
                  ? [
                      for (final p in people) money(r.parts[p]) ?? '—',
                      money(r.total),
                    ]
                  : [r.part == null ? '—' : money(r.part), money(r.total)],
              spoken: [
                r.name,
                civilDay(r.date),
                r.paidBy,
                if (r.waiting) 'Waiting to sync',
                'Total ${money(r.total) ?? MoneyAmount.unknown}',
                for (final p in people)
                  if (r.parts[p] != null)
                    '${name(p)} ${money(r.parts[p]) ?? MoneyAmount.unknown}',
              ].join(', '),
              onTap: () => widget.onOpen(r),
              cells: [
                Text(
                  '${civilMonth(r.date)} ${DateTime.parse(r.date).day}',
                  style: text.bodySmall?.copyWith(color: c.secondary),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(r.name, style: text.titleSmall),
                    if (_status(r) case final s?)
                      Text(
                        s,
                        style: text.bodySmall?.copyWith(color: c.secondary),
                      ),
                  ],
                ),
                Text(
                  _paidBy(g, r, me),
                  style: text.bodyMedium?.copyWith(color: c.secondary),
                ),
              ],
              narrow: _row(r, me, money),
            ),
          ],
          if (grand && settled.isNotEmpty && rows.length <= shown)
            AppTableRow(
              id: 'totals',
              money: wide
                  ? [
                      for (final p in people)
                        money(
                          sumMinor([
                            for (final r in settled) r.parts[p] ?? BigInt.zero,
                          ]),
                        ),
                      money(sumMinor(settled.map((r) => r.total))),
                    ]
                  : [
                      me == null
                          ? '—'
                          : money(
                              sumMinor([
                                for (final r in settled)
                                  r.parts[me] ?? BigInt.zero,
                              ]),
                            ),
                      money(sumMinor(settled.map((r) => r.total))),
                    ],
              spoken:
                  'Totals: ${money(sumMinor(settled.map((r) => r.total))) ?? MoneyAmount.unknown}',
              cells: [
                const SizedBox.shrink(),
                Text('Totals', style: text.titleSmall),
                Text(
                  all.any((r) => r.waiting) ? 'Waiting ones left out' : '',
                  style: text.bodySmall?.copyWith(color: c.secondary),
                ),
              ],
              narrow: AdaptiveRow(
                key: const ValueKey('bill-totals'),
                title: 'Totals',
                subtitle: me == null
                    ? null
                    : 'Your part ${money(sumMinor([for (final r in settled) r.parts[me] ?? BigInt.zero]))}',
                trailing: MoneyAmount(
                  money(sumMinor(settled.map((r) => r.total))),
                ),
                amountUp: true,
              ),
            ),
        ],
      );
    }

    // How the totals are worked out (review 5).
    void explain() {
      final counted = [
        for (final r in all)
          if (!r.waiting) r,
      ];
      showFormulas(
        context,
        title: 'Shared expenses',
        hidden: source.hidden,
        unavailable: !loaded || !g.complete,
        lines: totalsFormulas(
          amount,
          totals: [for (final r in counted) r.total],
          people: [
            for (final p in people)
              (
                name(p),
                sumMinor([for (final r in counted) r.parts[p] ?? BigInt.zero]),
              ),
          ],
          waiting: all.length - counted.length,
        ),
      );
    }

    return OverviewCard(
      key: const ValueKey('shared-bills'),
      title: 'Shared expenses',
      info: explain,
      caption: 'What the group bought, newest first',
      corner: widget.onPage == null && widget.onRepeating == null
          ? null
          : CardMenu(
              key: const ValueKey('shared-bills-menu'),
              tooltip: 'More',
              items: [
                if (widget.onPage != null && all.isNotEmpty)
                  MenuItemButton(
                    key: const ValueKey('shared-bills-page'),
                    leadingIcon: const Icon(Icons.open_in_new),
                    onPressed: widget.onPage,
                    child: const Text('Open as a page'),
                  ),
                if (widget.onRepeating != null)
                  MenuItemButton(
                    key: const ValueKey('shared-bills-repeating'),
                    leadingIcon: const Icon(Icons.event_repeat_outlined),
                    onPressed: widget.onRepeating,
                    child: const Text('Repeating bills'),
                  ),
              ],
            ),
      child: !loaded
          ? const NotAvailable('Expenses show once your records are complete.')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (readyRows != null) ...[
                  readyRows,
                  const SizedBox(height: Space.sm),
                ],
                if (all.isEmpty)
                  widget.empty
                else ...[
                  controls,
                  const SizedBox(height: Space.sm),
                  // A swipe on the rows changes the filter, as the other
                  // filters do (review 6).
                  SwipeChoices<ExpenseFilter>(
                    choices: ExpenseFilter.values,
                    selected: filter,
                    onSelected: pick,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (rows.isEmpty)
                          const EmptyState(
                            icon: Icons.filter_alt_off_outlined,
                            title: 'None here',
                            message: 'No expenses match this. Choose All to see every one.',
                          )
                        else
                          LayoutBuilder(
                            builder: (context, box) => table(box.maxWidth),
                          ),
                        if (rows.length > shown)
                          ShowMore(
                            left: rows.length - shown,
                            onPressed: () =>
                                setState(() => shown += widget.pageSize),
                          )
                        else
                          const ListEnd(key: ValueKey('shared-bills-end')),
                      ],
                    ),
                  ),
                ],
              ],
            ),
    );
  }

  Widget _row(SharedBillRow r, String? me, String? Function(BigInt?) money) =>
      AdaptiveRow(
        key: ValueKey('bill-${r.id}'),
        title: r.name,
        amountUp: true,
        trailing: MoneyAmount(money(r.total)),
        status: _status(r),
        // Two lines on purpose: the date, then who paid and my part
        // (review 6), so each line breaks in the same place.
        subtitle: [
          civilDay(r.date),
          detailLine([
            r.paidBy,
            r.part == null || r.part == BigInt.zero
                ? 'you’re not in it'
                : 'your part ${money(r.part) ?? MoneyAmount.unknown}',
          ]),
        ].join('\n'),
        onTap: () => widget.onOpen(r),
      );
}

/// What a row says beyond its name: waiting, corrected or refunded.
String? _status(SharedBillRow r) {
  final words = [
    if (r.waiting) 'Waiting to sync',
    if (r.corrected) 'Corrected',
    if (r.refunds > 0) 'Refunded',
  ];
  return words.isEmpty ? null : words.join(' · ');
}

/// Who paid, as names: "Nico", "You and Nico", "3 people".
String _paidBy(SharedGroup g, SharedBillRow r, String? me) {
  final p = r.payers.toList()
    ..sort((a, b) => a == me ? -1 : (b == me ? 1 : a.compareTo(b)));
  return switch (p) {
    [] => 'Nobody',
    [final one] => personLabel(g, one, me),
    [final a, final b] =>
      '${personLabel(g, a, me)} and ${personLabel(g, b, me)}',
    _ => '${p.length} people',
  };
}

/// Where the user stands, the accent tile some pages still use.
KpiTile standingTile(
  SharedSource source,
  SharedGroup g,
  List<String> labels, {
  String? line,
}) {
  final amount = source.amount;
  final loaded = source.complete, whole = loaded && g.complete;
  final standing = sharedStanding(g, g.participant(source.actor ?? ''));
  final hasAmount =
      standing.kind == StandingKind.owedToYou ||
      standing.kind == StandingKind.youOwe;
  Widget figure(String? text, {MoneyKind kind = MoneyKind.neutral}) =>
      MoneyAmount(
        text,
        kind: kind,
        size: MoneySize.tile,
        textAlign: TextAlign.start,
      );
  return KpiTile(
    key: const ValueKey('shared-standing'),
    labels: labels,
    accent: true,
    icon: Icons.account_balance_wallet_outlined,
    label: 'Where you stand',
    value: !whole || standing.kind == StandingKind.unknown
        ? figure(null)
        : hasAmount
        ? figure(
            amount(standing.amount),
            kind: standing.kind == StandingKind.owedToYou
                ? MoneyKind.owedToYou
                : MoneyKind.owed,
          )
        : figure(standing.kind.label),
    change: hasAmount && whole ? StandingWords(standing.kind) : null,
    caption: !loaded
        ? null
        : [
            !g.complete
                ? 'You’ve left this group, so this is only your earlier records.'
                : standing.projected == null
                ? 'Confirmed payments only'
                : '${positionWords(standing.projected!, amount)} if waiting payments are confirmed',
            ?line,
          ].join('\n'),
  );
}

/// The direction, in words and an arrow, so color is never the only cue.
class StandingWords extends StatelessWidget {
  const StandingWords(this.kind, {super.key});
  final StandingKind kind;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final owed = kind == StandingKind.owedToYou;
    final ink = owed ? c.owedToYou.$1 : c.text;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          owed ? Icons.south_west : Icons.north_east,
          size: Space.md,
          color: ink,
        ),
        const SizedBox(width: Space.xxs),
        Flexible(
          child: Text(
            kind.label,
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(color: ink),
          ),
        ),
      ],
    );
  }
}
