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
import 'group_formulas.dart';

/// How the task list groups its rows (Simpler groups): by who it's assigned
/// to, or by when it's due. The pick lasts until the app closes.
enum TaskView {
  who('By who'),
  date('By date');

  const TaskView(this.label);
  final String label;
}

/// Groups › Tasks (0.8; laid out like Life's Groceries in Simpler groups):
/// "What do I need to do, and who's doing the rest?" One task list per
/// group. An add row first; then the list by who or by date; done ones fold
/// at the end, like In the cart. A tick always applies, last tick wins.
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

  /// The view each group's list shows, this session.
  static final views = <String, TaskView>{};

  @override
  State<GroupTasksTab> createState() => _GroupTasksTabState();
}

class _GroupTasksTabState extends State<GroupTasksTab> {
  final text = TextEditingController();
  final focus = FocusNode();
  bool busy = false, doneOpen = false;
  String assignee = '', priority = 'normal';
  DateTime? due;
  String? problem;

  TaskView get view => GroupTasksTab.views[widget.group.id] ?? TaskView.who;

  @override
  void dispose() {
    text.dispose();
    focus.dispose();
    super.dispose();
  }

  /// A task from the add row: its title, and on Windows who it's assigned
  /// to and when it's due. The form has the rest.
  Future<void> add() async {
    final title = cleanName(text.text);
    if (title.isEmpty || busy) {
      if (title.isEmpty) setState(() => problem = 'Write the task first.');
      return;
    }
    setState(() => busy = true);
    try {
      await widget.flows.tools.saveTask({
        'title': title,
        'assignee': assignee,
        'due': due == null ? '' : due!.toIso8601String().substring(0, 10),
        'priority': priority,
      });
      text.clear();
      due = null;
      priority = 'normal';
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
    final textTheme = Theme.of(context).textTheme;
    final windows = isDesktop(context);
    final all = flows.tools.tasks;
    final groups = taskGroups(all, me);
    final openTasks = [
      ...groups.mine,
      for (final (_, list) in groups.others) ...list,
      ...groups.anyone,
    ];
    final today = DateTime.parse(s.today);
    final week = today.add(const Duration(days: 7));
    bool late(GroupTask t) => t.due.isNotEmpty && t.due.compareTo(s.today) < 0;
    bool soon(GroupTask t) =>
        t.due.isNotEmpty && !late(t) && !DateTime.parse(t.due).isAfter(week);
    String who(GroupTask t) =>
        t.assignee.isEmpty ? 'Anyone' : personLabel(g, t.assignee, me);

    // A Status column on every row and in the header alike, so nothing
    // shifts (review 3). Late is red, like Delete (review 1).
    final statusRoom = Space.xxxl * 4;
    StatusPill? status(GroupTask t) => t.done
        ? null
        : late(t)
        ? StatusPill(
            taskStatus(t, s.today),
            icon: Icons.error_outline,
            tone: PillTone.error,
          )
        : t.due == s.today
        ? const StatusPill.dueToday()
        : soon(t)
        ? const StatusPill.dueSoon()
        : null;
    Widget row(GroupTask t) => CheckRow(
      key: ValueKey('task-${t.id}'),
      trailingWidth: windows ? statusRoom : null,
      title: t.title,
      checked: t.done,
      checkKey: ValueKey('task-tick-${t.id}'),
      onChanged: rights.add ? (done) => flows.tickTask(context, t, done) : null,
      trailing: windows || late(t) ? status(t) : null,
      subtitle: windows
          ? null
          : [
              if (view == TaskView.date || t.assignee != me) who(t),
              if (t.done || !late(t)) taskStatus(t, s.today),
              if (t.due.isNotEmpty && !t.done) civilDay(t.due),
              if (t.priority != 'normal')
                '${priorityLabel(t.priority)} priority',
            ].join(' · '),
      details: windows
          ? [
              who(t),
              t.due.isEmpty ? 'No due date' : civilDay(t.due),
              priorityLabel(t.priority),
            ]
          : const [],
      onTap: rights.add ? () => flows.task(context, t: t) : null,
    );

    Widget heading(String label) => Padding(
      padding: const EdgeInsets.only(top: Space.md, bottom: Space.xxs),
      child: Semantics(
        header: true,
        label: label,
        child: ExcludeSemantics(
          child: Text(
            label.toUpperCase(),
            style: textTheme.labelSmall?.copyWith(color: c.secondary),
          ),
        ),
      ),
    );
    final sections = view == TaskView.who
        ? [
            if (groups.mine.isNotEmpty) ('Assigned to you', groups.mine),
            for (final (person, tasks) in groups.others)
              (personLabel(g, person, me), tasks),
            if (groups.anyone.isNotEmpty) ('Anyone', groups.anyone),
          ]
        : [
            for (final (label, test) in [
              ('Late', late),
              ('This week', soon),
              (
                'Later',
                (GroupTask t) => t.due.isNotEmpty && !late(t) && !soon(t),
              ),
              ('No due date', (GroupTask t) => t.due.isEmpty),
            ])
              if (openTasks.where(test).isNotEmpty)
                (label, openTasks.where(test).toList()),
          ];

    // The add row (picked 25 November, like Groceries'): on Windows the
    // task, who it's assigned to, its due date and Add; on a phone the task
    // and Add, with Add with details beside them.
    final adding = !rights.add
        ? null
        : CompactForm(
            child: windows
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LayoutBuilder(
                        builder: (context, box) {
                          final task = HelpTextField(
                            helper: 'What needs doing.',
                            key: const ValueKey('task-quick'),
                            label: 'Task',
                            required: true,
                            controller: text,
                            focusNode: focus,
                            hintText: 'Example: call the plumber',
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => add(),
                          );
                          final who = OptionPicker<String>(
                            key: const ValueKey('task-assignee'),
                            label: 'Assigned to',
                            style: PickerStyle.dropdown,
                            value: assignee,
                            options: [
                              for (final e in flows.people('Anyone').entries)
                                PickerOption(value: e.key, label: e.value),
                            ],
                            onChanged: (v) => setState(() => assignee = v),
                          );
                          final rank = OptionPicker<String>(
                            helper: 'High ones show first.',
                            key: const ValueKey('task-priority'),
                            label: 'Priority',
                            style: PickerStyle.dropdown,
                            value: priority,
                            options: const [
                              PickerOption(value: 'high', label: 'High'),
                              PickerOption(value: 'normal', label: 'Medium'),
                              PickerOption(value: 'low', label: 'Low'),
                            ],
                            onChanged: (v) => setState(() => priority = v),
                          );
                          final when = DateField(
                            helper: 'Optional. When it should be done.',
                            key: const ValueKey('task-due'),
                            label: 'Due date',
                            value: due,
                            hintText: 'No date',
                            onChanged: (d) => setState(() => due = d),
                          );
                          final save = AppButton(
                            'Add',
                            key: const ValueKey('task-add-now'),
                            icon: Icons.add,
                            busy: busy,
                            onPressed: add,
                          );
                          List<Widget> beside(List<Widget> fields) => [
                            for (final f in fields) ...[
                              Expanded(flex: 3, child: f),
                              const SizedBox(width: Space.sm),
                            ],
                            BesideFields(child: save),
                          ];
                          Widget line(List<Widget> children) => Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: children,
                          );
                          // One line where there's room for it. In a narrow
                          // window the task has its own, and at large text
                          // every field does, so no choice breaks inside a
                          // word (1.0).
                          if (checkRowColumns(context, box.maxWidth)) {
                            return line([
                              Expanded(flex: 4, child: task),
                              const SizedBox(width: Space.sm),
                              ...beside([who, rank, when]),
                            ]);
                          }
                          final each = narrowAt(context, box.maxWidth);
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final f in [
                                task,
                                if (each) ...[who, rank, when],
                              ]) ...[f, const SizedBox(height: Space.sm)],
                              if (each)
                                Align(
                                  alignment: AlignmentDirectional.centerEnd,
                                  child: save,
                                )
                              else
                                line(beside([who, rank, when])),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: Space.xs),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              problem ?? '* Required. A due date puts it on the Calendar of whoever it’s assigned to.',
                              style: textTheme.bodySmall?.copyWith(
                                color: problem == null
                                    ? c.secondary
                                    : c.tone(NoticeTone.error).$1,
                              ),
                            ),
                          ),
                          CardLink(
                            'Add with details',
                            key: const ValueKey('task-add'),
                            onPressed: () => flows.task(context),
                          ),
                        ],
                      ),
                    ],
                  )
                : HelpTextField(
                    helper: 'Type a task and press Enter.',
                    key: const ValueKey('task-quick'),
                    label: 'Add a task',
                    controller: text,
                    focusNode: focus,
                    hintText: 'Example: call the plumber',
                    textInputAction: TextInputAction.done,
                    errorText: problem,
                    onSubmitted: (_) => add(),
                    // Centred on the box, the helper under both (my review,
                    // 1 Dec).
                    beside: [
                      const SizedBox(width: Space.xs),
                      AppIconButton(
                        key: const ValueKey('task-add-now'),
                        icon: Icons.add,
                        tooltip: 'Add',
                        onPressed: add,
                      ),
                      AppIconButton(
                        key: const ValueKey('task-add'),
                        icon: Icons.tune,
                        tooltip: 'Add with details',
                        onPressed: () => flows.task(context),
                      ),
                    ],
                  ),
          );
    final list = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Only over columns: a narrow window's rows have none (1.0).
        if (windows)
          LayoutBuilder(
            builder: (context, box) => checkRowColumns(context, box.maxWidth)
                ? CheckRowHeader(
                    title: 'Task',
                    details: const ['Assigned to', 'Due', 'Priority'],
                    trailing: 'Status',
                    trailingWidth: statusRoom,
                  )
                : const SizedBox.shrink(),
          ),
        if (openTasks.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.md),
            child: Text(
              'Nothing to do. Tasks anyone adds show here.',
              style: textTheme.bodyMedium?.copyWith(color: c.secondary),
            ),
          ),
        for (final (label, tasks) in sections) ...[
          heading(label),
          ListGroup(children: [for (final t in tasks) row(t)]),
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
                        style: textTheme.titleSmall,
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
      caption: openTasks.isEmpty
          ? 'Nothing open'
          : [
              '${openTasks.length} open',
              groups.mine.isEmpty
                  ? 'none assigned to you'
                  : '${groups.mine.length} assigned to you',
            ].join(' · '),
      // Under the title unless there's room beside it (review 1).
      stackBelow: rowBase * 2,
      trailing: MiniSegmented<TaskView>(
        key: const ValueKey('tasks-view'),
        label: 'Group the tasks',
        options: [for (final v in TaskView.values) (v, v.label)],
        selected: view,
        onSelected: (v) =>
            setState(() => GroupTasksTab.views[widget.group.id] = v),
      ),
      child: SwipeChoices<TaskView>(
        choices: TaskView.values,
        selected: view,
        onSelected: (v) =>
            setState(() => GroupTasksTab.views[widget.group.id] = v),
        child: list,
      ),
    );
    // The Groups tour's steps (1.0).
    Widget target(String id, Widget card) => TourTarget(id: id, child: card);
    final tasks = target('group-tasks', card);
    if (!windows) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (adding != null) ...[
            target('group-tasks-add', adding),
            SizedBox(height: Space.cardGapOf(context)),
          ],
          tasks,
        ],
      );
    }
    final week0 = OverviewCard(
      key: const ValueKey('tasks-counts'),
      title: 'This week',
      info: () => showFormulas(
        context,
        title: 'This week',
        lines: [
          countFormula(
            name: 'Late',
            formula: 'Open tasks whose due date is before today',
            worked:
                '${openTasks.where(late).length} of ${openTasks.length} open',
            result: openTasks.where(late).length,
            why: 'A done task never counts as late, even if it was finished after its date.',
          ),
          countFormula(
            name: 'Due this week',
            formula: 'Open tasks due from today to 7 days from now',
            worked:
                '${openTasks.where(soon).length} of ${openTasks.length} open',
            result: openTasks.where(soon).length,
            why: 'Late tasks aren’t counted again here. A task with no date isn’t counted.',
          ),
          countFormula(
            name: 'Yours',
            formula: 'Open tasks assigned to you',
            worked: '${groups.mine.length} of ${openTasks.length} open',
            result: groups.mine.length,
            why: 'A task assigned to more than one person counts for each of them.',
          ),
        ],
      ),
      centered: true,
      child: StatStrip(
        stats: [
          (
            label: 'Late',
            value: '${openTasks.where(late).length}',
            detail: null,
          ),
          (
            label: 'Due this week',
            value: '${openTasks.where(soon).length}',
            detail: null,
          ),
          (label: 'Yours', value: '${groups.mine.length}', detail: null),
        ],
      ),
    );
    final counts = target('group-tasks-week', week0);
    return DashboardGrid(
      key: const ValueKey('group-tasks-grid'),
      cards: [
        if (adding != null)
          (
            target(
              'group-tasks-add',
              OverviewCard(
                key: const ValueKey('tasks-add-card'),
                title: 'Add tasks',
                accent: true,
                middle: true,
                child: adding,
              ),
            ),
            8,
            12,
          ),
        (counts, adding == null ? 12 : 4, 12),
        (tasks, 12, 12),
      ],
      stacked: [
        if (adding != null) target('group-tasks-add', adding),
        counts,
        tasks,
      ],
    );
  }
}
