import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import 'shared_bills_tab.dart' show StandingWords;
import 'shared_data.dart';
import 'shared_header.dart';
import 'shared_people_data.dart' show pairTotals;

/// "Which group do you want to open?" The first thing Shared Expenses shows
/// with two or more active groups, unless the user has a default. Each group
/// says where the user stands in it, so this answers that across all of them.
class SharedGroupChooser extends StatelessWidget {
  const SharedGroupChooser({
    super.key,
    required this.source,
    required this.defaultGroup,
    required this.onOpen,
    required this.onAbout,
    required this.onDefault,
    required this.onCreate,
    required this.onJoin,
  });
  final SharedSource source;
  final String? defaultGroup;
  final ValueChanged<String> onOpen;
  final ValueChanged<SharedGroupRow> onAbout;

  /// Makes a group the default, or clears it with null.
  final ValueChanged<String?> onDefault;
  final VoidCallback onCreate, onJoin;

  @override
  Widget build(BuildContext context) {
    final android = !isDesktop(context);
    final rows = sharedGroupRows(source);
    final current = rows.where((r) => r.current).toList();
    final earlier = rows.where((r) => !r.current).toList();
    // The Groups tour (1.0) opens the first group from here.
    final first = current.firstOrNull?.group.id;
    final cards = [
      for (final r in current)
        _tourCard(
          r.group.id == first,
          () => onOpen(r.group.id),
          _GroupCard(
            key: ValueKey('group-card-${r.group.id}'),
            row: r,
            source: source,
            isDefault: r.group.id == defaultGroup,
            onOpen: () => onOpen(r.group.id),
            onAbout: () => onAbout(r),
            onDefault: () =>
                onDefault(r.group.id == defaultGroup ? null : r.group.id),
          ),
        ),
    ];
    final others = earlier.isEmpty
        ? null
        : TourTarget(
            id: 'groups-earlier',
            child: OverviewCard(
              key: const ValueKey('groups-earlier'),
              title: 'Archived or left',
              caption: 'Their records stay here',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ListGroup(
                    children: [
                      for (final r in earlier)
                        AdaptiveRow(
                          key: ValueKey('group-${r.group.id}'),
                          title: r.group.name,
                          subtitle: detailLine([
                            groupRowLine(r, source),
                            groupFacts(r.group),
                          ]),
                          onTap: () => onOpen(r.group.id),
                        ),
                    ],
                  ),
                  const ListEnd(),
                ],
              ),
            ),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Windows has these in the header. A phone has them as a card of
        // rows on top (picked 24 November), not small links under the
        // groups.
        if (android) ...[
          TourTarget(
            id: 'groups-start',
            child: PlacesCard(
              key: const ValueKey('chooser-places'),
              places: [
                (
                  key: const ValueKey('chooser-create'),
                  icon: Icons.group_add_outlined,
                  title: 'Create a group',
                  line: 'Start one and add people',
                  onTap: onCreate,
                ),
                (
                  key: const ValueKey('chooser-join'),
                  icon: Icons.qr_code_2_outlined,
                  title: 'Join with a code',
                  line: 'From an invitation someone sent you',
                  onTap: onJoin,
                ),
              ],
            ),
          ),
          // A heading sets the groups apart from the rows above them (24
          // November); written in sentence case, shown in capitals.
          Padding(
            padding: EdgeInsets.only(
              top: Space.cardGapOf(context) + Space.sm,
              bottom: Space.sm,
              left: Space.xs,
            ),
            child: Semantics(
              header: true,
              label: 'Your groups',
              excludeSemantics: true,
              child: Text(
                'Your groups'.toUpperCase(),
                key: const ValueKey('chooser-heading'),
                style: Theme.of(context).textTheme.labelSmall
                    ?.copyWith(color: CraftTheme.of(context).secondary),
              ),
            ),
          ),
        ],
        DashboardGrid(
          key: const ValueKey('shared-chooser'),
          cards: android
              ? null
              : [
                  for (final c in cards) (c, 4, 6),
                  ?(others == null ? null : (others, 12, 12)),
                ],
          stacked: [...cards, ?others],
        ),
      ],
    );
  }
}

Widget _tourCard(bool first, VoidCallback onOpen, Widget card) => first
    ? TourTarget(id: 'groups-open', onActivate: onOpen, child: card)
    : card;

class _GroupCard extends StatelessWidget {
  const _GroupCard({
    super.key,
    required this.row,
    required this.source,
    required this.isDefault,
    required this.onOpen,
    required this.onAbout,
    required this.onDefault,
  });
  final SharedGroupRow row;
  final SharedSource source;
  final bool isDefault;
  final VoidCallback onOpen, onAbout, onDefault;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final g = row.group, standing = row.standing;
    final hasAmount =
        standing.kind == StandingKind.owedToYou ||
        standing.kind == StandingKind.youOwe;
    return SurfaceCard(
      onTap: onOpen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              GroupInitial(g.name, picture: source.groupPictures[g.id]),
              const SizedBox(width: Space.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(g.name, style: text.titleSmall),
                    Text(
                      groupFacts(g),
                      style: text.bodySmall?.copyWith(color: c.secondary),
                    ),
                  ],
                ),
              ),
              CardMenu(
                key: ValueKey('group-menu-${g.id}'),
                tooltip: 'More for ${g.name}',
                items: [
                  MenuItemButton(
                    key: ValueKey('group-default-${g.id}'),
                    leadingIcon: Icon(
                      isDefault ? Icons.star : Icons.star_outline,
                    ),
                    onPressed: onDefault,
                    child: Text(
                      isDefault
                          ? 'Stop opening this first'
                          : 'Make this my default',
                    ),
                  ),
                  MenuItemButton(
                    key: ValueKey('group-about-${g.id}'),
                    leadingIcon: const Icon(Icons.info_outline),
                    onPressed: onAbout,
                    child: const Text('About this group'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          MoneyAmount(
            !source.complete || standing.kind == StandingKind.unknown
                ? null
                : hasAmount
                ? source.amount(standing.amount)
                : standing.kind.label,
            kind: standing.kind == StandingKind.owedToYou
                ? MoneyKind.owedToYou
                : hasAmount
                ? MoneyKind.owed
                : MoneyKind.neutral,
            size: MoneySize.tile,
            textAlign: TextAlign.start,
          ),
          if (hasAmount && source.complete) ...[
            const SizedBox(height: Space.xs),
            StandingWords(standing.kind),
          ],
          // The summary's own lines (Simpler groups): what I owe and what
          // I'm owed in this group, which add up to the figure above.
          if (source.complete && g.complete)
            () {
              final t = pairTotals(
                pairsWithMe(g, g.participant(source.actor ?? '')),
              );
              return t.owe == BigInt.zero && t.owed == BigInt.zero
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.only(top: Space.xs),
                      child: Text(
                        'You owe ${source.amount(t.owe)} · owed ${source.amount(t.owed)}',
                        key: ValueKey('group-lines-${g.id}'),
                        style: text.bodySmall?.copyWith(color: c.secondary),
                      ),
                    );
            }(),
          if (row.toConfirm > 0 || isDefault) ...[
            const SizedBox(height: Space.sm),
            Wrap(
              spacing: Space.sm,
              runSpacing: Space.xs,
              children: [
                if (row.toConfirm > 0)
                  StatusPill(
                    '${row.toConfirm} to confirm',
                    icon: Icons.how_to_reg_outlined,
                    tone: PillTone.warning,
                  ),
                if (isDefault)
                  const StatusPill('Default', icon: Icons.star_outline),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
