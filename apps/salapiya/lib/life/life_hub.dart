import 'package:flutter/material.dart';

import '../app/demo_routes.dart';
import '../app/tour_sample.dart' show TourSample, sampleLifeSource;
import '../app/shell_navigation.dart' show ShellNavigation;
import '../shared/group_tools.dart' show groupTasksOnCalendar;
import '../shared/shared_hub.dart' show SharedScope;
import '../app/overview_data.dart';
import '../features/life/application/life_controller.dart'
    show AgendaItem, LifeKind;
import '../features/life/presentation/life_screen.dart';
import '../finance/debt_data.dart';
import '../finance/debt_screen.dart' show localDebtsSource;
import '../finance/money_details.dart' show localMoneySource;
import '../local/finance_domain.dart';
import '../local/local_runtime.dart';
import '../local/local_store.dart';
import '../prototype/scenarios.dart';
import 'life_controller.dart';
import 'life_data.dart';
import 'life_demo.dart';
import 'life_domain.dart';
import 'life_forms.dart';
import 'life_pages_detail.dart';
import 'career_documents.dart' show LocalLifeDocuments;
import 'groceries_source.dart'
    show groceriesInUse, groceriesOf, groceriesOnCalendar;
import 'groceries_tab.dart' show openGroceryList;
import 'meals_source.dart' show mealsInUse, mealsOf, mealsOnCalendar;
import 'meals_tab.dart' show openMealPlan;
import 'career_forms.dart';
import 'career_pages.dart';
import 'progress_forms.dart';
import 'progress_pages.dart';
import 'device_reminders.dart' show reminderModules;
import 'life_reviews.dart';
import 'reminder_data.dart';
import 'reminder_page.dart' show ReminderSummary;
import 'reminders_tab.dart' show ReminderCenter;
import 'tasks_tab.dart' show openLifeTask;
import 'life_settings.dart';

/// What Life is showing, kept outside the section's screen: the shell keys
/// that screen on its tab, so anything held there is lost on every tab change.
class LifeHub extends ChangeNotifier {
  LifeHub(this.session);
  final PrototypeSession session;

  String? _selected, _month;

  /// Agenda instead of the month.
  bool agenda = false;

  /// One module on the Calendar, or 'All'.
  String show = 'All';
  String query = '';

  /// The Tasks list's filter and search.
  TaskFilter taskFilter = TaskFilter.active;
  String taskQuery = '';

  /// Learning's and Books' lists: each keeps its own filter and search.
  final _progressFilters = <LifeType, ProgressFilter>{};
  final _progressQueries = <LifeType, String>{};
  ProgressFilter progressFilter(LifeType type) =>
      _progressFilters[type] ?? ProgressFilter.active;
  String progressQuery(LifeType type) => _progressQueries[type] ?? '';

  /// Career's list: its filter, a stage, and the search.
  ApplicationFilter careerFilter = ApplicationFilter.active;
  String? careerStage;
  String careerQuery = '';

  /// What went wrong with a one-tap action.
  String? problem;

  /// Goes to a Life tab; the shell sets this.
  ValueChanged<String>? openTab;

  /// Opens a Settings tab, such as Notifications; the shell sets this.
  ValueChanged<String>? openSettings;

  /// Opens a Profile tab (Connection, where refused list changes are
  /// checked); the shell sets it.
  ValueChanged<String>? openProfile;

  /// The day on show.
  String selected(String today) => _selected ?? today;

  /// The first day of the month on show.
  String month(String today) => _month ?? monthStart(selected(today));

  void select(String date) {
    _selected = date;
    _month = monthStart(date);
    notifyListeners();
  }

  void moveMonth(String today, int by) {
    final m = DateTime.parse(month(today));
    final next = DateTime.utc(m.year, m.month + by);
    _month = next.toIso8601String().substring(0, 10);
    notifyListeners();
  }

  void setAgenda(bool value) {
    agenda = value;
    notifyListeners();
  }

  void setShow(String module) {
    show = module;
    notifyListeners();
  }

  void setQuery(String words) {
    query = words;
    notifyListeners();
  }

  void setTaskFilter(TaskFilter filter) {
    taskFilter = filter;
    notifyListeners();
  }

  void setTaskQuery(String words) {
    taskQuery = words;
    notifyListeners();
  }

  void setCareerFilter(ApplicationFilter filter) {
    careerFilter = filter;
    notifyListeners();
  }

  void setCareerStage(String? stage) {
    careerStage = stage;
    notifyListeners();
  }

  void setCareerQuery(String words) {
    careerQuery = words;
    notifyListeners();
  }

  void setProgressFilter(LifeType type, ProgressFilter filter) {
    _progressFilters[type] = filter;
    notifyListeners();
  }

  void setProgressQuery(LifeType type, String words) {
    _progressQueries[type] = words;
    notifyListeners();
  }

  /// Something outside the hub changed what its screens show.
  void touch() => notifyListeners();

  void setProblem(String? message) {
    problem = message;
    notifyListeners();
  }

  /// What Life shows on this device: the same value on both builds.
  Map<String, dynamic> _demoView = {
    'tabs': {
      for (final tab in const ['Tasks', 'Learning', 'Books', 'Career'])
        tab: true,
    },
    'calendar': {for (final module in reminderModules) module: true},
    'timezone': 'Asia/Manila',
  };
  Map<String, dynamic> get view {
    final life = session.life;
    return life is DurableLifeController ? life.viewPreferences : _demoView;
  }

  Future<void> saveView(Map<String, dynamic> next) async {
    final life = session.life;
    if (life is DurableLifeController) {
      await life.saveViewPreferences(next);
    } else {
      validateLifeView(next);
      _demoView = next;
    }
    notifyListeners();
  }

  bool tabShown(String tab) => (view['tabs'] as Map)[tab] != false;

  /// The Life tabs that hold records. They show whatever the switches say:
  /// nothing with records is hidden (What to show). The demo's sample
  /// doesn't count, so its switches hide freely.
  Set<String> get tabsInUse {
    final life = session.life;
    if (life is! DurableLifeController) return const {};
    return {
      if (groceriesInUse(session)) 'Groceries',
      if (mealsInUse(session)) 'Meals',
      for (final r in life.records.values)
        switch (r.type) {
          LifeType.task => 'Tasks',
          LifeType.learning => 'Learning',
          LifeType.book => 'Books',
          LifeType.personal => 'Calendar',
          LifeType.application ||
          LifeType.careerEvent ||
          LifeType.document => 'Career',
        },
    };
  }

  bool calendarShown(String module) =>
      (view['calendar'] as Map)[module] != false;

  late final demoReminders = DemoReminders(this);

  DemoLifeWriter? _writer;
  DemoLifeWriter demoWriter(DemoLife life, String today) {
    if (_writer?.today != today || !identical(_writer?.life, life)) {
      _writer = DemoLifeWriter(life, today);
    }
    return _writer!;
  }
}

final _hubs = Expando<LifeHub>();

/// The session's hub: the shell, the Overview and notifications all land on
/// the same day.
LifeHub lifeHubOf(PrototypeSession session) =>
    _hubs[session] ??= LifeHub(session);

/// What Life reads on this build, or a section tour's sample while it
/// shows (1.0, milestone 4).
LifeSource lifeSource(BuildContext context, PrototypeSession session) =>
    TourSample.on
    ? sampleLifeSource(session)
    : session is LocalSession
    ? localLifeSource(context, session)
    : demoLifeSource(context, session);

/// Edits that couldn't be saved.
void openLifeChecks(BuildContext context, PrototypeSession session) =>
    openDemoPage<void>(
      context,
      LifeChecksPage(
        listenable: session,
        source: (context) => lifeSource(context, session),
      ),
      'life/checks',
      title: 'Changes to check',
    );

/// A debt's page from its schedule's id, or the record if no debt has it.
void openDebtDue(DebtsSource debts, String schedule) {
  final debt = overviewDebtProgress(
    debts.snapshot,
    debts.today,
  ).where((d) => d.due.schedule?.id == schedule).firstOrNull;
  debt == null
      ? debts.actions.openRecord(schedule)
      : debts.actions.openDebt(debt);
}

/// A dated item's reminder, on its page.
Widget lifeReminderControls(PrototypeSession session, AgendaItem item) =>
    ReminderSummary(session: session, item: item);

/// Reminders, on Settings › Notifications; or as a page outside the shell.
void openLifeReminders(BuildContext context, PrototypeSession session) {
  final open = lifeHubOf(session).openSettings;
  if (open != null) {
    open('Notifications');
    return;
  }
  openDemoPage<void>(
    context,
    ReminderCenter(session: session),
    'life/reminders',
  );
}

/// Saves through the real rules and the encrypted store.
class LocalLifeWriter implements LifeWriter {
  LocalLifeWriter(this.c);
  final DurableLifeController c;
  LocalStore get store => c.store;

  @override
  bool get demo => false;
  @override
  String get today => civilToday();
  @override
  String get timezone => c.displayTimezone;
  @override
  LifeRecord? record(String? id) => c.records[id];
  @override
  Future<Map<String, String>?> draft(String operation) async =>
      (await store.draft(operation))?['values'] as Map<String, String>?;
  @override
  Future<void> saveDraft(
    String operation,
    String command,
    Map<String, String> values,
  ) => store.saveDraft(operation, command, values);
  @override
  Future<void> discardDraft(String operation) => store.discardDraft(operation);
  @override
  LifeCommand eventCommand(Map<String, String> v, {String? old}) =>
      c.eventCommand(v, old: old);
  @override
  Future<void> saveEvent(Map<String, String> v, {String? old}) async =>
      c.saveEvent(v, old: c.events.where((e) => e.id == old).firstOrNull);
  @override
  Future<void> change(
    String id,
    int version,
    Map<String, String> fields,
    String reason,
  ) => c.change(id, version, fields, reason);
  @override
  LifeCommand taskCommand(Map<String, String> v, {String? old}) =>
      c.taskCommand(v, old: old);
  @override
  Future<void> saveTask(Map<String, String> v, {String? old}) async =>
      c.saveEntry(
        LifeKind.task,
        v,
        old: c.entries.where((e) => e.id == old).firstOrNull,
      );
  @override
  LifeCommand entryCommand(
    LifeType type,
    Map<String, String> v, {
    String? old,
  }) => c.entryCommand(type, v, old: old);
  @override
  Future<void> saveEntry(
    LifeType type,
    Map<String, String> v, {
    String? old,
  }) async => c.saveEntry(
    LifeKind.values.byName(type.name),
    v,
    old: c.entries.where((e) => e.id == old).firstOrNull,
  );
  @override
  LifeCommand applicationCommand(Map<String, String> v, {String? old}) =>
      c.applicationCommand(v, old: old);
  @override
  Future<void> saveApplication(Map<String, String> v, {String? old}) async =>
      c.saveApplication(
        v,
        old: c.applications.where((a) => a.id == old).firstOrNull,
      );
  @override
  bool duplicateApplication(Map<String, String> v) =>
      lifeIsDuplicate(c.records, v);
  @override
  LifeCommand stepCommand(
    Map<String, String> v,
    String application, {
    String? old,
  }) => c.stepCommand(v, application, old: old);
  @override
  Future<void> saveStep(
    Map<String, String> v,
    String application, {
    String? old,
  }) async {
    final a = c.applications.firstWhere((a) => a.id == application);
    await c.saveCareerEvent(
      a,
      v,
      old: a.events.where((e) => e.id == old).firstOrNull,
    );
  }

  @override
  LifeCommand progressCommand(Map<String, String> v, String id) =>
      c.progressCommand(v, id);
  @override
  Future<void> saveProgress(Map<String, String> v, String id) =>
      c.saveProgress(v, id);
  @override
  Future<void> useEdit(LifeCommand command, String original) async {
    await store.commitLife(command);
    // After a lost answer it may already be closed; a decision never changes.
    if (c.intents.any((i) => i['id'] == original && i['resolved_at'] != null)) {
      return;
    }
    await store.resolveLifeReview(original, command.id);
    await c.reload();
  }

  @override
  Future<void> keepCurrent(String original) async {
    await store.resolveLifeReview(original, null);
    await c.reload();
  }

  @override
  String savedLine(String command) =>
      c.intents.any(
        (i) =>
            i['id'] == command && ['pending', 'accepted'].contains(i['state']),
      )
      ? 'Saved on this device. It’s waiting to sync.'
      : 'Saved on this device.';
  @override
  Future<List<(String, LifeCommand)>> history(String id) =>
      store.lifeRecordHistory(id);
}

LifeSource localLifeSource(BuildContext context, LocalSession session) {
  final c = session.life as DurableLifeController;
  final finance = session.localFinance;
  return LifeSource(
    today: civilToday(),
    now: tzTime(DateTime.now().toUtc(), c.displayTimezone).$2,
    timezone: c.displayTimezone,
    complete: session.complete,
    lifeComplete: c.initialComplete,
    hidden: session.hideAmounts,
    amount: session.amount,
    records: c.records,
    log: c.log,
    snapshot: finance.snapshot,
    writer: LocalLifeWriter(c),
    visible: (module) => module == 'Groceries'
        ? groceriesOnCalendar(session)
        : module == 'Meals'
        ? mealsOnCalendar(session)
        : module == 'Group tasks'
        ? groupTasksOnCalendar(session)
        : c.calendarVisible(module),
    groceries: groceriesOf(session).lists,
    meals: mealsOnCalendar(session)
        ? (from, through) =>
              mealsOf(session).calendarRows(from, through, civilToday())
        : noMealRows,
    groupTasks: (from, through) => [
      for (final d in session.groupTasks.dues)
        if (d.due.compareTo(from) >= 0 && d.due.compareTo(through) <= 0)
          LifeRow.groupTask(
            id: 'group-task:${d.id}',
            group: d.groupId,
            title: '${d.title} · ${d.group}',
            date: d.due,
            today: civilToday(),
          ),
    ],
    waiting: session.pendingCount,
    error: c.error,
    reviews: lifeReviewRows(c.intents, c.records),
    restoring: c.intents
        .where((i) => i['resolved_at'] == null && i['state'] == 'restored')
        .length,
    reminders: c.device == null ? null : LocalReminders(c, session.finance),
    documents: LocalLifeDocuments.of(session),
    actions: LifeActions(
      addEvent: () => openEventForm(context, session),
      addTask: () => openTaskForm(context, session),
      editEvent: (id) => openEventForm(context, session, id: id),
      openEvent: (id) => openLifeEvent(context, session, id),
      editTask: (id) => openTaskForm(context, session, id: id),
      openTask: (id) => openLifeTask(context, session, id),
      addEntry: (type) => openEntryForm(context, session, type),
      openEntry: (id) => openLifeEntry(context, session, id),
      editEntry: (id) =>
          openEntryForm(context, session, c.records[id]!.type, id: id),
      logProgress: (id) => openProgressForm(context, session, id),
      addApplication: () => openApplicationForm(context, session),
      openApplication: (id) => openLifeApplication(context, session, id),
      editApplication: (id) => openApplicationForm(context, session, id: id),
      changeStage: (id) =>
          openStageForm(context, session, id, StageChange.stage),
      recordOutcome: (id) =>
          openStageForm(context, session, id, StageChange.outcome),
      reopenApplication: (id) =>
          openStageForm(context, session, id, StageChange.reopen),
      addStep: (id) => openStepForm(context, session, id),
      openStep: (id) => openCareerStep(context, session, id),
      editStep: (application, id) =>
          openStepForm(context, session, application, id: id),
      openRow: (row) => openLifeRow(context, session, row),
      openItem: (item) => openLifeSource(context, session, item),
      openList: (page, title) =>
          openDemoPage<void>(context, page, 'life/list', title: title),
      reminders: () => openLifeReminders(context, session),
      preferences: () => openDemoPage<void>(
        context,
        LifeSettings(session: session),
        'life/settings',
      ),
      reminderFor: (item) => lifeReminderControls(session, item),
    ),
  );
}

/// A row's own page: an event's, a debt's, a statement's, or a recurring
/// item's. It never opens another copy of the section.
void openLifeRow(BuildContext context, LocalSession session, LifeRow row) =>
    switch (row.module) {
      'Personal' => openLifeEvent(context, session, row.sourceId),
      'Tasks' => openLifeTask(context, session, row.sourceId),
      'Learning' || 'Books' => openLifeEntry(context, session, row.sourceId),
      'Career' => openCareerItem(context, session, row.id, row.sourceId),
      'Debts' => openDebtDue(
        localDebtsSource(context, session.localFinance, session),
        row.sourceId,
      ),
      'Groceries' => openGroceryList(context, session, row.sourceId),
      'Meals' => openMealPlan(context, session, row.sourceId),
      'Group tasks' => () {
        SharedScope.maybeOf(context)?.choose(row.sourceId);
        ShellNavigation.read(context)
            ?.select(AppDestination.shared, tab: 'Tasks');
      }(),
      'Cards' || 'Recurring' => localMoneySource(
        context,
        session.localFinance,
        session,
      ).actions.openItem(row.sourceId),
      _ => openLifeSource(context, session, row.item),
    };
