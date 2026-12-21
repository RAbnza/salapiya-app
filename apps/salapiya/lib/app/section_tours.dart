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

  /// The tour id of [section], or null while it has none (Groups and Life
  /// until milestone 4).
  static String? of(AppDestination section) => switch (section) {
    AppDestination.money => money,
    AppDestination.debts => debts,
    AppDestination.overview => overview,
    AppDestination.history => history,
    _ => null,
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
      _step(
        f,
        'files-list',
        'Your files',
        'Every file and the record it’s on. Filter the list from its corner.',
      ),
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

/// The Overview's tour (Windows only): every tab and its cards, about 20
/// steps. [shown] is its tabs on show, by label; while the sample shows,
/// Life and Groups aren't among them (milestone 4 adds them).
GuidedTour overviewTour({required List<String> shown}) {
  const s = 'Summary', sp = 'Spending', d = 'Debts & Dues';
  const a = 'Accounts & Activity';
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
        'Log an expense, income, a transfer or a debt payment. Each opens the '
            'same form as New.',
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
/// Money and Debts.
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
