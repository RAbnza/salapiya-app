import '../design_system/cue.dart';
import '../design_system/theme.dart';
import '../features/finance/presentation/financial_review.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import '../app/demo_routes.dart';
import '../app/overview_cards.dart' show civilLabel;
import '../app/overview_data.dart'
    show
        DebtProgress,
        addCivilDays,
        debtRecord,
        budgetPeriodOn,
        monthEnd,
        monthStart,
        overviewDebtProgress;
import 'card_data.dart';
import 'credit_data.dart';
import 'months_offered.dart';
import '../shared/group_plan_money.dart' show PlanMonth;
import 'debt_data.dart' show debtPaymentRows;
import 'form_mechanics.dart';
import 'money_details.dart' show openMoneyRecord;
import '../design_system/kit/kit.dart'
    show
        formHelp,
        AdaptiveRow,
        MoneyAmount,
        AppButton,
        LabelAmount,
        AmountField,
        BesideFields,
        AppIconButton,
        AppIconButtonVariant,
        CardLink,
        CompactForm,
        DateField,
        FieldInput,
        FormMoreDetails,
        InlineNotice,
        OptionPicker,
        PickerOption,
        PickerStyle,
        SectionPage,
        SurfaceCard;
import '../design_system/kit/review.dart';
import 'money_data.dart' show periodHeading;
import 'planning_data.dart' show lastDay;
import '../local/finance_domain.dart';
import '../local/local_finance_controller.dart';
import '../p0/exact_money.dart';

/// Rules that name no field, and the field each is about, so the problem
/// shows there in red. A test holds these to the rules' own words.
const nativeRuleFields = [
  ('Choose an active account', 'account'),
  ('on this payment or still due', 'amount'),
  ('more than is left on this payment', 'paymentRow'),
  ('Choose a payment in the current schedule', 'paymentRow'),
  ('applied to due dates', 'paymentRow'),
  ('Choose a payment from this debt’s current schedule', 'paymentRow'),
  ('The amount must equal what lowers your debt', 'amount'),
  ('on or after the day this debt started', 'date'),
  ('This debt is closed', 'debt'),
  ('The payoff amount must equal', 'reduction'),
  ('more than is left to break down', 'reduction'),
  ('Choose a payment logged on this debt', 'payment'),
  ('Confirm the payoff amount', 'verified'),
  ('Confirm these dates and amounts', 'verified'),
  ('Confirm this charge or waiver', 'verified'),
  ('Principal left can’t be more', 'outstandingPrincipal'),
  ('fee taken out up front must be less', 'withheld'),
  ('A waiver can’t be more', 'amount'),
  ('Choose an unpaid charge on this debt', 'chargeSource'),
  ('This waiver needs', 'waiver'),
  ('isn’t supported here', 'debt'),
  ('You already have a card with this name', 'name'),
  ('the day this card starts in Salapiya', 'date'),
  ('The date it posted can’t be before', 'postingDate'),
  ('more than is left to refund in this category', 'amount'),
  ('the period ends by the statement date', 'end'),
  ('The minimum due can’t be more', 'minimum'),
  ('Confirm this matches your statement', 'verified'),
  ('isn’t already matched to a statement', 'activity'),
  ('Confirm this is on the statement', 'verified'),
  ('Choose a statement and a payment on this card', 'date'),
  ('Confirm your card issuer applied it', 'verified'),
  ('Choose a purchase on this card', 'purchase'),
  ('Enter principal, interest and fee together', 'principal'),
  ('must add up to the plan’s total', 'principal'),
  ('This purchase already has an installment plan', 'purchase'),
  ('Choose a plan and a matched payment', 'plan'),
  ('Choose a payment in this plan', 'row'),
  ('on this installment or on the matched payment', 'amount'),
  ('Enter 1 to 120 payments', 'schedule'),
  ('Put each payment on its own line', 'schedule'),
  ('List the payments in date order', 'schedule'),
  ('What’s already paid can’t be more', 'schedule'),
  ('A one-time payment has exactly one date', 'schedule'),
  ('A budget covers 1 to 366 days', 'lastDay'),
  ('Choose what counts as spending', 'basis'),
  ('already has a budget for some of these dates', 'start'),
  ('already has a repeating budget', 'start'),
  ('for some of these dates, maybe an archived one', 'start'),
  ('A new repeating budget starts on its first day', 'start'),
  ('Choose this goal’s status', 'status'),
  ('Release the money set aside', 'status'),
  ('Enter an amount to move', 'amount'),
  ('Choose two different places', 'amount'),
  ('You can set aside more only', 'amount'),
  ('Choose a time zone from the list', 'timezone'),
  ('Choose dates up to 366 days apart', 'through'),
  ('Enter how often it repeats', 'interval'),
  ('Choose at least one day of the week', 'weekdays'),
  ('Choose a day of the month', 'monthDay'),
  ('The end date can’t be before', 'end'),
  ('Enter 1 to 10,000 times', 'count'),
  ('This start date is too far back', 'start'),
  ('That’s more than 500 dates', 'through'),
  ('Choose a recurring item', 'rule'),
  ('Choose the type of item', 'recurringKind'),
  ('A change starts on a future date', 'start'),
  ('This link was already removed', 'link'),
  ('Only an active recurring item can add dates', 'rule'),
  ('Add this date to Upcoming first', 'logicalDate'),
  ('so it can’t change', 'logicalDate'),
  ('Remove the records linked to this date first', 'amount'),
  ('so it can’t take a record', 'logicalDate'),
  ('Choose income for an income item', 'actual'),
  ('more than this date expects', 'amount'),
];

/// Where a rule's field shows on a form that asks for it differently.
const _shownFields = {'endExclusive': 'lastDay'};

class FinanceInput {
  const FinanceInput(
    this.key,
    this.label, {
    this.value = '',
    this.options,
    this.lines = 1,
    this.help,
    this.info,
    this.required = false,
    this.money = false,
    this.signed = false,
    this.optional = false,
    this.more = false,
    this.zeroHint = false,
  });
  final String key, label, value;
  final Map<String, String>? options;
  final int lines;
  final String? help;

  /// What the field does, behind the ⓘ (§6).
  final String? info;
  final bool required;

  /// An amount field, whatever its label says.
  final bool money;

  /// An amount that may have a minus sign.
  final bool signed;

  /// A date that can stay empty.
  final bool optional;

  /// Goes under "More details".
  final bool more;

  /// An amount where empty means zero: "0.00" is its hint, and the form
  /// sends 0.00 for it when it's left empty (0.9, §6).
  final bool zeroHint;

  /// The same input under another label, e.g. a shared account field.
  FinanceInput as(
    String label, {
    bool required = false,
    bool more = false,
    String? value,
  }) => FinanceInput(
    key,
    label,
    value: value ?? this.value,
    options: options,
    lines: lines,
    help: help,
    required: required,
    more: more,
  );
}

/// Plain-language payment schedule questions. [editing] revises the dates of
/// an existing schedule; amounts are set while creating it, or later through
/// Update amounts. The payments always add up to the debt.
List<FinanceInput> debtCadenceInputs({
  required bool editing,
  required bool embedded,
  bool alreadyPaying = false,
}) {
  // A new schedule asks this first (0.8, R6): one payment needs only its
  // date; several asks how often, how many and how they're split.
  final payBack = FinanceInput(
    'payBack',
    'One payment or several?',
    help: embedded ? 'Optional. You can add the schedule later.' : null,
    options: {
      'once': 'One payment',
      'several': 'Several',
      if (embedded) '': 'Not now',
    },
  );
  final frequency = FinanceInput(
    'frequency',
    'How often do you pay?',
    options: {
      if (editing) '': 'No repeating pattern · dates listed below',
      if (editing) 'once': 'One payment',
      'weekly': 'Weekly',
      'monthly': 'Monthly',
      'yearly': 'Yearly',
      'custom': 'Custom',
    },
  );
  const interval = FinanceInput(
    'intervalDays',
    'Pay every how many days?',
    help: 'For example, type 14 for every two weeks.',
  );
  const firstDue = FinanceInput('firstDue', 'When is your next payment due?');
  const count = FinanceInput(
    'installmentCount',
    'How many payments are left?',
    required: true,
    help: 'Count from the next payment, for example 12. Up to 120.',
  );
  // The same amount each time first: the lender's amount, as the
  // statement says it (0.9, §4).
  const split = FinanceInput(
    'splitMode',
    'How are the payments split?',
    value: 'equal',
    options: {
      'equal': 'The same amount each time',
      'divide': 'Divide evenly',
      'varied': 'Different amount each time',
    },
  );
  const each = FinanceInput(
    'installmentAmount',
    'How much is each payment?',
    required: true,
    money: true,
    help: 'As your lender’s statement says it.',
  );
  // A debt I'm already paying (0.9, §3) asks what the lender's papers say,
  // in their order: the amount, payments in all, how many are made, and
  // when the next is due. Payments left are worked out, and the payments
  // are always the same amount each time, any of them changeable.
  if (alreadyPaying) {
    return [
      payBack,
      frequency,
      interval,
      each,
      const FinanceInput(
        'paymentsInAll',
        'How many payments in all?',
        required: true,
        help: 'As your lender’s papers say it, for example 12.',
      ),
      const FinanceInput(
        debtPaymentsBeforeKey,
        'How many have you already paid?',
        required: true,
        help: 'Payments made before you started tracking. Enter 0 if none.',
      ),
      count,
      split,
      firstDue,
    ];
  }
  return [
    if (!editing) payBack,
    frequency,
    interval,
    firstDue,
    if (!editing) ...[count, split, each],
  ];
}

/// Add a debt's first question (0.9, §3, picked 11 December 2026). A new
/// loan opens Log a new loan; one I'm already paying stays on this form.
const debtStartInput = FinanceInput(
  'debtStart',
  'Is this a new loan, or one you’re already paying?',
  required: true,
  help: 'A new loan opens Log a new loan.',
  options: {'new': 'A new loan', 'paying': 'Already paying'},
);

/// What each split does, under its label in the radio list (0.9, §4).
const debtSplitDescriptions = {
  'equal': 'Type your lender’s amount. The last payment takes what’s left.',
  'divide': 'Each payment rounded up to the centavo; the last one is smaller.',
  'varied': 'Type the amount of every payment.',
};

/// A date as forms, review and their notes write it: "14 Dec 2026", the
/// same as `DateField` (picked 11 December 2026). Lists and cards keep
/// `civilLabel`'s "Mon, 14 Dec". Anything that isn't a date shows as given.
String formDay(String date) {
  final day = DateTime.tryParse(date);
  return day == null ? date : DateField.format(day);
}

/// A record in a picker: its name and date.
String recordChoice(LocalRevision r) =>
    '${r.title} · ${DateField.format(DateTime.parse(r.date))}';

Map<String, String> financeChoices(LocalSnapshot s, Set<String> types) => {
  for (final r in s.current.where((r) => types.contains(financeType(r))))
    r.id: recordChoice(r),
};

/// Each form's title, where Money, Saved drafts and the pages open it.
const formTitles = {
  'creditCard': 'Add a card',
  // A pay-later account is a card underneath (16.7, R20); `payLater` opens
  // Add a card's form as it.
  'payLater': 'Add a pay-later account',
  'cardPayment': 'Log a card payment',
  'cardFee': 'Log a card fee',
  'cardInterest': 'Log card interest',
  'cardRefund': 'Log a card refund',
  'cardAuthorization': 'Log a pending charge',
  'statement': 'Add a statement',
  'statementLink': 'Match activity to a statement',
  'cardAllocation': 'Match a payment to a statement',
  'installment': 'Add an installment plan',
  'installmentApplication': 'Match a payment to an installment',
  'budget': 'Add a budget',
  'budgetPeriod': 'Change only this period',
  'recordDetails': 'Edit details',
  'savingsGoal': 'Add a goal',
  'reservation': 'Set money aside',
  'savingsReallocation': 'Move to another goal',
  'recurrence': 'Add a recurring item',
  'recurrenceGenerate': 'Add to Upcoming',
  'occurrenceOverride': 'Change or skip a date',
  'recurrenceLink': 'Link a record',
  'recurrenceUnlink': 'Remove a link',
  'fileDetach': 'Archive file link',
};

/// What `payLater` opens Add a card's form with: a pay-later account
/// offering every quick choice of months until some are unticked.
const payLaterInitial = {'cardKind': 'later', 'terms': '1,3,6,12,24'};

/// The saved state's title, per form: the record in the past tense, as
/// Money's forms say it (§7).
const savedTitles = {
  'debtPayment': 'Debt payment logged',
  'debtImport': 'Debt added',
  'borrowing': 'New loan logged',
  'debtClassification': 'Payment broken down',
  'debtPayoff': 'Early payoff logged',
  'debtAdjustment': 'Lender charge or waiver logged',
  'debtSchedule': 'Schedule saved',
  'creditCard': 'Card added',
  'cardPurchase': 'Card purchase logged',
  'cardPayment': 'Card payment logged',
  'cardFee': 'Card fee logged',
  'cardInterest': 'Card interest logged',
  'cardRefund': 'Card refund logged',
  'cardAuthorization': 'Pending charge logged',
  'statement': 'Statement added',
  'statementLink': 'Activity matched to a statement',
  'cardAllocation': 'Payment matched to a statement',
  'installment': 'Installment plan added',
  'installmentApplication': 'Payment matched to an installment',
  'budget': 'Budget added',
  'budgetPeriod': 'This period’s limit changed',
  'recordDetails': 'Details changed',
  'savingsGoal': 'Goal added',
  'reservation': 'Money set aside',
  'savingsReallocation': 'Moved to another goal',
  'recurrence': 'Recurring item added',
  'recurrenceGenerate': 'Added to Upcoming',
  'occurrenceOverride': 'Date changed',
  'recurrenceLink': 'Record linked',
  'recurrenceUnlink': 'Link removed',
  'fileDetach': 'File link archived',
};

/// Time zones a recurring item can use.
const recurringTimeZones = [
  'Asia/Manila',
  'Asia/Singapore',
  'Asia/Hong_Kong',
  'Asia/Tokyo',
  'Asia/Dubai',
  'Australia/Sydney',
  'Europe/London',
  'America/New_York',
  'America/Los_Angeles',
  'UTC',
];

/// What a debt's type reads as.
const debtTypeLabels = {
  'personal_loan': 'Personal loan',
  'installment_loan': 'Installment loan',
  'bnpl': 'Buy now pay later',
  'flexible_manual': 'Flexible credit',
};

/// What Edit details opens with (0.8, rule R5): the record, the version of
/// its details it starts from, and its labels as they read now.
Map<String, String> detailsInitial(
  LocalSnapshot s,
  String kind,
  String record,
) => {
  'recordKind': kind,
  'record': record,
  'version': '${recordDetailsOf(s, kind, record)?.number ?? 0}',
  'date': civilToday(),
  for (final e in (recordLabels(s, kind, record) ?? const {}).entries)
    e.key: e.value.trim(),
  if (kind == 'card' && isPayLater(cardRecord(s, record))) 'cardKind': 'later',
};

/// A card's or a pay-later account's months offered and bill day (16.7,
/// R20): in Add a pay-later account and in Edit details.
const creditTermInputs = [
  FinanceInput(
    'terms',
    'Months it offers',
    help:
        'Untick the ones it doesn’t offer, or add another with Custom. Each '
        'purchase on it picks one of these.',
  ),
  FinanceInput(
    'billDay',
    'Bills due on day',
    help: 'The day of the month. Leave it blank if it changes.',
  ),
];

/// The Edit details form: only the labels this kind of record has.
List<FinanceInput> detailsInputs(String kind, {bool later = false}) => [
  FinanceInput('name', switch (kind) {
    'debt' => 'Debt name',
    'card' => 'Card name',
    'account' => 'Account name',
    _ => 'Category name',
  }, required: true),
  if (kind == 'debt') ...[
    const FinanceInput('lender', 'Lender', required: true),
    const FinanceInput(
      'debtType',
      'Type',
      required: true,
      options: debtTypeLabels,
    ),
  ],
  if (kind == 'card') ...[
    FinanceInput('issuer', later ? 'Provider' : 'Issuer', required: true),
    ...creditTermInputs,
  ],
  if (kind == 'account') const FinanceInput('institution', 'Bank or provider'),
  if (kind != 'category') const FinanceInput('notes', 'Notes', lines: 3),
  const FinanceInput(
    'reason',
    'Why (optional)',
    help: 'It shows in Edit history with the earlier details.',
  ),
];

List<FinanceInput> financeInputs(
  LocalSnapshot s,
  String op, {
  bool editing = false,
  String recordKind = '',
  bool later = false,
}) {
  if (op == 'recordDetails') return detailsInputs(recordKind, later: later);
  FinanceInput ref(
    String key,
    String label,
    Set<String> types, {
    bool required = false,
  }) => FinanceInput(
    key,
    label,
    required: required,
    options: financeChoices(s, types),
  );
  final card = FinanceInput(
    'card',
    'Card',
    required: true,
    options: {
      for (final r in s.current.where((r) => financeType(r) == 'creditCard'))
        r.id: r.title,
    },
  );
  final debt = FinanceInput(
    'debt',
    'Debt',
    required: true,
    options: {
      for (final r in s.current.where(
        (r) => const {'debtImport', 'borrowing'}.contains(financeType(r)),
      ))
        r.id: r.title,
    },
  );
  final goal = ref('goal', 'Goal', {'savingsGoal'}, required: true);
  final rule = FinanceInput(
    'rule',
    'Recurring item',
    required: true,
    options: {
      for (final r in s.revisions.where((r) => financeType(r) == 'recurrence'))
        r.id: r.title,
    },
  );
  const amount = FinanceInput('amount', 'Amount', required: true, money: true);
  final category = FinanceInput(
    'category',
    'Expense category',
    value: 'category-food',
    options: {
      for (final c in s.categories.where((c) => c.kind == 'expense'))
        c.id: c.name,
    },
  );
  final account = FinanceInput(
    'account',
    'Actual cash account',
    options: {
      for (final a in s.accounts.where((a) => !a.archived)) a.id: a.name,
    },
  );
  const lenderConfirmed = FinanceInput(
    'verified',
    'Confirmed with your lender',
    value: 'false',
    options: {'false': 'Not yet', 'true': 'I confirmed this with my lender'},
  );
  FinanceInput confirmed(String label) => FinanceInput(
    'verified',
    label,
    value: 'false',
    options: const {'false': 'Not yet', 'true': 'Yes'},
  );
  const basis = FinanceInput(
    'basis',
    'What counts',
    value: 'net',
    more: true,
    info: 'Refunds lower your spending in the first choice, not the second.',
    options: {
      'net': 'Spending after refunds',
      'gross': 'Spending before refunds',
    },
  );
  const budgetStatus = FinanceInput(
    'status',
    'Status',
    value: 'active',
    options: {'active': 'Active', 'archived': 'Archived'},
  );
  // How a budget repeats (0.8, rule R2). Each pattern shows its own fields.
  const repeats = {
    'monthly': 'Every month',
    'twiceMonthly': 'Twice a month',
    'weekly': 'Every week',
    'everyDays': 'Every few days',
  };
  final monthDays = {
    for (var d = 1; d <= 30; d++) '$d': '$d',
    '31': 'Last day of the month',
  };
  final pattern = [
    FinanceInput('day', 'On day', value: '1', options: monthDays),
    FinanceInput(
      'dayA',
      'First day each month',
      value: '15',
      options: monthDays,
    ),
    FinanceInput(
      'dayB',
      'Second day each month',
      value: '31',
      options: monthDays,
    ),
    const FinanceInput(
      'weekday',
      'Starts each',
      value: '1',
      options: {
        '1': 'Monday',
        '2': 'Tuesday',
        '3': 'Wednesday',
        '4': 'Thursday',
        '5': 'Friday',
        '6': 'Saturday',
        '7': 'Sunday',
      },
    ),
    const FinanceInput(
      'days',
      'Every how many days',
      value: '14',
      help: 'For example, 14 for every two weeks. Up to 366.',
    ),
  ];
  const ends = FinanceInput(
    'end',
    'Ends',
    optional: true,
    help: 'Leave this blank to keep it repeating.',
  );
  final fields = switch (op) {
    'fileDetach' => [
      ref('file', 'File', {'financialFile'}, required: true),
      const FinanceInput('reason', 'Why you’re archiving this link'),
    ],
    'budget' => [
      category.as('Category', required: true, value: ''),
      const FinanceInput('amount', 'Limit', required: true, money: true),
      if (!editing)
        const FinanceInput(
          'repeat',
          'Repeats',
          info: 'A repeating budget starts each new period by itself. Every period is compared with its own limit, and nothing carries over.',
          options: {'': 'Doesn’t repeat', ...repeats},
        ),
      FinanceInput(
        'start',
        'First day',
        value: monthStart(civilToday()),
        required: true,
      ),
      FinanceInput(
        'lastDay',
        'Last day',
        value: monthEnd(civilToday()),
        required: true,
      ),
      if (!editing) ...[...pattern, ends],
      basis,
      budgetStatus,
    ],
    'budgetSeries' => [
      const FinanceInput('amount', 'Limit', required: true, money: true),
      const FinanceInput(
        'repeat',
        'Repeats',
        required: true,
        info: 'A new pattern starts with the next period. Periods that already ended keep theirs.',
        options: repeats,
      ),
      ...pattern,
      const FinanceInput(
        'from',
        'Starting when?',
        required: true,
        info: 'Earlier periods keep the limit they had. Nothing changes what already ended.',
        options: {},
      ),
      ends,
      basis,
      budgetStatus,
    ],
    'budgetPeriod' => [
      const FinanceInput(
        'amount',
        'Limit for this period',
        required: true,
        money: true,
      ),
      const FinanceInput('reason', 'Why', required: true),
    ],
    'savingsGoal' => [
      const FinanceInput(
        'amount',
        'Target amount',
        required: true,
        money: true,
      ),
      const FinanceInput('targetDate', 'Target date', optional: true),
      const FinanceInput(
        'status',
        'Status',
        value: 'active',
        options: {
          'active': 'Active',
          'completed': 'Completed',
          'archived': 'Archived',
        },
      ),
    ],
    'reservation' => [
      goal,
      account.as('Account', required: true),
      const FinanceInput(
        'amount',
        'Total set aside from this account',
        required: true,
        money: true,
        info:
            'The money stays in the account. Enter 0.00 to release all of it.',
      ),
    ],
    'savingsReallocation' => [
      ref('fromGoal', 'From goal', {'savingsGoal'}, required: true),
      FinanceInput(
        'fromAccount',
        'From account',
        required: true,
        options: {for (final a in s.accounts) a.id: a.name},
      ),
      goal.as('To goal', required: true),
      account.as('To account', required: true),
      amount,
    ],
    'recurrence' => [
      const FinanceInput(
        'recurringKind',
        'Type',
        value: 'bill',
        options: {
          'bill': 'Bill',
          'subscription': 'Subscription',
          'income': 'Expected income',
        },
      ),
      const FinanceInput(
        'amount',
        'Expected amount',
        required: true,
        money: true,
      ),
      const FinanceInput(
        'frequency',
        'How often',
        value: 'monthly',
        options: {
          'daily': 'Every day',
          'weekly': 'Every week',
          'monthly': 'Every month',
        },
      ),
      const FinanceInput('weekdays', 'On these days', value: '1'),
      const FinanceInput('monthDay', 'Day of the month', value: '1'),
      const FinanceInput(
        'monthPolicy',
        'In shorter months',
        value: 'last_valid_day',
        options: {
          'last_valid_day': 'Use the last day',
          'skip': 'Skip that month',
        },
      ),
      FinanceInput('start', 'Starts', value: civilToday(), required: true),
      const FinanceInput(
        'interval',
        'Repeat every',
        value: '1',
        more: true,
        help: 'For example, 2 means every second day, week or month.',
      ),
      const FinanceInput('end', 'Ends on', optional: true, more: true),
      const FinanceInput(
        'count',
        'How many times',
        more: true,
        help: 'Leave this blank if it keeps going.',
      ),
      FinanceInput(
        'account',
        'Usual account',
        more: true,
        help: 'Forecasts use it. You still choose an account when you log it.',
        options: {'': 'Not set', ...?account.options},
      ),
      FinanceInput(
        'timezone',
        'Time zone',
        value: 'Asia/Manila',
        more: true,
        options: {for (final z in recurringTimeZones) z: z},
      ),
      const FinanceInput(
        'status',
        'Status',
        value: 'active',
        options: {'active': 'Active', 'archived': 'Archived'},
      ),
    ],
    'recurrenceGenerate' => [
      rule,
      FinanceInput('from', 'From', value: civilToday(), required: true),
      FinanceInput(
        'through',
        'Through',
        value: addCivilDays(civilToday(), 89),
        required: true,
      ),
    ],
    'occurrenceOverride' || 'recurrenceLink' => [
      rule,
      const FinanceInput(
        'logicalDate',
        'Which date',
        required: true,
        options: {},
      ),
      if (op == 'occurrenceOverride')
        const FinanceInput(
          'state',
          'What happened',
          value: 'planned',
          options: {
            'planned': 'It’s still expected',
            'skipped': 'Skip this date',
            'cancelled': 'Cancel this date',
          },
        ),
      amount,
      if (op == 'occurrenceOverride') ...[
        const FinanceInput('due', 'New due date'),
        const FinanceInput('reason', 'Why'),
      ] else
        ref('actual', 'Record', {
          'income',
          'expense',
          'cardPurchase',
        }, required: true),
    ],
    'recurrenceUnlink' => [
      ref('link', 'Link', {'recurrenceLink'}, required: true),
      const FinanceInput('reason', 'Why'),
    ],
    'debtImport' || 'borrowing' => [
      const FinanceInput('lender', 'Lender', required: true),
      const FinanceInput(
        'debtType',
        'Type',
        value: 'personal_loan',
        options: {
          'personal_loan': 'Personal loan',
          'installment_loan': 'Installment loan',
          'bnpl': 'Buy now pay later',
          'flexible_manual': 'Flexible credit',
        },
      ),
      // Add a debt asks how it's paid back before what's owed (0.9, §3):
      // for one I'm already paying, What you owe now is worked out from the
      // payments left.
      if (op == 'debtImport' && !editing)
        ...debtCadenceInputs(
          editing: false,
          embedded: true,
          alreadyPaying: true,
        ),
      FinanceInput(
        'amount',
        op == 'debtImport' ? 'What you owe now' : 'Amount borrowed',
        required: true,
        money: true,
      ),
      // The original amount, in plain words (0.9, §3); the stored key stays.
      const FinanceInput(
        'principal',
        'What you borrowed',
        money: true,
        more: true,
        help: 'Leave this blank if you do not know it.',
      ),
      if (op == 'debtImport')
        const FinanceInput(
          'outstandingPrincipal',
          'Principal left',
          money: true,
          more: true,
          help: 'Only if your lender confirmed it. Leave this blank otherwise.',
        ),
      if (op == 'debtImport' && editing)
        const FinanceInput(
          debtPaymentsBeforeKey,
          'Payments before you started tracking',
          more: true,
          help:
              'How many you’d made when you added it. Leave it blank for none.',
        ),
      if (op == 'borrowing') ...[
        const FinanceInput(
          'fundingUse',
          'How you used it',
          value: 'cash',
          options: {
            'cash': 'Cash you received',
            'purchase': 'A purchase it paid for',
          },
        ),
        account.as('Paid into', required: true),
        category.as('Category', required: true),
        const FinanceInput(
          'withheld',
          'Fee taken out up front',
          zeroHint: true,
          money: true,
          more: true,
        ),
        const FinanceInput(
          'financedFee',
          'Fee added to the loan',
          zeroHint: true,
          money: true,
          more: true,
        ),
        FinanceInput(
          'feeCategory',
          'Fee category',
          value: 'category-fees',
          options: category.options,
          more: true,
        ),
      ],
      if (op == 'borrowing' && !editing)
        ...debtCadenceInputs(editing: false, embedded: true),
    ],
    'debtPayment' || 'debtClassification' || 'debtPayoff' => [
      debt,
      if (op != 'debtClassification') ...[
        FinanceInput(
          'amount',
          op == 'debtPayoff' ? 'Payoff amount' : 'Amount',
          required: true,
          money: true,
        ),
        account.as('Paid from', required: true),
      ],
      if (op == 'debtClassification')
        ref('payment', 'Which payment', {'debtPayment'}),
      const FinanceInput(
        'reduction',
        'Lowers what you owe',
        zeroHint: true,
        money: true,
      ),
      const FinanceInput(
        'principalReduction',
        'Part of that which is principal',
        money: true,
        more: true,
        help: 'Leave this blank if your lender did not say.',
      ),
      const FinanceInput(
        'reductionSources',
        'Charges this lowers',
        lines: 4,
        more: true,
        help: 'One per line: the charge record, then the amount.',
      ),
      const FinanceInput(
        'interest',
        'New interest',
        zeroHint: true,
        money: true,
      ),
      const FinanceInput('fee', 'New fee', zeroHint: true, money: true),
      FinanceInput(
        'interestCategory',
        'Interest category',
        value: 'category-fees',
        options: category.options,
        more: true,
      ),
      FinanceInput(
        'feeCategory',
        'Fee category',
        value: 'category-fees',
        options: category.options,
        more: true,
      ),
      if (op == 'debtPayment') ...[
        const FinanceInput(
          'certainty',
          'What it covers',
          value: 'unresolved',
          options: {
            'unresolved': "I don't know the breakdown yet",
            'confirmed_total': 'All of it lowers what I owe',
            'known_components': 'I have the exact breakdown',
          },
        ),
        const FinanceInput(
          'externalFee',
          'Fee you paid to send it',
          zeroHint: true,
          money: true,
          more: true,
        ),
        const FinanceInput(
          'clearing',
          'Still without a breakdown',
          zeroHint: true,
          money: true,
        ),
        ref('scheduleSource', 'Payment schedule', {'debtSchedule'}),
        const FinanceInput(
          'allocations',
          'Applied to',
          lines: 4,
          help: 'One per line: the payment name, then the amount.',
        ),
        const FinanceInput(
          'unapplied',
          'Stays unapplied',
          zeroHint: true,
          money: true,
        ),
      ],
      if (op == 'debtPayoff') ...[
        // Always the payoff amount: filled in at Review.
        const FinanceInput('providerPayoff', 'Payoff amount', money: true),
        const FinanceInput(
          'waiver',
          'Waived by your lender',
          zeroHint: true,
          money: true,
        ),
        const FinanceInput(
          'avoided',
          'Charges you avoided',
          zeroHint: true,
          money: true,
          more: true,
        ),
        const FinanceInput(
          'waiverBasis',
          'What the waiver is for',
          value: 'imported_unknown',
          more: true,
          options: {'imported_unknown': 'An amount in the opening balance'},
        ),
        lenderConfirmed,
      ],
      FinanceInput(
        'reason',
        op == 'debtPayoff' ? 'Why you paid it off' : 'What you found out',
      ),
    ],
    'debtSchedule' => [
      debt,
      ...debtCadenceInputs(editing: editing, embedded: false),
      const FinanceInput(
        'schedule',
        'Payment dates',
        lines: 6,
        help: 'One per line: name, date, amount and, if any, already paid.',
      ),
      lenderConfirmed,
    ],
    'debtAdjustment' => [
      debt,
      const FinanceInput('amount', 'Amount', required: true, money: true),
      const FinanceInput(
        'adjustmentKind',
        'What happened',
        value: 'recognized_charge',
        options: {
          'recognized_charge': 'A charge from your lender',
          'recognized_waiver': 'A waiver from your lender',
          'rounding_charge': 'A small rounding charge',
          'rounding_waiver': 'A small rounding waiver',
          'avoided_future': 'A future charge you avoided (no money moved)',
        },
      ),
      const FinanceInput(
        'chargeType',
        'Kind of charge',
        value: 'interest',
        options: {'interest': 'Interest', 'fee': 'Fee', 'penalty': 'Penalty'},
      ),
      category.as('Category'),
      const FinanceInput(
        'waiverBasis',
        'What the waiver is for',
        value: 'recognized_charge',
        options: {
          'recognized_charge': 'A charge you logged',
          'imported_unknown': 'An amount in the opening balance',
        },
      ),
      ref('chargeSource', 'Which charge', {'debtAdjustment', 'borrowing'}),
      const FinanceInput('reason', 'What your lender said'),
      lenderConfirmed,
    ],
    'creditCard' when later => [
      const FinanceInput(
        'issuer',
        'Provider',
        required: true,
        help: 'Pick it, or Another provider… to type its name.',
      ),
      const FinanceInput(
        'limit',
        'Credit limit',
        money: true,
        help: 'Leave this blank if you don’t know it.',
      ),
      ...creditTermInputs,
      const FinanceInput(
        'amount',
        'What you owe on it now',
        zeroHint: true,
        money: true,
        signed: true,
        help: 'Everything still to pay on it today. Leave it empty if nothing.',
      ),
    ],
    'creditCard' => [
      const FinanceInput('issuer', 'Card issuer', required: true),
      const FinanceInput(
        'limit',
        'Credit limit',
        money: true,
        help: 'Leave this blank if you don’t know it.',
      ),
      const FinanceInput(
        'amount',
        'What you owe on it now',
        zeroHint: true,
        money: true,
        signed: true,
        help: 'Leave it empty if you owe nothing. Use a minus sign for a card credit.',
      ),
    ],
    'cardAuthorization' => [card, amount],
    'cardPurchase' || 'cardFee' || 'cardInterest' => [
      card,
      amount,
      category.as(
        'Category',
        required: true,
        value: op == 'cardPurchase' ? null : 'category-fees',
      ),
      FinanceInput(
        'postingDate',
        'Date it posted',
        value: civilToday(),
        more: true,
      ),
    ],
    'cardPayment' => [card, amount, account.as('Paid from', required: true)],
    'cardRefund' => [
      card,
      ref('purchase', 'Purchase', {'cardPurchase'}, required: true),
      amount,
      const FinanceInput('reason', 'Why'),
      category.as('Category', more: true),
    ],
    'statement' => [
      card,
      const FinanceInput(
        'amount',
        'Statement balance',
        required: true,
        money: true,
        signed: true,
      ),
      const FinanceInput(
        'minimum',
        'Minimum due',
        money: true,
        help: 'Leave this blank if your statement doesn’t say.',
      ),
      const FinanceInput('start', 'Period from', required: true),
      const FinanceInput('end', 'Period to', required: true),
      const FinanceInput('issued', 'Statement date', required: true),
      const FinanceInput('due', 'Due date', required: true),
      confirmed('Does this match your statement?'),
    ],
    'statementLink' => [
      card,
      ref('statement', 'Statement', {'statement'}, required: true),
      ref('activity', 'Activity', {
        'cardPurchase',
        'cardPayment',
        'cardRefund',
        'cardFee',
        'cardInterest',
      }, required: true),
      confirmed('Is this on the statement?'),
    ],
    'cardAllocation' => [
      card,
      ref('statement', 'Statement', {'statement'}, required: true),
      ref('payment', 'Payment', {'cardPayment', 'cardRefund'}, required: true),
      amount,
      confirmed('Did your card issuer apply it this way?'),
    ],
    'installment' => [
      card,
      ref('purchase', 'Purchase', {'cardPurchase'}, required: true),
      if (!editing) ...[
        const FinanceInput(
          'splitMode',
          'How much is each payment?',
          value: 'same',
          options: {
            'same': 'The same each time',
            'varied': 'Different amounts',
          },
        ),
        const FinanceInput(
          'installmentAmount',
          'Each payment',
          required: true,
          money: true,
        ),
        const FinanceInput(
          'frequency',
          'How often',
          value: 'monthly',
          options: {
            'weekly': 'Weekly',
            'monthly': 'Monthly',
            'yearly': 'Yearly',
            'custom': 'Custom',
          },
        ),
        const FinanceInput(
          'intervalDays',
          'Every how many days?',
          help: 'For example, type 14 for every two weeks.',
        ),
        const FinanceInput('firstDue', 'First payment', required: true),
        const FinanceInput(
          'installmentCount',
          'How many payments?',
          required: true,
          help: 'Up to 120.',
        ),
      ],
      const FinanceInput(
        'schedule',
        'Payment dates',
        lines: 5,
        help: 'One per line: name, date, amount and, if any, already paid.',
      ),
      confirmed('Do these match your card issuer’s plan?'),
      const FinanceInput('principal', 'Principal', money: true, more: true),
      const FinanceInput('interest', 'Interest', money: true, more: true),
      const FinanceInput('fee', 'Fee', money: true, more: true),
    ],
    'installmentApplication' => [
      card,
      ref('plan', 'Installment plan', {'installment'}, required: true),
      const FinanceInput('row', 'Which payment', required: true, options: {}),
      ref('payment', 'Matched payment', {'cardAllocation'}, required: true),
      amount,
      confirmed('Did your card issuer apply it this way?'),
    ],
    _ => <FinanceInput>[],
  };
  // Add a debt: the date is the balance's, right under What you owe now
  // (picked 11 December 2026).
  if (op == 'debtImport') {
    final at = fields.indexWhere((f) => f.key == 'amount');
    fields.insert(
      at + 1,
      FinanceInput(
        'date',
        'Balance as of',
        value: civilToday(),
        help: 'The day What you owe now is from. Usually today.',
      ),
    );
  }
  final debtOp = nativeDebtCommands.contains(op);
  final quiet = const {
    'debtImport',
    'borrowing',
    'debtClassification',
  }.contains(op);
  return [
    if (op == 'debtImport' && !editing) debtStartInput,
    FinanceInput(
      'name',
      switch (op) {
        'debtImport' => 'Debt name',
        'borrowing' => 'Loan name',
        'creditCard' when later => 'Name',
        'creditCard' => 'Card name',
        'budget' || 'budgetSeries' => 'Budget name',
        'savingsGoal' => 'Goal name',
        'recurrence' => 'Name',
        _ => 'Description',
      },
      required: namedForms.contains(op) && !later,
      more:
          later ||
          const {'debtClassification', 'debtPayoff'}.contains(op) ||
          (!debtOp && !namedForms.contains(op)),
      help: later
          ? 'Leave this blank to use the provider’s name. A second account with the same provider needs its own.'
          : !debtOp && !namedForms.contains(op)
          ? 'Leave this blank to name it for you.'
          : null,
    ),
    ...fields,
    if (op != 'debtImport')
      FinanceInput(
        'date',
        op == 'creditCard' ? 'Balance as of' : 'Date',
        value: civilToday(),
        help: op == 'creditCard'
            ? 'The day What you owe on it now is from. Usually today.'
            : null,
      ),
    FinanceInput(
      'reference',
      debtOp ? 'Lender reference' : 'Reference',
      help: debtOp
          ? null
          : const {'statement', 'installment', 'cardAuthorization'}.contains(op)
          ? 'Leave this blank to use "Entered by me".'
          : 'Needed when your bank or issuer gave you a document.',
      more: quiet || !debtOp,
    ),
    FinanceInput('notes', 'Notes', lines: 3, more: true),
    const FinanceInput(
      'acknowledge',
      'This takes the account below zero',
      value: 'false',
      options: {'false': 'Let me check', 'true': 'That is right'},
    ),
  ];
}

/// Forms where the user names the thing; the others are named for them.
const namedForms = {
  'debtImport',
  'borrowing',
  'creditCard',
  'budget',
  'budgetSeries',
  'savingsGoal',
  'recurrence',
};

Future<void> openNativeFinance(
  BuildContext context,
  LocalFinancialController controller,
  String op,
  String title, {
  LocalRevision? replacing,
  Map<String, String> initial = const {},
  Map<String, String> overrides = const {},
  String? draft,
}) => openDemoPage<void>(
  context,
  NativeFinanceEditor(
    controller: controller,
    operation: op,
    title: title,
    replacing: replacing,
    initial: initial,
    overrides: overrides,
    draft: draft,
  ),
  'finance/$op',
  // The form's own title in the breadcrumb, not "Details" (0.9, 9.7).
  title: title,
);

class NativeFinanceEditor extends StatefulWidget {
  const NativeFinanceEditor({
    super.key,
    required this.controller,
    required this.operation,
    required this.title,
    this.replacing,
    this.initial = const {},
    this.overrides = const {},
    this.draft,
  });
  final LocalFinancialController controller;
  final String operation, title;
  final LocalRevision? replacing;
  final Map<String, String> initial;

  /// Beats the replaced record's own values, e.g. archiving sets the status.
  final Map<String, String> overrides;

  /// The saved draft to reopen, when Saved drafts opens this form.
  final String? draft;
  @override
  State<NativeFinanceEditor> createState() => _NativeFinanceEditorState();
}

class _NativeFinanceEditorState extends State<NativeFinanceEditor>
    with FormInputs, FinanceFormFields {
  late final inputs = financeInputs(
    widget.controller.snapshot,
    widget.replacing == null
        ? widget.operation
        : financeType(widget.replacing!),
    editing: widget.replacing != null,
    recordKind: widget.initial['recordKind'] ?? '',
    later:
        widget.initial['cardKind'] == 'later' ||
        widget.replacing?.values['cardKind'] == 'later',
  );
  @override
  late final values = {
    for (final f in inputs) f.key: f.value,
    ...widget.initial,
    // Opened with a frequency already chosen: "One payment or several?"
    // answers itself (0.8).
    if (inputs.any((i) => i.key == 'payBack') &&
        !widget.initial.containsKey('payBack') &&
        (widget.initial['frequency'] ?? '').isNotEmpty)
      'payBack': widget.initial['frequency'] == 'once' ? 'once' : 'several',
    // Opened with answers already given: a debt I'm already paying (0.9).
    if (inputs.any((i) => i.key == 'debtStart') && widget.initial.isNotEmpty)
      'debtStart': 'paying',
    // A prefilled What you owe now is kept as given, like a typed one.
    if (inputs.any((i) => i.key == 'debtStart') &&
        (widget.initial['amount'] ?? '').isNotEmpty)
      'owedTyped': 'true',
    ...?widget.replacing?.values,
    if (widget.replacing?.values['endExclusive'] case final end?)
      'lastDay': lastDay(end),
    ...widget.overrides,
    if (nativeDebtCommands.contains(
      widget.replacing == null
          ? widget.operation
          : financeType(widget.replacing!),
    ))
      'debtComponentContract': '1',
    if (widget.replacing != null &&
        [
          'budget',
          'budgetSeries',
          'budgetPeriod',
          'savingsGoal',
          'recurrence',
        ].contains(financeType(widget.replacing!)))
      'date': civilToday(),
    if (widget.replacing != null) ...{
      'replace': widget.replacing!.id,
      'replaceVersion': '${widget.replacing!.number}',
      'reason': '',
    },
  };
  String? schedulePreview, scheduleNote, embeddedRows;

  /// The rows a new debt schedule will save, listed on Review (0.9, §4),
  /// and whether a long list is open.
  String? previewList;
  bool allPayments = false;
  bool scheduleFailed = false;
  @override
  late String id = newLocalId();
  // A prefilled form keeps its own draft, so one debt's draft can't replace
  // what another debt's row proposed.
  late final draftKey =
      widget.draft ??
      [
        'finance:${widget.operation}:${widget.replacing?.id ?? ''}',
        ?widget.initial['debt'],
        ?widget.initial['record'],
        ?widget.initial['allocations'],
        ?widget.initial['payment'],
      ].join(':');
  Future<void> writes = Future.value();
  String? error, result;

  /// The debt this save paid off, for the paid-off moment (0.9, §10): once
  /// per debt, on the device where I logged it.
  String? paidOffDebt;

  /// Debts paid off in [s] today.
  static Set<String> paidOffIn(LocalSnapshot s) => {
    for (final d in overviewDebtProgress(s, civilToday()))
      if (d.paidOff) d.debt.actionId,
  };
  bool loading = true,
      busy = false,
      draftFailed = false,
      unknown = false,
      dirty = false;
  @override
  LocalFinancialController get c => widget.controller;
  Map<String, String> get reviewDetails => recordType == 'recordDetails'
      ? detailsReview
      : simplePayment
      ? paymentDetails
      : standardDetails;

  /// Each detail that changes, as it was and as it will read.
  Map<String, String> get detailsReview {
    final kind = values['recordKind'] ?? '';
    final was =
        recordLabels(c.snapshot, kind, values['record'] ?? '') ?? const {};
    String shown(String key, String value) => value.trim().isEmpty
        ? 'None'
        : key == 'debtType'
        ? debtTypeLabels[value] ?? value
        : key == 'terms'
        ? termsShown(value)
        : value.trim();
    return {
      for (final input in inputs)
        if (input.key != 'reason' &&
            answer(input.key) != (was[input.key] ?? '').trim())
          input.label:
              '${shown(input.key, was[input.key] ?? '')} → ${shown(input.key, answer(input.key))}',
      if (answer('reason').isNotEmpty) 'Why': answer('reason'),
    };
  }

  /// A new schedule's review: "Payment schedule", and when its first
  /// payment is, not the day it was entered (picked 11 December 2026). The
  /// stored name ("‹debt› payment schedule") stays.
  String Function(LocalRevision)? get reviewTitle =>
      simpleSchedule ? (_) => 'Payment schedule' : null;

  String? get reviewDateLine {
    if (!simpleSchedule) return null;
    final first = DateTime.tryParse(answer('firstDue'));
    return first == null ? null : 'First payment · ${DateField.format(first)}';
  }

  /// The operation behind the form, also when correcting a record.
  String get recordType => widget.replacing == null
      ? widget.operation
      : financeType(widget.replacing!);

  /// What the form asked, as it reads: only fields on screen (a hidden
  /// field's default isn't an answer), the debt once (the review names it
  /// already) and dates as the form writes them (0.9, §5).
  Map<String, String> get standardDetails => {
    for (final input in inputs)
      if (![
            'name',
            'amount',
            'date',
            'acknowledge',
            'debt',
            'debtStart',
          ].contains(input.key) &&
          visible(input) &&
          (values[input.key] ?? '').isNotEmpty)
        input.label: shownValue(input),
    // What a debt I'm already paying works out (0.9, §3).
    if (alreadyPaying && paymentCount != null) 'Payments left': '$paymentCount',
    if ((values['reason'] ?? '').isNotEmpty) 'Reason': values['reason']!,
  };

  String shownValue(FinanceInput input) {
    final value = values[input.key]!;
    if (dateKeys.contains(input.key)) {
      final day = DateTime.tryParse(value);
      if (day != null) return DateField.format(day);
    }
    // Money as everywhere else on Review: "₱1,984.67", not "1984.67".
    if (input.money) {
      try {
        return c.amount(parsePhp(value));
      } on Object {
        return value;
      }
    }
    if (input.key == 'terms') return termsShown(value);
    return optionsFor(input)?[value] ?? value;
  }

  /// "1 month, 3 months, 6 months", not the stored "1,3,6" (0.9, 9.7).
  String termsShown(String value) =>
      parseTermsOrNull(value)?.map(termLabel).join(', ') ?? value.trim();

  /// The period a repeating budget is in today, while it's being edited.
  late final BudgetPeriod? seriesNow =
      widget.replacing != null &&
          financeType(widget.replacing!) == 'budgetSeries' &&
          civilToday().compareTo(widget.replacing!.values['start']!) >= 0
      ? budgetPeriodOn(c.snapshot, widget.replacing!.actionId, civilToday())
      : null;

  /// The repeat pattern as the rules store it: only its own fields filled.
  Map<String, String> get repeatPattern {
    final repeat = answer('repeat');
    return {
      'repeat': repeat,
      'day': repeat == 'monthly' ? answer('day') : '',
      'dayA': repeat == 'twiceMonthly' ? answer('dayA') : '',
      'dayB': repeat == 'twiceMonthly' ? answer('dayB') : '',
      'weekday': repeat == 'weekly' ? answer('weekday') : '',
      'days': repeat == 'everyDays' ? answer('days') : '',
    };
  }

  /// Whether an edit changes how a repeating budget repeats: that starts
  /// with the next period.
  bool get patternChanged {
    final old = widget.replacing?.values;
    return old != null &&
        repeatPattern.entries.any((e) => (old[e.key] ?? '') != e.value);
  }

  /// "Starting when?" on a repeating budget: this period or the next.
  Map<String, String> get fromChoices {
    final now = seriesNow;
    if (now == null) return const {};
    return {
      if (!patternChanged)
        now.start:
            'This period (${periodHeading(now.start, lastDay(now.endExclusive))})',
      now.endExclusive: 'The next period, from ${formDay(now.endExclusive)}',
    };
  }

  /// "First period: 16 – 30 Nov 2026", once the pattern can be worked out.
  String? get firstPeriod {
    if (recordType != 'budget' || answer('repeat').isEmpty) return null;
    try {
      final start = planningDate(answer('start'));
      var next = budgetBoundaryAfter(repeatPattern, start);
      final end = answer('end');
      if (end.isNotEmpty && end.compareTo(lastDay(next)) < 0) {
        next = addCivilDays(planningDate(end), 1);
      }
      if (next.compareTo(start) <= 0) return null;
      return 'First period: ${periodHeading(start, lastDay(next))}';
    } on FormatException {
      return null;
    } on LocalRuleException {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    if (recordType == 'budgetSeries') {
      // A pattern's unused fields are stored empty; give them their usual
      // start, so switching patterns doesn't open on blanks.
      for (final input in inputs) {
        if (const {
              'day',
              'dayA',
              'dayB',
              'weekday',
              'days',
            }.contains(input.key) &&
            (values[input.key] ?? '').isEmpty) {
          values[input.key] = input.value;
        }
      }
      // An edit starts with this period unless I choose the next.
      if (seriesNow case final now?) values['from'] = now.start;
    }
    if (simplePayment) {
      final first = (values['allocations'] ?? '').split('\n').first;
      values['paymentRow'] = first.contains(',') ? first.split(',').first : '';
      // With one account there is nothing to choose.
      final accounts = c.snapshot.accounts.where((a) => !a.archived).toList();
      if (accounts.length == 1 && (values['account'] ?? '').isEmpty) {
        values['account'] = accounts.single.id;
      }
    }
    unawaited(restore());
  }

  Future<void> restore() async {
    try {
      final draft = await c.store.draft(draftKey);
      if (draft != null) {
        final kept = Map<String, String>.from(draft['values'] as Map);
        values.addAll(kept);
        id = draft['command'] as String;
        dirty = true;
        // A draft from before "One payment or several?" (0.8) keeps the
        // schedule it was setting up.
        if (!kept.containsKey('payBack') &&
            inputs.any((i) => i.key == 'payBack') &&
            (values['frequency'] ?? '').isNotEmpty) {
          values['payBack'] = values['frequency'] == 'once'
              ? 'once'
              : 'several';
        }
        // A draft of Add a debt from before 0.9 is a debt I'm already
        // paying; its payments left become payments in all, none made.
        if (inputs.any((i) => i.key == 'debtStart') &&
            (values['debtStart'] ?? '').isEmpty) {
          values['debtStart'] = 'paying';
          if ((values['paymentsInAll'] ?? '').isEmpty &&
              (values['installmentCount'] ?? '').isNotEmpty) {
            values['paymentsInAll'] = values['installmentCount']!;
            values[debtPaymentsBeforeKey] = '0';
          }
          // Its amount was typed, so it stays as typed.
          if ((values['amount'] ?? '').isNotEmpty) values['owedTyped'] = 'true';
        }
      }
    } catch (_) {
      error = 'Saved input could not be read. Reopen this profile.';
      draftFailed = true;
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  void retain() {
    syncOwed();
    setState(() => dirty = true);
    final frozen = Map<String, String>.from(values), command = id;
    writes = writes
        .then((_) => c.store.saveDraft(draftKey, command, frozen))
        .then((_) {
          if (mounted) setState(() => draftFailed = false);
        })
        .catchError((Object _) {
          if (mounted) {
            setState(() {
              draftFailed = true;
              error = 'Input could not be saved. Check storage before leaving.';
            });
          }
        });
  }

  Future<void> save() async {
    setState(() {
      busy = true;
      error = null;
      errorField = errorMessage = null;
      syncBlocked = rechecked = false;
    });
    String? problem, problemField;
    try {
      await writes;
      if (draftFailed) reject('Save the retained input before submitting.');
      if (reviewed == null) {
        await c.reload();
        schedulePreview = embeddedRows = previewList = null;
        allPayments = false;
        final rows = simpleSchedule || embeddedSchedule
            ? cadenceRows()
            : builtPlan
            ? installmentRows()
            : null;
        if (rows != null) schedulePreview = previewRows(rows);
        if (rows != null && recordType != 'installment') previewList = rows;
        if (embeddedSchedule) embeddedRows = rows;
        reviewed = LocalCommand(
          id: id,
          owner: c.store.owner,
          expectedVersion: c.snapshot.version,
          // Add a budget saves a repeating one when Repeats is set.
          kind: widget.operation == 'budget' && answer('repeat').isNotEmpty
              ? 'budgetSeries'
              : widget.operation,
          values: Map.unmodifiable(commandValues(rows)),
        );
        reviewSnapshot = c.snapshot;
        plan = planLocal(reviewSnapshot!, reviewed!);
      } else if (await refreshBeforeSaving()) {
        rechecked = true;
      } else {
        final paidBefore = paidOffIn(c.snapshot);
        await c.store.commit(reviewed!);
        await c.reload();
        // A debt this save took to nothing left gets the moment, once.
        final paidNow = paidOffIn(c.snapshot)
            .difference(paidBefore)
            .difference(c.paidOffShown);
        if (paidNow.isNotEmpty) {
          paidOffDebt = debtRecord(c.snapshot, paidNow.first)?.title;
          c.markPaidOffShown(paidNow.first);
        }
        await c.store.discardDraft(draftKey);
        await saveEmbeddedSchedule();
        await saveRecurringDates();
        result = c.connected
            ? 'Saved on this device. It’s waiting to sync.'
            : 'Saved on this device.';
      }
    } catch (e) {
      // Stays on Review with everything kept, ready to try again.
      syncing = false;
      syncBlocked = isSyncBlock(e);
      if (reviewed != null && !syncBlocked) {
        try {
          if (await c.store.hasReceipt(id)) {
            await c.reload();
            result =
                'It’s saved. Profile › Connection shows whether it synced.';
          } else {
            reviewed = null;
            plan = null;
          }
        } catch (_) {
          unknown = true;
        }
      }
      if (result == null && !syncBlocked) {
        if (e is LocalRuleException) {
          (problemField, problem) = locateProblem(e);
          if (e.message.contains('negative')) needsConsent = true;
        } else if (e is FormatException) {
          problem = e.message;
          problemField = 'date';
        } else {
          error = 'Couldn’t confirm the save. What you entered is kept, so check before saving again.';
        }
      }
    }
    if (mounted) {
      setState(() {
        busy = false;
        errorField = problemField;
        errorMessage = problem;
      });
    }
    if (problem != null && mounted) await showProblem(problem, problemField);
  }

  /// Where a rule's problem belongs, and what to say there. Going below zero
  /// is said in terms of the chosen account, with what it holds.
  (String?, String) locateProblem(LocalRuleException e) {
    if (e.field != null) {
      return (_shownFields[e.field] ?? e.field, e.message);
    }
    if (e.message.contains('negative')) {
      final account = c.snapshot.accounts
          .where((a) => a.id == values['account'])
          .firstOrNull;
      return account == null
          ? (null, e.message)
          : (
              'account',
              'This takes ${account.name} below zero. It has ${shownBalance(account.id)}.',
            );
    }
    for (final (text, field) in nativeRuleFields) {
      if (e.message.contains(text)) return (field, e.message);
    }
    return (null, e.message);
  }

  @override
  BigInt? get leaving {
    if (!const {
      'debtPayment',
      'debtPayoff',
      'cardPayment',
    }.contains(recordType)) {
      return null;
    }
    try {
      return parsePhp(answer('amount'));
    } on FormatException {
      return null;
    }
  }

  static const cadenceKeys = [
    'payBack',
    'frequency',
    'intervalDays',
    'firstDue',
    'installmentCount',
    'splitMode',
    'installmentAmount',
    'totalAmount',
    'paymentAmounts',
    'paymentChanges',
  ];

  /// A new schedule is created from plain answers; the dates are built at
  /// Review and the Review step is the confirmation.
  bool get simpleSchedule =>
      widget.operation == 'debtSchedule' && widget.replacing == null;
  bool get embeddedSchedule =>
      widget.replacing == null &&
      ['debtImport', 'borrowing'].contains(widget.operation) &&
      (values['payBack'] ?? '').isNotEmpty;

  /// One payment (0.8, R6): only its date, and its amount is the debt.
  bool get oneSchedulePayment => values['frequency'] == 'once';

  /// Add a debt for one I'm already paying, in several payments (0.9, §3):
  /// payments left are worked out from payments in all and those made.
  bool get alreadyPaying =>
      recordType == 'debtImport' &&
      widget.replacing == null &&
      values['debtStart'] == 'paying' &&
      values['payBack'] == 'several';

  /// Payments made before tracking, as typed; null until it's a number.
  int? get paymentsMade => int.tryParse(answer(debtPaymentsBeforeKey));

  /// The first payment's number on the lender's count: payment 6 after 5
  /// made before tracking.
  int get firstNumber =>
      alreadyPaying && (paymentsMade ?? 0) > 0 ? paymentsMade! + 1 : 1;

  /// How many payments are left, once a usable number has been entered.
  int? get paymentCount {
    if (alreadyPaying) {
      final all = int.tryParse(answer('paymentsInAll')), made = paymentsMade;
      if (all == null || made == null) return null;
      try {
        return debtPaymentsLeft(all, made);
      } on LocalRuleException {
        return null;
      }
    }
    final n = int.tryParse(answer('installmentCount'));
    return n != null && n >= 1 && n <= 120 ? n : null;
  }

  /// How the payments are split: always the same amount each time for a
  /// debt I'm already paying, as the lender bills it.
  String get splitChoice => alreadyPaying ? 'equal' : answer('splitMode');

  /// What I'm already paying works out to (0.9, §3), from the lender's
  /// amount, the payments left and any I changed; null until those are in.
  /// [owed] is What you owe now when I typed it.
  DebtAlreadyPaying? workedOut({BigInt? owed}) {
    final left = paymentCount;
    if (!alreadyPaying || left == null) return null;
    try {
      final each = parsePhp(answer('installmentAmount'));
      final changed = <int, BigInt>{};
      final typed = changes;
      for (var i = 0; i < left && i < typed.length; i++) {
        if (typed[i].trim().isEmpty) continue;
        final amount = parsePhp(typed[i]);
        if (amount > BigInt.zero) changed[i] = amount;
      }
      return debtAlreadyPaying(each, left, owed: owed, changed: changed);
    } on FormatException {
      return null;
    } on LocalRuleException {
      return null;
    }
  }

  /// What you owe now follows the worked-out figure until I type my own,
  /// because the lender's statement wins (0.9, §3). "Use ₱X" goes back to
  /// the worked-out figure.
  void syncOwed() {
    if (!alreadyPaying || values['owedTyped'] == 'true') return;
    final worked = workedOut();
    final text = worked == null ? '' : phpDecimal(worked.workedOut);
    if ((values['amount'] ?? '') == text) return;
    values['amount'] = text;
    fields['amount']?.text = text;
  }

  /// Typing What you owe now on Add a debt keeps that figure, even while
  /// it's emptied to type another.
  @override
  void changed(String key, String value) {
    if (key == 'amount' &&
        recordType == 'debtImport' &&
        widget.replacing == null) {
      values['owedTyped'] = 'true';
    }
    super.changed(key, value);
  }

  /// "Use ₱X": back to the worked-out figure.
  void useWorkedOut() {
    values['owedTyped'] = '';
    if (errorField == 'amount') errorField = errorMessage = null;
    retain();
  }

  /// Add a debt's first question isn't answered yet (0.9, §3).
  bool get awaitingStart =>
      inputs.any((i) => i.key == 'debtStart') &&
      values['debtStart'] != 'paying';

  /// Cadence inputs appear only when they apply to the answers so far.
  bool visible(FinanceInput input) {
    // Add a debt shows only its first question until it's answered (0.9).
    if (awaitingStart && input.key != 'debtStart') return false;
    if (simpleSchedule &&
        const {
          'name',
          'schedule',
          'verified',
          'reference',
          'notes',
          'acknowledge',
          'date',
        }.contains(input.key)) {
      return false;
    }
    const charges = {'recognized_charge', 'rounding_charge'};
    const waivers = {'recognized_waiver', 'rounding_waiver'};
    final kind = values['adjustmentKind'];
    final type = recordType;
    if (input.key == 'date' && _noDate.contains(type)) return false;
    if (input.key == 'reference' && _noReference.contains(type)) return false;
    final varied = values['splitMode'] == 'varied';
    return switch (input.key) {
      'status' => widget.replacing != null,
      'lastDay' when type == 'budget' => (values['repeat'] ?? '').isEmpty,
      'end' when type == 'budget' => (values['repeat'] ?? '').isNotEmpty,
      'day' => values['repeat'] == 'monthly',
      'dayA' || 'dayB' => values['repeat'] == 'twiceMonthly',
      'weekday' => values['repeat'] == 'weekly',
      'days' => values['repeat'] == 'everyDays',
      // Before it starts, or once it has stopped, there's nothing to choose.
      'from' when type == 'budgetSeries' => seriesNow != null,
      'weekdays' => values['frequency'] == 'weekly',
      'monthDay' || 'monthPolicy' => values['frequency'] == 'monthly',
      'due' || 'amount' when type == 'occurrenceOverride' =>
        values['state'] == 'planned',
      'schedule' when type == 'installment' =>
        widget.replacing != null || varied,
      'installmentAmount' ||
      'frequency' ||
      'firstDue' ||
      'installmentCount' when type == 'installment' => !varied,
      'intervalDays' when type == 'installment' =>
        !varied && values['frequency'] == 'custom',
      'intervalDays' => values['frequency'] == 'custom',
      // A new debt schedule asks how often only for several payments.
      'frequency' when inputs.any((i) => i.key == 'payBack') =>
        values['payBack'] == 'several',
      'firstDue' => (values['frequency'] ?? '').isNotEmpty,
      // A debt I'm already paying: payments left are worked out, and its
      // split is always the same amount each time (0.9, §3).
      'paymentsInAll' =>
        alreadyPaying && (values['frequency'] ?? '').isNotEmpty,
      debtPaymentsBeforeKey when widget.replacing == null =>
        alreadyPaying && (values['frequency'] ?? '').isNotEmpty,
      'installmentCount' || 'splitMode' when alreadyPaying => false,
      'installmentCount' || 'splitMode' =>
        (values['frequency'] ?? '').isNotEmpty && !oneSchedulePayment,
      // A debt schedule's regular amount, for the same amount each time.
      'installmentAmount' =>
        (values['frequency'] ?? '').isNotEmpty &&
            !oneSchedulePayment &&
            values['splitMode'] == 'equal',
      // Shown under the account it's about, once the rules ask.
      'acknowledge' => false,
      'providerPayoff' => false,
      'account' when type == 'borrowing' => values['fundingUse'] == 'cash',
      'withheld' when type == 'borrowing' => values['fundingUse'] == 'cash',
      'category' when type == 'borrowing' => values['fundingUse'] == 'purchase',
      'chargeType' ||
      'category' when type == 'debtAdjustment' => charges.contains(kind),
      'waiverBasis' when type == 'debtAdjustment' => waivers.contains(kind),
      'chargeSource' when type == 'debtAdjustment' =>
        waivers.contains(kind) && values['waiverBasis'] == 'recognized_charge',
      _ => true,
    };
  }

  /// Forms whose date stays today: their own dates say what matters.
  static const _noDate = {
    'budget',
    'budgetSeries',
    'budgetPeriod',
    'savingsGoal',
    'reservation',
    'savingsReallocation',
    'recurrence',
    'recurrenceGenerate',
    'occurrenceOverride',
    'recurrenceLink',
    'recurrenceUnlink',
    'statement',
    'statementLink',
    'installment',
    'installmentApplication',
    'fileDetach',
  };

  static const _noReference = {
    'budget',
    'budgetSeries',
    'budgetPeriod',
    'savingsGoal',
    'reservation',
    'savingsReallocation',
    'recurrence',
    'recurrenceGenerate',
    'occurrenceOverride',
    'recurrenceLink',
    'recurrenceUnlink',
    'statementLink',
    'cardAllocation',
    'installmentApplication',
    'fileDetach',
  };

  /// An installment plan built from a few answers, as a debt's schedule is.
  bool get builtPlan =>
      widget.operation == 'installment' &&
      widget.replacing == null &&
      values['splitMode'] != 'varied';

  /// Log a debt payment asks for the essentials; the rest of the record
  /// comes from its answers (DESIGN_SYSTEM §2 Debts). Corrections keep every
  /// field. The rules still check the whole command, and nothing saves
  /// before Review.
  bool get simplePayment =>
      widget.operation == 'debtPayment' && widget.replacing == null;

  static const coverageChoices = [
    PickerOption(
      value: 'confirmed_total',
      label: 'All of it lowers what I owe',
      description: 'Your lender confirmed the whole amount goes to your debt.',
    ),
    PickerOption(
      value: 'unresolved',
      label: "I don't know the breakdown yet",
      description: 'Logs the payment now. You can break it down later.',
    ),
    PickerOption(
      value: 'known_components',
      label: 'I have the exact breakdown',
      description: 'Enter what went to your debt, interest and fees.',
    ),
  ];

  /// Debts that can take a payment; a closed one can't.
  List<DebtProgress> get payable => [
    for (final d in overviewDebtProgress(c.snapshot, civilToday()))
      if (!d.closed) d,
  ];

  DebtProgress? get paymentDebt =>
      payable.where((d) => d.debt.id == values['debt']).firstOrNull;

  /// Extra due dates, each `id,amount`, past the one in "Which payment?".
  List<(String, String)> get extraRows => [
    for (final line in (values['extraRows'] ?? '').split('\n'))
      if (line.contains(',')) (line.split(',').first, line.split(',').last),
  ];

  void setExtraRows(List<(String, String)> rows) {
    values['extraRows'] = [for (final r in rows) '${r.$1},${r.$2}'].join('\n');
    retain();
  }

  BigInt optionalAmount(String key) {
    final text = answer(key);
    return text.isEmpty
        ? BigInt.zero
        : amountOf(text, 'Enter an amount like 1500.00.', field: key);
  }

  /// What each due date gets out of [contractual]. The row in "Which
  /// payment?" takes what's left on it; extra dates take what the user
  /// typed. Nothing else is applied: the rest stays unapplied.
  ({List<(String, BigInt)> rows, BigInt unapplied}) paymentSplit(
    BigInt contractual,
  ) {
    final open = {
      for (final (row, left)
          in paymentDebt?.due.open ?? const <(FinanceScheduleRow, BigInt)>[])
        row.id: left,
    };
    var rest = contractual;
    final extras = [
      for (final (i, (id, amount)) in extraRows.indexed)
        if (id.isNotEmpty)
          (
            id,
            amountOf(
              amount,
              'Enter an amount like 1500.00.',
              field: 'extra-$i',
            ),
          ),
    ];
    for (final (_, amount) in extras) {
      rest -= amount;
    }
    final id = values['paymentRow'] ?? '';
    final left = open[id];
    final rows = <(String, BigInt)>[];
    if (left != null && rest > BigInt.zero) {
      final take = rest < left ? rest : left;
      rows.add((id, take));
      rest -= take;
    }
    return (rows: [...rows, ...extras], unapplied: rest);
  }

  /// The record's other fields, from the answers.
  void paymentValues(Map<String, String> v) {
    final amount = amountOf(
      answer('amount'),
      'Enter the amount you paid, like 2000.00.',
      field: 'amount',
    );
    final external = optionalAmount('externalFee');
    final contractual = amount - external;
    final split = paymentSplit(contractual);
    final debt = paymentDebt;
    v['externalFee'] = phpDecimal(external);
    v['allocations'] = [
      for (final (id, value) in split.rows) '$id,${phpDecimal(value)}',
    ].join('\n');
    v['scheduleSource'] = split.rows.isEmpty ? '' : debt!.due.schedule!.id;
    v['unapplied'] = phpDecimal(split.unapplied);
    if (answer('name').isEmpty && debt != null) {
      v['name'] = 'Payment · ${debt.debt.title}';
    }
    switch (answer('certainty')) {
      case 'confirmed_total':
        v['reduction'] = phpDecimal(contractual);
        v['clearing'] = v['interest'] = v['fee'] = '0.00';
        v['principalReduction'] = v['reductionSources'] = '';
      case 'unresolved':
        v['clearing'] = phpDecimal(contractual);
        v['reduction'] = v['interest'] = v['fee'] = '0.00';
        v['principalReduction'] = v['reductionSources'] = '';
      default:
        for (final key in ['reduction', 'interest', 'fee', 'clearing']) {
          v[key] = phpDecimal(optionalAmount(key));
        }
    }
  }

  Map<String, String> get paymentDetails {
    final v = reviewed?.values ?? const <String, String>{};
    final applied = (v['allocations'] ?? '')
        .split('\n')
        .where((l) => l.isNotEmpty);
    final unapplied = v['unapplied'] ?? '0.00';
    return {
      'Applied to': applied.isEmpty
          ? 'Not tied to a due date'
          : [
              for (final line in applied)
                '${line.split(',').first}: ${c.amount(parsePhp(line.split(',').last))}',
            ].join(' · '),
      if (parsePhp(unapplied) > BigInt.zero)
        'Stays unapplied': c.amount(parsePhp(unapplied)),
      'What it covers': coverageChoices
          .firstWhere(
            (o) => o.value == v['certainty'],
            orElse: () => coverageChoices[1],
          )
          .label,
      if ((v['reference'] ?? '').isNotEmpty)
        'Lender reference': v['reference']!,
      if ((v['notes'] ?? '').isNotEmpty) 'Notes': v['notes']!,
    };
  }

  static const dateKeys = {
    'date',
    'firstDue',
    'start',
    'end',
    'endExclusive',
    'issued',
    'due',
    'postingDate',
    'targetDate',
    'lastDay',
    'from',
    'through',
  };

  /// Fields that take one kind of value, besides dates and money.
  static const wholeNumberKeys = {
    'billDay',
    'installmentCount',
    'paymentsInAll',
    debtPaymentsBeforeKey,
    'intervalDays',
    'interval',
    'monthDay',
    'count',
    'days',
  };

  /// Inputs that choose a money account.
  static const accountKeys = {'account', 'fromAccount'};

  void frequencyChanged(String _) {
    if (values['frequency'] == '') {
      clearCadence([
        'firstDue',
        'intervalDays',
        'installmentAmount',
        'installmentCount',
        'totalAmount',
        'paymentAmounts',
        'paymentChanges',
      ]);
      values['splitMode'] = widget.replacing == null ? 'equal' : '';
    } else if (values['frequency'] == 'once') {
      // One payment has no interval, split or payment amount (R6).
      clearCadence([
        'intervalDays',
        'installmentAmount',
        'installmentCount',
        'totalAmount',
        'paymentAmounts',
        'paymentChanges',
        'splitMode',
      ]);
    } else if (values['frequency'] != 'custom') {
      clearCadence(['intervalDays']);
    }
  }

  /// "One payment or several?" sets the frequency for one payment, and
  /// leaves how often to choose for several.
  void payBackChanged(String choice) {
    if (choice == 'once') {
      values['frequency'] = 'once';
      frequencyChanged('once');
    } else if (choice == '') {
      values['frequency'] = '';
      frequencyChanged('');
    } else if (values['frequency'] == 'once') {
      // The date stays for when how often is chosen.
      values['frequency'] = '';
      values['splitMode'] = 'equal';
    }
    // Most lenders bill monthly: a debt I'm already paying starts there.
    if (choice == 'several' &&
        alreadyPaying &&
        (values['frequency'] ?? '').isEmpty) {
      values['frequency'] = 'monthly';
    }
    retain();
  }

  /// Add a debt's first question (0.9, §3): a new loan opens Log a new loan
  /// in this page's place, with any name, lender and type already typed.
  void debtStartChanged(String choice) {
    if (choice != 'new') {
      retain();
      return;
    }
    final carried = {
      for (final key in const ['name', 'lender', 'debtType', 'notes'])
        if (answer(key).isNotEmpty) key: answer(key),
    };
    unawaited(writes.then((_) => c.store.discardDraft(draftKey)));
    replaceDemoPage(
      context,
      NativeFinanceEditor(
        controller: c,
        operation: 'borrowing',
        title: 'Log a new loan',
        initial: carried,
      ),
      'finance/borrowing',
      title: 'Log a new loan',
    );
  }

  /// Payments on the chosen debt that still have no breakdown.
  Map<String, String> breakdownChoices() {
    final debt = debtFor(values['debt']);
    return {
      for (final p in debtPaymentRows(c.snapshot, debt: debt?.actionId))
        if (p.left > BigInt.zero)
          p.record.id:
              '${p.record.title} · ${formDay(p.date)} · ${c.amount(p.left)} left',
    };
  }

  String? helpFor(FinanceInput input) {
    if (input.key == 'amount' && alreadyPaying) return owedHelp();
    if (input.key == 'amount' && recordType == 'debtPayoff') {
      final debt = debtFor(values['debt']);
      if (debt != null) {
        final owed = -financeBalance(
          c.snapshot,
          'debt_liability',
          'debt',
          debt.actionId,
          through: civilToday(),
        );
        return 'What you owe now: ${c.amount(owed)}';
      }
    }
    if (input.key == 'amount' && recordType == 'budgetPeriod') {
      final first = values['periodStart'] ?? '';
      final series = c.snapshot.current
          .where(
            (r) => r.id == values['series'] || r.actionId == values['series'],
          )
          .firstOrNull;
      final period = series == null || first.isEmpty
          ? null
          : budgetPeriods(
              c.snapshot,
              series.actionId,
              first,
            ).where((p) => p.start == first).firstOrNull;
      if (period != null) {
        final name = periodHeading(period.start, lastDay(period.endExclusive));
        return c.amountsHidden
            ? 'For $name. Other periods keep their limit.'
            : 'For $name. Other periods keep ${c.amount(period.terms.amount)}.';
      }
    }
    if (input.key == 'amount' && recordType == 'reservation') {
      final goal = c.snapshot.current
          .where((r) => r.id == values['goal'])
          .firstOrNull;
      final account = values['account'] ?? '';
      if (goal != null && account.isNotEmpty) {
        final held = savingsReserved(
          c.snapshot,
          goal: goal.actionId,
          account: account,
        );
        final all = savingsReserved(c.snapshot, account: account);
        final free = eligibleSavings(c.snapshot, account, civilToday()) - all;
        return c.amountsHidden
            ? null
            : 'Set aside here now: ${c.amount(held)}. Not set aside yet: ${c.amount(free < BigInt.zero ? BigInt.zero : free)}.';
      }
    }
    return input.help;
  }

  /// The chosen card's action id: every record on a card stores that.
  String? get chosenCard => debtFor(values['card'])?.actionId;

  /// What a picker offers, given the answers so far (DESIGN_SYSTEM §2): only
  /// records the rules would accept on this card or item, in plain names. A
  /// value already chosen stays listed, so a correction keeps showing it.
  Map<String, String>? optionsFor(FinanceInput input) {
    final all = input.options;
    if (all == null) return null;
    final s = c.snapshot, today = civilToday();
    final card = chosenCard;
    bool onCard(LocalRevision r) => card != null && r.values['card'] == card;
    final limited = switch ((recordType, input.key)) {
      ('statementLink' || 'cardAllocation', 'statement') => {
        for (final r in s.current)
          if (financeType(r) == 'statement' && onCard(r)) r.id: r.title,
      },
      ('statementLink', 'activity') => {
        for (final r in s.current)
          if (const {
                'cardPurchase',
                'cardPayment',
                'cardRefund',
                'cardFee',
                'cardInterest',
              }.contains(financeType(r)) &&
              onCard(r) &&
              !s.current.any(
                (l) =>
                    financeType(l) == 'statementLink' &&
                    l.values['activity'] == r.id,
              ))
            r.id: recordChoice(r),
      },
      ('cardAllocation', 'payment') => {
        for (final r in s.current)
          if (const {'cardPayment', 'cardRefund'}.contains(financeType(r)) &&
              onCard(r) &&
              unmatchedCredit(s, r) > BigInt.zero)
            r.id: c.amountsHidden
                ? recordChoice(r)
                : '${recordChoice(r)} · ${c.amount(unmatchedCredit(s, r))} left',
      },
      ('cardRefund', 'purchase') => {
        for (final r in s.current)
          if (financeType(r) == 'cardPurchase' && onCard(r))
            r.id: recordChoice(r),
      },
      ('installment', 'purchase') => {
        for (final r in s.current)
          if (financeType(r) == 'cardPurchase' &&
              onCard(r) &&
              !s.current.any(
                (p) =>
                    financeType(p) == 'installment' &&
                    p.values['purchase'] == r.id,
              ))
            r.id: recordChoice(r),
      },
      ('installmentApplication', 'plan') => {
        for (final r in s.current)
          if (financeType(r) == 'installment' && onCard(r)) r.id: r.title,
      },
      ('installmentApplication', 'row') => {
        if (card != null)
          for (final plan in planRows(s, card, today))
            if (plan.id == values['plan'])
              for (final p in plan.payments)
                if (!p.done)
                  p.row.id: c.amountsHidden
                      ? '${p.row.id} · ${formDay(p.row.date)}'
                      : '${p.row.id} · ${formDay(p.row.date)} · ${c.amount(p.left)} left',
      },
      ('installmentApplication', 'payment') => {
        for (final r in s.current)
          if (financeType(r) == 'cardAllocation' && onCard(r))
            r.id: recordChoice(r),
      },
      ('recurrenceGenerate', 'rule') => {
        for (final r in s.current)
          if (financeType(r) == 'recurrence' && r.values['status'] == 'active')
            r.id: r.title,
      },
      ('occurrenceOverride' || 'recurrenceLink', 'rule') => {
        for (final o in recurringOccurrences(s, '1900-01-01', '2199-12-31'))
          if (const {'planned', 'linked'}.contains(o.state))
            o.rule.id: o.rule.title,
      },
      ('occurrenceOverride' || 'recurrenceLink', 'logicalDate') => {
        for (final o in recurringOccurrences(s, '1900-01-01', '2199-12-31'))
          if (o.rule.id == values['rule'] &&
              const {'planned', 'linked'}.contains(o.state))
            o.logicalDate: formDay(o.due),
      },
      ('recurrenceLink', 'actual') => () {
        final rule = s.revisions
            .where((r) => r.id == values['rule'])
            .firstOrNull;
        final income = rule?.values['recurringKind'] == 'income';
        return {
          for (final r in s.current)
            if (income
                ? r.kind == 'income'
                : const {'expense', 'cardPurchase'}.contains(financeType(r)))
              r.id: recordChoice(r),
        };
      }(),
      ('recurrenceUnlink', 'link') => {
        for (final r in s.current)
          if (financeType(r) == 'recurrenceLink' &&
              !s.current.any(
                (u) =>
                    financeType(u) == 'recurrenceUnlink' &&
                    u.values['link'] == r.id,
              ))
            r.id: r.title,
      },
      ('fileDetach', 'file') => {
        for (final r in s.current)
          if (financeType(r) == 'financialFile' &&
              !financialFileDetached(s, r.id))
            r.id: r.title,
      },
      ('budget', 'category') => all,
      _ => null,
    };
    if (limited == null) return all;
    final kept = values[input.key];
    return {
      ...limited,
      if (kept != null && kept.isNotEmpty && !limited.containsKey(kept))
        kept: all[kept] ?? kept,
    };
  }

  /// The picker to fill first, when one depends on another.
  String? waitingOn(FinanceInput input) => switch ((recordType, input.key)) {
    (
      'statementLink' || 'cardAllocation',
      'statement' || 'activity' || 'payment',
    ) ||
    ('cardRefund' || 'installment', 'purchase') ||
    (
      'installmentApplication',
      'plan' || 'payment',
    ) when (values['card'] ?? '').isEmpty => 'Choose the card first.',
    ('installmentApplication', 'row') when (values['plan'] ?? '').isEmpty =>
      'Choose the plan first.',
    ('occurrenceOverride' || 'recurrenceLink', 'logicalDate')
        when (values['rule'] ?? '').isEmpty =>
      'Choose the item first.',
    _ => null,
  };

  void fill(String key, String value) {
    values[key] = value;
    fields[key]?.text = value;
  }

  /// A choice can fill what follows from it, and clears what no longer fits.
  void picked(String key) {
    final s = c.snapshot, today = civilToday();
    final type = recordType;
    if (key == 'card') {
      for (final k in const [
        'statement',
        'activity',
        'purchase',
        'plan',
        'payment',
        'row',
      ]) {
        if (values.containsKey(k)) values[k] = '';
      }
    }
    if (key == 'plan') values['row'] = '';
    if (key == 'rule') values['logicalDate'] = '';
    if (type == 'cardRefund' && key == 'purchase') {
      final bought = s.current
          .where((r) => r.id == values['purchase'])
          .firstOrNull
          ?.postings
          .where((p) => p.ledger == 'expense')
          .firstOrNull;
      if (bought?.category != null) values['category'] = bought!.category!;
    }
    if (type == 'cardAllocation' &&
        answer('amount').isEmpty &&
        const {'statement', 'payment'}.contains(key)) {
      final credit = s.current
          .where((r) => r.id == values['payment'])
          .firstOrNull;
      final rows = chosenCard == null
          ? const <StatementRow>[]
          : statementRows(s, chosenCard!, today);
      final statement = rows
          .where((r) => r.id == values['statement'])
          .firstOrNull;
      if (credit != null && statement != null) {
        fill('amount', phpDecimal(matchableAmount(s, credit, statement)));
      }
    }
    if (type == 'installmentApplication' && key == 'row') {
      final plan = chosenCard == null
          ? null
          : planRows(
              s,
              chosenCard!,
              today,
            ).where((p) => p.id == values['plan']).firstOrNull;
      final row = plan?.payments
          .where((p) => p.row.id == values['row'])
          .firstOrNull;
      if (row != null) fill('amount', phpDecimal(row.left));
    }
    if (const {'occurrenceOverride', 'recurrenceLink'}.contains(type) &&
        key == 'logicalDate') {
      final date = recurringOccurrences(s, '1900-01-01', '2199-12-31')
          .where(
            (o) =>
                o.rule.id == values['rule'] &&
                o.logicalDate == values['logicalDate'],
          )
          .firstOrNull;
      if (date != null) {
        fill(
          'amount',
          phpDecimal(type == 'recurrenceLink' ? date.remaining : date.expected),
        );
        if (type == 'occurrenceOverride') values['due'] = date.due;
      }
    }
    setState(() {});
  }

  /// The months an account offers (16.7, picked 29 November): a toggle per
  /// length, and Custom for another (`MonthsOffered`; my review, 1 December:
  /// Custom is set up here, a purchase only picks one of these).
  Widget termsInput(FinanceInput input) {
    List<int> chosen;
    try {
      chosen = parseTerms(answer('terms')) ?? const [];
    } on FormatException {
      chosen = const [];
    }
    return shaken(
      'terms',
      Padding(
        key: anchor('terms'),
        padding: gapAbove(),
        child: MonthsOffered(
          keyPrefix: 'native-term',
          label: input.label,
          chosen: chosen,
          helper: input.help,
          errorText: problemFor('terms'),
          onChanged: (next) =>
              setState(() => changed('terms', writeTerms(next))),
        ),
      ),
    );
  }

  /// Pay ‹month› (16.7, picked 29 November): the month's payments folded
  /// under the amount, so the total can be checked against the provider's.
  Widget monthItems() {
    final month = PlanMonth.parse(values['month'] ?? '');
    final account = creditAccounts(c.snapshot, civilToday())
        .where((a) => a.card.id == values['card'] || a.id == values['card'])
        .firstOrNull;
    final m = month == null ? null : account?.at(month);
    if (m == null || account == null) return const SizedBox.shrink();
    final shown = c.amountsHidden ? null : c.amount;
    final name = monthName(m.month, civilToday());
    final lines = [
      for (final st in m.statements)
        ('Statement due ${formDay(st.due)}', 'Still due', st.stillDue),
      for (final i in m.items)
        (
          i.title,
          '${i.number} of ${i.term}${m.byStatement ? ' · on the statement' : ''}',
          i.amount,
        ),
    ];
    final text = Theme.of(context).textTheme;
    final cc = CraftTheme.of(context);
    return Padding(
      key: const ValueKey('native-month-items'),
      padding: gapAbove(),
      child: FormMoreDetails(
        label: m.byStatement
            ? '$name’s statement'
            : '$name’s ${m.items.length} ${m.items.length == 1 ? 'item' : 'items'}',
        children: [
          for (final (title, detail, amount) in lines)
            AdaptiveRow(
              title: title,
              subtitle: detail,
              trailing: MoneyAmount(shown?.call(amount)),
            ),
          if (m.paid > BigInt.zero)
            Padding(
              padding: const EdgeInsets.only(top: Space.xs),
              child: Text(
                c.amountsHidden
                    ? 'Part of it is paid already.'
                    : '${c.amount(m.paid)} of ${c.amount(m.total)} is paid already.',
                style: text.bodySmall?.copyWith(color: cc.secondary),
              ),
            ),
        ],
      ),
    );
  }

  /// Whether a pay-later account's provider is typed after Another provider….
  bool otherProvider = false;

  /// A pay-later account's provider (my review, 1 December: a dropdown, not
  /// chips): the usual ones, then Another provider…, which opens a field for
  /// its name. One anchor: the dropdown's, or the name's once it shows.
  Widget providerInput(FinanceInput input) {
    final now = answer('issuer');
    final listed = payLaterProviders.contains(now);
    final other = otherProvider || (now.isNotEmpty && !listed);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          key: other ? null : anchor('issuer'),
          padding: gapAbove(),
          child: OptionPicker<String>(
            key: const ValueKey('native-provider'),
            label: input.label,
            style: PickerStyle.dropdown,
            required: input.required,
            helper:
                input.help ?? 'Pick it, or Another provider… to type its name.',
            errorText: other ? null : problemFor('issuer'),
            value: other ? 'other' : (listed ? now : null),
            options: [
              for (final p in payLaterProviders)
                PickerOption(value: p, label: p),
              const PickerOption(value: 'other', label: 'Another provider…'),
            ],
            onChanged: (v) => setState(() {
              otherProvider = v == 'other';
              final name = otherProvider ? (listed ? '' : now) : v;
              controllerFor('issuer').text = name;
              changed('issuer', name);
            }),
          ),
        ),
        if (other)
          textInput(
            'issuer',
            'Provider’s name',
            required: input.required,
            helper: 'As it shows in its app.',
          ),
      ],
    );
  }

  /// One toggle per weekday, stored as ISO numbers, Monday first.
  Widget weekdayInput() {
    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final text = Theme.of(context).textTheme;
    final chosen = answer('weekdays').split(',').toSet();
    final problem = problemFor('weekdays');
    return shaken(
      'weekdays',
      Padding(
        key: anchor('weekdays'),
        padding: gapAbove(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('On these days', style: text.labelMedium),
            const SizedBox(height: Space.xs),
            if (problem == null) ...[
              Text(
                formHelp('weekdays', 'On these days')!,
                style: text.bodySmall?.copyWith(
                  color: CraftTheme.of(context).secondary,
                ),
              ),
              const SizedBox(height: Space.xs),
            ],
            Wrap(
              spacing: Space.xs,
              runSpacing: Space.xs,
              children: [
                for (final (i, name) in names.indexed)
                  FilterChip(
                    key: ValueKey('native-weekday-${i + 1}'),
                    label: Text(name),
                    selected: chosen.contains('${i + 1}'),
                    onSelected: (on) {
                      final next = {...chosen}..remove('');
                      on ? next.add('${i + 1}') : next.remove('${i + 1}');
                      setState(
                        () => changed(
                          'weekdays',
                          (next.toList()..sort()).join(','),
                        ),
                      );
                    },
                  ),
              ],
            ),
            if (problem != null) ...[
              const SizedBox(height: Space.xs),
              Text(
                problem,
                style: text.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget fieldFor(FinanceInput input) {
    final key = input.key, label = input.label;
    if (key == 'acknowledge') return consentInput();
    if (key == 'weekdays') return weekdayInput();
    if (key == 'terms') return termsInput(input);
    if (key == 'issuer' && values['cardKind'] == 'later') {
      return providerInput(input);
    }
    if (key == 'from' && recordType == 'budgetSeries') {
      final choices = fromChoices;
      // A new pattern leaves only the next period to choose.
      if (!choices.containsKey(values['from']) && choices.isNotEmpty) {
        values['from'] = choices.keys.first;
      }
      return pickInput(
        key,
        label,
        choices,
        required: true,
        info: input.info,
        helper: patternChanged
            ? 'A new repeat pattern starts with the next period.'
            : null,
        onChanged: (_) => picked(key),
      );
    }
    if (dateKeys.contains(key)) {
      return dateInput(
        key,
        key == 'firstDue' && oneSchedulePayment ? 'When is it due?' : label,
        helper: input.help,
        required: !input.optional,
      );
    }
    if (key == 'debtStart') {
      return pickInput(
        key,
        label,
        input.options!,
        required: true,
        helper: input.help,
        style: PickerStyle.segmented,
        onChanged: debtStartChanged,
      );
    }
    if (key == 'payBack') {
      return pickInput(
        key,
        label,
        input.options!,
        // "You can add the schedule later" only while it's Not now.
        helper: answer('payBack').isEmpty ? input.help : null,
        style: PickerStyle.segmented,
        onChanged: payBackChanged,
      );
    }
    if (input.options != null) {
      final classifying =
          key == 'payment' && recordType == 'debtClassification';
      final options = classifying ? breakdownChoices() : optionsFor(input)!;
      // A debt schedule's split differs in effect: a radio list that says
      // what each does (0.9, §4). A card installment plan keeps its own.
      final split = key == 'splitMode' && recordType != 'installment';
      return pickInput(
        key,
        label,
        options,
        required: input.required,
        helper: input.help,
        info: input.info,
        disabledReason:
            key == 'splitMode' &&
                recordType != 'installment' &&
                paymentCount == null
            ? 'Enter how many payments are left first.'
            : waitingOn(input),
        onChanged: key == 'frequency' && recordType != 'recurrence'
            ? frequencyChanged
            : (_) => picked(key),
        descriptions: accountKeys.contains(key)
            ? balanceLines(options, key)
            : split
            ? debtSplitDescriptions
            : const {},
        style: split ? PickerStyle.radio : PickerStyle.dropdown,
      );
    }
    if (input.money) {
      return amountInput(
        key,
        label,
        helper: helpFor(input),
        info: input.info,
        required: input.required,
        signed: input.signed,
        zeroHint: input.zeroHint,
      );
    }
    return textInput(
      key,
      label,
      helper: input.help,
      info: input.info,
      required: input.required,
      lines: input.lines,
      input: wholeNumberKeys.contains(key) ? FieldInput.wholeNumber : null,
    );
  }

  /// A problem no field can show.
  List<Widget> formProblem(Iterable<String?> shown) {
    final message = errorMessage;
    return [
      if (message != null && !shown.contains(errorField)) ...[
        InlineNotice(message, tone: NoticeTone.error, live: true),
        const SizedBox(height: Space.md),
      ],
    ];
  }

  List<Widget> formFields() {
    final shown = [
      if (widget.operation != 'financeReversal') ...inputs.where(visible),
      if (widget.replacing != null && !inputs.any((i) => i.key == 'reason'))
        const FinanceInput('reason', 'Why you are changing this'),
    ];
    // Add a debt (0.9, §3): One payment's date comes after the amount it
    // says, so What you owe now and Balance as of follow One payment or
    // several? unless the payments work them out.
    if (recordType == 'debtImport' &&
        widget.replacing == null &&
        !alreadyPaying) {
      final due = shown.where((i) => i.key == 'firstDue').firstOrNull;
      if (due != null) {
        shown.remove(due);
        shown.insert(shown.indexWhere((i) => i.key == 'date') + 1, due);
      }
    }
    final more = shown.where((i) => i.more).toList();
    return [
      ...formProblem([
        for (final i in shown) i.key,
        'paymentTotal',
        if ((errorField?.startsWith('payment-') ?? false) ||
            (errorField?.startsWith('same-') ?? false))
          errorField,
      ]),
      for (final input in shown.where((i) => !i.more)) ...[
        fieldFor(input),
        if (input.key == 'amount' &&
            recordType == 'cardPayment' &&
            (values['month'] ?? '').isNotEmpty)
          monthItems(),
        if (input.key == 'end' && firstPeriod != null)
          Padding(
            key: const ValueKey('native-first-period'),
            padding: gapAbove(),
            child: Text(
              firstPeriod!,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: CraftTheme.of(context).secondary),
            ),
          ),
        if (input.key == 'account' && needsConsent) consentInput(),
        if (input.key == 'firstDue' &&
            oneSchedulePayment &&
            recordType != 'installment')
          onePaymentLine(),
        if (input.key == 'splitMode' &&
            recordType != 'installment' &&
            answer('frequency').isNotEmpty &&
            paymentCount != null)
          switch (answer('splitMode')) {
            'varied' => paymentAmountFields(),
            'divide' => divideSummary(),
            // The same amount: its list follows the amount it repeats.
            _ => const SizedBox.shrink(),
          },
        if (input.key == 'installmentAmount' &&
            recordType != 'installment' &&
            !alreadyPaying &&
            answer('frequency').isNotEmpty &&
            paymentCount != null)
          sameAmountFields(),
        // A debt I'm already paying (0.9, §3, picked 11 December 2026): what
        // it works out under the next due date, the difference under What
        // you owe now, and every payment left after Balance as of.
        if (input.key == 'firstDue' && alreadyPaying) alreadyPayingLine(),
        if (input.key == 'amount' && alreadyPaying) ...useWorkedOutButton(),
        if (input.key == 'date' && alreadyPaying && paymentCount != null)
          sameAmountFields(summary: false),
      ],
      if (more.isNotEmpty) ...[
        SizedBox(height: CompactForm.fieldGap(context)),
        FormMoreDetails(
          open: more.any((i) => i.key == errorField),
          children: [for (final input in more) fieldFor(input)],
        ),
      ],
      if (needsConsent && !shown.any((i) => i.key == 'account')) consentInput(),
      if (recordType == 'recordDetails')
        Padding(
          key: const ValueKey('native-details-help'),
          padding: gapAbove(),
          child: Text(
            switch (values['recordKind']) {
              'debt' => 'Amounts, dates and the schedule are changed from the debt’s other actions.',
              'card' => 'The credit limit and statements are changed from the card’s other actions.',
              'account' => 'The account type and the day its balance starts stay as they are.',
              _ => 'Whether it’s for spending or income stays as it is.',
            },
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: CraftTheme.of(context).secondary),
          ),
        ),
    ];
  }

  /// Where the amount goes, as the user changes it.
  Widget paymentPreview() {
    final text = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: CraftTheme.of(context).secondary);
    try {
      final amount = amountOf(answer('amount'), '', field: 'amount');
      final split = paymentSplit(amount - optionalAmount('externalFee'));
      if (split.rows.isEmpty) return const SizedBox.shrink();
      final parts = [
        for (final (id, value) in split.rows) '${c.amount(value)} goes to $id',
        if (split.unapplied > BigInt.zero)
          '${c.amount(split.unapplied)} stays unapplied',
      ];
      return Padding(
        padding: const EdgeInsets.only(top: Space.xs),
        child: Text(
          parts.join(' · '),
          key: const ValueKey('payment-preview'),
          style: text,
        ),
      );
    } on LocalRuleException {
      return const SizedBox.shrink();
    }
  }

  List<Widget> extraRowInputs(Map<String, String> rows) {
    final extras = extraRows;
    return [
      for (final (i, (id, _)) in extras.indexed) ...[
        Padding(
          padding: EdgeInsets.only(top: CompactForm.fieldGap(context)),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: OptionPicker<String>(
                  label: 'Also applied to',
                  style: PickerStyle.dropdown,
                  value: id,
                  options: [
                    for (final e in rows.entries)
                      if (e.key.isNotEmpty)
                        PickerOption(value: e.key, label: e.value),
                  ],
                  onChanged: (x) => setExtraRows([
                    for (final (n, row) in extras.indexed)
                      n == i ? (x, row.$2) : row,
                  ]),
                ),
              ),
              const SizedBox(width: Space.sm),
              SizedBox(
                width: Space.xxxl * 3,
                child: AmountField(
                  key: ValueKey('native-extra-$i'),
                  label: 'Amount',
                  controller: controllerFor('extra-$i'),
                  errorText: problemFor('extra-$i'),
                  onChanged: (x) => setExtraRows([
                    for (final (n, row) in extras.indexed)
                      n == i ? (row.$1, x) : row,
                  ]),
                ),
              ),
              BesideFields(
                child: AppIconButton(
                  icon: Icons.close,
                  tooltip: 'Remove this due date',
                  variant: AppIconButtonVariant.destructive,
                  onPressed: () {
                    final next = [
                      for (final (n, row) in extras.indexed)
                        if (n != i) row,
                    ];
                    for (final (n, row) in next.indexed) {
                      controllerFor('extra-$n').text = row.$2;
                    }
                    setExtraRows(next);
                  },
                ),
              ),
            ],
          ),
        ),
      ],
      if (rows.length > extras.length + 1)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: CardLink(
            'Add another due date',
            icon: Icons.add,
            onPressed: () => setExtraRows([...extras, ('', '')]),
          ),
        ),
    ];
  }

  List<Widget> paymentFields() {
    final debts = payable;
    final debt = paymentDebt;
    final rows = <String, String>{
      '': 'Not tied to a due date',
      for (final (row, left)
          in debt?.due.open ?? const <(FinanceScheduleRow, BigInt)>[])
        row.id: '${row.id} · ${formDay(row.date)} · ${c.amount(left)} left',
    };
    final accounts = {
      for (final a in c.snapshot.accounts.where((a) => !a.archived))
        a.id: a.name,
    };
    final categories = c.categoryChoices('expense');
    final known = answer('certainty') == 'known_components';
    return [
      ...formProblem(paymentShownKeys),
      pickInput(
        'debt',
        'Debt',
        {for (final d in debts) d.debt.id: d.debt.title},
        required: true,
        onChanged: (_) {
          values['paymentRow'] = values['extraRows'] = '';
          setState(() {});
        },
      ),
      pickInput(
        'paymentRow',
        'Which payment?',
        rows,
        helper: 'Only a payment logged against a due date counts toward it.',
        disabledReason: debt == null ? 'Choose the debt first.' : null,
        onChanged: (id) {
          final left = debt?.due.open
              .where((o) => o.$1.id == id)
              .firstOrNull
              ?.$2;
          if (left != null && answer('amount').isEmpty) {
            values['amount'] = controllerFor('amount').text = phpDecimal(left);
          }
          setState(() {});
        },
      ),
      amountInput('amount', 'Amount', required: true),
      paymentPreview(),
      pickInput(
        'account',
        'Paid from',
        accounts,
        required: true,
        descriptions: balanceLines(accounts, 'account'),
      ),
      if (needsConsent) consentInput(),
      dateInput('date', 'Date', required: true),
      shaken(
        'certainty',
        Padding(
          key: anchor('certainty'),
          padding: gapAbove(info: true),
          child: OptionPicker<String>(
            helper: 'Pick the first only if your lender confirmed it.',
            key: const ValueKey('native-select-certainty'),
            label: 'What does this payment cover?',
            style: PickerStyle.radio,
            value: answer('certainty'),
            info: 'Only choose the first if your lender confirmed it. If you are not sure, log it now and break it down later.',
            errorText: problemFor('certainty'),
            options: coverageChoices,
            onChanged: (x) => setState(() => changed('certainty', x)),
          ),
        ),
      ),
      if (known) ...[
        amountInput('reduction', 'Lowers what you owe', zeroHint: true),
        amountInput(
          'principalReduction',
          'Part of that which is principal',
          helper: 'Leave this blank if your lender did not say.',
        ),
        amountInput('interest', 'New interest', zeroHint: true),
        amountInput('fee', 'New fee', zeroHint: true),
        pickInput('interestCategory', 'Interest category', categories),
        pickInput('feeCategory', 'Fee category', categories),
        amountInput('clearing', 'Still without a breakdown', zeroHint: true),
      ],
      SizedBox(height: CompactForm.fieldGap(context)),
      FormMoreDetails(
        open: const {
          'externalFee',
          'reference',
          'notes',
          'name',
        }.contains(errorField),
        children: [
          amountInput(
            'externalFee',
            'Fee you paid to send it',
            helper: 'For example a transfer fee. It counts as spending.',
            zeroHint: true,
          ),
          ...extraRowInputs(rows),
          if (known)
            textInput(
              'reductionSources',
              'Charges this lowers',
              lines: 4,
              helper: 'One per line: the charge record, then the amount.',
            ),
          textInput('reference', 'Lender reference'),
          textInput('notes', 'Notes', lines: 3),
          textInput(
            'name',
            'Description',
            helper: 'Leave this blank to use "Payment · ‹debt›".',
          ),
        ],
      ),
    ];
  }

  /// The fields that can show their own error.
  Set<String?> get paymentShownKeys => {
    'debt',
    'paymentRow',
    'amount',
    'account',
    'date',
    'certainty',
    'externalFee',
    'reference',
    'notes',
    'name',
    if (answer('certainty') == 'known_components') ...[
      'reduction',
      'principalReduction',
      'interest',
      'fee',
      'clearing',
    ],
  };

  void clearCadence(Iterable<String> keys) {
    for (final key in keys) {
      values[key] = '';
      fields[key]?.text = '';
    }
    if (keys.contains('paymentAmounts')) {
      for (final entry in fields.entries) {
        if (entry.key.startsWith('payment-')) entry.value.text = '';
      }
    }
    if (keys.contains('paymentChanges')) {
      for (final entry in fields.entries) {
        if (entry.key.startsWith('same-')) entry.value.text = '';
      }
    }
  }

  List<String> get payments => (values['paymentAmounts'] ?? '').split('\n');

  BigInt amountOf(String text, String message, {String? field}) {
    try {
      return parsePhp(text.trim());
    } on FormatException {
      reject(message, field: field);
    }
  }

  LocalRevision? debtFor(String? ref) => ref == null || ref.isEmpty
      ? null
      : c.snapshot.current
            .where((r) => r.id == ref || r.actionId == ref)
            .firstOrNull;

  /// The exact amount the schedule must add up to: what is still owed on an
  /// existing debt, or the recognized liability being entered right now.
  BigInt debtTarget() {
    if (simpleSchedule) {
      final debt = debtFor(values['debt']);
      if (debt == null) {
        reject('Choose the debt this schedule belongs to.', field: 'debt');
      }
      final owed = -financeBalance(
        c.snapshot,
        'debt_liability',
        'debt',
        debt.actionId,
        through: civilToday(),
      );
      if (owed <= BigInt.zero) {
        reject(
          'This debt has nothing left to pay, so there is nothing to schedule.',
          field: 'debt',
        );
      }
      return owed;
    }
    final amount = amountOf(
      answer('amount'),
      'Enter the debt amount above first.',
      field: 'amount',
    );
    if (amount <= BigInt.zero) {
      reject('Enter the debt amount above first.', field: 'amount');
    }
    final fee = answer('financedFee').isEmpty
        ? BigInt.zero
        : amountOf(
            answer('financedFee'),
            'Enter the financed fee like 0.00.',
            field: 'financedFee',
          );
    return widget.operation == 'borrowing' ? amount + fee : amount;
  }

  /// Installment rows from the plain answers, with plain-language errors.
  String cadenceRows() {
    // Before One payment or several? is answered, How often isn't on screen.
    if (answer('frequency').isEmpty &&
        answer('payBack').isEmpty &&
        inputs.any((i) => i.key == 'payBack')) {
      reject('Choose one payment or several.', field: 'payBack');
    }
    if (answer('frequency').isEmpty) {
      reject('Choose how often you pay.', field: 'frequency');
    }
    if (answer('frequency') == 'custom') {
      try {
        debtIntervalDays(answer('intervalDays'));
      } on LocalRuleException catch (e) {
        reject(e.message, field: 'intervalDays');
      }
    }
    if (answer('firstDue').isEmpty) {
      reject('Enter the date of your next payment.', field: 'firstDue');
    }
    try {
      civilDate(answer('firstDue'));
    } on FormatException catch (e) {
      reject(e.message, field: 'firstDue');
    }
    if (oneSchedulePayment) {
      return debtScheduleRows(
        firstDue: answer('firstDue'),
        frequency: 'once',
        amounts: [debtTarget()],
      );
    }
    // A debt I'm already paying: payments left from payments in all and
    // those made, each with its error on its own field (0.9, §3).
    if (alreadyPaying) {
      final all = int.tryParse(answer('paymentsInAll'));
      if (all == null) {
        reject(
          'Enter how many payments there are in all, a whole number like 12.',
          field: 'paymentsInAll',
        );
      }
      final made = paymentsMade;
      if (made == null) {
        reject(
          'Enter how many payments you’ve already made, or 0.',
          field: debtPaymentsBeforeKey,
        );
      }
      debtPaymentsLeft(all, made);
      // The lender's amount is asked first, so its problem comes first.
      regularAmount();
    }
    final count = paymentCount;
    if (count == null) {
      reject(
        'Enter how many payments are left, a whole number from 1 to 120.',
        field: 'installmentCount',
      );
    }
    final split = splitChoice;
    if (split.isEmpty) {
      reject('Choose how the payments are split.', field: 'splitMode');
    }
    final target = debtTarget();
    List<BigInt> amounts;
    if (split == 'varied') {
      final entered = payments;
      amounts = [
        for (var i = 0; i < count; i++)
          amountOf(
            i < entered.length ? entered[i] : '',
            'Enter the amount for payment ${i + 1}, like 2000.00.',
            field: 'payment-$i',
          ),
      ];
      for (var i = 0; i < count; i++) {
        if (amounts[i] <= BigInt.zero) {
          reject(
            'Payment ${i + 1} must be more than zero.',
            field: 'payment-$i',
          );
        }
      }
      final sum = sumMinor(amounts);
      if (sum != target) {
        reject(
          'The payments add up to ${c.amount(sum)}, but the debt is ${c.amount(target)}. The payments must add up to the debt exactly.',
          field: 'paymentTotal',
        );
      }
    } else if (split == 'equal') {
      amounts = sameAmounts(target, count);
      final off = debtTotalDifference(amounts, target);
      if (off != BigInt.zero) {
        reject(
          'The payments add up to ${c.amount(sumMinor(amounts))}: ${totalLine(off, target)}. Check the payments you changed.',
          field: 'paymentTotal',
        );
      }
    } else {
      try {
        amounts = debtSplitAmounts(target, count);
      } on LocalRuleException catch (e) {
        reject(e.message, field: 'installmentCount');
      }
    }
    try {
      return debtScheduleRows(
        firstDue: answer('firstDue'),
        frequency: answer('frequency'),
        amounts: amounts,
        intervalDays: answer('intervalDays'),
        firstNumber: firstNumber,
      );
    } on FormatException catch (e) {
      reject(e.message, field: 'firstDue');
    }
  }

  /// The regular amount, for the same amount each time.
  BigInt regularAmount() {
    final each = amountOf(
      answer('installmentAmount'),
      'Enter the amount of each payment, like 1984.67.',
      field: 'installmentAmount',
    );
    if (each <= BigInt.zero) {
      reject(
        'Enter an amount above zero for each payment.',
        field: 'installmentAmount',
      );
    }
    return each;
  }

  /// The payments I changed from the regular amount, by index.
  List<String> get changes => (values['paymentChanges'] ?? '').split('\n');

  Map<int, BigInt> changedAmounts(int count) {
    final typed = changes;
    return {
      for (var i = 0; i < count && i < typed.length; i++)
        if (typed[i].trim().isNotEmpty)
          i: () {
            final amount = amountOf(
              typed[i],
              'Enter the amount for payment ${i + firstNumber}, like 1984.67.',
              field: 'same-$i',
            );
            if (amount <= BigInt.zero) {
              reject(
                'Payment ${i + firstNumber} must be more than zero.',
                field: 'same-$i',
              );
            }
            return amount;
          }(),
    };
  }

  /// The same amount each time, with any payment I changed (0.9, §4).
  List<BigInt> sameAmounts(BigInt target, int count) {
    final each = regularAmount();
    final changed = changedAmounts(count);
    try {
      return debtSameAmounts(target, count, each, changed: changed);
    } on LocalRuleException catch (e) {
      reject(e.message, field: e.field ?? 'installmentAmount');
    }
  }

  /// "₱0.12 more than you owe", "₱0.12 less than you owe", or that it adds
  /// up, for a total [off] from [target].
  String totalLine(BigInt off, BigInt target) => c.amountsHidden
      ? (off == BigInt.zero
            ? 'Adds up to what you owe ✓'
            : off > BigInt.zero
            ? 'More than you owe'
            : 'Less than you owe')
      : off == BigInt.zero
      ? 'Adds up to ${c.amount(target)} ✓'
      : off > BigInt.zero
      ? '${c.amount(off)} more than you owe'
      : '${c.amount(-off)} less than you owe';

  String previewRows(String rows) {
    final list = financeSchedule(rows);
    final amounts = list.map((r) => r.amount).toList();
    final total = sumMinor(amounts);
    final same = amounts.every((a) => a == amounts.first);
    if (answer('frequency') == 'once') {
      return 'one payment of ${c.amount(total)} on ${DateField.format(DateTime.parse(list.first.date))}';
    }
    final every = switch (answer('frequency')) {
      'custom' => 'every ${answer('intervalDays')} days',
      final f => f,
    };
    // As the lender's statement reads (0.9, §4): the regular amount, and a
    // last one when only that differs.
    final lastOnly =
        amounts.length > 1 &&
        amounts.take(amounts.length - 1).every((a) => a == amounts.first);
    final money = same
        ? '${list.length} payments of ${c.amount(amounts.first)}'
        : lastOnly
        ? '${paymentsOf(list.length - 1, amounts.first)} and a last one of ${c.amount(amounts.last)}'
        : '${list.length} payments adding up to ${c.amount(total)}';
    String day(String date) => DateField.format(DateTime.parse(date));
    return '$money · $every · ${day(list.first.date)} to ${day(list.last.date)}';
  }

  /// Every payment a new schedule saves, its date and amount, on Review
  /// (0.9, §4, picked 11 December 2026). Up to 12 are all listed; a longer
  /// schedule shows the first 3, every payment that differs from the
  /// regular amount, and the last, then "Show all N payments".
  Widget schedulePaymentList(String rows) {
    final list = financeSchedule(rows);
    final text = Theme.of(context).textTheme;
    final ink = CraftTheme.of(context);
    const allUpTo = 12, first = 3;
    // The regular amount: the first one's, as the lender's statement has it.
    final regular = list.first.amount;
    Widget row(int i) {
      final r = list[i];
      final differs =
          list.length > allUpTo && i != list.length - 1 && r.amount != regular;
      return Padding(
        key: ValueKey('review-payment-$i'),
        padding: const EdgeInsets.symmetric(vertical: Space.xs),
        child: LabelAmount(
          label: Text(
            '${formDay(r.date)}${differs ? ' · Changed' : ''}',
            style: text.bodySmall?.copyWith(color: ink.secondary),
          ),
          amount: Text(
            c.amountsHidden ? 'Amount hidden' : c.amount(r.amount),
            textAlign: TextAlign.end,
            style: text.bodyMedium?.copyWith(
              color: ink.text,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      );
    }

    final shown = list.length <= allUpTo || allPayments
        ? [for (var i = 0; i < list.length; i++) i]
        : [
            for (var i = 0; i < list.length; i++)
              if (i < first ||
                  i == list.length - 1 ||
                  list[i].amount != regular)
                i,
          ];
    return Column(
      key: const ValueKey('review-payments'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Open, the fold lists every payment in date order.
        if (!allPayments)
          for (final i in shown) row(i),
        if (list.length > allUpTo)
          ReviewFold(
            title: 'Show all ${list.length} payments',
            open: allPayments,
            onChanged: (open) => setState(() => allPayments = open),
            children: [for (final i in shown) row(i)],
          ),
      ],
    );
  }

  /// Only the cadence facts worth keeping on the schedule record.
  Map<String, String> cadenceStored(String rows) {
    if (answer('frequency') == 'once') {
      return {
        'frequency': 'once',
        'firstDue': answer('firstDue'),
        'splitMode': '',
        'installmentAmount': '',
        'intervalDays': '',
      };
    }
    final split = splitChoice;
    return {
      'frequency': answer('frequency'),
      'firstDue': answer('firstDue'),
      'splitMode': split,
      'installmentAmount': switch (split) {
        'divide' => phpDecimal(financeSchedule(rows).first.amount),
        // The regular amount, as typed from the statement.
        'equal' => phpDecimal(parsePhp(answer('installmentAmount'))),
        _ => '',
      },
      if (answer('frequency') == 'custom')
        'intervalDays': answer('intervalDays'),
      // Typing the amounts is saying they're right (0.9, §5): every one,
      // or the lender's amount and any I changed (§4).
      if (split == 'varied' || split == 'equal')
        'amountsConfirmed': civilToday(),
    };
  }

  /// An installment plan's rows from the plain answers.
  String installmentRows() {
    if (answer('installmentAmount').isEmpty) {
      reject('Enter the amount of each payment.', field: 'installmentAmount');
    }
    if (answer('firstDue').isEmpty) {
      reject('Enter the date of the first payment.', field: 'firstDue');
    }
    final count = int.tryParse(answer('installmentCount'));
    if (count == null || count < 1 || count > 120) {
      reject(
        'Enter how many payments, a whole number from 1 to 120.',
        field: 'installmentCount',
      );
    }
    try {
      return debtCadenceRows(
        firstDue: answer('firstDue'),
        frequency: answer('frequency'),
        installmentAmount: answer('installmentAmount'),
        count: count,
        intervalDays: answer('intervalDays'),
      );
    } on FormatException catch (e) {
      reject(e.message, field: 'firstDue');
    } on LocalRuleException catch (e) {
      reject(e.message, field: e.field ?? 'installmentAmount');
    }
  }

  String _record(String key) =>
      c.snapshot.revisions
          .where((r) => r.id == values[key])
          .lastOrNull
          ?.title ??
      '';

  /// What a form names its record when the user leaves Description blank.
  String? get automaticName {
    final card = _record('card');
    return switch (recordType) {
      'cardPayment' => 'Payment · $card',
      'cardFee' => 'Fee · $card',
      'cardInterest' => 'Interest · $card',
      'cardRefund' => 'Refund · ${_record('purchase')}',
      'cardAuthorization' => 'Pending charge · $card',
      'statement' => '$card statement',
      'statementLink' => 'Matched · ${_record('activity')}',
      'cardAllocation' => 'Matched payment · ${_record('statement')}',
      'installment' => '${_record('purchase')} installment plan',
      'installmentApplication' => 'Matched payment · ${_record('plan')}',
      'reservation' => 'Set aside · ${_record('goal')}',
      'savingsReallocation' => 'Moved to ${_record('goal')}',
      'recurrenceGenerate' => '${_record('rule')} dates',
      'occurrenceOverride' => '${_record('rule')} date changed',
      'recurrenceLink' => '${_record('rule')} linked',
      'recurrenceUnlink' => 'Link removed · ${_record('link')}',
      'fileDetach' => 'Archived link · ${_record('file')}',
      'budgetPeriod' => () {
        final first = values['periodStart'] ?? '';
        final series = c.snapshot.current
            .where(
              (r) => r.id == values['series'] || r.actionId == values['series'],
            )
            .firstOrNull;
        return '${series?.title ?? 'Budget'} · ${first.isEmpty ? 'one period' : civilLabel(first)}';
      }(),
      _ => null,
    };
  }

  Map<String, String> commandValues(String? rows) {
    if (recordType == 'recordDetails') {
      // Only the record, the version it started from and its labels.
      return {
        for (final key in const ['recordKind', 'record', 'version'])
          key: values[key] ?? '',
        'date': civilToday(),
        for (final key in recordDetailKeys[values['recordKind']] ?? const [])
          key: answer(key),
        for (final key in optionalDetailKeys[values['recordKind']] ?? const [])
          key: answer(key),
        if (answer('reason').isNotEmpty) 'reason': answer('reason'),
      };
    }
    final v = Map<String, String>.from(values);
    // An empty zero-hint amount means zero; the rules want it written.
    for (final input in inputs) {
      if (input.zeroHint && (v[input.key] ?? '').trim().isEmpty) {
        v[input.key] = '0.00';
      }
    }
    v
      ..remove('payBack')
      ..remove('installmentCount')
      ..remove('totalAmount')
      ..remove('paymentAmounts')
      ..remove('paymentChanges')
      ..remove('paymentRow')
      ..remove('extraRows');
    if (simplePayment) paymentValues(v);
    if (widget.replacing == null && answer('name').isEmpty) {
      final name = automaticName;
      if (name != null) v['name'] = name;
    }
    if (recordType == 'creditCard' &&
        values['cardKind'] == 'later' &&
        answer('name').isEmpty) {
      v['name'] = answer('issuer');
    }
    if (widget.replacing == null &&
        answer('reference').isEmpty &&
        const {
          'statement',
          'installment',
          'cardAuthorization',
        }.contains(widget.operation)) {
      v['reference'] = 'Entered by me';
    }
    if (recordType == 'budget' && answer('repeat').isNotEmpty) {
      // A repeating budget: one record whose periods are worked out.
      v
        ..remove('lastDay')
        ..remove('endExclusive')
        ..addAll(repeatPattern);
      v['from'] = answer('start');
      v['end'] = answer('end');
    } else if (recordType == 'budget') {
      final last = answer('lastDay');
      v['endExclusive'] = last.isEmpty ? '' : addCivilDays(last, 1);
      v.removeWhere(
        (k, _) => const {
          'lastDay',
          'repeat',
          'day',
          'dayA',
          'dayB',
          'weekday',
          'days',
          'end',
          'continues',
        }.contains(k),
      );
    }
    if (recordType == 'budgetSeries') {
      v.addAll(repeatPattern);
      final now = seriesNow, old = widget.replacing!.values;
      v['from'] = now == null
          // Not started: from its first day. Stopped: the rules keep it.
          ? (civilToday().compareTo(old['start']!) < 0
                ? old['start']!
                : old['from']!)
          : patternChanged
          ? now.endExclusive
          : answer('from');
    }
    if (recordType == 'installment') {
      if (builtPlan) v['schedule'] = rows!;
      v.removeWhere(
        (k, _) => const {
          'frequency',
          'intervalDays',
          'firstDue',
          'splitMode',
          'installmentAmount',
        }.contains(k),
      );
    }
    if (recordType == 'debtPayoff') v['providerPayoff'] = answer('amount');
    if (widget.replacing == null && answer('name').isEmpty) {
      final debt = debtFor(values['debt']);
      if (debt != null && widget.operation == 'debtPayoff') {
        v['name'] = 'Payoff · ${debt.title}';
      } else if (debt != null && widget.operation == 'debtClassification') {
        v['name'] = 'Breakdown · ${debt.title}';
      }
    }
    if (widget.replacing == null &&
        ['debtImport', 'borrowing'].contains(widget.operation)) {
      v.removeWhere((k, _) => cadenceKeys.contains(k));
      // Add a debt's own answers (0.9, §3): only payments made before
      // tracking stay on the debt, and only when there are some. Payments
      // in all are worked out again from it and the schedule.
      v
        ..remove('debtStart')
        ..remove('owedTyped')
        ..remove('paymentsInAll');
      if (!alreadyPaying || (paymentsMade ?? 0) < 1) {
        v.remove(debtPaymentsBeforeKey);
      } else {
        v[debtPaymentsBeforeKey] = '$paymentsMade';
      }
    } else if (simpleSchedule) {
      final debt = debtFor(values['debt']);
      if (debt == null) {
        reject('Choose the debt this schedule belongs to.', field: 'debt');
      }
      final today = civilToday();
      v['schedule'] = rows!;
      v['verified'] = 'true';
      v['reference'] = 'Entered by me';
      v['name'] = '${debt.title} payment schedule';
      v['date'] = debt.date.compareTo(today) > 0 ? debt.date : today;
      v['acknowledge'] = 'false';
      v.addAll(cadenceStored(rows));
    } else if (recordType != 'installment' &&
        answer('frequency').isNotEmpty &&
        answer('splitMode').isNotEmpty &&
        answer('splitMode') != 'equal') {
      v['installmentAmount'] = '';
    }
    if (recordType == 'debtSchedule' &&
        widget.replacing != null &&
        scheduleAmountsChanged) {
      v['amountsConfirmed'] = civilToday();
    }
    return v;
  }

  /// Edit schedule typed different amounts into Payment dates: that's
  /// saying they're right, as Update payment amounts does (0.9, §5).
  bool get scheduleAmountsChanged {
    try {
      final before = financeSchedule(widget.replacing!.values['schedule']!);
      final after = financeSchedule(answer('schedule'));
      return before.length != after.length ||
          [
            for (var i = 0; i < after.length; i++)
              after[i].amount != before[i].amount,
          ].any((x) => x);
    } on Object {
      return false;
    }
  }

  /// The schedule is its own immutable record, saved right after the debt.
  Future<void> saveEmbeddedSchedule() async {
    final rows = embeddedRows;
    if (rows == null) return;
    scheduleFailed = false;
    try {
      // The new debt is still waiting to sync, and a schedule needs the
      // latest records.
      if (c.connected) {
        await c.syncLatest?.call();
        await c.reload();
      }
      final schedule = LocalCommand(
        id: newLocalId(),
        owner: c.store.owner,
        expectedVersion: c.snapshot.version,
        kind: 'debtSchedule',
        values: {
          'name': '${values['name']} payment schedule',
          'debt': id,
          'schedule': rows,
          'verified': 'true',
          'reference': 'Entered by me',
          'date': answer('date'),
          'acknowledge': 'false',
          'debtComponentContract': '1',
          ...cadenceStored(rows),
        },
      );
      planLocal(c.snapshot, schedule);
      await c.store.commit(schedule);
      await c.reload();
      scheduleNote = '$schedulePreview.';
    } catch (e) {
      scheduleFailed = true;
      final why = isSyncBlock(e)
          ? 'it needs a connection to check your latest records.'
          : e is LocalRuleException
          ? e.message
          : e is FormatException
          ? e.message
          : 'it could not be verified';
      scheduleNote =
          'The debt was saved, but its payment schedule was not: $why '
          'Open the debt in Debts and choose Set schedule.';
    }
  }

  /// A new recurring item adds its next 90 days, so it shows in Upcoming and
  /// dues at once. It's its own record, saved right after the item.
  bool get addsDates =>
      widget.operation == 'recurrence' &&
      widget.replacing == null &&
      answer('status') != 'archived';

  Future<void> saveRecurringDates() async {
    if (!addsDates) return;
    scheduleFailed = false;
    try {
      if (c.connected) {
        await c.syncLatest?.call();
        await c.reload();
      }
      final today = civilToday();
      final from = answer('start').compareTo(today) > 0
          ? answer('start')
          : today;
      final dates = LocalCommand(
        id: newLocalId(),
        owner: c.store.owner,
        expectedVersion: c.snapshot.version,
        kind: 'recurrenceGenerate',
        values: {
          'name': '${values['name']} dates',
          'rule': id,
          'from': from,
          'through': addCivilDays(from, 89),
          'date': today,
          'reference': '',
          'notes': '',
          'acknowledge': 'false',
        },
      );
      planLocal(c.snapshot, dates);
      await c.store.commit(dates);
      await c.reload();
      scheduleNote = 'the next 90 days are in Upcoming.';
    } catch (e) {
      scheduleFailed = true;
      final why = isSyncBlock(e)
          ? 'it needs a connection to check your latest records.'
          : e is LocalRuleException
          ? e.message
          : 'it could not be verified.';
      scheduleNote =
          'The item was saved, but its dates were not: $why '
          'Open it in Planning and choose Add to Upcoming.';
    }
  }

  /// The date of each payment, or null until the answers give them.
  List<String>? paymentDates(int? count) {
    if (count == null) return null;
    try {
      return [
        for (var i = 0; i < count; i++)
          debtOccurrence(
            answer('firstDue'),
            answer('frequency'),
            i,
            intervalDays: answer('intervalDays'),
          ),
      ];
    } on FormatException {
      return null;
    } on LocalRuleException {
      return null;
    }
  }

  /// What the payments must add up to, or null while it isn't known yet.
  BigInt? knownTarget() {
    try {
      return debtTarget();
    } on LocalRuleException {
      return null;
    }
  }

  /// "‹n› payments of ₱X", or "One payment of ₱X".
  String paymentsOf(int n, BigInt amount) =>
      '${n == 1 ? 'One payment' : '$n payments'} of ${c.amount(amount)}';

  /// The line under a list of payments: how they add up, in `secondary`,
  /// or the error tone with Review's message when they don't (§7).
  List<Widget> totalLines(String line) {
    final text = Theme.of(context).textTheme;
    final problem = problemFor('paymentTotal');
    final (error, _) = CraftTheme.of(context).tone(NoticeTone.error);
    return [
      shaken(
        'paymentTotal',
        Padding(
          key: anchor('paymentTotal'),
          padding: EdgeInsets.only(top: CompactForm.fieldGap(context)),
          child: Text(
            line,
            // A helper line, not a heading (0.9, §7).
            style: text.bodySmall?.copyWith(
              color: problem != null ? error : CraftTheme.of(context).secondary,
            ),
          ),
        ),
      ),
      if (problem != null)
        Text(problem, style: text.bodySmall?.copyWith(color: error)),
    ];
  }

  /// One amount per payment, labeled with the date it falls on, and "Fill
  /// the rest" once some are typed (0.9, §4).
  Widget paymentAmountFields() {
    final count = paymentCount;
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(
      color: CraftTheme.of(context).secondary,
    );
    final dates = paymentDates(count);
    final top = EdgeInsets.only(top: CompactForm.fieldGap(context));
    if (count == null || dates == null) {
      return Padding(
        padding: top,
        child: Text(
          'Enter the next payment date and how many payments are left, and a box for each payment will appear here.',
          style: muted,
        ),
      );
    }
    final target = knownTarget();
    final entered = payments;
    var total = BigInt.zero, filled = 0;
    final empty = <int>[];
    for (var i = 0; i < count; i++) {
      final amount = i < entered.length ? entered[i].trim() : '';
      if (amount.isEmpty) empty.add(i);
      try {
        total += parsePhp(amount);
        filled++;
      } on FormatException {
        // Counted as not yet entered.
      }
    }
    // What's still to assign, spread over the empty boxes the way Divide
    // evenly does: rounded up, the last one smaller.
    List<BigInt>? rest;
    if (target != null && filled > 0 && empty.isNotEmpty && target > total) {
      try {
        rest = debtSplitAmounts(target - total, empty.length);
      } on LocalRuleException {
        rest = null;
      }
    }
    final String line;
    if (target == null) {
      line = '$filled of $count entered · total ${c.amount(total)}';
    } else if (filled < count && total < target) {
      line =
          '$filled of $count entered · ${c.amount(target - total)} still to assign';
    } else {
      line =
          '${filled < count ? '$filled of $count entered · ' : ''}'
          '${totalLine(total - target, target)}';
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: top,
          child: Text(
            target == null
                ? 'Enter the amount for each payment. Together they must add up to the whole debt.'
                : 'Enter the amount for each payment. Together they must add up to the whole debt of ${c.amount(target)}.',
            style: muted,
          ),
        ),
        for (var i = 0; i < count; i++)
          shaken(
            'payment-$i',
            Padding(
              key: anchor('payment-$i'),
              padding: top,
              child: AmountField(
                key: ValueKey('native-payment-$i'),
                label: 'Payment ${i + 1} · due ${formDay(dates[i])}',
                controller: fields.putIfAbsent(
                  'payment-$i',
                  () => TextEditingController(
                    text: i < entered.length ? entered[i] : '',
                  ),
                ),
                errorText: problemFor('payment-$i'),
                onChanged: (x) {
                  final list = payments.toList();
                  while (list.length <= i) {
                    list.add('');
                  }
                  list[i] = x.trim();
                  values['paymentAmounts'] = list.join('\n');
                  if (errorField == 'payment-$i' ||
                      errorField == 'paymentTotal') {
                    errorField = errorMessage = null;
                  }
                  retain();
                },
              ),
            ),
          ),
        if (rest != null) ...[
          Padding(
            padding: top,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppButton.secondary(
                key: const ValueKey('native-fill-rest'),
                c.amountsHidden
                    ? 'Fill the rest'
                    : 'Fill the rest with ${c.amount(rest.first)}',
                onPressed: () => fillRest(empty, rest!),
              ),
            ),
          ),
          if (rest.length > 1 && rest.last != rest.first && !c.amountsHidden)
            Text(
              'The last one gets ${c.amount(rest.last)}, so the total is exact.',
              style: muted,
            ),
        ],
        ...totalLines(line),
      ],
    );
  }

  /// Fills each empty payment with its share of what's still to assign.
  void fillRest(List<int> empty, List<BigInt> amounts) {
    final list = payments.toList();
    while (list.length < (paymentCount ?? 0)) {
      list.add('');
    }
    for (var j = 0; j < empty.length; j++) {
      final amount = phpDecimal(amounts[j]);
      list[empty[j]] = amount;
      fields['payment-${empty[j]}']?.text = amount;
    }
    values['paymentAmounts'] = list.join('\n');
    if (errorField == 'paymentTotal' ||
        (errorField?.startsWith('payment-') ?? false)) {
      errorField = errorMessage = null;
    }
    retain();
  }

  /// The same amount each time (0.9, §4, picked 11 December 2026): every
  /// payment has its own box with the regular amount as its hint, so typing
  /// in one changes only that payment; the last one's hint is what's left.
  /// Past 12 payments the rest fold, open when a changed one is inside.
  /// A debt I'm already paying says what it makes above What you owe now,
  /// so its list has no [summary] of its own, and its payments carry the
  /// lender's numbers ("Payment 6").
  Widget sameAmountFields({bool summary = true}) {
    final count = paymentCount!;
    final first = firstNumber;
    final dates = paymentDates(count);
    // The date questions above still need an answer.
    if (dates == null) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(
      color: CraftTheme.of(context).secondary,
    );
    final top = EdgeInsets.only(top: CompactForm.fieldGap(context));
    final target = knownTarget();
    BigInt? each;
    try {
      each = parsePhp(answer('installmentAmount'));
      if (each <= BigInt.zero) each = null;
    } on FormatException {
      each = null;
    }
    final typed = changes;
    String typedAt(int i) => i < typed.length ? typed[i].trim() : '';
    final changed = <int, BigInt>{};
    for (var i = 0; i < count; i++) {
      try {
        final amount = parsePhp(typedAt(i));
        if (amount > BigInt.zero) changed[i] = amount;
      } on FormatException {
        // Not a change yet; Review says what's wrong with it.
      }
    }
    List<BigInt>? amounts;
    String? said, line;
    if (each != null && target != null) {
      try {
        amounts = debtSameAmounts(target, count, each, changed: changed);
      } on LocalRuleException catch (e) {
        line = e.message;
      }
    }
    if (amounts != null) {
      final own = [
        for (var i = 0; i < count; i++)
          if (amounts[i] != each) i,
      ];
      said = c.amountsHidden || !summary
          ? null
          : own.isEmpty
          ? '${paymentsOf(count, each!)}.'
          : own.length == 1 && own.single == count - 1
          ? '${paymentsOf(count - 1, each!)} and a last one of ${c.amount(amounts.last)}.'
          : '${paymentsOf(count - own.length, each!)} and ${own.length} with their own amounts.';
      line = totalLine(debtTotalDifference(amounts, target!), target);
    }
    final lastLeft = !changed.containsKey(count - 1);
    Widget box(int i) => shaken(
      'same-$i',
      Padding(
        key: anchor('same-$i'),
        padding: top,
        child: AmountField(
          key: ValueKey('native-same-$i'),
          label: 'Payment ${i + first} · due ${formDay(dates[i])}',
          controller: fields.putIfAbsent(
            'same-$i',
            () => TextEditingController(text: typedAt(i)),
          ),
          // Empty is the regular amount; the last one, what's left.
          hintAmount: i == count - 1 && lastLeft
              ? (amounts == null ? null : phpDecimal(amounts.last))
              : each == null
              ? null
              : phpDecimal(each),
          helper: i == count - 1 && lastLeft && count > 1
              ? 'Takes what’s left unless you change it.'
              : null,
          errorText: problemFor('same-$i'),
          onChanged: (x) {
            final list = changes.toList();
            while (list.length <= i) {
              list.add('');
            }
            list[i] = x.trim();
            values['paymentChanges'] = list.join('\n');
            if (errorField == 'same-$i' ||
                errorField == 'paymentTotal' ||
                errorField == 'installmentAmount') {
              errorField = errorMessage = null;
            }
            retain();
          },
        ),
      ),
    );
    const shownFirst = 12;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (said != null)
          Padding(
            key: const ValueKey('native-same-summary'),
            padding: top,
            child: Text(said, style: muted),
          ),
        for (var i = 0; i < count && i < shownFirst; i++) box(i),
        if (count > shownFirst) ...[
          SizedBox(height: CompactForm.fieldGap(context)),
          FormMoreDetails(
            tapKey: const ValueKey('native-same-more'),
            label: 'Show all $count payments',
            open:
                changed.keys.any((i) => i >= shownFirst) ||
                ((errorField?.startsWith('same-') ?? false) &&
                    (int.tryParse(errorField!.substring(5)) ?? 0) >=
                        shownFirst),
            children: [for (var i = shownFirst; i < count; i++) box(i)],
          ),
        ],
        if (line != null) ...totalLines(line),
      ],
    );
  }

  /// What What you owe now says under it on a debt I'm already paying
  /// (0.9, §3, picked 11 December 2026): where the figure comes from while
  /// it's worked out, and by how much the lender's figure differs once I
  /// type it, with what that makes the last payment.
  String? owedHelp() {
    final worked = workedOut();
    if (worked == null) return null;
    final left = paymentCount!;
    final each = parsePhp(answer('installmentAmount'));
    final plain = worked.workedOut == each * BigInt.from(left);
    final payments = plain ? '$left × ${c.amount(each)}' : 'the payments left';
    if (values['owedTyped'] != 'true') {
      return c.amountsHidden
          ? 'Worked out from the payments left. Change it to match your lender’s statement.'
          : 'Worked out: $payments. Change it to match your lender’s statement.';
    }
    final BigInt owed;
    try {
      owed = parsePhp(answer('amount'));
    } on FormatException {
      return null;
    }
    final off = owed - worked.workedOut;
    if (off == BigInt.zero) {
      return c.amountsHidden
          ? 'Matches the payments left.'
          : 'Matches $payments.';
    }
    final DebtAlreadyPaying? mine = workedOut(owed: owed);
    final last = mine == null ? null : c.amount(mine.amounts.last);
    if (c.amountsHidden) {
      return off < BigInt.zero
          ? 'Less than the payments left, so the last payment is smaller.'
          : 'More than the payments left, so the last payment is bigger.';
    }
    final by = off < BigInt.zero
        ? '${c.amount(-off)} less than $payments'
        : '${c.amount(off)} more than $payments';
    return last == null ? '$by.' : '$by, so the last payment is $last.';
  }

  /// "Use ₱13,892.69": back to the worked-out figure, once my own differs.
  List<Widget> useWorkedOutButton() {
    final worked = workedOut();
    if (worked == null || values['owedTyped'] != 'true') return const [];
    try {
      if (parsePhp(answer('amount')) == worked.workedOut) return const [];
    } on FormatException {
      // Empty or not an amount yet: offer the worked-out figure.
    }
    return [
      Padding(
        padding: EdgeInsets.only(top: CompactForm.fieldGap(context)),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: AppButton.secondary(
            key: const ValueKey('native-use-worked-out'),
            c.amountsHidden
                ? 'Use the worked-out amount'
                : 'Use ${c.amount(worked.workedOut)}',
            onPressed: useWorkedOut,
          ),
        ),
      ),
    ];
  }

  /// What a debt I'm already paying works out to, under the next due date
  /// (0.9, §3): "7 payments left: 6 of ₱1,984.67 and a last one of
  /// ₱1,984.64 · 25 Dec 2026 to 25 Jun 2027".
  Widget alreadyPayingLine() {
    final left = paymentCount;
    final dates = paymentDates(left);
    final worked = workedOut();
    if (left == null || dates == null || worked == null) {
      return const SizedBox.shrink();
    }
    // The last payment as What you owe now makes it, when that's typed.
    var amounts = worked.amounts;
    if (values['owedTyped'] == 'true') {
      try {
        amounts =
            workedOut(owed: parsePhp(answer('amount')))?.amounts ?? amounts;
      } on FormatException {
        // Not an amount yet: the worked-out payments stand.
      }
    }
    final each = amounts.first;
    final lastOnly = amounts.take(left - 1).every((a) => a == each);
    final what = c.amountsHidden
        ? (left == 1 ? 'One payment left' : '$left payments left')
        : left == 1
        ? 'One payment left of ${c.amount(amounts.single)}'
        : amounts.every((a) => a == each)
        ? '$left payments left of ${c.amount(each)}'
        : lastOnly
        ? '$left payments left: ${left - 1} of ${c.amount(each)} and a last one of ${c.amount(amounts.last)}'
        : '$left payments left, adding up to ${c.amount(sumMinor(amounts))}';
    final when = left == 1
        ? formDay(dates.single)
        : '${formDay(dates.first)} to ${formDay(dates.last)}';
    return Padding(
      key: const ValueKey('native-already-paying'),
      padding: EdgeInsets.only(top: CompactForm.fieldGap(context)),
      child: Text(
        '$what · $when',
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: CraftTheme.of(context).secondary),
      ),
    );
  }

  /// What "divide the debt evenly" will do, from the debt's own amount.
  /// One payment's amount is the whole debt (the payments add up to it
  /// exactly), so it's said, not asked.
  Widget onePaymentLine() {
    String text;
    try {
      final target = debtTarget();
      text = c.amountsHidden
          ? 'One payment of the whole debt.'
          : 'One payment of ${c.amount(target)}: the whole debt.';
    } on LocalRuleException {
      // No amount yet: a rule's error here would show before Review
      // (0.9, §7). Review still checks it.
      text = 'One payment of the whole debt.';
    }
    return Padding(
      key: const ValueKey('native-one-payment'),
      padding: EdgeInsets.only(top: CompactForm.fieldGap(context)),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: CraftTheme.of(context).secondary),
      ),
    );
  }

  Widget divideSummary() {
    final count = paymentCount;
    String text;
    try {
      final target = debtTarget();
      final parts = debtSplitAmounts(target, count!);
      text = parts.first == parts.last
          ? 'Your debt of ${c.amount(target)} will be paid in ${parts.length} equal payments of ${c.amount(parts.first)}.'
          : 'Your debt of ${c.amount(target)} will be paid in ${parts.length} payments of ${c.amount(parts.first)}, with the last payment ${c.amount(parts.last)} so the total is exact.';
    } on LocalRuleException {
      // Nothing to work out yet; errors wait for Review (0.9, §7).
      return const SizedBox.shrink();
    }
    return Padding(
      padding: EdgeInsets.only(top: CompactForm.fieldGap(context)),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: CraftTheme.of(context).secondary),
      ),
    );
  }

  @override
  void dispose() {
    for (final field in fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    firstField = true;
    return FormExitGuard(
      dirty: dirty && result == null,
      busy: busy || loading || unknown,
      keepDraft: () async {
        await writes;
        if (draftFailed) throw StateError('Draft not saved');
      },
      child: CompactForm(
        child: SectionPage(
          title: widget.title,
          caption: loading || result != null
              ? null
              : reviewed == null
              ? 'Step 1 of 2 · Details · * Required'
              : 'Step 2 of 2 · Review',
          maxWidth: Space.formMaxWidth,
          child: SurfaceCard(child: body()),
        ),
      ),
    );
  }

  Widget body() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (loading)
        const LinearProgressIndicator()
      else if (result != null) ...[
        // One title card, what else happened as small lines, the rest under
        // View details, so Done shows without scrolling (24 November).
        FormStatus(
          key: const ValueKey('form-saved'),
          title: paidOffDebt != null
              ? 'Paid off'
              : widget.replacing != null
              ? 'Changes saved'
              : widget.operation == 'creditCard' &&
                    values['cardKind'] == 'later'
              ? 'Pay-later account added'
              : savedTitles[widget.operation] ?? 'Saved',
          message: [
            if (paidOffDebt != null) '$paidOffDebt · nothing left to pay',
            FinancialReview.recordLine(
                  plan,
                  c.amount,
                  hidden: c.amountsHidden,
                ) ??
                'Saved securely on this device.',
          ].join('\n'),
          tone: NoticeTone.success,
          paidOff: paidOffDebt != null,
          // A reversal lands soft (0.9, §10).
          cue: widget.operation == 'financeReversal' ? Cue.softDown : null,
        ),
        if (scheduleNote != null)
          FormNote(
            // The outcome first: "Schedule saved: 10 payments of …".
            scheduleFailed
                ? '${addsDates ? 'Dates not added' : 'Schedule not saved'}. $scheduleNote'
                : '${addsDates ? 'Dates added' : 'Schedule saved'}: $scheduleNote',
            tone: scheduleFailed ? NoticeTone.warning : NoticeTone.success,
          ),
        if (c.connected)
          FormSyncStatus(state: c.synchronizationStates[id], line: true),
        if (plan != null)
          FinancialReview(
            plan: plan!,
            snapshot: reviewSnapshot!,
            amount: c.amount,
            hidden: c.amountsHidden,
            commandId: id,
            details: reviewDetails,
            title: reviewTitle,
            dateLine: reviewDateLine,
            quietNotes: true,
            receipt: true,
          ),
        if (plan == null)
          FormEvidence(children: [SelectableText('Change: $id')]),
        SizedBox(height: CompactForm.groupGap(context)),
        actions(
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Done'),
          ),
        ),
      ] else ...[
        if (error != null)
          FormStatus(
            title: unknown
                ? 'The result is uncertain'
                : draftFailed
                ? 'Draft needs attention'
                : 'Could not save',
            message: unknown
                ? '$error Reopen this profile and check whether it saved before changing anything.'
                : error!,
            tone: unknown || draftFailed
                ? NoticeTone.warning
                : NoticeTone.error,
          ),
        if (busy)
          FormStatus(
            title: syncing
                ? 'Checking your latest records\u2026'
                : 'Saving\u2026',
            message: 'Keep this form open while the operation completes.',
            busy: true,
          ),
        if (reviewed == null)
          ...(simplePayment ? paymentFields() : formFields())
        else ...[
          // The record and its main rows, What changes folded, the notes as
          // small lines (24 November).
          FinancialReview(
            plan: plan!,
            snapshot: reviewSnapshot!,
            amount: c.amount,
            hidden: c.amountsHidden,
            commandId: id,
            details: reviewDetails,
            title: reviewTitle,
            dateLine: reviewDateLine,
            quietNotes: true,
            summary: true,
          ),
          if (schedulePreview != null)
            FormNote(
              recordType == 'installment'
                  ? 'Installment plan to save: $schedulePreview. Check these dates and amounts match your card issuer’s plan.'
                  : 'Payment schedule to save: $schedulePreview. Check these dates and amounts match your loan agreement or lender statement. A payment only counts toward a due date when you log it against that date.',
            ),
          if (previewList != null) schedulePaymentList(previewList!),
          if (addsDates)
            const FormNote(
              'Saving also adds the next 90 days to Upcoming. Nothing is logged when a date arrives.',
            ),
          ...syncNotices(),
        ],
        // Add a debt's first question (0.9, §3): nothing else, Review
        // included, until it's answered.
        if (!awaitingStart) ...[
          SizedBox(height: CompactForm.groupGap(context)),
          actions(
            FilledButton(
              key: const ValueKey('native-submit'),
              onPressed: busy || draftFailed || unknown ? null : save,
              child: Text(
                busy
                    ? 'Saving…'
                    : reviewed == null
                    ? 'Review'
                    : syncBlocked
                    ? 'Sync and save'
                    // The form's own name: it says what it does.
                    : widget.title,
              ),
            ),
            reviewed == null
                ? null
                : TextButton(
                    onPressed: busy || unknown
                        ? null
                        : () => setState(() {
                            reviewed = null;
                            plan = null;
                          }),
                    child: const Text('Edit'),
                  ),
          ),
        ],
        if (unknown) FormEvidence(children: [SelectableText('Change: $id')]),
      ],
    ],
  );
}

/// One record's page: the same page for Money, Debts, Cards, Planning and
/// Reports (§2 Money).
Future<void> openFinanceDetail(
  BuildContext context,
  LocalFinancialController c,
  String id,
) => openMoneyRecord(context, c, id);
