import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../finance/debt_cards.dart' show civilDay;
import '../life/groceries_data.dart' show cleanName;
import '../local/finance_domain.dart' show LocalRuleException;
import 'group_tool_forms.dart';
import 'group_tools.dart';
import 'shared_data.dart';
import 'shared_domain.dart';

/// Groups › Tasks (0.8): "What do I need to do, and who's doing the rest?"
/// One task list per group. Mine first, then each person's, then anyone's;
/// done ones fold at the end. A tick always applies, last tick wins.
class GroupTasksTab extends StatefulWidget {
  const GroupTasksTab({
    super.key,
    required this.source,
    required this.group,
    required this.flows,
  });
  final SharedSource source;
  final SharedGroup group;
  final GroupToolFlows flows;
  @override
  State<GroupTasksTab> createState() => _GroupTasksTabState();
}

class _GroupTasksTabState extends State<GroupTasksTab> {
  final text = TextEditingController();
  final focus = FocusNode();
  bool busy = false, doneOpen = false;
  String? problem;

  @override
  void dispose() {
    text.dispose();
    focus.dispose();
    super.dispose();
  }

  /// A task from the field: just its title, for anyone. The form has the
  /// rest.
  Future<void> add() async {
    final title = cleanName(text.text);
    if (title.isEmpty || busy) return;
    setState(() => busy = true);
    try {
      await widget.flows.tools.saveTask({'title': title});
      text.clear();
      problem = null;
    } on LocalRuleException catch (e) {
      problem = e.message;
    }
    if (!mounted) return;
    setState(() => busy = false);
    focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.source, g = widget.group, flows = widget.flows;
    final me = g.participant(s.actor ?? '');
    final rights = flows.rights;
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final windows = isDesktop(context);
    final groups = taskGroups(flows.tools.tasks, me);
    final open =
        groups.mine.length +
        groups.anyone.length +
        groups.others.fold(0, (n, e) => n + e.$2.length);
    Widget row(GroupTask t) {
      final late = !t.done && t.due.isNotEmpty && t.due.compareTo(s.today) < 0;
      return CheckRow(
        key: ValueKey('task-${t.id}'),
        title: t.title,
        checked: t.done,
        checkKey: ValueKey('task-tick-${t.id}'),
        onChanged: rights.add
            ? (done) => flows.tickTask(context, t, done)
            : null,
        subtitle: windows
            ? null
            : [
                taskStatus(t, s.today),
                if (t.due.isNotEmpty && !t.done) civilDay(t.due),
              ].join(' · '),
        details: windows
            ? [
                t.assignee.isEmpty ? 'Anyone' : personLabel(g, t.assignee, me),
                t.due.isEmpty ? 'No due date' : civilDay(t.due),
                late ? taskStatus(t, s.today) : '',
              ]
            : const [],
        onTap: rights.add ? () => flows.task(context, t: t) : null,
      );
    }

    Widget heading(String label) => Padding(
      padding: const EdgeInsets.only(top: Space.md, bottom: Space.xxs),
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
    final adding = rights.add
        ? CompactForm(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: HelpTextField(
                        key: const ValueKey('task-quick'),
                        label: 'Add a task',
                        controller: this.text,
                        focusNode: focus,
                        hintText: 'Example: call the plumber',
                        textInputAction: TextInputAction.done,
                        errorText: problem,
                        onSubmitted: (_) => add(),
                      ),
                    ),
                    const SizedBox(width: Space.sm),
                    AppIconButton(
                      key: const ValueKey('task-add'),
                      icon: Icons.add,
                      tooltip: 'Add with details',
                      onPressed: () => flows.task(context),
                    ),
                  ],
                ),
              ],
            ),
          )
        : null;
    final list = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (windows)
          const CheckRowHeader(title: 'Task', details: ['Who', 'Due', '']),
        if (open == 0)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.md),
            child: Text(
              'Nothing to do. Tasks anyone adds show here.',
              style: text.bodyMedium?.copyWith(color: c.secondary),
            ),
          ),
        if (groups.mine.isNotEmpty) ...[
          heading('Yours'),
          ListGroup(children: [for (final t in groups.mine) row(t)]),
        ],
        for (final (person, tasks) in groups.others) ...[
          heading(personLabel(g, person, me)),
          ListGroup(children: [for (final t in tasks) row(t)]),
        ],
        if (groups.anyone.isNotEmpty) ...[
          heading('Anyone'),
          ListGroup(children: [for (final t in groups.anyone) row(t)]),
        ],
        if (groups.done.isNotEmpty) ...[
          const SizedBox(height: Space.sm),
          Semantics(
            container: true,
            button: true,
            expanded: doneOpen,
            label: 'Done, ${groups.done.length}',
            excludeSemantics: true,
            child: Pressable(
              key: const ValueKey('tasks-done'),
              onTap: () => setState(() => doneOpen = !doneOpen),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: hitTarget(context)),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Done · ${groups.done.length}',
                        style: text.titleSmall,
                      ),
                    ),
                    Icon(
                      doneOpen ? Icons.expand_less : Icons.expand_more,
                      color: c.secondary,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (doneOpen)
            ListGroup(children: [for (final t in groups.done) row(t)]),
        ],
      ],
    );
    final card = OverviewCard(
      key: const ValueKey('tasks-card'),
      title: 'Tasks',
      caption: open == 0 ? 'Nothing open' : '$open open',
      child: list,
    );
    if (!windows) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (adding != null) ...[
            adding,
            SizedBox(height: Space.cardGapOf(context)),
          ],
          card,
        ],
      );
    }
    final counts = OverviewCard(
      key: const ValueKey('tasks-counts'),
      title: 'Open',
      centered: true,
      child: StatStrip(
        stats: [
          (label: 'Yours', value: '${groups.mine.length}', detail: null),
          (
            label: 'Others',
            value: '${groups.others.fold(0, (n, e) => n + e.$2.length)}',
            detail: null,
          ),
          (label: 'Anyone', value: '${groups.anyone.length}', detail: null),
        ],
      ),
    );
    return DashboardGrid(
      key: const ValueKey('group-tasks-grid'),
      cards: [
        if (adding != null)
          (
            OverviewCard(
              key: const ValueKey('tasks-add-card'),
              title: 'Add a task',
              accent: true,
              middle: true,
              child: adding,
            ),
            8,
            12,
          ),
        (counts, adding == null ? 12 : 4, 12),
        (card, 12, 12),
      ],
      stacked: [?adding, counts, card],
    );
  }
}
