import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../design_system/kit/tour_gate.dart' show TourRefusal;
import '../finance/debt_data.dart';
import '../finance/money_data.dart';
import '../finance/money_demo.dart' show DemoFiles;
import '../life/groceries_source.dart'
    show GroceriesSource, MemoryGroceries, groceriesOnCalendar;
import '../life/life_controller.dart' show DurableLifeController, tzTime;
import '../life/life_data.dart';
import '../life/life_demo.dart'
    show
        DemoDocuments,
        DemoLife,
        DemoLifeWriter,
        DemoReminders,
        demoLife,
        demoReminderItems;
import '../life/life_domain.dart' show LifeCommand, LifeType;
import '../life/life_hub.dart' show lifeHubOf;
import '../life/meals_source.dart'
    show MealsSource, mealsOnCalendar, seedMealsSample;
import '../local/finance_domain.dart';
import '../prototype/fixtures.dart' show DemoMoney;
import '../prototype/scenarios.dart';
import '../shared/group_files.dart' show AttachmentStore;
import '../shared/group_tools.dart' show GroupToolsSource, MemoryGroupTools;
import '../shared/shared_data.dart' show SharedSource;
import '../shared/shared_demo.dart'
    show
        DemoSharedWriter,
        demoActor,
        demoAttachments,
        demoGroupTools,
        demoHouseholdId,
        demoSharedGroups,
        demoSharedReviews;
import '../shared/shared_domain.dart' show SharedGroup, SharedJson;
import 'overview_dashboard.dart' show OverviewSource;
import 'overview_demo.dart' show demoOverviewSnapshot;

/// The sample a section tour shows (1.0): while it's on, every section reads
/// the demo build's sample profile instead of the profile's own records, so
/// every card has something in it: Money, Debts, the Overview and History
/// since milestone 3, Groups and Life since milestone 4. It lives in memory
/// for the tour alone: never saved, never part of a profile, and every
/// action it offers does nothing (the tour blocks taps anyway).
/// docs/DESIGN_SYSTEM.md §5 "Guided tour" has the rules.
class TourSample {
  TourSample._();

  static final _on = ValueNotifier<bool>(false);

  /// Changes as the sample comes and goes, so the screens redraw.
  static ValueListenable<bool> get listenable => _on;

  /// Whether the screens show the sample now.
  static bool get on => _on.value;

  /// Whether [session]'s amounts are hidden in a section: never on the
  /// sample, which is made up (1.0, milestone 5). For widgets that read the
  /// session themselves; the profile's own records keep `hideAmounts`.
  static bool hides(PrototypeSession session) => session.hideAmounts && !on;

  /// An amount as a section shows it, by [hides].
  static String amount(PrototypeSession session, BigInt value) =>
      on ? DemoMoney.format(value) : session.amount(value);

  static void show() => _on.value = true;
  static void hide() => _on.value = false;

  /// Loads what the sample reads asynchronously (Groceries, Meals and the
  /// sample group's tools), before a tour turns the write gate on.
  static Future<void> prepare() async {
    final today = civilToday();
    final life = _lifeSample(today);
    if (!life.groceries.ready) await life.groceries.load();
    await life.seed();
    for (final g in _sharedSample(today).groups) {
      final tools = sampleGroupTools(g.id);
      if (!tools.ready) await tools.load();
    }
  }
}

final _cache = <String, LocalSnapshot>{};

/// The sample profile for [today], built once a day in memory through the
/// real rules. Always the sample itself, never the demo build's own book.
LocalSnapshot tourSampleSnapshot(String today) {
  if (_cache.length > 1) _cache.removeWhere((k, _) => k != today);
  return _cache.putIfAbsent(today, () => demoOverviewSnapshot(today).labelled);
}

String Function(String?) _categoryName(LocalSnapshot s) =>
    (id) =>
        s.categories.where((c) => c.id == id).firstOrNull?.name ??
        'No category';

/// What the sample owes on cards and the card credit it holds, as
/// `LocalFinancialController.cardLiabilityAndCredit` splits them; null with
/// no cards.
(BigInt, BigInt)? _cards(LocalSnapshot s, String today) {
  final cards = s.current.where((r) => financeType(r) == 'creditCard');
  if (cards.isEmpty) return null;
  var owed = BigInt.zero, credit = BigInt.zero;
  for (final card in cards) {
    final balance = -financeBalance(
      s,
      'card_liability',
      'card',
      card.actionId,
      through: today,
    );
    if (balance > BigInt.zero) {
      owed += balance;
    } else {
      credit -= balance;
    }
  }
  return (owed, credit);
}

void _none([Object? _, Object? _]) {}
Future<void> _later([Object? _]) async {}

/// Money's actions on the sample: each does nothing.
final _moneyActions = MoneyActions(
  logExpense: _none,
  logIncome: _none,
  logTransfer: _none,
  addAccount: _none,
  addCategory: _none,
  checkBalance: _none,
  adjustBalance: _none,
  archive: _none,
  openAccount: _none,
  openRecord: _none,
  openCategories: _none,
  openDrafts: _none,
  correct: _none,
  reverse: _none,
  refund: _none,
  adjustToMatch: _none,
  form: (_, _, {initial = const {}, replacing, overrides = const {}}) {},
  openItem: _none,
  openForecast: _none,
  openCardDues: _none,
  openCreditReport: _none,
  exportCsv: (_, _, _, _) {},
  importFile: _later,
  continueImport: _later,
  openImport: _later,
  attachFile: _later,
  openFile: _later,
);

/// Money on the sample: complete, nothing waiting or to review. Its amounts
/// show even with Hide amounts on, since they're made up (milestone 5).
MoneySource sampleMoneySource(PrototypeSession session) {
  final today = civilToday();
  final s = tourSampleSnapshot(today);
  return MoneySource(
    today: today,
    snapshot: s,
    complete: true,
    hidden: false,
    amount: DemoMoney.format,
    categoryName: _categoryName(s),
    cards: _cards(s, today),
    files: DemoFiles(s, _none),
    actions: _moneyActions,
  );
}

/// Debts on the sample, as [sampleMoneySource].
DebtsSource sampleDebtsSource(PrototypeSession session) {
  final today = civilToday();
  return DebtsSource(
    today: today,
    snapshot: tourSampleSnapshot(today),
    complete: true,
    hidden: false,
    amount: DemoMoney.format,
    actions: const DebtActions(
      logPayment: _none,
      addDebt: _none,
      newLoan: _none,
      schedule: _none,
      updateAmounts: _none,
      breakDown: _none,
      lenderCharge: _none,
      earlyPayoff: _none,
      editDetails: _none,
      openDebt: _none,
      openRecord: _none,
    ),
  );
}

/// The Overview on the sample, as [sampleMoneySource]; its Recent rows are
/// the sample's latest records.
OverviewSource sampleOverviewSource(PrototypeSession session) {
  final today = civilToday();
  final s = tourSampleSnapshot(today);
  final name = _categoryName(s);
  // Newest first by date, then by when it was logged.
  final recent = [
    for (final r in s.current.reversed)
      if (const ['expense', 'income', 'transfer'].contains(r.kind) &&
          r.date.compareTo(today) <= 0)
        r,
  ]..sort((a, b) => b.date.compareTo(a.date));
  return OverviewSource(
    today: today,
    accepted: s,
    current: s,
    complete: true,
    hidden: false,
    available: sumMinor(s.accounts.map((a) => s.balance(a.id, through: today))),
    amount: DemoMoney.format,
    categoryName: name,
    cards: _cards(s, today),
    openRecord: _none,
    openItem: _none,
    activityCount: moneyActivity(
      s,
      name,
    ).where((r) => r.date.compareTo(today) <= 0).length,
    recent: [
      for (final r in recent.take(10))
        (
          icon: r.kind == 'income'
              ? Icons.south_west
              : r.kind == 'transfer'
              ? Icons.swap_horiz
              : Icons.north_east,
          title: r.title,
          date: r.date,
          category: r.kind == 'transfer'
              ? 'Transfer'
              : name(
                  r.postings
                      .where((p) => p.category != null)
                      .firstOrNull
                      ?.category,
                ),
          amount: DemoMoney.format(r.amount),
          onTap: _none,
        ),
    ],
  );
}

// Groups' sample (milestone 4): the demo's groups over the sample's own
// records, connected and complete, with nothing waiting, no drafts and a
// writer that saves nothing. The groups, their tools and their files are
// built once a day.

typedef _Shared = ({
  String today,
  List<SharedGroup> groups,
  List<LocalRevision> current,
  List<SharedJson> reviews,
  String? Function(String id) accountName,
});

_Shared? _shared;

_Shared _sharedSample(String today) {
  final had = _shared;
  if (had != null && had.today == today) return had;
  final s = tourSampleSnapshot(today);
  final current = [
    for (final r in s.current)
      if (r.values.containsKey('sharedGroup')) r,
  ];
  for (final t in _tools.values) {
    t.dispose();
  }
  _tools.clear();
  return _shared = (
    today: today,
    groups: demoSharedGroups(today),
    current: current,
    reviews: demoSharedReviews(today, current),
    accountName: (id) => s.accounts.where((a) => a.id == id).firstOrNull?.name,
  );
}

/// Groups on the sample: the Household, a trip, an archived reunion, a group
/// I left and a new one, as the demo build has them.
SharedSource sampleSharedSource(PrototypeSession session) {
  final today = civilToday();
  final s = _sharedSample(today);
  return SharedSource(
    today: today,
    groups: s.groups,
    current: s.current,
    reviews: s.reviews,
    accountName: s.accountName,
    loaded: true,
    connected: true,
    online: true,
    complete: true,
    hidden: false,
    amount: DemoMoney.format,
    writer: const DemoSharedWriter(),
    profileName: session.profile.name,
    actor: demoActor,
    demo: true,
  );
}

/// The group a Groups tour opens on: the Household, with all five tools.
SharedGroup? sampleGroup(SharedSource source) =>
    source.groups.where((g) => g.id == demoHouseholdId).firstOrNull;

/// Whether [groupId] is one of the sample's groups.
bool isSampleGroup(String groupId) =>
    TourSample.on &&
    _sharedSample(civilToday()).groups.any((g) => g.id == groupId);

final _tools = <String, MemoryGroupTools>{};

/// A sample group's lists, tasks, notes, plans and polls, in memory.
GroupToolsSource sampleGroupTools(String groupId) {
  _sharedSample(civilToday());
  return _tools[groupId] ??= demoGroupTools(groupId, civilToday());
}

/// The sample groups' files, in memory: nothing goes to the network.
final AttachmentStore sampleGroupFiles = demoAttachments();

// Life's sample (milestone 4): the demo's tasks, events, learning, books,
// applications and reminders, its groceries and meals, over the sample's own
// money dues. Its actions do nothing and its writer refuses every change.

class _LifeSample {
  _LifeSample(this.today)
    : life = demoLife(today),
      groceries = MemoryGroceries.sample(today) {
    meals = MealsSource(groceries);
  }
  final String today;
  final DemoLife life;
  final MemoryGroceries groceries;
  late final MealsSource meals;

  /// Seeds Meals once. A flag, not a kept Future: a Future answers in the
  /// zone it was made in, which a widget test's next test no longer runs.
  bool _seeded = false;
  Future<void> seed() async {
    if (_seeded) return;
    await seedMealsSample(meals, today);
    if (!meals.ready) await meals.load();
    _seeded = true;
  }

  late final writer = _SampleLifeWriter(life, today);

  void dispose() {
    meals.dispose();
    groceries.dispose();
  }
}

_LifeSample? _life;

_LifeSample _lifeSample(String today) {
  final had = _life;
  if (had != null && had.today == today) return had;
  had?.dispose();
  return _life = _LifeSample(today);
}

/// Groceries on the sample, while it shows.
GroceriesSource get sampleGroceries => _lifeSample(civilToday()).groceries;

/// Meals on the sample, while it shows.
MealsSource get sampleMeals => _lifeSample(civilToday()).meals;

/// Reminders on the sample, kept per hub: a few states, nothing delivered.
final _reminders = Expando<DemoReminders>();

/// Life on the sample: the profile's own calendar choices and timezone,
/// with Hide amounts and the amount format.
LifeSource sampleLifeSource(PrototypeSession session) {
  final today = civilToday();
  final sample = _lifeSample(today);
  final snapshot = tourSampleSnapshot(today);
  final hub = lifeHubOf(session);
  final real = session.life;
  final timezone = real is DurableLifeController
      ? real.displayTimezone
      : hub.view['timezone'] as String;
  return LifeSource(
    today: today,
    now: tzTime(DateTime.now().toUtc(), timezone).$2,
    timezone: timezone,
    complete: true,
    hidden: false,
    amount: DemoMoney.format,
    records: sample.life.records,
    log: sample.life.log,
    snapshot: snapshot,
    writer: sample.writer,
    visible: (module) => module == 'Groceries'
        ? groceriesOnCalendar(session)
        : module == 'Meals'
        ? mealsOnCalendar(session)
        : module == 'Group tasks'
        ? false
        : real is DurableLifeController
        ? real.calendarVisible(module)
        : hub.calendarShown(module),
    groceries: sample.groceries.lists,
    meals: mealsOnCalendar(session)
        ? (from, through) => sample.meals.calendarRows(from, through, today)
        : noMealRows,
    reminders: (_reminders[hub] ??= DemoReminders(hub))
      ..items = demoReminderItems(sample.life, snapshot, today),
    documents: const DemoDocuments(),
    actions: _lifeActions,
  );
}

final _lifeActions = LifeActions(
  addEvent: _none,
  addTask: _none,
  editEvent: _none,
  openEvent: _none,
  editTask: _none,
  openTask: _none,
  addEntry: _none,
  openEntry: _none,
  editEntry: _none,
  logProgress: _none,
  addApplication: _none,
  openApplication: _none,
  editApplication: _none,
  changeStage: _none,
  recordOutcome: _none,
  reopenApplication: _none,
  addStep: _none,
  openStep: _none,
  editStep: _none,
  openRow: _none,
  openItem: _none,
  openList: _none,
  reminders: _none,
  preferences: _none,
  reminderFor: (_) => const SizedBox.shrink(),
);

/// The demo's writer, with every save refused: the sample never changes.
class _SampleLifeWriter extends DemoLifeWriter {
  _SampleLifeWriter(super.life, super.today);

  static const _what = 'the tour’s sample';
  Never _refuse() => throw const TourRefusal(_what);

  @override
  Future<void> saveDraft(String o, String c, Map<String, String> v) async =>
      _refuse();
  @override
  Future<void> discardDraft(String operation) async => _refuse();
  @override
  Future<void> saveEvent(Map<String, String> v, {String? old}) async =>
      _refuse();
  @override
  Future<void> saveTask(Map<String, String> v, {String? old}) async =>
      _refuse();
  @override
  Future<void> saveEntry(
    LifeType type,
    Map<String, String> v, {
    String? old,
  }) async => _refuse();
  @override
  Future<void> saveApplication(Map<String, String> v, {String? old}) async =>
      _refuse();
  @override
  Future<void> saveStep(
    Map<String, String> v,
    String application, {
    String? old,
  }) async => _refuse();
  @override
  Future<void> saveProgress(Map<String, String> v, String id) async =>
      _refuse();
  @override
  Future<void> useEdit(LifeCommand command, String original) async => _refuse();
  @override
  Future<void> keepCurrent(String original) async => _refuse();
  @override
  Future<void> change(
    String id,
    int version,
    Map<String, String> fields,
    String reason,
  ) async => _refuse();
}
