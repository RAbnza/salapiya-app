import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../design_system/welcome_frame.dart';
import 'onboarding_data.dart';

/// How many steps Create profile has (0.9, 9.5): You, A few questions, Your
/// setup, and Connect to Google when this build can connect.
const setupSteps = 3;

/// "Step 2 of 4".
String setupStep(int step, [int of = setupSteps]) => 'Step $step of $of';

/// Where Your setup's switches can start from (0.9, 9.5): what the answers
/// set, everything, or nothing.
enum StartFrom {
  answers('My answers'),
  everything('Everything'),
  nothing('Nothing');

  const StartFrom(this.label);
  final String label;
}

/// Create profile's second step (0.9, 9.5; it replaced 16.6's presets): a
/// few plain questions, each saying what it's for. Every answer sets its own
/// switches on [StartSetup], the step after, where all of it can still
/// change. An unanswered question leaves its switches where they start.
class StartQuestions extends StatelessWidget {
  const StartQuestions({
    super.key,
    required this.answers,
    required this.onAnswer,
    required this.onBack,
    required this.onContinue,
    this.steps = setupSteps,
  });

  /// How many steps Create profile has on this build.
  final int steps;

  /// What's been answered so far.
  final Map<StartAsk, bool> answers;
  final void Function(StartAsk ask, bool yes) onAnswer;
  final VoidCallback onBack, onContinue;

  static IconData iconOf(StartAsk ask) => switch (ask) {
    StartAsk.debts => Icons.account_balance_outlined,
    StartAsk.cards => Icons.credit_card_outlined,
    StartAsk.reports => Icons.insights_outlined,
    StartAsk.files => Icons.upload_file_outlined,
    StartAsk.tasks => Icons.task_alt,
    StartAsk.groceries => Icons.shopping_cart_outlined,
    StartAsk.meals => Icons.restaurant_outlined,
    StartAsk.learning => Icons.school_outlined,
    StartAsk.career => Icons.work_outline,
  };

  @override
  Widget build(BuildContext context) {
    final card = SurfaceCard(
      key: const ValueKey('setup-questions'),
      child: ListGroup(
        children: [
          for (final ask in StartAsk.values)
            _Ask(
              key: ValueKey('start-ask-${ask.name}'),
              ask: ask,
              icon: iconOf(ask),
              answer: answers[ask],
              onAnswer: (yes) => onAnswer(ask, yes),
            ),
        ],
      ),
    );
    return WelcomeFrame(
      step: setupStep(2, steps),
      title: 'A few questions',
      caption:
          'Your answers set up the next step, where you can still change '
          'anything.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          card,
          SizedBox(height: CompactForm.groupGap(context)),
          _Buttons(
            children: [
              AppButton.tertiary(
                'Back',
                key: const ValueKey('setup-back'),
                onPressed: onBack,
              ),
              AppButton(
                'Continue',
                key: const ValueKey('start-continue'),
                icon: Icons.arrow_forward,
                onPressed: onContinue,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// One question: its icon, the question and what it's for, and Yes · No,
/// which move under the words when the row is narrow.
class _Ask extends StatelessWidget {
  const _Ask({
    super.key,
    required this.ask,
    required this.icon,
    required this.answer,
    required this.onAnswer,
  });
  final StartAsk ask;
  final IconData icon;
  final bool? answer;
  final ValueChanged<bool> onAnswer;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(ask.question, style: text.titleMedium),
        const SizedBox(height: Space.captionGap),
        Text(ask.line, style: text.bodySmall?.copyWith(color: c.secondary)),
      ],
    );
    final answers = Semantics(
      container: true,
      label: ask.question,
      child: Wrap(
        spacing: Space.sm,
        runSpacing: Space.sm,
        children: [
          for (final (yes, label) in const [(true, 'Yes'), (false, 'No')])
            _AnswerChip(
              key: ValueKey('start-${ask.name}-${yes ? 'yes' : 'no'}'),
              label: label,
              selected: answer == yes,
              onPressed: () => onAnswer(yes),
            ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: ListRow.horizontalPadding,
        vertical: Space.md,
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final narrow = narrowAt(context, box.maxWidth, Space.xxxl * 10);
          return Row(
            crossAxisAlignment: narrow
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            children: [
              IconBadge(icon),
              const SizedBox(width: ListRow.leadingGap),
              Expanded(
                child: narrow
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          words,
                          const SizedBox(height: Space.sm),
                          answers,
                        ],
                      )
                    : words,
              ),
              if (!narrow) ...[const SizedBox(width: Space.md), answers],
            ],
          );
        },
      ),
    );
  }
}

/// Yes or No: the chosen one is the accent (`selection`, with a tick), the
/// other plain. Screen readers hear one of a pair, and which is chosen.
class _AnswerChip extends StatelessWidget {
  const _AnswerChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onPressed,
  });
  final String label;
  final bool selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final style = Theme.of(context).textTheme.labelLarge;
    Widget content(bool picked) => Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (picked) ...[
          Icon(Icons.check, size: Space.lg, color: c.onSelection),
          const SizedBox(width: Space.xs),
        ],
        Flexible(
          child: Text(
            label,
            style: style?.copyWith(color: picked ? c.onSelection : c.text),
          ),
        ),
      ],
    );
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: label,
      excludeSemantics: true,
      child: TouchArea(
        onTap: onPressed,
        child: Pressable(
          onTap: onPressed,
          radius: Radii.controlOf(context),
          color: selected ? c.selection : c.surface,
          hoverColor: selected ? c.selection : null,
          border: Border.all(
            color: c.highContrast
                ? c.text
                : selected
                ? c.primary
                : c.divider,
          ),
          child: Container(
            constraints: const BoxConstraints(
              minHeight: Space.pointerTarget,
              minWidth: Space.xxxl + Space.lg,
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: Space.md,
              vertical: Space.xs,
            ),
            // Always as wide as the picked look, check and all, so picking
            // an answer doesn't push the other chip along.
            child: Stack(
              alignment: Alignment.center,
              children: [
                Visibility(
                  visible: false,
                  maintainSize: true,
                  maintainAnimation: true,
                  maintainState: true,
                  child: content(true),
                ),
                content(selected),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Create profile's last step (0.9, 9.5): the switches the answers set, to
/// change before the profile is created, which happens here. There's one
/// for everything Settings › General › What to show can turn on, so all on
/// here is everything. Start from (My answers · Everything · Nothing) puts
/// all of them back to one start.
/// What's on decides which sections and tabs show to begin with; What to
/// show changes it later.
class StartSetup extends StatelessWidget {
  const StartSetup({
    super.key,
    required this.choices,
    this.answered = const StartChoices(),
    required this.onChanged,
    required this.onBack,
    required this.onCreate,
    this.busy = false,
    this.error,
    this.steps = setupSteps,
  });

  /// How many steps Create profile has on this build.
  final int steps;
  final StartChoices choices;

  /// What the answers on step 2 set, for Use my answers.
  final StartChoices answered;
  final ValueChanged<StartChoices> onChanged;
  final VoidCallback onBack, onCreate;
  final bool busy;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    Widget heading(String label, {bool first = false}) => Padding(
      padding: EdgeInsets.only(top: first ? 0 : Space.md, bottom: Space.xxs),
      child: Semantics(
        header: true,
        child: Text(
          label.toUpperCase(),
          semanticsLabel: label,
          style: text.labelSmall?.copyWith(color: c.secondary),
        ),
      ),
    );
    Widget toggle(
      String key,
      String label,
      bool value,
      StartChoices Function(bool on)? change, {
      String? note,
    }) => SwitchRow(
      switchKey: ValueKey('start-$key'),
      label: label,
      note: note,
      value: value,
      onChanged: change == null || busy ? null : (on) => onChanged(change(on)),
    );
    final needsMoney = choices.money ? null : 'Needs Money';
    final ch = choices;
    // Money's own tabs and topics: each needs Money.
    Widget underMoney(
      String key,
      String label,
      bool value,
      StartChoices Function(bool on) change,
    ) => toggle(key, label, value, ch.money ? change : null, note: needsMoney);
    // Which start the switches are on, if any: changing one by hand leaves
    // none chosen, and picking one puts all of them back to it.
    final from = ch == answered
        ? StartFrom.answers
        : ch.allOn
        ? StartFrom.everything
        : ch == StartChoices.none
        ? StartFrom.nothing
        : null;
    final start = MiniSegmented<StartFrom?>(
      key: const ValueKey('start-from'),
      label: 'Start from',
      options: [for (final f in StartFrom.values) (f, f.label)],
      selected: from,
      onSelected: (f) {
        if (busy || f == null) return;
        onChanged(switch (f) {
          StartFrom.answers => answered,
          StartFrom.everything => StartChoices.all,
          StartFrom.nothing => StartChoices.none,
        });
      },
    );
    final card = SurfaceCard(
      key: const ValueKey('setup-switches'),
      child: CompactForm(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            heading('Start from', first: true),
            Align(alignment: AlignmentDirectional.centerStart, child: start),
            const SizedBox(height: Space.md),
            Divider(height: 1, color: c.divider),
            heading('Money'),
            toggle(
              'money',
              'Money',
              ch.money,
              (on) => ch.copyWith(money: on),
              note: 'Accounts and spending',
            ),
            underMoney(
              'planning',
              'Planning',
              ch.planning,
              (on) => ch.copyWith(planning: on),
            ),
            underMoney(
              'reports',
              'Reports',
              ch.reports,
              (on) => ch.copyWith(reports: on),
            ),
            underMoney(
              'import',
              'Import',
              ch.import,
              (on) => ch.copyWith(import: on),
            ),
            underMoney(
              'files',
              'Files',
              ch.files,
              (on) => ch.copyWith(files: on),
            ),
            underMoney(
              'debts',
              'Debts and loans',
              ch.debts,
              (on) => ch.copyWith(debts: on),
            ),
            underMoney(
              'cards',
              'Credit & Installments',
              ch.cards,
              (on) => ch.copyWith(cards: on),
            ),
            heading('Groups'),
            toggle(
              'groups',
              'Bills shared with others',
              ch.groups,
              (on) => ch.copyWith(groups: on),
              note: 'Needs a Google sign-in to share',
            ),
            heading('Life'),
            toggle(
              'tasks',
              'Tasks and calendar',
              ch.tasks,
              (on) => ch.copyWith(tasks: on),
            ),
            toggle(
              'groceries',
              'Groceries',
              ch.groceries,
              (on) => ch.copyWith(groceries: on),
            ),
            toggle(
              'meals',
              'Meals and meal prep',
              ch.meals,
              (on) => ch.copyWith(meals: on),
            ),
            toggle(
              'learning',
              'Learning',
              ch.learning,
              (on) => ch.copyWith(learning: on),
            ),
            toggle('books', 'Books', ch.books, (on) => ch.copyWith(books: on)),
            toggle(
              'career',
              'Career',
              ch.career,
              (on) => ch.copyWith(career: on),
            ),
            const SizedBox(height: Space.sm),
            Text(
              'Life always has its Calendar. Change any of this later in '
              'Settings › General › What to show.',
              style: text.bodySmall?.copyWith(color: c.secondary),
            ),
          ],
        ),
      ),
    );
    return WelcomeFrame(
      step: setupStep(3, steps),
      title: 'Your setup',
      caption:
          'Turned on from your answers in step 2. Change anything before '
          'you start.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          card,
          if (error != null) ...[
            SizedBox(height: CompactForm.fieldGap(context)),
            InlineNotice(error!, tone: NoticeTone.error, live: true),
          ],
          SizedBox(height: CompactForm.groupGap(context)),
          _Buttons(
            children: [
              AppButton.tertiary(
                'Back',
                key: const ValueKey('setup-back'),
                onPressed: busy ? null : onBack,
              ),
              AppButton(
                'Create profile',
                key: const ValueKey('setup-create'),
                icon: Icons.arrow_forward,
                busy: busy,
                onPressed: busy ? null : onCreate,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A step's buttons at the end of its column, the main one last.
class _Buttons extends StatelessWidget {
  const _Buttons({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.end,
    spacing: Space.sm,
    runSpacing: Space.sm,
    children: children,
  );
}
