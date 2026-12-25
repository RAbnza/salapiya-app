import 'package:flutter/foundation.dart' show VoidCallback;

import '../design_system/kit/kit.dart';
import '../prototype/scenarios.dart' show AppDestination;
import 'history_data.dart' show HistoryPart;

/// The section tours (1.0, milestone 3): Money, Debts, the Overview
/// (Windows only) and History, in the words approved on 21 Dec. Each walks
/// through every tab and every card on it, on the sample (`TourSample`), so
/// every card has something in it; the card names the tab and counts within
/// it. docs/DESIGN_SYSTEM.md §5 "Guided tour". A step whose target isn't on
/// screen is left out: a phone's layout, a tab turned off, a card the
/// sample doesn't draw.
abstract final class SectionTours {
  static const money = 'money';
  static const debts = 'debts';
  static const overview = 'overview';
  static const history = 'history';
  static const groups = 'groups';
  static const life = 'life';

  /// A group plan's page and its monthly report (milestone 4).
  static const plan = 'plan';

  /// The tour id of [section] (Groups and Life since milestone 4). Every
  /// section has one now; null is kept for callers that ask.
  static String? of(AppDestination section) => switch (section) {
    AppDestination.money => money,
    AppDestination.debts => debts,
    AppDestination.overview => overview,
    AppDestination.history => history,
    AppDestination.shared => groups,
    AppDestination.life => life,
  };
}

/// What the section tours point at. A card's target is named as its own
/// key is (`money-in`, `cards-yours`); these are the ones used in code.
abstract final class SectionTourTargets {
  static const moneyTabs = 'money-tabs';
  static String moneyTab(String tab) => 'money-tab-$tab';
  static const moneyActions = 'money-actions';
  static const moneyAvailable = 'money-available';
  static const moneyActivity = 'money-activity';
  static const moneyActivityFilters = 'activity-filters';
  static const moneyActivityType = 'activity-type';
  static const moneyPlanning = 'planning-budgets';
  static const reportFilters = 'report-filters';

  static const debtsTabs = 'debts-tabs';
  static String debtsTab(String tab) => 'debts-tab-$tab';
  static const debtsActions = 'debts-quick-actions';
  static const debtsOwed = 'debts-owed';
  static const debtsDues = 'debts-dues';
  static const debtsBreakdown = 'debts-breakdowns';

  static const overviewTabs = 'overview-tabs';
  static String overviewTab(String tab) => 'overview-tab-$tab';
  static const overviewActions = 'overview-actions';
  static const overviewAvailable = 'overview-available';
  static const overviewCategories = 'overview-categories';
  static const overviewAccount = 'overview-account';

  static const historySearch = 'history-search';
  static const historyParts = 'history-parts';
  static const historyLayout = 'history-layout';
  static const historyList = 'history-list';
}

/// The tag on every section tour's step card.
const sampleLabel = 'Sample data';

/// A section tour's first step on the section as it is, when it has
/// nothing in it yet (milestone 4, picked 21 Dec): it points at where to
/// start and says the sample is what the section looks like after. Its Show
/// me turns the sample on ([onShow]). The section's empty card is its target
/// (`money-lead`), so a section with records leaves it out.
TourStep sectionLead(
  AppDestination section, {
  GroupsStart start = GroupsStart.none,
  required VoidCallback onShow,
}) {
  final (title, body) = switch (section) {
    AppDestination.money => (
      'Nothing in Money yet',
      'Start here with where your money is, then what you spend. Once you '
          'have, Money looks like this tour’s sample.',
    ),
    AppDestination.debts => (
      'No debts yet',
      'Add a loan or an installment here. Once you have, Debts looks like '
          'this tour’s sample.',
    ),
    AppDestination.life => (
      'Nothing in Life yet',
      'Add a task or an event here. Once you have, Life looks like this '
          'tour’s sample.',
    ),
    AppDestination.overview => (
      'Nothing to sum up yet',
      'Start here with an account, then what you spend. Once you have, the '
          'Overview looks like this tour’s sample.',
    ),
    AppDestination.history => (
      'Nothing logged yet',
      'What you log and change in every section shows here. Once you’ve '
          'logged something, History looks like this tour’s sample.',
    ),
    AppDestination.shared => switch (start) {
      GroupsStart.signIn => (
        'Groups need a Google sign-in',
        'Other people are in a group, so Salapiya has to know who’s who. Set '
            'it up here. Once you’re in a group, Groups looks like this '
            'tour’s sample.',
      ),
      _ => (
        'No groups yet',
        'Create a group here, or join one with a code someone sent you. Once '
            'you’re in one, Groups looks like this tour’s sample.',
      ),
    },
  };
  return TourStep.lead(
    target: '${SectionTours.of(section)}-lead',
    title: title,
    body: body,
    action: 'Show me',
    onAction: onShow,
  );
}

/// [tour]'s steps for one tab, [chapter] (picked 22 Dec). It starts on
/// that tab, so a first step that opens the tab only points at it, and so
/// does a last step that would open something with nothing after it.
GuidedTour tabTour(GuidedTour tour, String chapter) {
  final steps = [
    for (final s in tour.steps)
      if (s.chapter == chapter) s,
  ];
  TourStep point(TourStep s) => TourStep(
    target: s.target,
    title: s.title,
    body: s.body,
    chapter: s.chapter,
  );
  return GuidedTour(
    id: tour.id,
    label: tour.label,
    steps: [
      for (final (i, s) in steps.indexed)
        s.tapThrough && ((i == 0 && !s.opens) || i == steps.length - 1)
            ? point(s)
            : s,
    ],
  );
}

/// [tour] with [lead] before its first step.
GuidedTour withLead(GuidedTour tour, TourStep lead) =>
    GuidedTour(id: tour.id, label: tour.label, steps: [lead, ...tour.steps]);

/// What the first step adds about the sample.
const sampleSentence =
    'These are sample records so you can see each card; yours come back '
    'when the tour ends.';

TourStep _step(String chapter, String target, String title, String body) =>
    TourStep(target: target, title: title, body: body, chapter: chapter);

TourStep _open(String chapter, String target, String title, String body) =>
    TourStep.tapThrough(
      target: target,
      title: title,
      body: body,
      action: 'Open $title',
      chapter: chapter,
    );

/// "A, B and C" or "A, B, and C" ([oxford], as the approved tab sentences
/// read).
String _list(List<String> parts, {bool oxford = true}) =>
    switch (parts.length) {
      0 => '',
      1 => parts.single,
      _ =>
        '${parts.sublist(0, parts.length - 1).join(', ')}'
            '${oxford && parts.length > 2 ? ',' : ''} and ${parts.last}',
    };

/// Money's tab sentence, from the tabs on show. Accounts and Activity
/// always show; the rest follow in one sentence, the first with its verb.
String moneyTabsSentence(List<String> shown, {required bool desktop}) {
  final words = <String, (String, String, String)>{
    'Cards': (
      desktop ? 'Credit & Installments' : 'Credit',
      'has',
      'your cards and pay-later accounts',
    ),
    'Planning': ('Planning', 'has', 'your budgets and goals'),
    'Reports': ('Reports', 'shows', 'where your money went'),
    'Import': ('Import', 'brings in', 'bank files'),
    'Files': ('Files', 'keeps', 'your statements and receipts'),
  };
  final rest = [
    for (final (i, t) in shown.where(words.containsKey).indexed)
      i == 0
          ? '${words[t]!.$1} ${words[t]!.$2} ${words[t]!.$3}'
          : '${words[t]!.$1} ${words[t]!.$3}',
  ];
  const first =
      'Accounts has your balances and Activity everything you’ve logged.';
  return rest.isEmpty ? first : '$first ${_list(rest)}.';
}

/// Money's tour: every tab and its cards, about 63 steps on Windows and
/// fewer on a phone. [shown] is the tabs on show; a tab turned off drops
/// out with its cards.
GuidedTour moneyTour({required bool desktop, required List<String> shown}) {
  const a = 'Accounts', act = 'Activity', p = 'Planning', r = 'Reports';
  const i = 'Import', f = 'Files';
  final c = desktop ? 'Credit & Installments' : 'Credit';
  return GuidedTour(
    id: SectionTours.money,
    label: sampleLabel,
    steps: [
      _step(
        'Money',
        SectionTourTargets.moneyTabs,
        'Money’s tabs',
        '${moneyTabsSentence(shown, desktop: desktop)} $sampleSentence',
      ),
      _step(
        'Money',
        SectionTourTargets.moneyActions,
        'Log from here',
        'Log an expense, income or a transfer. Each opens the same form as '
            'New.',
      ),
      _step(
        a,
        SectionTourTargets.moneyAvailable,
        'Available money',
        'Your cash and bank together; card credit isn’t counted. Each tile '
            'opens how its number is worked out.',
      ),
      _step(
        a,
        'money-in',
        'Money in',
        'What came into your accounts this month, beside last month. Transfers '
            'between your accounts aren’t counted.',
      ),
      _step(
        a,
        'money-out',
        'Money out',
        'What left your accounts this month, beside last month. A card '
            'purchase isn’t cash; paying the card is.',
      ),
      _step(
        a,
        'money-due',
        'Due in 7 days',
        'Payments due in the next week, and any that are overdue. Open it to '
            'see them.',
      ),
      _step(
        a,
        'money-accounts',
        'Where your money is',
        desktop
            ? 'Each account and its balance today. Open one to see its records '
                  'and check its balance. Its menu has Categories, Saved '
                  'drafts and History.'
            : 'Each account and its balance today. Open one to see its records '
                  'and check its balance.',
      ),
      _step(
        a,
        'money-attention',
        'Needs your attention',
        'An account below zero, a balance check that didn’t match, or drafts '
            'you saved.',
      ),
      _step(
        a,
        'money-card-debt',
        'Credit debt',
        'What you owe on cards and pay later. It isn’t money you have, so '
            'Available money leaves it out.',
      ),
      _step(
        a,
        'money-balance',
        'Balance over time',
        'Your accounts’ closing balance, day by day or by month.',
      ),
      _step(
        a,
        'money-recent',
        'Recent',
        'The latest records you logged. See all opens Activity.',
      ),
      _step(
        a,
        'money-places',
        'Money’s pages',
        'Categories, Saved drafts and History.',
      ),
      _step(
        a,
        'money-charts',
        'Balance over time',
        'Open Charts for your balance over time.',
      ),
      _open(
        act,
        SectionTourTargets.moneyTab('Activity'),
        'Activity',
        'Every expense, income and transfer you’ve logged, newest first.',
      ),
      _step(
        act,
        SectionTourTargets.moneyActivityFilters,
        'Find a record',
        'Pick a period, search, or filter by account, category and dates.',
      ),
      _step(
        act,
        SectionTourTargets.moneyActivityType,
        'Type',
        'Show only money out, money in, transfers, credit, debts or '
            'adjustments.${desktop ? '' : ' Swipe the list to switch.'}',
      ),
      _step(
        act,
        'activity-totals',
        'Totals',
        'How many records are listed, what came in, what went out, and the '
            'change.',
      ),
      _step(
        act,
        SectionTourTargets.moneyActivity,
        'The list',
        'Records by day. Its menu switches to a list or opens it as a page; '
            'open a row to see or correct it.',
      ),
      _open(
        c,
        SectionTourTargets.moneyTab('Cards'),
        c,
        'Your credit cards and pay-later accounts: what you owe, what’s due '
        'and what you can still use.',
      ),
      if (desktop)
        _step(
          c,
          SectionTourTargets.moneyActions,
          'This tab’s actions',
          'Open the monthly report, log a card payment, or add a card or pay '
              'later.',
        ),
      if (!desktop)
        _step(
          c,
          'cards-report',
          'Monthly report',
          'Each month for each card and pay-later account, in one report.',
        ),
      _step(
        c,
        'cards-debt',
        'Credit debt',
        'What you owe on cards and pay later. It isn’t counted in Available '
            'money.',
      ),
      _step(
        c,
        'cards-due-next',
        'Due next',
        'The next payment due on a card or pay-later plan.',
      ),
      _step(
        c,
        'cards-still-due',
        'Still due on statements',
        'What’s left to pay on each card’s newest statement.',
      ),
      _step(
        c,
        'cards-available',
        'Available credit',
        'What’s left of your limits. It isn’t money you have.',
      ),
      _step(
        c,
        'cards-yours',
        'Your credit',
        'Each card and pay-later account with what you owe. Open one for its '
            'statements and purchases.',
      ),
      _step(
        c,
        'cards-dues',
        'Due next',
        'Card and installment payments coming up, soonest first.',
      ),
      _step(
        c,
        'cards-debt-chart',
        'Credit debt over time',
        'What you owe on cards and pay later, month by month.',
      ),
      _step(
        c,
        'cards-attention',
        'Needs your attention',
        'A statement that differs from your records, an unmatched payment, a '
            'card over its limit, a card credit or pending charges.',
      ),
      _step(
        c,
        'cards-recent',
        'Recent card activity',
        'Purchases and payments on your cards, newest first.',
      ),
      _open(
        p,
        SectionTourTargets.moneyTab('Planning'),
        'Planning',
        'Budgets, savings goals and what repeats each month.',
      ),
      if (desktop)
        _step(
          p,
          SectionTourTargets.moneyActions,
          'This tab’s actions',
          'Add a budget, a savings goal or something that repeats.',
        ),
      _step(
        p,
        SectionTourTargets.moneyPlanning,
        'Budgets',
        'Whether this month’s budgets are within their limits.',
      ),
      _step(
        p,
        'planning-aside',
        'Set aside',
        'What you’ve set aside for your goals. It’s still part of your '
            'balance.',
      ),
      _step(
        p,
        'planning-upcoming',
        'Coming up',
        'How many things are due in the next 30 days, and the next one.',
      ),
      _step(
        p,
        'planning-forecast',
        'Forecast',
        'Where your balance could be in 30 days. An estimate, not money you '
            'have.',
      ),
      _step(
        p,
        'planning-budgets-card',
        'Budgets',
        'Each budget and how much of it is used. Open one to see what counts '
            'toward it.',
      ),
      _step(
        p,
        'planning-upcoming-card',
        'Coming up',
        'Bills, income and payments in the next 30 days.',
      ),
      _step(
        p,
        'planning-goals-card',
        'Savings goals',
        'Each goal and how close it is. Set money aside for one from here.',
      ),
      _step(
        p,
        'planning-forecast-card',
        'Cash forecast',
        'Your balance day by day ahead, from what repeats and what’s due.',
      ),
      _step(
        p,
        'planning-recurring-card',
        'Recurring items',
        'Bills, subscriptions and expected income: how often each repeats and '
            'its next date.',
      ),
      _open(
        r,
        SectionTourTargets.moneyTab('Reports'),
        'Reports',
        'Where your money went over any period, by category and over time.',
      ),
      if (desktop)
        _step(
          r,
          SectionTourTargets.moneyActions,
          'Export CSV',
          'Save the period’s records as a CSV file.',
        ),
      _step(
        r,
        SectionTourTargets.reportFilters,
        'Period and filters',
        'Pick a period, or filter by account, category and dates.',
      ),
      _step(
        r,
        'report-spending',
        'Spending',
        'Every expense in the period, refunds taken off.',
      ),
      _step(
        r,
        'report-income',
        'Income',
        'What you earned or received. Borrowed money and transfers aren’t '
            'income.',
      ),
      _step(
        r,
        'report-in',
        'Money in',
        'What came into your accounts. Transfers between them aren’t counted.',
      ),
      _step(
        r,
        'report-out',
        'Money out',
        'What left your accounts. A card purchase isn’t cash; paying the card '
            'is.',
      ),
      _step(
        r,
        'report-where',
        'Where it went',
        'The period’s spending split by category.',
      ),
      _step(
        r,
        'report-categories',
        'By category',
        'Each category’s spending, beside the period before.',
      ),
      _step(
        r,
        'report-over-time',
        'Spending over time',
        'Spending across the period, so a busy week stands out.',
      ),
      _step(
        r,
        'report-debts-cards',
        'Debts and cards',
        'What you paid on debts and cards in the period.',
      ),
      _step(
        r,
        'report-budgets',
        'Budgets in this period',
        'How each budget did in the period.',
      ),
      _step(
        r,
        'report-records',
        'Records',
        'Every record in the period. Its menu opens it as a page.',
      ),
      _open(
        i,
        SectionTourTargets.moneyTab('Import'),
        'Import',
        'Bring in records from a bank or e-wallet file, and review them before '
            'they’re saved.',
      ),
      if (desktop)
        _step(
          i,
          SectionTourTargets.moneyActions,
          'Import a file',
          'Pick a file to bring in.',
        ),
      _step(
        i,
        'import-waiting',
        'Waiting for you',
        'An import you started and haven’t finished reviewing.',
      ),
      _step(
        i,
        'import-last',
        'Last import',
        'Your latest import and what it brought in.',
      ),
      _step(i, 'import-history', 'Your imports', 'Every import you’ve done.'),
      _step(
        i,
        'import-supported',
        'What can be imported',
        'The files Salapiya can read.',
      ),
      _open(
        f,
        SectionTourTargets.moneyTab('Files'),
        'Files',
        'Statements, receipts and other files attached to your records.',
      ),
      if (desktop)
        _step(
          f,
          SectionTourTargets.moneyActions,
          'Attach a file',
          'Attach a statement or a receipt to a record.',
        ),
      _step(
        f,
        'files-attached',
        'Attached files',
        'How many files you’ve attached and their size.',
      ),
      _step(
        f,
        'files-here',
        'On this device',
        'Files stay on this device; they aren’t synced.',
      ),
      _step(
        f,
        'files-missing',
        'Missing',
        'Files your records list whose copy isn’t here. Keep your originals.',
      ),
      _step(
        f,
        'files-checked',
        'Checked',
        'Check that each file here is still the one you attached.',
      ),
      // In the page's own order: a phone stacks Needs your attention over
      // Your files (1.0).
      for (final list in desktop ? const [true, false] : const [false, true])
        if (list)
          _step(
            f,
            'files-list',
            'Your files',
            'Every file and the record it’s on. Filter the list from its corner.',
          )
        else
          _step(
            f,
            'files-attention',
            'Needs your attention',
            'Files that couldn’t be read, or were picked and never attached.',
          ),
      _step(
        f,
        'files-backups',
        'What’s in your backups',
        'Backups list your files but don’t include them. Keep your originals.',
      ),
    ],
  );
}

/// Debts' tour: every tab and its cards, about 21 steps on Windows and 13
/// on a phone, which has no Payments tab.
GuidedTour debtsTour({required bool desktop}) {
  const s = 'Summary', sc = 'Schedule', p = 'Payments';
  return GuidedTour(
    id: SectionTours.debts,
    label: sampleLabel,
    steps: [
      _step(
        'Debts',
        SectionTourTargets.debtsTabs,
        'Debts’ tabs',
        desktop
            ? 'Summary has what you owe and what’s next, Schedule every '
                  'payment that’s due, and Payments what you’ve logged against '
                  'your debts. $sampleSentence'
            : 'Summary has what you owe and what’s next, and Schedule every '
                  'payment that’s due. $sampleSentence',
      ),
      _step(
        'Debts',
        SectionTourTargets.debtsActions,
        'Log from here',
        'Log a debt payment, add a debt you already have, or log a new loan.',
      ),
      _step(
        s,
        SectionTourTargets.debtsOwed,
        'What you owe',
        'What you owe, what’s overdue and the next payment. Credit & '
            'Installments’ monthly payments count here too.',
      ),
      _step(
        s,
        'debts-overdue',
        'Overdue',
        'Payments past their due date that aren’t logged as paid.',
      ),
      _step(s, 'debts-next', 'Next payment', 'The next payment due, and when.'),
      _step(
        s,
        'debts-month',
        'Due this month',
        'Everything due this month across your debts.',
      ),
      _step(
        s,
        'debts-actions',
        'Log or add',
        'Log a payment on a debt, or add one you already have. Salapiya tracks '
            'it; it never pays for you.',
      ),
      _step(
        s,
        'debts-needs',
        'Needs your input',
        'A debt that’s missing something, like its schedule or amounts.',
      ),
      _step(
        s,
        'debts-yours',
        'Your debts',
        'Each debt with what’s left and its next payment. Open one for its '
            'details and payments.',
      ),
      _step(
        s,
        'debts-due-next',
        'Due next',
        'The next payments due, soonest first.',
      ),
      _step(
        s,
        'debts-owed-trend',
        'What you owe over time',
        'What you owe, month by month.',
      ),
      _step(
        s,
        'debts-places',
        'Debts’ pages',
        'Payments you logged and History.',
      ),
      _step(
        s,
        'debts-charts',
        'What you owe over time',
        'Open Charts for what you owe over time.',
      ),
      _open(
        sc,
        SectionTourTargets.debtsTab('Schedule'),
        'Schedule',
        'Every payment that’s due, month by month.',
      ),
      _step(
        sc,
        SectionTourTargets.debtsDues,
        'Due and overdue',
        'Overdue comes first, then what’s still due, then what you’ve logged '
            'as paid. Its menu switches between a calendar and a list.',
      ),
      _step(
        sc,
        'debts-by-month',
        'Upcoming by month',
        'What’s due in each of the next six months, and the busiest one.',
      ),
      _open(
        p,
        SectionTourTargets.debtsTab('Payments'),
        'Payments',
        'What you paid each month, and every debt payment you’ve logged.',
      ),
      _step(
        p,
        'debts-paid',
        'Paid over time',
        'What you paid on debts each month, and how much it paid down.',
      ),
      _step(
        p,
        SectionTourTargets.debtsBreakdown,
        'Break it down later',
        'A payment logged without saying how much was interest or fees waits '
            'here. Break it down when you know.',
      ),
      _step(
        p,
        'debts-payments',
        'Payments you logged',
        'Every debt payment you’ve logged, newest first.',
      ),
    ],
  );
}

/// The Overview's tab sentence, from its tabs on show (by label).
String overviewTabsSentence(List<String> shown) {
  final words = <String, String>{
    'Spending': 'where money went this month',
    'Debts & Dues': 'what’s due and what you owe',
    'Accounts & Activity': 'each balance and what’s new',
  };
  final money = [
    for (final (i, t) in shown.where(words.containsKey).indexed)
      '$t ${i == 0 ? 'is ' : ''}${words[t]}',
  ];
  final sections = [
    for (final t in const ['Life', 'Groups'])
      if (shown.contains(t)) t,
  ];
  return [
    if (shown.contains('Summary')) 'Summary is where things stand at a glance.',
    if (money.isNotEmpty) '${_list(money)}.',
    if (sections.length == 2) 'Life and Groups sum up those sections.',
    if (sections.length == 1) '${sections.single} sums up that section.',
  ].join(' ');
}

/// The Overview's tour (Windows only): every tab and its cards, about 41
/// steps with everything on. [shown] is its tabs on show, by label, and
/// [life] the Life tabs chosen, whose cards its Life tab shows: a step only
/// for a card that will be there, so "2 of 10" holds from the tab's step on.
/// With Money off ([moneyOff]) its quick actions are the groups' own, and a
/// groups-only Overview with one tab, which has no tab row, says it's the
/// sample on its first step instead.
GuidedTour overviewTour({
  required List<String> shown,
  Set<String> life = const {
    'Calendar',
    'Tasks',
    'Groceries',
    'Meals',
    'Learning',
    'Books',
    'Career',
  },
  bool moneyOff = false,
}) {
  const s = 'Summary', sp = 'Spending', d = 'Debts & Dues';
  const a = 'Accounts & Activity', l = 'Life', g = 'Groups';
  final single = shown.length == 1;
  return GuidedTour(
    id: SectionTours.overview,
    label: sampleLabel,
    steps: [
      _step(
        'Overview',
        SectionTourTargets.overviewTabs,
        'Overview’s tabs',
        '${overviewTabsSentence(shown)} $sampleSentence',
      ),
      _step(
        'Overview',
        SectionTourTargets.overviewActions,
        'Log from here',
        [
          moneyOff
              ? 'Split a bill, add a shared expense, or log a payment between '
                    'members. Each opens the same form as New.'
              : 'Log an expense, income, a transfer or a debt payment. Each '
                    'opens the same form as New.',
          if (single) sampleSentence,
        ].join(' '),
      ),
      _step(
        s,
        SectionTourTargets.overviewAvailable,
        'Available money',
        'Your cash and bank together; card credit isn’t counted. Each tile '
            'opens how its number is worked out.',
      ),
      _step(
        s,
        'overview-spent',
        'Spent this month',
        'This month’s spending, refunds taken off, beside last month.',
      ),
      _step(
        s,
        'overview-income',
        'Income this month',
        'What you earned or received this month.',
      ),
      _step(
        s,
        'overview-owed',
        'What you owe',
        'Your debts and what’s owed on cards and pay later.',
      ),
      _step(
        s,
        'overview-spending',
        'Spending this month',
        'Spending day by day this month, beside last month.',
      ),
      _step(
        s,
        'overview-dues',
        'Due and overdue',
        'What’s due across debts, cards and bills, overdue first. Step through '
            'the months from its header.',
      ),
      _step(
        s,
        'overview-insights',
        'At a glance',
        'A few notes on this month’s money.',
      ),
      _step(
        s,
        'overview-recent',
        'Recent',
        'The latest things you did. See all opens History.',
      ),
      _step(
        s,
        'overview-today',
        'Today',
        'What’s on today and what’s late: tasks, events and cook days. Money '
            'dues are in Due and overdue.',
      ),
      _step(
        s,
        'overview-groups',
        'Groups',
        'Your groups at a glance: payments to confirm, changes to check, your '
            'tasks and plans.',
      ),
      _step(
        s,
        'overview-home',
        'At home',
        'Food today and your next grocery trip.',
      ),
      _open(
        sp,
        SectionTourTargets.overviewTab('Spending'),
        'Spending',
        'Where your money went this month, refunds subtracted.',
      ),
      _step(
        sp,
        SectionTourTargets.overviewCategories,
        'By category',
        'This month’s spending by category, beside your budgets and the '
            'largest expenses.',
      ),
      _step(
        sp,
        'overview-budgets',
        'Budgets',
        'Each budget this month and how much is used.',
      ),
      _step(
        sp,
        'overview-largest',
        'Largest expenses this month',
        'This month’s biggest expenses. Open one to see it.',
      ),
      _open(
        d,
        SectionTourTargets.overviewTab('Debts & Dues'),
        'Debts & Dues',
        'What’s due and what you owe, side by side.',
      ),
      _step(
        d,
        'overview-dues',
        'Due and overdue',
        'Every payment due this month, and the months ahead.',
      ),
      _step(
        d,
        'overview-owed-trend',
        'What you owe over time',
        'What you owe, month by month.',
      ),
      _step(
        d,
        'overview-debts',
        'Debt payoff',
        'Each debt and how much of it is paid off.',
      ),
      _open(
        a,
        SectionTourTargets.overviewTab('Accounts & Activity'),
        'Accounts & Activity',
        'Each balance and what’s new.',
      ),
      _step(
        a,
        SectionTourTargets.overviewAccount,
        'Your accounts',
        'Each account’s balance. Open one to see its records.',
      ),
      _step(
        a,
        'overview-activity',
        'Activity',
        'The latest records you logged.',
      ),
      _open(
        l,
        SectionTourTargets.overviewTab('Life'),
        'Life',
        'Your days, tasks, lists and what you’re working on, from Life.',
      ),
      if (life.contains('Calendar')) ...[
        _step(
          l,
          'overview-life-today',
          'Today',
          'What’s on today in Life. Open it for today on the Calendar.',
        ),
        _step(
          l,
          'overview-life-this-week',
          'This week',
          'What’s left from today to Sunday.',
        ),
        _step(
          l,
          'overview-life-overdue',
          'Overdue',
          'Things past their date that aren’t done.',
        ),
        _step(l, 'overview-life-next', 'Next up', 'The next thing coming up.'),
        _step(
          l,
          'overview-life-week',
          'This week',
          'Your week day by day. Pick a day to see it in Life’s Calendar.',
        ),
      ],
      if (life.contains('Tasks'))
        _step(
          l,
          'overview-life-tasks',
          'Tasks to do',
          'Your open tasks, soonest first.',
        ),
      if (life.contains('Groceries'))
        _step(
          l,
          'overview-life-groceries',
          'Groceries',
          'Your open grocery lists and about what they’ll cost.',
        ),
      if (life.contains('Meals'))
        _step(
          l,
          'overview-life-meals',
          'Meals this week',
          'What’s planned to cook this week.',
        ),
      if (life.contains('Learning') || life.contains('Books'))
        _step(
          l,
          'overview-life-progress',
          'Learning and books',
          'What you’re learning and reading, and how far along.',
        ),
      if (life.contains('Career'))
        _step(
          l,
          'overview-life-career',
          'Career: next steps',
          'The next steps on your job applications.',
        ),
      _step(
        l,
        'overview-life-reminders',
        'Coming reminders',
        'Reminders coming up on this device, nearest first.',
      ),
      _open(
        g,
        SectionTourTargets.overviewTab('Groups'),
        'Groups',
        'Your groups side by side: where you stand, what needs you and how '
            'plans are going.',
      ),
      _step(
        g,
        'overview-groups-list',
        'Your groups',
        'Each group with where you stand. Open one to go to it.',
      ),
      _step(
        g,
        'overview-groups-needs',
        'Needs you',
        'Payments to confirm and changes to check, across your groups.',
      ),
      _step(
        g,
        'overview-groups-plans',
        'Plan progress',
        'How each group plan is going against its target.',
      ),
      _step(
        g,
        'overview-groups-things',
        'Group tasks and lists',
        'Open group tasks and lists, across your groups.',
      ),
    ],
  );
}

/// History's parts sentence, from the chips on show.
String historyPartsSentence(List<HistoryPart> parts, {required bool desktop}) {
  final names = [for (final p in parts) p.label];
  final only = switch (names.length) {
    0 => '',
    1 => ' ${names.single} shows only its own.',
    _ => ' ${_list(names, oxford: false)} show only theirs.',
  };
  return 'All shows everything.$only'
      '${desktop || names.isEmpty ? '' : ' Swipe the list to move between them.'}';
}

/// History's tour: 4 steps on both platforms, show-only, on the sample's
/// Money, Debts, Groups and Life.
GuidedTour historyTour({
  required bool desktop,
  required List<HistoryPart> parts,
}) => GuidedTour(
  id: SectionTours.history,
  label: sampleLabel,
  steps: [
    const TourStep(
      target: SectionTourTargets.historySearch,
      title: 'Search',
      body:
          'Find what you did by its title or what it was about. Amounts '
          'aren’t searched. $sampleSentence',
    ),
    TourStep(
      target: SectionTourTargets.historyParts,
      title: 'Parts',
      body: historyPartsSentence(parts, desktop: desktop),
    ),
    const TourStep(
      target: SectionTourTargets.historyLayout,
      title: 'By day or by part',
      body:
          'By day lists everything newest first. By part gives each part its '
          'own card with its latest.',
    ),
    const TourStep(
      target: SectionTourTargets.historyList,
      title: 'What you did',
      body:
          'Everything you log, change or delete, newest first. Open a row to '
          'go to it.',
    ),
  ],
);

/// Life's tab sentence, from the tabs on show: the first with its verb.
String lifeTabsSentence(List<String> shown) {
  const words = {
    'Calendar': 'your days at a glance',
    'Tasks': 'what you need to do',
    'Groceries': 'your shopping lists',
    'Meals': 'what you eat and cook',
    'Learning': 'what you’re learning',
    'Books': 'what you’re reading',
    'Career': 'your job applications',
  };
  final parts = [
    for (final (i, t) in shown.where(words.containsKey).indexed)
      i == 0 ? '$t has ${words[t]}' : '$t ${words[t]}',
  ];
  return parts.isEmpty ? '' : '${_list(parts)}.';
}

/// Life's tour: every tab on show and its cards, about 56 steps on Windows
/// and 47 on a phone. [shown] is its tabs on show, in order; the first has
/// no step of its own, since the tour starts on it. [grid] is a Windows
/// window wide enough for the cards' grid; narrower, they stack in a phone's
/// order. A tab's steps are only the cards it will draw, since a tab not open
/// yet can't be measured: its step counts the rest of its chapter.
GuidedTour lifeTour({
  required bool desktop,
  required List<String> shown,
  bool grid = true,
}) {
  final wide = desktop && grid;
  List<TourStep> tab(String t, String body, List<TourStep> steps) => [
    if (shown.contains(t)) ...[
      if (shown.first != t) _open(t, 'life-tab-$t', t, body),
      ...steps,
    ],
  ];
  // A phone's header has no quick actions.
  List<TourStep> add(String t, String title, String body) => [
    if (desktop) _step(t, 'life-actions', title, body),
  ];
  const addHere =
      'Add a task or an event, or anything else Life keeps. Each opens the '
      'same form as New.';
  final overdueCard = _step(
    'Calendar',
    'life-overdue-card',
    'Overdue',
    'Things past their date. Money that’s overdue opens Debts.',
  );
  const c = 'Calendar', tk = 'Tasks', g = 'Groceries', m = 'Meals';
  const l = 'Learning', b = 'Books', cr = 'Career';
  return GuidedTour(
    id: SectionTours.life,
    label: sampleLabel,
    steps: [
      _step(
        'Life',
        'life-tabs',
        'Life’s tabs',
        '${lifeTabsSentence(shown)} $sampleSentence',
      ),
      _step(
        'Life',
        'life-pill',
        'Overdue or today',
        'How many things on this tab are overdue, or due today.',
      ),
      ...tab(c, '', [
        ...add(c, 'Add from here', addHere),
        _step(
          c,
          'life-today',
          'Today',
          desktop
              ? 'What’s on today. Open it to go to today on the calendar.'
              : 'What’s on today, then what’s overdue, this week and next, in '
                    'a line.',
        ),
        _step(
          c,
          'life-week',
          'This week',
          'Everything left from today to Sunday. Open it for the list.',
        ),
        _step(
          c,
          'life-overdue',
          'Overdue',
          'Things past their date that aren’t done.',
        ),
        _step(
          c,
          'life-next',
          'Next up',
          'The next thing coming up. Open it to see it.',
        ),
        // A stacked Windows window puts what's overdue under the tiles.
        if (desktop && !wide) overdueCard,
        _step(
          c,
          'life-month',
          'The month',
          'Days with something on them are marked; pick one to see it. Step '
              'through months from its header. Its menu shows one kind only, '
              'or opens the list, past and cancelled, reminders and Life’s '
              'preferences.',
        ),
        _step(
          c,
          'life-day',
          'The day',
          'Everything on the day you picked: events, tasks and what’s due.',
        ),
        if (!desktop || wide) overdueCard,
        _step(
          c,
          'life-coming',
          'Coming up',
          'The next seven days, soonest first.',
        ),
        _step(
          c,
          'life-agenda',
          'Agenda',
          'Everything ahead as one list, day by day.',
        ),
        _step(
          c,
          'life-places',
          'Life’s pages',
          'This week, past and cancelled, and reminders.',
        ),
      ]),
      ...tab(tk, 'Things you need to do, with dates and priorities.', [
        // The Calendar's quick actions are the same; they're shown once.
        if (!shown.contains(c)) ...add(tk, 'Add from here', addHere),
        _step(
          tk,
          'life-tasks-todo',
          'To do',
          'Every task left to do, and how many are high priority.',
        ),
        _step(
          tk,
          'life-tasks-overdue',
          'Overdue',
          'Tasks past their date, and how long the oldest has waited.',
        ),
        _step(tk, 'life-tasks-today', 'Today', 'Tasks due today.'),
        _step(
          tk,
          'life-tasks-week',
          'This week',
          'Tasks due from today to Sunday.',
        ),
        _step(
          tk,
          'life-tasks-next',
          'Next up',
          'What to do next: overdue first, then by date.',
        ),
        _step(
          tk,
          'life-tasks-priority',
          'By priority',
          'Your open tasks split by priority.',
        ),
        _step(
          tk,
          'life-tasks-list',
          'Your tasks',
          'Every task, with a filter and search. Its menu opens it as a page.',
        ),
      ]),
      ...tab(g, 'Your shopping lists and the things you buy every time.', [
        ...add(
          g,
          'Add to groceries',
          'Put something on a list for your next trip.',
        ),
        if (desktop) ...[
          _step(
            g,
            'grocery-next-trip',
            'Next trip',
            'Your next list: what’s left to get, what’s in the cart and about '
                'what it’ll cost.',
          ),
          _step(
            g,
            'grocery-usual',
            'Usual items',
            'What you buy every time, ready to add to a list.',
          ),
          _step(
            g,
            'grocery-your-lists',
            'Your lists',
            'Every open list. Edit them or start a new one from its header.',
          ),
        ] else ...[
          _step(
            g,
            'grocery-places',
            'Groceries’ pages',
            'Start a new list, or open your usual items.',
          ),
          _step(
            g,
            'grocery-list',
            'A list',
            'Each open list with how much is in the cart. Open it to tick '
                'things off.',
          ),
          // The sample has a list done and one archived.
          _step(
            g,
            'grocery-closed-lists',
            'Done and archived',
            'Lists you finished or put away.',
          ),
        ],
      ]),
      ...tab(m, 'What you eat, what you plan to cook, and your recipes.', [
        ...add(m, 'Log what you ate', 'Log a meal or a snack.'),
        _step(
          m,
          'meals-today',
          'What I ate today',
          'Today’s meals, their calories and macros, against your daily '
              'target.',
        ),
        _step(
          m,
          'meals-week',
          'This week',
          'What you ate each day this week, and the average.',
        ),
        if (desktop) ...[
          _step(
            m,
            'meals-prep',
            'Meal prep',
            'Dishes you plan to cook, and for which days.',
          ),
          _step(
            m,
            'meals-dishes',
            'Recipes',
            'Your recipes and their ingredients.',
          ),
        ] else
          _step(
            m,
            'meals-places',
            'Meals’ pages',
            'Meal prep, recipes and your ingredients.',
          ),
      ]),
      ...tab(
        l,
        'Courses and skills you’re learning, and how far along you are.',
        () {
          final now = _step(
            l,
            'life-learning-now',
            'Now learning',
            'How far along you are with each.',
          );
          final next = _step(
            l,
            'life-learning-up-next',
            'What’s next',
            'What’s lined up, by date.',
          );
          return [
            ...add(
              l,
              'Add a learning goal',
              'Add something you want to learn.',
            ),
            _step(
              l,
              'life-learning-doing',
              'In progress',
              'What you’re learning now.',
            ),
            _step(
              l,
              'life-learning-next',
              'Next date',
              'The next date you set for something you’re learning.',
            ),
            _step(
              l,
              'life-learning-waiting',
              'Not started',
              'What’s lined up and not begun yet.',
            ),
            _step(
              l,
              'life-learning-finished',
              'Finished',
              'Everything you’ve finished.',
            ),
            // Stacked, what's next comes first.
            if (wide) ...[now, next] else ...[next, now],
            _step(
              l,
              'life-learning-list',
              'All learning',
              'Everything you’re learning or finished, with a filter and '
                  'search.',
            ),
          ];
        }(),
      ),
      ...tab(b, 'Books you’re reading and want to read.', [
        ...add(b, 'Add a book', 'Add a book you’re reading or want to read.'),
        _step(b, 'life-books-doing', 'Reading', 'Books open right now.'),
        _step(
          b,
          'life-books-waiting',
          'On your list',
          'Books you haven’t started yet.',
        ),
        _step(
          b,
          'life-books-finished',
          'Finished',
          'Books you’ve finished, this year and all time.',
        ),
        _step(
          b,
          'life-books-now',
          'Reading now',
          'How far along you are in each book.',
        ),
        _step(
          b,
          'life-books-up-next',
          'Up next',
          'What you plan to read next.',
        ),
        _step(
          b,
          'life-books-list',
          'Your books',
          'Every book, with a filter and search.',
        ),
      ]),
      ...tab(cr, 'Job applications: where each stands and what’s next.', () {
        final stands = _step(
          cr,
          'life-career-stands',
          'Where they stand',
          'Your applications by stage.',
        );
        final steps = _step(
          cr,
          'life-career-steps',
          'Next steps',
          'Interviews, deadlines and follow-ups coming up.',
        );
        return [
          ...add(
            cr,
            'Add an application',
            'Add a job you’re applying for or saved.',
          ),
          _step(
            cr,
            'life-career-active',
            'Active',
            'Applications still open, and how many are saved but not sent.',
          ),
          _step(
            cr,
            'life-career-interviewing',
            'Interviewing',
            'Applications at an interview or assessment.',
          ),
          _step(
            cr,
            'life-career-next',
            'Next step',
            'The next step on any application.',
          ),
          _step(
            cr,
            'life-career-followups',
            'Follow-ups due',
            'Follow-ups past their date.',
          ),
          // Stacked, the next steps come first.
          if (wide) ...[stands, steps] else ...[steps, stands],
          _step(
            cr,
            'life-career-list',
            'Your applications',
            'Every application, with a filter, its stage and search.',
          ),
        ];
      }()),
    ],
  );
}

/// Where the profile stands with Groups, for the Groups tour's lead: it has
/// a group of its own (no lead), it's connected with none yet, or it isn't
/// connected.
enum GroupsStart { own, none, signIn }

/// Groups' tour: the sample's groups, then every tab of its Household and
/// its cards, about 44 steps on Windows and 40 on a phone. Every profile
/// tours the sample; a profile with no group starts on its lead
/// ([sectionLead]). It opens on the groups and opens the Household from
/// there, as a profile with several groups does (picked 21 Dec). [grid] is a
/// Windows window
/// wide enough for the cards' grid, and [split] one wide enough for Polls &
/// Questions and Notes to open beside their list. A tab's steps are only the
/// cards the sample draws there, since a tab not open yet can't be measured:
/// its step counts the rest of its chapter. The sample has no finished
/// plans, taken places, open codes or changes waiting, so those cards aren't
/// in it.
GuidedTour groupsTour({
  required bool desktop,
  bool grid = true,
  bool split = true,
}) {
  final wide = desktop && grid;
  const yg = 'Your groups';
  const gr = 'Groups', h = 'Home', pay = 'Payments', pl = 'Plans';
  const tk = 'Tasks', po = 'Polls & Questions', n = 'Notes', hi = 'History';
  const r = 'My Records', mg = 'Manage Group';
  TourStep open(String t, String body) => _open(t, 'groups-tab-$t', t, body);
  final plan = _step(
    pl,
    'group-plan',
    'Your plans',
    'Each plan with its target and how far along it is. Open one for its '
        'lists, planned spending and who keeps the money.',
  );
  final expenses = _step(
    h,
    'group-expenses',
    'Shared expenses',
    'What the group bought, newest first, with your part after refunds. Open '
        'one for who paid and whose part.',
  );
  final everyone = _step(
    h,
    'group-everyone',
    'Everyone',
    'What each pair owes now, or where each person stands. Open a row to see '
        'how it adds up.',
  );
  final newPlan = _step(
    pl,
    'group-new-plan',
    'New plan',
    'Start a plan for something the group wants to spend on.',
  );
  final people = _step(
    mg,
    'group-people',
    'Everyone in this group',
    'Everyone in the group and their role. Open someone for what’s between '
        'you.',
  );
  final about = _step(
    mg,
    'group-about',
    'This group',
    'The group’s name and picture. Leaving or archiving never erases records '
        'or clears balances.',
  );
  final admins = _step(
    mg,
    'group-admins',
    'Admins',
    'Who runs the group with the main admin.',
  );
  final roles = _step(
    mg,
    'group-roles',
    'What each role can do',
    'What the main admin, admins, members and people who aren’t registered '
        'can each do.',
  );
  final invitations = _step(
    mg,
    'group-invitations',
    'Email invitations',
    'Invitations sent to one Google account in the last seven days.',
  );
  final tools = _step(
    mg,
    'group-tools-card',
    'Tools',
    'What this group keeps besides its bills: Lists, Tasks, Plan, Notes and '
        'Polls & Questions. Admins turn them on and off.',
  );
  final can = _step(
    mg,
    'group-can',
    'What you can do',
    'Rename the group, remove someone, archive it, leave it, or make someone '
        'else the main admin. Each needs a connection.',
  );
  return GuidedTour(
    id: SectionTours.groups,
    label: sampleLabel,
    steps: [
      _step(
        yg,
        'groups-start',
        'Create or join',
        'Start a group and add people, or join one with a code someone sent '
            'you. $sampleSentence',
      ),
      _step(
        yg,
        'groups-earlier',
        'Archived or left',
        'Groups you archived or left. Their records stay here.',
      ),
      TourStep.tapThrough(
        chapter: yg,
        target: 'groups-open',
        title: 'Open a group',
        body:
            'Each group says where you stand in it; its ⋯ makes it the one '
            'that opens first. Open one for its tabs.',
        action: 'Open Household',
      ),
      _step(
        gr,
        'groups-tabs',
        'Groups’ tabs',
        'Home has where you stand and the group’s expenses, Payments the '
            'payments between members, Plans what the group plans to spend '
            'on, Tasks who’s doing what, Polls & Questions what the group is '
            'deciding, Notes the pages it keeps, History everything that '
            'happened, My Records how it matches your own records, and Manage '
            'Group its people and tools.',
      ),
      _step(
        gr,
        'groups-switcher',
        'Your group',
        'The group on screen. Open it to see what the group is about, switch '
            'groups, see them all, create one or join one with a code.',
      ),
      _step(
        gr,
        'groups-actions',
        'Log from here',
        'Add a shared expense, or log a payment between members. Each opens '
            'the same form as New.',
      ),
      _step(
        h,
        'group-standing',
        'Where you stand',
        'Overall, whether you owe or are owed in this group, and with each '
            'person. The ⓘ shows how it’s worked out.'
            '${desktop ? '' : ' Needs you, at its foot, lists what’s waiting for you.'}',
      ),
      _step(
        h,
        'group-needs',
        'Needs you',
        'Payments to confirm, tasks due, repeating bills ready to add and polls '
            'to vote on, most pressing first.',
      ),
      // A stacked Windows window puts Everyone above the expenses.
      if (wide || !desktop) ...[
        expenses,
        everyone,
      ] else ...[
        everyone,
        expenses,
      ],
      _step(
        h,
        'group-tools',
        'Tools and repeating bills',
        'Plans, Tasks, Polls & Questions, Notes and Repeating bills at a '
            'glance. Each row opens its tab.',
      ),
      _step(
        h,
        'group-over-time',
        'Shared over time',
        'What the group spent each month, refunds subtracted.',
      ),
      _step(
        h,
        'group-charts',
        'Charts',
        'Open Charts for what the group spent each month.',
      ),
      open(
        pay,
        'Payments between members, made elsewhere and logged here: what’s '
        'waiting for you, what’s waiting for others, and every one.',
      ),
      _step(
        pay,
        'group-waiting',
        'Waiting for you',
        'Payments someone logged to you. Confirm you received it; it counts '
            'once you do.',
      ),
      _step(
        pay,
        'group-waiting-others',
        'Waiting for others',
        'Logged, and not confirmed yet by the person who got it.',
      ),
      _step(
        pay,
        'group-payments',
        'Payments',
        'Every payment between members, newest first. Its menu opens it as a '
            'page.',
      ),
      open(
        pl,
        'What the group plans to spend on, with its lists, planned spending '
        'and shares, and lists outside a plan.',
      ),
      // A phone puts New plan first.
      if (desktop) ...[plan, newPlan] else ...[newPlan, plan],
      _step(
        pl,
        'group-lists',
        'Lists',
        'Things to buy and shopping lists that aren’t part of a plan. Open one '
            'to see what’s left.',
      ),
      ...planSteps(desktop: desktop, grid: grid),
      open(tk, 'Who’s doing what for the group, and by when.'),
      _step(
        tk,
        'group-tasks-add',
        'Add tasks',
        'Type a task, then who’s doing it, its priority and a date. Everyone '
            'in the group sees it.',
      ),
      // A phone has no week's counts.
      if (desktop)
        _step(
          tk,
          'group-tasks-week',
          'This week',
          'What’s late, what’s due this week, and how many are yours.',
        ),
      _step(
        tk,
        'group-tasks',
        'Tasks',
        'Every open task, by who’s doing it. Done ones fold away at the end.',
      ),
      open(po, 'Ask the group something, or let everyone vote.'),
      _step(
        po,
        'group-ask',
        'Ask the group',
        'Type what you want to know, then ask it as a question or make it a '
            'poll.',
      ),
      _step(
        po,
        'group-threads',
        'Threads',
        'Open polls and questions first; closed and answered ones fold away.',
      ),
      if (desktop && split)
        _step(
          po,
          'group-thread',
          'The open thread',
          'The poll or question you pick opens here, with its answers or '
              'votes.',
        ),
      open(n, 'Pages the group keeps: quotes, numbers and links.'),
      _step(
        n,
        'group-pages',
        'Pages',
        'Every page, pinned ones first. Search them or start a new one.',
      ),
      if (desktop && split)
        _step(
          n,
          'group-page',
          'The open page',
          'The page you pick opens here. It saves as you type.',
        ),
      open(hi, 'Everything that happened in this group, newest first.'),
      _step(
        hi,
        'group-history',
        'What happened',
        'Expenses, payments, changes and tool updates, on the day they '
            'happened. Filter by kind; its menu opens it as a page or copies '
            'the group’s history.',
      ),
      open(
        r,
        'How this group’s expenses and payments match your own records in '
        'Money. Only you can see it.',
      ),
      _step(
        r,
        'group-compare',
        'This group and me',
        'Your balance in this group beside what your own records count.',
      ),
      _step(
        r,
        'group-look',
        'Needs a look',
        'Expenses and payments that changed since you added them, or aren’t in '
            'your records yet.',
      ),
      _step(
        r,
        'group-records',
        'Check against my records',
        'Each of the group’s expenses and payments, and whether your records '
            'have it. Nothing here goes to the group.',
      ),
      _step(
        r,
        'group-earlier',
        'Earlier checks',
        'Checks from before you restored a backup. Look again if they still '
            'matter.',
      ),
      open(
        mg,
        'The group’s people, admins and tools, and what you can change.',
      ),
      if (wide) ...[
        _step(
          mg,
          'group-invite',
          'Invite someone',
          'Make an invite code and link, or send an email invitation. Anyone '
              'signed in with a code joins at once, for 7 days.',
        ),
        _step(
          mg,
          'group-add-person',
          'Add a person',
          'Someone who isn’t registered. You log and answer payments for them, '
              'and they can take their place later.',
        ),
        people,
        about,
        admins,
        roles,
        tools,
        can,
        invitations,
      ] else ...[
        // A stacked window has no invite cards without open codes; a phone
        // has its two buttons instead.
        if (!desktop)
          _step(
            mg,
            'group-invite-add',
            'Invite or add',
            'Invite someone with a code and a link, or add a person who isn’t '
                'registered.',
          ),
        people,
        roles,
        invitations,
        about,
        admins,
        tools,
        can,
      ],
    ],
  );
}

/// A plan's own steps (milestone 4, revised 22 Dec): House renovation's
/// page, paid over months, card by card, then its monthly report, in
/// [chapter]. The Groups tour's Plans chapter opens the page with
/// [opening] first; a plan's compass starts on the page already
/// ([planTour]). The report opens as a page, so Back on its first step
/// closes it. [grid] is a Windows window wide enough for the page's grid.
List<TourStep> planSteps({
  required bool desktop,
  bool grid = true,
  String chapter = 'Plans',
  bool opening = true,
  String firstWords = '',
}) {
  final p = chapter, r = chapter;
  final table = _step(
    p,
    'plan-table',
    'Everything in this plan',
    'What’s still to buy, at its estimates, and the expenses tagged to the '
        'plan. Only tagged expenses count as spent.',
  );
  final spending = _step(
    p,
    'plan-lines',
    'Planned spending',
    'The big costs the plan expects, against its target.',
  );
  return [
    if (opening)
      TourStep.tapThrough(
        chapter: p,
        target: 'group-plan-months',
        title: 'A plan paid over months',
        body:
            'Its purchases go on cards, pay later and a loan, and everyone puts '
            'in their share month by month. Open it.',
        action: 'Open House renovation',
        opens: true,
      ),
    _step(
      p,
      'plan-progress',
      'Progress',
      'How far along it is: what’s spent and still planned against the '
          'target, and what members have put in. The ⓘ shows how it’s '
          'worked out.$firstWords',
    ),
    _step(
      p,
      'plan-shares',
      'Planned shares',
      'Each person’s planned share, and what’s recorded from them so far.',
    ),
    _step(
      p,
      'plan-accounts',
      'Payment accounts',
      'Cash, and each card, pay later and loan its purchases go on, with '
          'what each comes to this month. A month is ticked Paid once it’s '
          'paid.',
    ),
    _step(
      p,
      'plan-keepers',
      'Who keeps the money',
      'The plan’s cash, by keeper: what members gave them, their own and the '
          'loan, less what they spent on it. The plan itself holds nothing.',
    ),
    _step(
      p,
      'plan-budgets',
      'Budgets',
      'What can go on each account, or each person’s items, what’s spent at '
          'the chosen items’ prices, and what’s left.',
    ),
    _step(
      p,
      'plan-lists',
      'Its lists',
      'The plan’s lists of things to buy. What’s still to buy counts as '
          'still planned.',
    ),
    // Stacked, the table comes before Planned spending.
    if (desktop && grid) ...[spending, table] else ...[table, spending],
    _step(
      p,
      'plan-edit',
      'Edit plan',
      'Admins change its target, shares, keepers and months here.',
    ),
    TourStep.tapThrough(
      chapter: r,
      target: 'plan-report-open',
      title: 'Monthly report',
      body: 'The plan month by month, the way a spreadsheet lays it out.',
      action: 'Open the report',
      opens: true,
    ),
    if (desktop)
      _step(
        r,
        'plan-report',
        'Month by month',
        'A column a month, this one tinted: spending by how it’s paid, Money '
            'in and each member’s part, what’s left each month, then the '
            'running balance. A month below zero shows the keeper covering '
            'it.',
      )
    else ...[
      _step(
        r,
        'report-switcher',
        'One month at a time',
        'Move between months, come back to this one, or see the whole plan.',
      ),
      _step(
        r,
        'report-wide',
        'Wide view',
        'The Windows table, to pinch and move around.',
      ),
      _step(
        r,
        'report-spending',
        'Spending by how it’s paid',
        'Cash, each account and the loan that month, then the total. Open '
            'one for its items.',
      ),
      _step(
        r,
        'report-money-in',
        'Money in',
        'What members put in that month, and each one’s part.',
      ),
      _step(
        r,
        'report-remaining',
        'Remaining balance',
        'What’s left that month, in all and per member, then the running '
            'balance. Below zero, the keeper covers it.',
      ),
    ],
  ];
}

/// The tour a plan's compass starts (id `plan`, revised 22 Dec): the sample's
/// House renovation, opened where my plan was, and the same steps as the
/// Groups tour's Plans chapter from there on: 11 on Windows and 15 on a
/// phone.
GuidedTour planTour({required bool desktop, bool grid = true}) => GuidedTour(
  id: SectionTours.plan,
  label: sampleLabel,
  steps: planSteps(
    desktop: desktop,
    grid: grid,
    opening: false,
    firstWords: ' This is a sample plan; yours comes back when the tour ends.',
  ),
);
