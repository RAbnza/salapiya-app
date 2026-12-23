import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../finance/debt_cards.dart' show civilDay;
import '../lists/list_model.dart';
import '../local/finance_domain.dart' show LocalRuleException;
import 'group_files.dart';
import 'group_polls_data.dart';
import 'group_polls_tab.dart' show GroupPollFlows;
import 'group_tool_forms.dart';
import 'shared_data.dart' show civilDayOf, personLabel;
import 'group_formulas.dart';

/// One poll or question as a thread (review 2 of Simpler groups, like
/// Discord or Messenger): its header and menu, the poll's results with bars
/// and who voted, then everything that happened in order: replies as chat
/// bubbles (mine on the right), edits as small system lines, and a reply box
/// at the foot of a question. Same rules as before (R12).
class PollThread extends StatefulWidget {
  const PollThread({
    super.key,
    required this.flows,
    required this.id,
    this.onGone,
  });
  final GroupToolFlows flows;
  final String id;

  /// After it's deleted.
  final VoidCallback? onGone;

  @override
  State<PollThread> createState() => _PollThreadState();
}

class _PollThreadState extends State<PollThread> {
  Set<String>? picked;
  String? problem, editing;
  var busy = false;
  final reply = TextEditingController();
  final replyFocus = FocusNode();
  final pending = <GroupFile>[];

  GroupToolFlows get flows => widget.flows;

  @override
  void initState() {
    super.initState();
    // The reply box's frame shows where typing goes.
    replyFocus.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(PollThread old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) {
      picked = null;
      problem = null;
      editing = null;
      reply.clear();
      pending.clear();
    }
  }

  @override
  void dispose() {
    reply.dispose();
    replyFocus.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() write) async {
    setState(() {
      busy = true;
      problem = null;
    });
    try {
      await write();
      if (mounted) setState(() => picked = null);
    } on LocalRuleException catch (e) {
      if (mounted) setState(() => problem = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: flows.tools,
    builder: (context, _) {
      final doc = flows.tools.doc(widget.id);
      if (doc == null || doc.deleted) {
        return const SurfaceCard(
          child: EmptyState(
            icon: Icons.forum_outlined,
            title: 'This isn’t here any more',
            message: 'It was deleted, here or on another device.',
          ),
        );
      }
      return doc.kind == 'groupPoll'
          ? _poll(context, GroupPoll(doc, flows.tools.items(doc.id)))
          : _question(context, GroupQuestion(doc, flows.tools.items(doc.id)));
    },
  );

  // The parts every thread has.

  Widget _header({
    required IconData icon,
    required String title,
    required String by,
    required List<Widget> pills,
    required List<Widget> menu,
  }) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        IconBadge(icon),
        const SizedBox(width: Space.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(title, style: text.titleLarge),
              ),
              const SizedBox(height: Space.xxs),
              Text(by, style: text.bodySmall?.copyWith(color: c.secondary)),
              if (pills.isNotEmpty) ...[
                const SizedBox(height: Space.xs),
                Wrap(spacing: Space.xs, runSpacing: Space.xs, children: pills),
              ],
            ],
          ),
        ),
        if (menu.isNotEmpty)
          CardMenu(
            key: const ValueKey('thread-menu'),
            tooltip: 'More',
            items: menu,
          ),
      ],
    );
  }

  Widget _details(String details, String files) {
    final text = Theme.of(context).textTheme;
    final list = parseFiles(files);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (details.isNotEmpty) ...[
          const SizedBox(height: Space.md),
          Text(details, style: text.bodyLarge),
        ],
        if (list.isNotEmpty) ...[
          const SizedBox(height: Space.sm),
          FileGallery(
            key: const ValueKey('thread-files'),
            store: flows.files,
            group: flows.group.id,
            files: list,
            center: true,
            thumb: Space.xxxl * 4,
          ),
        ],
      ],
    );
  }

  /// An edit, as the server wrote it: a small centred line.
  Widget _system(ListItem ch) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final g = flows.group;
    return Padding(
      key: ValueKey('change-${ch.id}'),
      padding: const EdgeInsets.symmetric(vertical: Space.xs),
      child: DetailText(
        detailLine([
          '${userLabel(g, ch.createdBy, flows.me)}: ${changeWords(ch)}',
          ?_day(ch.createdAt),
        ]),
        textAlign: TextAlign.center,
        style: text.bodySmall?.copyWith(color: c.secondary),
      ),
    );
  }

  String? _day(String at) =>
      civilDayOf(at) == null ? null : civilDay(civilDayOf(at)!);

  Widget _card(List<Widget> children) => SurfaceCard(
    key: ValueKey('thread-card-${widget.id}'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...children,
        if (problem != null) ...[
          const SizedBox(height: Space.sm),
          InlineNotice(problem!, tone: NoticeTone.error, live: true),
        ],
      ],
    ),
  );

  // A poll.

  Widget _poll(BuildContext context, GroupPoll p) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final g = flows.group, tools = flows.tools, rights = flows.rights;
    final me = flows.me, actor = flows.source.actor;
    final canVote =
        !p.closed && rights.member && voterPeople(g).any((v) => v.$2 == actor);
    final owner = rights.owns(p.startedBy) && !g.archived;
    final mine = {for (final v in p.mine(actor)) v.fields['option']!};
    final chosen = picked ?? mine;
    final change = p.roundChange;
    final waiting = notVoted(p, g);
    final total = p.tally.fold(0, (n, t) => n + t.$2.length);
    void pick(String id) => setState(() {
      if (p.multi) {
        final next = {...chosen};
        next.contains(id) ? next.remove(id) : next.add(id);
        picked = next;
      } else {
        picked = {id};
      }
    });
    return _card([
      _header(
        icon: Icons.how_to_vote_outlined,
        title: p.question,
        by: detailLine([
          'Poll by ${userLabel(g, p.startedBy, me)}',
          ?_day(p.doc.createdAt),
          p.multi ? 'pick any' : 'pick one',
        ]),
        pills: [
          if (p.closed)
            const StatusPill('Closed', icon: Icons.lock_outline)
          else if (p.closes.isNotEmpty)
            StatusPill('Closes ${civilDay(p.closes)}', icon: Icons.schedule),
          if (!p.shown)
            const StatusPill(
              'Counts only',
              icon: Icons.visibility_off_outlined,
            ),
        ],
        menu: [
          if (owner && !p.closed)
            MenuItemButton(
              key: const ValueKey('poll-edit'),
              leadingIcon: const Icon(Icons.edit_outlined),
              onPressed: () => flows.startPoll(context, poll: p),
              child: const Text('Edit poll'),
            ),
          if (owner)
            MenuItemButton(
              key: const ValueKey('poll-close'),
              leadingIcon: Icon(
                p.closed ? Icons.lock_open : Icons.lock_outline,
              ),
              onPressed: () => _run(() => tools.archive(p.doc, !p.closed)),
              child: Text(p.closed ? 'Reopen' : 'Close poll'),
            ),
          if (owner && p.closed)
            DeleteMenuItem(
              key: const ValueKey('poll-delete'),
              label: 'Delete poll',
              onPressed: () async {
                await _run(() => tools.deleteList(p.doc));
                widget.onGone?.call();
              },
            ),
        ],
      ),
      _details(p.details, p.doc.fields['files'] ?? ''),
      if (change != null && p.votedBefore(actor)) ...[
        const SizedBox(height: Space.md),
        InlineNotice(
          '${changeWords(change)}. Your earlier vote doesn’t count now.',
          key: const ValueKey('poll-vote-again'),
          title:
              'Changed by ${userLabel(g, change.createdBy, me)}${_day(change.createdAt) == null ? '' : ' on ${_day(change.createdAt)}'}. Vote again.',
          tone: NoticeTone.warning,
        ),
      ],
      const SizedBox(height: Space.md),
      for (final (o, voters) in p.tally)
        _OptionRow(
          key: ValueKey('poll-option-${o.id}'),
          option: o,
          voters: voters,
          total: total,
          multi: p.multi,
          chosen: chosen.contains(o.id),
          leading: p.leading.contains(o),
          shown: p.shown,
          names: [for (final u in voters) userLabel(g, u, me)],
          files: flows.files,
          group: g.id,
          onPick: canVote ? () => pick(o.id) : null,
        ),
      if (canVote) ...[
        const SizedBox(height: Space.sm),
        AppButton(
          mine.isEmpty ? 'Vote' : 'Change my vote',
          key: const ValueKey('poll-vote'),
          busy: busy,
          expand: true,
          onPressed: chosen.isEmpty || chosen == mine
              ? null
              : () => _run(() => flows.vote(p, chosen)),
        ),
      ],
      const SizedBox(height: Space.xs),
      Row(
        children: [
          Expanded(
            child: Text(
              !p.shown
                  ? 'Votes show as counts only. Each vote is still saved with the group’s records, so this isn’t a secret ballot.'
                  : waiting.isEmpty
                  ? 'Everyone has voted.'
                  : 'Not voted yet: ${waiting.map((x) => personLabel(g, x, me)).join(', ')}',
              style: text.bodySmall?.copyWith(color: c.secondary),
            ),
          ),
          // How the results are counted (review 5).
          FormulaButton(
            key: const ValueKey('formula-info-poll'),
            onPressed: () => showFormulas(
              context,
              title: 'Results',
              lines: [
                for (final (o, voters) in p.tally)
                  countFormula(
                    name: (o.fields['name'] ?? '').isEmpty
                        ? 'Option'
                        : o.fields['name']!,
                    formula: 'The votes for this option in this round',
                    worked: !p.shown || voters.isEmpty
                        ? '${voters.length} of $total ${total == 1 ? 'vote' : 'votes'}'
                        : [for (final u in voters) userLabel(g, u, me)]
                              .join(' + '),
                    result: voters.length,
                    why: p.multi
                        ? 'Each person can pick more than one option, so the votes can add up to more than the people who voted.'
                        : 'Each person picks one option. A vote from before the poll last changed doesn’t count.',
                  ),
                countFormula(
                  name: 'Not voted yet',
                  formula: 'The people who can vote − the people who voted this round',
                  worked: waiting.isEmpty
                      ? 'everyone has voted'
                      : waiting.map((x) => personLabel(g, x, me)).join(', '),
                  result: waiting.length,
                  why: 'Only members who can vote are counted. Someone who joined after the poll started can still vote while it’s open.',
                ),
              ],
            ),
          ),
        ],
      ),
      if (p.changes.isNotEmpty) ...[
        const SizedBox(height: Space.md),
        Divider(height: 1, color: c.divider),
        const SizedBox(height: Space.xs),
        for (final ch in p.changes) _system(ch),
      ],
    ]);
  }

  // A question.

  Widget _question(BuildContext context, GroupQuestion q) {
    final c = CraftTheme.of(context);
    final g = flows.group, tools = flows.tools, rights = flows.rights;
    final me = flows.me;
    final owner = rights.owns(q.askedBy) && !g.archived;
    final canReply = !q.answered && rights.member;
    final events = [...q.replies, ...q.changes]
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return _card([
      _header(
        icon: Icons.help_outline,
        title: q.question,
        by: detailLine([
          'Asked by ${userLabel(g, q.askedBy, me)}',
          ?_day(q.doc.createdAt),
        ]),
        pills: [
          if (q.answered)
            const StatusPill(
              'Answered',
              icon: Icons.check_circle_outline,
              tone: PillTone.success,
            ),
        ],
        menu: [
          if (owner && !q.answered)
            MenuItemButton(
              key: const ValueKey('question-answered'),
              leadingIcon: const Icon(Icons.check_circle_outline),
              onPressed: () => _markAnswered(context, q),
              child: const Text('Mark answered'),
            ),
          if (owner && q.answered)
            MenuItemButton(
              key: const ValueKey('question-reopen'),
              leadingIcon: const Icon(Icons.lock_open),
              onPressed: () => _run(() => tools.archive(q.doc, false)),
              child: const Text('Reopen'),
            ),
          if (owner && !q.answered)
            MenuItemButton(
              key: const ValueKey('question-edit'),
              leadingIcon: const Icon(Icons.edit_outlined),
              onPressed: () => flows.askQuestion(context, q: q),
              child: const Text('Edit question'),
            ),
          if (rights.add)
            MenuItemButton(
              key: const ValueKey('question-poll'),
              leadingIcon: const Icon(Icons.how_to_vote_outlined),
              onPressed: () => flows.startPoll(context, question: q.question),
              child: const Text('Turn into a poll'),
            ),
          if (owner && q.answered)
            DeleteMenuItem(
              key: const ValueKey('question-delete'),
              label: 'Delete question',
              onPressed: () async {
                await _run(() => tools.deleteList(q.doc));
                widget.onGone?.call();
              },
            ),
        ],
      ),
      _details(q.details, q.doc.fields['files'] ?? ''),
      const SizedBox(height: Space.md),
      Divider(height: 1, color: c.divider),
      const SizedBox(height: Space.sm),
      if (q.replies.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.md),
          child: Text(
            canReply ? 'No replies yet. Be the first.' : 'No replies.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: c.secondary),
          ),
        ),
      for (final e in events)
        if (e.fields['type'] == 'change')
          _system(e)
        else
          _Bubble(
            key: ValueKey('reply-${e.id}'),
            reply: e,
            mine: rights.mine(e.createdBy),
            who: userLabel(g, e.createdBy, me),
            when: _day(e.createdAt) ?? '',
            edited: q.edited(e),
            answer: e.id == q.answer,
            files: flows.files,
            group: g.id,
            onEdit: !q.answered && rights.mine(e.createdBy)
                ? () => setState(() {
                    editing = e.id;
                    reply.text = e.fields['text'] ?? '';
                    replyFocus.requestFocus();
                  })
                : null,
            onDelete: !q.answered && (rights.mine(e.createdBy) || rights.admin)
                ? () => _run(() => tools.deleteItem(e))
                : null,
          ),
      if (canReply) ...[const SizedBox(height: Space.md), _composer(q)],
    ]);
  }

  /// The reply box: what's attached, the text (Enter sends, Shift+Enter a
  /// new line), Attach and Send.
  Widget _composer(GroupQuestion q) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final g = flows.group, tools = flows.tools;
    Future<void> send() async {
      final words = reply.text.trim();
      if (words.isEmpty && pending.isEmpty) return;
      final was = editing == null
          ? null
          : q.replies.where((x) => x.id == editing).firstOrNull;
      await _run(
        () => tools.saveItem(
          q.id,
          replyFields(
            words,
            files: was == null
                ? writeFiles(pending)
                : (was.fields['files'] ?? ''),
          ),
          was: was,
        ),
      );
      if (mounted && problem == null) {
        setState(() {
          reply.clear();
          pending.clear();
          editing = null;
        });
      }
    }

    Future<void> attach() async {
      if (pending.length >= maxPostFiles) {
        setState(
          () => problem = 'A reply holds up to $maxPostFiles attachments.',
        );
        return;
      }
      try {
        final f = await pickAndUpload(flows.files, g.id);
        if (f != null && mounted) setState(() => pending.add(f));
      } on LocalRuleException catch (e) {
        if (mounted) setState(() => problem = e.message);
      }
    }

    return Container(
      key: const ValueKey('thread-composer'),
      decoration: BoxDecoration(
        color: c.subtle,
        borderRadius: BorderRadius.circular(Radii.control),
        border: Border.all(color: replyFocus.hasFocus ? c.primary : c.divider),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: Space.md,
        vertical: Space.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (editing != null)
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Editing your reply',
                    style: text.labelMedium?.copyWith(color: c.secondary),
                  ),
                ),
                AppButton.tertiary(
                  'Cancel',
                  onPressed: () => setState(() {
                    editing = null;
                    reply.clear();
                  }),
                ),
              ],
            ),
          if (pending.isNotEmpty) ...[
            FileGallery(
              store: flows.files,
              group: g.id,
              files: pending,
              thumb: Space.xxxl,
              onRemove: (f) => setState(() => pending.remove(f)),
            ),
            const SizedBox(height: Space.xs),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (editing == null)
                AppIconButton(
                  key: const ValueKey('thread-attach'),
                  icon: Icons.attach_file,
                  tooltip: 'Attach a picture or PDF',
                  onPressed: busy ? null : attach,
                ),
              const SizedBox(width: Space.xs),
              Expanded(
                child: CallbackShortcuts(
                  bindings: {
                    const SingleActivator(LogicalKeyboardKey.enter): () =>
                        unawaited(send()),
                  },
                  child: TextField(
                    key: const ValueKey('question-reply'),
                    controller: reply,
                    focusNode: replyFocus,
                    minLines: 1,
                    maxLines: 5,
                    style: text.bodyMedium,
                    decoration: bareInput('Example: it’s in the garage'),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ),
              const SizedBox(width: Space.sm),
              AppButton(
                editing == null ? 'Send' : 'Save',
                key: const ValueKey('question-send'),
                icon: Icons.send,
                busy: busy,
                onPressed: reply.text.trim().isEmpty && pending.isEmpty
                    ? null
                    : send,
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Marks it answered, with the reply that answered it if there is one.
  Future<void> _markAnswered(BuildContext context, GroupQuestion q) async {
    final g = flows.group, me = flows.me, tools = flows.tools;
    String? pick = '';
    if (q.replies.isNotEmpty) {
      pick = await showAdaptiveModal<String>(
        context,
        title: 'Which reply answered it?',
        purpose: ModalPurpose.choice,
        primary: null,
        body: Builder(
          builder: (sheet) => ListGroup(
            children: [
              AdaptiveRow(
                key: const ValueKey('answer-none'),
                title: 'None of them',
                subtitle: 'Just mark it answered',
                onTap: () => Navigator.pop(sheet, ''),
              ),
              for (final r in q.replies)
                AdaptiveRow(
                  key: ValueKey('answer-${r.id}'),
                  title: (r.fields['text'] ?? '').isEmpty
                      ? 'An attachment'
                      : r.fields['text']!,
                  subtitle: userLabel(g, r.createdBy, me),
                  onTap: () => Navigator.pop(sheet, r.id),
                ),
            ],
          ),
        ),
      );
      if (pick == null) return;
    }
    await _run(() async {
      var doc = q.doc;
      if (pick!.isNotEmpty && pick != q.answer) {
        await tools.saveList(
          'groupQuestion',
          questionFields({...doc.fields, 'answer': pick}),
          was: doc,
        );
        doc = tools.doc(q.id) ?? doc;
      }
      await tools.archive(doc, true);
    });
  }
}

/// Someone's initial in a small circle.
class Initials extends StatelessWidget {
  const Initials(this.name, {super.key, this.size = Space.xl});
  final String name;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: c.selection, shape: BoxShape.circle),
        child: Text(
          name.isEmpty ? '?' : name.characters.first.toUpperCase(),
          style: text.labelMedium?.copyWith(color: c.primary),
        ),
      ),
    );
  }
}

/// One option: a radio or tick when I can vote, its picture, a result bar
/// with the count, and who voted while names show.
class _OptionRow extends StatelessWidget {
  const _OptionRow({
    super.key,
    required this.option,
    required this.voters,
    required this.total,
    required this.multi,
    required this.chosen,
    required this.leading,
    required this.shown,
    required this.names,
    required this.files,
    required this.group,
    this.onPick,
  });
  final ListItem option;
  final List<String> voters, names;
  final int total;
  final bool multi, chosen, leading, shown;
  final AttachmentStore files;
  final String group;
  final VoidCallback? onPick;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final label = option.fields['name'] ?? '';
    final pictures = parseFiles(option.fields['files'] ?? '');
    final count = voters.length;
    final share = total == 0 ? 0.0 : count / total;
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.xs),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: chosen ? c.primary : c.divider),
          borderRadius: BorderRadius.circular(Radii.control),
        ),
        padding: const EdgeInsets.all(Space.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (onPick != null) ...[
                  Icon(
                    multi
                        ? (chosen
                              ? Icons.check_box
                              : Icons.check_box_outline_blank)
                        : (chosen
                              ? Icons.radio_button_checked
                              : Icons.radio_button_unchecked),
                    color: chosen ? c.primary : c.secondary,
                  ),
                  const SizedBox(width: Space.sm),
                ],
                Expanded(
                  child: Text(
                    label,
                    style: text.titleSmall?.copyWith(
                      fontWeight: leading ? FontWeight.w700 : null,
                    ),
                  ),
                ),
                Text('$count', style: text.titleSmall),
              ],
            ),
            if (pictures.isNotEmpty) ...[
              const SizedBox(height: Space.xs),
              FileGallery(
                store: files,
                group: group,
                files: pictures,
                thumb: Space.xxxl * 3,
                center: true,
              ),
            ],
            const SizedBox(height: Space.xs),
            SlimBar(fraction: share),
            if (shown && names.isNotEmpty) ...[
              const SizedBox(height: Space.xs),
              Row(
                children: [
                  for (final n in names.take(5)) ...[
                    Initials(n, size: Space.lg + Space.xs),
                    const SizedBox(width: Space.xxs),
                  ],
                  const SizedBox(width: Space.xs),
                  Expanded(
                    child: Text(
                      names.join(', '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodySmall?.copyWith(color: c.secondary),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
    return Semantics(
      button: onPick != null,
      selected: chosen,
      label:
          '$label, $count ${count == 1 ? 'vote' : 'votes'}${shown && names.isNotEmpty ? ': ${names.join(', ')}' : ''}',
      excludeSemantics: true,
      child: onPick == null ? row : Pressable(onTap: onPick, child: row),
    );
  }
}

/// A reply as a chat bubble: others' on the left with their initial, mine
/// on the right in the accent; its attachments; Edit and Delete in a small
/// menu; "The answer" when it answered the question.
class _Bubble extends StatelessWidget {
  const _Bubble({
    super.key,
    required this.reply,
    required this.mine,
    required this.who,
    required this.when,
    required this.edited,
    required this.answer,
    required this.files,
    required this.group,
    this.onEdit,
    this.onDelete,
  });
  final ListItem reply;
  final bool mine, edited, answer;
  final String who, when, group;
  final AttachmentStore files;
  final VoidCallback? onEdit, onDelete;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final words = reply.fields['text'] ?? '';
    final attached = parseFiles(reply.fields['files'] ?? '');
    final bubble = Container(
      decoration: BoxDecoration(
        color: mine ? c.selection : c.subtle,
        borderRadius: BorderRadius.circular(Radii.card),
        border: answer ? Border.all(color: c.owedToYou.$1) : null,
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: Space.md,
        vertical: Space.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          DetailText(
            detailLine([mine ? 'You' : who, when, if (edited) 'edited']),
            style: text.labelSmall?.copyWith(color: c.secondary),
          ),
          if (words.isNotEmpty) ...[
            const SizedBox(height: Space.xxs),
            SelectableText(words, style: text.bodyMedium),
          ],
          if (attached.isNotEmpty) ...[
            const SizedBox(height: Space.xs),
            FileGallery(
              store: files,
              group: group,
              files: attached,
              center: true,
            ),
          ],
          if (answer) ...[
            const SizedBox(height: Space.xs),
            const StatusPill(
              'The answer',
              icon: Icons.check_circle_outline,
              tone: PillTone.success,
            ),
          ],
        ],
      ),
    );
    final menu = onEdit == null && onDelete == null
        ? null
        : CardMenu(
            key: ValueKey('reply-menu-${reply.id}'),
            tooltip: 'Reply options',
            items: [
              if (onEdit != null)
                MenuItemButton(
                  key: ValueKey('reply-edit-${reply.id}'),
                  leadingIcon: const Icon(Icons.edit_outlined),
                  onPressed: onEdit,
                  child: const Text('Edit'),
                ),
              if (onDelete != null)
                DeleteMenuItem(
                  key: ValueKey('reply-delete-${reply.id}'),
                  label: 'Delete',
                  onPressed: onDelete,
                ),
            ],
          );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.xs),
      child: Row(
        mainAxisAlignment: mine
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!mine) ...[Initials(who), const SizedBox(width: Space.sm)],
          if (mine && menu != null) menu,
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: Space.xxxl * 10),
              child: bubble,
            ),
          ),
          if (!mine && menu != null) menu,
        ],
      ),
    );
  }
}
