import 'package:flutter/foundation.dart';

import 'fixtures.dart';
import '../design_system/kit/tour_gate.dart';
import '../features/finance/application/financial_controller.dart';
import '../features/planning/application/planning_controller.dart';
import '../features/life/application/life_controller.dart';
import '../features/profile/application/profile_controller.dart';

enum AppDestination {
  overview('Overview'),
  money('Money'),
  debts('Debts'),
  shared('Groups'),
  life('Life'),

  /// What I did, on both platforms (0.8, R11). Its tab is the chip.
  history('History');

  const AppDestination(this.label);
  final String label;
}

enum OverviewScenario {
  local('Populated local-only'),
  current('Connected · current'),
  waiting('Waiting for synchronization'),
  pending('Pending financial effect'),
  incomplete('Incomplete initial download'),
  empty('Empty / first use'),
  review('Activity requiring review');

  const OverviewScenario(this.label);
  final String label;
}

/// One memory-only scenario controller; no persistence or network adapters.
/// Coverage, transport and receipt state stay separate from display scenarios.
class PrototypeSession extends ChangeNotifier implements TourMarks {
  PrototypeSession({
    FinancialController? financial,
    LifeController? lifeController,
    this.production = false,
  }) : finance = financial ?? FinancialController() {
    if (lifeController != null) {
      life.dispose();
      life = lifeController;
    }
    if (production) {
      planning.reset(empty: true);
      life.reset(empty: true);
      scenario = OverviewScenario.local;
    }
    finance.privacyHidden ??= () => hideAmounts;
    finance.addListener(notifyListeners);
    planning.addListener(notifyListeners);
    life.addListener(notifyListeners);
    profile.addListener(notifyListeners);
  }
  final bool production;
  FinancialController finance;
  late PlanningController planning = PlanningController(finance);
  LifeController life = LifeController();
  final profile = ProfileController();
  final List<
    (
      FinancialController,
      PlanningController,
      LifeController,
      OverviewScenario,
      String,
    )
  >
  recoveryCopies = [];
  void replaceProfile({required bool empty, required String name}) {
    finance.removeListener(notifyListeners);
    planning.removeListener(notifyListeners);
    life.removeListener(notifyListeners);
    recoveryCopies.add((finance, planning, life, scenario, profile.name));
    finance = FinancialController()..reset(empty: empty);
    planning = PlanningController(finance)..reset(empty: empty);
    life = LifeController()..reset(empty: empty);
    finance.privacyHidden ??= () => hideAmounts;
    finance.addListener(notifyListeners);
    planning.addListener(notifyListeners);
    life.addListener(notifyListeners);
    scenario = empty ? OverviewScenario.empty : OverviewScenario.local;
    profile.name = name;
    profile.generation++;
    profile.profileId = 'demo-profile-${profile.generation}';
    profile.changed();
    notifyListeners();
  }

  void recoverPreviousProfile() {
    if (recoveryCopies.isEmpty) return;
    finance.removeListener(notifyListeners);
    planning.removeListener(notifyListeners);
    life.removeListener(notifyListeners);
    finance.dispose();
    planning.dispose();
    life.dispose();
    final old = recoveryCopies.removeLast();
    finance = old.$1;
    planning = old.$2;
    life = old.$3;
    scenario = old.$4;
    profile.name = old.$5;
    finance.privacyHidden ??= () => hideAmounts;
    finance.addListener(notifyListeners);
    planning.addListener(notifyListeners);
    life.addListener(notifyListeners);
    profile.generation++;
    profile.connection = 'Local recovery demo';
    profile.identity = 'Not connected';
    profile.changed();
    notifyListeners();
  }

  @override
  void dispose() {
    finance.removeListener(notifyListeners);
    planning.removeListener(notifyListeners);
    planning.dispose();
    life.removeListener(notifyListeners);
    life.dispose();
    finance.dispose();
    profile.removeListener(notifyListeners);
    profile.dispose();
    for (final old in recoveryCopies) {
      old.$1.dispose();
      old.$2.dispose();
      old.$3.dispose();
    }
    super.dispose();
  }

  OverviewScenario scenario = OverviewScenario.local;
  bool hideAmounts = false;

  /// The group Shared Expenses opens on, when there are several.
  String? sharedDefaultGroup;

  /// Payments confirmed for me by someone else that I've opened, so the bell
  /// stops showing them. The newest 200.
  Set<String> sharedSeenOnBehalf = {};

  /// Refused group changes dismissed on this device (Simpler groups): they
  /// stay on record and never send again, but stop being listed and counted
  /// as needing review here. The newest 500.
  Set<String> sharedDismissed = {};

  /// Getting started on the Overview: `open` from the moment a profile is
  /// created in a build that has it, then `dismissed` or `done`. Null on a
  /// profile from before, which sees the card only while it has no account.
  String? started;

  /// Getting started's third step, "Add what you owe", was skipped.
  bool startedSkip = false;

  /// The guided tours this profile has seen (1.0): finished or skipped.
  /// In memory in the demo; a real profile keeps them in its preferences.
  Set<String> toursSeen = {};

  @override
  bool tourSeen(String tour) => toursSeen.contains(tour);

  @override
  void markTourSeen(String tour) {
    if (!toursSeen.add(tour)) return;
    notifyListeners();
  }

  /// A profile made a moment ago on this device (1.0): the shell asks
  /// "Want a quick look around?" once. In memory only, so a restored or
  /// downloaded profile, whose preferences came with it, is never asked.
  bool offerTour = false;

  /// Create profile has finished, Connect to Google included.
  void askAboutTour() {
    if (offerTour) return;
    offerTour = true;
    notifyListeners();
  }

  /// What to show: the Money tabs and topics turned on (`Planning`, `Cards`,
  /// `Reports`, `Import`, `Files`, `debts`, `groups`). Null when nothing was
  /// ever chosen, as on a profile from before this, and then everything
  /// shows.
  Set<String>? show;

  /// Calendar sources turned off that 0.7 can't hold in `life:view`
  /// (`groceries`; Meals' later). Empty means every one shows.
  Set<String> calendarOff = {};

  void setCalendarOff(Set<String> value) {
    calendarOff = value;
    notifyListeners();
  }

  /// The open grocery list Next trip shows, picked on Windows. Null, or a
  /// list that's done, archived or gone, means the nearest-dated open list.
  String? groceryNext;

  void setGroceryNext(String? id) {
    groceryNext = id;
    notifyListeners();
  }

  void setStarted(String? value, {bool? skip}) {
    started = value;
    startedSkip = skip ?? startedSkip;
    notifyListeners();
  }

  void setShow(Set<String> value) {
    show = value;
    notifyListeners();
  }

  bool get empty =>
      scenario == OverviewScenario.empty && finance.accounts.isEmpty;
  bool get complete => scenario != OverviewScenario.incomplete;
  bool get local => scenario == OverviewScenario.local || empty;
  bool get pending => scenario == OverviewScenario.pending;
  bool get needsReview => scenario == OverviewScenario.review;
  DemoReceipt get receipt => DemoReceipt.awaiting;
  BigInt? get accepted => !complete
      ? null
      : empty
      ? BigInt.zero
      : finance.liquid;
  BigInt? get projected => pending ? finance.liquid - DemoMoney.expense : null;
  String get syncLabel => switch (scenario) {
    OverviewScenario.local || OverviewScenario.empty => 'Local only',
    OverviewScenario.current => 'Synced · 21 Oct, 09:00',
    OverviewScenario.waiting => 'Waiting for connection',
    OverviewScenario.pending => '1 effect awaiting acceptance',
    OverviewScenario.incomplete => 'Initial download · incomplete',
    OverviewScenario.review => 'Review needed · 1 private effect',
  };
  String get coverage => !complete
      ? 'Money summary not ready — history is still downloading.'
      : empty
      ? 'No accounts yet. Complete empty local profile.'
      : production
      ? '${finance.accounts.length} local accounts · complete committed local history · PHP · Asia/Manila.'
      : local
      ? '${finance.accounts.length} local accounts · complete through 21 Oct 2026, 09:00.'
      : '${finance.accounts.length} accepted accounts · snapshot at 21 Oct 2026, 09:00. Pending effects excluded.';

  String amount(BigInt value) =>
      hideAmounts ? 'Amount hidden' : DemoMoney.format(value);
  void select(OverviewScenario value) {
    if (value == OverviewScenario.empty || scenario == OverviewScenario.empty) {
      finance.reset(empty: value == OverviewScenario.empty);
      planning.reset(empty: value == OverviewScenario.empty);
      life.reset(empty: value == OverviewScenario.empty);
    }
    scenario = value;
    finance.available = value != OverviewScenario.incomplete;
    notifyListeners();
  }

  /// The demo build's book changed (16.7): screens read it again.
  void demoChanged() => notifyListeners();

  void togglePrivacy() {
    hideAmounts = !hideAmounts;
    notifyListeners();
  }

  void reset() {
    finance.reset();
    planning.reset();
    life.reset();
    profile.reset();
    for (final old in recoveryCopies) {
      old.$1.dispose();
      old.$2.dispose();
      old.$3.dispose();
    }
    recoveryCopies.clear();
    scenario = OverviewScenario.local;
    hideAmounts = false;
    notifyListeners();
  }
}

/// Source-linked read-only examples. Dates are fixed civil scenario dates.
enum PreviewSource {
  accounts(
    AppDestination.money,
    'Accounts',
    'Your liquid money',
    'Cash wallet, Everyday bank and Mobile wallet. Only complete accepted balances contribute to Money Today.',
  ),
  activity(
    AppDestination.money,
    'Activity',
    'Your money activity',
    'Synthetic accepted history for the demo week. Recording and corrections are not available yet.',
  ),
  cards(
    AppDestination.money,
    'Cards',
    'Card obligations',
    'Card liability is separate from liquid accounts. Available credit is not cash; paying a card does not count purchase spending twice.',
  ),
  planning(
    AppDestination.money,
    'Planning',
    'Plan with context',
    'Recurring bills, budgets, savings goals and forecasts. Expected obligations do not post expenses; reservations do not create extra assets.',
  ),
  reports(
    AppDestination.money,
    'Reports',
    'Understand the whole picture',
    'Reports must disclose source coverage, freshness and pending inclusion. An incomplete download cannot produce a complete financial report.',
  ),
  electricity(
    AppDestination.money,
    'Electricity bill',
    'Electricity · 25 Oct',
    'Expected bill, not an actual expense. No payment or account movement has been recorded by this preview.',
  ),
  debt(
    AppDestination.debts,
    'Debt commitment',
    'Debt payment · 28 Oct',
    'Contractual amount expected. This is not a payment record or payoff quote. Principal, interest and fees require source evidence.',
  ),
  debtHistory(
    AppDestination.debts,
    'Payment history',
    'Evidence stays with each payment',
    'Payment evidence, allocation and correction history are not available in this preview yet. No liability is cleared by viewing this page.',
  ),
  group(
    AppDestination.shared,
    'Demo household',
    'Dinner with Tala and Nico',
    'Independent dinner example: Amihan paid for dinner; three equal shares. Group positions do not grant access to anyone else’s private accounts.',
  ),
  settlement(
    AppDestination.shared,
    'Recipient confirmation',
    'Tala’s reported payment',
    'Independent settlement example: awaiting Amihan’s receipt confirmation. Synchronization is not confirmation. Confirmation must never deduct cash a second time.',
  ),
  privateReview(
    AppDestination.shared,
    'Private-effect review',
    'Review your private effect',
    'A changed group source needs your review. Genuine private evidence is retained. Group owners cannot overwrite a member’s private ledger.',
  ),
  agenda(
    AppDestination.life,
    'Agenda',
    'Make room for your day',
    'Personal tasks and events appear alongside source-linked commitments. Financial reminders open their authoritative source.',
  ),
  task(
    AppDestination.life,
    'Tasks',
    'Finish a reading chapter · 24 Oct',
    'A fictional personal task. Completion, reminders and history are bounded future Life workflows.',
  ),
  learning(
    AppDestination.life,
    'Learning',
    'A little progress each day',
    'Learning entries and basic progress belong here. D2 previews the destination without building a custom tracker designer.',
  ),
  books(
    AppDestination.life,
    'Books',
    'Your reading shelf',
    'Reading entries, progress and notes. This synthetic preview does not change a real library.',
  ),
  career(
    AppDestination.life,
    'Career',
    'Interview · 23 Oct, 10:00',
    'Fictional interview, sourced from Career. One source creates one agenda item; this is not a second event record.',
  );

  const PreviewSource(
    this.destination,
    this.label,
    this.title,
    this.description,
  );
  final AppDestination destination;
  final String label, title, description;
}
