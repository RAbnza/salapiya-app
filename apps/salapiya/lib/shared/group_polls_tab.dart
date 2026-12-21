import 'package:flutter/material.dart';

import '../app/demo_routes.dart' show openDemoPage;
import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../finance/debt_cards.dart' show civilDay;
import '../life/groceries_data.dart' show cleanName;
import '../lists/list_model.dart';
import '../local/finance_domain.dart' show LocalRuleException;
import 'group_files.dart';
import 'group_polls_data.dart';
import 'group_thread.dart';
import 'group_tool_forms.dart';
import 'shared_bill_form.dart' show FormGroupLabel;
import 'shared_data.dart';
import 'shared_domain.dart';
import 'group_page.dart';

/// Polls & Questions (0.8, Simpler groups, rule R12; two panes since review
/// 2, like Discord): a place for a group to decide things. Anyone active
/// starts a poll or asks a question; votes and replies are each person's
/// own, and the server keeps every edit's history. Nothing here is money.
///
/// Five-second question: what's the group deciding, and have I had my say?
/// Windows: "Ask the group" and the threads (4) beside the open thread (8).
/// A phone: the same card and list; a thread opens as its own page.
class GroupPollsTab extends StatefulWidget {
  const GroupPollsTab({
    super.key,
    required this.source,
    required this.group,
    required this.flows,
  });
  final SharedSource source;
  final SharedGroup group;
  final GroupToolFlows flows;

  /// The open thread per group, kept for the session.
  static final open = <String, String>{};

  @override
  State<GroupPollsTab> createState() => _GroupPollsTabState();
}

/// One poll or question, as a row.
typedef _Entry = ({
  String id,
  bool poll,
  String what,
  String? by,
  String when,
  String status,
  bool open,
  String last,
  String? badge,
});

class _GroupPollsTabState extends State<GroupPollsTab> {
  final ask = TextEditingController();
  var showClosed = false;

  @override
  void dispose() {
    ask.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.flows.tools,
    builder: (context, _) => LayoutBuilder(
      builder: (context, box) => _build(
        context,
        isDesktop(context) && !narrowAt(context, box.maxWidth, rowBase * 2),
      ),
    ),
  );

  Widget _build(BuildContext context, bool wide) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final flows = widget.flows, g = widget.group, source = widget.source;
    final tools = flows.tools, me = flows.me, actor = source.actor;
    final rights = flows.rights;
    final polls = [
      for (final d in tools.polls) GroupPoll(d, tools.items(d.id)),
    ];
    final questions = [
      for (final d in tools.questions) GroupQuestion(d, tools.items(d.id)),
    ];
    final forMe = {for (final p in pollsForMe(polls, g, actor)) p.id};
    String lastOf(ListDoc d, List<ListItem> items) => [
      d.updatedAt,
      for (final i in items) i.updatedAt,
    ].reduce((a, b) => a.compareTo(b) > 0 ? a : b);
    final entries = <_Entry>[
      for (final p in polls)
        (
          id: p.id,
          poll: true,
          what: p.question,
          by: p.startedBy,
          when: p.doc.createdAt,
          status: p.closed
              ? (p.leading.isEmpty
                    ? 'Closed'
                    : 'Closed · ${p.leading.map((o) => o.fields['name']).join(' and ')}')
              : [
                  votedWords(p, g),
                  if (p.closes.isNotEmpty) 'closes ${civilDay(p.closes)}',
                ].join(' · '),
          open: !p.closed,
          last: lastOf(p.doc, tools.items(p.id)),
          badge: !forMe.contains(p.id)
              ? null
              : p.votedBefore(actor)
              ? 'Vote again'
              : 'Vote',
        ),
      for (final q in questions)
        (
          id: q.id,
          poll: false,
          what: q.question,
          by: q.askedBy,
          when: q.doc.createdAt,
          status: q.answered
              ? 'Answered'
              : q.replies.isEmpty
              ? 'No replies yet'
              : '${q.replies.length} ${q.replies.length == 1 ? 'reply' : 'replies'}',
          open: !q.answered,
          last: lastOf(q.doc, tools.items(q.id)),
          badge: null,
        ),
    ]..sort((a, b) => b.last.compareTo(a.last));
    final open = [
      for (final e in entries)
        if (e.open) e,
    ];
    final closed = [
      for (final e in entries)
        if (!e.open) e,
    ];
    var selected = GroupPollsTab.open[g.id];
    if (selected == null || tools.doc(selected) == null) {
      selected = (open.isNotEmpty ? open : closed).firstOrNull?.id;
    }
    void openEntry(_Entry e) => wide
        ? setState(() => GroupPollsTab.open[g.id] = e.id)
        : e.poll
        ? flows.openPoll(context, e.id)
        : flows.openQuestion(context, e.id);

    Widget row(_Entry e) {
      final on = wide && e.id == selected;
      return Container(
        decoration: BoxDecoration(
          color: on ? c.selection : null,
          borderRadius: BorderRadius.circular(Radii.control),
        ),
        child: AdaptiveRow(
          key: ValueKey('poll-${e.id}'),
          leading: e.poll ? Icons.how_to_vote_outlined : Icons.help_outline,
          title: e.what,
          pill: e.badge == null
              ? null
              : StatusPill(
                  e.badge!,
                  icon: Icons.how_to_vote_outlined,
                  tone: PillTone.information,
                ),
          subtitle: detailLine([
            userLabel(g, e.by, me),
            if (civilDayOf(e.when) case final d?) civilDay(d),
            e.status,
          ]),
          onTap: () => openEntry(e),
        ),
      );
    }

    // "Ask the group": the place to start, as a card (review 2).
    // What was typed stays until the form is saved: Cancel keeps it
    // (review 3).
    Future<void> start(bool poll) async {
      final words = ask.text.trim();
      final saved = poll
          ? await flows.startPoll(context, question: words)
          : await flows.askQuestion(context, question: words);
      if (saved && mounted) ask.clear();
    }

    final composer = !rights.add
        ? null
        : OverviewCard(
            key: const ValueKey('polls-composer'),
            title: 'Ask the group',
            accent: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // The compact form scale, as Tasks' add row (16.5 review).
                CompactForm(
                  child: HelpTextField(
                    helper: 'Your question to the group.',
                    key: const ValueKey('polls-ask-field'),
                    label: 'What do you want to know?',
                    controller: ask,
                    hintText: 'Example: where do we hold the party?',
                  ),
                ),
                const SizedBox(height: Space.sm),
                Row(
                  children: [
                    Expanded(
                      child: AppButton(
                        'Poll',
                        key: const ValueKey('polls-start'),
                        icon: Icons.how_to_vote_outlined,
                        expand: true,
                        onPressed: () => start(true),
                      ),
                    ),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: AppButton.secondary(
                        'Question',
                        key: const ValueKey('polls-ask'),
                        icon: Icons.help_outline,
                        expand: true,
                        onPressed: () => start(false),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Space.xs),
                Text(
                  'A poll has options everyone votes on; a question takes replies.',
                  style: text.bodySmall?.copyWith(color: c.secondary),
                ),
              ],
            ),
          );
    final threads = OverviewCard(
      key: const ValueKey('polls-card'),
      title: 'Threads',
      caption: open.isEmpty ? 'Nothing open' : '${open.length} open',
      child: !tools.ready
          ? const LoadingSkeleton.lines(label: 'polls and questions', lines: 3)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (open.isEmpty)
                  const EmptyState(
                    icon: Icons.forum_outlined,
                    title: 'Nothing to decide yet',
                    message: 'Ask the group something, or start a poll everyone votes on.',
                  )
                else
                  ListGroup(
                    leading: true,
                    children: [for (final e in open) row(e)],
                  ),
                if (closed.isNotEmpty) ...[
                  const SizedBox(height: Space.sm),
                  AdaptiveRow(
                    key: const ValueKey('polls-closed'),
                    leading: showClosed ? Icons.expand_less : Icons.expand_more,
                    title: 'Closed and answered · ${closed.length}',
                    onTap: () => setState(() => showClosed = !showClosed),
                  ),
                  if (showClosed)
                    ListGroup(
                      leading: true,
                      children: [for (final e in closed) row(e)],
                    ),
                ],
              ],
            ),
    );
    // The Groups tour's steps (1.0).
    final asking = composer == null
        ? null
        : TourTarget(id: 'group-ask', child: composer);
    final list = TourTarget(id: 'group-threads', child: threads);
    if (!wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (asking != null) ...[
            asking,
            SizedBox(height: Space.cardGapOf(context)),
          ],
          list,
        ],
      );
    }
    final thread = selected == null
        ? const SurfaceCard(
            child: EmptyState(
              icon: Icons.forum_outlined,
              title: 'Nothing open',
              message: 'A poll or question you pick shows here.',
            ),
          )
        : PollThread(
            key: ValueKey('thread-$selected'),
            flows: flows,
            id: selected,
            onGone: () => setState(() => GroupPollsTab.open.remove(g.id)),
          );
    // Both sides reach the window's bottom (review 3).
    return FillDown(
      builder: (context, h) => DashboardGrid(
        key: const ValueKey('group-polls-grid'),
        cards: [
          (
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: h),
              child: asking == null ? list : SideStack(top: asking, rest: list),
            ),
            4,
            12,
          ),
          (
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: h),
              child: TourTarget(id: 'group-thread', child: thread),
            ),
            8,
            12,
          ),
        ],
        stacked: [
          ?asking,
          list,
          TourTarget(id: 'group-thread', child: thread),
        ],
      ),
    );
  }
}

/// The flows behind Polls & Questions: opening one, starting, voting,
/// replying and closing. Every write is the lists kind's; refusals say why.
extension GroupPollFlows on GroupToolFlows {
  /// A poll or question as its own page (a phone, and from Home's Needs
  /// you).
  Future<void> openThread(BuildContext context, String id, String title) =>
      openDemoPage<void>(
        context,
        Builder(
          builder: (page) => GroupPage(
            title: title,
            caption: group.name,
            child: PollThread(
              flows: this,
              id: id,
              onGone: () => Navigator.of(page).maybePop(),
            ),
          ),
        ),
        'shared/thread',
        title: title,
      );

  Future<void> openPoll(BuildContext context, String id) =>
      openThread(context, id, 'Poll');

  Future<void> openQuestion(BuildContext context, String id) =>
      openThread(context, id, 'Question');

  /// Start a poll, or edit one (its starter or an admin). An edit that
  /// changes the options, one or more choices, or "show who voted" asks
  /// everyone to vote again; the server moves the round.
  /// True once it's saved.
  Future<bool> startPoll(
    BuildContext context, {
    GroupPoll? poll,
    String question = '',
  }) async {
    final form = GlobalKey<_PollFormState>();
    final saved = await showAdaptiveModal<bool>(
      context,
      title: poll == null ? 'Start a poll' : 'Edit poll',
      purpose: ModalPurpose.choice,
      body: _PollForm(key: form, flows: this, poll: poll, question: question),
      primary: ModalAction(
        poll == null ? 'Start poll' : 'Save poll',
        value: true,
        onPressed: () async => await form.currentState?.save() ?? false,
      ),
    );
    return saved == true;
  }

  /// Ask a question, or edit one: the question, details and attachments.
  /// True once it's saved.
  Future<bool> askQuestion(
    BuildContext context, {
    GroupQuestion? q,
    String question = '',
  }) async {
    final form = GlobalKey<_QuestionFormState>();
    final saved = await showAdaptiveModal<bool>(
      context,
      title: q == null ? 'Ask a question' : 'Edit question',
      purpose: ModalPurpose.choice,
      body: _QuestionForm(key: form, flows: this, q: q, question: question),
      primary: ModalAction(
        q == null ? 'Ask' : 'Save question',
        value: true,
        onPressed: () async => await form.currentState?.save() ?? false,
      ),
    );
    return saved == true;
  }

  /// Saves my votes: [chosen] are the options I pick now.
  Future<void> vote(GroupPoll p, Set<String> chosen) async {
    final mine = p.mine(source.actor);
    final had = {for (final v in mine) v.fields['option']!};
    if (!p.multi) {
      final pick = chosen.firstOrNull;
      if (mine.isNotEmpty && pick != null) {
        await tools.saveItem(p.id, voteFields(pick, p.round), was: mine.first);
      } else if (pick != null) {
        await tools.saveItem(p.id, voteFields(pick, p.round));
      }
      for (final v in mine.skip(pick == null ? 0 : 1)) {
        await tools.deleteItem(v);
      }
      return;
    }
    for (final o in chosen.difference(had)) {
      await tools.saveItem(p.id, voteFields(o, p.round));
    }
    for (final v in mine) {
      if (!chosen.contains(v.fields['option'])) await tools.deleteItem(v);
    }
  }
}

/// Attachments in a form: what's added, with remove, and Add attachment.
class _AttachField extends StatelessWidget {
  const _AttachField({
    required this.flows,
    required this.files,
    required this.most,
    required this.onAdd,
    required this.onRemove,
  });
  final GroupToolFlows flows;
  final List<GroupFile> files;
  final int most;
  final VoidCallback onAdd;
  final ValueChanged<GroupFile> onRemove;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FormGroupLabel('Attachments'),
        if (files.isNotEmpty) ...[
          FileGallery(
            store: flows.files,
            group: flows.group.id,
            files: files,
            thumb: Space.xxxl * 1.5,
            onRemove: onRemove,
          ),
          const SizedBox(height: Space.xs),
        ],
        AppButton.secondary(
          'Add attachment',
          key: const ValueKey('form-attach'),
          icon: Icons.attach_file,
          expand: true,
          onPressed: files.length >= most ? null : onAdd,
        ),
        const SizedBox(height: Space.xxs),
        Text(
          'Optional. Pictures and PDFs, up to $most, 5 MB each. Adding one needs a connection.',
          style: text.bodySmall?.copyWith(color: c.secondary),
        ),
      ],
    );
  }
}

/// Ask a question, or edit one.
class _QuestionForm extends StatefulWidget {
  const _QuestionForm({
    super.key,
    required this.flows,
    this.q,
    this.question = '',
  });
  final GroupToolFlows flows;
  final GroupQuestion? q;
  final String question;
  @override
  State<_QuestionForm> createState() => _QuestionFormState();
}

class _QuestionFormState extends State<_QuestionForm> {
  late final name = TextEditingController(
    text: widget.q?.question ?? widget.question,
  );
  late final details = TextEditingController(text: widget.q?.details ?? '');
  late final files = parseFiles(widget.q?.doc.fields['files'] ?? '');
  String? nameError, overall;

  @override
  void dispose() {
    name.dispose();
    details.dispose();
    super.dispose();
  }

  Future<void> add() async {
    try {
      final f = await pickAndUpload(widget.flows.files, widget.flows.group.id);
      if (f != null && mounted) setState(() => files.add(f));
    } on LocalRuleException catch (e) {
      if (mounted) setState(() => overall = e.message);
    }
  }

  Future<bool> save() async {
    setState(() {
      nameError = name.text.trim().isEmpty ? 'Write the question.' : null;
      overall = null;
    });
    if (nameError != null) return false;
    try {
      await widget.flows.tools.saveList(
        'groupQuestion',
        questionFields({
          ...?widget.q?.doc.fields,
          'name': cleanName(name.text),
          'details': details.text.trim(),
          'files': writeFiles(files),
        }),
        was: widget.q?.doc,
      );
      return true;
    } on LocalRuleException catch (e) {
      setState(() => overall = e.message);
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final gap = SizedBox(height: CompactForm.fieldGap(context));
    return CompactForm(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (overall != null) ...[
            InlineNotice(overall!, tone: NoticeTone.error, live: true),
            gap,
          ],
          HelpTextField(
            helper: 'Your question to the group.',
            key: const ValueKey('question-name'),
            label: 'Question',
            controller: name,
            required: true,
            hintText: 'Example: who has the ladder?',
            errorText: nameError,
          ),
          gap,
          HelpTextField(
            key: const ValueKey('question-details'),
            label: 'Details',
            controller: details,
            maxLines: 3,
            helper: 'Optional. Anything that helps people answer.',
          ),
          gap,
          _AttachField(
            flows: widget.flows,
            files: files,
            most: maxPostFiles,
            onAdd: add,
            onRemove: (f) => setState(() => files.remove(f)),
          ),
        ],
      ),
    );
  }
}

/// Start a poll, or edit one: the question, its options (2 to 10), one or
/// more choices, whether names show, and an optional closing date.
class _PollForm extends StatefulWidget {
  const _PollForm({
    super.key,
    required this.flows,
    this.poll,
    this.question = '',
  });
  final GroupToolFlows flows;
  final GroupPoll? poll;
  final String question;
  @override
  State<_PollForm> createState() => _PollFormState();
}

class _PollFormState extends State<_PollForm> {
  GroupPoll? get poll => widget.poll;
  late final name = TextEditingController(
    text: poll?.question ?? widget.question,
  );
  late final details = TextEditingController(text: poll?.details ?? '');

  /// Each option's field, with the option it edits (null for a new one).
  late final options = <(ListItem?, TextEditingController)>[
    for (final o in poll?.options ?? const <ListItem>[])
      (o, TextEditingController(text: o.fields['name'] ?? '')),
    for (var i = poll?.options.length ?? 0; i < 2; i++)
      (null, TextEditingController()),
  ];

  /// Options taken out in this form, deleted on save.
  final removed = <ListItem>[];
  late bool multi = poll?.multi ?? false;
  late bool shown = poll?.shown ?? true;

  /// The poll's attachments, and each option's picture (R14).
  late final files = parseFiles(poll?.doc.fields['files'] ?? '');
  late final pictures = <TextEditingController, GroupFile>{
    for (final (o, c) in options)
      if (o != null) c: ?parseFiles(o.fields['files'] ?? '').firstOrNull,
  };

  Future<GroupFile?> pick({bool picture = false}) async {
    try {
      return await pickAndUpload(
        widget.flows.files,
        widget.flows.group.id,
        pictureOnly: picture,
      );
    } on LocalRuleException catch (e) {
      if (mounted) setState(() => overall = e.message);
      return null;
    }
  }

  late DateTime? closes = (poll?.closes ?? '').isEmpty
      ? null
      : DateTime.parse(poll!.closes);
  String? nameError, optionsError, overall;

  @override
  void dispose() {
    name.dispose();
    details.dispose();
    for (final (_, c) in options) {
      c.dispose();
    }
    super.dispose();
  }

  Future<bool> save() async {
    final tools = widget.flows.tools;
    final names = [
      for (final (_, c) in options)
        if (c.text.trim().isNotEmpty) c.text.trim(),
    ];
    setState(() {
      nameError = name.text.trim().isEmpty ? 'Write the question.' : null;
      optionsError = names.length < 2
          ? 'Give at least two options.'
          : names.length > 10
          ? 'Up to 10 options.'
          : names.toSet().length != names.length
          ? 'Each option needs a different name.'
          : null;
      overall = null;
    });
    if (nameError != null || optionsError != null) return false;
    final fields = pollFields({
      'name': cleanName(name.text),
      'details': details.text.trim(),
      'multi': '$multi',
      'shown': '$shown',
      'closes': closes == null
          ? ''
          : closes!.toIso8601String().substring(0, 10),
      'round': poll?.round ?? '1',
      'files': writeFiles(files),
    });
    try {
      final id = await tools.saveList('groupPoll', fields, was: poll?.doc);
      for (final was in removed) {
        await tools.deleteItem(tools.item(was.id) ?? was);
      }
      var position = 0;
      for (final (was, c) in options) {
        final text = c.text.trim();
        if (text.isEmpty) {
          if (was != null) await tools.deleteItem(was);
          continue;
        }
        final fresh = was == null ? null : tools.item(was.id) ?? was;
        final picture = pictures[c]?.line ?? '';
        if (fresh == null ||
            fresh.fields['name'] != text ||
            fresh.fields['position'] != '$position' ||
            (fresh.fields['files'] ?? '') != picture) {
          await tools.saveItem(
            id,
            optionFields(text, position, files: picture),
            was: fresh,
          );
        }
        position++;
      }
      return true;
    } on LocalRuleException catch (e) {
      setState(() => overall = e.message);
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final gap = SizedBox(height: CompactForm.fieldGap(context));
    final voted = poll != null && poll!.votes.isNotEmpty;
    return CompactForm(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (overall != null) ...[
            InlineNotice(overall!, tone: NoticeTone.error, live: true),
            gap,
          ],
          if (voted) ...[
            const InlineNotice(
              'Changing the options, one or more choices, or who’s shown asks everyone to vote again. The question, details and closing date keep the votes.',
              tone: NoticeTone.warning,
            ),
            gap,
          ],
          HelpTextField(
            helper: 'Your question to the group.',
            key: const ValueKey('poll-question'),
            label: 'Question',
            controller: name,
            required: true,
            hintText: 'Example: where do we hold the party?',
            errorText: nameError,
          ),
          gap,
          HelpTextField(
            key: const ValueKey('poll-details'),
            label: 'Details',
            controller: details,
            maxLines: 3,
            helper: 'Optional. Anything that helps people choose.',
          ),
          gap,
          _AttachField(
            flows: widget.flows,
            files: files,
            most: maxPostFiles,
            onAdd: () async {
              final f = await pick();
              if (f != null && mounted) setState(() => files.add(f));
            },
            onRemove: (f) => setState(() => files.remove(f)),
          ),
          gap,
          const FormGroupLabel('Options'),
          for (final (i, (_, controller)) in options.indexed) ...[
            HelpTextField(
              helper: 'One choice people can vote for.',
              key: ValueKey('poll-option-field-$i'),
              label: 'Option ${i + 1}',
              controller: controller,
              hintText: i == 0 ? 'Example: Tita Rosa’s house' : null,
              // Centred on the box, the helper under both (my review, 1 Dec).
              beside: [
                const SizedBox(width: Space.xs),
                if (pictures[controller] case final f?)
                  FileGallery(
                    store: widget.flows.files,
                    group: widget.flows.group.id,
                    files: [f],
                    thumb: Space.xxxl,
                    onRemove: (_) =>
                        setState(() => pictures.remove(controller)),
                  )
                else
                  AppIconButton(
                    key: ValueKey('poll-option-picture-$i'),
                    icon: Icons.add_photo_alternate_outlined,
                    tooltip: 'Add a picture to option ${i + 1}',
                    onPressed: () async {
                      final f = await pick(picture: true);
                      if (f != null && mounted) {
                        setState(() => pictures[controller] = f);
                      }
                    },
                  ),
                if (options.length > 2)
                  AppIconButton(
                    key: ValueKey('poll-option-remove-$i'),
                    icon: Icons.close,
                    tooltip: 'Remove option ${i + 1}',
                    variant: AppIconButtonVariant.destructive,
                    onPressed: () => setState(() {
                      final (was, c) = options.removeAt(i);
                      pictures.remove(c);
                      if (was != null) removed.add(was);
                      c.dispose();
                    }),
                  ),
              ],
            ),
            const SizedBox(height: Space.xs),
          ],
          if (optionsError != null)
            Text(
              optionsError!,
              style: text.bodySmall?.copyWith(
                color: c.tone(NoticeTone.error).$1,
              ),
            ),
          if (options.length < 10)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppButton.secondary(
                'Add an option',
                key: const ValueKey('poll-add-option'),
                icon: Icons.add,
                onPressed: () => setState(
                  () => options.add((null, TextEditingController())),
                ),
              ),
            ),
          gap,
          OptionPicker<bool>(
            helper: 'Whether people can pick one option or several.',
            key: const ValueKey('poll-multi'),
            label: 'Choices',
            style: PickerStyle.radio,
            value: multi,
            options: const [
              PickerOption(
                value: false,
                label: 'One choice',
                description: 'Each person picks one option.',
              ),
              PickerOption(
                value: true,
                label: 'More than one',
                description: 'Each person picks as many as they like.',
              ),
            ],
            onChanged: (v) => setState(() => multi = v),
          ),
          gap,
          SwitchRow(
            label: 'Show who voted',
            switchKey: const ValueKey('poll-shown'),
            value: shown,
            note: shown ? 'Everyone sees who voted for what.' : 'Votes show as counts only. Each vote is still saved with the group’s records, so this isn’t a secret ballot.',
            onChanged: (v) => setState(() => shown = v),
          ),
          gap,
          DateField(
            key: const ValueKey('poll-closes'),
            label: 'Closes',
            value: closes,
            helper: 'Optional. It still needs someone to close it.',
            onChanged: (d) => setState(() => closes = d),
          ),
        ],
      ),
    );
  }
}
