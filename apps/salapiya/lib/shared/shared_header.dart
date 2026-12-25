import 'package:flutter/material.dart';

import '../app/app_tour.dart' show SectionTourButton;
import '../app/overview_dashboard.dart' show overviewLongDate;
import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../profile/picture_data.dart' show ProfilePicture;
import '../profile/picture_view.dart';
import '../prototype/scenarios.dart' show AppDestination;
import 'shared_data.dart';
import 'shared_domain.dart';

/// A group's standing in a line: "You're owed ₱1,250.00", "All square".
String standingLine(SharedStanding s, String Function(BigInt) amount) =>
    switch (s.kind) {
      StandingKind.owedToYou ||
      StandingKind.youOwe => '${s.kind.label} ${amount(s.amount)}',
      _ => s.kind.label,
    };

/// One group in the switcher's words: its standing, or that the user left.
String groupRowLine(SharedGroupRow row, SharedSource source) => row.left
    ? 'You’ve left this group'
    : !source.complete
    ? MoneyAmount.unknown
    : standingLine(row.standing, source.amount);

/// Shared Expenses' header. The group is the page's title, and opens the
/// switcher: the breadcrumb and app bar already name the section. On Windows
/// the actions end the row; on Android it's one 48-tall row with a pill, and
/// the + button has the actions.
class SharedHeader extends StatelessWidget {
  const SharedHeader({
    super.key,
    required this.source,
    required this.group,
    required this.onChoose,
    required this.onCreate,
    required this.onJoin,
    required this.onAll,
    required this.onAbout,
    this.count = 0,
    this.actions = const [],
    this.toConfirm = 0,
    this.onToConfirm,
    this.onPicture,
  });
  final SharedSource source;
  final SharedGroup? group;
  final ValueChanged<String> onChoose;
  final VoidCallback onCreate, onJoin, onAll, onAbout;

  /// Groups to choose from, while no group is open.
  final int count;
  final List<QuickAction> actions;
  final int toConfirm;
  final VoidCallback? onToConfirm;

  /// Changes the group's picture: the main admin's and admins' (review 1).
  final VoidCallback? onPicture;

  @override
  Widget build(BuildContext context) {
    final g = group;
    final date = overviewLongDate(source.today);
    final android = !isDesktop(context);
    // The tour button ends the header row on both platforms (1.0).
    final tour = SectionTourButton.after(context, AppDestination.shared);
    if (g == null) {
      if (android) {
        // No group yet: the row holds only the tour button.
        if (count == 0 && tour.isEmpty) return const SizedBox.shrink();
        return ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Space.target),
          child: Row(
            children: [
              Expanded(
                child: count == 0
                    ? const SizedBox.shrink()
                    : Text(
                        'Choose a group',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
              ),
              ...tour,
            ],
          ),
        );
      }
      final title = PageHeader(
        count == 0 ? 'Groups' : 'Choose a group',
        caption: count == 0
            ? 'As of $date'
            : 'As of $date · $count ${count == 1 ? 'group' : 'groups'}',
      );
      return LayoutBuilder(
        builder: (context, box) => actions.isEmpty
            ? Row(
                children: [
                  Expanded(child: title),
                  ...tour,
                ],
              )
            : box.maxWidth >= DashboardGrid.four
            ? Row(
                children: [
                  Expanded(flex: 2, child: title),
                  const SizedBox(width: Space.lg),
                  Expanded(
                    flex: 3,
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      // Create and join, for the Groups tour (1.0).
                      child: TourTarget(
                        id: 'groups-start',
                        child: QuickActions(
                          key: const ValueKey('shared-quick-actions'),
                          actions: actions,
                          alignment: WrapAlignment.end,
                        ),
                      ),
                    ),
                  ),
                  ...tour,
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: title),
                      ...tour,
                    ],
                  ),
                  const SizedBox(height: Space.md),
                  TourTarget(
                    id: 'groups-start',
                    child: QuickActions(
                      key: const ValueKey('shared-quick-actions'),
                      actions: actions,
                    ),
                  ),
                ],
              ),
      );
    }
    // The Groups tour's steps (1.0): the group on screen and its quick
    // actions.
    final switcher = TourTarget(
      id: 'groups-switcher',
      child: _GroupSwitcher(
        source: source,
        group: g,
        onChoose: onChoose,
        onCreate: onCreate,
        onJoin: onJoin,
        onAll: onAll,
        onAbout: onAbout,
        onPicture: onPicture,
      ),
    );
    if (android) {
      // Centred like the profile sheet, kept compact (my pick, 26 November,
      // over Simpler groups' one row): the group's initial, its name with ⌄
      // (one target that changes group), and its people, so the summary
      // still starts high. What's to confirm is the summary's Needs you line,
      // so there's no pill here. The tour button ends its row, with the
      // same width held at the start so the switcher stays centred (1.0).
      if (tour.isEmpty) return Center(child: switcher);
      return Row(
        children: [
          SizedBox(width: hitTarget(context) + Space.sm),
          Expanded(child: Center(child: switcher)),
          ...tour,
        ],
      );
    }
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        switcher,
        const SizedBox(height: Space.captionGap),
        Text(
          'As of $date · ${groupFacts(g)}',
          style: text.bodyMedium?.copyWith(color: c.secondary),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, box) {
        if (actions.isEmpty) {
          return Row(
            children: [
              Expanded(child: heading),
              ...tour,
            ],
          );
        }
        return box.maxWidth >= DashboardGrid.four
            ? Row(
                children: [
                  Expanded(flex: 2, child: heading),
                  const SizedBox(width: Space.lg),
                  Expanded(
                    flex: 3,
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: TourTarget(
                        id: 'groups-actions',
                        child: QuickActions(
                          key: const ValueKey('shared-quick-actions'),
                          actions: actions,
                          alignment: WrapAlignment.end,
                        ),
                      ),
                    ),
                  ),
                  ...tour,
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: heading),
                      ...tour,
                    ],
                  ),
                  const SizedBox(height: Space.md),
                  TourTarget(
                    id: 'groups-actions',
                    child: QuickActions(
                      key: const ValueKey('shared-quick-actions'),
                      actions: actions,
                    ),
                  ),
                ],
              );
      },
    );
  }
}

/// The group's name, opening a menu on Windows and a sheet on Android.
class _GroupSwitcher extends StatelessWidget {
  const _GroupSwitcher({
    required this.source,
    required this.group,
    required this.onChoose,
    required this.onCreate,
    required this.onJoin,
    required this.onAll,
    required this.onAbout,
    this.onPicture,
  });
  final SharedSource source;
  final SharedGroup group;
  final ValueChanged<String> onChoose;
  final VoidCallback onCreate, onJoin, onAll, onAbout;
  final VoidCallback? onPicture;

  /// A phone's switcher (picked 24 November): the group as a dropdown under
  /// a label, so a long list of groups is one control, then the doors.
  Future<void> sheet(BuildContext context) async {
    final rows = sharedGroupRows(source);
    final chosen = await showAppSheet<String>(
      context,
      title: 'Groups',
      primary: null,
      body: Builder(
        builder: (context) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CompactForm(
              child: OptionPicker<String>(
                key: const ValueKey('switch-group'),
                label: 'Choose a group',
                style: PickerStyle.dropdown,
                // The menu says where I stand in each; not again under it.
                chosenLine: false,
                value: group.id,
                options: [
                  for (final r in rows)
                    PickerOption(
                      value: r.group.id,
                      label: r.group.name,
                      description: [
                        groupRowLine(r, source),
                        if (r.toConfirm > 0) '${r.toConfirm} to confirm',
                      ].join(' · '),
                    ),
                ],
                onChanged: (id) {
                  if (id != group.id) Navigator.pop(context, id);
                },
              ),
            ),
            const SectionRule(),
            ListGroup(
              leading: true,
              children: [
                ListRow(
                  key: const ValueKey('switch-about'),
                  title: 'About this group',
                  leading: Icons.info_outline,
                  onTap: () => Navigator.pop(context, 'about'),
                ),
                ListRow(
                  key: const ValueKey('switch-create'),
                  title: 'Create a group',
                  leading: Icons.add,
                  onTap: () => Navigator.pop(context, 'create'),
                ),
                ListRow(
                  key: const ValueKey('switch-join'),
                  title: 'Join with a code',
                  leading: Icons.vpn_key_outlined,
                  onTap: () => Navigator.pop(context, 'join'),
                ),
                ListRow(
                  key: const ValueKey('switch-all'),
                  title: 'See all groups',
                  leading: Icons.list_alt_outlined,
                  onTap: () => Navigator.pop(context, 'all'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    switch (chosen) {
      case null:
        return;
      case 'create':
        onCreate();
      case 'join':
        onJoin();
      case 'all':
        onAll();
      case 'about':
        onAbout();
      default:
        onChoose(chosen);
    }
  }

  List<Widget> menu(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final rows = sharedGroupRows(source);
    Widget item(SharedGroupRow r) => MenuItemButton(
      key: ValueKey('switch-${r.group.id}'),
      onPressed: () => onChoose(r.group.id),
      // Two lines, so taller than the theme's one-line menu row.
      style: MenuItemButton.styleFrom(
        minimumSize: const Size(0, Space.compactTwoLineRow),
      ),
      trailingIcon: r.toConfirm > 0
          ? StatusPill(
              '${r.toConfirm}',
              icon: Icons.how_to_reg_outlined,
              tone: PillTone.warning,
            )
          : null,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: Space.popoverMaxWidth),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(r.group.name, style: text.titleSmall),
            Text(
              groupRowLine(r, source),
              style: text.bodySmall?.copyWith(color: c.secondary),
            ),
          ],
        ),
      ),
    );
    final earlier = rows.where((r) => !r.current).toList();
    return [
      for (final r in rows.where((r) => r.current)) item(r),
      if (earlier.isNotEmpty) ...[
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.md,
            Space.sm,
            Space.md,
            Space.xs,
          ),
          child: Text(
            'Archived or left',
            style: text.labelMedium?.copyWith(color: c.secondary),
          ),
        ),
        for (final r in earlier) item(r),
      ],
      const Divider(height: 1),
      MenuItemButton(
        key: const ValueKey('switch-about'),
        leadingIcon: const Icon(Icons.info_outline),
        onPressed: onAbout,
        child: const Text('About this group'),
      ),
      MenuItemButton(
        key: const ValueKey('switch-create'),
        leadingIcon: const Icon(Icons.add),
        onPressed: onCreate,
        child: const Text('Create a group'),
      ),
      MenuItemButton(
        key: const ValueKey('switch-join'),
        leadingIcon: const Icon(Icons.vpn_key_outlined),
        onPressed: onJoin,
        child: const Text('Join with a code'),
      ),
      MenuItemButton(
        key: const ValueKey('switch-all'),
        leadingIcon: const Icon(Icons.list_alt_outlined),
        onPressed: onAll,
        child: const Text('See all groups'),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final android = !isDesktop(context);
    Widget name(VoidCallback onTap) => Semantics(
      container: true,
      onTap: onTap,
      button: true,
      label: 'Group: ${group.name}. Change group',
      excludeSemantics: true,
      child: Pressable(
        key: const ValueKey('shared-switcher'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.xxs),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              GroupInitial(
                group.name,
                picture: source.groupPictures[group.id],
                size: android ? Space.navAvatar : Space.xxl,
              ),
              const SizedBox(width: Space.sm),
              Flexible(
                child: Text(
                  group.name,
                  style: android ? text.titleSmall : text.headlineMedium,
                ),
              ),
              const SizedBox(width: Space.xs),
              Icon(Icons.expand_more, size: Space.lg, color: c.secondary),
            ],
          ),
        ),
      ),
    );
    if (android) {
      // The group's picture at 64, like the profile sheet's, and its own
      // button for an admin; the name with ⌄ and the people under it change
      // group (my review, 27 November).
      final picture = source.groupPictures[group.id];
      final size = Space.xxxl + Space.lg;
      final edit = onPicture;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (edit != null)
            EditablePicture(
              key: const ValueKey('shared-group-picture'),
              name: group.name,
              picture: picture,
              size: size,
              label: 'Change the group’s picture',
              onTap: edit,
            )
          else
            GroupInitial(group.name, picture: picture, size: size),
          const SizedBox(height: Space.xs),
          Semantics(
            container: true,
            onTap: () => sheet(context),
            button: true,
            label: 'Group: ${group.name}. Change group',
            excludeSemantics: true,
            child: Pressable(
              key: const ValueKey('shared-switcher'),
              onTap: () => sheet(context),
              padding: const EdgeInsets.symmetric(
                horizontal: Space.sm,
                vertical: Space.xs,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // A long name wraps, centred; nothing is cut at 200% text.
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          group.name,
                          style: text.titleMedium,
                          textAlign: TextAlign.center,
                        ),
                      ),
                      const SizedBox(width: Space.xs),
                      Icon(Icons.expand_more, size: Space.lg, color: c.primary),
                    ],
                  ),
                  Text(
                    '${group.people.length} ${group.people.length == 1 ? 'person' : 'people'}',
                    style: text.bodySmall?.copyWith(color: c.secondary),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }
    return AppMenuAnchor(
      useRootOverlay: true,
      alignmentOffset: const Offset(0, Space.xs),
      menuChildren: menu(context),
      builder: (context, controller, _) => name(
        () => controller.isOpen ? controller.close() : controller.open(),
      ),
    );
  }
}

class GroupInitial extends StatelessWidget {
  const GroupInitial(
    this.name, {
    super.key,
    this.size = Space.navAvatar,
    this.picture,
  });
  final String name;

  /// The group's own picture (Profile picture review 1); null for the
  /// initial.
  final ProfilePicture? picture;

  /// Across; a phone's group header uses a picture's size.
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    if (picture case final p?) {
      return PictureCircle(name: name, picture: p, size: size);
    }
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: c.selection, shape: BoxShape.circle),
        child: Text(
          name.isEmpty ? '?' : name.characters.first.toUpperCase(),
          style:
              (size > Space.navAvatar
                      ? Theme.of(context).textTheme.titleLarge
                      : Theme.of(context).textTheme.labelMedium)
                  ?.copyWith(color: c.onSelection),
        ),
      ),
    );
  }
}
