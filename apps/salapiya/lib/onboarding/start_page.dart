import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../design_system/welcome_frame.dart';
import 'onboarding_data.dart';

/// "What do you want to keep track of?" Create profile's second step, after
/// the name. What's ticked decides which tabs show to begin with; Settings ›
/// General › What to show changes it later. Create profile is here, so it's
/// in reach with the keyboard closed.
class StartQuestion extends StatelessWidget {
  const StartQuestion({
    super.key,
    required this.choices,
    required this.onChanged,
    required this.onBack,
    required this.onCreate,
    this.busy = false,
    this.error,
  });
  final StartChoices choices;
  final ValueChanged<StartChoices> onChanged;
  final VoidCallback onBack, onCreate;
  final bool busy;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    Widget tick(
      String key,
      String label,
      bool value,
      StartChoices Function(bool on)? change,
    ) => CheckboxListTile(
      key: ValueKey('start-$key'),
      contentPadding: EdgeInsets.zero,
      title: Text(label, style: text.bodyMedium),
      subtitle: change == null
          ? Text(
              'Always on',
              style: text.bodySmall?.copyWith(color: c.secondary),
            )
          : null,
      value: value,
      controlAffinity: ListTileControlAffinity.leading,
      onChanged: change == null || busy
          ? null
          : (on) => onChanged(change(on ?? false)),
    );
    final buttons = Wrap(
      alignment: WrapAlignment.end,
      spacing: Space.sm,
      runSpacing: Space.sm,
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
    );
    final question = OverviewCard(
      key: const ValueKey('setup-question'),
      title: 'Keep track of',
      fill: true,
      child: CompactForm(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                tick('everyday', 'Everyday spending', true, null),
                tick(
                  'debts',
                  'Debts and loans',
                  choices.debts,
                  (on) => choices.copyWith(debts: on),
                ),
                tick(
                  'cards',
                  'Credit cards',
                  choices.cards,
                  (on) => choices.copyWith(cards: on),
                ),
                tick(
                  'groups',
                  'Bills shared with others',
                  choices.groups,
                  (on) => choices.copyWith(groups: on),
                ),
                tick(
                  'tasks',
                  'Tasks and calendar',
                  choices.tasks,
                  (on) => choices.copyWith(tasks: on),
                ),
                tick(
                  'groceries',
                  'Groceries',
                  choices.groceries,
                  (on) => choices.copyWith(groceries: on),
                ),
                tick(
                  'meals',
                  'Meals and meal prep',
                  choices.meals,
                  (on) => choices.copyWith(meals: on),
                ),
                if (error != null) ...[
                  SizedBox(height: CompactForm.fieldGap(context)),
                  InlineNotice(error!, tone: NoticeTone.error, live: true),
                ],
              ],
            ),
            Padding(
              padding: EdgeInsets.only(top: CompactForm.groupGap(context)),
              child: buttons,
            ),
          ],
        ),
      ),
    );
    return WelcomeFrame(
      title: 'What do you want to keep track of?',
      caption: 'You can change this any time in Settings.',
      aside: _Sample(choices: choices),
      child: question,
    );
  }
}

/// What you'll see, beside the question on a wide window: what the ticks
/// turn on, as they change.
class _Sample extends StatelessWidget {
  const _Sample({required this.choices});
  final StartChoices choices;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    return OverviewCard(
      key: const ValueKey('setup-sample'),
      title: 'What you’ll see',
      fill: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FactRow('Money', choices.moneyTabs.join(' · ')),
          FactRow('Life', choices.lifeShown.join(' · ')),
          FactRow(
            'New',
            [
              'Log expense',
              'Log income',
              'Log a transfer',
              if (choices.debts) 'Log a debt payment',
              if (choices.groups) 'Add shared expense',
              if (choices.tasks) 'Add task',
              if (choices.groceries) 'Add to groceries',
              if (choices.meals) 'Log what you ate',
            ].join(' · '),
          ),
          FactRow(
            'Getting started',
            choices.debts
                ? 'Add account, log an expense, add what you owe'
                : 'Add account, log an expense',
          ),
          const SizedBox(height: Space.sm),
          Text(
            'A tab with something in it always shows. The rest are in '
            'Settings › General › What to show.',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: c.secondary),
          ),
        ],
      ),
    );
  }
}
