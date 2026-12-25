import 'dart:async';

import '../life/groceries_data.dart' show GroceryList;
import '../life/groceries_source.dart' show groceriesOf, groceriesShown;
import '../life/groceries_tab.dart' show openGroceryList;

import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../features/finance/presentation/money_screen.dart'
    show debtsShown, groupsShown, moneySourceOf;
import '../finance/money_cards.dart' show logAgainMenu;
import '../finance/money_data.dart' show dayLabel;
import '../life/life_domain.dart' show LifeType;
import '../life/life_hub.dart' show lifeSource;
import '../local/finance_domain.dart' show civilToday;
import '../prototype/scenarios.dart';
import '../shared/shared_domain.dart' show SharedGroup;
import '../shared/group_tools.dart' show groupTools, toolHistoryRows;
import '../shared/shared_hub.dart';
import '../shared/shared_pages.dart' show SharedFlows;
import '../profile/what_to_show.dart' show sectionsOff;
import 'app_tour.dart' show SectionTourButton, SectionTourOffer;
import 'history_data.dart';
import 'overview_dashboard.dart' show overviewLongDate;
import 'section_tours.dart' show SectionTourTargets;
import 'shell_navigation.dart';
import 'tour_sample.dart';

/// The parts History offers a chip for (What to show): Money and Life
/// always, Debts and Groups while they're on. Rows of every part still list
/// under All, since a part that holds records is on (R11). A section tour's
/// sample (1.0) follows the same rules.
List<HistoryPart> historyParts(PrototypeSession session) {
  // A section that's off holds nothing, so its chip goes too (R19).
  final off = sectionsOff(session);
  return [
    if (!off.contains(AppDestination.money)) HistoryPart.money,
    if (debtsShown(session) && !off.contains(AppDestination.debts))
      HistoryPart.debts,
    if (groupsShown(session)) HistoryPart.groups,
    if (!off.contains(AppDestination.life)) HistoryPart.life,
  ];
}

/// What History reads and how it opens a row, kept by the shell so the
/// section, the Windows Overview's Recent and search share one index.
/// The scope pill, the typed words and By part live here too, because the
/// section's screen is rebuilt when the shell moves it to another chip.
class HistoryFeed extends ChangeNotifier {
  HistoryFeed(this.session, this.hub) {
    TourSample.listenable.addListener(notifyListeners);
  }
  final PrototypeSession session;
  final SharedHub hub;

  @override
  void dispose() {
    TourSample.listenable.removeListener(notifyListeners);
    super.dispose();
  }

  /// A look inside Money, from Card history, Planning history or Imported
  /// history. Only on the Money chip.
  HistoryScope? scope;

  /// Words typed in History's field, or brought from search's See all.
  String query = '';
  bool byPart = false;

  /// Opens a group's own History tab (the shell's way there).
  void Function(String group)? openGroup;

  /// Sets what the section shows next; the shell moves to the chip.
  void show({HistoryScope? scope, String query = ''}) {
    this.scope = scope;
    this.query = query;
    if (scope != null || query.isNotEmpty) byPart = false;
    notifyListeners();
  }

  void clearScope() {
    scope = null;
    notifyListeners();
  }

  void setByPart(bool value) {
    byPart = value;
    notifyListeners();
  }

  void setQuery(String value) => query = value;

  /// The heading: "History", "History · Debts", "History · Money · Cards".
  String heading(HistoryPart? part) => [
    'History',
    ?part?.label,
    if (part == HistoryPart.money) ?scope?.label,
  ].join(' · ');

  // The index, made again only when a source changes.
  Object? _money, _life, _hidden, _groupsKey, _groceries, _tools;
  List<SharedGroup> _groups = const [];
  HistoryIndex? _index;
  bool _complete = true;

  /// Whether every part's records are in. Money, Debts and Groups wait for
  /// the first download, as their own screens do.
  bool get complete => _complete;

  HistoryIndex index(BuildContext context) {
    // A section tour's sample (1.0) comes from each part's own source.
    final money = moneySourceOf(context, session);
    final life = lifeSource(context, session);
    final shared = hub.source();
    final groups = shared.complete ? shared.groups : const <SharedGroup>[];
    final hidden = money.hidden;
    final groceries = groceriesShown(session)
        ? groceriesOf(session).lists
        : const <GroceryList>[];
    // Bought items, finished tasks and plans in groups with tools (0.8),
    // under Groups. Lists keep no history, so these come from their state.
    final tools = [
      for (final g in groups)
        if (groupTools(g).isNotEmpty &&
            g.active(g.participant(shared.actor ?? '')))
          for (final r in toolHistoryRows(
            hub.toolsFor(g),
            g,
            g.participant(shared.actor ?? ''),
          ))
            (g, r),
    ];
    final toolsKey = tools.map((x) => '${x.$2.id}:${x.$2.at}').join(',');
    final same =
        identical(_money, money.snapshot) &&
        identical(_life, life.log) &&
        identical(_groceries, groceries) &&
        _tools == toolsKey &&
        _hidden == hidden &&
        _complete == money.complete &&
        _sameGroups(groups);
    if (same && _index != null) return _index!;
    _money = money.snapshot;
    _life = life.log;
    _groceries = groceries;
    _tools = toolsKey;
    _hidden = hidden;
    _groups = groups;
    _groupsKey = Object();
    _complete = money.complete;
    final today = civilToday();
    return _index = HistoryIndex([
      if (money.complete)
        ...moneyHistory(
          money.snapshot,
          amount: money.amount,
          hidden: hidden,
          categoryName: money.categoryName,
        ),
      ...lifeHistory(life.log, exists: life.records.containsKey),
      ...groceryHistory(
        groceries,
        logged: (l) {
          if (l.logged.isEmpty || !money.complete) return null;
          final r = money.snapshot.current
              .where((r) => r.actionId == l.logged)
              .lastOrNull;
          if (r == null) return null;
          return hidden ? 'Amount hidden' : money.amount(r.amount.abs());
        },
      ),
      ...groupHistory(
        groups,
        me: (g) => g.participant(shared.actor ?? ''),
        today: today,
        amount: shared.amount,
      ),
      for (final (g, r) in tools)
        if (r.date != null)
          HistoryEntry(
            id: 'group-tool-${g.id}-${r.id}',
            part: HistoryPart.groups,
            day: r.date!,
            at: DateTime.tryParse(r.at ?? ''),
            order: 0,
            target: GroupTarget(g.id, bill: r.bill),
            make: () => HistoryWords(r.title, g.name),
          ),
    ]);
  }

  bool _sameGroups(List<SharedGroup> groups) {
    if (_groupsKey == null || groups.length != _groups.length) return false;
    for (var i = 0; i < groups.length; i++) {
      if (!identical(groups[i], _groups[i])) return false;
    }
    return true;
  }

  /// Each row's ⋯ (0.8, S1): Log again on a money row that can be logged
  /// again; null where Log again isn't offered at all, as in the demo.
  Widget? Function(HistoryEntry e)? menus(BuildContext context) {
    final money = moneySourceOf(context, session);
    if (money.actions.logAgain == null || !money.complete) return null;
    return (e) {
      if (e.target case MoneyTarget(:final id)) {
        final r = money.snapshot.revisions.where((r) => r.id == id).firstOrNull;
        return r == null ? null : logAgainMenu(money, r);
      }
      return null;
    };
  }

  /// Opens what [e] is about, on the page it opens everywhere else.
  void open(BuildContext context, HistoryEntry e) {
    final target = e.target;
    switch (target) {
      case MoneyTarget(:final id):
        moneySourceOf(context, session).actions.openRecord(id);
      case LifeTarget(:final id, :final type):
        final a = lifeSource(context, session).actions;
        switch (type) {
          case LifeType.task:
            a.openTask(id);
          case LifeType.personal:
            a.openEvent(id);
          case LifeType.learning || LifeType.book:
            a.openEntry(id);
          case LifeType.application:
            a.openApplication(id);
          case LifeType.careerEvent:
            a.openStep(id);
          case LifeType.document:
            break;
        }
      case GroceryTarget(:final list):
        if (groceriesOf(session).list(list) != null) {
          openGroceryList(context, session, list);
        }
      case GroupTarget():
        final shared = hub.source();
        final me = shared.actor ?? '';
        final full = groupRowTarget(
          e,
          shared.groups,
          me: (g) => g.participant(me),
          today: shared.today,
        );
        if (full is! GroupTarget) return;
        final g = shared.groups.where((x) => x.id == full.group).firstOrNull;
        if (g == null) return;
        if (full.bill != null && g.bills.containsKey(full.bill)) {
          SharedFlows(hub).openBill(context, g, full.bill!);
        } else if (full.payment != null &&
            g.settlements.containsKey(full.payment)) {
          SharedFlows(hub).openPayment(context, g, full.payment!);
        } else {
          openGroup?.call(g.id);
        }
      case null:
        break;
    }
  }
}

/// Opens History from a door elsewhere in the app ("History" in Debts,
/// Cards, Planning and Money's corner menus). Does nothing outside the
/// shell, so a section still works on its own in tests.
void showHistory(
  BuildContext context, {
  HistoryPart? part,
  HistoryScope? scope,
  String query = '',
}) =>
    ShellNavigation.read(context)?.openHistory
        ?.call(part?.label, scope?.label, query);

/// "What did I do?": one list by day, every row labelled by its part, with
/// chips, search, and By part in the corner menu (§2 History).
class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key, required this.feed, this.part});
  final HistoryFeed feed;

  /// The chip it opens on (the shell's tab for History); null is All.
  final HistoryPart? part;
  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  late HistoryPart? part = widget.part;
  late final search = TextEditingController(text: widget.feed.query);
  late String query = widget.feed.query;
  Timer? typing;

  HistoryFeed get feed => widget.feed;

  @override
  void initState() {
    super.initState();
    feed.addListener(_feedChanged);
  }

  @override
  void dispose() {
    feed.removeListener(_feedChanged);
    typing?.cancel();
    search.dispose();
    super.dispose();
  }

  /// Search's See all brings its words here.
  void _feedChanged() {
    if (feed.query != query) {
      search.text = feed.query;
      query = feed.query;
    }
    if (mounted) setState(() {});
  }

  void choose(HistoryPart? next) {
    ShellNavigation.reportTab(
      context,
      next?.label ?? 'All',
      of: AppDestination.history,
    );
    setState(() => part = next);
  }

  /// One scan per pause in typing, not per key.
  void typed(String value) {
    feed.setQuery(value);
    typing?.cancel();
    typing = Timer(Motion.short, () {
      if (mounted) setState(() => query = value);
    });
  }

  @override
  Widget build(BuildContext context) {
    final desktop = isDesktop(context);
    final today = civilToday();
    final parts = historyParts(feed.session);
    final part = parts.contains(this.part) ? this.part : null;
    final scope = part == HistoryPart.money ? feed.scope : null;
    final index = feed.index(context);
    final heading = feed.heading(part);

    final field = TourTarget(
      id: SectionTourTargets.historySearch,
      child: CompactForm(
        child: Semantics(
          label: 'Search what you did',
          textField: true,
          child: TextField(
            key: const ValueKey('history-search'),
            controller: search,
            decoration: InputDecoration(
              hintText: 'Search what you did',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: search.text.isEmpty
                  ? null
                  : AppIconButton(
                      icon: Icons.close,
                      tooltip: 'Clear search',
                      onPressed: () {
                        search.clear();
                        typing?.cancel();
                        feed.setQuery('');
                        setState(() => query = '');
                      },
                    ),
            ),
            onChanged: typed,
          ),
        ),
      ),
    );
    final chips = TourTarget(
      id: SectionTourTargets.historyParts,
      child: MiniSegmented<HistoryPart?>(
        key: const ValueKey('history-parts'),
        label: 'Part',
        options: [(null, 'All'), for (final p in parts) (p, p.label)],
        selected: part,
        onSelected: choose,
      ),
    );
    final menu = AppMenuAnchor(
      alignmentOffset: const Offset(0, Space.xs),
      useRootOverlay: true,
      menuChildren: [
        for (final (byPart, label, icon) in [
          (false, 'By day', Icons.view_list_outlined),
          (true, 'By part', Icons.grid_view_outlined),
        ])
          MenuItemButton(
            key: ValueKey('history-layout-$label'),
            leadingIcon: Icon(icon),
            trailingIcon: feed.byPart == byPart
                ? const Icon(Icons.check)
                : null,
            onPressed: () => feed.setByPart(byPart),
            child: Text(label),
          ),
      ],
      builder: (context, controller, _) => TourTarget(
        id: SectionTourTargets.historyLayout,
        child: AppIconButton(
          key: const ValueKey('history-layout'),
          icon: Icons.settings_outlined,
          tooltip: 'Layout: ${feed.byPart ? 'By part' : 'By day'}',
          onPressed: () =>
              controller.isOpen ? controller.close() : controller.open(),
        ),
      ),
    );
    final pill = scope == null
        ? null
        : ChipButton(
            scope.label,
            key: const ValueKey('history-scope'),
            icon: Icons.close,
            spoken: 'Only ${scope.label}. Show all of Money',
            onPressed: feed.clearScope,
          );
    // A phone's tour button ends the search row; Windows has it on the
    // title row (1.0).
    final phoneTour = desktop
        ? const <Widget>[]
        : SectionTourButton.after(context, AppDestination.history);
    final controls = LayoutBuilder(
      builder: (context, box) {
        final row = Row(
          children: [
            Flexible(child: chips),
            if (pill != null) ...[const SizedBox(width: Space.sm), pill],
            const SizedBox(width: Space.xs),
            menu,
          ],
        );
        return narrowAt(context, box.maxWidth, tableBase)
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  phoneTour.isEmpty
                      ? field
                      : Row(
                          children: [
                            Expanded(child: field),
                            ...phoneTour,
                          ],
                        ),
                  const SizedBox(height: Space.sm),
                  row,
                ],
              )
            : Row(
                children: [
                  Expanded(child: field),
                  const SizedBox(width: Space.md),
                  Flexible(child: row),
                  ...phoneTour,
                ],
              );
      },
    );

    final notice = feed.complete
        ? null
        : const InlineNotice(
            'Money and Debts show here once all your records have downloaded.',
            title: 'Still getting your records from your other device',
            tone: NoticeTone.warning,
          );

    final Widget body;
    if (feed.byPart && query.trim().isEmpty) {
      final shownParts = part == null ? parts : [part];
      final cards = [
        for (final p in shownParts)
          _PartCard(
            key: ValueKey('history-part-${p.label}'),
            part: p,
            entries: index.where(part: p).take(desktop ? 5 : 3).toList(),
            today: today,
            onOpen: (e) => feed.open(context, e),
            onSeeAll: () {
              feed.setByPart(false);
              choose(p);
            },
          ),
      ];
      body = DashboardGrid(
        key: const ValueKey('history-by-part'),
        cards: desktop ? [for (final c in cards) (c, 6, 12)] : null,
        stacked: cards,
      );
    } else {
      final rows = index.where(part: part, scope: scope, query: query);
      body = OverviewCard(
        key: const ValueKey('history-card'),
        title: query.trim().isEmpty ? 'By day' : 'Found',
        caption: query.trim().isEmpty
            ? 'Newest first'
            : '${rows.length} ${rows.length == 1 ? 'match' : 'matches'}',
        child: rows.isEmpty
            ? TourTarget(
                // A section tour's first step points here with nothing
                // logged yet (1.0, milestone 4); a search finding nothing
                // isn't that.
                id: query.trim().isEmpty ? 'history-lead' : 'history-none',
                child: EmptyState(
                  icon: query.trim().isEmpty ? Icons.history : Icons.search,
                  title: query.trim().isEmpty
                      ? 'Nothing here yet'
                      : 'Nothing matches "${query.trim()}"',
                  message: query.trim().isEmpty
                      ? 'What you log and change shows here, newest first.'
                      : 'Search looks through what you did and what it was about, not amounts.',
                ),
              )
            : HistoryTable(
                key: ValueKey(('history-table', part, scope, query)),
                entries: rows,
                today: today,
                days: true,
                onOpen: (e) => feed.open(context, e),
                menu: feed.menus(context),
              ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (desktop) ...[
          Row(
            children: [
              Expanded(
                child: PageHeader(
                  heading,
                  caption: 'As of ${overviewLongDate(today)} · newest first',
                ),
              ),
              ...SectionTourButton.after(context, AppDestination.history),
            ],
          ),
          const SizedBox(height: Space.lg),
        ],
        controls,
        SizedBox(height: Space.cardGapOf(context)),
        // The tour's first-time offer (1.0), under the search and chips.
        if (SectionTourOffer.of(context, AppDestination.history)
            case final offer?) ...[
          offer,
          SizedBox(height: Space.cardGapOf(context)),
        ],
        if (notice != null) ...[
          notice,
          SizedBox(height: Space.cardGapOf(context)),
        ],
        // A swipe on the list changes the chip; the search and the chips
        // stay put (24 November).
        SwipeChoices<HistoryPart?>(
          choices: [null, ...parts],
          selected: part,
          onSelected: choose,
          child: TourTarget(id: SectionTourTargets.historyList, child: body),
        ),
      ],
    );
  }
}

/// History's rows: on a wide card a table (Part, What you did, Title,
/// Amount), on a narrow one two lines each, what I did with the part at
/// its end, then the title with the amount. [days] adds a header per day.
/// 50 rows, then Show more.
class HistoryTable extends StatefulWidget {
  const HistoryTable({
    super.key,
    required this.entries,
    required this.today,
    required this.onOpen,
    this.days = false,
    this.pageSize = 50,
    this.footer,
    this.menu,
  });
  final List<HistoryEntry> entries;
  final String today;
  final ValueChanged<HistoryEntry> onOpen;

  /// Each row's ⋯ (Log again), or the same space empty; null leaves the
  /// rows without it (`HistoryFeed.menus`).
  final Widget? Function(HistoryEntry e)? menu;
  final bool days;
  final int pageSize;

  /// Replaces Show more and the list's end (a card's own link).
  final Widget? footer;
  @override
  State<HistoryTable> createState() => _HistoryTableState();
}

class _HistoryTableState extends State<HistoryTable> {
  late int shown = widget.pageSize;

  /// Everything after today shares one band, as in Activity.
  String band(HistoryEntry e) =>
      e.day.compareTo(widget.today) > 0 ? 'later' : e.day;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: c.secondary);
    final visible = widget.entries.take(shown).toList();
    final rows = <AppTableRow>[];
    String? day;
    for (final e in visible) {
      final next = band(e);
      if (widget.days && next != day) {
        day = next;
        rows.add(
          AppTableRow.header(
            'history-day-$next',
            Semantics(
              header: true,
              child: Text(
                dayLabel(
                  next == 'later' ? civilAfter(widget.today) : next,
                  widget.today,
                ),
                style: text.labelMedium?.copyWith(color: c.text),
              ),
            ),
          ),
        );
      }
      final w = e.words;
      final open = e.target == null ? null : () => widget.onOpen(e);
      final menus = widget.menu != null;
      final menu = widget.menu?.call(e);
      rows.add(
        AppTableRow(
          action: menu,
          id: e.id,
          spoken: [
            w.what,
            if (w.title.isNotEmpty) w.title,
            e.part.label,
            ?w.amount,
          ].join(', '),
          onTap: open,
          cells: [
            Text(e.part.label, style: muted),
            Text(w.what, style: text.bodyMedium),
            Text(w.title, style: text.bodyMedium),
          ],
          // Nothing to do with money: a dash, not "Not available yet".
          money: [w.amount ?? '—'],
          narrow: () {
            final row = KeyedSubtree(
              key: ValueKey('history-row-${e.id}'),
              child: LayoutBuilder(
                // The part above the amount, both at the row's end, so every
                // row's part lines up whatever its amount (or none). They
                // stay beside the text, centred with the chevron, and go
                // under it only when the text would be left too narrow
                // (large text): a phone's row with its ⋯ is under 336, which
                // used to stack every row (fixed 27 November).
                builder: (context, box) {
                  final label = TextPainter(
                    text: TextSpan(text: e.part.label, style: muted),
                    textDirection: Directionality.of(context),
                    textScaler: MediaQuery.textScalerOf(context),
                    maxLines: 1,
                  )..layout();
                  final end = [
                    label.width,
                    if (w.amount != null) moneyColumnWidth(context, [w.amount]),
                  ].reduce((a, b) => a > b ? a : b);
                  label.dispose();
                  final room =
                      box.maxWidth -
                      ListRow.horizontalPadding * 2 -
                      (open == null
                          ? 0
                          : ListRow.leadingSize(context) + Space.sm) -
                      Space.lg -
                      end;
                  return ListRow(
                    title: w.what,
                    subtitle: w.title.isEmpty ? null : w.title,
                    trailing: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(e.part.label, style: muted),
                        if (w.amount != null) MoneyAmount(w.amount),
                      ],
                    ),
                    stackTrailing: narrowAt(context, room, titleBase),
                    onTap: open,
                  );
                },
              ),
            );
            // A row with no ⋯ runs to the card's edge on a phone, so its part,
            // amount and chevron end where the other rows' ⋯ does (my
            // review, 27 November). Windows' table keeps the empty column.
            return menus && menu != null
                ? RowWithMenu(row: row, menu: menu)
                : row;
          }(),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTable(
          key: const ValueKey('history-rows'),
          animate: true,
          dense: true,
          columns: const [
            (label: 'Part', flex: 0, width: Space.xxxl + Space.lg),
            (label: 'What you did', flex: 3, width: null),
            (label: 'Title', flex: 3, width: null),
          ],
          moneyColumns: const ['Amount'],
          actionSlot: widget.menu == null ? null : RowMenu.slot,
          rows: rows,
        ),
        if (widget.footer != null)
          widget.footer!
        else if (widget.entries.length > shown) ...[
          const SizedBox(height: Space.sm),
          ShowMore(
            key: const ValueKey('history-more'),
            left: widget.entries.length - shown,
            onPressed: () => setState(() => shown += widget.pageSize),
          ),
        ] else
          const ListEnd(key: ValueKey('history-end')),
      ],
    );
  }
}

/// The day after [today], for the band of rows dated later.
String civilAfter(String today) =>
    DateTime.parse('${today}T00:00:00Z')
        .add(const Duration(days: 1))
        .toIso8601String()
        .substring(0, 10);

/// By part: one card per part, its latest rows and See all.
class _PartCard extends StatelessWidget {
  const _PartCard({
    super.key,
    required this.part,
    required this.entries,
    required this.today,
    required this.onOpen,
    required this.onSeeAll,
  });
  final HistoryPart part;
  final List<HistoryEntry> entries;
  final String today;
  final ValueChanged<HistoryEntry> onOpen;
  final VoidCallback onSeeAll;
  @override
  Widget build(BuildContext context) => OverviewCard(
    title: part.label,
    caption: 'Latest first',
    child: entries.isEmpty
        ? EmptyState(
            icon: Icons.history,
            title: 'Nothing yet',
            message: 'What you do in ${part.label} shows here.',
          )
        : HistoryTable(
            entries: entries,
            today: today,
            onOpen: onOpen,
            footer: ListEnd(
              key: ValueKey('history-see-${part.label}'),
              label: 'See all in ${part.label}',
              onPressed: onSeeAll,
            ),
          ),
  );
}

/// The Windows Overview's Recent: the newest rows from every part, closing
/// with "See all in History".
class HistoryRecentCard extends StatelessWidget {
  const HistoryRecentCard({
    super.key,
    required this.feed,
    required this.count,
    required this.onSeeAll,
    this.empty,
  });
  final HistoryFeed feed;
  final int count;
  final VoidCallback onSeeAll;
  final Widget? empty;
  @override
  Widget build(BuildContext context) {
    final entries = feed.index(context).entries.take(count).toList();
    return OverviewCard(
      title: 'Recent',
      caption: 'Every part, newest first',
      trailing: CardLink('See all', onPressed: onSeeAll),
      child: entries.isEmpty
          ? empty ??
                const EmptyState(
                  icon: Icons.history,
                  title: 'Nothing yet',
                  message: 'What you log and change shows here.',
                )
          : HistoryTable(
              entries: entries,
              today: civilToday(),
              days: true,
              onOpen: (e) => feed.open(context, e),
              menu: feed.menus(context),
              footer: ListEnd(
                key: const ValueKey('overview-recent-history'),
                label: 'See all in History',
                onPressed: onSeeAll,
              ),
            ),
    );
  }
}
