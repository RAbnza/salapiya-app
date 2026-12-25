import 'dart:async';

import 'package:flutter/material.dart';

import '../../../app/app_tour.dart' show SectionTourOffer;
import '../../../app/getting_started.dart'
    show GettingStarted, GettingStartedCard;
import '../../../app/overview_data.dart'
    show DebtProgress, overviewDebtProgress;
import '../../../app/section_tours.dart' show SectionTourTargets;
import '../../../app/shell_navigation.dart';
import '../../../app/tour_sample.dart';
import '../../../design_system/kit/kit.dart';
import '../../../design_system/theme.dart';
import '../../../finance/card_tab.dart';
import '../../../finance/files_tab.dart';
import '../../../finance/finance_screen.dart' show formTitles;
import '../../../finance/import_tab.dart';
import '../../../finance/money_dashboard.dart';
import '../../../finance/money_data.dart';
import '../../../finance/money_demo.dart';
import '../../../finance/money_details.dart';
import '../../../finance/planning_tab.dart';
import '../../../finance/report_data.dart';
import '../../../finance/report_tab.dart';
import '../../../local/finance_domain.dart' show financeType;
import '../../../local/local_finance_controller.dart';
import '../../../prototype/scenarios.dart';
import '../application/financial_controller.dart';

/// Money's tabs (§2 Money).
const moneyTabs = [
  'Accounts',
  'Activity',
  'Cards',
  'Planning',
  'Reports',
  'Import',
  'Files',
];

/// Money's tabs that can be turned off in What to show. Accounts and
/// Activity always show.
const moneyOptionalTabs = ['Cards', 'Planning', 'Reports', 'Import', 'Files'];

/// The Money tabs that hold something, which show whatever was chosen:
/// nothing with records is hidden. Reports holds nothing of its own. While
/// the first download is unfinished nothing can be counted, so only the
/// chosen tabs show and the rest join when it finishes. The demo's sample
/// doesn't count.
Set<String> moneyTabsInUse(PrototypeSession session) {
  final finance = session.finance;
  if (finance is! LocalFinancialController || !session.complete) {
    return const {};
  }
  final types = {for (final r in finance.snapshot.current) financeType(r)};
  return {
    if (types.contains('creditCard')) 'Cards',
    if (types.any(
      const {'budget', 'budgetSeries', 'savingsGoal', 'recurrence'}.contains,
    ))
      'Planning',
    if (types.contains('cashImport')) 'Import',
    if (types.contains('financialFile')) 'Files',
  };
}

/// Whether the profile has a debt, so Debts and loans counts as in use.
bool debtsInUse(PrototypeSession session) {
  final finance = session.finance;
  return finance is LocalFinancialController &&
      session.complete &&
      finance.snapshot.current.any(
        (r) => const {'debtImport', 'borrowing'}.contains(financeType(r)),
      );
}

/// Debts and loans is on: chosen, never chosen (a profile from before What
/// to show), or in use.
bool debtsShown(PrototypeSession session) =>
    session.show == null ||
    session.show!.contains('debts') ||
    debtsInUse(session);

/// Bills shared with others is on: chosen, never chosen, or the profile is
/// signed in with Google, so it can be in a group.
bool groupsShown(PrototypeSession session) =>
    session.show == null || session.show!.contains('groups') || !session.local;

/// The Money tabs on show, in order (What to show): the ones turned on and
/// the ones that hold something. With nothing ever chosen, as on a profile
/// from before this, every tab shows.
List<String> moneyShownTabs(PrototypeSession session) {
  final show = session.show;
  if (show == null) return moneyTabs;
  final inUse = moneyTabsInUse(session);
  return [
    for (final t in moneyTabs)
      if (!moneyOptionalTabs.contains(t) ||
          show.contains(t) ||
          inUse.contains(t))
        t,
  ];
}

/// What Money reads and can do, for a real profile or the demo. The shell's
/// New actions use it too, so they open the same forms as Money's own.
/// While a section tour shows its sample (1.0), the sample.
MoneySource moneySourceOf(BuildContext context, PrototypeSession session) =>
    TourSample.on
    ? sampleMoneySource(session)
    : switch (session.finance) {
        final LocalFinancialController local => localMoneySource(
          context,
          local,
          session,
        ),
        _ => demoMoneySource(context, session),
      };

/// What Money's first screen adds on Android, where the app opens (R11):
/// Getting started's steps run through [onNew] (a create action by its
/// label), You owe opens Debts, and Needs you ("1 overdue · 1 to confirm",
/// null when nothing needs me) opens the bell's list.
typedef MoneyHome = ({
  ValueChanged<String> onNew,
  VoidCallback onDebts,
  String? needsYou,
  VoidCallback onNeedsYou,
});

class MoneyScreen extends StatefulWidget {
  const MoneyScreen({
    super.key,
    required this.session,
    this.initial = 'Accounts',
    this.actions = const [],
    this.home,
  });
  final PrototypeSession session;
  final String initial;

  /// Quick actions in the header: the shell's New items. Windows only;
  /// Android has New in the dock for the same actions.
  final List<QuickAction> actions;

  /// Android only; Windows has these on its Overview.
  final MoneyHome? home;
  @override
  State<MoneyScreen> createState() => _MoneyScreenState();
}

class _MoneyScreenState extends State<MoneyScreen> {
  late String tab = widget.initial;
  int drafts = 0;

  /// Getting started on a phone, from the same counts the Overview reads
  /// (`GettingStarted`); null once it's done, dismissed or not wanted.
  Widget? start(MoneySource money) {
    final home = widget.home;
    // The tour's sample never counts toward Getting started (1.0).
    if (home == null || TourSample.on) return null;
    final session = widget.session;
    final s = money.snapshot, today = money.today;
    final debts = money.complete
        ? overviewDebtProgress(s, today)
        : const <DebtProgress>[];
    final show = session.show;
    final state = GettingStarted(
      saved: session.started,
      skipped: session.startedSkip,
      complete: money.complete,
      account: s.accounts.any((a) => !a.archived),
      expense: s.current.any((r) => r.kind == 'expense'),
      debt: debts.isNotEmpty,
      debtStep: show == null || show.contains('debts') || debts.isNotEmpty,
    );
    if (state.finished) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && session.started == 'open') session.setStarted('done');
      });
    }
    if (!state.shows) return null;
    return GettingStartedCard(
      key: const ValueKey('money-start'),
      state: state,
      onStep: home.onNew,
      onSkip: () =>
          setState(() => session.setStarted(session.started, skip: true)),
      onDismiss: () => setState(() => session.setStarted('dismissed')),
    );
  }

  /// What Activity opens on, when another tab sends the user there.
  ActivityFilter activity = const ActivityFilter();

  /// Kept here, so the header's Export CSV saves what the tab shows.
  ReportFilter report = const ReportFilter();
  FinancialController get c => widget.session.finance;

  final _tabs = GlobalKey();

  void select(String next, {ActivityFilter filter = const ActivityFilter()}) {
    ShellNavigation.reportTab(context, next, of: AppDestination.money);
    // A phone's page scrolls under the pinned tabs: the new tab opens at its
    // top, not at the last tab's scroll position (0.9, §7).
    if (next != tab) PinnedTabs.settle(_tabs);
    setState(() {
      tab = next;
      activity = filter;
    });
  }

  /// What follows the date in the header, per tab.
  String? caption(MoneySource money) {
    if (!money.complete) return null;
    final s = money.snapshot;
    int count(String type) =>
        s.current.where((r) => financeType(r) == type).length;
    String of(int n, String one) => '$n ${n == 1 ? one : '${one}s'}';
    return switch (tab) {
      'Accounts' ||
      'Activity' => of(s.accounts.where((a) => !a.archived).length, 'account'),
      'Cards' => of(count('creditCard'), 'account'),
      'Planning' =>
        '${of(count('budget') + count('budgetSeries'), 'budget')} · ${of(count('savingsGoal'), 'goal')}',
      'Reports' when report.problem(money.today) == null => periodHeading(
        report.range(money.today).$1,
        report.range(money.today).$2,
      ),
      'Files' => of(count('financialFile'), 'file'),
      _ => null,
    };
  }

  /// The header's actions, per tab. Windows only: on Android they sit in
  /// the cards, and the + button has the ones it repeats.
  List<QuickAction> headerActions(MoneySource money) {
    QuickAction form(String op, IconData icon) => (
      label: formTitles[op]!,
      icon: icon,
      onSelected: () => money.actions.form(op, formTitles[op]!),
    );
    return switch (tab) {
      'Accounts' || 'Activity' => widget.actions,
      // Credit & Installments (picked 29 November): the report first.
      'Cards' => [
        (
          label: 'Monthly report',
          icon: Icons.table_chart_outlined,
          onSelected: money.actions.openCreditReport,
        ),
        form('cardPayment', Icons.payments_outlined),
        form('creditCard', Icons.add_card_outlined),
        form('payLater', Icons.shopping_bag_outlined),
      ],
      'Planning' => [
        form('budget', Icons.pie_chart_outline),
        form('savingsGoal', Icons.savings_outlined),
        form('recurrence', Icons.repeat),
      ],
      'Reports' when money.complete && report.problem(money.today) == null => [
        (
          label: 'Export CSV',
          icon: Icons.download_outlined,
          onSelected: () => exportReport(report, money),
        ),
      ],
      'Import' when money.complete => [
        (
          label: 'Import a file',
          icon: Icons.upload_file_outlined,
          onSelected: () => unawaited(
            money.actions.importFile().then((_) {
              if (mounted) setState(() {});
            }),
          ),
        ),
      ],
      'Files' when money.complete => [
        (
          label: 'Attach a file',
          icon: Icons.attach_file,
          onSelected: () => unawaited(money.actions.attachFile()),
        ),
      ],
      _ => const [],
    };
  }

  void exportReport(ReportFilter filter, MoneySource money) {
    final (from, to) = filter.range(money.today);
    money.actions.exportCsv(from, to, filter.account, filter.category);
  }

  MoneySource source(BuildContext context) =>
      moneySourceOf(context, widget.session);

  /// Pages closing change the shell's navigation, which brings this back to
  /// read the count again: that's when a draft may have come or gone.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    ShellNavigation.maybeOf(context);
    readDrafts();
  }

  Future<void> readDrafts() async {
    final read = source(context).draftCount;
    if (read == null) return;
    final count = await read();
    if (mounted && count != drafts) setState(() => drafts = count);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([c, widget.session, TourSample.listenable]),
    builder: (context, _) {
      final money = source(context);
      // The tour's sample has no drafts, and Needs you is the profile's own.
      final sample = TourSample.on;
      // A tab that isn't shown, or was just turned off, falls back to the
      // first one.
      final shown = moneyShownTabs(widget.session);
      if (!shown.contains(tab)) tab = shown.first;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MoneyHeader(
            today: money.today,
            caption: caption(money),
            actions: headerActions(money),
          ),
          // Android's header row is already a 48 target; keep the tabs close.
          SizedBox(height: isDesktop(context) ? Space.lg : Space.xs),
          PinnedTabs(
            key: _tabs,
            tabs: TourTarget(
              id: SectionTourTargets.moneyTabs,
              child: AppTabs<String>(
                key: const ValueKey('money-tabs'),
                tabs: [
                  for (final t in shown)
                    (t, tabLabel(t, short: !isDesktop(context))),
                ],
                selected: tab,
                onSelected: select,
                tourIds: SectionTourTargets.moneyTab,
              ),
            ),
            gap: Space.cardGapOf(context) + Space.xs,
            child: SwipeTabs<String>(
              tabs: shown,
              selected: tab,
              onSelected: select,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final n in [
                    // The tour's first-time offer (1.0) heads the notices.
                    ?SectionTourOffer.of(context, AppDestination.money),
                    ...moneyNotices(money),
                  ]) ...[n, SizedBox(height: Space.cardGapOf(context))],
                  if (tab == 'Accounts')
                    AccountsTab(
                      key: const ValueKey('money-accounts-tab'),
                      source: money,
                      drafts: sample ? 0 : drafts,
                      onTab: select,
                      onDues: () => openDues(context),
                      start: start(money),
                      onDebts: widget.home?.onDebts,
                      needsYou: sample ? null : widget.home?.needsYou,
                      onNeedsYou: widget.home?.onNeedsYou,
                    )
                  else if (tab == 'Activity')
                    ActivityTab(
                      key: const ValueKey('money-activity-tab'),
                      source: money,
                      filter: activity,
                    )
                  else if (tab == 'Cards')
                    CardsTab(
                      key: const ValueKey('money-cards-tab'),
                      source: money,
                      onActivity: () => select(
                        'Activity',
                        filter: const ActivityFilter(type: ActivityType.cards),
                      ),
                    )
                  else if (tab == 'Planning')
                    PlanningTab(
                      key: const ValueKey('money-planning-tab'),
                      source: money,
                    )
                  else if (tab == 'Reports')
                    ReportsTab(
                      key: const ValueKey('money-reports-tab'),
                      source: money,
                      filter: report,
                      onFilter: (f) => setState(() => report = f),
                      onExport: (f) => exportReport(f, money),
                    )
                  else if (tab == 'Import')
                    ImportTab(
                      key: const ValueKey('money-import-tab'),
                      source: money,
                    )
                  else
                    FilesTab(
                      key: const ValueKey('money-files-tab'),
                      source: money,
                    ),
                ],
              ),
            ),
          ),
        ],
      );
    },
  );
}
