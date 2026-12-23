import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../life/agenda_page.dart';
import '../life/calendar_tab.dart';
import '../life/groceries_data.dart';
import '../life/groceries_source.dart';
import '../life/life_cards.dart';
import '../life/life_data.dart';
import '../life/life_domain.dart' show LifeType;
import '../life/life_hub.dart';
import '../life/meals_source.dart';
import '../life/meals_tab.dart' show shortDay;
import '../life/progress_pages.dart' show progressPill;
import '../life/reminder_data.dart';
import '../life/reminders_tab.dart' show reminderTile;
import '../life/tasks_tab.dart' show taskDetails, taskPill;
import '../prototype/scenarios.dart';
import 'overview_cards.dart' show civilLabel, overviewSpan;
import 'overview_dashboard.dart' show overviewLongDate;
import 'overview_data.dart';
import 'overview_home.dart';
import 'tour_sample.dart' show TourSample;
import '../life/life_formulas.dart' show listsFormulas;
import '../life/meals_tab.dart' show dayFormulasOf;

/// The Overview's Life tab on Windows (milestone 13, the audit's layout):
/// the Calendar's four tiles; This week (8) beside Tasks to do (4);
/// Groceries, Meals this week and Learning and books (4 each); Career's next
/// steps (6) beside Coming reminders (6). Each card only for a Life tab I
/// chose or that holds records, and a row closes up around a missing one.
class OverviewLife {
  OverviewLife(this.context, this.session, this.source);
  final BuildContext context;
  final PrototypeSession session;
  final LifeSource source;

  LifeHub get hub => lifeHubOf(session);
  String get today => source.today;
  bool chosen(String tab) => lifeChosen(session, tab);

  /// The tab shows when any of its cards would.
  bool get any =>
      const [
        'Calendar',
        'Tasks',
        'Groceries',
        'Meals',
        'Learning',
        'Books',
        'Career',
      ].any(chosen) ||
      _reminders.isNotEmpty;

  void openTab(String tab) {
    final go = hub.openTab;
    if (go != null) go(tab);
  }

  void openCalendar(String day) {
    hub.select(day);
    openTab('Calendar');
  }

  void openList(LifeListScope scope) => source.actions.openList(
    LifeListPage(
      listenable: session,
      source: (c) => lifeSource(c, session),
      scope: scope,
    ),
    scope.title(today),
  );

  List<ReminderRow> get _reminders {
    final r = source.reminders;
    return r == null ? const [] : comingReminders(r.rows, today);
  }

  /// Monday to Sunday of this week.
  (String, String) get week => duePeriodRange(today, DuePeriod.week);

  /// The grid, in reading order, and the stacked column.
  /// The Life tab's tiles as the Overview tour points at them: Today, This
  /// week, Overdue and Next up.
  static const overviewLifeTiles = [
    'overview-life-today',
    'overview-life-this-week',
    'overview-life-overdue',
    'overview-life-next',
  ];

  (List<GridCard>, List<Widget>) cards() {
    final rows = source.rowsThrough(week.$2);
    final all = LifeCalendar(rows, today, monthStart(today), today);
    final calendar = chosen('Calendar');
    // The Overview tour's steps (1.0): a card's target is named as its
    // key is; the tiles as Life's Calendar names its own.
    Widget target(String id, Widget card) => TourTarget(id: id, child: card);
    final tiles = calendar
        ? [
            for (final (i, t)
                in LifeCalendarTab(
                      source: source,
                      hub: hub,
                      listenable: session,
                      live: (c) => lifeSource(c, session),
                    )
                    .tiles(
                      context,
                      all,
                      openList,
                      onToday: () => openCalendar(today),
                    )
                    .indexed)
              i < overviewLifeTiles.length
                  ? target(overviewLifeTiles[i], t)
                  : t,
          ]
        : const <Widget>[];
    final strip = calendar
        ? target('overview-life-week', weekCard(rows))
        : null;
    final tasks = chosen('Tasks')
        ? target('overview-life-tasks', tasksCard())
        : null;
    final groceries = chosen('Groceries')
        ? target('overview-life-groceries', groceriesCard())
        : null;
    final meals = chosen('Meals')
        ? target('overview-life-meals', mealsCard())
        : null;
    final progress = chosen('Learning') || chosen('Books')
        ? target('overview-life-progress', progressCard())
        : null;
    final career = chosen('Career')
        ? target('overview-life-career', careerCard())
        : null;
    final reminders = _reminders.isEmpty
        ? null
        : target('overview-life-reminders', remindersCard());

    List<GridCard> row(List<Widget?> cards, List<int> spans) {
      final present = [
        for (final (i, c) in cards.indexed)
          if (c != null) (c, spans[i]),
      ];
      final total = present.fold(0, (n, c) => n + c.$2);
      return [
        for (final (c, span) in present)
          // Spread a missing card's columns over the ones left.
          (c, present.length == 1 ? 12 : span * 12 ~/ total, 12),
      ];
    }

    final wide = <GridCard>[
      for (final t in tiles) (t, 3, 6),
      ...row([strip, tasks], [8, 4]),
      ...row([groceries, meals, progress], [4, 4, 4]),
      ...row([career, reminders], [6, 6]),
    ];
    final stacked = [
      ...tiles,
      ?strip,
      ?tasks,
      ?groceries,
      ?meals,
      ?progress,
      ?career,
      ?reminders,
    ];
    return (wide, stacked);
  }

  Widget weekCard(List<LifeRow> rows) {
    final (monday, sunday) = week;
    return OverviewCard(
      key: const ValueKey('overview-life-week'),
      title: 'This week',
      caption: overviewSpan(monday, sunday),
      child: WeekStrip(
        monday: monday,
        today: today,
        rows: [
          for (final r in rows)
            if (r.date.compareTo(monday) >= 0) r,
        ],
        onDay: openCalendar,
        onOpen: source.actions.openRow,
        amount: source.amount,
      ),
    );
  }

  Widget tasksCard() {
    final open = [
      for (final r in taskRows(source.records, today))
        if (r.open) r,
    ];
    final shown = open.take(5).toList();
    return OverviewCard(
      key: const ValueKey('overview-life-tasks'),
      title: 'Tasks to do',
      caption: open.isEmpty ? null : '${open.length} open',
      rowsFirst: open.isNotEmpty,
      child: open.isEmpty
          ? EmptyState(
              icon: Icons.task_alt_outlined,
              title: 'Nothing to do',
              message: 'Tasks you add show here.',
              action: AppButton.secondary(
                'Add task',
                onPressed: source.actions.addTask,
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListGroup(
                  children: [
                    for (final r in shown)
                      AdaptiveRow(
                        key: ValueKey('overview-task-${r.id}'),
                        title: r.title,
                        subtitle: detailLine(taskDetails(r)),
                        trailing: taskPill(r),
                        onTap: () => source.actions.openTask(r.id),
                      ),
                  ],
                ),
                open.length > shown.length
                    ? ListEnd(
                        label: '${open.length - shown.length} more in Tasks',
                        onPressed: () => openTab('Tasks'),
                      )
                    : const ListEnd(),
              ],
            ),
    );
  }

  Widget groceriesCard() {
    final g = groceriesOf(session);
    final open = g.open;
    final shown = open.take(3).toList();
    return OverviewCard(
      key: const ValueKey('overview-life-groceries'),
      title: 'Groceries',
      caption: open.isEmpty
          ? null
          : '${open.length} open ${open.length == 1 ? 'list' : 'lists'}',
      info: !shown.any((l) => l.estimate.any)
          ? null
          : () => showFormulas(
              context,
              title: 'Groceries',
              hidden: TourSample.hides(session),
              lines: listsFormulas((v) => TourSample.amount(session, v), [
                for (final l in shown)
                  if (l.estimate.any) (l.name, l.estimate),
              ]),
            ),
      rowsFirst: open.isNotEmpty,
      child: open.isEmpty
          ? EmptyState(
              icon: Icons.shopping_cart_outlined,
              title: 'No open lists',
              message: 'Your next grocery trip shows here.',
              action: AppButton.secondary(
                'Open Groceries',
                onPressed: () => openTab('Groceries'),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListGroup(
                  leading: true,
                  children: [for (final l in shown) _listRow(l)],
                ),
                open.length > shown.length
                    ? ListEnd(
                        label:
                            '${open.length - shown.length} more in Groceries',
                        onPressed: () => openTab('Groceries'),
                      )
                    : const ListEnd(),
              ],
            ),
    );
  }

  Widget _listRow(GroceryList l) {
    final e = l.estimate;
    return AdaptiveRow(
      key: ValueKey('overview-grocery-${l.id}'),
      leading: Icons.shopping_cart_outlined,
      title: l.date.isEmpty ? l.name : '${l.name} · ${shortDay(l.date)}',
      subtitle: detailLine([
        '${l.count} in the cart',
        if (e.any) 'about ${TourSample.amount(session, e.centavos)}',
      ]),
      onTap: () => openTab('Groceries'),
    );
  }

  Widget mealsCard() {
    final m = mealsOf(session);
    final (monday, sunday) = week;
    final days = <(String, List<PlannedMeal>)>[
      for (var d = today; d.compareTo(sunday) <= 0; d = addCivilDays(d, 1))
        if (m.plannedOn(d).isNotEmpty) (d, m.plannedOn(d)),
    ];
    final cooks = m.cookDaysBetween(today, sunday);
    return OverviewCard(
      key: const ValueKey('overview-life-meals'),
      title: 'Meals this week',
      caption: overviewSpan(monday, sunday),
      // Food today is the card's one worked-out figure.
      info: dayFormulasOf(context, m, today, title: 'Meals this week'),
      rowsFirst: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListGroup(
            leading: true,
            children: [
              AtHomeCard.foodRow(
                context,
                session,
                today,
                () => openTab('Meals'),
              ),
              for (final c in cooks.take(2))
                AdaptiveRow(
                  key: ValueKey('overview-cook-${c.plan.id}-${c.day}'),
                  leading: Icons.soup_kitchen_outlined,
                  title: 'Cook · ${c.plan.name}',
                  subtitle: c.day == today ? 'Today' : shortDay(c.day),
                  onTap: () => openTab('Meals'),
                ),
              for (final (d, meals) in days.take(3))
                AdaptiveRow(
                  key: ValueKey('overview-meals-$d'),
                  leading: Icons.restaurant_menu_outlined,
                  title: d == today ? 'Today' : shortDay(d),
                  subtitle: {
                    for (final p in meals) p.dish?.name ?? 'A removed recipe',
                  }.join(', '),
                  onTap: () => openTab('Meals'),
                ),
            ],
          ),
          if (days.isEmpty && cooks.isEmpty)
            const ListEnd(label: 'No meals planned for the rest of the week')
          else
            const ListEnd(),
        ],
      ),
    );
  }

  Widget progressCard() {
    final rows =
        [
          if (chosen('Learning'))
            for (final r in progressRows(
              source.records,
              LifeType.learning,
              today,
            ))
              if (r.open) (r, false),
          if (chosen('Books'))
            for (final r in progressRows(source.records, LifeType.book, today))
              if (r.open) (r, true),
        ]..sort((a, b) {
          // In progress first, then by what's due soonest.
          if (a.$1.inProgress != b.$1.inProgress) {
            return a.$1.inProgress ? -1 : 1;
          }
          if (a.$1.due.isEmpty != b.$1.due.isEmpty) {
            return a.$1.due.isEmpty ? 1 : -1;
          }
          return a.$1.due.compareTo(b.$1.due);
        });
    final shown = rows.take(4).toList();
    return OverviewCard(
      key: const ValueKey('overview-life-progress'),
      title: 'Learning and books',
      caption: rows.isEmpty ? null : '${rows.length} going',
      rowsFirst: rows.isNotEmpty,
      child: rows.isEmpty
          ? const EmptyState(
              icon: Icons.menu_book_outlined,
              title: 'Nothing on the go',
              message: 'Courses and books you add show here.',
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListGroup(
                  leading: true,
                  children: [
                    for (final (r, book) in shown)
                      Column(
                        key: ValueKey('overview-progress-${r.id}'),
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AdaptiveRow(
                            leading: book
                                ? Icons.menu_book_outlined
                                : Icons.school_outlined,
                            title: r.title,
                            subtitle: detailLine([
                              if (r.hasTotal)
                                '${r.done} of ${r.total}'
                              else
                                r.status,
                              if (r.due.isNotEmpty) 'Due ${civilLabel(r.due)}',
                            ]),
                            pill: r.late ? progressPill(r) : null,
                            onTap: () => source.actions.openEntry(r.id),
                          ),
                          if (r.hasTotal)
                            Padding(
                              padding: const EdgeInsetsDirectional.only(
                                start: Space.xxxl,
                                end: Space.md,
                                bottom: Space.sm,
                              ),
                              child: SlimBar(fraction: r.done / r.total),
                            ),
                        ],
                      ),
                  ],
                ),
                rows.length > shown.length
                    ? ListEnd(
                        label: '${rows.length - shown.length} more',
                        onPressed: () =>
                            openTab(shown.last.$2 ? 'Books' : 'Learning'),
                      )
                    : const ListEnd(),
              ],
            ),
    );
  }

  Widget careerCard() => LifeRowsCard(
    key: const ValueKey('overview-life-career'),
    title: 'Career: next steps',
    caption: 'Overdue follow-ups first',
    rows: nextSteps(careerRows(source.records, today, source.timezone)),
    amount: source.amount,
    onOpen: source.actions.openRow,
    limit: 4,
    onMore: () => openTab('Career'),
    empty: const EmptyState(
      icon: Icons.work_outline,
      title: 'No next steps',
      message: 'Interviews and follow-ups you add show here.',
    ),
  );

  Widget remindersCard() {
    final rows = _reminders;
    final shown = rows.take(4).toList();
    final timezone = source.reminders!.timezone;
    return OverviewCard(
      key: const ValueKey('overview-life-reminders'),
      title: 'Coming reminders',
      caption: 'Nearest first, on this device',
      rowsFirst: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListGroup(
            children: [
              for (final r in shown)
                reminderTile(
                  context,
                  session,
                  r,
                  timezone,
                  shownIn: source.timezone,
                ),
            ],
          ),
          rows.length > shown.length
              ? ListEnd(
                  label: '${rows.length - shown.length} more',
                  onPressed: () => openLifeReminders(context, session),
                )
              : const ListEnd(),
        ],
      ),
    );
  }
}

/// This week (picked 26 November, replacing seven boxes of titles): a row of
/// seven day chips, Monday to Sunday, each with its date and how many items
/// it holds, today marked; under them the chosen day's items as rows, each
/// with its kind's icon, its time or Due, and a red pill when it's late.
/// It opens on today. A day with more than [WeekStrip.limit] items ends with
/// a link to the Calendar on that day. Too narrow for seven chips, they
/// scroll sideways.
class WeekStrip extends StatefulWidget {
  const WeekStrip({
    super.key,
    required this.monday,
    required this.today,
    required this.rows,
    required this.onDay,
    required this.onOpen,
    required this.amount,
  });
  final String monday, today;
  final List<LifeRow> rows;

  /// Opens the Calendar on a day.
  final ValueChanged<String> onDay;
  final ValueChanged<LifeRow> onOpen;
  final String Function(BigInt) amount;

  static const limit = 6;

  @override
  State<WeekStrip> createState() => _WeekStripState();
}

class _WeekStripState extends State<WeekStrip> {
  late String selected = _start;

  String get _start {
    final w = widget;
    final sunday = addCivilDays(w.monday, 6);
    final inWeek =
        w.today.compareTo(w.monday) >= 0 && w.today.compareTo(sunday) <= 0;
    return inWeek ? w.today : w.monday;
  }

  @override
  void didUpdateWidget(WeekStrip old) {
    super.didUpdateWidget(old);
    if (old.monday != widget.monday) selected = _start;
  }

  List<LifeRow> on(String d) => [
    for (final r in widget.rows)
      if (r.date == d) r,
  ];

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final w = widget;
    final days = [for (var i = 0; i < 7; i++) addCivilDays(w.monday, i)];
    final rows = on(selected);
    final shown = rows.take(WeekStrip.limit).toList();
    final isToday = selected == w.today;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final chipWidth = (Space.xxxl + Space.lg) * scale;

    Widget chip(String d) => _DayChip(
      key: ValueKey('overview-week-$d'),
      day: d,
      today: w.today,
      count: on(d).length,
      selected: d == selected,
      onTap: () => setState(() => selected = d),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, box) => box.maxWidth >= chipWidth * 7
              ? Row(
                  children: [
                    for (final (i, d) in days.indexed) ...[
                      if (i > 0) const SizedBox(width: Space.xs),
                      Expanded(child: chip(d)),
                    ],
                  ],
                )
              : NoTabSwipe(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final (i, d) in days.indexed) ...[
                          if (i > 0) const SizedBox(width: Space.xs),
                          SizedBox(width: chipWidth, child: chip(d)),
                        ],
                      ],
                    ),
                  ),
                ),
        ),
        const SizedBox(height: Space.md),
        Divider(height: 1, color: c.divider),
        const SizedBox(height: Space.sm),
        LabelAmount(
          label: Semantics(
            header: true,
            child: Text(
              isToday
                  ? 'Today · ${overviewLongDate(selected)}'
                  : overviewLongDate(selected),
              key: const ValueKey('overview-week-heading'),
              style: text.labelLarge,
            ),
          ),
          amount: CardLink(
            'Open in Calendar',
            key: const ValueKey('overview-week-calendar'),
            onPressed: () => w.onDay(selected),
          ),
        ),
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: Space.sm),
            child: Text(
              'Nothing on this day.',
              style: text.bodyMedium?.copyWith(color: c.secondary),
            ),
          )
        else
          ListGroup(
            leading: true,
            children: [
              for (final r in shown)
                lifeRowTile(context, r, w.amount, w.onOpen, date: false),
            ],
          ),
        if (shown.any((r) => r.money)) const LifeMoneyNote(),
        rows.length > shown.length
            ? ListEnd(
                label: '${rows.length - shown.length} more on the Calendar',
                onPressed: () => w.onDay(selected),
              )
            : const ListEnd(),
      ],
    );
  }
}

/// One day of the week: its weekday (or Today), its date and how many items
/// it holds. The chosen day is tinted; today's weekday is in the accent.
class _DayChip extends StatelessWidget {
  const _DayChip({
    super.key,
    required this.day,
    required this.today,
    required this.count,
    required this.selected,
    required this.onTap,
  });
  final String day, today;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final isToday = day == today;
    final d = DateTime.parse(day);
    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final fg = selected ? c.onSelection : c.text;
    final muted = selected ? c.onSelection : c.secondary;
    final radius = BorderRadius.circular(Radii.controlOf(context));
    return Semantics(
      button: true,
      selected: selected,
      label: [
        if (isToday) 'Today',
        shortDay(day),
        count == 0 ? 'nothing' : '$count ${count == 1 ? 'item' : 'items'}',
      ].join(', '),
      excludeSemantics: true,
      child: Material(
        color: selected ? c.selection : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: selected ? c.selection : c.border),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              vertical: Space.sm,
              horizontal: Space.xs,
            ),
            child: Column(
              children: [
                Text(
                  isToday ? 'Today' : names[d.weekday - 1],
                  maxLines: 1,
                  style: text.labelMedium?.copyWith(
                    color: isToday && !selected ? c.primary : muted,
                  ),
                ),
                const SizedBox(height: Space.xxs),
                Text('${d.day}', style: text.titleMedium?.copyWith(color: fg)),
                const SizedBox(height: Space.xxs),
                Text(
                  count == 0 ? '–' : '$count',
                  style: text.labelSmall?.copyWith(color: muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
