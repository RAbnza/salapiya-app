part of '../local/finance_domain.dart';

const nativeFinanceCommands = {
  ...nativeDebtCommands,
  ...nativePlanningCommands,
  ...nativeRecurrenceCommands,
  'creditCard',
  'cardAuthorization',
  'cardPurchase',
  'cardPayment',
  'cardFee',
  'cardInterest',
  'cardRefund',
  'statement',
  'statementLink',
  'cardAllocation',
  'installment',
  'installmentApplication',
  'financeCorrection',
  'financeReversal',
  'recordDetails',
};

// Details changes (0.8, rule R5). A record's labels change through their own
// record; the record underneath and everything that depends on it stay as
// they are. The server repeats this in 20261115004800_p8_record_details.sql,
// against the same fixture.

/// The record types whose labels can change, and the kind each one is.
const recordDetailKinds = {
  'debtImport': 'debt',
  'borrowing': 'debt',
  'creditCard': 'card',
};

/// The labels each kind of record has. Nothing else can change this way.
const recordDetailKeys = {
  'debt': ['name', 'lender', 'debtType', 'notes'],
  'card': ['name', 'issuer', 'notes'],
  'account': ['name', 'institution', 'notes'],
  'category': ['name'],
};

/// Labels a details change may name but needn't (16.7, R20): a card's or a
/// pay-later account's months offered and bill day. Left out, they stay as
/// they were, so a details change from an earlier 0.8 build still works.
const optionalDetailKeys = {
  'card': ['terms', 'billDay'],
};

/// The last details change on a record, in force or not.
LocalRevision? recordDetailsOf(LocalSnapshot s, String kind, String record) => s
    .stored
    .current
    .where(
      (r) =>
          financeType(r) == 'recordDetails' &&
          r.values['recordKind'] == kind &&
          r.values['record'] == record,
    )
    .lastOrNull;

/// A record's labels as they were saved with it, or null if it isn't there.
/// [record] is a debt's or card's action id, or an account's or category's id.
Map<String, String>? storedRecordLabels(
  LocalSnapshot s,
  String kind,
  String record,
) {
  s = s.stored;
  switch (kind) {
    case 'account':
      final a = s.accounts.where((a) => a.id == record).firstOrNull;
      return a == null
          ? null
          : {'name': a.name, 'institution': a.institution, 'notes': a.notes};
    case 'category':
      final c = s.categories.where((c) => c.id == record).firstOrNull;
      return c == null ? null : {'name': c.name};
    case 'debt' || 'card':
      final r = s.current
          .where(
            (r) =>
                r.actionId == record &&
                recordDetailKinds[financeType(r)] == kind,
          )
          .firstOrNull;
      return r == null
          ? null
          : {
              for (final k in recordDetailKeys[kind]!)
                k: k == 'name' ? r.title : r.values[k] ?? '',
              for (final k in optionalDetailKeys[kind] ?? const <String>[])
                k: r.values[k] ?? '',
            };
    default:
      return null;
  }
}

/// A record's labels as screens show them: its last details change, unless
/// the debt or card itself has a later version.
Map<String, String>? recordLabels(LocalSnapshot s, String kind, String record) {
  s = s.stored;
  final own = storedRecordLabels(s, kind, record);
  final d = recordDetailsOf(s, kind, record);
  if (own == null || d == null) return own;
  if (kind == 'debt' || kind == 'card') {
    final current = s.current.firstWhere(
      (r) => r.actionId == record && recordDetailKinds[financeType(r)] == kind,
    );
    if (s.revisions.indexOf(current) > s.revisions.indexOf(d)) return own;
  }
  return {
    for (final k in recordDetailKeys[kind]!) k: d.values[k] ?? '',
    for (final k in optionalDetailKeys[kind] ?? const <String>[])
      k: namedDetail(s, kind, record, k) ?? own[k] ?? '',
  };
}

/// An optional label (16.7) as the last details change that named it set
/// it, earlier versions of the change included; null when none did.
String? namedDetail(LocalSnapshot s, String kind, String record, String key) {
  s = s.stored;
  return s.revisions
      .where(
        (r) =>
            financeType(r) == 'recordDetails' &&
            r.change != 'reverse' &&
            r.values['recordKind'] == kind &&
            r.values['record'] == record &&
            r.values.containsKey(key),
      )
      .lastOrNull
      ?.values[key];
}

/// Whether another card, account or category shows [name] now, or was
/// created with it. A name stays with the record that first had it.
bool recordNameTaken(
  LocalSnapshot s,
  String kind,
  String name, {
  String? except,
}) {
  s = s.stored;
  final wanted = name.trim().toLowerCase();
  final others = switch (kind) {
    'account' => s.accounts.map((a) => a.id),
    'category' => s.categories.map((c) => c.id),
    _ =>
      s.current
          .where((r) => financeType(r) == 'creditCard')
          .map((r) => r.actionId),
  };
  return others
      .where((id) => id != except)
      .any(
        (id) =>
            storedRecordLabels(s, kind, id)!['name']!.toLowerCase() == wanted ||
            recordLabels(s, kind, id)!['name']!.trim().toLowerCase() == wanted,
      );
}

LocalPlan planRecordDetails(LocalSnapshot s, LocalCommand command) {
  final v = Map<String, String>.from(command.values);
  String raw(String key) => v[key] ?? '';
  final kind = raw('recordKind');
  final keys = recordDetailKeys[kind];
  if (keys == null) {
    reject('This record’s details can’t be changed here.');
  }
  const own = {'date', 'record', 'recordKind', 'version', 'reason'};
  final optional = optionalDetailKeys[kind] ?? const <String>[];
  if (!keys.every(v.containsKey) ||
      v.keys.any(
        (k) => !keys.contains(k) && !own.contains(k) && !optional.contains(k),
      )) {
    reject(
      'Only a record’s name and details change here. Amounts and dates are changed from the record’s own actions.',
    );
  }
  final date = civilDate(raw('date'));
  // A debt or card is named by any of its versions; it's stored by the first.
  final record = kind == 'debt' || kind == 'card'
      ? s.current
                .where(
                  (r) =>
                      (r.id == raw('record') || r.actionId == raw('record')) &&
                      recordDetailKinds[financeType(r)] == kind,
                )
                .firstOrNull
                ?.actionId ??
            ''
      : raw('record');
  final now = recordLabels(s, kind, record);
  if (now == null) {
    reject(
      'This record isn’t available any more. Go back and choose it again.',
    );
  }
  final last = recordDetailsOf(s, kind, record);
  if (raw('version') != '${last?.number ?? 0}') {
    reject('These details changed. Open them again.');
  }
  if ([
    ...keys,
    ...optional.where(v.containsKey),
  ].every((k) => raw(k).trim() == (now[k] ?? '').trim())) {
    reject('Nothing changed. Edit a detail, or go back.');
  }
  final name = raw('name').trim();
  final longest = kind == 'account' || kind == 'category' ? 200 : 2000;
  if (name.isEmpty || name.length > longest) {
    reject('Enter a name, up to $longest characters.', field: 'name');
  }
  if (raw('reason').trim().length > 2000) {
    reject('Use at most 2000 characters.', field: 'reason');
  }
  if (kind == 'debt') {
    final lender = raw('lender').trim();
    if (lender.isEmpty || lender.length > 200) {
      reject('Enter the lender, up to 200 characters.', field: 'lender');
    }
    if (![
      'personal_loan',
      'installment_loan',
      'bnpl',
      'flexible_manual',
    ].contains(raw('debtType'))) {
      reject('Choose a debt type.', field: 'debtType');
    }
  }
  if (kind == 'card') {
    final issuer = raw('issuer').trim();
    if (issuer.isEmpty || issuer.length > 200) {
      reject('Enter the issuer, up to 200 characters.', field: 'issuer');
    }
    if (!RegExp(
      r'^$|^([1-9][0-9]?|1[01][0-9]|120)(,([1-9][0-9]?|1[01][0-9]|120)){0,11}$',
    ).hasMatch(raw('terms'))) {
      reject('Choose the months it offers again.', field: 'terms');
    }
    if (!RegExp(r'^$|^([1-9]|[12][0-9]|3[01])$').hasMatch(raw('billDay'))) {
      reject('Enter a day from 1 to 31.', field: 'billDay');
    }
  }
  if (kind != 'debt' && recordNameTaken(s, kind, name, except: record)) {
    reject(switch (kind) {
      'card' => 'You already have a card with this name.',
      'account' => 'You already have an account with this name.',
      _ => 'You already have a category with this name.',
    }, field: 'name');
  }
  v['record'] = record;
  v['financeType'] = 'recordDetails';
  v['financeContract'] = '1';
  return LocalPlan(
    revision: LocalRevision(
      id: command.id,
      actionId: last?.actionId ?? command.id,
      kind: 'adjustment',
      change: last == null ? 'create' : 'replace',
      date: date,
      title: name,
      amount: BigInt.zero,
      values: Map.unmodifiable(v),
      postings: const [],
      number: (last?.number ?? 0) + 1,
      previous: last?.id,
    ),
    effects: [
      'Only the details change. The record and everything on it stay as they are, and no money moves.',
    ],
  );
}

String financeType(LocalRevision r) => r.values['financeType'] ?? r.kind;

/// Every kind of record about a card.
const cardRecordTypes = {
  'creditCard',
  'cardAuthorization',
  'cardPurchase',
  'cardPayment',
  'cardRefund',
  'cardFee',
  'cardInterest',
  'statement',
  'statementLink',
  'cardAllocation',
  'installment',
  'installmentApplication',
};

/// Whether [r] is a record on the card with action id [card]. Forms used to
/// keep the first card in every record's values, so an opening balance or a
/// cash expense can hold one too: only card records count.
bool isOnCard(LocalRevision r, String card) =>
    r.values['card'] == card && cardRecordTypes.contains(financeType(r));

LocalRevision financeSource(LocalSnapshot s, String id, Set<String> types) {
  final r = s.current
      .where(
        (r) =>
            (r.id == id || r.actionId == id) && types.contains(financeType(r)),
      )
      .firstOrNull;
  return r ??
      reject(
        'This record isn’t available any more. Go back and choose it again.',
      );
}

BigInt financeBalance(
  LocalSnapshot s,
  String ledger,
  String key,
  String id, {
  String? through,
  String? excluding,
}) => sumMinor(
  s.current
      .where((r) => r.id != excluding && r.values[key] == id)
      .expand((r) => r.postings)
      .where(
        (p) =>
            p.ledger == ledger &&
            (through == null || p.date.compareTo(through) <= 0),
      )
      .map((p) => p.amount),
);

bool financeDependsOn(LocalRevision r, LocalRevision source) =>
    r.source == source.id ||
    [
      'purchase',
      'payment',
      'statement',
      'plan',
      'activity',
      'authorization',
      'chargeSource',
    ].any((k) => r.values[k] == source.id) ||
    // A purchase's interest and fees (16.7, R20) are reversed first.
    (r.change != 'reverse' &&
        (r.values['chargeFor'] ?? '') == source.actionId) ||
    (r.values['debtComponentContract'] == '1' &&
        [
          'debtPayment',
          'debtClassification',
          'debtPayoff',
        ].contains(financeType(r)) &&
        debtAllocations(r.values['reductionSources'] ?? '')
            .containsKey(source.id)) ||
    (financeType(source) == 'creditCard' && isOnCard(r, source.actionId)) ||
    (r.values['debt'] == source.actionId &&
        ['debtImport', 'borrowing'].contains(financeType(source))) ||
    r.values['scheduleSource'] == source.id;

LocalPlan planNativeFinance(LocalSnapshot s, LocalCommand command) {
  if (command.kind == 'recordDetails') return planRecordDetails(s, command);
  final values = Map<String, String>.from(command.values);
  var operation = command.kind == 'expense' ? 'cardPurchase' : command.kind;
  LocalRevision? replaced;
  if (['financeCorrection', 'financeReversal'].contains(operation)) {
    replaced = s.revision(values['replace'] ?? '');
    if (!s.current.contains(replaced) ||
        values['replaceVersion'] != '${replaced.number}' ||
        !nativeFinanceCommands.contains(financeType(replaced)) ||
        replaced.values.containsKey('sharedGroup')) {
      reject('This record can’t be changed here. Open its current version.');
    }
    if (financeType(replaced) == 'recordDetails') {
      reject('A details change isn’t corrected. Use Edit details again.');
    }
    if ((values['reason'] ?? '').trim().isEmpty) {
      reject('Say why you’re changing this.');
    }
    if ([
          'reservation',
          'savingsReallocation',
          'recurrenceGenerate',
          'occurrenceOverride',
          'recurrenceLink',
          'recurrenceUnlink',
        ].contains(financeType(replaced)) ||
        operation == 'financeReversal' &&
            [
              'budget',
              'budgetSeries',
              'savingsGoal',
              'recurrence',
            ].contains(financeType(replaced))) {
      reject(
        'This can’t be changed here. Open the item in Planning and use its own actions.',
      );
    }
    if (!(operation == 'financeCorrection' &&
            ['debtSchedule', 'recurrence'].contains(financeType(replaced))) &&
        s.current.any(
          (r) =>
              r.id != replaced!.id &&
              financeType(r) != 'financialFile' &&
              financeDependsOn(r, replaced),
        )) {
      reject('Other records depend on this one. Reverse those first.');
    }
    if (operation == 'financeReversal') {
      FinanceRuleContext(
        s,
        command,
        {...replaced.values, ...values, 'date': replaced.date},
        financeType(replaced),
        replaced,
      ).finish();
      return LocalPlan(
        revision: LocalRevision(
          id: command.id,
          actionId: replaced.actionId,
          kind: replaced.kind,
          change: 'reverse',
          date: replaced.date,
          title: 'Reversal · ${replaced.title}',
          amount: replaced.amount,
          values: {...replaced.values, ...values},
          postings: const [],
          number: replaced.number + 1,
          previous: replaced.id,
          source: replaced.source,
        ),
        effects: [
          'This cancels its effect from its original dates. Earlier versions stay in Edit history.',
        ],
      );
    }
    operation = financeType(replaced);
    values.addAll({...replaced.values, ...values});
  }
  values['financeType'] = operation;
  values['financeContract'] = '1';
  final context = FinanceRuleContext(s, command, values, operation, replaced);
  if (nativeDebtCommands.contains(operation)) {
    planDebt(context);
  } else if (nativePlanningCommands.contains(operation)) {
    planPlanning(context);
  } else if (nativeRecurrenceCommands.contains(operation)) {
    planRecurrence(context);
  } else {
    planCard(context);
  }
  if (operation == 'recurrenceUnlink') {
    final link = financeSource(s, values['link']!, {'recurrenceLink'});
    return LocalPlan(
      revision: LocalRevision(
        id: command.id,
        actionId: link.actionId,
        kind: link.kind,
        change: 'reverse',
        date: link.date,
        title: 'Reversal · ${link.title}',
        amount: link.amount,
        values: context.v,
        postings: const [],
        number: link.number + 1,
        previous: link.id,
        source: link.source,
      ),
      effects: ['This removes the link. Your money doesn’t change.'],
    );
  }
  return context.finish();
}

class FinanceRuleContext {
  FinanceRuleContext(this.s, this.command, this.v, this.operation, this.old)
    : date = civilDate(v['date'] ?? ''),
      title = (v['name'] ?? '').trim();
  final LocalSnapshot s;
  final LocalCommand command;
  final Map<String, String> v;
  final String operation;
  final LocalRevision? old;
  final List<LocalPosting> posts = [];
  final List<String> effects = [];
  String date, title, kind = 'adjustment';
  String? source;
  BigInt total = BigInt.zero;
  String value(String key) => (v[key] ?? '').trim();
  String text(String key, {int max = 2000}) {
    final x = value(key);
    if (x.isEmpty) reject('This field is required.', field: key);
    if (x.length > max) reject('Use at most $max characters.', field: key);
    return x;
  }

  BigInt money(
    String key, {
    bool zero = false,
    bool signed = false,
    bool wide = false,
  }) {
    final BigInt n;
    try {
      n = signed ? signedPhp(value(key)) : parsePhp(value(key));
    } on FormatException {
      reject(
        value(key).isEmpty
            ? 'This amount is required.'
            : 'Enter an amount in pesos with up to two decimals, like 1500.00.',
        field: key,
      );
    }
    if (!zero && n == BigInt.zero) {
      reject('Enter an amount greater than zero.', field: key);
    }
    if (!signed && n.isNegative) {
      reject('The amount cannot be negative.', field: key);
    }
    if (n.abs() > (wide ? maxSqliteInteger : maxComponent)) {
      reject('The amount is larger than the supported range.', field: key);
    }
    return n;
  }

  LocalRevision ref(String key, Set<String> types) {
    final id = text(key);
    try {
      return financeSource(s, id, types);
    } on LocalRuleException catch (e) {
      throw LocalRuleException(e.message, field: e.field ?? key);
    }
  }

  void post(String ledger, BigInt n, {String? account, String? category}) {
    if (n == BigInt.zero) return;
    component(n);
    posts.add(
      LocalPosting(ledger, n, date, account: account, category: category),
    );
  }

  void cash(BigInt n) {
    final a = s.account(text('account'));
    if (a.archived || date.compareTo(a.cutoff) <= 0) {
      reject('Choose an active account, with a date after its balance starts.');
    }
    post('cash', n, account: a.id);
  }

  void expense(BigInt n, {String key = 'category'}) {
    final c = s.category(text(key), 'expense');
    post('expense', n, category: c.id);
  }

  BigInt used(
    String type,
    String key,
    String id, {
    String amountKey = 'amount',
  }) => sumMinor(
    s.current
        .where(
          (r) =>
              r.id != old?.id && financeType(r) == type && r.values[key] == id,
        )
        .map(
          (r) =>
              amountKey == 'amount' ? r.amount : parsePhp(r.values[amountKey]!),
        ),
  );
  LocalPlan finish() {
    if (title.isEmpty || title.length > 2000) {
      reject('Enter a description.');
    }
    if (sumMinor(posts.map((p) => p.amount)) != BigInt.zero) {
      reject('This record doesn’t add up. Check the amounts.');
    }
    validateDebtProjection(this);
    final accounts = [
      ...posts,
      ...?old?.postings,
    ].where((p) => p.ledger == 'cash').map((p) => p.account!).toSet();
    for (final a in accounts) {
      final dates = {
        date,
        ...?old?.postings.where((p) => p.account == a).map((p) => p.date),
        ...s.current
            .expand((r) => r.postings)
            .where((p) => p.account == a)
            .map((p) => p.date),
      };
      for (final day in dates) {
        if (s.balance(a, through: day, excluding: old?.id) +
                    sumMinor(
                      posts
                          .where(
                            (p) => p.account == a && p.date.compareTo(day) <= 0,
                          )
                          .map((p) => p.amount),
                    ) <
                BigInt.zero &&
            value('acknowledge') != 'true') {
          reject(
            'This would take the account to a negative balance. Confirm that’s right to go on.',
          );
        }
      }
    }
    return LocalPlan(
      revision: LocalRevision(
        id: command.id,
        actionId: old?.actionId ?? command.id,
        kind: kind,
        change: old == null ? 'create' : 'replace',
        date: date,
        title: title,
        amount: total,
        values: Map.unmodifiable(v),
        postings: List.unmodifiable(posts),
        number: (old?.number ?? 0) + 1,
        previous: old?.id,
        source: source,
      ),
      effects: [
        ...effects,
        for (final p in posts)
          '${p.ledger.replaceAll('_', ' ')}: ${phpDecimal(p.amount)} PHP on ${p.date}.',
        if (posts.isEmpty) 'No money moves.',
      ],
    );
  }
}
