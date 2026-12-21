import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/app/app_tour.dart';
import 'package:salapiya/app/history_data.dart' show HistoryPart;
import 'package:salapiya/app/history_page.dart' show historyParts;
import 'package:salapiya/app/section_tours.dart';
import 'package:salapiya/app/tour_sample.dart';
import 'package:salapiya/design_system/kit/kit.dart';
import 'package:salapiya/local/finance_domain.dart' show financeType;
import 'package:salapiya/prototype/scenarios.dart';

import 'app_tour_test.dart'
    show androidTest, card, key, next, pumpApp, shellOf, titles, walk;

// 1.0 milestone 3: the Money, Debts, Overview and History tours, through
// every tab and card on the sample; the tour button starting each section's
// own; and the first-time offer (DESIGN_SYSTEM §5 Guided tour).

void windowsTest(String name, WidgetTesterCallback body) => testWidgets(
  name,
  body,
  variant: TargetPlatformVariant.only(TargetPlatform.windows),
);

const wide = Size(1440, 900), rail = Size(800, 800), narrow = Size(560, 800);
const phone = Size(360, 780);

/// Starts [section]'s tour from its button.
Future<void> tourOf(WidgetTester tester, AppDestination section) async {
  await shellOf(tester).select(section);
  await tester.pumpAndSettle();
  await tester.tap(key('tour-button-${section.name}'));
  await tester.pumpAndSettle();
}

Finder offerOf(AppDestination section) => key('tour-offer-${section.name}');

typedef Seen = ({
  String? chapter,
  String title,
  String target,
  int position,
  int count,
  String? label,
});

/// Walks a tour of any length to its end, pressing the card's own button.
Future<List<Seen>> walkAll(
  WidgetTester tester, {
  Future<void> Function(TourStep step)? at,
}) async {
  final seen = <Seen>[];
  for (var i = 0; i < 150; i++) {
    final c = card(tester);
    if (c == null) break;
    seen.add((
      chapter: c.step.chapter,
      title: c.step.title,
      target: c.step.target,
      position: c.position,
      count: c.count,
      label: c.label,
    ));
    await at?.call(c.step);
    // [at] may have moved on itself, by tapping the real tab.
    if (card(tester)?.step != c.step) continue;
    final label = c.step.action ?? (c.last == true ? 'Done' : 'Next');
    await tester.tap(
      find.descendant(of: find.byType(TourCard), matching: find.text(label)),
    );
    await tester.pumpAndSettle();
  }
  return seen;
}

/// Each chapter's steps count 1 to n, its own n on every step; and every
/// card carries the sample's tag.
void expectCounted(List<Seen> seen) {
  final chapters = <String?, List<Seen>>{};
  for (final s in seen) {
    (chapters[s.chapter] ??= []).add(s);
  }
  for (final MapEntry(key: chapter, value: steps) in chapters.entries) {
    expect(
      [for (final s in steps) '${s.position} of ${s.count}'],
      [for (var i = 1; i <= steps.length; i++) '$i of ${steps.length}'],
      reason: '$chapter',
    );
  }
  expect({for (final s in seen) s.label}, {sampleLabel});
}

List<String> targets(List<Seen> seen) => [for (final s in seen) s.target];
List<String?> chapters(List<Seen> seen) => [
  for (var i = 0; i < seen.length; i++)
    if (i == 0 || seen[i - 1].chapter != seen[i].chapter) seen[i].chapter,
];

const moneyWindows = [
  'money-tabs', 'money-actions',
  // Accounts.
  'money-available', 'money-in', 'money-out', 'money-due', 'money-accounts',
  'money-attention', 'money-balance', 'money-recent',
  // Activity.
  'money-tab-Activity', 'activity-filters', 'activity-type',
  'activity-totals', 'money-activity',
  // Credit & Installments.
  'money-tab-Cards', 'money-actions', 'cards-debt', 'cards-due-next',
  'cards-still-due', 'cards-available', 'cards-yours', 'cards-dues',
  'cards-debt-chart', 'cards-attention', 'cards-recent',
  // Planning.
  'money-tab-Planning', 'money-actions', 'planning-budgets', 'planning-aside',
  'planning-upcoming', 'planning-forecast', 'planning-budgets-card',
  'planning-upcoming-card', 'planning-goals-card', 'planning-forecast-card',
  'planning-recurring-card',
  // Reports.
  'money-tab-Reports', 'money-actions', 'report-filters', 'report-spending',
  'report-income', 'report-in', 'report-out', 'report-where',
  'report-categories', 'report-over-time', 'report-debts-cards',
  'report-budgets', 'report-records',
  // Import.
  'money-tab-Import', 'money-actions', 'import-waiting', 'import-last',
  'import-history', 'import-supported',
  // Files.
  'money-tab-Files', 'money-actions', 'files-attached', 'files-here',
  'files-missing', 'files-checked', 'files-list', 'files-attention',
  'files-backups',
];
const moneyPhone = [
  'money-tabs',
  'money-available',
  'money-accounts',
  'money-card-debt',
  'money-recent',
  'money-places',
  'money-charts',
  'money-tab-Activity',
  'activity-filters',
  'activity-type',
  'activity-totals',
  'money-activity',
  'money-tab-Cards',
  'cards-report',
  'cards-debt',
  'cards-due-next',
  'cards-still-due',
  'cards-available',
  'cards-yours',
  'cards-dues',
  'cards-debt-chart',
  'cards-attention',
  'cards-recent',
  'money-tab-Planning',
  'planning-budgets',
  'planning-aside',
  'planning-upcoming',
  'planning-forecast',
  'planning-budgets-card',
  'planning-upcoming-card',
  'planning-goals-card',
  'planning-forecast-card',
  'planning-recurring-card',
  'money-tab-Reports',
  'report-filters',
  'report-spending',
  'report-income',
  'report-in',
  'report-out',
  'report-where',
  'report-categories',
  'report-over-time',
  'report-debts-cards',
  'report-budgets',
  'report-records',
  'money-tab-Import',
  'import-waiting',
  'import-last',
  'import-history',
  'import-supported',
  'money-tab-Files',
  'files-attached',
  'files-here',
  'files-missing',
  'files-checked',
  'files-list',
  'files-attention',
  'files-backups',
];
const debtsWindows = [
  'debts-tabs',
  'debts-quick-actions',
  'debts-owed',
  'debts-overdue',
  'debts-next',
  'debts-month',
  'debts-needs',
  'debts-yours',
  'debts-due-next',
  'debts-owed-trend',
  'debts-tab-Schedule',
  'debts-dues',
  'debts-by-month',
  'debts-tab-Payments',
  'debts-paid',
  'debts-breakdowns',
  'debts-payments',
];
const debtsPhone = [
  'debts-tabs',
  'debts-owed',
  'debts-actions',
  'debts-needs',
  'debts-yours',
  'debts-places',
  'debts-charts',
  'debts-tab-Schedule',
  'debts-dues',
  'debts-by-month',
];
const overviewWindows = [
  'overview-tabs',
  'overview-actions',
  'overview-available',
  'overview-spent',
  'overview-income',
  'overview-owed',
  'overview-spending',
  'overview-dues',
  'overview-insights',
  'overview-recent',
  'overview-tab-Spending',
  'overview-categories',
  'overview-budgets',
  'overview-largest',
  'overview-tab-Debts & Dues',
  'overview-dues',
  'overview-owed-trend',
  'overview-debts',
  'overview-tab-Accounts & Activity',
  'overview-account',
  'overview-activity',
];
const historyAll = ['Search', 'Parts', 'By day or by part', 'What you did'];

void main() {
  tearDown(() {
    expect(TourGate.running, isFalse);
    // However a tour ended, the profile's own records are back.
    expect(TourSample.on, isFalse);
  });

  group('each tour', () {
    for (final (name, size) in [
      ('wide', wide),
      ('the rail', rail),
      ('below 600', narrow),
    ]) {
      windowsTest('Windows $name: every tab and card, counted per tab', (
        tester,
      ) async {
        final session = await pumpApp(tester, size: size, frame: true);
        final nav = shellOf(tester);
        await tourOf(tester, AppDestination.overview);
        final overview = await walkAll(tester);
        expect(targets(overview), overviewWindows);
        expect(chapters(overview), [
          'Overview',
          'Summary',
          'Spending',
          'Debts & Dues',
          'Accounts & Activity',
        ]);
        expectCounted(overview);
        await tourOf(tester, AppDestination.money);
        final money = await walkAll(tester);
        expect(targets(money), moneyWindows);
        expect(chapters(money), [
          'Money',
          'Accounts',
          'Activity',
          'Credit & Installments',
          'Planning',
          'Reports',
          'Import',
          'Files',
        ]);
        expectCounted(money);
        expect(nav.tab, 'Accounts');
        await tourOf(tester, AppDestination.debts);
        final debts = await walkAll(tester);
        expect(targets(debts), debtsWindows);
        expectCounted(debts);
        expect(nav.tab, 'Summary');
        await tourOf(tester, AppDestination.history);
        final history = await walkAll(tester);
        expect([for (final s in history) s.title], historyAll);
        expect(history.last.count, 4);
        expect(session.toursSeen, {'overview', 'money', 'debts', 'history'});
        expect(nav.tab, 'All');
        expect(tester.takeException(), isNull);
      });
    }

    androidTest('a phone: Money, Debts and History; no Overview', (
      tester,
    ) async {
      final session = await pumpApp(tester, size: phone);
      expect(shellOf(tester).shown, isNot(contains(AppDestination.overview)));
      await tourOf(tester, AppDestination.money);
      final money = await walkAll(tester);
      expect(targets(money), moneyPhone);
      expect(chapters(money), contains('Credit'));
      expectCounted(money);
      await tourOf(tester, AppDestination.debts);
      final debts = await walkAll(tester);
      // No quick actions, one tile and no Payments tab on a phone.
      expect(targets(debts), debtsPhone);
      expectCounted(debts);
      await tourOf(tester, AppDestination.history);
      expect(titles(await walk(tester)), historyAll);
      expect(session.toursSeen, {'money', 'debts', 'history'});
      expect(tester.takeException(), isNull);
    });

    windowsTest('the first step names the tabs on show and the sample', (
      tester,
    ) async {
      await pumpApp(tester, size: wide, frame: true);
      await tourOf(tester, AppDestination.money);
      expect(
        card(tester)!.step.body,
        'Accounts has your balances and Activity everything you’ve logged. '
        'Credit & Installments has your cards and pay-later accounts, '
        'Planning your budgets and goals, Reports where your money went, '
        'Import bank files, and Files your statements and receipts. '
        '$sampleSentence',
      );
      expect(card(tester)!.label, sampleLabel);
      expect(find.text(sampleLabel), findsOneWidget);
      expect(find.text('MONEY · 1 OF 2'), findsOneWidget);
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      await tourOf(tester, AppDestination.overview);
      // Life and Groups wait for milestone 4's sample.
      expect(
        card(tester)!.step.body,
        'Summary is where things stand at a glance. Spending is where '
        'money went this month, Debts & Dues what’s due and what you owe, '
        'and Accounts & Activity each balance and what’s new. '
        '$sampleSentence',
      );
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
    });

    test('the sentences, built from what\'s shown', () {
      expect(
        moneyTabsSentence(const ['Accounts', 'Activity'], desktop: true),
        'Accounts has your balances and Activity everything you’ve logged.',
      );
      expect(
        moneyTabsSentence(const [
          'Accounts',
          'Activity',
          'Cards',
          'Planning',
        ], desktop: false),
        endsWith(
          'Credit has your cards and pay-later accounts and Planning your '
          'budgets and goals.',
        ),
      );
      expect(
        overviewTabsSentence(const ['Life', 'Groups']),
        'Life and Groups sum up those sections.',
      );
      expect(
        historyPartsSentence(const [], desktop: false),
        'All shows everything.',
      );
    });

    androidTest('a tab turned off is left out, with its cards', (tester) async {
      // What to show with Planning off (and nothing in it).
      final session = PrototypeSession()
        ..select(OverviewScenario.local)
        ..show = {'Cards', 'Reports', 'debts', 'groups'};
      await pumpApp(tester, size: phone, session: session);
      await tourOf(tester, AppDestination.money);
      expect(card(tester)!.step.body, isNot(contains('Planning')));
      final steps = await walkAll(tester);
      expect(chapters(steps), [
        'Money',
        'Accounts',
        'Activity',
        'Credit',
        'Reports',
      ]);
      expect(targets(steps), isNot(contains('planning-budgets')));
      expectCounted(steps);
    });
  });

  group('the sample', () {
    test('it covers every Money tab, and its actions do nothing', () {
      final session = PrototypeSession()..select(OverviewScenario.empty);
      addTearDown(session.dispose);
      final money = sampleMoneySource(session);
      final types = {for (final r in money.snapshot.current) financeType(r)};
      expect(money.snapshot.accounts, hasLength(4));
      expect(
        types,
        containsAll([
          'creditCard',
          'budget',
          'savingsGoal',
          'recurrence',
          'cashImport',
          'financialFile',
          'debtImport',
        ]),
      );
      expect(money.complete, isTrue);
      expect(money.pending || money.needsReview, isFalse);
      expect(money.draftCount, isNull);
      // Nothing to save to: each action is a no-op.
      money.actions.logExpense(null);
      money.actions.addAccount();
      sampleDebtsSource(session).actions.addDebt();
      // The same records for Debts and the Overview.
      expect(
        identical(sampleDebtsSource(session).snapshot, money.snapshot),
        isTrue,
      );
      expect(sampleOverviewSource(session).available, isNotNull);
    });

    test('Hide amounts hides the sample\'s amounts too', () {
      final session = PrototypeSession()..hideAmounts = true;
      addTearDown(session.dispose);
      final money = sampleMoneySource(session);
      expect(money.hidden, isTrue);
      expect(money.amount(BigInt.from(12345)), 'Amount hidden');
      expect(sampleDebtsSource(session).hidden, isTrue);
      expect(sampleOverviewSource(session).hidden, isTrue);
    });

    for (final android in [false, true]) {
      (android ? androidTest : windowsTest)(
        'a new empty profile tours on the sample, saves nothing, and gets '
        'its own screens back (${android ? 'a phone' : 'Windows'})',
        (tester) async {
          final session = await pumpApp(
            tester,
            size: android ? phone : wide,
            frame: !android,
            session: PrototypeSession()..select(OverviewScenario.empty),
          );
          final started = session.started, skipped = session.startedSkip;
          final show = session.show, hidden = session.hideAmounts;
          if (!android) {
            await shellOf(tester).select(AppDestination.overview);
            await tester.pumpAndSettle();
            expect(key('overview-start'), findsOneWidget);
            await tourOf(tester, AppDestination.overview);
            // Getting started and What you chose give way to the sample.
            expect(key('overview-start'), findsNothing);
            expect(key('overview-chose'), findsNothing);
            expect(targets(await walkAll(tester)), overviewWindows);
            expect(key('overview-start'), findsOneWidget);
          }
          await shellOf(tester).select(AppDestination.money);
          await tester.pumpAndSettle();
          final own = android ? 'money-start' : 'money-empty';
          expect(key(own), findsOneWidget);
          await tourOf(tester, AppDestination.money);
          expect(TourSample.on, isTrue);
          expect(key(own), findsNothing);
          expect(key('money-accounts'), findsOneWidget);
          expect(
            targets(await walkAll(tester)),
            android ? moneyPhone : moneyWindows,
          );
          // Back to the profile's own, empty Money.
          expect(key(own), findsOneWidget);
          expect(key('money-accounts'), findsNothing);
          await tourOf(tester, AppDestination.debts);
          expect(key('debts-empty'), findsNothing);
          expect(
            targets(await walkAll(tester)),
            android ? debtsPhone : debtsWindows,
          );
          expect(key('debts-empty'), findsOneWidget);
          // Nothing saved: Getting started isn't marked done by the
          // sample's accounts, and the rest is as it was.
          expect(session.started, started);
          expect(session.startedSkip, skipped);
          expect(session.show, show);
          expect(session.hideAmounts, hidden);
          expect(tester.takeException(), isNull);
        },
      );
    }

    windowsTest('Life and Groups wait: left out of the Overview and History '
        'while the sample shows, back after', (tester) async {
      final session = await pumpApp(tester, size: wide, frame: true);
      Finder tab(String label) =>
          find.descendant(of: key('overview-tabs'), matching: find.text(label));
      await shellOf(tester).select(AppDestination.overview);
      await tester.pumpAndSettle();
      expect(tab('Life'), findsOneWidget);
      expect(tab('Groups'), findsOneWidget);
      await tourOf(tester, AppDestination.overview);
      expect(tab('Life'), findsNothing);
      expect(tab('Groups'), findsNothing);
      expect(key('overview-today'), findsNothing);
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(tab('Life'), findsOneWidget);
      expect(tab('Groups'), findsOneWidget);
      final parts = historyParts(session);
      expect(parts, containsAll([HistoryPart.life, HistoryPart.groups]));
      await tourOf(tester, AppDestination.history);
      await next(tester);
      expect(card(tester)!.step.title, 'Parts');
      expect(
        card(tester)!.step.body,
        historyPartsSentence(const [
          HistoryPart.money,
          HistoryPart.debts,
        ], desktop: true),
      );
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(historyParts(session), parts);
    });

    androidTest('Skip partway through hides the sample', (tester) async {
      await pumpApp(
        tester,
        size: phone,
        session: PrototypeSession()..select(OverviewScenario.empty),
      );
      await tourOf(tester, AppDestination.money);
      await next(tester);
      await next(tester);
      expect(TourSample.on, isTrue);
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(TourSample.on, isFalse);
      expect(key('money-start'), findsOneWidget);
    });
  });

  group('tap-through', () {
    windowsTest('the tabs switch, by the card or the tab itself, nothing '
        'opens or saves, and the tour ends on the first tab', (tester) async {
      final session = await pumpApp(tester, size: wide, frame: true);
      final nav = shellOf(tester);
      final show = session.show, hidden = session.hideAmounts;
      await tourOf(tester, AppDestination.money);
      expect(nav.tab, 'Accounts');
      final tabs = <String?>{};
      await walkAll(
        tester,
        at: (step) async {
          tabs.add(nav.tab);
          if (step.target == SectionTourTargets.moneyActions &&
              nav.tab == 'Accounts') {
            // A quick action under the dim opens no form.
            await tester.tap(
              find.text('Log expense').first,
              warnIfMissed: false,
            );
            await tester.pumpAndSettle();
            expect(card(tester)!.step.title, 'Log from here');
            expect(shellOf(tester).hasPages, isFalse);
          }
          if (step.target == SectionTourTargets.moneyPlanning) {
            expect(nav.tab, 'Planning');
          }
          if (step.target == SectionTourTargets.moneyTab('Planning')) {
            // The real tab takes the tap; the tour carries on.
            await tester.tap(
              find.descendant(
                of: key('money-tabs'),
                matching: find.byKey(const ValueKey('Planning')),
              ),
            );
            await tester.pumpAndSettle();
            expect(nav.tab, 'Planning');
            expect(card(tester)!.step.chapter, 'Planning');
            expect(card(tester)!.position, 2);
          }
        },
      );
      expect(tabs, {
        'Accounts',
        'Activity',
        'Cards',
        'Planning',
        'Reports',
        'Import',
        'Files',
      });
      expect(nav.tab, 'Accounts');
      expect(session.show, show);
      expect(session.hideAmounts, hidden);
      expect(session.toursSeen, {'money'});
      expect(tester.takeException(), isNull);
    });

    windowsTest('Debts and the Overview tap through and come back', (
      tester,
    ) async {
      await pumpApp(tester, size: wide, frame: true);
      final nav = shellOf(tester);
      await tourOf(tester, AppDestination.debts);
      final tabs = <String?>[];
      await walkAll(tester, at: (_) async => tabs.add(nav.tab));
      expect(tabs.toSet(), {'Summary', 'Schedule', 'Payments'});
      expect(nav.tab, 'Summary');
      await tourOf(tester, AppDestination.overview);
      var spending = false;
      await walkAll(
        tester,
        at: (step) async {
          if (step.target == SectionTourTargets.overviewCategories) {
            spending = find
                .byKey(const ValueKey('overview-categories'))
                .evaluate()
                .isNotEmpty;
          }
        },
      );
      expect(spending, isTrue);
      // Back on Summary: its tiles show again.
      expect(key('overview-available'), findsOneWidget);
    });

    androidTest('a tour started on another tab starts from the first', (
      tester,
    ) async {
      await pumpApp(tester, size: phone);
      final nav = shellOf(tester);
      await nav.select(AppDestination.money, tab: 'Activity');
      await tester.pumpAndSettle();
      await tester.tap(key('tour-button-money'));
      await tester.pumpAndSettle();
      expect(nav.tab, 'Accounts');
      expect(card(tester)!.step.title, 'Money’s tabs');
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(nav.tab, 'Accounts');
    });
  });

  group('the tour button', () {
    windowsTest('Groups and Life still start the app tour', (tester) async {
      await pumpApp(tester, size: wide, frame: true);
      for (final section in [AppDestination.shared, AppDestination.life]) {
        await tourOf(tester, section);
        expect(
          card(tester)!.step.title,
          'Your sections',
          reason: section.label,
        );
        // The app tour shows the profile's own screens.
        expect(TourSample.on, isFalse);
        await tester.tap(find.text('Skip'));
        await tester.pumpAndSettle();
      }
      for (final section in [
        AppDestination.overview,
        AppDestination.money,
        AppDestination.debts,
        AppDestination.history,
      ]) {
        await tourOf(tester, section);
        expect(
          card(tester)!.step.title,
          isNot('Your sections'),
          reason: section.label,
        );
        expect(TourSample.on, isTrue, reason: section.label);
        await tester.tap(find.text('Skip'));
        await tester.pumpAndSettle();
      }
    });
  });

  group('offered the first time', () {
    PrototypeSession made() => PrototypeSession()
      ..select(OverviewScenario.local)
      // Made on 1.0: the first-run question was answered.
      ..toursSeen = {tourAskedMark};

    windowsTest('once per section, saved as it shows, gone on the next visit', (
      tester,
    ) async {
      final session = await pumpApp(
        tester,
        size: wide,
        frame: true,
        session: made(),
      );
      final nav = shellOf(tester);
      expect(offerOf(AppDestination.overview), findsOneWidget);
      expect(find.text('New to the Overview?'), findsOneWidget);
      expect(
        find.text(
          'A tour with sample records shows what each tab and card is for.',
        ),
        findsOneWidget,
      );
      expect(session.toursSeen, {tourAskedMark, 'overview'});
      await nav.select(AppDestination.money);
      await tester.pumpAndSettle();
      expect(offerOf(AppDestination.money), findsOneWidget);
      expect(session.toursSeen, {tourAskedMark, 'overview', 'money'});
      await nav.select(AppDestination.overview);
      await tester.pumpAndSettle();
      expect(offerOf(AppDestination.overview), findsNothing);
      await nav.select(AppDestination.history);
      await tester.pumpAndSettle();
      expect(
        find.text('A tour with sample records shows how to find what you did.'),
        findsOneWidget,
      );
      // Groups and Life have no tour of their own yet, so no offer.
      await nav.select(AppDestination.life);
      await tester.pumpAndSettle();
      expect(find.textContaining('New to'), findsNothing);
      expect(session.toursSeen, {
        tourAskedMark,
        'overview',
        'money',
        'history',
      });
    });

    androidTest('Show me starts the section\'s tour; Not now just hides it', (
      tester,
    ) async {
      final session = await pumpApp(tester, size: phone, session: made());
      expect(offerOf(AppDestination.money), findsOneWidget);
      await tester.tap(key('tour-offer-show-money'));
      await tester.pumpAndSettle();
      expect(offerOf(AppDestination.money), findsNothing);
      expect(card(tester)!.step.title, 'Money’s tabs');
      expect(targets(await walkAll(tester)), moneyPhone);
      // No offer comes back while the sample goes away.
      expect(offerOf(AppDestination.money), findsNothing);
      await shellOf(tester).select(AppDestination.debts);
      await tester.pumpAndSettle();
      await tester.tap(key('tour-offer-not-now-debts'));
      await tester.pumpAndSettle();
      expect(offerOf(AppDestination.debts), findsNothing);
      expect(card(tester), isNull);
      expect(session.toursSeen, {tourAskedMark, 'money', 'debts'});
    });

    androidTest('a new profile: never over the first-run question or the app '
        'tour, then right after it', (tester) async {
      final session = await pumpApp(
        tester,
        size: phone,
        session: PrototypeSession()..select(OverviewScenario.empty),
      );
      // Not made on 1.0 yet, so nothing is offered.
      expect(offerOf(AppDestination.money), findsNothing);
      session.askAboutTour();
      await tester.pumpAndSettle();
      expect(find.text('Want a quick look around?'), findsOneWidget);
      expect(offerOf(AppDestination.money), findsNothing);
      await tester.tap(find.text('Show me'));
      await tester.pumpAndSettle();
      expect(card(tester)!.step.title, 'Your sections');
      expect(offerOf(AppDestination.money), findsNothing);
      expect(session.tourSeen('money'), isFalse);
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(offerOf(AppDestination.money), findsOneWidget);
      expect(session.toursSeen, {tourAskedMark, appTourId, 'money'});
    });

    windowsTest('never under a page or What\'s new: it waits until it closes', (
      tester,
    ) async {
      final session = PrototypeSession()..select(OverviewScenario.local);
      await pumpApp(tester, size: wide, frame: true, session: session);
      final root = tester.state<NavigatorState>(find.byType(Navigator).first);
      // What's new is a dialog over the shell.
      root.push(
        DialogRoute<void>(
          context: root.context,
          builder: (_) => const Dialog(child: Text('What’s new')),
        ),
      );
      await tester.pumpAndSettle();
      session.markTourSeen(tourAskedMark);
      await tester.pumpAndSettle();
      expect(offerOf(AppDestination.overview), findsNothing);
      expect(session.tourSeen('overview'), isFalse);
      root.pop();
      await tester.pumpAndSettle();
      expect(offerOf(AppDestination.overview), findsOneWidget);
      // A page in the content area: a section opened under it waits too.
      await tester.tap(find.text('Help').last);
      await tester.pumpAndSettle();
      expect(shellOf(tester).hasPages, isTrue);
      expect(session.tourSeen('money'), isFalse);
    });

    androidTest('a restored, downloaded or updated profile isn\'t offered, but '
        'its buttons work', (tester) async {
      // No `ask` in its marks: it wasn't made on 1.0 on this device.
      final session = await pumpApp(tester, size: phone);
      final nav = shellOf(tester);
      for (final section in nav.shown) {
        await nav.select(section);
        await tester.pumpAndSettle();
        expect(find.textContaining('New to'), findsNothing);
      }
      expect(session.toursSeen, isEmpty);
      await tourOf(tester, AppDestination.history);
      expect(card(tester)!.step.title, 'Search');
      await next(tester);
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(session.toursSeen, {'history'});
    });
  });
}
