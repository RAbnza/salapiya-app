import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../finance/debt_data.dart';
import '../finance/money_data.dart';
import '../finance/money_demo.dart' show DemoFiles;
import '../local/finance_domain.dart';
import '../prototype/scenarios.dart';
import 'overview_dashboard.dart' show OverviewSource;
import 'overview_demo.dart' show demoOverviewSnapshot;

/// The sample a section tour shows (1.0): while it's on, Money, Debts, the
/// Overview and History read the demo build's sample profile instead of the
/// profile's own records, so every card has something in it. It lives in
/// memory for the tour alone: never saved, never part of a profile, and
/// every action it offers does nothing (the tour blocks taps anyway).
/// docs/DESIGN_SYSTEM.md §5 "Guided tour" has the rules.
class TourSample {
  TourSample._();

  static final _on = ValueNotifier<bool>(false);

  /// Changes as the sample comes and goes, so the screens redraw.
  static ValueListenable<bool> get listenable => _on;

  /// Whether the screens show the sample now.
  static bool get on => _on.value;

  static void show() => _on.value = true;
  static void hide() => _on.value = false;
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

/// Money on the sample: complete, nothing waiting or to review, with the
/// profile's Hide amounts and amount format.
MoneySource sampleMoneySource(PrototypeSession session) {
  final today = civilToday();
  final s = tourSampleSnapshot(today);
  return MoneySource(
    today: today,
    snapshot: s,
    complete: true,
    hidden: session.hideAmounts,
    amount: session.amount,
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
    hidden: session.hideAmounts,
    amount: session.amount,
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
    hidden: session.hideAmounts,
    available: sumMinor(s.accounts.map((a) => s.balance(a.id, through: today))),
    amount: session.amount,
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
          amount: session.amount(r.amount),
          onTap: _none,
        ),
    ],
  );
}
