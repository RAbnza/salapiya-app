import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../app/app_lock.dart' show AppLock;
import '../app/demo_routes.dart';
import '../app/overview_cards.dart' show civilLabel;
import '../app/overview_data.dart';
import '../app/shell_navigation.dart';
import '../connected/connection_view.dart';
import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../features/finance/contracts/financial_models.dart';
import '../features/finance/presentation/financial_editor.dart';
import '../local/finance_domain.dart';
import '../local/local_finance_controller.dart';
import '../local/local_runtime.dart';
import '../shared/shared_hub.dart' show SharedScope;
import '../shared/shared_pages.dart' show SharedFlows;
import '../prototype/scenarios.dart';
import 'card_pages.dart';
import 'change_months.dart' show offersChangeMonths, openChangeMonths;
import 'debt_reversal.dart'
    show debtDependents, dependentKind, openDebtReversal;
import 'file_access.dart';
import 'file_pages.dart';
import 'debt_cards.dart' show civilDay;
import 'credit_report.dart' show openCreditReport;
import 'finance_screen.dart';
import 'forecast_page.dart';
import 'import_flow.dart';
import 'import_review.dart';
import 'money_cards.dart';
import 'money_dashboard.dart';
import '../life/career_documents.dart'
    show documentDraftName, forgetDocumentDraft, openDocumentDraft;
import '../life/life_forms.dart' show lifeDraftKind, openLifeDraft;
import 'money_data.dart';
import 'money_editor.dart';
import 'money_formulas.dart';
import 'planning_pages.dart';
import 'record_facts.dart';
import 'report_data.dart';

/// What the Money screens read for a real profile. Without a [session], as on
/// a record page opened from another section's list, the records count as
/// fully downloaded.
MoneySource localMoneySource(
  BuildContext context,
  LocalFinancialController c,
  PrototypeSession? session,
) {
  void edit(
    FinancialAction action, {
    String? sourceId,
    Map<String, String>? initial,
  }) => openFinancialEditor(
    context,
    c,
    action,
    sourceId: sourceId,
    initial: initial,
  );
  bool native(LocalRevision r) =>
      nativeFinanceCommands.contains(financeType(r));
  final hasCards = c.snapshot.current.any(
    (r) => financeType(r) == 'creditCard',
  );
  return MoneySource(
    today: civilToday(),
    snapshot: c.snapshot,
    complete: session?.complete ?? true,
    hidden: session?.hideAmounts ?? c.amountsHidden,
    amount:
        session?.amount ??
        (v) => c.amountsHidden ? 'Amount hidden' : c.amount(v),
    categoryName: c.categoryName,
    cards: hasCards ? c.cardLiabilityAndCredit : null,
    waiting: c.connected
        ? (id) => const {
            'pending',
            'accepted',
          }.contains(c.synchronizationStates[id])
        : null,
    pending: session?.pending ?? false,
    pendingCount: session is LocalSession ? session.pendingCount : 0,
    needsReview: session?.needsReview ?? false,
    syncLabel: session?.syncLabel ?? '',
    onReview: session is LocalSession
        ? () => openConnection(context, session.runtime)
        : null,
    draftCount: () async => (await c.store.drafts()).where(isFormDraft).length,
    importDraft: () async {
      final saved = await c.store.draft(ImportFlow.operation);
      return saved == null
          ? null
          : Map<String, String>.from(saved['values'] as Map);
    },
    files: session is LocalSession ? LocalFileAccess(session) : null,
    actions: MoneyActions(
      logExpense: (a) => edit(
        FinancialAction.expense,
        initial: a == null ? null : {'account': a},
      ),
      logIncome: (a) => edit(
        FinancialAction.income,
        initial: a == null ? null : {'account': a},
      ),
      logTransfer: (a) => edit(
        FinancialAction.transfer,
        initial: a == null ? null : {'account': a},
      ),
      addAccount: () => edit(FinancialAction.account),
      addCategory: () => edit(FinancialAction.category),
      checkBalance: (a) =>
          edit(FinancialAction.reconcile, initial: {'account': a}),
      adjustBalance: (a) => edit(
        FinancialAction.reconcile,
        initial: {'account': a, 'mode': 'manual'},
      ),
      archive: (a) => edit(FinancialAction.archive, initial: {'account': a}),
      openAccount: (id) => openDemoPage<void>(
        context,
        AccountDetailView(
          listenable: _listening(c, session),
          source: (context) => localMoneySource(context, c, session),
          accountId: id,
        ),
        'money/account/$id',
        title: c.snapshot.account(id).name,
      ),
      openRecord: (id) => openMoneyRecord(context, c, id, session: session),
      openCategories: () => openDemoPage<void>(
        context,
        CategoriesView(
          listenable: _listening(c, session),
          source: (context) => localMoneySource(context, c, session),
        ),
        'money/categories',
      ),
      openDrafts: () => openDemoPage<void>(
        context,
        SavedDraftsPage(
          controller: c,
          session: session,
          onImport: () =>
              ShellNavigation.read(context)
                  ?.select(AppDestination.money, tab: 'Import'),
          onFiles: () =>
              ShellNavigation.read(context)
                  ?.select(AppDestination.money, tab: 'Files'),
        ),
        'money/drafts',
      ),
      correct: (r) => native(r)
          ? openNativeFinance(
              context,
              c,
              'financeCorrection',
              'Correct this record',
              replacing: r,
            )
          : edit(FinancialAction.correction, sourceId: r.id),
      reverse: (r) => native(r)
          ? openNativeFinance(
              context,
              c,
              'financeReversal',
              'Reverse this record',
              replacing: r,
            )
          : edit(FinancialAction.reversal, sourceId: r.id),
      refund: (r) => edit(FinancialAction.refund, sourceId: r.id),
      adjustToMatch: (r) => edit(FinancialAction.reconcile, sourceId: r.id),
      changeMonths: (r) => openChangeMonths(context, c, r),
      reverseDebt: (r) => openDebtReversal(context, c, r),
      logAgain: (r) {
        final action = logAgainAction(c.snapshot, r);
        if (action == null) return;
        openFinancialEditor(
          context,
          c,
          action,
          initial: logAgainValues(c.snapshot, r),
          again: true,
          lead: 'Filled in from ${civilLabel(r.date)}. The date is today.',
        );
      },
      form:
          (op, title, {initial = const {}, replacing, overrides = const {}}) =>
              openNativeFinance(
                context,
                c,
                replacing != null
                    ? 'financeCorrection'
                    : op == 'payLater'
                    ? 'creditCard'
                    : op,
                title,
                replacing: replacing,
                initial: op == 'payLater'
                    ? {...payLaterInitial, ...initial}
                    : initial,
                overrides: overrides,
              ),
      openItem: (id) => openMoneyItem(
        context,
        snapshot: c.snapshot,
        listenable: _listening(c, session),
        source: (context) => localMoneySource(context, c, session),
        id: id,
        record: (id) => openMoneyRecord(context, c, id, session: session),
      ),
      openForecast: () => openDemoPage<void>(
        context,
        ForecastPage(
          listenable: _listening(c, session),
          source: (context) => localMoneySource(context, c, session),
        ),
        'money/forecast',
        title: 'Cash forecast',
      ),
      openCardDues: () => openDemoPage<void>(
        context,
        CardDuesPage(
          listenable: _listening(c, session),
          source: (context) => localMoneySource(context, c, session),
        ),
        'money/card-dues',
        title: 'Due on your cards',
      ),
      openCreditReport: () => openCreditReport(
        context,
        listenable: _listening(c, session),
        source: (context) => localMoneySource(context, c, session),
      ),
      exportCsv: (from, to, account, category) => _exportCsv(
        context,
        c.snapshot,
        from,
        to,
        account: account,
        category: category,
      ),
      importFile: () => _importFile(context, c, session),
      continueImport: (batch) => _continueImport(context, c, session, batch),
      openImport: (batch) => openDemoPage<void>(
        context,
        ImportDetailView(
          listenable: _listening(c, session),
          source: (context) => localMoneySource(context, c, session),
          id: batch,
        ),
        'money/import/$batch',
        title: 'Import',
      ),
      attachFile: () => openDemoPage<void>(
        context,
        AttachFilePage(
          listenable: _listening(c, session),
          source: (context) => localMoneySource(context, c, session),
        ),
        'money/attach',
        title: 'Attach a file',
      ),
      openFile: (id) => openDemoPage<void>(
        context,
        FileDetailView(
          listenable: _listening(c, session),
          source: (context) => localMoneySource(context, c, session),
          id: id,
        ),
        'money/file/$id',
        title: 'File',
      ),
    ),
  );
}

ImportFlow _importFlow(LocalFinancialController c, PrototypeSession? session) =>
    ImportFlow(
      c,
      session is LocalSession ? session.runtime.connected.syncNow : null,
    );

Future<void> _openReview(
  BuildContext context,
  LocalFinancialController c,
  PrototypeSession? session,
  ImportFlow flow,
) => openDemoPage<void>(
  context,
  ImportReviewPage(
    flow: flow,
    source: (context) => localMoneySource(context, c, session),
  ),
  'money/import-review',
  title: 'Review import',
);

/// Picks a file for a new import. A review under way is replaced only if the
/// user says so; rows already imported stay.
Future<void> _importFile(
  BuildContext context,
  LocalFinancialController c,
  PrototypeSession? session,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final flow = _importFlow(c, session);
  try {
    await flow.restore();
    if (flow.draft.isNotEmpty) {
      if (!context.mounted) return;
      final yes = await showAppDialog<bool>(
        context,
        title: 'Start a new import?',
        body: const Text(
          'This replaces the review you haven’t finished. Rows already imported stay in your records.',
        ),
        primary: const ModalAction('Start a new import', value: true),
        secondary: const ModalAction('Keep this review'),
      );
      if (yes != true) {
        flow.dispose();
        return;
      }
    }
    if (!await flow.pick()) {
      flow.dispose();
      return;
    }
  } catch (e) {
    flow.dispose();
    messenger.showSnackBar(SnackBar(content: Text(importProblem(e))));
    return;
  }
  if (context.mounted) await _openReview(context, c, session, flow);
}

Future<void> _continueImport(
  BuildContext context,
  LocalFinancialController c,
  PrototypeSession? session,
  String? batch,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final flow = _importFlow(c, session);
  try {
    await flow.restore();
    if (batch != null && flow.draft['batch'] != batch) {
      await flow.resume(c.snapshot.revision(batch));
    }
  } catch (e) {
    flow.dispose();
    messenger.showSnackBar(SnackBar(content: Text(importProblem(e))));
    return;
  }
  if (context.mounted) await _openReview(context, c, session, flow);
}

/// Saves a report's postings with the file dialog. The same filters as the
/// screen, and only a real save is called saved.
Future<void> _exportCsv(
  BuildContext context,
  LocalSnapshot s,
  String from,
  String to, {
  String? account,
  String? category,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  void tell(String message) =>
      messenger.showSnackBar(SnackBar(content: Text(message)));
  try {
    final bytes = Uint8List.fromList(
      utf8.encode(
        financialCsv(
          s,
          from,
          addCivilDays(to, 1),
          account: account,
          category: category,
        ),
      ),
    );
    final saved = await AppLock.trip(
      () => FilePicker.saveFile(
        fileName: 'salapiya-report-$from-$to.csv',
        bytes: bytes,
      ),
    );
    tell(saved == null ? 'Export cancelled.' : 'CSV saved.');
  } catch (_) {
    tell('The CSV wasn’t saved. Try again.');
  }
}

/// One item's own page, or the record page for anything without one.
void openMoneyItem(
  BuildContext context, {
  required LocalSnapshot snapshot,
  required Listenable listenable,
  required MoneySource Function(BuildContext context) source,
  required String id,
  required ValueChanged<String> record,
}) {
  final r = snapshot.current
      .where((r) => r.id == id || r.actionId == id)
      .firstOrNull;
  final page = r == null
      ? null
      : switch (financeType(r)) {
          'creditCard' => CardDetailView(
            listenable: listenable,
            source: source,
            id: r.actionId,
          ),
          'statement' => StatementDetailView(
            listenable: listenable,
            source: source,
            id: r.actionId,
          ),
          'installment' => PlanDetailView(
            listenable: listenable,
            source: source,
            id: r.actionId,
          ),
          'budget' || 'budgetSeries' => BudgetDetailView(
            listenable: listenable,
            source: source,
            id: r.actionId,
          ),
          'savingsGoal' => GoalDetailView(
            listenable: listenable,
            source: source,
            id: r.actionId,
          ),
          'recurrence' => RecurringDetailView(
            listenable: listenable,
            source: source,
            id: r.actionId,
          ),
          'financialFile' => FileDetailView(
            listenable: listenable,
            source: source,
            id: r.id,
          ),
          _ => null,
        };
  if (page == null) {
    record(id);
    return;
  }
  openDemoPage<void>(
    context,
    page,
    'money/item/${r!.actionId}',
    title: r.title,
  );
}

Listenable _listening(LocalFinancialController c, PrototypeSession? session) =>
    session == null ? c : Listenable.merge([c, session]);

/// One record's page, for Money and for every other section's lists.
Future<void> openMoneyRecord(
  BuildContext context,
  LocalFinancialController c,
  String id, {
  PrototypeSession? session,
}) => openDemoPage<void>(
  context,
  CurrentRecordView(
    listenable: _listening(c, session),
    source: (context) => localMoneySource(context, c, session),
    id: id,
  ),
  'money/transaction/$id',
  title: _pageTitle(c.snapshot, id),
);

/// The breadcrumb's name for a record: the page's own title, so a reversed
/// one reads as itself, not "Reversal · …" (0.9, 9.7).
String _pageTitle(LocalSnapshot s, String id) {
  final r = s.revision(id);
  if (r.change != 'reverse') return recordTitle(r);
  final before = s.revisions.where((x) => x.id == r.previous).firstOrNull;
  return recordTitle(before ?? r);
}

/// A record's page that moves to the record's new version when it changes
/// while open (Change months, Correct), so it never stays on one that no
/// longer counts. A page opened on an earlier version stays there (0.9,
/// 9.7).
class CurrentRecordView extends StatefulWidget {
  const CurrentRecordView({
    super.key,
    required this.listenable,
    required this.source,
    required this.id,
  });
  final Listenable listenable;
  final MoneySource Function(BuildContext context) source;
  final String id;

  @override
  State<CurrentRecordView> createState() => _CurrentRecordViewState();
}

class _CurrentRecordViewState extends State<CurrentRecordView> {
  late String id = widget.id;

  /// Whether the page opened on the current version.
  bool? follows;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.listenable,
    builder: (context, _) {
      final s = widget.source(context).snapshot;
      final r = s.revisions.where((x) => x.id == id).firstOrNull;
      if (r != null) {
        follows ??= s.current.any((x) => x.id == id);
        if (follows!) id = recordActions(s, r).superseded ?? id;
      }
      return RecordDetailView(
        key: ValueKey(id),
        listenable: widget.listenable,
        source: widget.source,
        id: id,
      );
    },
  );
}

/// One account: what it holds, how that changed and everything on it.
class AccountDetailView extends StatefulWidget {
  const AccountDetailView({
    super.key,
    required this.listenable,
    required this.source,
    required this.accountId,
  });
  final Listenable listenable;
  final MoneySource Function(BuildContext context) source;
  final String accountId;
  @override
  State<AccountDetailView> createState() => _AccountDetailViewState();
}

class _AccountDetailViewState extends State<AccountDetailView> {
  ActivityLayout layout = ActivityLayout.timeline;

  Widget more(MoneySource source) {
    final actions = source.actions, id = widget.accountId;
    final items = [
      (
        'account-log-income',
        'Log income',
        Icons.add_circle_outline,
        () {
          actions.logIncome(id);
        },
      ),
      (
        'account-log-transfer',
        'Log a transfer',
        Icons.swap_horiz,
        () {
          actions.logTransfer(id);
        },
      ),
      (
        'account-check',
        'Check balance',
        Icons.fact_check_outlined,
        () {
          actions.checkBalance(id);
        },
      ),
      (
        'account-adjust',
        'Adjust account balance',
        Icons.tune,
        () {
          actions.adjustBalance(id);
        },
      ),
      (
        'account-archive',
        'Archive account',
        Icons.archive_outlined,
        () {
          actions.archive(id);
        },
      ),
    ];
    return CardMenu(
      key: const ValueKey('account-more'),
      tooltip: 'More actions',
      items: [
        MenuItemButton(
          key: const ValueKey('account-edit-details'),
          leadingIcon: const Icon(Icons.edit_outlined),
          onPressed: () => actions.form(
            'recordDetails',
            formTitles['recordDetails']!,
            initial: detailsInitial(source.snapshot, 'account', id),
          ),
          child: Text(formTitles['recordDetails']!),
        ),
        const Divider(height: 1),
        for (final (key, label, icon, run) in items)
          MenuItemButton(
            key: ValueKey(key),
            leadingIcon: Icon(icon),
            onPressed: run,
            child: Text(label),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.listenable,
    builder: (context, _) {
      final source = widget.source(context);
      final s = source.snapshot, today = source.today, id = widget.accountId;
      final amount = source.amount, hidden = source.hidden;
      final actions = source.actions;
      final a = s.accounts.where((a) => a.id == id).firstOrNull;
      if (a == null) {
        return const SectionPage(
          title: 'Account details',
          child: SurfaceCard(
            child: EmptyState(
              icon: Icons.history,
              title: 'This account is no longer here',
              message: 'Go back to Money to see your accounts.',
            ),
          ),
        );
      }
      final android = !isDesktop(context);
      final balance = s.balance(id, through: today);
      final before = lastMonthEnd(today);
      final month = cashFlow(s, [id], monthStart(today), today);
      final checked = lastChecked(s, id);
      final opening = sumMinor(
        s.current
            .where((r) => r.kind == 'opening')
            .expand((r) => r.postings)
            .where((p) => p.account == id)
            .map((p) => p.amount),
      );
      final all = moneyActivity(
        s,
        source.categoryName,
        waiting: source.waiting,
      ).where((r) => r.accounts.contains(id)).toList();
      final trend = !hidden;
      final overview = BalanceCard(
        key: const ValueKey('account-balance'),
        title: 'Balance',
        caption: a.archived ? 'History kept' : 'Through today',
        accent: true,
        days: balanceByDay(s, [id], addCivilDays(today, -29), today),
        months: balanceByMonth(s, [id], today),
        amount: amount,
        available: source.complete,
        hidden: hidden,
        empty: all.isEmpty,
        lead: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MoneyAmount(
              source.complete ? amount(balance) : null,
              size: MoneySize.tile,
              textAlign: TextAlign.start,
            ),
            if (trend && source.complete) ...[
              const SizedBox(height: Space.xs),
              ChangeLine(
                basisPoints: changeBasisPoints(
                  balance,
                  s.balance(id, through: before),
                ),
                versus: 'since ${civilLabel(before)}',
                meaning: ChangeMeaning.riseIsGood,
              ),
            ],
          ],
        ),
        formulas: accountFormulas(
          amount,
          balance: balance,
          opening: opening,
          moneyIn: month.moneyIn,
          moneyOut: month.moneyOut,
        ),
        stats: [
          (
            label: 'Money in',
            value: amount(month.moneyIn),
            detail: 'This month',
          ),
          (
            label: 'Money out',
            value: amount(month.moneyOut),
            detail: 'This month',
          ),
          (label: 'Opening balance', value: amount(opening), detail: null),
          (
            label: 'Last checked',
            value: checked == null ? 'Not yet' : civilLabel(checked),
            detail: null,
          ),
        ],
      );
      final about = OverviewCard(
        key: const ValueKey('account-about'),
        title: 'About this account',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FactRow('Type', a.kind),
            if (a.institution.isNotEmpty) FactRow('Institution', a.institution),
            FactRow('Balance as of', civilDay(a.cutoff)),
            FactRow('Records', '${all.length}'),
            if (a.notes.isNotEmpty) FactRow('Notes', a.notes),
            const ListEnd(key: ValueKey('account-about-end')),
          ],
        ),
      );
      final from = all.isEmpty ? today : all.last.date;
      final statement = Statement.of(s, all, from, today, account: id);
      final totals = listedTotals(statement.rows, today, account: id);
      void explain(String title) => showFormulas(
        context,
        title: title,
        hidden: hidden,
        unavailable: !source.complete,
        lines: activityFormulas(
          amount,
          moneyIn: totals.moneyIn,
          moneyOut: totals.moneyOut,
          starting: statement.starting,
          closing: statement.closing,
          balances: statement.balances,
        ),
      );
      final list = StatementList(
        key: const ValueKey('account-statement'),
        statement: statement,
        heading: periodHeading(from, today),
        today: today,
        amount: amount,
        hidden: hidden,
        onOpen: actions.openRecord,
      );
      final menu = CardMenu(
        key: const ValueKey('account-activity-menu'),
        tooltip: 'Layout: ${layout.label}',
        icon: Icons.settings_outlined,
        items: [
          for (final l in ActivityLayout.values)
            MenuItemButton(
              key: ValueKey('account-layout-${l.name}'),
              trailingIcon: l == layout ? const Icon(Icons.check) : null,
              onPressed: () => setState(() => layout = l),
              child: Text(l == ActivityLayout.list ? 'Statement' : l.label),
            ),
          const Divider(height: 1),
          MenuItemButton(
            key: const ValueKey('account-open-page'),
            leadingIcon: const Icon(Icons.open_in_full),
            onPressed: () => openDemoPage<void>(
              context,
              StatementPage(title: a.name, list: list),
              'money/statement/$id',
            ),
            child: const Text('Open as a page'),
          ),
        ],
      );
      final activity = layout == ActivityLayout.list
          ? OverviewCard(
              key: const ValueKey('account-statement-card'),
              title: 'Statement',
              corner: menu,
              info: statement.rows.isEmpty ? null : () => explain('Statement'),
              child: list,
            )
          : ActivityListCard(
              key: const ValueKey('account-activity'),
              title: 'Activity',
              caption:
                  '${all.length} ${all.length == 1 ? 'record' : 'records'}',
              corner: menu,
              rows: all,
              today: today,
              amount: amount,
              hidden: hidden,
              onOpen: actions.openRecord,
              account: id,
              info: () => explain('Activity'),
              empty: const EmptyState(
                icon: Icons.receipt_long_outlined,
                title: 'No activity yet',
                message: 'What you log on this account shows here.',
              ),
            );
      final facts = [
        a.kind,
        if (a.institution.isNotEmpty) a.institution,
        'Since ${civilDay(a.cutoff)}',
      ].join(' · ');
      return SectionPage(
        title: a.name,
        caption: facts,
        status: a.archived
            ? const StatusPill('Archived', icon: Icons.archive_outlined)
            : balance.isNegative
            ? const StatusPill(
                'Below zero',
                icon: Icons.error_outline,
                tone: PillTone.warning,
              )
            : null,
        actions: [
          if (!a.archived) ...[
            CompactForm(
              child: AppButton(
                'Log expense',
                key: const ValueKey('account-log-expense'),
                icon: Icons.add,
                onPressed: () => actions.logExpense(id),
              ),
            ),
            more(source),
          ],
        ],
        child: DashboardGrid(
          key: ValueKey(('account-grid', id)),
          cards: android
              ? null
              : [(overview, 8, 12), (about, 4, 12), (activity, 12, 12)],
          // A phone folds About into Details, last (F16, picked 24
          // November).
          stacked: [
            overview,
            activity,
            android
                ? FoldCard(
                    key: const ValueKey('account-details'),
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

/// One record: what it did, what it is, and every version of it.
class RecordDetailView extends StatelessWidget {
  const RecordDetailView({
    super.key,
    required this.listenable,
    required this.source,
    required this.id,
  });
  final Listenable listenable;
  final MoneySource Function(BuildContext context) source;
  final String id;

  Widget more(
    MoneySource source,
    LocalRevision r,
    RecordActions can, {
    bool again = false,
    bool months = false,
  }) {
    final actions = source.actions;
    return CardMenu(
      key: const ValueKey('record-more'),
      tooltip: 'More actions',
      items: [
        if (again)
          MenuItemButton(
            key: const ValueKey('record-log-again'),
            leadingIcon: const Icon(Icons.replay),
            onPressed: () => actions.logAgain!(r),
            child: const Text('Log again'),
          ),
        if (months)
          MenuItemButton(
            key: const ValueKey('record-change-months-menu'),
            leadingIcon: const Icon(Icons.date_range_outlined),
            onPressed: () => actions.changeMonths!(r),
            child: const Text('Change months'),
          ),
        if (can.correct && can.refund)
          MenuItemButton(
            key: const ValueKey('record-refund'),
            leadingIcon: const Icon(Icons.undo),
            onPressed: () => actions.refund(r),
            child: const Text('Log a refund'),
          ),
        if (can.correct && can.reverse)
          MenuItemButton(
            key: const ValueKey('record-reverse'),
            leadingIcon: const Icon(Icons.remove_circle_outline),
            onPressed: can.blocked == null ? () => actions.reverse(r) : null,
            child: const Text('Reverse transaction'),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: listenable,
    builder: (context, _) {
      final source = this.source(context);
      final s = source.snapshot, today = source.today;
      final amount = source.amount, hidden = source.hidden;
      final actions = source.actions;
      final r = s.revisions.where((r) => r.id == id).firstOrNull;
      if (r == null) {
        return const SectionPage(
          title: 'Record',
          child: SurfaceCard(
            child: EmptyState(
              icon: Icons.history,
              title: 'This record is no longer here',
              message: 'Go back to see the others.',
            ),
          ),
        );
      }
      final android = !isDesktop(context);
      final versions = s.revisions
          .where((x) => x.actionId == r.actionId)
          .toList();
      final reversed = r.change == 'reverse';
      final effect = reversed
          ? versions.where((x) => x.id == r.previous).firstOrNull ?? r
          : r;
      // A pay-later account's records aren't a card's (9.7).
      final laterIds = payLaterIds(s);
      final onLater = laterIds.contains(effect.values['card']);
      final row = moneyActivity(
        s,
        source.categoryName,
      ).where((x) => x.record.id == r.id).firstOrNull;
      final can = recordActions(s, r);
      // Log again (0.8, S1), from the latest version only.
      final again =
          actions.logAgain != null &&
          s.current.contains(r) &&
          logAgainAction(s, r) != null;
      // Change months (R20): its own action, open while the purchase's
      // interest and fees keep Correct and Reverse off.
      final months = actions.changeMonths != null && offersChangeMonths(s, r);
      final check = financeType(r) == 'reconcile';
      final state = check ? balanceCheckState(s, r) : null;
      final effects = recordEffects(s, effect, source.categoryName);
      final accounts = {
        for (final p in effect.postings)
          if (p.account != null)
            s.accounts.where((a) => a.id == p.account).firstOrNull?.name ??
                'Account',
        if (check)
          s.accounts
                  .where((a) => a.id == r.values['account'])
                  .firstOrNull
                  ?.name ??
              'Account',
      }.join(' → ');
      final waiting = source.waiting?.call(r.id) ?? false;
      final later = r.date.compareTo(today) > 0;

      final shown = row == null
          ? amount(r.amount)
          : row.shown(amount, hidden: hidden);
      final what = OverviewCard(
        key: const ValueKey('record-effect'),
        title: 'What this did',
        accent: true,
        // A balance check's difference is worked out (14.5); other records'
        // effects are their own postings.
        info: check
            ? () => showFormulas(
                context,
                title: 'What this did',
                hidden: hidden,
                lines: [
                  checkFormula(
                    amount,
                    actual: signedPhp(r.values['amount']!),
                    calculated: BigInt.parse(r.values['calculated']!),
                    difference: r.amount,
                  ),
                ],
              )
            : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MoneyAmount(
              shown,
              size: MoneySize.tile,
              textAlign: TextAlign.start,
            ),
            const SizedBox(height: Space.sm),
            if (check) ...[
              _Effect('Actual balance', amount(signedPhp(r.values['amount']!))),
              _Effect(
                'Balance in Salapiya',
                amount(BigInt.parse(r.values['calculated']!)),
                detail: 'At the time of this check',
              ),
              _Effect('Difference', amount(r.amount)),
            ] else if (reversed)
              const _Words(
                'This no longer counts. Its effect was removed from the dates it happened.',
              )
            else ...[
              for (final e in effects)
                _Effect(
                  e.label,
                  e.signed
                      ? signedAmount(e.amount, amount, hidden: hidden)
                      : amount(e.amount),
                  detail: e.detail,
                ),
              if (effects.isEmpty) const _Words('No money moved.'),
            ],
            if (later)
              const _Words(
                'Dated after today, so it isn’t in your balance yet.',
              ),
          ],
        ),
      );
      String? value(String key) => (effect.values[key] ?? '').trim().isEmpty
          ? null
          : effect.values[key]!.trim();
      final own = recordFacts(s, effect, amount, source.categoryName);
      final facts = <(String, String?)>[
        ('Type', moneyLabel(r, payLater: onLater)),
        ('Date', civilDay(r.date)),
        if (accounts.isNotEmpty) ('Account', accounts),
        if (row != null && row.categoryLabel.isNotEmpty)
          ('Category', row.categoryLabel),
        ('Merchant', value('merchant')),
        ('Received from', value('sender')),
        ('Income source', value('sourceLabel')),
        if (value('incomeClass') != null && effect.kind == 'income')
          (
            'Type of income',
            switch (value('incomeClass')) {
              'earned' => 'Earned',
              'gift' => 'Gift',
              'reward' => 'Reward',
              _ => 'Other',
            },
          ),
        ('Reference', value('reference')),
        ('Notes', value('notes')),
        if (check) ('Status', state!.label),
        ...own,
        (
          'Saved',
          waiting
              ? 'On this device, waiting to sync'
              : source.waiting == null
              ? 'On this device'
              : 'Synced',
        ),
      ];
      final about = OverviewCard(
        key: const ValueKey('record-about'),
        title: 'About this record',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (label, text) in facts)
              if (text != null) FactRow(label, text),
          ],
        ),
      );

      final versionIds = versions.map((v) => v.id).toSet();
      final related = <String, LocalRevision>{
        for (final x in s.revisions)
          if (x.source != null &&
              versionIds.contains(x.source) &&
              financeType(x) != 'financialFile')
            x.actionId: x,
      };
      final files = [
        for (final f in s.revisions)
          if (financeType(f) == 'financialFile' &&
              versionIds.contains(f.values['sourceRevision']))
            f,
      ];
      String versionLabel(LocalRevision v) => switch (v.change) {
        'reverse' => 'Version ${v.number} · Reversed',
        'replace' => 'Version ${v.number} · Corrected',
        _ => 'Version ${v.number} · Logged',
      };
      final detail = <String, String>{
        for (final e in effect.values.entries)
          if (!const {
                'financeContract',
                'financeType',
                'acknowledge',
              }.contains(e.key) &&
              e.value.isNotEmpty)
            e.key
                .replaceAllMapped(
                  RegExp(r'([a-z])([A-Z])'),
                  (m) => '${m[1]} ${m[2].toString().toLowerCase()}',
                )
                .replaceAll('_', ' '): hidden
                ? 'Hidden'
                : e.value,
      };
      // A debt's, card's or account's label changes sit with its versions.
      final labelKind =
          recordDetailKinds[financeType(effect)] ??
          (effect.kind == 'opening' ? 'account' : null);
      final labelChanges = labelKind == null
          ? const <DetailChange>[]
          : detailChanges(s, labelKind, effect.actionId);
      final history = OverviewCard(
        key: const ValueKey('record-history'),
        title: 'Edit history',
        caption: 'Earlier versions stay here',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListGroup(
              children: [
                // Label changes, newest first, with what each one was.
                for (final change in labelChanges) detailChangeRow(change),
                for (final v in versions.reversed)
                  AdaptiveRow(
                    key: ValueKey('version-${v.id}'),
                    title: versionLabel(v),
                    subtitle: [
                      civilDay(v.date),
                      if ((v.values['reason'] ?? '').isNotEmpty)
                        v.values['reason']!,
                    ].join(' · '),
                    trailing: MoneyAmount(amount(v.amount)),
                    onTap: v.id == id ? null : () => actions.openRecord(v.id),
                  ),
                for (final x in related.values)
                  AdaptiveRow(
                    key: ValueKey('evidence-${x.id}'),
                    title: recordTitle(x),
                    subtitle:
                        '${moneyLabel(x, payLater: laterIds.contains(x.values['card']))} · ${civilDay(x.date)}',
                    trailing: MoneyAmount(amount(x.amount)),
                    onTap: () => actions.openRecord(x.id),
                  ),
                for (final f in files)
                  AdaptiveRow(
                    key: ValueKey('attachment-${f.id}'),
                    leading: Icons.attach_file,
                    title: f.title,
                    subtitle: 'Attachment',
                    onTap: () => actions.openItem(f.id),
                  ),
              ],
            ),
            const SizedBox(height: Space.sm),
            FormMoreDetails(
              label: 'View details',
              children: [
                FactRow('Record', r.id),
                FactRow('Original', r.actionId),
                if (own.isEmpty &&
                    nativeFinanceCommands.contains(financeType(r)))
                  for (final e in detail.entries) FactRow(e.key, e.value),
              ],
            ),
          ],
        ),
      );
      Widget? notice;
      if (can.shared) {
        final hub = SharedScope.maybeOf(context);
        notice = InlineNotice(
          'This record is linked to Groups, so it’s changed there.',
          action: hub == null
              ? null
              : AppButton.secondary(
                  'Open in Groups',
                  key: const ValueKey('record-open-shared'),
                  onPressed: () =>
                      SharedFlows(hub).openLinked(context, r.values),
                ),
        );
      } else if (can.superseded != null) {
        notice = InlineNotice(
          'This is an earlier version. It no longer counts.',
          action: AppButton.secondary(
            'See the current version',
            onPressed: () => actions.openRecord(can.superseded!),
          ),
        );
      } else if (can.reverseWithDependents) {
        // A debt added by mistake (0.9, §8): what names it, by name, and
        // one way to reverse them all, each before what it depends on.
        final dependents = debtDependents(s, r);
        final n = dependents.length;
        notice = InlineNotice(
          key: const ValueKey('record-dependents'),
          'Reversing it also reverses ${n == 1 ? 'this record' : 'these $n records'}. '
          'It changes your records only; no money moves.',
          title: 'Other records depend on this one',
          tone: NoticeTone.error,
          action: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final d in dependents)
                Padding(
                  key: ValueKey('record-dependent-${d.id}'),
                  padding: const EdgeInsets.only(bottom: Space.xxs),
                  child: Text(
                    [
                      dependentKind(d),
                      civilLabel(d.date),
                      if (financeType(d) != 'debtSchedule' &&
                          d.amount != BigInt.zero)
                        hidden ? 'Amount hidden' : amount(d.amount),
                    ].join(' · '),
                  ),
                ),
              if (actions.reverseDebt != null) ...[
                const SizedBox(height: Space.sm),
                AppButton(
                  'Reverse this debt and ${n == 1 ? '1 record' : '$n records'}',
                  key: const ValueKey('record-reverse-all'),
                  variant: AppButtonVariant.destructive,
                  icon: Icons.undo,
                  onPressed: () => actions.reverseDebt!(r),
                ),
              ],
            ],
          ),
        );
      } else if (can.blocked != null) {
        notice = InlineNotice(can.blocked!);
      }
      final Widget? pill = reversed
          ? const StatusPill('Reversed', icon: Icons.undo)
          : !s.current.contains(r)
          ? const StatusPill('Earlier version', icon: Icons.history)
          : r.change == 'replace'
          ? const StatusPill('Corrected', icon: Icons.edit_outlined)
          : waiting
          ? const StatusPill(
              'Waiting to sync',
              icon: Icons.cloud_upload_outlined,
              tone: PillTone.information,
            )
          : null;
      return SectionPage(
        title: recordTitle(effect),
        caption: [
          moneyLabel(r, payLater: onLater),
          civilDay(r.date),
          if (accounts.isNotEmpty) accounts,
        ].join(' · '),
        status: pill,
        actions: [
          if (can.adjust)
            CompactForm(
              child: AppButton(
                'Adjust balance to match',
                key: const ValueKey('record-adjust'),
                onPressed: () => actions.adjustToMatch(r),
              ),
            ),
          if (can.checkAgain)
            CompactForm(
              child: AppButton(
                'Check balance',
                key: const ValueKey('record-check'),
                onPressed: () => actions.checkBalance(r.values['account']!),
              ),
            ),
          if (can.correct) ...[
            CompactForm(
              child: AppButton(
                nativeFinanceCommands.contains(financeType(r))
                    ? 'Correct this record'
                    : 'Correct transaction',
                key: const ValueKey('record-correct'),
                icon: Icons.edit_outlined,
                disabledReason: can.blocked,
                onPressed: can.blocked == null
                    ? () => actions.correct(r)
                    : null,
              ),
            ),
          ],
          if (months)
            CompactForm(
              child: AppButton(
                'Change months',
                key: const ValueKey('record-change-months'),
                icon: Icons.date_range_outlined,
                variant: can.correct
                    ? AppButtonVariant.secondary
                    : AppButtonVariant.primary,
                onPressed: () => actions.changeMonths!(r),
              ),
            ),
          if (can.correct && (can.refund || can.reverse) || again || months)
            more(source, r, can, again: again, months: months),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (notice != null) ...[
              notice,
              SizedBox(height: Space.cardGapOf(context)),
            ],
            DashboardGrid(
              key: ValueKey(('record-grid', id)),
              cards: android
                  ? null
                  : [(what, 8, 12), (about, 4, 12), (history, 12, 12)],
              stacked: [what, about, history],
            ),
          ],
        ),
      );
    },
  );
}

class _Effect extends StatelessWidget {
  const _Effect(this.label, this.value, {this.detail});
  final String label, value;
  final String? detail;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.xs),
      child: LabelAmount(
        label: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: text.bodyMedium),
            if (detail != null)
              Text(
                detail!,
                style: text.bodySmall?.copyWith(color: c.secondary),
              ),
          ],
        ),
        amount: MoneyAmount(value),
      ),
    );
  }
}

class _Words extends StatelessWidget {
  const _Words(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Space.xs),
    child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
  );
}

/// One details change as a row of Edit history: no amount, because none
/// changed.
Widget detailChangeRow(DetailChange change) => AdaptiveRow(
  key: ValueKey('details-${change.id}'),
  leading: Icons.edit_outlined,
  title: 'Details changed',
  subtitle: change.line,
);

/// A category's label changes: it has no record page to show them on.
class DetailHistoryPage extends StatelessWidget {
  const DetailHistoryPage({
    super.key,
    required this.name,
    required this.changes,
  });
  final String name;
  final List<DetailChange> changes;
  @override
  Widget build(BuildContext context) => SectionPage(
    title: 'Edit history',
    caption: name,
    child: OverviewCard(
      key: const ValueKey('detail-history'),
      title: 'Edit history',
      caption: 'Earlier names stay here',
      child: changes.isEmpty
          ? const EmptyState(
              icon: Icons.history,
              title: 'No changes yet',
              message: 'A changed name shows here with the one before it.',
            )
          : ListGroup(children: [for (final c in changes) detailChangeRow(c)]),
    ),
  );
}

/// Every category, with Add category.
class CategoriesView extends StatelessWidget {
  const CategoriesView({
    super.key,
    required this.listenable,
    required this.source,
  });
  final Listenable listenable;
  final MoneySource Function(BuildContext context) source;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: listenable,
    builder: (context, _) {
      final source = this.source(context);
      final categories = source.snapshot.categories;
      Widget group(String title, String kind) => OverviewCard(
        title: title,
        child: ListGroup(
          children: [
            for (final c in categories.where((c) => c.kind == kind))
              AdaptiveRow(
                key: ValueKey('category-${c.id}'),
                title: c.name,
                trailing: CardMenu(
                  key: ValueKey('category-more-${c.id}'),
                  tooltip: 'More actions for ${c.name}',
                  items: [
                    MenuItemButton(
                      key: ValueKey('category-edit-details-${c.id}'),
                      leadingIcon: const Icon(Icons.edit_outlined),
                      onPressed: () => source.actions.form(
                        'recordDetails',
                        formTitles['recordDetails']!,
                        initial: detailsInitial(
                          source.snapshot,
                          'category',
                          c.id,
                        ),
                      ),
                      child: Text(formTitles['recordDetails']!),
                    ),
                    const Divider(height: 1),
                    // A category has no record page, so its history is here.
                    MenuItemButton(
                      key: ValueKey('category-history-${c.id}'),
                      leadingIcon: const Icon(Icons.history),
                      onPressed: () => openDemoPage<void>(
                        context,
                        DetailHistoryPage(
                          name: c.name,
                          changes: detailChanges(
                            source.snapshot,
                            'category',
                            c.id,
                          ),
                        ),
                        'money/category-history',
                        title: 'Edit history',
                      ),
                      child: const Text('Edit history'),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
      final android = !isDesktop(context);
      final spending = group('Spending', 'expense');
      final income = group('Income', 'income');
      return SectionPage(
        title: 'Categories',
        caption: '${categories.length} categories',
        actions: [
          CompactForm(
            child: AppButton(
              'Add category',
              key: const ValueKey('category-add'),
              icon: Icons.add,
              onPressed: source.actions.addCategory,
            ),
          ),
        ],
        child: DashboardGrid(
          key: const ValueKey('categories-grid'),
          cards: android ? null : [(spending, 6, 12), (income, 6, 12)],
          stacked: [spending, income],
        ),
      );
    },
  );
}

/// One saved draft: what it is, and how to reopen it.
class _Draft {
  _Draft(this.operation, this.values);
  final String operation;
  final Map<String, String> values;

  List<String> get parts => operation.split(':');
  bool get native => parts.first == 'finance';
  bool get import => parts.first == 'cash-import';
  bool get files => parts.first == 'files';
  bool get life => parts.first == 'life';
  bool get document => parts.first == 'life-document';
  FinancialAction? get action =>
      FinancialAction.values.where((a) => a.name == parts.first).firstOrNull;

  String get title => life
      ? lifeDraftKind(operation, values).title
      : document
      ? 'Attach a document'
      : import
      ? 'Imported history'
      : files
      ? 'Attach a file'
      : native
      ? switch (parts[1]) {
          'debtPayment' => 'Log a debt payment',
          'debtImport' => 'Add a debt',
          'borrowing' => 'Log a new loan',
          'debtPayoff' => 'Log an early payoff',
          'debtAdjustment' => 'Log a lender charge or waiver',
          'debtClassification' => 'Break down a payment',
          'debtSchedule' => 'Set schedule',
          'financeCorrection' => 'Correct this record',
          'financeReversal' => 'Reverse this record',
          final op => formTitles[op] ?? 'Finish this draft',
        }
      : action == null
      ? 'Finish this draft'
      : MoneyEditor.titleFor(action!, parts.length > 2 ? parts[2] : null);

  /// What the user typed, to tell drafts apart.
  String get subtitle {
    final name =
        (values['name'] ??
                values['title'] ??
                values['position'] ??
                documentDraftName(values) ??
                '')
            .trim();
    return name.isEmpty ? 'Not in your records yet' : name;
  }
}

/// Whether a stored draft is an unfinished form. A shared purchase's row isn't
/// one: it's the link between a bill and the user's own purchase, and nothing
/// opens it.
bool isFormDraft(Map<String, dynamic> row) =>
    !(row['operation'] as String).startsWith('shared-purchase:');

/// Unfinished entries, encrypted on this device. Each opens its form; none
/// of them is in the user's records.
class SavedDraftsPage extends StatefulWidget {
  const SavedDraftsPage({
    super.key,
    required this.controller,
    this.onImport,
    this.onFiles,
    this.session,
  });
  final LocalFinancialController controller;

  /// Opens Life's drafts.
  final PrototypeSession? session;

  /// Import and Files keep their own drafts; these go there.
  final VoidCallback? onImport, onFiles;
  @override
  State<SavedDraftsPage> createState() => _SavedDraftsPageState();
}

class _SavedDraftsPageState extends State<SavedDraftsPage> {
  LocalFinancialController get c => widget.controller;
  late Future<List<_Draft>> drafts = load();

  Future<List<_Draft>> load() async => [
    for (final row in (await c.store.drafts()).where(isFormDraft))
      _Draft(
        row['operation'] as String,
        Map<String, String>.from(
          jsonDecode(row['values_json'] as String) as Map,
        ),
      ),
  ];

  void reload() => setState(() {
    drafts = load();
  });

  Future<void> open(_Draft d) async {
    if (d.import) {
      widget.onImport?.call();
      return;
    }
    if (d.files) {
      widget.onFiles?.call();
      return;
    }
    final session = widget.session;
    if (d.document) {
      final opened =
          session != null &&
          await openDocumentDraft(context, session, d.values);
      if (!opened && mounted) await cantOpen(d);
      if (mounted) reload();
      return;
    }
    if (d.life || d.action == null && !d.native) {
      final opened =
          d.life &&
          session != null &&
          await openLifeDraft(context, session, d.operation, d.values);
      if (!opened && mounted) await cantOpen(d);
      if (mounted) reload();
      return;
    }
    if (d.native) {
      final replacing = d.parts[2];
      await openNativeFinance(
        context,
        c,
        d.parts[1],
        d.title,
        replacing: replacing.isEmpty ? null : c.snapshot.revision(replacing),
        draft: d.operation,
      );
    } else {
      await openFinancialEditor(
        context,
        c,
        d.action!,
        sourceId: d.parts.length > 1 && d.parts[1].isNotEmpty
            ? d.parts[1]
            : null,
        initial: d.parts.length > 2 ? {'mode': d.parts[2]} : null,
      );
    }
    if (mounted) reload();
  }

  /// A draft whose form can't open: its record went, or the form has moved.
  /// It says so, rather than a tap doing nothing.
  Future<void> cantOpen(_Draft d) async {
    final yes = await showAppDialog<bool>(
      context,
      title: 'This draft can’t open here',
      body: const Text(
        'What it was for may have changed or gone. It isn’t in your records, so discarding it changes nothing else.',
      ),
      primary: const ModalAction(
        'Discard draft',
        value: true,
        destructive: true,
      ),
      secondary: const ModalAction.cancel(label: 'Keep draft'),
    );
    if (yes != true) return;
    await drop(d);
    if (mounted) reload();
  }

  /// A half-attached document's encrypted file goes with its draft.
  Future<void> drop(_Draft d) async {
    if (d.document) await forgetDocumentDraft(widget.session, d.operation);
    await c.discardDraft(d.operation);
  }

  Future<void> discard(_Draft d) async {
    final yes = await showAppDialog<bool>(
      context,
      title: 'Discard this draft?',
      body: const Text('It isn’t in your records, so nothing else changes.'),
      primary: const ModalAction(
        'Discard draft',
        value: true,
        destructive: true,
      ),
    );
    if (yes != true) return;
    await drop(d);
    if (mounted) reload();
  }

  @override
  Widget build(BuildContext context) => SectionPage(
    title: 'Saved drafts',
    caption: 'Encrypted on this device. Not in your records yet.',
    child: SurfaceCard(
      child: FutureBuilder(
        future: drafts,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const EmptyState(
              icon: Icons.error_outline,
              title: 'Drafts couldn’t be read',
              message: 'Reopen your profile and try again.',
            );
          }
          if (!snapshot.hasData) return const LinearProgressIndicator();
          final rows = snapshot.data!;
          if (rows.isEmpty) {
            return const EmptyState(
              icon: Icons.drafts_outlined,
              title: 'No saved drafts',
              message: 'Unfinished entries stay here until you finish them.',
            );
          }
          return ListGroup(
            children: [
              for (final d in rows)
                Row(
                  children: [
                    Expanded(
                      child: AdaptiveRow(
                        key: ValueKey('draft-${d.operation}'),
                        title: d.title,
                        subtitle: d.subtitle,
                        onTap:
                            (d.import && widget.onImport == null) ||
                                (d.files && widget.onFiles == null)
                            ? null
                            : () => unawaited(open(d)),
                      ),
                    ),
                    AppIconButton(
                      icon: Icons.delete_outline,
                      tooltip: 'Discard draft',
                      variant: AppIconButtonVariant.destructive,
                      onPressed: () => unawaited(discard(d)),
                    ),
                  ],
                ),
            ],
          );
        },
      ),
    ),
  );
}
