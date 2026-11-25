import '../finance/debt_cards.dart' show civilDay;
import '../lists/list_model.dart';
import 'shared_data.dart' show personLabel;
import 'shared_domain.dart';

/// Polls & Questions (0.8, Simpler groups, rule R12): what a poll or a
/// question shows, read from the lists kind. Pure, so the screens, the
/// demo and the tests agree. Nothing here is money.
///
/// The server owns a poll's `round` and writes every change row: only votes
/// in the current round count, and an edit that changes what a vote means
/// (the options, one or more choices, show who voted) moves the round, so
/// people vote again.

/// A poll as the screens read it.
class GroupPoll {
  GroupPoll(this.doc, List<ListItem> items)
    : _items = [
        for (final i in items)
          if (!i.deleted) i,
      ];
  final ListDoc doc;
  final List<ListItem> _items;

  String get id => doc.id;
  String get question => doc.fields['name'] ?? 'Poll';
  String get details => doc.fields['details'] ?? '';
  bool get multi => doc.fields['multi'] == 'true';

  /// Whether names show beside the votes. Off, only counts show; the votes
  /// are still saved with the group's records, so it isn't a secret ballot.
  bool get shown => doc.fields['shown'] != 'false';
  String get closes => doc.fields['closes'] ?? '';
  String get round => doc.fields['round'] ?? '1';
  bool get closed => doc.archived;
  String? get startedBy => doc.createdBy;

  List<ListItem> get options =>
      [
        for (final i in _items)
          if (i.fields['type'] == 'option') i,
      ]..sort((a, b) {
        final pa = int.tryParse(a.fields['position'] ?? '') ?? 1 << 30;
        final pb = int.tryParse(b.fields['position'] ?? '') ?? 1 << 30;
        return pa != pb ? pa.compareTo(pb) : a.createdAt.compareTo(b.createdAt);
      });

  /// Every vote, current round or not.
  List<ListItem> get allVotes => [
    for (final i in _items)
      if (i.fields['type'] == 'vote') i,
  ];

  /// The votes that count: this round's, on an option that's still there.
  List<ListItem> get votes {
    final live = {for (final o in options) o.id};
    return [
      for (final v in allVotes)
        if (v.fields['round'] == round && live.contains(v.fields['option'])) v,
    ];
  }

  /// The edit history, oldest first.
  List<ListItem> get changes => [
    for (final i in _items)
      if (i.fields['type'] == 'change') i,
  ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  /// Who voted for each option, by account, in the options' order.
  List<(ListItem option, List<String> voters)> get tally => [
    for (final o in options)
      (
        o,
        [
          for (final v in votes)
            if (v.fields['option'] == o.id && v.createdBy != null) v.createdBy!,
        ],
      ),
  ];

  /// The accounts that voted in this round.
  Set<String> get voters => {
    for (final v in votes)
      if (v.createdBy != null) v.createdBy!,
  };

  /// [actor]'s votes that count, and the options they're on.
  List<ListItem> mine(String? actor) => [
    for (final v in votes)
      if (actor != null && v.createdBy == actor) v,
  ];

  /// [actor] voted in an earlier round and not in this one: an edit asked
  /// them to vote again.
  bool votedBefore(String? actor) =>
      actor != null &&
      mine(actor).isEmpty &&
      allVotes.any((v) => v.createdBy == actor && v.fields['round'] != round);

  /// The last edit that started this round, when there was one.
  ListItem? get roundChange {
    if (round == '1') return null;
    return changes.lastWhereOrNull(
      (c) => const {'options', 'choices', 'shown'}.contains(c.fields['what']),
    );
  }

  /// The options with the most votes, when anyone voted.
  List<ListItem> get leading {
    final t = tally;
    final top = t.fold(0, (n, x) => x.$2.length > n ? x.$2.length : n);
    if (top == 0) return const [];
    return [
      for (final (o, v) in t)
        if (v.length == top) o,
    ];
  }
}

/// A question as the screens read it.
class GroupQuestion {
  GroupQuestion(this.doc, List<ListItem> items)
    : _items = [
        for (final i in items)
          if (!i.deleted) i,
      ];
  final ListDoc doc;
  final List<ListItem> _items;

  String get id => doc.id;
  String get question => doc.fields['name'] ?? 'Question';
  String get details => doc.fields['details'] ?? '';
  String get answer => doc.fields['answer'] ?? '';
  bool get answered => doc.archived;
  String? get askedBy => doc.createdBy;

  List<ListItem> get replies => [
    for (final i in _items)
      if (i.fields['type'] == 'reply') i,
  ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  List<ListItem> get changes => [
    for (final i in _items)
      if (i.fields['type'] == 'change') i,
  ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  ListItem? get answerReply => replies.where((r) => r.id == answer).firstOrNull;

  /// A reply that was edited, by its own change rows.
  bool edited(ListItem reply) => changes.any(
    (c) => c.fields['what'] == 'reply' && c.fields['about'] == reply.id,
  );
}

/// The people who can vote: registered and still in the group.
List<(String person, String user)> voterPeople(SharedGroup g) => [
  for (final p in g.people.entries)
    if (p.value['kind'] == 'registered' &&
        p.value['active'] == true &&
        p.value['user'] is String)
      (p.key, p.value['user'] as String),
];

/// The people who haven't voted in this round, by participant id.
List<String> notVoted(GroupPoll poll, SharedGroup g) {
  final voted = poll.voters;
  return [
    for (final (person, user) in voterPeople(g))
      if (!voted.contains(user)) person,
  ];
}

/// "3 of 5 voted".
String votedWords(GroupPoll poll, SharedGroup g) {
  final all = voterPeople(g).length;
  return '${poll.voters.length} of $all voted';
}

/// A person's name by their account id, for a row's `created_by`.
String userLabel(SharedGroup g, String? user, String? me) {
  for (final p in g.people.entries) {
    if (user != null && p.value['user'] == user) {
      return personLabel(g, p.key, me);
    }
  }
  return 'Someone';
}

/// Polls that need [actor]: open, they can vote, and they haven't in this
/// round (or an edit asked them to vote again).
List<GroupPoll> pollsForMe(
  Iterable<GroupPoll> polls,
  SharedGroup g,
  String? actor,
) {
  final me = g.participant(actor ?? '');
  if (me == null || !g.active(me) || g.archived) return const [];
  if (!voterPeople(g).any((v) => v.$2 == actor)) return const [];
  return [
    for (final p in polls)
      if (!p.closed && p.mine(actor).isEmpty) p,
  ];
}

/// One change row in words: what changed, for the folded Changes list. The
/// server stores only what changed and the values; the words are here.
String changeWords(ListItem c) {
  final before = c.fields['before'] ?? '', after = c.fields['after'] ?? '';
  String day(String v) => v.isEmpty ? 'none' : civilDay(v);
  return switch (c.fields['what']) {
    'started' => 'Started the poll',
    'asked' => 'Asked the question',
    'question' => 'Question: “$before” → “$after”',
    'details' => after.isEmpty ? 'Removed the details' : 'Changed the details',
    'options' when before.isEmpty => 'Options: added “$after”',
    'options' when after.isEmpty => 'Options: removed “$before”',
    'options' => 'Options: “$before” → “$after”',
    'choices' =>
      after == 'true' ? 'Now more than one choice' : 'Now one choice each',
    'shown' =>
      after == 'true' ? 'Now shows who voted' : 'Now shows counts only',
    'closes' => 'Closing date: ${day(before)} → ${day(after)}',
    'closed' => 'Closed the poll',
    'reopened' => 'Reopened it',
    'answer' => after.isEmpty ? 'Took off the answer' : 'Picked the answer',
    'answered' => 'Marked it answered',
    'reply' => 'Edited a reply. Before: “$before”',
    'deleted' => 'Deleted a reply: “$before”',
    _ => 'Changed it',
  };
}

/// An edit that changed what a vote means: everyone votes again.
bool changesVotes(ListItem c) =>
    const {'options', 'choices', 'shown'}.contains(c.fields['what']);

/// Every field a poll holds, from what a form gives. `round` is the
/// server's: a new poll starts at 1 and an edit sends back the one it read.
Map<String, String> pollFields(Map<String, String> from) => {
  'name': from['name'] ?? '',
  'details': from['details'] ?? '',
  'multi': from['multi'] == 'true' ? 'true' : 'false',
  'shown': from['shown'] == 'false' ? 'false' : 'true',
  'closes': from['closes'] ?? '',
  'round': from['round'] ?? '1',
  'files': from['files'] ?? '',
};

Map<String, String> optionFields(
  String name,
  int position, {
  String files = '',
}) => {
  'type': 'option',
  'name': name,
  'option': '',
  'round': '',
  'what': '',
  'before': '',
  'after': '',
  'position': '$position',
  'files': files,
};

Map<String, String> voteFields(String option, String round) => {
  'type': 'vote',
  'name': '',
  'option': option,
  'round': round,
  'what': '',
  'before': '',
  'after': '',
  'position': '',
  'files': '',
};

Map<String, String> questionFields(Map<String, String> from) => {
  'name': from['name'] ?? '',
  'details': from['details'] ?? '',
  'answer': from['answer'] ?? '',
  'files': from['files'] ?? '',
};

Map<String, String> replyFields(String text, {String files = ''}) => {
  'type': 'reply',
  'text': text,
  'about': '',
  'what': '',
  'before': '',
  'after': '',
  'files': files,
};

extension<T> on List<T> {
  T? lastWhereOrNull(bool Function(T) test) {
    for (var i = length - 1; i >= 0; i--) {
      if (test(this[i])) return this[i];
    }
    return null;
  }
}
