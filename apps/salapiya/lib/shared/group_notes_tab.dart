import 'package:flutter/material.dart';

import '../app/demo_routes.dart' show openDemoPage;
import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../finance/debt_cards.dart' show civilDay;
import '../lists/list_model.dart';
import 'group_files.dart' show parseFiles;
import 'group_note_page.dart';
import 'group_tool_forms.dart';
import 'group_tools.dart' show noteFields;
import 'shared_data.dart';
import 'shared_domain.dart';
import 'group_page.dart';

/// Groups › Notes (0.8; like Notion since review 2 of Simpler groups):
/// "where did we put that number?" Windows: a card of pages (search, New
/// page, Pinned, then the rest by last edit) beside the open page, edited in
/// place. A phone: the same card, each page opening full screen.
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

  /// The open page per group, kept for the session.
  static final open = <String, String>{};

  @override
  State<GroupNotesTab> createState() => _GroupNotesTabState();
}

class _GroupNotesTabState extends State<GroupNotesTab> {
  final search = TextEditingController();
  String? fresh;

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  GroupToolFlows get flows => widget.flows;

  Future<void> newPage(bool wide) async {
    final id = await flows.tools.saveNote(noteFields({'title': 'Untitled'}));
    if (!mounted) return;
    if (wide) {
      setState(() {
        GroupNotesTab.open[widget.group.id] = id;
        fresh = id;
      });
    } else {
      await openNote(context, flows, widget.group, id, focusTitle: true);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: flows.tools,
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
    final g = widget.group, rights = flows.rights;
    final query = search.text.trim().toLowerCase();
    final notes = [
      for (final n in flows.tools.notes)
        if (query.isEmpty ||
            n.title.toLowerCase().contains(query) ||
            (n.fields['text'] ?? '').toLowerCase().contains(query))
          n,
    ]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final pinned = [
      for (final n in notes)
        if (n.fields['pinned'] == 'true') n,
    ];
    final others = [
      for (final n in notes)
        if (n.fields['pinned'] != 'true') n,
    ];
    var selected = GroupNotesTab.open[g.id];
    if (selected == null || flows.tools.item(selected) == null) {
      selected = (pinned.isNotEmpty ? pinned : others).firstOrNull?.id;
    }
    String day(String at) =>
        civilDayOf(at) == null ? '' : civilDay(civilDayOf(at)!);

    Widget row(ListItem n) {
      final on = wide && n.id == selected;
      final files = parseFiles(n.fields['files'] ?? '').length;
      return Container(
        decoration: BoxDecoration(
          color: on ? c.selection : null,
          borderRadius: BorderRadius.circular(Radii.control),
        ),
        child: AdaptiveRow(
          key: ValueKey('note-row-${n.id}'),
          leading: n.fields['pinned'] == 'true'
              ? Icons.push_pin_outlined
              : Icons.description_outlined,
          title: n.title,
          subtitle: detailLine([
            'edited ${day(n.updatedAt)}',
            if (files > 0)
              '$files ${files == 1 ? 'attachment' : 'attachments'}',
          ]),
          onTap: () => wide
              ? setState(() => GroupNotesTab.open[g.id] = n.id)
              : openNote(context, flows, g, n.id),
        ),
      );
    }

    Widget heading(String label) => Padding(
      padding: const EdgeInsets.only(top: Space.md, bottom: Space.xxs),
      child: Text(
        label.toUpperCase(),
        style: text.labelSmall?.copyWith(color: c.secondary),
      ),
    );

    final pages = OverviewCard(
      key: const ValueKey('notes-pages'),
      title: 'Pages',
      caption: notes.isEmpty
          ? 'Nothing written yet'
          : '${flows.tools.notes.length} ${flows.tools.notes.length == 1 ? 'page' : 'pages'}',
      child: !flows.tools.ready
          ? const LoadingSkeleton.lines(label: 'notes', lines: 3)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // The compact form scale, as Tasks' add row (16.5 review).
                CompactForm(
                  child: HelpTextField(
                    key: const ValueKey('notes-search'),
                    label: 'Search notes',
                    controller: search,
                    hintText: 'Example: wifi',
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                if (rights.add) ...[
                  const SizedBox(height: Space.sm),
                  AppButton(
                    'New page',
                    key: const ValueKey('notes-new'),
                    icon: Icons.add,
                    expand: true,
                    onPressed: () => newPage(wide),
                  ),
                ],
                if (notes.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: Space.md),
                    child: Text(
                      query.isEmpty
                          ? 'Numbers, addresses, the wifi password: a page each.'
                          : 'Nothing matches that.',
                      style: text.bodyMedium?.copyWith(color: c.secondary),
                    ),
                  ),
                if (pinned.isNotEmpty) ...[
                  heading('Pinned'),
                  ListGroup(
                    leading: true,
                    children: [for (final n in pinned) row(n)],
                  ),
                ],
                if (others.isNotEmpty) ...[
                  heading(pinned.isEmpty ? 'Pages' : 'Others'),
                  ListGroup(
                    leading: true,
                    children: [for (final n in others) row(n)],
                  ),
                ],
              ],
            ),
    );
    // The Groups tour's steps (1.0).
    final list = TourTarget(id: 'group-pages', child: pages);
    if (!wide) return list;
    final opened = selected == null
        ? SurfaceCard(
            child: EmptyState(
              icon: Icons.description_outlined,
              title: 'No page open',
              message: rights.add
                  ? 'New page starts one. It saves as you type.'
                  : 'Pages the group writes show here.',
            ),
          )
        : NotePage(
            key: ValueKey('note-$selected'),
            flows: flows,
            id: selected,
            focusTitle: fresh == selected,
            onDeleted: () => setState(() => GroupNotesTab.open.remove(g.id)),
          );
    final page = TourTarget(id: 'group-page', child: opened);
    // Both cards reach the window's bottom (review 3).
    return FillDown(
      builder: (context, h) => DashboardGrid(
        key: const ValueKey('group-notes-grid'),
        cards: [
          (
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: h),
              child: list,
            ),
            4,
            12,
          ),
          (
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: h),
              child: page,
            ),
            8,
            12,
          ),
        ],
        stacked: [list, page],
      ),
    );
  }
}

/// One note as a full page (a phone; and from elsewhere in the app).
Future<void> openNote(
  BuildContext context,
  GroupToolFlows flows,
  SharedGroup g,
  String id, {
  bool focusTitle = false,
}) => openDemoPage<void>(
  context,
  Builder(
    builder: (page) => GroupPage(
      title: 'Note',
      caption: g.name,
      child: NotePage(
        flows: flows,
        id: id,
        focusTitle: focusTitle,
        onDeleted: () => Navigator.of(page).maybePop(),
      ),
    ),
  ),
  'shared/note',
  title: 'Note',
);
