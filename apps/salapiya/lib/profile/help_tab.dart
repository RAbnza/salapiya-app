import 'package:flutter/material.dart';

import '../app/app_tour.dart' show AppTourScope;
import '../app/release_identity.dart';
import '../app/release_notes_views.dart';
import '../app/update_controller.dart';
import '../app/update_views.dart';
import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import 'help_data.dart';
import 'profile_source.dart';

/// "How do I find the answer to what I'm stuck on?" Every question is on the
/// page, so search works offline and sends nothing anywhere.
class HelpTab extends StatefulWidget {
  const HelpTab({super.key, required this.source, this.onTab, this.onStart});
  final ProfileSource source;

  /// Moves Settings to another of its tabs, for links that stay on the page.
  final ValueChanged<String>? onTab;

  /// Brings Getting started back, for "Show Getting started".
  final VoidCallback? onStart;
  @override
  State<HelpTab> createState() => _HelpTabState();
}

class _HelpTabState extends State<HelpTab> {
  final search = TextEditingController();
  final open = <HelpEntry>{};
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Widget topicCard(HelpTopic topic, List<HelpEntry> entries) => OverviewCard(
    key: ValueKey('help-${topic.title}'),
    title: topic.title,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListGroup(
          children: [
            for (final entry in entries)
              _Question(
                entry: entry,
                open: open.contains(entry),
                onToggle: () => setState(() {
                  if (!open.remove(entry)) open.add(entry);
                }),
                onLink: widget.source.goTo,
                onTab: widget.onTab,
                onStart: widget.onStart,
              ),
          ],
        ),
        const ListEnd(),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final words = search.text.trim();
    final cards = [
      for (final topic in helpTopics)
        if (topic.entries.where((e) => e.matches(words)).toList()
            case final entries when entries.isNotEmpty)
          topicCard(topic, entries),
    ];
    final about = OverviewCard(
      key: const ValueKey('help-about'),
      title: 'About Salapiya',
      trailing: CardLink(
        'Licenses',
        key: const ValueKey('help-licenses'),
        onPressed: () => showLicensePage(
          context: context,
          applicationName: 'Salapiya',
          applicationVersion: salapiyaReleaseVersion,
        ),
      ),
      // The version and its notes (0.9, §15); the demo and tests without a
      // profile have no updater, so no status under them.
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const FactRow('Version', salapiyaReleaseVersion),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: CardLink(
              'What’s new in ${releaseNameOf(salapiyaReleaseVersion)}',
              key: const ValueKey('help-release-notes'),
              onPressed: () => openReleaseNotes(context),
            ),
          ),
          if (UpdateScope.maybeOf(context) case final updates?) ...[
            const SizedBox(height: Space.md),
            UpdateAboutStatus(updates: updates),
          ],
        ],
      ),
    );
    // "Take the tour again" (1.0): first on the page, inside the shell only.
    final tours = AppTourScope.maybeOf(context);
    final desktop = isDesktop(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (tours != null) ...[
          OverviewCard(
            key: const ValueKey('help-tour'),
            title: 'Take the tour again',
            child: Column(
              crossAxisAlignment: desktop
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    'A short look at the sections, New, search, the bell and '
                    'your profile.',
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: CraftTheme.of(context).secondary),
                  ),
                ),
                const SizedBox(height: Space.md),
                AppButton.secondary(
                  'Take the tour',
                  key: const ValueKey('help-take-tour'),
                  icon: Icons.explore_outlined,
                  expand: !desktop,
                  onPressed: () => tours.replay(),
                ),
              ],
            ),
          ),
          SizedBox(height: Space.cardGapOf(context)),
        ],
        CompactForm(
          child: HelpTextField(
            key: const ValueKey('help-search'),
            label: 'Search help',
            hintText: 'Example: backup, card',
            controller: search,
            onChanged: (_) => setState(() {}),
          ),
        ),
        SizedBox(height: Space.cardGapOf(context)),
        if (cards.isEmpty) ...[
          const OverviewCard(
            title: 'Search help',
            child: EmptyState(
              icon: Icons.search_off_outlined,
              title: 'Nothing matches that',
              message: 'Try fewer or different words.',
            ),
          ),
          SizedBox(height: Space.cardGapOf(context)),
        ] else ...[
          DashboardGrid(
            cards: isDesktop(context)
                ? [for (final c in cards) (c, 6, 12)]
                : null,
            stacked: cards,
          ),
          SizedBox(height: Space.cardGapOf(context)),
        ],
        about,
      ],
    );
  }
}

/// A question that opens in place. Its link, if it has one, goes to the screen
/// the answer is about.
class _Question extends StatelessWidget {
  const _Question({
    required this.entry,
    required this.open,
    required this.onToggle,
    required this.onLink,
    required this.onTab,
    required this.onStart,
  });
  final VoidCallback? onStart;
  final HelpEntry entry;
  final bool open;
  final VoidCallback onToggle;
  final ProfileGoTo? onLink;
  final ValueChanged<String>? onTab;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final link = entry.link;
    final go = onLink, toTab = onTab;
    final VoidCallback? follow = switch (link) {
      // No destination: another tab of Settings.
      (destination: null, label: _, tab: final tab?) when toTab != null =>
        () => toTab(tab),
      (destination: final d?, label: final label, tab: final tab)
          when go != null =>
        () {
          if (label == showGettingStarted) onStart?.call();
          go(d, tab);
        },
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          onTap: onToggle,
          button: true,
          expanded: open,
          label: entry.question,
          excludeSemantics: true,
          child: Pressable(
            onTap: onToggle,
            padding: const EdgeInsets.symmetric(
              horizontal: ListRow.horizontalPadding,
              vertical: Space.sm,
            ),
            child: Row(
              children: [
                Expanded(child: Text(entry.question, style: text.bodyMedium)),
                const SizedBox(width: Space.sm),
                Icon(
                  open ? Icons.expand_less : Icons.expand_more,
                  size: ListRow.leadingSize(context),
                  color: c.secondary,
                ),
              ],
            ),
          ),
        ),
        if (open)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              ListRow.horizontalPadding,
              0,
              ListRow.horizontalPadding,
              Space.sm,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.answer,
                  style: text.bodyMedium?.copyWith(color: c.secondary),
                ),
                if (link != null && follow != null)
                  CardLink(link.label, onPressed: follow),
              ],
            ),
          ),
      ],
    );
  }
}
