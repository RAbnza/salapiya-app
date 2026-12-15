import 'package:flutter/material.dart';

import '../cue.dart';
import '../theme.dart';
import 'focus_ring.dart';
import 'modals.dart';
import 'motion_patterns.dart';
import 'motion_transitions.dart' show Reveal, revealAnimationStyle;

/// A form's Review step and saved state, moved from `form_presentation.dart`,
/// `editorial.dart` and `workspace.dart` (Chat 16), same look on tokens.
/// Not exported from `kit.dart`: Profile has its own `ReviewRow` model.

/// Transport state is supplied separately from the local-save outcome.
class FormSyncStatus extends StatelessWidget {
  const FormSyncStatus({super.key, required this.state, this.line = false});
  final String? state;

  /// A small line under a saved form's title card (24 November): "Synced",
  /// or the state and what it means when it isn't synced yet.
  final bool line;
  @override
  Widget build(BuildContext context) {
    final status = FormStatus(
      title: switch (state) {
        'pending' => 'Waiting to sync',
        'accepted' => 'Reached the service',
        'reconciled' => 'Synced',
        'review' || 'restored' => 'Needs review',
        _ => 'Sync status unknown',
      },
      message: switch (state) {
        'pending' =>
          'Saved on this device. It syncs when there’s a connection.',
        'accepted' => 'It shows as synced after the next download.',
        'reconciled' => 'Saved on this device and synced.',
        'review' => 'The service didn’t accept this change. It’s kept; check it on Profile › Connection.',
        'restored' => 'This change came back with a restored backup. Check it on Profile › Connection before it’s sent.',
        _ =>
          'Saved on this device. Profile › Connection shows whether it synced.',
      },
      tone: state == 'reconciled' ? NoticeTone.success : NoticeTone.warning,
    );
    return !line
        ? status
        : FormNote(
            state == 'reconciled'
                ? status.title
                : '${status.title}. ${status.message}',
            tone: status.tone,
          );
  }
}

/// A small outcome line with its icon, under a saved form's one title card:
/// what else happened ("Schedule saved", "Synced") without the title's
/// weight (24 November).
class FormNote extends StatelessWidget {
  const FormNote(this.text, {super.key, this.tone = NoticeTone.information});
  final String text;
  final NoticeTone tone;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final (ink, _) = c.tone(tone);
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.xs),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              switch (tone) {
                NoticeTone.success => Icons.check_rounded,
                NoticeTone.error => Icons.error_outline,
                NoticeTone.warning => Icons.pending_actions_outlined,
                _ => Icons.info_outline,
              },
              color: ink,
              size: Space.lg,
            ),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Text(
                text,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: c.text),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A Review step's or saved form's fold: "What changes" or "View details",
/// closed until asked for, so the form's button shows without scrolling
/// (24 November). The same look as a form's More details.
class ReviewFold extends StatefulWidget {
  const ReviewFold({
    super.key,
    required this.title,
    required this.children,
    this.open = false,
    this.onChanged,
  });
  final String title;
  final List<Widget> children;
  final bool open;

  /// Told when it opens or closes, for a caller that shows something else
  /// while it's open.
  final ValueChanged<bool>? onChanged;
  @override
  State<ReviewFold> createState() => _ReviewFoldState();
}

class _ReviewFoldState extends State<ReviewFold> {
  late bool open = widget.open;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    void toggle() {
      setState(() => open = !open);
      widget.onChanged?.call(open);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          onTap: toggle,
          button: true,
          expanded: open,
          label: widget.title,
          excludeSemantics: true,
          child: Pressable(
            key: ValueKey('review-fold-${widget.title}'),
            onTap: toggle,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: hitTarget(context)),
              child: Row(
                children: [
                  Icon(
                    open ? Icons.expand_less : Icons.expand_more,
                    size: Space.lg,
                    color: c.primary,
                  ),
                  const SizedBox(width: Space.xs),
                  Expanded(
                    child: Text(
                      widget.title,
                      style: Theme.of(context).textTheme.labelMedium
                          ?.copyWith(color: c.primary),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        // Disclosure (0.9, §10).
        Reveal(
          open: open,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: widget.children,
          ),
        ),
      ],
    );
  }
}

/// Presentation only: callers supply the authoritative outcome and recovery.
///
/// Saved (0.9): with the success tone, the circle's tick draws itself
/// ([SuccessTick]) and the success cue plays as it lands, once per card.
class FormStatus extends StatelessWidget {
  const FormStatus({
    super.key,
    required this.title,
    required this.message,
    this.tone = NoticeTone.information,
    this.busy = false,
    this.cue,
    this.paidOff = false,
  });
  final String title, message;
  final NoticeTone tone;
  final bool busy;

  /// Debt paid off (0.9, §10): the card is the moment ([PaidOffMoment]),
  /// the tick large and centred with the words under it, and the paid-off
  /// cue as it lands. Success tone only.
  final bool paidOff;

  /// What the success tick plays as it lands: `Cue.saved`, or
  /// `Cue.softDown` for a reversal (0.9, §10).
  final void Function(BuildContext context)? cue;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final (ink, surface) = c.tone(tone);
    if (paidOff && tone == NoticeTone.success && !busy) {
      return Semantics(
        liveRegion: true,
        child: Container(
          key: const ValueKey('form-status-paid-off'),
          margin: const EdgeInsets.only(bottom: Space.lg),
          padding: const EdgeInsets.all(Space.lg),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(Radii.controlOf(context)),
            border: c.highContrast ? Border.all(color: ink) : null,
          ),
          child: PaidOffMoment(
            size: Space.xxxl + Space.lg,
            color: ink,
            dots: c.primary,
            onLanded: () => (cue ?? Cue.paidOff)(context),
            child: Padding(
              padding: const EdgeInsets.only(top: Space.md),
              child: Column(
                children: [
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: text.titleLarge?.copyWith(color: ink),
                  ),
                  const SizedBox(height: Space.xs),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: text.bodyMedium?.copyWith(color: c.text),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.only(bottom: Space.lg),
        padding: const EdgeInsets.all(Space.lg),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(Radii.controlOf(context)),
          border: c.highContrast ? Border.all(color: ink) : null,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: Space.xxl + Space.sm,
              height: Space.xxl + Space.sm,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: ink.withValues(alpha: .10),
                shape: BoxShape.circle,
              ),
              child: busy
                  ? SizedBox.square(
                      dimension: Space.lg + Space.xs,
                      child: CircularProgressIndicator(
                        strokeWidth: Space.xxs,
                        color: ink,
                      ),
                    )
                  : tone == NoticeTone.success
                  ? SuccessTick(
                      key: const ValueKey('form-status-tick'),
                      size: Space.xl + Space.xs,
                      color: ink,
                      onLanded: () => (cue ?? Cue.saved)(context),
                    )
                  : Icon(
                      switch (tone) {
                        NoticeTone.success => Icons.check_rounded,
                        NoticeTone.error => Icons.error_outline,
                        NoticeTone.warning => Icons.pending_actions_outlined,
                        _ => Icons.info_outline,
                      },
                      color: ink,
                      size: Space.xl,
                    ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: text.titleLarge?.copyWith(color: ink)),
                  const SizedBox(height: Space.xs),
                  Text(
                    message,
                    style: text.bodyMedium?.copyWith(color: c.text),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Label and value side by side, stacking before either column gets hard to
/// read: in a narrow column or at large text.
class ReviewRow extends StatelessWidget {
  const ReviewRow(
    this.label,
    this.value, {
    super.key,
    this.detail,
    this.emphasis = false,
    this.compact = false,
  });
  final String label, value;
  final String? detail;
  final bool emphasis;

  /// A Review step's summary row: side by side down to a phone's width,
  /// with less space around it.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: compact ? Space.xs : Space.sm),
      child: LayoutBuilder(
        builder: (context, bounds) {
          final labelWidget = Text(
            label,
            style: text.bodyMedium?.copyWith(color: c.secondary),
          );
          final valueWidget = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value.isEmpty ? 'Not provided' : value,
                style: emphasis ? text.titleLarge : text.titleSmall,
              ),
              if (detail != null) ...[
                const SizedBox(height: Space.xs),
                Text(
                  detail!,
                  style: text.bodySmall?.copyWith(color: c.secondary),
                ),
              ],
            ],
          );
          if (bounds.maxWidth < Space.xxxl * (compact ? 5 : 10) ||
              MediaQuery.textScalerOf(context).scale(1) > 1.5) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                labelWidget,
                const SizedBox(height: Space.xs),
                valueWidget,
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 2, child: labelWidget),
              const SizedBox(width: Space.lg),
              Expanded(flex: 3, child: valueWidget),
            ],
          );
        },
      ),
    );
  }
}

/// A Review step's group heading. With [spaced], it keeps a group's gap from
/// the rows above it (§4: 24, with the row's own `Space.sm`); after a divider
/// the divider is the gap.
class SectionHeading extends StatelessWidget {
  const SectionHeading(this.title, {super.key, this.spaced = true});
  final String title;
  final bool spaced;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: spaced ? Space.lg : 0, bottom: Space.md),
    child: Semantics(
      header: true,
      child: Text(title, style: Theme.of(context).textTheme.titleLarge),
    ),
  );
}

/// Exact detail behind a quiet disclosure.
class FormEvidence extends StatelessWidget {
  const FormEvidence({
    super.key,
    required this.children,
    this.title = 'View details',
  });
  final List<Widget> children;
  final String title;
  @override
  Widget build(BuildContext context) => ExpansionTile(
    key: PageStorageKey('form-evidence-$title'),
    // Disclosure (0.9, §10).
    expansionAnimationStyle: revealAnimationStyle(context),
    tilePadding: EdgeInsets.zero,
    childrenPadding: const EdgeInsets.only(bottom: Space.lg),
    shape: const Border(),
    collapsedShape: const Border(),
    leading: Icon(
      Icons.receipt_long_outlined,
      size: Space.compactIcon,
      color: CraftTheme.of(context).secondary,
    ),
    title: Text(title, style: Theme.of(context).textTheme.bodyMedium),
    children: [
      for (final (index, child) in children.indexed)
        Padding(
          key: PageStorageKey('evidence-item-$index'),
          padding: const EdgeInsets.only(bottom: Space.sm),
          child: Align(alignment: Alignment.centerLeft, child: child),
        ),
    ],
  );
}

/// The rules' own notes, one per line.
class ReviewNotes extends StatelessWidget {
  const ReviewNotes(this.notes, {super.key});
  final Iterable<String> notes;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final note in notes)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.sm),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline,
                size: Space.compactIcon,
                color: CraftTheme.of(context).secondary,
              ),
              const SizedBox(width: Space.sm),
              Expanded(child: Text(note)),
            ],
          ),
        ),
    ],
  );
}

/// Routes wait for protected draft writes before leaving; failed writes keep
/// the form open. A form without draft storage requires explicit discard.
/// The question is a kit confirmation (§5): Keep editing and one main
/// action. A draft is discarded from Saved drafts, not here (Chat 17).
class FormExitGuard extends StatefulWidget {
  const FormExitGuard({
    super.key,
    required this.child,
    required this.dirty,
    required this.busy,
    this.keepDraft,
  });
  final Widget child;
  final bool dirty, busy;
  final Future<void> Function()? keepDraft;
  @override
  State<FormExitGuard> createState() => _FormExitGuardState();
}

class _FormExitGuardState extends State<FormExitGuard> {
  bool leaving = false, allowed = false;
  Future<void> leave() async {
    if (leaving || widget.busy) return;
    leaving = true;
    try {
      final draft = widget.keepDraft != null;
      // Without a draft, leaving loses the form, so it's the destructive
      // button and focus starts on Keep editing.
      final leave = await showAppDialog<bool>(
        context,
        title: draft ? 'Keep this draft for later?' : 'Discard your changes?',
        body: Text(
          draft
              ? 'Your unfinished form stays encrypted on this device. Nothing is logged until you save it.'
              : 'Leaving discards this unfinished form. Nothing was saved.',
        ),
        primary: ModalAction(
          draft ? 'Keep draft & close' : 'Discard changes',
          value: true,
          destructive: !draft,
        ),
        secondary: const ModalAction.cancel(label: 'Keep editing'),
      );
      if (leave != true) return;
      await widget.keepDraft?.call();
      if (!mounted) return;
      setState(() => allowed = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).pop();
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Your draft could not be saved. Keep this form open and check storage.',
            ),
          ),
        );
      }
    } finally {
      leaving = false;
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !widget.busy && (allowed || !widget.dirty),
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) leave();
    },
    child: widget.child,
  );
}
