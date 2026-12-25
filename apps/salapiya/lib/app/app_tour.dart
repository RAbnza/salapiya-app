import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../prototype/scenarios.dart';

/// The app tour (1.0, milestone 2): the frame around the sections, in the
/// words approved on 21 Dec. docs/DESIGN_SYSTEM.md §5 "Guided tour".
const appTourId = 'app';

/// The tour mark that says "Want a quick look around?" was answered.
const tourAskedMark = 'ask';

/// What the app tour points at. The same ids on Windows and Android; a part
/// a platform or width doesn't have is left out.
abstract final class AppTourTargets {
  static const sections = 'app-sections';
  static const goTo = 'app-goto';
  static const bell = 'app-bell';
  static const newButton = 'app-new';
  static const newList = 'app-new-list';
  static const profile = 'app-profile';
  static const hide = 'app-hide';
  static const settings = 'app-settings';
  static const tourButton = 'tour-button';
}

/// Opens again the page a tour started from, once the tour has closed it
/// (a plan's page, for the Plan tour).
typedef TourReopen = void Function(BuildContext context);

/// The shell's tours, for the sections' tour buttons, their first-time
/// offers and Help.
class AppTourScope extends InheritedWidget {
  const AppTourScope({
    super.key,
    required this.startFor,
    this.tabTour,
    this.startTab,
    this.currentTabs,
    required this.replay,
    this.offering,
    this.answerOffer,
    this.shownTabs,
    this.startPlan,
    this.planOfferDue,
    this.planOffered,
    this.answerPlanOffer,
    required super.child,
  });

  /// The tour button on [AppDestination]: the section's own tour (Money,
  /// Debts, the Overview and History since milestone 3; Groups and Life
  /// since milestone 4).
  final void Function(AppDestination section) startFor;

  /// The tab [section]'s tour button can tour on its own now, by its
  /// chapter's name: null before the section's tour has been seen, and
  /// where the tab has no chapter (picked 22 Dec).
  final String? Function(AppDestination section)? tabTour;

  /// [section]'s tour of one tab, [chapter], from where I am.
  final void Function(AppDestination section, String chapter)? startTab;

  /// The tab each section that keeps its own shows, by label (the
  /// Overview's), for its tab's tour and for where a tour ends.
  final Map<AppDestination, String>? currentTabs;

  /// Help's "Take the tour again": closes the pages open, then the app tour.
  final Future<void> Function() replay;

  /// The section showing its first-time offer this visit, if any.
  final AppDestination? offering;

  /// The offer's buttons: true for Show me, false for Not now.
  final void Function(AppDestination section, bool show)? answerOffer;

  /// The tabs a section worked out it shows, by label, for its tour's
  /// words where the shell can't work them out itself (the Overview's).
  /// Written by the section as it builds; read when its tour starts.
  final Map<AppDestination, List<String>>? shownTabs;

  /// The Plan tour (1.0, milestone 4, picked 21 Dec): a plan's page and its
  /// monthly report on the sample, from a plan's tour button, the Plans tab
  /// with no plan, or its first-time offer.
  final void Function([TourReopen? reopen])? startPlan;

  /// Whether the Plan tour's offer shows now: the first time the Plans tab
  /// or a plan opens, until it's answered or I leave Groups.
  final bool Function()? planOfferDue;

  /// The offer showed: its mark is saved, so it isn't offered again.
  final VoidCallback? planOffered;

  /// The offer's buttons: true for Show me, false for Not now.
  final void Function(bool show, [TourReopen? reopen])? answerPlanOffer;

  static AppTourScope? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppTourScope>();

  @override
  bool updateShouldNotify(AppTourScope old) => false;
}

/// The tour button at the end of a section's header row, Windows and phone
/// alike: a compass, "Take a tour". Nothing outside the shell. The first
/// time it tours the whole section; once that's been seen, it opens a menu
/// with this tab's tour and the whole section's (picked 22 Dec).
class SectionTourButton extends StatefulWidget {
  const SectionTourButton({super.key, required this.section});
  final AppDestination section;

  static const label = 'Take a tour';

  /// The button with the gap before it, or nothing outside the shell, for
  /// the end of a row.
  static List<Widget> after(
    BuildContext context,
    AppDestination section, {
    double gap = Space.sm,
  }) => AppTourScope.maybeOf(context) == null
      ? const []
      : [SizedBox(width: gap), SectionTourButton(section: section)];

  /// The menu's second row: "Tour all of Money".
  static String allOf(AppDestination section) =>
      'Tour all of ${section == AppDestination.overview ? 'the Overview' : section.label}';

  @override
  State<SectionTourButton> createState() => _SectionTourButtonState();
}

class _SectionTourButtonState extends State<SectionTourButton> {
  /// The tab the open menu offers, read as it opens.
  String? chapter;

  @override
  Widget build(BuildContext context) {
    final scope = AppTourScope.maybeOf(context);
    if (scope == null) return const SizedBox.shrink();
    final section = widget.section;
    return AppMenuAnchor(
      alignmentOffset: const Offset(0, Space.xs),
      useRootOverlay: true,
      menuChildren: [
        if (chapter case final tab?)
          MenuItemButton(
            key: const ValueKey('tour-menu-tab'),
            leadingIcon: const Icon(Icons.explore_outlined),
            onPressed: () => scope.startTab?.call(section, tab),
            child: Text('Tour this tab: $tab'),
          ),
        MenuItemButton(
          key: const ValueKey('tour-menu-all'),
          leadingIcon: const Icon(Icons.replay),
          onPressed: () => scope.startFor(section),
          child: Text(SectionTourButton.allOf(section)),
        ),
      ],
      builder: (context, controller, _) => TourTarget(
        id: AppTourTargets.tourButton,
        child: AppIconButton(
          key: ValueKey('tour-button-${section.name}'),
          icon: Icons.explore_outlined,
          tooltip: SectionTourButton.label,
          onPressed: () {
            if (controller.isOpen) return controller.close();
            final tab = scope.tabTour?.call(section);
            if (tab == null) return scope.startFor(section);
            setState(() => chapter = tab);
            controller.open();
          },
        ),
      ),
    );
  }
}

/// The Plan tour's button (1.0, milestone 4): a compass among a plan's
/// page actions, and "Tour a sample plan" on the Plans tab with no plan.
/// Nothing outside the shell.
abstract final class PlanTourButton {
  /// What starts the Plan tour, or null outside the shell. [reopen] opens
  /// again the page it's on once the tour ends.
  static VoidCallback? start(BuildContext context, {TourReopen? reopen}) {
    final start = AppTourScope.maybeOf(context)?.startPlan;
    return start == null ? null : () => start(reopen);
  }

  /// The compass for a page's actions, or nothing outside the shell.
  static List<Widget> of(BuildContext context, {TourReopen? reopen}) {
    final start = PlanTourButton.start(context, reopen: reopen);
    return start == null
        ? const []
        : [
            AppIconButton(
              key: const ValueKey('tour-button-plan'),
              icon: Icons.explore_outlined,
              tooltip: SectionTourButton.label,
              onPressed: start,
            ),
          ];
  }
}

/// The Plan tour's first-time offer (1.0, milestone 4): the section offer's
/// notice, on the Plans tab and on a plan's page. Its mark is saved once it
/// shows.
class PlanTourOffer extends StatefulWidget {
  const PlanTourOffer._(this.scope, this.reopen);
  final AppTourScope scope;
  final TourReopen? reopen;

  static const title = 'New to plans?';
  static const body =
      'A tour with a sample plan shows each card and its monthly report.';

  /// The notice, or null when it isn't due. [reopen] as [PlanTourButton].
  static Widget? of(BuildContext context, {TourReopen? reopen}) {
    final scope = AppTourScope.maybeOf(context);
    if (scope == null || !(scope.planOfferDue?.call() ?? false)) return null;
    return PlanTourOffer._(scope, reopen);
  }

  @override
  State<PlanTourOffer> createState() => _PlanTourOfferState();
}

class _PlanTourOfferState extends State<PlanTourOffer> {
  bool answered = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.scope.planOffered?.call();
    });
  }

  void answer(bool show) {
    setState(() => answered = true);
    widget.scope.answerPlanOffer?.call(show, widget.reopen);
  }

  @override
  Widget build(BuildContext context) => answered
      ? const SizedBox.shrink()
      : InlineNotice(
          PlanTourOffer.body,
          key: const ValueKey('tour-offer-plan'),
          title: PlanTourOffer.title,
          action: Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              AppButton(
                'Show me',
                key: const ValueKey('tour-offer-show-plan'),
                onPressed: () => answer(true),
              ),
              AppButton.secondary(
                'Not now',
                key: const ValueKey('tour-offer-not-now-plan'),
                onPressed: () => answer(false),
              ),
            ],
          ),
        );
}

/// A section's first-time offer of its tour (1.0, milestone 3; picked 21
/// Dec): a notice under its tabs, the update notice's shape, with Show me
/// and Not now. Null unless the shell offers it on [section] now.
class SectionTourOffer extends StatelessWidget {
  const SectionTourOffer._(this.section, this.single, this.scope);
  final AppDestination section;
  final bool single;
  final AppTourScope scope;

  /// The notice for [section], or null. [single] is a section with one tab
  /// (an Overview with only Summary), whose words say "what's on it".
  static Widget? of(
    BuildContext context,
    AppDestination section, {
    bool single = false,
  }) {
    final scope = AppTourScope.maybeOf(context);
    if (scope == null ||
        scope.offering != section ||
        scope.answerOffer == null) {
      return null;
    }
    return SectionTourOffer._(section, single, scope);
  }

  static String titleOf(AppDestination section) => switch (section) {
    AppDestination.overview => 'New to the Overview?',
    _ => 'New to ${section.label}?',
  };

  static String bodyOf(AppDestination section, {bool single = false}) =>
      switch (section) {
        AppDestination.history =>
          'A tour with sample records shows how to find what you did.',
        // A one-tab Overview is a groups-only one (milestone 4: it tours
        // the sample too).
        _ when single =>
          'A tour with sample records shows what each card is for.',
        _ => 'A tour with sample records shows what each tab and card is for.',
      };

  @override
  Widget build(BuildContext context) => InlineNotice(
    bodyOf(section, single: single),
    key: ValueKey('tour-offer-${section.name}'),
    title: titleOf(section),
    action: Wrap(
      spacing: Space.sm,
      runSpacing: Space.sm,
      children: [
        AppButton(
          'Show me',
          key: ValueKey('tour-offer-show-${section.name}'),
          onPressed: () => scope.answerOffer!(section, true),
        ),
        AppButton.secondary(
          'Not now',
          key: ValueKey('tour-offer-not-now-${section.name}'),
          onPressed: () => scope.answerOffer!(section, false),
        ),
      ],
    ),
  );
}

/// Step 1's sentence, from the sections on show (What to show, Groups-only).
String sectionsSentence(List<AppDestination> shown, {required bool desktop}) {
  const words = {
    AppDestination.money: ('Money', 'your accounts and spending'),
    AppDestination.debts: ('Debts', 'what you owe and when'),
    AppDestination.shared: ('Groups', 'bills you share'),
    AppDestination.life: ('Life', 'your tasks, dates and lists'),
    AppDestination.history: ('History', 'everything you’ve logged'),
  };
  final parts = [
    for (final (i, d) in shown.where(words.containsKey).indexed)
      '${words[d]!.$1} ${i == 0 ? 'has ' : ''}${words[d]!.$2}',
  ];
  final list = switch (parts.length) {
    0 => '',
    1 => parts.single,
    _ => '${parts.sublist(0, parts.length - 1).join(', ')}, and ${parts.last}',
  };
  const overview = 'Overview sums up where things stand';
  if (!desktop || !shown.contains(AppDestination.overview)) return '$list.';
  // Groups-only reads as one sentence (approved 21 Dec).
  return parts.length <= 2 ? '$overview, $list.' : '$overview. $list.';
}

/// The app tour, 9 steps (one over the 4-to-8 rule, picked 21 Dec).
/// [desktop] picks the Windows words; [sheetProfile] is Android and Windows
/// under 600, where the profile button opens a sheet with Settings and Help
/// in it, so the tour taps through to it. [groupsOnly] is Money, Debts and
/// Life all off.
GuidedTour appTour({
  required bool desktop,
  required bool sheetProfile,
  required List<AppDestination> shown,
  required bool groupsOnly,
}) {
  final where = desktop ? 'screen' : 'section';
  final sections = TourStep(
    target: AppTourTargets.sections,
    title: 'Your sections',
    body: sectionsSentence(shown, desktop: desktop),
  );
  final goTo = desktop
      ? const TourStep(
          target: AppTourTargets.goTo,
          title: 'Go to',
          body:
              'Jump to any section, tab or form, or search what you’ve '
              'logged. Ctrl+K opens it from anywhere.',
        )
      : const TourStep(
          target: AppTourTargets.goTo,
          title: 'Search',
          body:
              'Jump to any section, tab or form, or find something you’ve '
              'logged.',
        );
  const bell = TourStep(
    target: AppTourTargets.bell,
    title: 'Notifications',
    body:
        'What needs you, like a payment to confirm, and what’s coming up in '
        'the next few days.',
  );
  final newStep = TourStep.tapThrough(
    target: AppTourTargets.newButton,
    title: 'New',
    body: groupsOnly
        ? 'Split a bill or add a shared expense, from any $where.'
              '${desktop ? ' Ctrl+N opens it.' : ''}'
        : 'Log an expense or income, or add a debt or a task, from any '
              '$where.${desktop ? ' Ctrl+N opens it.' : ''}',
    action: 'Open New',
    opens: true,
  );
  final inNew = groupsOnly
      ? 'Split a bill, add a shared expense or log a payment between members.'
      : 'Each line opens its form: Log for money you spent, earned or moved, '
            'then this section’s own, like a debt, a budget or a task.';
  final newList = TourStep(
    target: AppTourTargets.newList,
    title: 'What’s in New',
    body:
        '$inNew During the tour they stay closed.'
        '${desktop ? '' : ' The calculator is at the end.'}',
  );
  const profileBody =
      'Your name and picture, connecting to Google, and the devices you use.';
  final profile = sheetProfile
      ? const TourStep.tapThrough(
          target: AppTourTargets.profile,
          title: 'Your profile',
          body: profileBody,
          action: 'Open profile',
          opens: true,
        )
      : const TourStep(
          target: AppTourTargets.profile,
          title: 'Your profile',
          body: profileBody,
        );
  final hide = TourStep(
    target: AppTourTargets.hide,
    title: 'Hide amounts',
    body:
        'Hides every amount, for when someone can see your screen.'
        '${desktop ? ' Ctrl+H turns it on and off.' : ''}',
  );
  final settings = TourStep(
    target: AppTourTargets.settings,
    title: 'Settings and Help',
    body:
        'Settings is how the app looks and behaves'
        '${desktop ? ' on this device' : ''}, and your backups. Help answers '
        'common questions and has this tour.',
  );
  final tourButton = TourStep(
    target: AppTourTargets.tourButton,
    title: 'Take a tour any time',
    body:
        'This button is on every section. ${desktop ? 'Use' : 'Tap'} it '
        'whenever you want a look around.',
  );
  return GuidedTour(
    id: appTourId,
    steps: [
      sections,
      if (desktop) ...[
        goTo,
        bell,
        newStep,
        newList,
      ] else ...[
        newStep,
        newList,
        goTo,
        bell,
      ],
      // The sheet's Settings and Help follow its profile button, so Hide
      // amounts comes first there.
      if (sheetProfile) ...[hide, profile] else ...[profile, hide],
      settings,
      tourButton,
    ],
  );
}

/// "Want a quick look around?", once, right after a new profile opens.
/// True for Show me. Esc, Back and the scrim are Not now.
Future<bool> askForTour(BuildContext context) async {
  final yes = await showAdaptiveModal<bool>(
    context,
    title: 'Want a quick look around?',
    body: const Text('A short tour shows what each part of Salapiya is for.'),
    primary: const ModalAction('Show me', value: true),
    secondary: const ModalAction.cancel(label: 'Not now'),
  );
  return yes == true;
}
