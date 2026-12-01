import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../finance/debt_cards.dart' show civilDay;
import '../lists/list_kinds.dart' show listValueOk;
import '../lists/list_model.dart';
import '../local/finance_domain.dart' show LocalRuleException;
import 'group_files.dart';
import 'group_polls_data.dart' show userLabel;
import 'group_tool_forms.dart';
import 'shared_data.dart' show civilDayOf;

/// A note's text, read as simple blocks (review 2 of Simpler groups): '# '
/// is a heading, '- ' a bullet, '[ ] ' and '[x] ' a to-do, and (review 3)
/// '[file:<uuid>.png]' on its own line an attachment shown right there. It
/// stays plain text, so every build reads it.
enum NoteBlock { heading, bullet, todo, done, paragraph, blank, file }

final _fileLine = RegExp(r'^\[file:([0-9a-f-]{36}\.(?:png|pdf))\]$');

List<(NoteBlock, String)> noteBlocks(String text) => [
  for (final line in text.split('\n')) _block(line),
];

(NoteBlock, String) _block(String line) {
  if (line.trim().isEmpty) return (NoteBlock.blank, '');
  final file = _fileLine.firstMatch(line.trim());
  if (file != null) return (NoteBlock.file, file.group(1)!);
  return line.startsWith('# ')
      ? (NoteBlock.heading, line.substring(2).trim())
      : line.startsWith('- ')
      ? (NoteBlock.bullet, line.substring(2))
      : line.startsWith('[ ] ')
      ? (NoteBlock.todo, line.substring(4))
      : line.toLowerCase().startsWith('[x] ')
      ? (NoteBlock.done, line.substring(4))
      : (NoteBlock.paragraph, line);
}

/// Ticks or unticks the to-do on [line], leaving every other line as it is.
String toggleTodo(String text, int line) {
  final lines = text.split('\n');
  if (line < 0 || line >= lines.length) return text;
  final l = lines[line];
  if (l.startsWith('[ ] ')) {
    lines[line] = '[x] ${l.substring(4)}';
  } else if (l.toLowerCase().startsWith('[x] ')) {
    lines[line] = '[ ] ${l.substring(4)}';
  }
  return lines.join('\n');
}

/// One note as a page, like Notion: a big title and its text, edited in
/// place and saved a moment after typing stops (or on leaving the field),
/// its links as bookmark cards, its attachments as a gallery, and Pin and
/// Delete in its menu. Someone else's newer edit isn't written over: a
/// notice offers theirs or mine.
class NotePage extends StatefulWidget {
  const NotePage({
    super.key,
    required this.flows,
    required this.id,
    this.focusTitle = false,
    this.onDeleted,
  });
  final GroupToolFlows flows;
  final String id;
  final bool focusTitle;
  final VoidCallback? onDeleted;

  /// How long typing has to stop before it saves.
  static const pause = Duration(seconds: 1);

  @override
  State<NotePage> createState() => _NotePageState();
}

class _NotePageState extends State<NotePage> {
  late final title = TextEditingController();
  late final body = TextEditingController();
  final titleFocus = FocusNode(), bodyFocus = FocusNode();
  ListItem? base;
  Timer? timer;

  /// Where the cursor last was while writing, for Insert pictures here.
  int cursor = -1;
  bool editing = false, dirty = false, saving = false;

  /// Leaving the page: the last save runs without touching the state.
  bool gone = false;

  bool get live => mounted && !gone;
  String? problem;

  /// Someone else's version, when it changed under my edit.
  ListItem? theirs;

  GroupToolFlows get flows => widget.flows;

  @override
  void initState() {
    super.initState();
    load();
    flows.tools.addListener(changed);
    body.addListener(() {
      if (bodyFocus.hasFocus && body.selection.isValid) {
        cursor = body.selection.baseOffset;
      }
    });
    bodyFocus.addListener(() {
      if (!bodyFocus.hasFocus) {
        unawaited(save());
        if (mounted && !inserting) setState(() => editing = false);
      }
    });
    titleFocus.addListener(() {
      if (!titleFocus.hasFocus) unawaited(save());
    });
    if (widget.focusTitle) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        titleFocus.requestFocus();
        title.selection = TextSelection(
          baseOffset: 0,
          extentOffset: title.text.length,
        );
      });
    }
  }

  @override
  void didUpdateWidget(NotePage old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) {
      unawaited(save());
      load();
    }
  }

  void load() {
    final n = flows.tools.item(widget.id);
    base = n;
    title.text = n?.fields['title'] ?? '';
    body.text = n?.fields['text'] ?? '';
    dirty = false;
    theirs = null;
    editing = false;
  }

  /// Someone's edit arrived: shown at once unless I'm typing.
  void changed() {
    if (!mounted) return;
    final n = flows.tools.item(widget.id);
    if (n == null) return setState(() {});
    if (!dirty && n.updatedAt != base?.updatedAt) {
      setState(load);
    } else {
      setState(() {});
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    gone = true;
    if (dirty) unawaited(save());
    flows.tools.removeListener(changed);
    title.dispose();
    body.dispose();
    titleFocus.dispose();
    bodyFocus.dispose();
    super.dispose();
  }

  void typed() {
    dirty = true;
    timer?.cancel();
    timer = Timer(NotePage.pause, () => unawaited(save()));
    setState(() {});
  }

  /// Saves what's typed, unless someone else changed the note since I
  /// started: then it asks first.
  Future<void> save({bool force = false}) async {
    timer?.cancel();
    if (!dirty || saving) return;
    final fresh = flows.tools.item(widget.id);
    if (fresh == null) return;
    final mine = flows.source.actor;
    if (!force &&
        fresh.updatedAt != base?.updatedAt &&
        fresh.updatedBy != mine &&
        (fresh.fields['text'] != base?.fields['text'] ||
            fresh.fields['title'] != base?.fields['title'])) {
      if (live) setState(() => theirs = fresh);
      return;
    }
    final name = title.text.trim().isEmpty ? 'Untitled' : title.text.trim();
    final fields = {...fresh.fields, 'title': name, 'text': body.text};
    if (!listValueOk('long', body.text)) {
      if (live) {
        setState(() => problem = 'A note holds up to 5,000 characters.');
      }
      return;
    }
    if (live) setState(() => saving = true);
    try {
      await flows.tools.saveNote(fields, was: fresh);
      base = flows.tools.item(widget.id);
      dirty = false;
      problem = null;
      theirs = null;
    } on LocalRuleException catch (e) {
      problem = e.message;
    } finally {
      if (live) setState(() => saving = false);
    }
  }

  Future<void> setFields(ListItem n, Map<String, String> next) =>
      flows.run(context, () async {
        await flows.tools.saveNote({...n.fields, ...next}, was: n);
        base = flows.tools.item(widget.id);
      });

  Future<void> addLink(ListItem n) async {
    final url = TextEditingController();
    String? error;
    final added = await showAdaptiveModal<String>(
      context,
      title: 'Add a link',
      purpose: ModalPurpose.choice,
      body: StatefulBuilder(
        builder: (context, set) => HelpTextField(
          helper: 'A web address, starting with https://.',
          key: const ValueKey('note-link-field'),
          label: 'Link',
          controller: url,
          hintText: 'Example: https://example.com',
          errorText: error,
        ),
      ),
      primary: ModalAction(
        'Add link',
        onPressed: () async =>
            listValueOk('url', url.text.trim()) && url.text.trim().isNotEmpty,
        value: 'add',
      ),
    );
    final link = url.text.trim();
    url.dispose();
    if (added != 'add' || link.isEmpty) return;
    final links = [
      for (final l in (n.fields['links'] ?? '').split('\n'))
        if (l.trim().isNotEmpty) l.trim(),
      link,
    ];
    if (links.length > 10) {
      if (mounted) setState(() => problem = 'A note holds up to 10 links.');
      return;
    }
    await setFields(n, {'links': links.join('\n')});
  }

  /// While Insert pictures here runs, losing focus doesn't end writing.
  bool inserting = false;

  /// Adds an attachment; [inline] picks several and puts each in the text
  /// where the cursor was, one to a line, in order (reviews 3 and 4).
  Future<void> addFile(ListItem n, {bool inline = false}) async {
    final files = parseFiles(n.fields['files'] ?? '');
    final room = maxNoteFiles - files.length;
    if (room <= 0) {
      setState(() => problem = 'A note holds up to $maxNoteFiles attachments.');
      return;
    }
    final at = (cursor >= 0 ? cursor : body.text.length).clamp(
      0,
      body.text.length,
    );
    inserting = inline;
    try {
      final added = inline
          ? await pickAndUploadMany(flows.files, flows.group.id, most: room)
          : [?await pickAndUpload(flows.files, flows.group.id)];
      if (added.isEmpty || !mounted) return;
      final fresh = flows.tools.item(widget.id) ?? n;
      final next = {
        'files': writeFiles([
          ...parseFiles(fresh.fields['files'] ?? ''),
          ...added,
        ]),
      };
      if (inline) {
        final before = body.text.substring(0, at);
        final after = body.text.substring(at);
        final lines = [for (final f in added) '[file:${f.object}]\n'].join();
        body.text = [
          if (before.isNotEmpty) before.endsWith('\n') ? before : '$before\n',
          lines,
          after.startsWith('\n') ? after.substring(1) : after,
        ].join();
        cursor =
            (before.isEmpty || before.endsWith('\n')
                ? before.length
                : before.length + 1) +
            lines.length;
        next['text'] = body.text;
        next['title'] = title.text.trim().isEmpty
            ? 'Untitled'
            : title.text.trim();
      }
      await setFields(fresh, next);
      dirty = false;
    } on LocalRuleException catch (e) {
      if (mounted) setState(() => problem = e.message);
    } finally {
      inserting = false;
    }
  }

  Future<void> removeFile(ListItem n, GroupFile f) async {
    final rest = [
      for (final x in parseFiles(n.fields['files'] ?? ''))
        if (x.id != f.id) x,
    ];
    await setFields(n, {'files': writeFiles(rest)});
    // The bytes go too when this person added them; otherwise they're left
    // for the clean-up (a known limit).
    try {
      await flows.files.remove(flows.group.id, f);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final g = flows.group, me = flows.me, rights = flows.rights;
    final n = flows.tools.item(widget.id);
    if (n == null || n.deleted) {
      return const EmptyState(
        icon: Icons.description_outlined,
        title: 'This page is gone',
        message: 'It was deleted, here or on another device.',
      );
    }
    final edit = rights.add;
    final pinned = n.fields['pinned'] == 'true';
    final links = [
      for (final l in (n.fields['links'] ?? '').split('\n'))
        if (l.trim().isNotEmpty) l.trim(),
    ];
    final files = parseFiles(n.fields['files'] ?? '');
    String day(String at) =>
        civilDayOf(at) == null ? '' : civilDay(civilDayOf(at)!);
    final meta = detailLine([
      '${userLabel(g, n.createdBy, me)} · added ${day(n.createdAt)}',
      if (n.updatedAt != n.createdAt)
        'edited ${day(n.updatedAt)} by ${userLabel(g, n.updatedBy, me)}',
    ]);
    final status = saving
        ? 'Saving…'
        : dirty
        ? 'Not saved yet'
        : 'Saved';

    final blocks = noteBlocks(body.text);
    // What's shown in the text isn't shown again below it.
    final inText = {
      for (final (kind, line) in blocks)
        if (kind == NoteBlock.file) line,
    };
    final pictures = [
      for (final f in files)
        if (f.picture && !inText.contains(f.object)) f,
    ];
    final documents = [
      for (final f in files)
        if (!f.picture && !inText.contains(f.object)) f,
    ];
    // Links, pictures and files each under a heading, a hairline above.
    Widget section(String label) => Padding(
      padding: const EdgeInsets.only(top: Space.lg, bottom: Space.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Divider(height: 1, color: c.divider),
          const SizedBox(height: Space.sm),
          Text(
            label.toUpperCase(),
            style: text.labelSmall?.copyWith(color: c.secondary),
          ),
        ],
      ),
    );
    Widget reading() => Column(
      key: const ValueKey('note-blocks'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (body.text.trim().isEmpty)
          Text(
            edit ? 'Write something…' : 'Nothing written yet.',
            style: text.bodyLarge?.copyWith(color: c.secondary),
          ),
        for (final (i, (kind, line)) in blocks.indexed)
          switch (kind) {
            NoteBlock.blank => const SizedBox(height: Space.sm),
            NoteBlock.heading => Padding(
              padding: const EdgeInsets.only(top: Space.sm, bottom: Space.xxs),
              child: Text(line, style: text.titleMedium),
            ),
            NoteBlock.bullet => Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.xxs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('•', style: text.bodyLarge),
                  const SizedBox(width: Space.sm),
                  Expanded(child: Text(line, style: text.bodyLarge)),
                ],
              ),
            ),
            NoteBlock.todo || NoteBlock.done => Row(
              key: ValueKey('note-todo-$i'),
              children: [
                Semantics(
                  label: line,
                  child: Checkbox(
                    value: kind == NoteBlock.done,
                    onChanged: !edit
                        ? null
                        : (_) {
                            body.text = toggleTodo(body.text, i);
                            typed();
                            unawaited(save());
                          },
                  ),
                ),
                Expanded(
                  child: Text(
                    line,
                    style: text.bodyLarge?.copyWith(
                      color: kind == NoteBlock.done ? c.secondary : null,
                      decoration: kind == NoteBlock.done
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
                ),
              ],
            ),
            NoteBlock.paragraph => Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.xxs),
              child: Text(line, style: text.bodyLarge),
            ),
            NoteBlock.file => () {
              final f = files.where((x) => x.object == line).firstOrNull;
              return Padding(
                key: ValueKey('note-inline-$line'),
                padding: const EdgeInsets.symmetric(vertical: Space.sm),
                child: f == null
                    ? Text(
                        'An attachment that was taken off.',
                        style: text.bodySmall?.copyWith(color: c.secondary),
                      )
                    : f.picture
                    ? FilePicture(store: flows.files, group: g.id, file: f)
                    : FileGallery(store: flows.files, group: g.id, files: [f]),
              );
            }(),
          },
      ],
    );

    final writing = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const ValueKey('note-body'),
          controller: body,
          focusNode: bodyFocus,
          autofocus: true,
          minLines: 6,
          maxLines: null,
          style: text.bodyLarge,
          decoration: bareInput('Example: Mang Ben, 0917 555 0134'),
          onChanged: (_) => typed(),
        ),
      ],
    );

    // The toolbar (review 5): a heading, a bullet, a to-do or pictures at
    // the cursor. It's part of the text's tap region, so pressing it doesn't
    // end writing; that was why a second Insert did nothing.
    void startLine(String mark) {
      // Not writing yet: a new line at the end.
      if (cursor < 0 && body.text.isNotEmpty && !body.text.endsWith('\n')) {
        body.text = '${body.text}\n';
      }
      final at = (cursor >= 0 ? cursor : body.text.length).clamp(
        0,
        body.text.length,
      );
      var start = body.text.lastIndexOf('\n', at == 0 ? 0 : at - 1) + 1;
      var end = body.text.indexOf('\n', start);
      if (end < 0) end = body.text.length;
      var line = body.text.substring(start, end);
      // A picture's line stays whole: the mark starts a new line under it.
      if (RegExp(r'^\[file:[^\]]+\]$').hasMatch(line.trim())) {
        body.text = body.text.replaceRange(end, end, '\n');
        start = end + 1;
        line = '';
      }
      // One mark per line: a new one takes the old one's place.
      final old = RegExp(r'^(# |- |\[ \] |\[x\] )').firstMatch(line)?.group(0);
      if (old != mark) {
        body.text = body.text.replaceRange(
          start,
          start + (old?.length ?? 0),
          mark,
        );
      }
      cursor = start + mark.length + (line.length - (old?.length ?? 0));
      setState(() => editing = true);
      body.selection = TextSelection.collapsed(offset: cursor);
      bodyFocus.requestFocus();
      typed();
    }

    final toolbar = TextFieldTapRegion(
      child: Container(
        key: const ValueKey('note-toolbar'),
        decoration: BoxDecoration(
          color: c.subtle,
          borderRadius: BorderRadius.circular(Radii.control),
        ),
        padding: const EdgeInsets.symmetric(horizontal: Space.xs),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: Space.xxs,
          children: [
            AppIconButton(
              key: const ValueKey('note-tool-heading'),
              icon: Icons.title,
              tooltip: 'Heading',
              onPressed: () => startLine('# '),
            ),
            AppIconButton(
              key: const ValueKey('note-tool-bullet'),
              icon: Icons.format_list_bulleted,
              tooltip: 'Bullet',
              onPressed: () => startLine('- '),
            ),
            AppIconButton(
              key: const ValueKey('note-tool-todo'),
              icon: Icons.check_box_outlined,
              tooltip: 'To-do',
              onPressed: () => startLine('[ ] '),
            ),
            AppIconButton(
              key: const ValueKey('note-insert-file'),
              icon: Icons.add_photo_alternate_outlined,
              tooltip: files.length >= maxNoteFiles
                  ? 'A note holds up to $maxNoteFiles attachments'
                  : 'Insert pictures here',
              onPressed: files.length >= maxNoteFiles
                  ? null
                  : () => addFile(n, inline: true),
            ),
          ],
        ),
      ),
    );

    return SurfaceCard(
      key: ValueKey('note-page-${n.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                pinned ? Icons.push_pin_outlined : Icons.description_outlined,
                size: Space.lg,
                color: c.secondary,
              ),
              const SizedBox(width: Space.xs),
              Expanded(
                child: Text(
                  meta,
                  style: text.bodySmall?.copyWith(color: c.secondary),
                ),
              ),
              if (edit)
                Text(
                  status,
                  key: const ValueKey('note-status'),
                  style: text.bodySmall?.copyWith(color: c.secondary),
                ),
              if (edit)
                CardMenu(
                  key: const ValueKey('note-menu'),
                  tooltip: 'More',
                  items: [
                    MenuItemButton(
                      key: const ValueKey('note-pin'),
                      leadingIcon: const Icon(Icons.push_pin_outlined),
                      onPressed: () =>
                          setFields(n, {'pinned': pinned ? 'false' : 'true'}),
                      child: Text(pinned ? 'Unpin' : 'Pin to the top'),
                    ),
                    if (rights.owns(n.createdBy))
                      DeleteMenuItem(
                        key: const ValueKey('note-delete'),
                        label: 'Delete page',
                        onPressed: () async {
                          await flows.run(
                            context,
                            () => flows.tools.deleteItem(n),
                          );
                          for (final f in files) {
                            try {
                              await flows.files.remove(g.id, f);
                            } catch (_) {}
                          }
                          widget.onDeleted?.call();
                        },
                      ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: Space.sm),
          if (theirs != null) ...[
            InlineNotice(
              '${userLabel(g, theirs!.updatedBy, me)} changed this page while you were writing.',
              key: const ValueKey('note-conflict'),
              tone: NoticeTone.warning,
              title: 'Two versions',
            ),
            const SizedBox(height: Space.xs),
            Wrap(
              spacing: Space.sm,
              children: [
                AppButton(
                  'Keep mine',
                  key: const ValueKey('note-keep-mine'),
                  onPressed: () => save(force: true),
                ),
                AppButton.secondary(
                  'Use theirs',
                  key: const ValueKey('note-use-theirs'),
                  onPressed: () => setState(load),
                ),
              ],
            ),
            const SizedBox(height: Space.sm),
          ],
          if (problem != null) ...[
            InlineNotice(problem!, tone: NoticeTone.error, live: true),
            const SizedBox(height: Space.sm),
          ],
          TextField(
            key: const ValueKey('note-title'),
            controller: title,
            focusNode: titleFocus,
            readOnly: !edit,
            maxLength: 200,
            maxLines: null,
            style: text.headlineSmall,
            decoration: bareInput('Example: Wifi password')
                .copyWith(counterText: ''),
            onChanged: (_) => typed(),
            onSubmitted: (_) => bodyFocus.requestFocus(),
          ),
          const SizedBox(height: Space.md),
          if (edit) ...[toolbar, const SizedBox(height: Space.sm)],
          if (editing && edit)
            TextFieldTapRegion(child: writing)
          else
            Semantics(
              button: edit,
              label: edit ? 'Edit the text' : null,
              child: Pressable(
                key: const ValueKey('note-read'),
                onTap: !edit ? null : () => setState(() => editing = true),
                child: reading(),
              ),
            ),
          if (links.isNotEmpty) ...[
            section('Links'),
            for (final l in links)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.xs),
                child: _Bookmark(
                  url: l,
                  onRemove: !edit
                      ? null
                      : () => setFields(n, {
                          'links': [
                            for (final x in links)
                              if (x != l) x,
                          ].join('\n'),
                        }),
                ),
              ),
          ],
          if (pictures.isNotEmpty) ...[
            section('Pictures'),
            FileGallery(
              key: const ValueKey('note-files'),
              store: flows.files,
              group: g.id,
              files: pictures,
              center: true,
              thumb: Space.xxxl * 3,
              onRemove: edit ? (f) => removeFile(n, f) : null,
            ),
          ],
          if (documents.isNotEmpty) ...[
            section('Files'),
            FileGallery(
              key: const ValueKey('note-documents'),
              store: flows.files,
              group: g.id,
              files: documents,
              onRemove: edit ? (f) => removeFile(n, f) : null,
            ),
          ],
          if (edit) ...[
            const SizedBox(height: Space.lg),
            Row(
              children: [
                Expanded(
                  child: AppButton.secondary(
                    'Add attachment',
                    key: const ValueKey('note-attach'),
                    icon: Icons.attach_file,
                    expand: true,
                    onPressed: files.length >= maxNoteFiles
                        ? null
                        : () => addFile(n),
                  ),
                ),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: AppButton.secondary(
                    'Add a link',
                    key: const ValueKey('note-add-link'),
                    icon: Icons.link,
                    expand: true,
                    onPressed: () => addLink(n),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.xs),
            Text(
              'Pictures and PDFs, up to $maxNoteFiles, 5 MB each. Adding one needs a connection.',
              style: text.bodySmall?.copyWith(color: c.secondary),
            ),
          ],
        ],
      ),
    );
  }
}

/// A link as a bookmark card: where it goes, and Copy.
class _Bookmark extends StatelessWidget {
  const _Bookmark({required this.url, this.onRemove});
  final String url;
  final VoidCallback? onRemove;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final host = Uri.tryParse(url)?.host ?? url;
    return Container(
      key: ValueKey('note-link-$url'),
      decoration: BoxDecoration(
        border: Border.all(color: c.divider),
        borderRadius: BorderRadius.circular(Radii.control),
      ),
      padding: const EdgeInsets.all(Space.sm),
      child: Row(
        children: [
          Icon(Icons.link, color: c.secondary),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(host, style: text.titleSmall),
                Text(
                  url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodySmall?.copyWith(color: c.secondary),
                ),
              ],
            ),
          ),
          AppButton.secondary(
            'Copy',
            key: ValueKey('note-copy-$url'),
            icon: Icons.copy,
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: url));
              if (context.mounted) {
                ScaffoldMessenger.maybeOf(
                  context,
                )?.showSnackBar(const SnackBar(content: Text('Link copied.')));
              }
            },
          ),
          if (onRemove != null)
            AppIconButton(
              icon: Icons.close,
              tooltip: 'Remove link',
              variant: AppIconButtonVariant.destructive,
              onPressed: onRemove,
            ),
        ],
      ),
    );
  }
}
