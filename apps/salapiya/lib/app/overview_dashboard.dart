import 'package:flutter/material.dart';

import '../connected/connection_view.dart';
import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../features/finance/contracts/financial_models.dart';
import '../features/finance/presentation/financial_editor.dart';
import '../finance/money_data.dart';
import '../finance/money_details.dart' show localMoneySource, openMoneyRecord;
import '../finance/planning_cards.dart';
import '../features/finance/presentation/money_screen.dart' show groupsShown;
import '../life/life_hub.dart' show lifeHubOf, lifeSource;
import '../local/finance_domain.dart';
import '../local/local_runtime.dart';
import '../profile/what_to_show.dart' show sectionsOff;
import '../prototype/scenarios.dart';
import '../shared/group_lists_tab.dart' show openPlanPage;
import '../shared/shared_pages.dart' show SharedFlows;
import '../shared/group_tools.dart' show groupTasksShown;
import '../shared/shared_hub.dart';
import 'getting_started.dart';
import 'app_tour.dart' show AppTourScope, SectionTourButton, SectionTourOffer;
import 'history_page.dart' show HistoryFeed, HistoryRecentCard;
import 'overview_cards.dart';
import 'overview_controls.dart';
import 'overview_data.dart';
import 'overview_demo.dart';
import 'overview_formulas.dart' show tileFormulas;
import 'overview_groups.dart';
import 'overview_home.dart';
import 'overview_life.dart';
import 'section_tours.dart' show SectionTourTargets;
import 'tour_sample.dart';
import 'update_controller.dart';
import 'update_views.dart';

const _weekdays = [
  'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', //
  'Sunday',
];
const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December',
];

/// "Friday, 30 October 2026".
String overviewLongDate(String date) {
  final d = DateTime.parse(date);
  return '${_weekdays[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]} ${d.year}';
}

/// "30 Sep".
String _dayMonth(String date) {
  final d = DateTime.parse(date);
  return '${d.day} ${_months[d.month - 1].substring(0, 3)}';
}

/// Everything the Overview reads. A real profile fills it from its session
/// ([localOverviewSource]); the demo build from its sample profile
/// (`demoOverviewSource`).
class OverviewSource {
  const OverviewSource({
    required this.today,
    required this.accepted,
    required this.current,
    required this.complete,
    required this.hidden,
    required this.available,
    required this.amount,
    required this.categoryName,
    required this.recent,
    required this.openRecord,
    required this.openItem,
    this.cards,
    this.pending = false,
    this.pendingCount = 0,
    this.projected,
    this.needsReview = false,
    this.activityCount = 0,
    this.syncLabel = '',
    this.onReview,
    this.onAddAccount,
  });
  final String today;

  /// Money metrics use [accepted] history; dues and debt progress use
  /// [current] records, as the Debts screen does.
  final LocalSnapshot accepted, current;
  final bool complete, hidden, pending, needsReview;

  /// How many rows Activity holds through today, so a list of [recent]
  /// can say how many more there are.
  final int activityCount;
  final int pendingCount;
  final BigInt? available, projected;
  final String syncLabel;
  final Amount amount;
  final String Function(String?) categoryName;

  /// Card debt and available credit, when the profile has a card.
  final (BigInt, BigInt)? cards;

  /// The newest activity, newest first (up to 10).
  final List<ActivityRow> recent;

  /// Opens one record by its revision id.
  final void Function(String id, String title) openRecord;

  /// A card statement, plan or recurring item on its own page.
  final void Function(String id) openItem;
  final VoidCallback? onReview, onAddAccount;
}

/// The Overview's source for a real profile.
OverviewSource localOverviewSource(BuildContext context, LocalSession session) {
  final c = session.localFinance;
  final today = civilToday();
  final hasCards = c.snapshot.current.any(
    (r) => financeType(r) == 'creditCard',
  );
  // Activity's rows through today, newest first, as Money lists them.
  final logged = moneyActivity(
    c.snapshot,
    c.categoryName,
  ).where((r) => r.date.compareTo(today) <= 0).toList();
  void openRecord(String id, String title) =>
      openMoneyRecord(context, c, id, session: session);
  return OverviewSource(
    today: today,
    accepted: c.acceptedSnapshot,
    current: c.snapshot,
    complete: session.complete,
    hidden: session.hideAmounts,
    available: session.accepted,
    amount: session.amount,
    categoryName: c.categoryName,
    cards: hasCards ? c.cardLiabilityAndCredit : null,
    pending: session.pending,
    pendingCount: session.pendingCount,
    projected: session.projected,
    needsReview: session.needsReview,
    syncLabel: session.syncLabel,
    onReview: () => openConnection(context, session.runtime),
    onAddAccount: () =>
        openFinancialEditor(context, c, FinancialAction.account),
    openRecord: openRecord,
    openItem: (id) =>
        localMoneySource(context, c, session).actions.openItem(id),
    activityCount: logged.length,
    recent: [
      for (final r in logged.take(10))
        (
          icon: moneyIcon(r),
          title: r.title,
          date: r.date,
          category: r.categoryLabel.isEmpty ? r.label : r.categoryLabel,
          amount: r.shown(session.amount, hidden: session.hideAmounts),
          onTap: () => openRecord(r.id, r.title),
        ),
    ],
  );
}

/// The Overview's tabs (owner review, 2026-10-30).
enum OverviewTab {
  summary('Summary'),
  spending('Spending'),
  debts('Debts & Dues'),
  accounts('Accounts & Activity'),

  /// Windows only, since 0.8 (milestone 13): each shows when I chose
  /// something it holds, or it holds records.
  life('Life'),
  groups('Groups');

  const OverviewTab(this.label);
  final String label;
}

/// The Overview (Chat 6): where your money stands, what is due and what
/// changed, in four tabs. Real profiles and the demo build share it.
class OverviewDashboard extends StatefulWidget {
  const OverviewDashboard({
    super.key,
    required this.session,
    required this.open,
    this.actions = const [],
    this.onNew,
    this.history,
    this.onHistory,
    this.groups,
    this.startTab,
  });
  final PrototypeSession session;
  final ValueChanged<PreviewSource> open;

  /// The tab it opens on, by label (Summary when null): a tour ends where
  /// it started (1.0).
  final String? startTab;

  /// Quick actions in the header: the shell's first New items.
  final List<QuickAction> actions;

  /// History, for Summary's Recent: every part, with "See all in History"
  /// ([onHistory]). Without it (outside the shell), Recent lists money.
  final HistoryFeed? history;
  final VoidCallback? onHistory;

  /// The shell's groups, for Summary's Groups card and the Groups tab. It's
  /// already open in the shell; the Overview only reads it
  /// (`SharedHub.overview()`). Without it, neither shows.
  final SharedHub? groups;

  /// Opens one of the shell's create actions by its label, for Getting
  /// started and the empty cards' buttons. Outside the shell they fall back
  /// to what the dashboard can open itself.
  final ValueChanged<String>? onNew;
  @override
  State<OverviewDashboard> createState() => _OverviewDashboardState();
}

class _OverviewDashboardState extends State<OverviewDashboard> {
  late OverviewTab tab = OverviewTab.values.firstWhere(
    (t) => t.label == widget.startTab,
    orElse: () => OverviewTab.summary,
  );

  // A section tour's sample (1.0) comes and goes.
  void _sample() => setState(() {});

  @override
  void initState() {
    super.initState();
    TourSample.listenable.addListener(_sample);
  }

  @override
  void dispose() {
    TourSample.listenable.removeListener(_sample);
    super.dispose();
  }

  ValueChanged<PreviewSource> get open => widget.open;

  /// A create action by its label: the shell's, or the nearest thing this
  /// dashboard can open by itself.
  void _new(OverviewSource source, String label) {
    if (widget.onNew case final run?) return run(label);
    switch (label) {
      case 'Add account':
        source.onAddAccount?.call();
      case 'Add a debt':
        open(PreviewSource.debt);
      default:
        open(PreviewSource.activity);
    }
  }

  /// Getting started is finished: remember it, so it doesn't come back
  /// when a record is reversed.
  void _finish() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && widget.session.started == 'open') {
      widget.session.setStarted('done');
    }
  });

  void _openDue(OverviewSource source, FinancialReminderSource s) =>
      s.kind == 'Debt due'
      ? open(PreviewSource.debt)
      : source.openItem(s.source);

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    // While a section tour shows its sample (1.0): the sample, without
    // Getting started; Life and Groups show theirs (milestone 4).
    final sample = TourSample.on;
    final source = sample
        ? sampleOverviewSource(session)
        : session is LocalSession
        ? localOverviewSource(context, session)
        : demoOverviewSource(context, session, open);
    final android = !isDesktop(context);
    final accepted = source.accepted, current = source.current;
    final complete = source.complete, hidden = source.hidden;
    final today = source.today, start = monthStart(today);
    final amount = source.amount;
    String? known(BigInt v) => complete ? amount(v) : null;
    final showTrend = complete && !hidden;

    final sources = complete
        ? overviewDueSources(current, today)
        : const <FinancialReminderSource>[];
    // What I logged as paid, on its due date (0.9, §9).
    final paid = complete
        ? paidDueSources(current, today)
        : const <PaidReminder>[];
    final week = OverviewDues.from(sources, today, DuePeriod.week, paid: paid);
    final month = OverviewDues.from(
      sources,
      today,
      DuePeriod.month,
      paid: paid,
    );
    final debts = complete
        ? overviewDebtProgress(current, today)
        : const <DebtProgress>[];
    final categories = complete
        ? spendingByCategory(accepted, start, today, source.categoryName)
        : const <(String, BigInt)>[];
    final daily = dailySpending(accepted, start, today);
    final comparison = complete ? SpendingComparison(accepted, today) : null;
    final owed = debtBalanceByMonth(accepted, today);
    // Opening balances since last month's end aren't Added (0.9, §3): the
    // badge and the chart's "Since end of …" compare like for like.
    final openings = debtOpeningsBetween(
      accepted,
      owed[owed.length - 2].$1,
      today,
    );
    final openingsCount = debtOpeningsCount(
      accepted,
      owed[owed.length - 2].$1,
      today,
    );
    final budgets = complete
        ? activeBudgets(accepted, today)
        : const <BudgetProgress>[];
    final insights = complete
        ? overviewInsights(
            week: week,
            comparison: comparison,
            categories: categories,
            budgets: budgets,
            amount: amount,
            hidden: hidden,
          )
        : const <String>[];
    final range = overviewSpan(start, today);
    final period = '$range · refunds subtracted';
    final lastMonthEnd = addCivilDays(start, -1);
    final accountIds = [for (final a in accepted.accounts) a.id];
    final balances = balanceByDay(
      accepted,
      accountIds,
      addCivilDays(today, -29),
      today,
    );

    // Windows only since 0.8: Android has no Overview (R11), so its date
    // row, dues pill and calendar sheet went with it.
    final header = LayoutBuilder(
      builder: (context, box) {
        // The tour button ends the title row (1.0).
        final tour = SectionTourButton.after(context, AppDestination.overview);
        final title = PageHeader('Overview', caption: overviewLongDate(today));
        final quick = TourTarget(
          id: SectionTourTargets.overviewActions,
          child: QuickActions(
            key: const ValueKey('overview-quick-actions'),
            actions: widget.actions,
          ),
        );
        if (widget.actions.isEmpty) {
          return Row(
            children: [
              Expanded(child: title),
              ...tour,
            ],
          );
        }
        // Beside the title when wide, ending at the content's right
        // edge (the cards' edge), wrapping from the end if needed.
        return box.maxWidth >= DashboardGrid.four
            ? Row(
                children: [
                  Expanded(flex: 2, child: title),
                  const SizedBox(width: Space.lg),
                  Expanded(
                    flex: 3,
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: TourTarget(
                        id: SectionTourTargets.overviewActions,
                        child: QuickActions(
                          key: const ValueKey('overview-quick-actions'),
                          actions: widget.actions,
                          alignment: WrapAlignment.end,
                        ),
                      ),
                    ),
                  ),
                  ...tour,
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: title),
                      ...tour,
                    ],
                  ),
                  const SizedBox(height: Space.md),
                  quick,
                ],
              );
      },
    );

    final notices = [
      if (!complete)
        const InlineNotice(
          'Money totals show once all your records have downloaded.',
          title: 'Still getting your records from your other device',
          tone: NoticeTone.warning,
        ),
      if (source.pending)
        InlineNotice(
          '${source.pendingCount} ${source.pendingCount == 1 ? 'change is' : 'changes are'} waiting to sync. Totals use synced records. '
          'With waiting changes, available money is ${source.projected == null ? MoneyAmount.unknown.toLowerCase() : amount(source.projected!)}.',
          live: true,
        ),
      if (source.needsReview) SyncReviewNotice(onReview: source.onReview),
      // A newer version, after the sync notices, until Not now (0.8, 3.19).
      if (UpdateScope.maybeOf(context) case final updates?
          when updates.noticeShown)
        UpdateNotice(updates: updates),
    ];

    // KPI tiles: value, change and sparkline (hidden with amounts).
    final spent = spendingBetween(accepted, start, today);
    const kpiLabels = [
      'Available money',
      'Spent this month',
      'Income this month',
      'What you owe',
    ];
    final income = incomeBetween(accepted, start, today);
    final availableBefore = sumMinor(
      balanceByDay(
        accepted,
        accountIds,
        lastMonthEnd,
        lastMonthEnd,
      ).map((d) => d.$2),
    );
    final incomeBefore = comparison == null
        ? null
        : incomeBetween(
            accepted,
            comparison.previousStart,
            comparison.previousEnd,
          );
    final versus = comparison == null
        ? null
        : overviewSpan(comparison.previousStart, comparison.previousEnd);
    void explain(
      String title,
      List<FormulaLine> lines, {
      VoidCallback? seeAll,
      bool unavailable = false,
    }) => showFormulas(
      context,
      title: title,
      hidden: hidden,
      unavailable: !complete || unavailable,
      lines: lines,
      seeAll: seeAll,
    );
    final tiles = <Widget>[
      KpiTile(
        labels: kpiLabels,
        key: const ValueKey('overview-available'),
        accent: true,
        icon: Icons.account_balance_wallet_outlined,
        label: 'Available money',
        value: MoneyAmount(
          source.available == null ? null : amount(source.available!),
          size: MoneySize.tile,
          textAlign: TextAlign.start,
          roll: true,
        ),
        change: showTrend && source.available != null
            ? ChangeLine.between(
                balances.last.$2,
                availableBefore,
                versus: 'since ${_dayMonth(lastMonthEnd)}',
                meaning: ChangeMeaning.riseIsGood,
              )
            : null,
        spark: showTrend ? [for (final b in balances) b.$2] : const [],
        caption: 'Cash and bank · card credit excluded',
        onTap: () => open(PreviewSource.accounts),
        // Each account's part is on Money's Where your money is.
        formulas: () => explain(
          'Available money',
          tileFormulas(
            amount,
            name: 'Available money',
            formula: 'Every cash and bank balance added up; card credit isn’t counted',
            words: 'every account’s balance',
            why: 'What your wallets and accounts hold today, archived ones too. A card’s balance isn’t money you have, so card debt and card credit stay out.',
            total: source.available ?? BigInt.zero,
            now: balances.last.$2,
            before: availableBefore,
            since: _dayMonth(lastMonthEnd),
          ),
          unavailable: source.available == null,
          seeAll: () => open(PreviewSource.accounts),
        ),
      ),
      TourTarget(
        id: 'overview-spent',
        child: KpiTile(
          labels: kpiLabels,
          key: const ValueKey('overview-spent'),
          icon: Icons.north_east,
          label: 'Spent this month',
          value: MoneyAmount(
            known(spent),
            size: MoneySize.tile,
            textAlign: TextAlign.start,
            roll: true,
          ),
          change: showTrend && comparison != null
              ? ChangeLine.between(
                  comparison.currentTotal,
                  comparison.previousTotal,
                  versus:
                      'vs ${overviewSpan(comparison.previousStart, comparison.previousEnd)}',
                  meaning: ChangeMeaning.riseIsBad,
                )
              : null,
          spark: showTrend && comparison != null
              ? SpendingComparison.running(comparison.current)
              : const [],
          caption: 'Refunds subtracted',
          formulas: () => explain(
            'Spent this month',
            tileFormulas(
              amount,
              name: 'Spent this month',
              formula: 'The sum of each category’s spending, refunds taken off',
              why: 'Every expense this month counts on its own date, whatever paid for it. A refund lowers the spending it was for.',
              total: spent,
              parts: [for (final c in categories) c.$2],
              now: comparison?.currentTotal,
              before: comparison?.previousTotal,
              since: versus,
            ),
            seeAll: () => open(PreviewSource.reports),
          ),
        ),
      ),
      TourTarget(
        id: 'overview-income',
        child: KpiTile(
          labels: kpiLabels,
          key: const ValueKey('overview-income'),
          icon: Icons.south_west,
          label: 'Income this month',
          value: MoneyAmount(
            known(income),
            size: MoneySize.tile,
            textAlign: TextAlign.start,
            roll: true,
          ),
          change: showTrend && comparison != null
              ? ChangeLine.between(
                  income,
                  incomeBetween(
                    accepted,
                    comparison.previousStart,
                    comparison.previousEnd,
                  ),
                  versus:
                      'vs ${overviewSpan(comparison.previousStart, comparison.previousEnd)}',
                  meaning: ChangeMeaning.riseIsGood,
                )
              : null,
          spark: showTrend
              ? SpendingComparison.running(dailyIncome(accepted, start, today))
              : const [],
          caption: 'Borrowed money isn’t income',
          formulas: () => explain(
            'Income this month',
            tileFormulas(
              amount,
              name: 'Income this month',
              formula: 'Every income record this month',
              why: 'What you earned or received. Borrowed money isn’t income, and neither is a transfer between your accounts.',
              total: income,
              before: incomeBefore,
              since: versus,
            ),
            seeAll: () => open(PreviewSource.activity),
          ),
        ),
      ),
      TourTarget(
        id: 'overview-owed',
        child: KpiTile(
          labels: kpiLabels,
          key: const ValueKey('overview-owed'),
          icon: Icons.account_balance_outlined,
          label: 'What you owe',
          value: MoneyAmount(
            known(owed.last.$2),
            size: MoneySize.tile,
            textAlign: TextAlign.start,
            roll: true,
          ),
          change: showTrend
              ? ChangeLine.between(
                  owed.last.$2,
                  owed[owed.length - 2].$2 + openings,
                  versus: 'since ${_dayMonth(owed[owed.length - 2].$1)}',
                  meaning: ChangeMeaning.riseIsBad,
                )
              : null,
          spark: showTrend ? [for (final p in owed) p.$2] : const [],
          caption: 'Debts through today · cards are separate',
          onTap: () => open(PreviewSource.debt),
          // Each debt's part is on Debts' What you owe.
          formulas: () => explain(
            'What you owe',
            tileFormulas(
              amount,
              name: 'What you owe',
              formula: 'Every debt’s balance through today, added up; cards are separate',
              words: 'each debt’s balance',
              why: 'A debt’s balance is what you borrowed and any charges you logged, less what your payments took off it. Credit debt is on Credit & Installments, not here.',
              total: owed.last.$2,
              before: owed[owed.length - 2].$2 + openings,
              since: _dayMonth(owed[owed.length - 2].$1),
            ),
            seeAll: () => open(PreviewSource.debt),
          ),
        ),
      ),
    ];
    // The Overview tour's step once there's an account (1.0).
    tiles[0] = TourTarget(
      id: SectionTourTargets.overviewAvailable,
      child: tiles[0],
    );

    final spendingCard = TourTarget(
      id: 'overview-spending',
      child: SpendingCard(
        key: const ValueKey('overview-spending'),
        top: categories.where((c) => c.$2 > BigInt.zero).firstOrNull,
        daily: daily,
        comparison: comparison,
        amount: amount,
        caption: period,
        range: range,
        available: complete,
        hidden: hidden,
      ),
    );

    String monthLabel(String date) => date == today
        ? 'Today'
        : _months[DateTime.parse(date).month - 1].substring(0, 3);
    final owedCard = TourTarget(
      id: 'overview-owed-trend',
      child: OwedCard(
        key: const ValueKey('overview-owed-trend'),
        owed: owed,
        debts: debts,
        amount: amount,
        monthLabel: monthLabel,
        openings: openings,
        openingsCount: openingsCount,
        available: complete,
        hidden: hidden,
      ),
    );

    // Summary's fourth row (milestone 13): Today, Groups and At home, each
    // only for what I chose in What to show.
    final lifeNow = lifeSource(context, session);
    final groceriesOn = lifeChosen(session, 'Groceries');
    final mealsOn = lifeChosen(session, 'Meals');
    final todayOn =
        lifeChosen(session, 'Calendar') ||
        lifeChosen(session, 'Tasks') ||
        mealsOn ||
        groupTasksShown(session);
    final groupsHub = widget.groups;
    final glance = groupsHub == null || !groupsShown(session)
        ? null
        : groupsHub.overview();
    void lifeTab(String tab) {
      final go = lifeHubOf(session).openTab;
      go == null ? open(PreviewSource.agenda) : go(tab);
    }

    final todayCard = !todayOn
        ? null
        : TodayCard(
            key: const ValueKey('overview-today'),
            source: lifeNow,
            onCalendar: () => open(PreviewSource.agenda),
          );
    final groupsCard = glance == null || glance.groups.isEmpty
        ? null
        : GroupsSummaryCard(
            key: const ValueKey('overview-groups'),
            glance: glance,
            onConfirm: () => open(PreviewSource.settlement),
            onPlan: (g, p) => openPlanPage(context, groupsHub!, g.group, p),
            onAll: () => setState(() => tab = OverviewTab.groups),
          );
    final homeCard = !groceriesOn && !mealsOn
        ? null
        : AtHomeCard(
            key: const ValueKey('overview-home'),
            session: session,
            today: today,
            groceries: groceriesOn,
            meals: mealsOn,
            onGroceries: () => lifeTab('Groceries'),
            onMeals: () => lifeTab('Meals'),
          );
    // Three share the row; two take half each; one takes it all. A medium
    // window puts two side by side and the third under them.
    // Each a step of the Overview tour (1.0), named as its key is.
    Widget? target(String id, Widget? card) =>
        card == null ? null : TourTarget(id: id, child: card);
    final home = [
      ?target('overview-today', todayCard),
      ?target('overview-groups', groupsCard),
      ?target('overview-home', homeCard),
    ];
    final homeRow = <GridCard>[
      for (final (i, card) in home.indexed)
        (
          card,
          12 ~/ home.length,
          home.length == 1 || (home.length == 3 && i == 2) ? 12 : 6,
        ),
    ];

    ActivityCard activity(Key key, int count) => ActivityCard(
      key: key,
      title: 'Recent',
      rows: complete ? source.recent.take(count).toList() : const [],
      action: CardLink(
        'View all',
        onPressed: () => open(PreviewSource.activity),
      ),
      footer: source.activityCount > count
          ? ListEnd(
              label: '${source.activityCount - count} more in Activity',
              onPressed: () => open(PreviewSource.activity),
            )
          : const ListEnd(),
      empty: !complete
          ? const NotAvailable('Activity shows once your records are complete.')
          : EmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'No activity yet',
              message: 'Expenses, income and transfers you log show here.',
              action: AppButton.secondary(
                'Log expense',
                onPressed: () => _new(source, 'Log expense'),
              ),
            ),
    );

    // Summary's Recent: what I did in every part, from History.
    final history = widget.history, onHistory = widget.onHistory;
    final Widget recent = TourTarget(
      id: 'overview-recent',
      child: history == null || onHistory == null
          ? activity(const ValueKey('overview-recent'), 5)
          : HistoryRecentCard(
              key: const ValueKey('overview-recent'),
              feed: history,
              count: 5,
              onSeeAll: onHistory,
              empty: EmptyState(
                icon: Icons.history,
                title: 'Nothing yet',
                message: 'What you log and change, in every part, shows here.',
                action: AppButton.secondary(
                  'Log expense',
                  onPressed: () => _new(source, 'Log expense'),
                ),
              ),
            ),
    );

    // Every expense this month, largest first; the card shows five.
    final spending = complete
        ? largestExpenses(
            accepted,
            start,
            today,
            count: accepted.current.length,
          )
        : const <(LocalRevision, BigInt)>[];
    final largest = spending.take(5).toList();
    final largestCard = TourTarget(
      id: 'overview-largest',
      child: ActivityCard(
        key: const ValueKey('overview-largest'),
        title: 'Largest expenses this month',
        caption: range,
        rows: [
          for (final (r, value) in largest)
            (
              icon: Icons.north_east,
              title: r.title,
              date: r.date,
              category: source.categoryName(
                r.postings.firstWhere((p) => p.ledger == 'expense').category,
              ),
              amount: amount(value),
              onTap: () => source.openRecord(r.id, r.title),
            ),
        ],
        action: CardLink(
          'View all',
          onPressed: () => open(PreviewSource.activity),
        ),
        footer: spending.length > largest.length
            ? ListEnd(
                label:
                    '${spending.length - largest.length} more ${spending.length - largest.length == 1 ? 'expense' : 'expenses'} in Activity',
                onPressed: () => open(PreviewSource.activity),
              )
            : const ListEnd(),
        empty: !complete
            ? const NotAvailable(
                'Spending shows once your records are complete.',
              )
            : EmptyState(
                icon: Icons.receipt_long_outlined,
                title: 'No spending this month',
                message: 'Your largest expenses this month show here.',
                action: AppButton.secondary(
                  'Log expense',
                  onPressed: () => _new(source, 'Log expense'),
                ),
              ),
      ),
    );

    final dues = TourTarget(
      id: 'overview-dues',
      child: DuesCard(
        key: const ValueKey('overview-dues'),
        week: week,
        month: month,
        amount: amount,
        onOpen: (due) => _openDue(source, due),
        available: complete,
        hidden: hidden,
        shown: tab == OverviewTab.summary ? 4 : 6,
        // This month steps up to twelve months ahead (review of 13), and back
        // to the oldest scheduled payment, at most twelve (0.9, §9).
        monthAhead: complete ? (m) => dueMonth(current, today, m) : null,
        behind: complete
            ? duesMonthsBehind(oldestReminderDate(current), today)
            : 0,
        onPaid: (id) => source.openRecord(id, 'Payment'),
      ),
    );
    final progress = TourTarget(
      id: 'overview-debts',
      child: DebtProgressCard(
        key: const ValueKey('overview-debts'),
        debts: debts,
        amount: amount,
        onOpen: () => open(PreviewSource.debt),
        available: complete,
        hidden: hidden,
      ),
    );
    final category = TourTarget(
      id: SectionTourTargets.overviewCategories,
      child: CategoryCard(
        key: const ValueKey('overview-categories'),
        categories: categories,
        amount: amount,
        caption: period,
        onOpen: () => open(PreviewSource.reports),
        available: complete,
        hidden: hidden,
      ),
    );
    final budgetsCard = TourTarget(
      id: 'overview-budgets',
      child: BudgetsCard(
        key: const ValueKey('overview-budgets'),
        budgets: budgets,
        amount: amount,
        onOpen: () => open(PreviewSource.planning),
        // Missing until 14.5: the gauge showed with amounts hidden.
        available: complete,
        hidden: hidden,
      ),
    );
    final insightsCard = insights.isEmpty
        ? null
        : TourTarget(
            id: 'overview-insights',
            child: InsightsCard(
              key: const ValueKey('overview-insights'),
              insights: insights,
            ),
          );

    final accountCards = <Widget>[
      if (complete)
        for (final a in accepted.accounts.where((a) => !a.archived))
          AccountMiniCard(
            key: ValueKey('overview-account-${a.id}'),
            icon: switch (a.kind) {
              'Cash' => Icons.payments_outlined,
              'Mobile wallet' => Icons.phone_iphone,
              _ => Icons.account_balance_outlined,
            },
            name: a.name,
            kind: a.kind,
            balance: amount(accepted.balance(a.id, through: today)),
            spark: hidden
                ? const []
                : [
                    for (final b in balanceByDay(
                      accepted,
                      [a.id],
                      addCivilDays(today, -29),
                      today,
                    ))
                      b.$2,
                  ],
            caption: hidden ? null : 'Last 30 days',
            onTap: () => open(PreviewSource.accounts),
          ),
      if (complete && source.cards != null)
        AccountMiniCard(
          key: const ValueKey('overview-card-debt'),
          icon: Icons.credit_card_outlined,
          name: 'Credit debt',
          kind: 'Cards and pay later',
          balance: amount(source.cards!.$1),
          caption:
              'Available credit ${amount(source.cards!.$2)}, not money you have',
          onTap: () => open(PreviewSource.cards),
        ),
    ];
    // The tour's step on the first account (1.0).
    if (accountCards.isNotEmpty) {
      accountCards[0] = TourTarget(
        id: SectionTourTargets.overviewAccount,
        child: accountCards[0],
      );
    }
    final noAccounts = SurfaceCard(
      key: const ValueKey('overview-accounts'),
      child: !complete
          ? const NotAvailable('Balances show once your records are complete.')
          : EmptyState(
              icon: Icons.account_balance_wallet_outlined,
              title: 'No accounts yet',
              message:
                  'Add a cash wallet or bank account to see its balance here.',
              action: source.onAddAccount == null
                  ? null
                  : AppButton.secondary(
                      'Add account',
                      onPressed: source.onAddAccount!,
                    ),
            ),
    );

    // Getting started: the only thing on Summary until the first account,
    // then above the dashboard until its steps are done or it's dismissed.
    final hasAccount = current.accounts.any((a) => !a.archived);
    final show = session.show;
    final starting = GettingStarted(
      saved: session.started,
      skipped: session.startedSkip,
      complete: complete,
      account: hasAccount,
      expense: current.current.any((r) => r.kind == 'expense'),
      debt: debts.isNotEmpty,
      debtStep: show == null || show.contains('debts') || debts.isNotEmpty,
    );
    if (starting.finished && !sample) _finish();
    final life = lifeHubOf(session);
    final startCard = sample || !starting.shows
        ? null
        : GettingStartedCard(
            key: const ValueKey('overview-start'),
            state: starting,
            onStep: (label) => _new(source, label),
            // The shell rebuilds on the session; on its own, the dashboard
            // has to.
            onSkip: () =>
                setState(() => session.setStarted(session.started, skip: true)),
            onDismiss: () => setState(() => session.setStarted('dismissed')),
          );
    final chose = WhatYouChoseCard(
      key: const ValueKey('overview-chose'),
      chosen: [
        ('Everyday spending', true),
        ('Debts and loans', starting.debtStep),
        ('Credit & Installments', show == null || show.contains('Cards')),
        ('Bills shared with others', show == null || show.contains('groups')),
        ('Tasks and calendar', life.tabShown('Tasks')),
      ],
      onChange: life.openSettings == null
          ? null
          : () => life.openSettings!('General'),
    );
    // No account yet: no ₱0.00 tiles and no column of empty cards.
    final bare = complete && !hasAccount;

    // The Life and Groups tabs (milestone 13), each only when it has
    // something I chose.
    final lifeView = OverviewLife(context, session, lifeNow);
    // A groups-only setup (16.6, R19): Money is off, so the Overview is the
    // group cards alone, with a way in when there are none yet.
    final off = sectionsOff(session);
    final moneyOff = off.contains(AppDestination.money);
    final groupsView = glance == null
        ? null
        : OverviewGroups(
            context,
            groupsHub!,
            glance,
            onGroup: (id) {
              groupsHub.choose(id);
              open(PreviewSource.group);
            },
            onCreate: moneyOff
                ? () => SharedFlows(groupsHub).createGroup(context)
                : null,
            onJoin: moneyOff
                ? () => SharedFlows(groupsHub).joinGroup(context)
                : null,
          );
    // Without Money (R19), only the tabs that apply: Life when it holds
    // something chosen, Groups when chosen or holding a group; with neither,
    // Groups with its way in.
    final groupsApply =
        groupsView != null &&
        ((session.show?.contains('groups') ?? false) ||
            glance!.groups.isNotEmpty);
    final lifeApplies = lifeView.any && !off.contains(AppDestination.life);
    final shownTabs = moneyOff && groupsView != null
        ? [
            if (lifeApplies) OverviewTab.life,
            if (groupsApply || !lifeApplies) OverviewTab.groups,
          ]
        : [
            for (final t in OverviewTab.values)
              if (switch (t) {
                OverviewTab.life => lifeView.any,
                OverviewTab.groups => groupsView != null,
                _ => true,
              })
                t,
          ];
    final showing = shownTabs.contains(tab) ? tab : shownTabs.first;
    // The Overview tour names only the tabs on show (1.0), and the
    // first-time offer heads the notices.
    final tours = AppTourScope.maybeOf(context);
    tours?.shownTabs?[AppDestination.overview] = [
      for (final t in shownTabs) t.label,
    ];
    // The tab on show, for its own tour and for where a tour ends.
    tours?.currentTabs?[AppDestination.overview] = showing.label;
    final offer = SectionTourOffer.of(
      context,
      AppDestination.overview,
      single: shownTabs.length == 1,
    );

    // Each card with its span on the 12-column grid when wide and when
    // medium, in reading order. Phones and narrow windows stack [stacked]
    // in priority order instead (§2).
    final (List<GridCard> wide, List<Widget> stacked) = switch (showing) {
      // No account yet: a section tour's first step points at Getting
      // started (1.0, milestone 4).
      OverviewTab.summary when bare => (
        startCard == null
            ? [(TourTarget(id: 'overview-lead', child: noAccounts), 12, 12)]
            : [
                (TourTarget(id: 'overview-lead', child: startCard), 8, 12),
                (chose, 4, 12),
              ],
        [TourTarget(id: 'overview-lead', child: startCard ?? noAccounts)],
      ),
      OverviewTab.summary => (
        [
          if (startCard != null) ...[(startCard, 8, 12), (chose, 4, 12)],
          for (final t in tiles) (t, 3, 6),
          (spendingCard, 8, 12),
          (dues, 4, 12),
          (recent, insightsCard == null ? 12 : 8, 12),
          ?(insightsCard == null ? null : (insightsCard, 4, 12)),
          ...homeRow,
        ],
        [
          ?startCard,
          ...tiles,
          ?insightsCard,
          dues,
          spendingCard,
          recent,
          ...home,
        ],
      ),
      OverviewTab.spending => (
        [(category, 5, 12), (budgetsCard, 7, 12), (largestCard, 12, 12)],
        [category, budgetsCard, largestCard],
      ),
      OverviewTab.debts => (
        [(dues, 6, 12), (owedCard, 6, 12), (progress, 12, 12)],
        [dues, progress, owedCard],
      ),
      OverviewTab.life => lifeView.cards(),
      OverviewTab.groups => groupsView!.cards(),
      OverviewTab.accounts => (
        [
          if (accountCards.isEmpty)
            (noAccounts, 12, 12)
          else
            for (final a in accountCards) (a, 3, 6),
          (
            TourTarget(
              id: 'overview-activity',
              child: activity(const ValueKey('overview-activity'), 10),
            ),
            12,
            12,
          ),
        ],
        [
          if (accountCards.isEmpty) noAccounts else ...accountCards,
          TourTarget(
            id: 'overview-activity',
            child: activity(const ValueKey('overview-activity'), 10),
          ),
        ],
      ),
    };

    final grid = DashboardGrid(
      key: ValueKey(('overview-grid', showing)),
      cards: android ? null : wide,
      stacked: stacked,
    );
    // One tab needs no tab row.
    if (shownTabs.length == 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          SizedBox(height: android ? Space.xs : Space.lg),
          for (final n in [?offer, ...notices]) ...[
            n,
            SizedBox(height: Space.cardGapOf(context)),
          ],
          grid,
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        // Android's header row is already a 48 target; keep the tabs close.
        SizedBox(height: android ? Space.xs : Space.lg),
        PinnedTabs(
          tabs: TourTarget(
            id: SectionTourTargets.overviewTabs,
            child: AppTabs<OverviewTab>(
              key: const ValueKey('overview-tabs'),
              tabs: [for (final t in shownTabs) (t, t.label)],
              selected: showing,
              onSelected: (t) => setState(() => tab = t),
              tourIds: (t) => SectionTourTargets.overviewTab(t.label),
            ),
          ),
          gap: Space.cardGapOf(context) + Space.xs,
          child: SwipeTabs<OverviewTab>(
            tabs: shownTabs,
            selected: showing,
            onSelected: (t) => setState(() => tab = t),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final n in [?offer, ...notices]) ...[
                  n,
                  SizedBox(height: Space.cardGapOf(context)),
                ],
                grid,
              ],
            ),
          ),
        ),
      ],
    );
  }
}
