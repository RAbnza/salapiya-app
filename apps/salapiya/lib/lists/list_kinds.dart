/// The lists kind (0.8, rule R1): what each kind of list may hold.
///
/// This mirrors `salapiya_p8.kind` and `salapiya_p8.field` in the p8
/// migration value for value, and `contracts/salapiya/p8_lists.json` checks
/// that both give the same answer. Every value is a string; exact decimals
/// stay text and nothing here does arithmetic. Lengths count characters the
/// way PostgreSQL does (code points), and "line" values refuse control
/// characters and outer spaces, as `btrim` sees them.
library;

class ListKind {
  const ListKind({
    required this.scopes,
    required this.list,
    this.item = const {},
    this.items = true,
    this.tick = false,
    this.single,
    this.adminOnly = false,
  });

  /// `personal`, `group` or both.
  final Set<String> scopes;

  /// Field name to format, for the list and for its items.
  final Map<String, String> list, item;
  final bool items, tick, adminOnly;

  /// `profile`: one per profile. `date`: one per date in a profile.
  final String? single;
  Map<String, String> fieldsOf(String target) => target == 'list' ? list : item;
}

/// Per profile and per group, counting rows that aren't deleted.
const maxLists = 500, maxItems = 10000;

const _aisles =
    'enum:|produce|meat|dairy|bakery|pantry|frozen|drinks|household|personalCare|other';
const _shopping = {
  'name': 'name',
  'amount': 'qty',
  'unit': 'unit',
  'aisle': _aisles,
  'notes': 'long',
  'price': 'peso',
  'food': 'ref',
};

const listKinds = <String, ListKind>{
  'grocery': ListKind(
    scopes: {'personal', 'group'},
    tick: true,
    list: {
      'name': 'name',
      'store': 'label',
      'date': 'day',
      'notes': 'long',
      'status': 'enum:open|done',
      'source': 'ref',
    },
    item: {..._shopping, 'from': 'ref', 'position': 'position'},
  ),
  'usual': ListKind(
    scopes: {'personal'},
    single: 'profile',
    list: {'name': 'name'},
    item: {..._shopping, 'position': 'position'},
  ),
  'food': ListKind(
    scopes: {'personal'},
    single: 'profile',
    list: {'name': 'name'},
    item: {
      'name': 'name',
      'unit': 'unit',
      // What the numbers are per: empty until they're given (Groceries'
      // price memory), "100g", "100ml", "piece", or since Meals' review any
      // amount I type, "30 g" or "1 cup".
      'basis': 'label',
      'calories': 'nutri',
      'protein': 'nutri',
      'carbs': 'nutri',
      'fat': 'nutri',
      'price': 'peso',
      'priceUnit': 'unit',
      'store': 'label',
    },
  ),
  'dish': ListKind(
    scopes: {'personal'},
    list: {
      'name': 'name',
      'servings': 'count',
      'steps': 'long',
      'notes': 'long',
      'tags': 'tags',
    },
    item: {
      'food': 'ref',
      'name': 'name',
      'amount': 'qty',
      'unit': 'unit',
      'position': 'position',
    },
  ),
  'mealPlan': ListKind(
    scopes: {'personal'},
    list: {
      'name': 'name',
      'start': 'day',
      'end': 'day',
      'cookDays': 'days',
      'notes': 'long',
    },
    item: {
      'dish': 'ref',
      'batches': 'count',
      'meals': 'meals',
      'position': 'position',
    },
  ),
  'foodLog': ListKind(
    scopes: {'personal'},
    single: 'date',
    list: {
      'date': 'date',
      'targetCalories': 'nutri',
      'targetProtein': 'nutri',
      'targetCarbs': 'nutri',
      'targetFat': 'nutri',
    },
    item: {
      // One log a month since Meals (0.8): its `date` is the month's first
      // day, and each entry carries its own day.
      'day': 'date',
      'meal': 'enum:breakfast|lunch|dinner|snack',
      'type': 'enum:dish|food|quick',
      'ref': 'ref',
      'servings': 'qty',
      'amount': 'qty',
      'unit': 'unit',
      'name': 'label',
      'calories': 'nutri',
      'protein': 'nutri',
      'carbs': 'nutri',
      'fat': 'nutri',
      'plan': 'ref',
    },
  ),
  'groupList': ListKind(
    scopes: {'group'},
    // `plan` came with Groups as a shared space: the plan this list counts
    // toward, or empty.
    list: {'name': 'name', 'notes': 'long', 'plan': 'ref'},
    item: {
      'name': 'name',
      'amount': 'qty',
      'unit': 'unit',
      'price': 'peso',
      'link': 'url',
      'handler': 'ref',
      'status': 'enum:toBuy|bought|notDoing',
      'priority': 'enum:high|normal|low',
      'notes': 'long',
      'bill': 'ref',
      'position': 'position',
      // Plans paid over time (R17): where it's bought and when, who it's
      // for, how it's paid (only admins change `account`, `first`, `months`
      // and `monthly`) and options of one thing with one final.
      'store': 'label',
      'phase': 'label',
      'person': 'ref',
      'account': 'ref',
      'date': 'day',
      'first': 'day',
      'months': 'term',
      'monthly': 'peso',
      'options': 'ref',
      'final': 'flag',
      // The plan's Planned spending line it counts toward (16.5 review).
      'line': 'ref',
    },
  ),
  'groupTasks': ListKind(
    scopes: {'group'},
    tick: true,
    list: {'name': 'name'},
    item: {
      'title': 'name',
      'assignee': 'ref',
      'due': 'day',
      'notes': 'long',
      'position': 'position',
      // Review 3 of Simpler groups (R15): High, Medium, Low.
      'priority': 'enum:high|normal|low',
    },
  ),
  'groupNotes': ListKind(
    scopes: {'group'},
    list: {'name': 'name'},
    // `files` came with review 2 of Simpler groups (R14): attachments.
    item: {
      'title': 'name',
      'text': 'long',
      'links': 'urls',
      'pinned': 'flag',
      'files': 'files',
    },
  ),
  'groupPlan': ListKind(
    scopes: {'group'},
    adminOnly: true,
    // `notes` came with Simpler groups: the plan's description.
    list: {
      'name': 'name',
      'target': 'peso',
      'shareMode': 'enum:equal|exact|percent|later',
      'shares': 'shares',
      'notes': 'long',
      // Who keeps the plan's money and how it's split between them (R13).
      'keepers': 'shares',
      'keeperMode': 'enum:equal|exact|percent',
      // Plans paid over time (R17): Month 0, and budgets for Everyone's
      // items and each person's.
      'start': 'day',
      'budget': 'peso',
      'budgets': 'shares',
    },
    item: {'name': 'name', 'amount': 'peso', 'position': 'position'},
  ),
  // A keeper's own contribution to a plan (review 4, R16): not a payment,
  // a record on the plan. A list per plan; each item is its creator's own.
  'groupPlanOwn': ListKind(
    scopes: {'group'},
    list: {'plan': 'ref'},
    item: {'amount': 'peso', 'date': 'date', 'notes': 'label'},
  ),
  // A plan's payment account or its loan (R17): the account is admins'; its
  // items are the months ticked Paid, by an admin, a keeper or the holder.
  'groupPlanAccount': ListKind(
    scopes: {'group'},
    tick: true,
    list: {
      'plan': 'ref',
      'type': 'enum:cash|card|later|installment|loan',
      'name': 'label',
      'holder': 'ref',
      'months': 'term',
      'budget': 'peso',
      'amount': 'peso',
      'received': 'day',
      'first': 'day',
      'monthly': 'peso',
      'split': 'enum:equal|shares',
      'keeper': 'ref',
      // Credit & Installments (16.7, R20): the months the account offers;
      // each item still picks its own.
      'terms': 'terms',
      // The day of the month its installments are due (16.7 review).
      'billDay': 'dayOfPeriod',
    },
    item: {'month': 'date', 'bill': 'ref'},
  ),
  // Each person's pledge month table (R17): a list per plan, an item per
  // person, written by that person or an admin.
  'groupPlanPledge': ListKind(
    scopes: {'group'},
    list: {'plan': 'ref'},
    item: {'person': 'ref', 'schedule': 'schedule'},
  ),
  // Polls & Questions (Simpler groups, R12). A poll's items are its options,
  // each person's votes and the change rows the server writes; `round` is the
  // server's, and only votes in the current round count. Closed is archived.
  'groupPoll': ListKind(
    scopes: {'group'},
    list: {
      'name': 'name',
      'details': 'long',
      'multi': 'flag',
      'shown': 'flag',
      'closes': 'day',
      'round': 'count',
      'files': 'files',
    },
    item: {
      'type': 'enum:option|vote|change',
      'name': 'label',
      'option': 'ref',
      'round': 'position',
      'what':
          'enum:|started|question|details|options|choices|shown|closes|closed|reopened',
      'before': 'long',
      'after': 'long',
      'position': 'position',
      'files': 'files',
    },
  ),
  // A question's items are replies and change rows; `answer` names the reply
  // that answered it. Answered is archived.
  'groupQuestion': ListKind(
    scopes: {'group'},
    list: {
      'name': 'name',
      'details': 'long',
      'answer': 'ref',
      'files': 'files',
    },
    item: {
      'type': 'enum:reply|change',
      'text': 'long',
      'about': 'ref',
      'what':
          'enum:|asked|question|details|answer|answered|reopened|reply|deleted',
      'before': 'long',
      'after': 'long',
      'files': 'files',
    },
  ),
  // A group's picture (Profile picture review 1): a built-in id or a photo
  // in the group's files, set by the main admin and admins. The newest wins.
  'groupLook': ListKind(
    scopes: {'group'},
    items: false,
    adminOnly: true,
    list: {'picture': 'label', 'files': 'files'},
  ),
  'billTemplate': ListKind(
    scopes: {'group'},
    items: false,
    list: {
      'title': 'name',
      'amount': 'peso',
      'payer': 'ref',
      'split': 'enum:equal|exact|percent',
      'repeat': 'enum:monthly|weekly',
      'day': 'dayOfPeriod',
      'category': 'label',
      'notes': 'long',
      'start': 'day',
      // Who's in and their parts (Groups as a shared space); empty is
      // everyone who's active, split equally.
      'shares': 'shares',
    },
  ),
};

final _control = RegExp(r'[\x01-\x1f\x7f]');
final _uuid = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
);
final _qty = RegExp(r'^(0|[1-9][0-9]{0,8})(\.[0-9]{1,3})?$');
final _peso = RegExp(r'^(0|[1-9][0-9]{0,11})(\.[0-9]{1,2})?$');
final _nutri = RegExp(r'^(0|[1-9][0-9]{0,5})(\.[0-9])?$');
final _count = RegExp(r'^[1-9][0-9]{0,3}$');
final _position = RegExp(r'^(0|[1-9][0-9]{0,8})$');
final _dayOfPeriod = RegExp(r'^([1-9]|[12][0-9]|3[01])$');
final _meal = RegExp(
  r'^[0-9]{4}-[0-9]{2}-[0-9]{2}:(breakfast|lunch|dinner|snack)$',
);
final _share = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}=(0|[1-9][0-9]{0,11})(\.[0-9]{1,2})?$',
);
final _term = RegExp(r'^([1-9]|[1-9][0-9]|1[01][0-9]|120)$');
final _terms = RegExp(
  r'^([1-9][0-9]?|1[01][0-9]|120)(,([1-9][0-9]?|1[01][0-9]|120)){0,11}$',
);
final _scheduleEntry = RegExp(
  r'^([0-9]{4})-(0[1-9]|1[0-2])=((0|[1-9][0-9]{0,11})(\.[0-9]{1,2})?)$',
);
final _urlStart = RegExp(r'^https?://[^/@ \t\n\v\f\r]+');
final _urlUser = RegExp(r'^https?://[^/]*@');
final _space = RegExp(r'[ \t\n\v\f\r]');

int _chars(String x) => x.runes.length;
bool _trimmed(String x) => !x.startsWith(' ') && !x.endsWith(' ');

/// A civil date between 1900 and 2200, as the server's `salapiya_p8.day`.
bool listDay(String v) {
  if (!RegExp(r'^[0-9]{4}-[0-9]{2}-[0-9]{2}$').hasMatch(v) ||
      v.compareTo('1900-01-01') < 0 ||
      v.compareTo('2200-12-31') > 0) {
    return false;
  }
  final parts = v.split('-').map(int.parse).toList();
  final d = DateTime.utc(parts[0], parts[1], parts[2]);
  return d.year == parts[0] && d.month == parts[1] && d.day == parts[2];
}

bool _url(String v) =>
    _urlStart.hasMatch(v) && !_urlUser.hasMatch(v) && !_space.hasMatch(v);

/// One value against its format.
bool listValueOk(String format, String x) {
  // PostgreSQL text can't hold NUL, so the server can never store it.
  if (x.contains('\u0000')) return false;
  if (_chars(x) > (format == 'long' ? 5000 : 2000)) return false;
  if (const {'name', 'label', 'unit'}.contains(format) &&
      (!_trimmed(x) || _control.hasMatch(x))) {
    return false;
  }
  switch (format) {
    case 'name':
      return _chars(x) >= 1 && _chars(x) <= 200;
    case 'label':
      return _chars(x) <= 200;
    case 'unit':
      return _chars(x) <= 20;
    case 'text' || 'long':
      return true;
    case 'qty':
      return x.isEmpty || _qty.hasMatch(x);
    case 'peso':
      return x.isEmpty || _peso.hasMatch(x);
    case 'nutri':
      return x.isEmpty || _nutri.hasMatch(x);
    case 'count':
      return _count.hasMatch(x);
    case 'position':
      return x.isEmpty || _position.hasMatch(x);
    case 'date':
      return listDay(x);
    case 'day':
      return x.isEmpty || listDay(x);
    case 'ref':
      return x.isEmpty || _uuid.hasMatch(x);
    case 'url':
      return x.isEmpty || _url(x);
    case 'flag':
      return x == 'true' || x == 'false';
    case 'dayOfPeriod':
      return x.isEmpty || _dayOfPeriod.hasMatch(x);
    case 'files':
      return filesValueOk(x);
    case 'term':
      return x.isEmpty || _term.hasMatch(x);
    case 'terms':
      return x.isEmpty || _terms.hasMatch(x);
    case 'schedule':
      return scheduleValueOk(x);
    case 'urls' || 'tags' || 'days' || 'meals' || 'shares':
      if (x.isEmpty) return true;
      final parts = x.split(format == 'urls' ? '\n' : ',');
      for (final part in parts) {
        final fine = switch (format) {
          'urls' => _url(part),
          'tags' =>
            _chars(part) >= 1 &&
                _chars(part) <= 40 &&
                _trimmed(part) &&
                !_control.hasMatch(part),
          'days' => listDay(part),
          'meals' => _meal.hasMatch(part) && listDay(part.substring(0, 10)),
          _ => _share.hasMatch(part),
        };
        if (!fine) return false;
      }
      return parts.length <=
          switch (format) {
            'urls' => 10,
            'tags' => 20,
            'days' => 62,
            'meals' => 124,
            _ => 100,
          };
  }
  if (format.startsWith('enum:')) {
    return format.substring(5).split('|').contains(x);
  }
  return false;
}

/// Whether [fields] is exactly what [kind] holds for [target] (`list` or
/// `item`): every key, nothing else, each a string in its format.
bool listFieldsOk(String kind, String target, Map<String, Object?>? fields) {
  final wanted = listKinds[kind]?.fieldsOf(target) ?? const {};
  if (wanted.isEmpty ||
      fields == null ||
      fields.length != wanted.length ||
      !wanted.keys.every(fields.containsKey)) {
    return false;
  }
  for (final MapEntry(:key, value: format) in wanted.entries) {
    final value = fields[key];
    if (value is! String || !listValueOk(format, value)) return false;
  }
  if (kind == 'mealPlan' && target == 'list') {
    final start = fields['start'] as String, end = fields['end'] as String;
    if (start.isNotEmpty && end.isNotEmpty && start.compareTo(end) > 0) {
      return false;
    }
  }
  if (kind == 'billTemplate' &&
      fields['repeat'] == 'weekly' &&
      (fields['day'] as String).isNotEmpty &&
      int.parse(fields['day'] as String) > 7) {
    return false;
  }
  return true;
}

bool listId(String value) => _uuid.hasMatch(value);

/// Attachments (R14): up to 10 lines of `<uuid>.<png|pdf>|<bytes>|<name>`,
/// each at most 5 MB, the name 1 to 120 characters with no `|` or control
/// character. The server checks the same.
bool filesValueOk(String x) {
  if (x.isEmpty) return true;
  if (_chars(x) > 2000) return false;
  final parts = x.split('\n');
  if (parts.length > 10) return false;
  for (final part in parts) {
    final m = _file.firstMatch(part);
    if (m == null) return false;
    if (int.parse(m.group(1)!) > 5242880) return false;
    if (_chars(m.group(2)!) > 120) return false;
  }
  return true;
}

final _file = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.(?:png|pdf)\|([1-9][0-9]{0,6})\|([^|\x00-\x1f\x7f]+)$',
);

/// A pledge's month table (R17): up to 120 `YYYY-MM=amount`, comma-separated,
/// months increasing between 1900 and 2200, each amount a peso above zero.
/// The server checks the same.
bool scheduleValueOk(String x) {
  if (x.isEmpty) return true;
  if (_chars(x) > 2000) return false;
  final parts = x.split(',');
  if (parts.length > 120) return false;
  var prev = '';
  for (final part in parts) {
    final m = _scheduleEntry.firstMatch(part);
    if (m == null) return false;
    final year = m.group(1)!, month = part.substring(0, 7);
    if (year.compareTo('1900') < 0 || year.compareTo('2200') > 0) return false;
    if (month.compareTo(prev) <= 0) return false;
    if (!RegExp(r'[1-9]').hasMatch(m.group(3)!)) return false;
    prev = month;
  }
  return true;
}
