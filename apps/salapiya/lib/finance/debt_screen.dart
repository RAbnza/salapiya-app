import 'package:flutter/material.dart';

import '../app/app_tour.dart' show SectionTourButton, SectionTourOffer;
import '../app/demo_routes.dart';
import '../app/getting_started.dart';
import '../app/history_data.dart' show HistoryPart;
import '../app/history_page.dart' show showHistory;
import '../app/overview_cards.dart';
import '../app/overview_dashboard.dart' show overviewLongDate;
import '../app/overview_data.dart';
import '../app/section_tours.dart' show SectionTourTargets;
import '../app/shell_navigation.dart';
import '../connected/connection_view.dart';
import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../local/finance_domain.dart';
import '../local/local_finance_controller.dart';
import '../local/local_runtime.dart';
import '../p0/exact_money.dart';
import '../prototype/scenarios.dart';
import 'card_cards.dart' show payMonth;
import 'card_data.dart' show cardDebtByMonth;
import 'credit_data.dart';
import 'debt_cards.dart';
import 'debt_data.dart';
import 'debt_formulas.dart';
import 'finance_screen.dart';
import 'form_mechanics.dart';
import 'money_details.dart' show localMoneySource;

/// The pill for one debt, as everywhere in Debts.
class DebtStatusBadge extends StatelessWidget {
  const DebtStatusBadge(this.debt, {super.key});
  final DebtProgress debt;
  @override
  Widget build(BuildContext context) => DebtProgressCard.pill(debt);
}

/// What the Debts screens read for a real profile. Without a [session], as
/// in the editors' own tests, the records count as fully downloaded.
DebtsSource localDebtsSource(
  BuildContext context,
  LocalFinancialController c,
  PrototypeSession? session,
) {
  Future<void> editor(
    String op,
    String title, {
    Map<String, String> initial = const {},
    LocalRevision? replacing,
  }) => openNativeFinance(
    context,
    c,
    op,
    title,
    initial: initial,
    replacing: replacing,
  );
  return DebtsSource(
    today: civilToday(),
    snapshot: c.snapshot,
    complete: session?.complete ?? true,
    hidden: session?.hideAmounts ?? c.amountsHidden,
    amount:
        session?.amount ??
        (v) => c.amountsHidden ? 'Amount hidden' : c.amount(v),
    pending: session?.pending ?? false,
    pendingCount: session is LocalSession ? session.pendingCount : 0,
    needsReview: session?.needsReview ?? false,
    syncLabel: session?.syncLabel ?? '',
    onReview: session is LocalSession
        ? () => openConnection(context, session.runtime)
        : null,
    actions: DebtActions(
      // A payment is paid from an account, so Add account comes first.
      logPayment: (debt, payment) => needAccount(
        context,
        c,
        () => editor(
          'debtPayment',
          'Log a debt payment',
          initial: debt == null ? const {} : debtPaymentInitial(debt, payment),
        ),
        complete: session?.complete ?? true,
      ),
      addDebt: () => editor('debtImport', 'Add a debt'),
      newLoan: () => editor('borrowing', 'Log a new loan'),
      schedule: (d) => d.due.schedule == null
          ? editor('debtSchedule', 'Set schedule', initial: {'debt': d.debt.id})
          : editor(
              'financeCorrection',
              'Edit schedule',
              replacing: d.due.schedule,
            ),
      updateAmounts: (d) => openDemoPage<void>(
        context,
        NativeScheduleAmounts(controller: c, scheduleId: d.due.schedule!.id),
        'debt/amounts/${d.due.schedule!.id}',
      ),
      breakDown: (d, payment) => editor(
        'debtClassification',
        'Break down a payment',
        initial: {'debt': d.debt.id, 'payment': ?payment},
      ),
      lenderCharge: (d) => editor(
        'debtAdjustment',
        'Log a lender charge or waiver',
        initial: {'debt': d.debt.id},
      ),
      earlyPayoff: (d) => editor(
        'debtPayoff',
        'Log an early payoff',
        initial: {
          'debt': d.debt.id,
          'amount': phpDecimal(d.outstanding),
          'reduction': phpDecimal(d.outstanding),
        },
      ),
      editDetails: (d) => editor(
        'recordDetails',
        formTitles['recordDetails']!,
        initial: detailsInitial(c.snapshot, 'debt', d.debt.actionId),
      ),
      openDebt: (d) => openDemoPage<void>(
        context,
        NativeDebtDetail(controller: c, debtId: d.debt.id, session: session),
        'debt/${d.debt.id}',
        title: d.debt.title,
      ),
      openRecord: (id) => openFinanceDetail(context, c, id),
      openCredit: (id) =>
          localMoneySource(context, c, session).actions.openItem(id),
      payCredit: (a) => payMonth(
        localMoneySource(context, c, session).actions,
        a,
        civilToday(),
      ),
    ),
  );
}

/// The Debts section for a real profile.
class NativeDebtsScreen extends StatelessWidget {
  const NativeDebtsScreen({
    super.key,
    required this.controller,
    this.session,
    this.initial,
    this.actions = const [],
  });
  final LocalFinancialController controller;
  final PrototypeSession? session;
  final String? initial;
  final List<QuickAction> actions;
  @override
  Widget build(BuildContext context) => DebtsDashboard(
    listenable: session == null
        ? controller
        : Listenable.merge([controller, session]),
    source: (context) => localDebtsSource(context, controller, session),
    initial: initial,
    actions: actions,
  );
}

/// The Debts section: what you owe, what's next and what's late on Summary,
/// the detail in the other tabs (DESIGN_SYSTEM §2 Debts).
class DebtsDashboard extends StatefulWidget {
  const DebtsDashboard({
    super.key,
    required this.listenable,
    required this.source,
    this.initial,
    this.actions = const [],
  });
  final Listenable listenable;
  final DebtsSource Function(BuildContext context) source;

  /// The tab to open on, by its label.
  final String? initial;

  /// Quick actions in the header: the shell's New items. Windows only;
  /// Android has the + button above the dock for the same actions.
  final List<QuickAction> actions;
  @override
  State<DebtsDashboard> createState() => _DebtsDashboardState();
}

class _DebtsDashboardState extends State<DebtsDashboard> {
  late DebtsTab tab = DebtsTab.of(widget.initial);
  DuePeriod period = DuePeriod.week;
  DuesView view = DuesView.calendar;
  bool debtsOnly = false;

  /// Months from this one that Due and overdue shows (0 for this month,
  /// negative for months behind, 0.9 §9).
  int ahead = 0;

  final _tabs = GlobalKey();

  void select(DebtsTab next) {
    ShellNavigation.reportTab(context, next.label, of: AppDestination.debts);
    // A phone's page scrolls under the pinned tabs: the new tab opens at its
    // top, not at Summary's scroll position (0.9, §7).
    if (next != tab) PinnedTabs.settle(_tabs);
    setState(() => tab = next);
  }

  void openDue(
    DebtsSource source,
    List<DebtProgress> debts,
    FinancialReminderSource due,
  ) {
    final debt = debts
        .where((d) => d.due.schedule?.id == due.source)
        .firstOrNull;
    debt == null
        ? source.actions.openRecord(due.source)
        : source.actions.openDebt(debt);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.listenable,
    builder: (context, _) => dashboard(context, widget.source(context)),
  );

  Widget dashboard(BuildContext context, DebtsSource source) {
    final android = !isDesktop(context);
    // A phone has Summary and Schedule (F23, picked 24 November); Payments'
    // cards are a page from Summary's card of rows.
    final tabs = debtsTabsShown(android: android);
    final tab = tabs.contains(this.tab) ? this.tab : DebtsTab.summary;
    final s = source.snapshot, today = source.today;
    final complete = source.complete, hidden = source.hidden;
    final amount = source.amount, actions = source.actions;
    final trend = complete && !hidden;
    String? known(BigInt v) => complete ? amount(v) : null;

    final debts = complete
        ? overviewDebtProgress(s, today)
        : const <DebtProgress>[];
    final summary = DebtsSummary(debts, today);
    // Credit & Installments in Debts (16.7 review, picked 30 November): read
    // from the same records, so it's never stored twice and paying on either
    // side shows on both.
    final credit = CreditInDebts(
      complete ? creditAccounts(s, today) : const [],
      today,
    );
    final debtOwed = debtBalanceByMonth(s, today);
    final cardOwed = cardDebtByMonth(s, today);
    final owed = [
      for (var i = 0; i < debtOwed.length; i++)
        (
          debtOwed[i].$1,
          debtOwed[i].$2 + (i < cardOwed.length ? cardOwed[i].$2 : BigInt.zero),
        ),
    ];
    // Opening balances since last month's end aren't Added (0.9, §3).
    final openings = debtOpeningsBetween(s, owed[owed.length - 2].$1, today);
    final openingsCount = debtOpeningsCount(s, owed[owed.length - 2].$1, today);
    final owedTotal = summary.owed + credit.owed;
    final overdueCount = summary.overdue.length + credit.overdue.length;
    final overdueTotal =
        summary.overdueTotal + sumMinor(credit.overdue.map((d) => d.left));
    // The earliest upcoming date across debts and credit, and what's on it.
    final nextDate = [
      if (summary.next.isNotEmpty) summary.next.first.date,
      if (credit.upcoming.isNotEmpty) credit.upcoming.first.date,
    ].fold<String?>(null, (a, b) => a == null || b.compareTo(a) < 0 ? b : a);
    final nextDebts = [
      for (final p in summary.next)
        if (p.date == nextDate) p,
    ];
    final nextCredit = [
      for (final d in credit.upcoming)
        if (d.date == nextDate) d,
    ];
    final nextTotal =
        sumMinor(nextDebts.map((p) => p.left)) +
        sumMinor(nextCredit.map((d) => d.left));
    final nextCount = nextDebts.length + nextCredit.length;
    final monthTotal =
        summary.thisMonthTotal + sumMinor(credit.thisMonth.map((d) => d.left));
    final monthCount = summary.thisMonth.length + credit.thisMonth.length;
    final scoped = complete
        ? [
            for (final r in overviewDueSources(s, today))
              if (!debtsOnly || r.kind == 'Debt due') r,
          ]
        : const <FinancialReminderSource>[];
    // What I logged as paid, on its due date (0.9, §9), and how far back
    // the months go: to the oldest scheduled payment, at most twelve.
    final paid = complete
        ? paidDueSources(s, today, debtsOnly: debtsOnly)
        : const <PaidReminder>[];
    final behind = complete
        ? duesMonthsBehind(oldestReminderDate(s, debtsOnly: debtsOnly), today)
        : 0;
    // Switching to Debts only can leave the month on show past the limit.
    final shownAhead = ahead < -behind ? -behind : ahead;
    final week = OverviewDues.from(scoped, today, DuePeriod.week, paid: paid);
    final month = OverviewDues.from(scoped, today, DuePeriod.month, paid: paid);
    final debtWeek = OverviewDues.from(
      [
        if (complete)
          for (final r in overviewDueSources(s, today))
            if (r.kind == 'Debt due') r,
      ],
      today,
      DuePeriod.week,
    );

    OverviewDues monthOf(String m) =>
        dueMonth(s, today, m, debtsOnly: debtsOnly);
    void openList() => openDemoPage<void>(
      context,
      DuesListPage(
        dues: period == DuePeriod.week
            ? week
            : shownAhead == 0 || !complete
            ? month
            : monthOf(addMonths(today, shownAhead)),
        amount: amount,
        onOpen: (due) => openDue(source, debts, due),
        onPaid: source.actions.openRecord,
      ),
      'debts/list',
    );

    // Android: one compact row, the date and, at the end, a pill for what is
    // overdue or due in the next 7 days, which opens Schedule.
    final dueCount = overdueCount > 0 ? overdueCount : debtWeek.upcoming.length;
    final duePill = !complete || dueCount == 0
        ? null
        : overdueCount > 0
        ? StatusPill(
            '$dueCount overdue',
            icon: Icons.error_outline,
            tone: PillTone.overdue,
          )
        : StatusPill(
            '$dueCount due in 7 days',
            icon: Icons.event_outlined,
            tone: PillTone.information,
          );
    final title = PageHeader(
      'Debts',
      caption: complete
          ? 'As of ${overviewLongDate(today)} · ${debts.length} ${debts.length == 1 ? 'debt' : 'debts'}${credit.accounts.isEmpty ? '' : ' · ${credit.accounts.length} from Credit'}'
          : 'As of ${overviewLongDate(today)}',
    );
    final dateLine = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: Space.target),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.calendar_today_outlined,
            size: Space.lg + Space.xxs,
            color: CraftTheme.of(context).primary,
          ),
          const SizedBox(width: Space.sm),
          Flexible(
            child: Text(
              overviewLongDate(today),
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
        ],
      ),
    );
    final pillButton = duePill == null
        ? null
        : Semantics(
            container: true,
            onTap: () => select(DebtsTab.schedule),
            button: true,
            label: '${duePill.label}. Open Schedule',
            excludeSemantics: true,
            child: TouchArea(
              onTap: () => select(DebtsTab.schedule),
              child: Pressable(
                key: const ValueKey('debts-dues-pill'),
                onTap: () => select(DebtsTab.schedule),
                radius: Radii.pill,
                child: duePill,
              ),
            ),
          );
    // The tour button ends the header row on both platforms (1.0).
    final tour = SectionTourButton.after(context, AppDestination.debts);
    final header = android
        ? LayoutBuilder(
            // The pill drops under the date when large text can't hold both.
            builder: (context, box) => narrowAt(context, box.maxWidth)
                ? Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [dateLine, ?pillButton],
                        ),
                      ),
                      ...tour,
                    ],
                  )
                : Row(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: dateLine,
                        ),
                      ),
                      if (pillButton != null) ...[
                        const SizedBox(width: Space.sm),
                        pillButton,
                      ],
                      ...tour,
                    ],
                  ),
          )
        : LayoutBuilder(
            builder: (context, box) {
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
                              id: SectionTourTargets.debtsActions,
                              child: QuickActions(
                                key: const ValueKey('debts-quick-actions'),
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
                        TourTarget(
                          id: SectionTourTargets.debtsActions,
                          child: QuickActions(
                            key: const ValueKey('debts-quick-actions'),
                            actions: widget.actions,
                          ),
                        ),
                      ],
                    );
            },
          );

    final notices = [
      // The tour's first-time offer (1.0) heads the notices.
      ?SectionTourOffer.of(context, AppDestination.debts),
      if (!complete)
        const InlineNotice(
          'Debt totals show once all your records have downloaded.',
          title: 'Still getting your records from your other device',
          tone: NoticeTone.warning,
        ),
      if (source.pending)
        InlineNotice(
          '${source.pendingCount} ${source.pendingCount == 1 ? 'change is' : 'changes are'} waiting to sync. Debts include them, so totals here can differ from the Overview until they sync.',
          live: true,
        ),
      if (source.needsReview) SyncReviewNotice(onReview: source.onReview),
    ];

    // Summary's tiles: the four answers, with the trend hidden with amounts.
    const tileLabels = [
      'What you owe',
      'Overdue',
      'Next payment',
      'Due this month',
    ];
    final overdue = summary.overdue;
    void explain(
      String title,
      List<FormulaLine> lines, {
      VoidCallback? seeAll,
    }) => showFormulas(
      context,
      title: title,
      hidden: hidden,
      unavailable: !complete,
      lines: lines,
      seeAll: seeAll,
    );
    List<BigInt> lefts(List<OpenPayment> rows) => [
      for (final p in rows) p.left,
    ];
    final tiles = <Widget>[
      KpiTile(
        key: const ValueKey('debts-owed'),
        labels: tileLabels,
        accent: true,
        compactSpark: true,
        icon: Icons.account_balance_outlined,
        label: 'What you owe',
        value: MoneyAmount(
          known(owedTotal),
          kind: MoneyKind.owed,
          size: MoneySize.tile,
          textAlign: TextAlign.start,
          roll: true,
        ),
        change: trend
            ? ChangeLine.between(
                owed.last.$2,
                owed[owed.length - 2].$2 + openings,
                versus: 'since ${civilLabel(owed[owed.length - 2].$1)}',
                meaning: ChangeMeaning.riseIsBad,
              )
            : null,
        spark: trend ? [for (final p in owed) p.$2] : const [],
        // A phone says what's late and what's next in one line, which opens
        // Schedule, and what the figure counts behind ⓘ (F10, F29).
        caption: !android
            ? (credit.owed == BigInt.zero
                  ? 'Debts through today · no card or pay-later debt'
                  : hidden || !complete
                  ? 'Debts and Credit & Installments'
                  : 'Debts ${amount(summary.owed)} · Credit ${amount(credit.owed)}')
            : !complete
            ? null
            : [
                if (overdueCount > 0) '$overdueCount overdue',
                if (nextDate == null)
                  'Nothing scheduled'
                else
                  [
                    overdueCount == 0 ? 'Next' : 'next',
                    if (!hidden) amount(nextTotal),
                    civilLabel(nextDate),
                  ].join(' '),
              ].join(' · '),
        // What the figure counts is the popup's first line (F29, 14.5).
        formulas: () => explain(
          'What you owe',
          owedFormulas(
            amount,
            debts: [for (final d in debts) d.outstanding],
            credit: [
              for (final a in credit.accounts)
                if (a.row.owed > BigInt.zero) a.row.owed,
            ],
            total: owedTotal,
            now: owed.last.$2,
            before: owed[owed.length - 2].$2,
            openings: openings,
            since: civilLabel(owed[owed.length - 2].$1),
          ),
        ),
        onTap: android ? () => select(DebtsTab.schedule) : null,
      ),
      TourTarget(
        id: 'debts-overdue',
        child: KpiTile(
          key: const ValueKey('debts-overdue'),
          labels: tileLabels,
          icon: Icons.error_outline,
          label: 'Overdue',
          value: MoneyAmount(
            known(overdueTotal),
            size: MoneySize.tile,
            textAlign: TextAlign.start,
            roll: true,
          ),
          caption: !complete
              ? null
              : overdueCount == 0
              ? 'Nothing overdue'
              : '$overdueCount ${overdueCount == 1 ? 'payment' : 'payments'} · oldest ${oldestDays(summary, credit)} ${oldestDays(summary, credit) == 1 ? 'day' : 'days'}',
          formulas: () => explain(
            'Overdue',
            overdueFormulas(amount, [
              ...lefts(overdue),
              for (final d in credit.overdue) d.left,
            ]),
            seeAll: openList,
          ),
          onTap: () => select(DebtsTab.schedule),
        ),
      ),
      TourTarget(
        id: 'debts-next',
        child: KpiTile(
          key: const ValueKey('debts-next'),
          labels: tileLabels,
          icon: Icons.event_outlined,
          label: 'Next payment',
          // With nothing scheduled there is no next payment, not one of ₱0.00.
          value: MoneyAmount(
            complete && nextDate == null ? 'None' : known(nextTotal),
            size: MoneySize.tile,
            textAlign: TextAlign.start,
            roll: true,
          ),
          caption: !complete
              ? null
              : nextDate == null
              ? 'No upcoming payments'
              : [
                  nextCount == 1
                      ? (nextDebts.isNotEmpty
                            ? nextDebts.single.debt.debt.title
                            : nextCredit.single.name)
                      : '$nextCount payments',
                  civilLabel(nextDate),
                  dueWhen(civilDaysBetween(today, nextDate)),
                ].join(' · '),
          // "None" isn't worked out.
          formulas: complete && nextDate == null
              ? null
              : () => explain(
                  'Next payment',
                  nextFormulas(amount, [
                    ...lefts(nextDebts),
                    for (final d in nextCredit) d.left,
                  ], nextDate == null ? 'the next date' : civilLabel(nextDate)),
                  seeAll: openList,
                ),
          onTap: () => select(DebtsTab.schedule),
        ),
      ),
      TourTarget(
        id: 'debts-month',
        child: KpiTile(
          key: const ValueKey('debts-month'),
          labels: tileLabels,
          icon: Icons.date_range_outlined,
          label: 'Due this month',
          value: MoneyAmount(
            known(monthTotal),
            size: MoneySize.tile,
            textAlign: TextAlign.start,
            roll: true,
          ),
          caption: !complete
              ? null
              : monthCount == 0
              ? 'Nothing left this month'
              : '$monthCount ${monthCount == 1 ? 'payment' : 'payments'} · ${overviewSpan(monthStart(today), monthEnd(today))}',
          formulas: () => explain(
            'Due this month',
            thisMonthFormulas(amount, [
              ...lefts(summary.thisMonth),
              for (final d in credit.thisMonth) d.left,
            ]),
            seeAll: openList,
          ),
          onTap: () => select(DebtsTab.schedule),
        ),
      ),
    ];
    // The Debts tour's Summary step once there's a debt (1.0).
    tiles[0] = TourTarget(id: SectionTourTargets.debtsOwed, child: tiles[0]);

    Widget yourDebts() => TourTarget(
      id: 'debts-yours',
      child: YourDebtsCard(
        key: const ValueKey('debts-yours'),
        debts: debts,
        credit: credit.rows,
        onOpenCredit: actions.openCredit,
        onPayCredit: actions.payCredit,
        amount: amount,
        available: complete,
        hidden: hidden,
        onOpen: actions.openDebt,
        onLog: (d) => actions.logPayment(d, null),
        onAdd: actions.addDebt,
        // Debts' History tab became History › Debts (0.8). A phone has it in
        // the card of rows.
        corner: android
            ? null
            : CardMenu(
                key: const ValueKey('debts-menu'),
                tooltip: 'More',
                items: [
                  MenuItemButton(
                    key: const ValueKey('debts-history'),
                    leadingIcon: const Icon(Icons.history),
                    onPressed: () =>
                        showHistory(context, part: HistoryPart.debts),
                    child: const Text('History'),
                  ),
                ],
              ),
      ),
    );
    Widget dueNext() => TourTarget(
      id: 'debts-due-next',
      child: DueNextCard(
        key: const ValueKey('debts-due-next'),
        summary: summary,
        credit: credit,
        onPayCredit: actions.payCredit,
        amount: amount,
        available: complete,
        onLog: (p) => actions.logPayment(p.debt, p),
        onSchedule: () => select(DebtsTab.schedule),
      ),
    );
    Widget owedOverTime() => TourTarget(
      id: 'debts-owed-trend',
      child: OwedCard(
        key: const ValueKey('debts-owed-trend'),
        owed: owed,
        debts: debts,
        amount: amount,
        monthLabel: (date) => date == today ? 'Today' : civilMonth(date),
        openings: openings,
        openingsCount: openingsCount,
        available: complete,
        hidden: hidden,
      ),
    );

    // Summary's medium order, set by summaryTab (null on other tabs).
    List<GridCard>? medium;

    (List<GridCard>, List<Widget>) summaryTab() {
      // No debts: one card and its one action, not four ₱0.00 tiles and a
      // column of empty cards.
      if (complete && debts.isEmpty && credit.accounts.isEmpty) {
        // A section tour's first step points here (1.0, milestone 4).
        final empty = TourTarget(
          id: 'debts-lead',
          child: SurfaceCard(
            key: const ValueKey('debts-empty'),
            child: EmptyState(
              icon: Icons.account_balance_outlined,
              title: 'No debts yet',
              message:
                  'Add a loan or an installment to see what you owe and '
                  'what’s due.',
              action: AppButton(
                'Add a debt',
                key: const ValueKey('debts-add-first'),
                icon: Icons.add,
                onPressed: actions.addDebt,
              ),
            ),
          ),
        );
        return ([(empty, 12, 12)], [empty]);
      }
      final tasks = debtTasks(debts);
      final needs = tasks.isEmpty
          ? null
          : TourTarget(
              id: 'debts-needs',
              child: NeedsInputCard(
                key: const ValueKey('debts-needs'),
                tasks: tasks,
                actions: actions,
              ),
            );
      // A phone's two main actions, once there's a debt (0.9, §7; picked 12
      // December): real buttons right under the accent, Log a payment first.
      // With only Credit's rows listed, Add a debt alone: a Credit row pays
      // through its own Pay (0.9, 9.7; picked 15 December).
      final open = debts.any((d) => !d.closed);
      final phoneActions =
          !android || (debts.isEmpty && credit.accounts.isEmpty)
          ? null
          : TourTarget(
              id: 'debts-actions',
              child: Row(
                key: const ValueKey('debts-actions'),
                children: [
                  if (open) ...[
                    Expanded(
                      child: AppButton(
                        'Log a payment',
                        key: const ValueKey('debts-log-payment'),
                        expand: true,
                        onPressed: () => actions.logPayment(null, null),
                      ),
                    ),
                    const SizedBox(width: Space.sm),
                  ],
                  Expanded(
                    child: AppButton.secondary(
                      'Add a debt',
                      key: const ValueKey('debts-add-debt'),
                      icon: Icons.add,
                      expand: true,
                      onPressed: actions.addDebt,
                    ),
                  ),
                ],
              ),
            );
      // Medium: what needs input first after the tiles, full width; wide
      // keeps it beside the chart (0.9, §7; picked 12 December).
      if (needs != null) {
        medium = [
          for (final t in tiles) (t, 3, 6),
          (needs, 5, 12),
          (yourDebts(), 8, 12),
          (dueNext(), 4, 12),
          (owedOverTime(), 7, 12),
        ];
      }
      return (
        [
          for (final t in tiles) (t, 3, 6),
          (yourDebts(), 8, 12),
          (dueNext(), 4, 12),
          (owedOverTime(), needs == null ? 12 : 7, 12),
          ?(needs == null ? null : (needs, 5, 12)),
        ],
        // A phone's order, from its question (picked 24 November): the
        // accent, its two actions, the debts, what needs input, the ways
        // into Debts' pages, then the chart folded. A narrow Windows window
        // keeps its column, with what needs input first after the tiles
        // (0.9, §7: it was last, easy to miss).
        !android
            ? [
                KeyedSubtree(child: tiles.first),
                ...tiles.skip(1),
                ?needs,
                dueNext(),
                yourDebts(),
                owedOverTime(),
              ]
            : [
                KeyedSubtree(child: tiles.first),
                ?phoneActions,
                yourDebts(),
                ?needs,
                TourTarget(
                  id: 'debts-places',
                  child: PlacesCard(
                    key: const ValueKey('debts-places'),
                    places: [
                      (
                        key: const ValueKey('debts-payments-link'),
                        icon: Icons.receipt_long_outlined,
                        title: 'Payments you logged',
                        line: switch (complete
                            ? debtPaymentRows(s).length
                            : null) {
                          null => 'Shows once your records are complete',
                          0 => 'No payments yet',
                          1 => '1 payment',
                          final n => '$n payments',
                        },
                        onTap: () => openDemoPage<void>(
                          context,
                          DebtPaymentsPage(
                            listenable: widget.listenable,
                            source: widget.source,
                          ),
                          'debts/payments',
                          title: 'Payments you logged',
                        ),
                      ),
                      (
                        key: const ValueKey('debts-history'),
                        icon: Icons.history,
                        title: 'History',
                        line: 'What you did in Debts',
                        onTap: () =>
                            showHistory(context, part: HistoryPart.debts),
                      ),
                    ],
                  ),
                ),
                TourTarget(
                  id: 'debts-charts',
                  child: FoldCard(
                    key: const ValueKey('debts-charts'),
                    icon: Icons.show_chart,
                    title: 'Charts',
                    summary: 'What you owe over time',
                    children: [owedOverTime()],
                  ),
                ),
              ],
      );
    }

    (List<GridCard>, List<Widget>) scheduleTab() {
      final months = dueByMonth(
        complete
            ? [
                for (final r in namedDueSources(
                  s,
                  financialReminderSources(
                    s,
                    today,
                    dueWindowEnd(today),
                    asOf: today,
                  ),
                ))
                  if (!debtsOnly || r.kind == 'Debt due') r,
              ]
            : const [],
        today,
      );
      final busiest = months.reduce((a, b) => b.$2 > a.$2 ? b : a);
      final total = sumMinor(months.map((m) => m.$2));
      final dues = DuesCard(
        key: const ValueKey('debts-dues'),
        week: week,
        month: month,
        amount: amount,
        available: complete,
        hidden: hidden,
        seeAll: openList,
        shown: 6,
        caption: debtsOnly
            ? 'Your debts only'
            : 'Debts, card statements and recurring bills',
        period: period,
        onPeriod: (p) => setState(() => period = p),
        monthAhead: complete ? monthOf : null,
        ahead: shownAhead,
        onAhead: (a) => setState(() => ahead = a),
        behind: behind,
        onPaid: actions.openRecord,
        view: view,
        onView: (v) => setState(() => view = v),
        onOpen: (due) => openDue(source, debts, due),
        menu: [
          const Divider(height: 1),
          for (final (only, label) in [
            (false, 'All dues'),
            (true, 'Debts only'),
          ])
            MenuItemButton(
              key: ValueKey('dues-scope-$only'),
              leadingIcon: Icon(
                only ? Icons.account_balance_outlined : Icons.list_alt,
              ),
              trailingIcon: only == debtsOnly ? const Icon(Icons.check) : null,
              onPressed: () => setState(() => debtsOnly = only),
              child: Text(label),
            ),
          const Divider(height: 1),
          MenuItemButton(
            key: const ValueKey('dues-open-page'),
            leadingIcon: const Icon(Icons.open_in_full),
            onPressed: openList,
            child: const Text('Open as a page'),
          ),
        ],
      );
      final upcoming = TourTarget(
        id: 'debts-by-month',
        child: MonthBarsCard(
          key: const ValueKey('debts-by-month'),
          title: 'Upcoming by month',
          caption: 'This month and the next five · overdue is separate',
          summary: 'Due',
          months: months,
          amount: amount,
          available: complete,
          hidden: hidden,
          emptyTitle: 'Nothing scheduled',
          emptyMessage: 'Payments due in the next six months show here.',
          formulas: monthBarsFormulas(
            amount,
            months: months,
            what: 'what’s due',
            totalName: 'Next six months',
            monthName: civilMonth,
          ),
          seeAll: openList,
          stats: [
            (label: 'Next six months', value: amount(total), detail: null),
            (
              label: 'Busiest month',
              value: amount(busiest.$2),
              detail: civilMonth(busiest.$1),
            ),
          ],
        ),
      );
      final list = view == DuesView.list;
      final lit = TourTarget(id: SectionTourTargets.debtsDues, child: dues);
      return (
        [(lit, list ? 12 : 7, 12), (upcoming, list ? 12 : 5, 12)],
        [lit, upcoming],
      );
    }

    (List<GridCard>, List<Widget>) paymentsTab() => debtPaymentCards(source);

    final (wide, stacked) = switch (tab) {
      DebtsTab.summary => summaryTab(),
      DebtsTab.schedule => scheduleTab(),
      DebtsTab.payments => paymentsTab(),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        // Android's header row is already a 48 target; keep the tabs close.
        SizedBox(height: android ? Space.xs : Space.lg),
        PinnedTabs(
          key: _tabs,
          tabs: TourTarget(
            id: SectionTourTargets.debtsTabs,
            child: AppTabs<DebtsTab>(
              key: const ValueKey('debts-tabs'),
              tabs: [for (final t in tabs) (t, t.label)],
              selected: tab,
              onSelected: select,
              tourIds: (t) => SectionTourTargets.debtsTab(t.label),
            ),
          ),
          gap: Space.cardGapOf(context) + Space.xs,
          child: SwipeTabs<DebtsTab>(
            tabs: tabs,
            selected: tab,
            onSelected: select,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final n in notices) ...[
                  n,
                  SizedBox(height: Space.cardGapOf(context)),
                ],
                DashboardGrid(
                  key: ValueKey(('debts-grid', tab)),
                  cards: android ? null : wide,
                  medium: android ? null : medium,
                  stacked: stacked,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Debts' tabs on this platform: a phone has no Payments tab (F23).
List<DebtsTab> debtsTabsShown({required bool android}) =>
    android ? const [DebtsTab.summary, DebtsTab.schedule] : DebtsTab.values;

/// The Payments tab's cards: what was paid each month, what to break down,
/// and every payment logged. A phone shows them as a page.
(List<GridCard>, List<Widget>) debtPaymentCards(DebtsSource source) {
  final s = source.snapshot, today = source.today;
  final complete = source.complete, hidden = source.hidden;
  final amount = source.amount, actions = source.actions;
  final debts = complete
      ? overviewDebtProgress(s, today)
      : const <DebtProgress>[];
  final rows = complete ? debtPaymentRows(s) : const <DebtPaymentRow>[];
  final open = rows.where((p) => p.left > BigInt.zero).toList();
  final months = complete ? paidByMonth(s, today) : const <(String, BigInt)>[];
  final paid = months.isEmpty ? BigInt.zero : months.last.$2;
  final before = months.length < 2 ? BigInt.zero : months[months.length - 2].$2;
  final paidDown = complete
      ? paidDownBetween(s, monthStart(today), today)
      : BigInt.zero;
  final over = TourTarget(
    id: 'debts-paid',
    child: MonthBarsCard(
      key: const ValueKey('debts-paid'),
      title: 'Paid over time',
      caption: 'Payments you logged, by month',
      summary: 'Paid',
      months: months,
      amount: amount,
      available: complete,
      hidden: hidden,
      emptyTitle: 'No payments yet',
      emptyMessage: 'What you log on your debts each month shows here.',
      formulas: paidFormulas(
        amount,
        month: paid,
        last: before,
        paidDown: paidDown,
      ),
      stats: [
        (label: 'This month', value: amount(paid), detail: null),
        (label: 'Last month', value: amount(before), detail: null),
        (
          label: 'Paid down this month',
          value: amount(paidDown),
          detail: 'Off what you owe',
        ),
      ],
    ),
  );
  final breakdowns = BreakdownsCard(
    key: const ValueKey('debts-breakdowns'),
    rows: open,
    debts: debts,
    amount: amount,
    available: complete,
    hidden: hidden,
    onBreakDown: (d, id) => actions.breakDown(d, id),
  );
  final history = TourTarget(
    id: 'debts-payments',
    child: PaymentHistoryCard(
      key: const ValueKey('debts-payments'),
      rows: rows,
      amount: amount,
      available: complete,
      onOpen: actions.openRecord,
    ),
  );
  // The Debts tour's last step on Windows (1.0).
  final lit = TourTarget(
    id: SectionTourTargets.debtsBreakdown,
    child: breakdowns,
  );
  return (
    [(over, 7, 12), (lit, 5, 12), (history, 12, 12)],
    [lit, over, history],
  );
}

/// Payments you logged, as a page: a phone's way to the Payments tab's
/// cards, from Summary's card of rows.
class DebtPaymentsPage extends StatelessWidget {
  const DebtPaymentsPage({
    super.key,
    required this.listenable,
    required this.source,
  });
  final Listenable listenable;
  final DebtsSource Function(BuildContext context) source;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: listenable,
    builder: (context, _) {
      final (wide, stacked) = debtPaymentCards(source(context));
      return SectionPage(
        title: 'Payments you logged',
        child: DashboardGrid(
          key: const ValueKey('debts-payments-page'),
          cards: isDesktop(context) ? wide : null,
          stacked: stacked,
        ),
      );
    },
  );
}

/// The shareable list on its own page: on Android the app bar, dock and +
/// button are gone here, so a screenshot shows only the list.
class DuesListPage extends StatelessWidget {
  const DuesListPage({
    super.key,
    required this.dues,
    required this.amount,
    required this.onOpen,
    this.onPaid,
  });
  final OverviewDues dues;
  final Amount amount;
  final ValueChanged<FinancialReminderSource> onOpen;

  /// Opens the payment a paid row stands for (0.9, §9).
  final ValueChanged<String>? onPaid;
  @override
  Widget build(BuildContext context) => SectionPage(
    title: 'Due and overdue',
    child: SurfaceCard(
      child: dues.isEmpty
          ? EmptyState(
              icon: Icons.event_available_outlined,
              title: dues.past
                  ? 'Nothing paid or due in this month'
                  : 'Nothing due in this period',
              message: 'What you track shows here when it is due.',
            )
          : DuesList(
              dues: dues,
              amount: amount,
              onOpen: onOpen,
              onPaid: onPaid,
            ),
    ),
  );
}

/// One debt on its own page.
class NativeDebtDetail extends StatelessWidget {
  const NativeDebtDetail({
    super.key,
    required this.controller,
    required this.debtId,
    this.session,
  });
  final LocalFinancialController controller;
  final String debtId;
  final PrototypeSession? session;
  @override
  Widget build(BuildContext context) => DebtDetailView(
    listenable: session == null
        ? controller
        : Listenable.merge([controller, session]),
    source: (context) => localDebtsSource(context, controller, session),
    debtId: debtId,
  );
}

/// One debt: what you owe, its progress, every scheduled payment and what
/// was logged on it, with its actions at the top.
class DebtDetailView extends StatelessWidget {
  const DebtDetailView({
    super.key,
    required this.listenable,
    required this.source,
    required this.debtId,
  });
  final Listenable listenable;
  final DebtsSource Function(BuildContext context) source;
  final String debtId;

  Widget more(DebtsSource source, DebtProgress d) {
    final actions = source.actions;
    final open = !d.paidOff;
    final items = [
      (
        'debt-edit-details',
        'Edit details',
        Icons.edit_outlined,
        () => actions.editDetails(d),
      ),
      if (open)
        (
          'debt-edit-schedule',
          d.scheduled ? 'Edit schedule' : 'Set schedule',
          Icons.edit_calendar_outlined,
          () => actions.schedule(d),
        ),
      if (d.scheduled && d.due.next != null)
        (
          'debt-update-amounts',
          'Update amounts',
          Icons.edit_note,
          () => actions.updateAmounts(d),
        ),
      if (d.clearing > BigInt.zero)
        (
          'debt-break-down',
          'Break down a payment',
          Icons.call_split,
          () => actions.breakDown(d, null),
        ),
      if (open) ...[
        (
          'debt-lender-charge',
          'Log a lender charge or waiver',
          Icons.request_quote_outlined,
          () => actions.lenderCharge(d),
        ),
        (
          'debt-early-payoff',
          'Log an early payoff',
          Icons.task_alt,
          () => actions.earlyPayoff(d),
        ),
      ],
      (
        'debt-view-record',
        'View record',
        Icons.description_outlined,
        () => actions.openRecord(d.debt.id),
      ),
    ];
    return _DebtMoreMenu(items: items);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: listenable,
    builder: (context, _) {
      final source = this.source(context);
      final s = source.snapshot, today = source.today;
      final amount = source.amount, actions = source.actions;
      final action = s.revisions
          .where((r) => r.id == debtId)
          .firstOrNull
          ?.actionId;
      final d = overviewDebtProgress(
        s,
        today,
      ).where((d) => d.debt.actionId == action).firstOrNull;
      if (d == null) {
        return const SectionPage(
          title: 'Debt details',
          child: SurfaceCard(
            child: EmptyState(
              icon: Icons.history,
              title: 'This debt is no longer here',
              message: 'It was reversed. Go back to Debts to see the others.',
            ),
          ),
        );
      }
      final android = !isDesktop(context);
      final lender = d.debt.values['lender'] ?? '';
      final payments = {
        for (final p in debtPaymentRows(s, debt: d.debt.actionId))
          p.record.id: p,
      };
      String detail(LocalRevision r) {
        final p = payments[r.id];
        return p == null
            ? r.title
            : [
                'Paid from ${p.paidFrom}',
                if (p.appliedTo.isEmpty)
                  'Not tied to a due date'
                else
                  p.appliedTo.join(', '),
              ].join(' · ');
      }

      final payoff = DebtPayoffCard(
        debt: d,
        amount: amount,
        hidden: source.hidden,
        onUpdateAmounts: () => actions.updateAmounts(d),
      );
      final about = AboutDebtCard(
        debt: d,
        principal: debtPrincipalRange(s, d.debt, today),
        amount: amount,
      );
      final installments = InstallmentsCard(
        debt: d,
        rows: d.scheduled ? installmentRows(s, d, today) : const [],
        today: today,
        amount: amount,
        onLog: (p) => actions.logPayment(d, p),
        onSchedule: () => actions.schedule(d),
      );
      final activity = RecordsCard(
        key: const ValueKey('debt-activity'),
        title: 'Payments you logged',
        caption: 'Payments, lender charges and any payoff · newest first',
        records: debtActivity(s, d.debt.actionId),
        snapshot: s,
        amount: amount,
        versions: false,
        detail: detail,
        emptyTitle: 'No payments yet',
        emptyMessage: 'Payments you log on this debt show here.',
        onOpen: actions.openRecord,
      );
      final facts = [
        if (lender.isNotEmpty) lender,
        debtTypeLabel(d.debt.values['debtType']),
      ].join(' · ');
      return SectionPage(
        title: d.debt.title,
        caption: facts,
        status: DebtStatusBadge(d),
        actions: [
          if (!d.paidOff)
            CompactForm(
              child: AppButton(
                'Log a payment',
                key: const ValueKey('debt-log-payment'),
                icon: Icons.add,
                onPressed: () => actions.logPayment(d, null),
              ),
            ),
          more(source, d),
        ],
        child: DashboardGrid(
          key: ValueKey(('debt-grid', d.debt.actionId)),
          cards: android
              ? null
              : [
                  (payoff, 8, 12),
                  (about, 4, 12),
                  (installments, 12, 12),
                  (activity, 12, 12),
                ],
          // A phone folds About into Details, last (F16, picked 24
          // November). A narrow Windows window keeps it open.
          stacked: [
            payoff,
            installments,
            activity,
            android
                ? FoldCard(
                    key: const ValueKey('debt-details'),
                    icon: Icons.info_outline,
                    title: 'Details',
                    summary: facts,
                    children: [about],
                  )
                : about,
          ],
        ),
      );
    },
  );
}

/// Change the amount of any payment not yet paid in full. Dates, historical
/// paid amounts and recorded allocations are kept by the schedule rules.
class NativeScheduleAmounts extends StatefulWidget {
  const NativeScheduleAmounts({
    super.key,
    required this.controller,
    required this.scheduleId,
  });
  final LocalFinancialController controller;
  final String scheduleId;
  @override
  State<NativeScheduleAmounts> createState() => _NativeScheduleAmountsState();
}

class _NativeScheduleAmountsState extends State<NativeScheduleAmounts> {
  LocalFinancialController get c => widget.controller;
  late final LocalRevision schedule = c.snapshot.revision(widget.scheduleId);
  late final rows = financeSchedule(schedule.values['schedule']!);
  late final paid = [
    for (final r in rows)
      debtInstallmentPaid(c.snapshot, schedule, r, '9999-12-31'),
  ];
  late final fields = [
    for (final r in rows) TextEditingController(text: phpDecimal(r.amount)),
  ];
  int? errorRow; // a row index, or -1 for the total
  String? errorText;
  bool busy = false, saved = false, syncBlocked = false;

  /// Saved with nothing changed: These are right (0.9, §5).
  bool confirmedOnly = false;

  /// Any unpaid payment's amount differs from the schedule's.
  bool get edited => [
    for (var i = 0; i < rows.length; i++)
      if (paid[i] < rows[i].amount) _amount(i) != rows[i].amount,
  ].any((x) => x);

  /// What is still owed on this debt; the unpaid payments must add up to it.
  BigInt get owed => -financeBalance(
    c.snapshot,
    'debt_liability',
    'debt',
    schedule.values['debt']!,
    through: civilToday(),
  );

  BigInt get scheduled {
    var sum = BigInt.zero;
    for (var i = 0; i < rows.length; i++) {
      if (paid[i] >= rows[i].amount) continue;
      sum += (_amount(i) ?? BigInt.zero) - paid[i];
    }
    return sum;
  }

  BigInt? _amount(int i) {
    try {
      final v = parsePhp(fields[i].text.trim());
      return v > BigInt.zero ? v : null;
    } on FormatException {
      return null;
    }
  }

  Future<void> save() async {
    setState(() {
      busy = true;
      errorRow = errorText = null;
    });
    String? problem;
    int? problemRow;
    var blocked = false;
    try {
      final lines = <String>[];
      var changed = false;
      for (var i = 0; i < rows.length; i++) {
        final r = rows[i];
        final amount = paid[i] >= r.amount ? r.amount : _amount(i);
        if (amount == null) {
          reject('Enter an amount like 2000.00 for ${r.id}.', field: '$i');
        }
        if (amount != r.amount) changed = true;
        lines.add(
          '${r.id},${r.date},${phpDecimal(amount)}${r.paid > BigInt.zero ? ',${phpDecimal(r.paid)}' : ''}',
        );
      }
      // A schedule change needs the latest records.
      if (c.connected) await c.syncLatest?.call();
      await c.reload();
      if (changed && scheduled != owed) {
        reject(
          'The unpaid payments add up to ${c.amount(scheduled)}, but you still owe ${c.amount(owed)}. They must match exactly.',
          field: 'total',
        );
      }
      final current = c.snapshot.revision(widget.scheduleId);
      final command = LocalCommand(
        id: newLocalId(),
        owner: c.store.owner,
        expectedVersion: c.snapshot.version,
        kind: 'financeCorrection',
        values: {
          'replace': current.id,
          'replaceVersion': '${current.number}',
          // These are right keeps the rows as they are and only says so.
          'reason': changed
              ? 'Updated payment amounts'
              : amountsConfirmedReason,
          'schedule': lines.join('\n'),
          // One payment has no split (R6); its row's amount is enough.
          if (changed &&
              (current.values['frequency'] ?? '').isNotEmpty &&
              current.values['frequency'] != 'once') ...{
            'splitMode': 'varied',
            'installmentAmount': '',
          },
          // Typed or confirmed: Needs your input won't ask until they change.
          'amountsConfirmed': civilToday(),
        },
      );
      planLocal(c.snapshot, command);
      await c.store.commit(command);
      await c.reload();
      saved = true;
      confirmedOnly = !changed;
    } on LocalRuleException catch (e) {
      if (isSyncBlock(e)) {
        blocked = true;
      } else {
        problem = e.message;
        problemRow = e.field == 'total' ? -1 : int.tryParse(e.field ?? '');
      }
    } on FormatException catch (e) {
      problem = e.message;
    } catch (_) {
      problem = 'The amounts could not be saved. Your entries are kept.';
    }
    if (mounted) {
      setState(() {
        busy = false;
        syncBlocked = blocked;
        errorRow = problemRow;
        errorText = problem;
      });
    }
  }

  @override
  void dispose() {
    for (final f in fields) {
      f.dispose();
    }
    super.dispose();
  }

  String shown(BigInt value) =>
      c.amountsHidden ? 'Amount hidden' : c.amount(value);

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final ink = CraftTheme.of(context);
    final (error, _) = ink.tone(NoticeTone.error);
    final gap = SizedBox(height: CompactForm.fieldGap(context));
    final difference = scheduled - owed;
    final total = errorRow == -1;
    return CompactForm(
      child: SectionPage(
        title: 'Update payment amounts',
        caption: 'Check them against your lender’s statement. Change any payment not paid yet.',
        maxWidth: Space.formMaxWidth,
        child: SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (saved) ...[
                InlineNotice(
                  confirmedOnly
                      ? 'Needs your input won’t ask about these amounts again unless they change.'
                      : 'The payment schedule now uses the new amounts.',
                  title: confirmedOnly ? 'Amounts confirmed' : 'Amounts saved',
                  tone: NoticeTone.success,
                  live: true,
                ),
                SizedBox(height: CompactForm.groupGap(context)),
                FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Done'),
                ),
              ] else ...[
                Text(
                  'Dates and payments already made stay as they are. The unpaid payments must add up to what you still owe.',
                  style: text.bodySmall?.copyWith(color: ink.secondary),
                ),
                if (errorText != null && errorRow == null) ...[
                  gap,
                  InlineNotice(errorText!, tone: NoticeTone.error, live: true),
                ],
                for (var i = 0; i < rows.length; i++) ...[
                  gap,
                  if (paid[i] >= rows[i].amount)
                    ListRow(
                      title: rows[i].id,
                      subtitle: '${civilDay(rows[i].date)} · Paid',
                      trailing: MoneyAmount(shown(rows[i].amount)),
                    )
                  else
                    AmountField(
                      key: ValueKey('amount-$i'),
                      label: '${rows[i].id} · due ${civilDay(rows[i].date)}',
                      controller: fields[i],
                      helper: paid[i] > BigInt.zero
                          ? '${shown(paid[i])} already paid toward this'
                          : null,
                      errorText: errorRow == i ? errorText : null,
                      onChanged: (_) => setState(() => errorRow = null),
                    ),
                ],
                gap,
                StatStrip(
                  key: const ValueKey('amounts-total'),
                  stats: [
                    (label: 'Still owed', value: shown(owed), detail: null),
                    (
                      label: 'Scheduled',
                      value: shown(scheduled),
                      detail: difference == BigInt.zero
                          ? 'Adds up'
                          : difference < BigInt.zero
                          ? '${shown(-difference)} still to assign'
                          : '${shown(difference)} too much',
                    ),
                  ],
                ),
                if (syncBlocked) ...[
                  gap,
                  const InlineNotice(
                    syncBlockedMessage,
                    title: syncBlockedTitle,
                    tone: NoticeTone.warning,
                    live: true,
                  ),
                ],
                if (total && errorText != null) ...[
                  const SizedBox(height: Space.xs),
                  Text(
                    errorText!,
                    style: text.bodySmall?.copyWith(color: error),
                  ),
                ],
                SizedBox(height: CompactForm.groupGap(context)),
                Align(
                  alignment: isDesktop(context)
                      ? AlignmentDirectional.centerEnd
                      : AlignmentDirectional.center,
                  child: SizedBox(
                    width: isDesktop(context) ? null : double.infinity,
                    child: FilledButton(
                      key: const ValueKey('amounts-save'),
                      onPressed: busy ? null : save,
                      // Nothing changed: the one action is saying they're
                      // right (picked 11 December 2026).
                      child: Text(
                        busy
                            ? 'Saving…'
                            : syncBlocked
                            ? 'Sync and save'
                            : edited
                            ? 'Save amounts'
                            : 'These are right',
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Days past due of the oldest overdue payment, debts and credit together.
int oldestDays(DebtsSummary summary, CreditInDebts credit) {
  final credits = [for (final d in credit.overdue) -d.days];
  return [
    summary.oldestOverdueDays,
    ...credits,
  ].fold(0, (a, b) => b > a ? b : a);
}

/// A debt page's ⋯ (0.9, §7: the open menu touched the screen's edge).
/// Flutter keeps a menu that would spill off the right flush with the edge,
/// and it reads its safe area from the app's overlay, not from here. So once
/// it's open, the menu is placed again from its measured width with its right
/// edge one gutter in from the screen's. On Windows `AppMenuAnchor` already
/// lines it up under the button (0.9, 9.7), so this is the phone's.
class _DebtMoreMenu extends StatefulWidget {
  const _DebtMoreMenu({required this.items});
  final List<(String, String, IconData, VoidCallback)> items;
  @override
  State<_DebtMoreMenu> createState() => _DebtMoreMenuState();
}

class _DebtMoreMenuState extends State<_DebtMoreMenu> {
  final _controller = MenuController();
  final _first = GlobalKey();

  /// Set once the open menu is at its measured place, so placing it (which
  /// reports another open) doesn't repeat; the button clears it.
  bool _placed = false;

  void _place() {
    if (!mounted || !_controller.isOpen || _placed) return;
    if (isDesktop(context)) return;
    final item = _first.currentContext?.findRenderObject();
    final anchor = context.findRenderObject();
    if (item is! RenderBox || anchor is! RenderBox) return;
    final media = MediaQuery.of(context);
    final left = anchor.localToGlobal(Offset.zero).dx;
    final want =
        media.size.width - media.padding.right - Space.lg - item.size.width;
    final dx = want - left;
    // Only ever moved in from the right; a menu that fits stays where it is.
    if (dx >= 0) return;
    _placed = true;
    _controller.open(position: Offset(dx, anchor.size.height + Space.xs));
  }

  @override
  Widget build(BuildContext context) => AppMenuAnchor(
    controller: _controller,
    useRootOverlay: true,
    alignmentOffset: const Offset(0, Space.xs),
    reservedPadding: const EdgeInsets.symmetric(
      horizontal: Space.lg,
      vertical: Space.sm,
    ),
    onOpen: () => WidgetsBinding.instance.addPostFrameCallback((_) => _place()),
    // Edit details first, the debt's own actions, then View record.
    menuChildren: [
      for (final (key, label, icon, run) in widget.items) ...[
        if (key == 'debt-view-record') const Divider(height: 1),
        KeyedSubtree(
          key: key == 'debt-edit-details' ? _first : null,
          child: MenuItemButton(
            key: ValueKey(key),
            leadingIcon: Icon(icon),
            onPressed: run,
            child: Text(label),
          ),
        ),
        if (key == 'debt-edit-details') const Divider(height: 1),
      ],
    ],
    builder: (context, controller, _) => AppIconButton(
      key: const ValueKey('debt-more'),
      icon: Icons.more_horiz,
      tooltip: 'More actions',
      onPressed: () {
        if (controller.isOpen) return controller.close();
        _placed = false;
        controller.open();
      },
    ),
  );
}
