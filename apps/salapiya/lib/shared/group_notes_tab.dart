import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../lists/list_model.dart';
import 'group_tool_forms.dart';
import 'shared_data.dart';
import 'shared_domain.dart';

/// Groups › Notes (0.8, S5): "Where did we put that number?" Quotes,
/// contractor numbers, measurements and links. Pinned ones first, then the
/// newest. A row opens the note; on Windows it opens beside the list.
class GroupNotesTab extends StatefulWidget {
  const GroupNotesTab({
    super.key,
    required this.source,
    required this.group,
    required this.flows,
  });
  final SharedSource source;
  final SharedGroup group;
  final GroupToolFlows flows;
  @override
  State<GroupNotesTab> createState() => _GroupNotesTabState();
}

/// Pinned first, then the latest change first.
List<ListItem> sortedNotes(Iterable<ListItem> notes) => [...notes]
  ..sort((a, b) {
    final pa = a.fields['pinned'] == 'true', pb = b.fields['pinned'] == 'true';
    if (pa != pb) return pa ? -1 : 1;
    return b.updatedAt.compareTo(a.updatedAt);
  });

/// The note's first line, for its row.
String noteLine(ListItem n) {
  final text = (n.fields['text'] ?? '').trim();
  final first = text.split('\n').first;
  final links = [
    for (final l in (n.fields['links'] ?? '').split('\n'))
      if (l.trim().isNotEmpty) l,
  ].length;
  return [
    if (first.isNotEmpty) first,
    if (links > 0) '$links ${links == 1 ? 'link' : 'links'}',
  ].join(' · ');
}

class _GroupNotesTabState extends State<GroupNotesTab> {
  String? open;

  @override
  Widget build(BuildContext context) {
    final flows = widget.flows, rights = flows.rights;
    final notes = sortedNotes(flows.tools.notes);
    final windows = isDesktop(context);
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final pinned = [
      for (final n in notes)
        if (n.fields['pinned'] == 'true') n,
    ];
    final others = [
      for (final n in notes)
        if (n.fields['pinned'] != 'true') n,
    ];
    Widget heading(String label) => Padding(
      padding: const EdgeInsets.only(top: Space.sm, bottom: Space.xxs),
      child: Semantics(
        header: true,
        label: label,
        child: ExcludeSemantics(
          child: Text(
            label.toUpperCase(),
            style: text.labelSmall?.copyWith(color: c.secondary),
          ),
        ),
      ),
    );
    Widget row(ListItem n) => AdaptiveRow(
      key: ValueKey('note-${n.id}'),
      leading: n.fields['pinned'] == 'true'
          ? Icons.push_pin_outlined
          : Icons.sticky_note_2_outlined,
      title: n.title,
      subtitle: noteLine(n).isEmpty ? null : noteLine(n),
      onTap: () =>
          windows ? setState(() => open = n.id) : showNote(context, flows, n),
    );
    final list = OverviewCard(
      key: const ValueKey('notes-card'),
      title: 'Notes',
      caption: notes.isEmpty ? null : '${notes.length}',
      trailing: rights.add && windows
          ? CardLink(
              'New note',
              key: const ValueKey('notes-new'),
              onPressed: () => flows.note(context),
            )
          : null,
      child: notes.isEmpty
          ? const EmptyState(
              icon: Icons.sticky_note_2_outlined,
              title: 'No notes yet',
              message:
                  'Quotes, numbers, measurements and links the group keeps.',
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (pinned.isNotEmpty) ...[
                  heading('Pinned'),
                  ListGroup(
                    leading: true,
                    children: [for (final n in pinned) row(n)],
                  ),
                ],
                if (others.isNotEmpty) ...[
                  if (pinned.isNotEmpty) heading('Others'),
                  ListGroup(
                    leading: true,
                    children: [for (final n in others) row(n)],
                  ),
                ],
              ],
            ),
    );
    if (!windows) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (rights.add) ...[
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppButton(
                'New note',
                key: const ValueKey('notes-new'),
                icon: Icons.add,
                expand: true,
                onPressed: () => flows.note(context),
              ),
            ),
            SizedBox(height: Space.cardGapOf(context)),
          ],
          list,
        ],
      );
    }
    final shown =
        notes.where((n) => n.id == open).firstOrNull ?? notes.firstOrNull;
    final side = OverviewCard(
      key: const ValueKey('note-open'),
      title: shown?.title ?? 'A note',
      corner: shown == null || !rights.add
          ? null
          : AppIconButton(
              key: const ValueKey('note-edit'),
              icon: Icons.edit_outlined,
              tooltip: 'Edit note',
              onPressed: () => flows.note(context, n: shown),
            ),
      child: shown == null
          ? Text(
              'Choose a note to read it here.',
              style: text.bodyMedium?.copyWith(color: c.secondary),
            )
          : NoteBody(note: shown),
    );
    return DashboardGrid(
      key: const ValueKey('group-notes-grid'),
      cards: [(list, 8, 12), (side, 4, 12)],
      stacked: [list, side],
    );
  }
}

/// A note's text and its links, each copyable.
class NoteBody extends StatelessWidget {
  const NoteBody({super.key, required this.note});
  final ListItem note;
  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final links = [
      for (final l in (note.fields['links'] ?? '').split('\n'))
        if (l.trim().isNotEmpty) l.trim(),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if ((note.fields['text'] ?? '').isNotEmpty)
          SelectableText(note.fields['text']!, style: text.bodyMedium),
        if (links.isNotEmpty) ...[
          const SizedBox(height: Space.sm),
          ListGroup(
            leading: true,
            children: [
              for (final l in links)
                AdaptiveRow(
                  leading: Icons.link,
                  title: l,
                  subtitle: 'Copy link',
                  onTap: () async {
                    await Clipboard.setData(ClipboardData(text: l));
                    if (context.mounted) {
                      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                        const SnackBar(content: Text('Link copied.')),
                      );
                    }
                  },
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// A phone opens a note in a sheet, with Edit for anyone in the group.
Future<void> showNote(BuildContext context, GroupToolFlows flows, ListItem n) =>
    showAdaptiveModal<void>(
      context,
      title: n.title,
      purpose: ModalPurpose.choice,
      body: NoteBody(note: n),
      primary: flows.rights.add
          ? ModalAction(
              'Edit note',
              onPressed: () {
                Future.microtask(() {
                  if (context.mounted) flows.note(context, n: n);
                });
                return true;
              },
            )
          : null,
      secondary: const ModalAction.cancel(label: 'Close'),
    );
