import 'package:flutter/material.dart';

import '../app/shell_navigation.dart' show tabLabel;
import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../design_system/welcome_frame.dart';
import 'onboarding_data.dart';

/// "What do you want to keep track of?" Create profile's second step, after
/// the name. What's ticked decides which sections and tabs show to begin
/// with; Settings › General › What to show changes it later. Create profile
/// is here, so it's in reach with the keyboard closed.
///
/// Since 16.6's review (my picks): presets as chips over the ticks, which
/// are grouped by section; Money is a tick, and Debts and loans and Credit
/// cards need it.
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
    Widget heading(String label) => Padding(
      padding: const EdgeInsets.only(top: Space.sm, bottom: Space.xxs),
      child: Semantics(
        header: true,
        child: Text(
          label.toUpperCase(),
          semanticsLabel: label,
          style: text.labelSmall?.copyWith(color: c.secondary),
        ),
      ),
    );
    Widget tick(
      String key,
      String label,
      bool value,
      StartChoices Function(bool on)? change, {
      String? note,
    }) => CheckboxListTile(
      key: ValueKey('start-$key'),
      contentPadding: EdgeInsets.zero,
      title: Text(label, style: text.bodyMedium),
      subtitle: note == null
          ? null
          : Text(note, style: text.bodySmall?.copyWith(color: c.secondary)),
      value: value,
      controlAffinity: ListTileControlAffinity.leading,
      onChanged: change == null || busy
          ? null
          : (on) => onChanged(change(on ?? false)),
    );
    final needsMoney = choices.money ? null : 'Needs Money';
    final money = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        heading('Money'),
        tick(
          'money',
          'Money',
          choices.money,
          (on) => choices.copyWith(money: on),
          note: 'Accounts, spending and planning',
        ),
        tick(
          'debts',
          'Debts and loans',
          choices.debts,
          choices.money ? (on) => choices.copyWith(debts: on) : null,
          note: needsMoney,
        ),
        tick(
          'cards',
          'Credit & Installments',
          choices.cards,
          choices.money ? (on) => choices.copyWith(cards: on) : null,
          note: needsMoney,
        ),
      ],
    );
    final rest = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        heading('Groups'),
        tick(
          'groups',
          'Bills shared with others',
          choices.groups,
          (on) => choices.copyWith(groups: on),
        ),
        heading('Life'),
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
      ],
    );
    final preset = choices.preset;
    final presets = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Start with', style: text.labelMedium),
        const SizedBox(height: Space.xs),
        Semantics(
          container: true,
          label: 'Start with',
          child: Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              for (final p in StartPreset.values)
                _PresetChip(
                  key: ValueKey('start-preset-${p.name}'),
                  label: p.label,
                  selected: p == preset,
                  onPressed: busy
                      ? null
                      : () => onChanged(StartChoices.of(p)),
                ),
            ],
          ),
        ),
        const SizedBox(height: Space.xs),
        Text(
          preset?.line ?? 'Custom: your own ticks',
          key: const ValueKey('start-preset-line'),
          style: text.bodySmall?.copyWith(color: c.secondary),
        ),
      ],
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
                presets,
                // Money beside Groups and Life when there's room, as What
                // to show has them.
                LayoutBuilder(
                  builder: (context, box) =>
                      narrowAt(context, box.maxWidth, Space.xxxl * 11)
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [money, rest],
                        )
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: money),
                            const SizedBox(width: Space.xl),
                            Expanded(child: rest),
                          ],
                        ),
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

/// A preset: the chosen one is the accent (`selection`, with a tick), the
/// rest are plain. Screen readers hear one of a group, and which is chosen.
class _PresetChip extends StatelessWidget {
  const _PresetChip({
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
            constraints: const BoxConstraints(minHeight: Space.pointerTarget),
            padding: const EdgeInsets.symmetric(
              horizontal: Space.md,
              vertical: Space.xs,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (selected) ...[
                  Icon(Icons.check, size: Space.lg, color: c.onSelection),
                  const SizedBox(width: Space.xs),
                ],
                Flexible(
                  child: Text(
                    label,
                    style: style?.copyWith(
                      color: selected ? c.onSelection : c.text,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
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
    final ch = choices;
    final life = ch.lifeShown.isNotEmpty;
    final desktop = isDesktop(context);
    // Where a phone opens (R19): the first section that's on.
    final opens = desktop
        ? 'Overview'
        : ch.money
        ? 'Money'
        : ch.groups || !life
        ? 'Groups'
        : 'Life';
    return OverviewCard(
      key: const ValueKey('setup-sample'),
      title: 'What you’ll see',
      fill: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FactRow(
            'Sections',
            [
              if (desktop) 'Overview',
              if (ch.money) ...['Money', 'Debts'],
              'Groups',
              if (life) 'Life',
              'History',
            ].join(' · '),
          ),
          FactRow('Opens on', opens),
          if (ch.money) FactRow('Money', ch.moneyTabs.map(tabLabel).join(' · ')),
          if (life) FactRow('Life', ch.lifeShown.join(' · ')),
          FactRow(
            'New',
            [
              if (ch.money) ...['Log expense', 'Log income', 'Log a transfer'],
              if (ch.debts) 'Log a debt payment',
              if (ch.groups) 'Add shared expense',
              if (ch.tasks) 'Add task',
              if (ch.groceries) 'Add to groceries',
              if (ch.meals) 'Log what you ate',
            ].join(' · '),
          ),
          if (ch.money)
            FactRow(
              'Getting started',
              ch.debts
                  ? 'Add account, log an expense, add what you owe'
                  : 'Add account, log an expense',
            ),
          const SizedBox(height: Space.sm),
          Text(
            [
              if (ch.groups || !ch.money) 'Groups need a Google sign-in.',
              'A section or tab with something in it always shows. The rest '
                  'are in Settings › General › What to show.',
            ].join(' '),
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: c.secondary),
          ),
        ],
      ),
    );
  }
}
