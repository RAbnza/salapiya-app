import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../features/finance/application/financial_controller.dart';
import '../features/finance/contracts/financial_models.dart';
import '../finance/money_editor.dart';
import '../local/local_finance_controller.dart';
import 'demo_routes.dart';

/// Why Add account opened, when logging something needed an account first.
const firstAccountLead =
    'First, where does your money sit? A wallet or a bank account. You only '
    'do this once per account.';

/// The same, for a transfer with only one account to move money between.
const secondAccountLead =
    'A transfer is between two of your accounts. Add the other one.';

/// Where Getting started stands, from counts the Overview already reads.
class GettingStarted {
  const GettingStarted({
    required this.saved,
    required this.skipped,
    required this.complete,
    required this.account,
    required this.expense,
    required this.debt,
    required this.debtStep,
  });

  /// The saved state: `open`, `dismissed`, `done`, or null on a profile
  /// from before Getting started.
  final String? saved;

  /// "Add what you owe" was skipped.
  final bool skipped;

  /// The first download has finished, so the counts mean something.
  final bool complete;

  /// An active account, an expense and a debt exist.
  final bool account, expense, debt;

  /// "Add what you owe" is one of the steps: Debts and loans was chosen.
  final bool debtStep;

  /// Every step is ticked or skipped.
  bool get finished => account && expense && (!debtStep || debt || skipped);

  /// The card shows while there's no account, whoever the profile is, and
  /// after that only on a profile that started with it, until it's finished
  /// or dismissed.
  bool get shows =>
      complete &&
      saved != 'dismissed' &&
      saved != 'done' &&
      (!account || (saved == 'open' && !finished));

  /// The steps in order: what to do, the line under it, its button and
  /// whether it's done.
  List<({String title, String detail, String action, bool done})> get steps => [
    (
      title: 'Say where your money is',
      detail: 'A wallet or a bank account.',
      action: 'Add account',
      done: account,
    ),
    (
      title: 'Log something you spent',
      detail: 'Lunch, fare, anything from today.',
      action: 'Log expense',
      done: expense,
    ),
    if (debtStep)
      (
        title: 'Add what you owe',
        detail: 'A loan or an installment, if you have one.',
        action: 'Add a debt',
        done: debt || skipped,
      ),
  ];
}

/// Getting started (§2 Overview dashboard): a few small steps, the next one
/// with its button. Done steps get a tick.
class GettingStartedCard extends StatelessWidget {
  const GettingStartedCard({
    super.key,
    required this.state,
    required this.onStep,
    required this.onSkip,
    required this.onDismiss,
  });
  final GettingStarted state;

  /// Opens a step's form, by its button's label.
  final ValueChanged<String> onStep;
  final VoidCallback onSkip, onDismiss;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final steps = state.steps;
    final next = steps.indexWhere((s) => !s.done);
    final words = switch (steps.length) {
      2 => 'Two small steps.',
      _ => 'Three small steps.',
    };
    return OverviewCard(
      title: 'Getting started',
      caption: words,
      accent: true,
      corner: CardMenu(
        key: const ValueKey('start-menu'),
        tooltip: 'Getting started options',
        items: [
          MenuItemButton(
            key: const ValueKey('start-dismiss'),
            onPressed: onDismiss,
            child: const Text('Dismiss'),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, step) in steps.indexed) ...[
            if (i > 0) const SizedBox(height: Space.md),
            Semantics(
              container: true,
              label:
                  'Step ${i + 1} of ${steps.length}, '
                  '${step.done ? 'done' : 'to do'}: ${step.title}',
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(
                    child: SizedBox.square(
                      dimension: Space.xl,
                      child: step.done
                          ? Icon(
                              Icons.check_circle,
                              key: ValueKey('start-done-${step.action}'),
                              size: Space.xl,
                              color: c.tone(NoticeTone.success).$1,
                            )
                          : DecoratedBox(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: i == next ? c.primary : c.divider,
                                ),
                              ),
                              child: Center(
                                child: Text(
                                  '${i + 1}',
                                  style: text.labelMedium?.copyWith(
                                    color: i == next ? c.primary : c.secondary,
                                  ),
                                ),
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ExcludeSemantics(
                          child: Text(
                            step.title,
                            style: text.titleSmall?.copyWith(
                              color: step.done ? c.secondary : c.text,
                            ),
                          ),
                        ),
                        // Only the next step says more and has its button.
                        if (i == next) ...[
                          const SizedBox(height: Space.xxs),
                          Text(
                            step.detail,
                            style: text.bodySmall?.copyWith(color: c.secondary),
                          ),
                          const SizedBox(height: Space.sm),
                          Wrap(
                            spacing: Space.sm,
                            runSpacing: Space.xs,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              AppButton(
                                step.action,
                                key: ValueKey('start-${step.action}'),
                                onPressed: () => onStep(step.action),
                              ),
                              if (step.action == 'Add a debt')
                                AppButton.tertiary(
                                  'Skip',
                                  key: const ValueKey('start-skip'),
                                  onPressed: onSkip,
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// What you chose, beside Getting started on a wide window: what the
/// profile keeps track of, and where to change it.
class WhatYouChoseCard extends StatelessWidget {
  const WhatYouChoseCard({super.key, required this.chosen, this.onChange});

  /// Each topic and whether it's on.
  final List<(String, bool)> chosen;
  final VoidCallback? onChange;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    return OverviewCard(
      title: 'What you chose',
      trailing: onChange == null
          ? null
          : CardLink(
              'Change',
              key: const ValueKey('start-change'),
              onPressed: onChange!,
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (label, on) in chosen)
            Semantics(
              label: '$label: ${on ? 'on' : 'off'}',
              excludeSemantics: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.xs),
                child: Row(
                  children: [
                    Icon(
                      on ? Icons.check : Icons.remove,
                      size: Space.lg,
                      color: on ? c.primary : c.secondary,
                    ),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: Text(
                        label,
                        style: text.bodyMedium?.copyWith(
                          color: on ? c.text : c.secondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Runs [then] once the profile has [count] active accounts. With fewer, Add
/// account opens first, saying why, and [then] follows its save, so a form
/// never opens on an account list with nothing in it. Leaving Add account
/// leaves the whole thing.
///
/// It steps aside where it can't know: the demo, whose forms are its own,
/// and an unfinished first download ([complete] false), where "no accounts"
/// may only mean "not here yet".
Future<void> needAccount(
  BuildContext context,
  FinancialController finance,
  VoidCallback then, {
  bool complete = true,
  int count = 1,
}) async {
  if (finance is! LocalFinancialController || !complete) return then();
  for (var have = finance.activeAccounts.length; have < count; have++) {
    final editor = MoneyEditor(
      controller: finance,
      action: FinancialAction.account,
      lead: have == 0 ? firstAccountLead : secondAccountLead,
      closeOnSave: true,
    );
    final added = await openDemoPage<String>(
      context,
      editor,
      'finance/account',
      title: editor.title,
    );
    if (added == null || !context.mounted) return;
  }
  then();
}
