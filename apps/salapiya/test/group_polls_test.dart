import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/shared/group_polls_data.dart';
import 'package:salapiya/shared/group_tools.dart';
import 'package:salapiya/shared/shared_demo.dart';
import 'package:salapiya/shared/shared_people_data.dart' show HistoryKind;

/// Polls & Questions (Simpler groups, rule R12): what a poll counts, who it
/// still needs, how an edit that changes what a vote means asks everyone to
/// vote again, and the history every edit leaves. The demo's source mirrors
/// the server here; `p8-lists-server.test.mjs` holds the server to the same.
void main() {
  const date = '2026-11-25';
  final g = demoSharedGroups(date).firstWhere((x) => x.id == demoHouseholdId);
  const nico = '10000000-0000-4000-8000-000000000002-user';

  Future<MemoryGroupTools> tools() async {
    final t = demoGroupTools(g.id, date);
    await t.load();
    return t;
  }

  GroupPoll pollOf(MemoryGroupTools t) {
    final d = t.polls.first;
    return GroupPoll(d, t.items(d.id));
  }

  test('the demo poll: two of three voted, both for one option, and it needs '
      'me', () async {
    final t = await tools();
    final p = pollOf(t);
    expect(p.question, 'Where do we hold Lola’s party?');
    expect(p.options.map((o) => o.fields['name']), [
      'Tita Rosa’s house',
      'A restaurant',
    ]);
    expect(p.tally.map((x) => x.$2.length), [2, 0]);
    expect(votedWords(p, g), '2 of 3 voted');
    expect(notVoted(p, g), [g.participant(demoActor)]);
    expect(p.leading.single.fields['name'], 'Tita Rosa’s house');
    expect(pollsForMe([p], g, demoActor).single.id, p.id);
    expect(pollsForMe([p], g, nico), isEmpty);
    expect(groupTools(g), contains(GroupTool.polls));
    expect(groupTabs(g), contains('Polls & Questions'));
  });

  test('voting: one choice each, and my vote changes in place', () async {
    final t = await tools();
    var p = pollOf(t);
    final rosa = p.options.first.id, resto = p.options.last.id;
    await t.saveItem(p.id, voteFields(resto, p.round));
    p = pollOf(t);
    expect(p.mine(demoActor).single.fields['option'], resto);
    expect(pollsForMe([p], g, demoActor), isEmpty);
    await t.saveItem(
      p.id,
      voteFields(rosa, p.round),
      was: p.mine(demoActor).single,
    );
    p = pollOf(t);
    expect(p.tally.map((x) => x.$2.length), [3, 0]);
    expect(notVoted(p, g), isEmpty);
  });

  test('renaming an option once people voted starts a new round: earlier '
      'votes stop counting and it asks me to vote again', () async {
    final t = await tools();
    var p = pollOf(t);
    await t.saveItem(p.id, voteFields(p.options.first.id, p.round));
    p = pollOf(t);
    final option = p.options.last;
    await t.saveItem(p.id, optionFields('The beach', 1), was: option);
    p = pollOf(t);
    expect(p.round, '2');
    expect(p.votes, isEmpty, reason: 'Earlier rounds don’t count');
    expect(p.allVotes, hasLength(3), reason: 'They’re kept, not deleted');
    expect(p.votedBefore(demoActor), isTrue);
    expect(pollsForMe([p], g, demoActor), hasLength(1));
    final change = p.roundChange!;
    expect(changesVotes(change), isTrue);
    expect(changeWords(change), 'Options: “A restaurant” → “The beach”');
  });

  test('wording and the closing date keep the votes; more than one choice '
      'starts a new round', () async {
    final t = await tools();
    var p = pollOf(t);
    await t.saveList(
      'groupPoll',
      pollFields({...p.doc.fields, 'name': 'Where is the party?'}),
      was: p.doc,
    );
    p = pollOf(t);
    expect(p.round, '1');
    expect(p.votes, hasLength(2));
    await t.saveList(
      'groupPoll',
      pollFields({...p.doc.fields, 'multi': 'true'}),
      was: p.doc,
    );
    p = pollOf(t);
    expect(p.round, '2');
    expect(p.multi, isTrue);
    expect(p.changes.map((c) => c.fields['what']), [
      'started',
      'question',
      'choices',
    ]);
    expect(
      changeWords(p.changes[1]),
      'Question: “Where do we hold Lola’s party?” → “Where is the party?”',
    );
    expect(changeWords(p.changes[2]), 'Now more than one choice');
  });

  test('"show who voted" off: counts only, and saying so', () async {
    final t = await tools();
    var p = pollOf(t);
    await t.saveList(
      'groupPoll',
      pollFields({...p.doc.fields, 'shown': 'false'}),
      was: p.doc,
    );
    p = pollOf(t);
    expect(p.shown, isFalse);
    expect(changeWords(p.changes.last), 'Now shows counts only');
  });

  test('closing a poll and answering a question are history rows', () async {
    final t = await tools();
    final p = pollOf(t);
    await t.archive(p.doc, true);
    final q = t.questions.first;
    final reply = GroupQuestion(q, t.items(q.id)).replies.single;
    await t.saveList(
      'groupQuestion',
      questionFields({...q.fields, 'answer': reply.id}),
      was: q,
    );
    await t.archive(t.doc(q.id)!, true);
    final rows = toolHistoryRows(t, g, g.participant(demoActor));
    final titles = [
      for (final r in rows)
        if (r.kind == HistoryKind.tools && r.id.startsWith('poll:')) r.title,
    ];
    expect(
      titles,
      contains('Nico started a poll: Where do we hold Lola’s party?'),
    );
    expect(
      titles,
      contains('You closed the poll Where do we hold Lola’s party?'),
    );
    expect(titles, contains('Tala asked: Who has the ladder?'));
    expect(titles, contains('You marked answered: Who has the ladder?'));
    final answered = GroupQuestion(t.doc(q.id)!, t.items(q.id));
    expect(answered.answered, isTrue);
    expect(answered.answerReply?.id, reply.id);
    expect(answered.changes.map((c) => c.fields['what']), [
      'asked',
      'answer',
      'answered',
    ]);
  });

  test('editing a reply keeps what it said before', () async {
    final t = await tools();
    final q = t.questions.first;
    final reply = GroupQuestion(q, t.items(q.id)).replies.single;
    await t.saveItem(q.id, replyFields('In the garage now.'), was: reply);
    final after = GroupQuestion(t.doc(q.id)!, t.items(q.id));
    expect(after.edited(after.replies.single), isTrue);
    expect(
      changeWords(after.changes.last),
      'Edited a reply. Before: “It’s at Tita Rosa’s, behind the gate.”',
    );
  });

  test('Polls & Questions is in use while anything is open', () async {
    final t = await tools();
    expect(toolInUse(t, GroupTool.polls), isTrue);
    await t.archive(t.polls.first, true);
    await t.archive(t.questions.first, true);
    expect(toolInUse(t, GroupTool.polls), isFalse);
  });
}
