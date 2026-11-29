import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../finance/debt_cards.dart' show civilDay;
import '../profile/picture_view.dart';
import 'join_codes.dart' show OpenCode, PlaceClaim;
import 'shared_cards.dart';
import 'shared_data.dart';
import 'shared_domain.dart';
import 'shared_people_data.dart';
import 'shared_person_pages.dart' show memberPill;

/// "Who's in this group, and what can each of them do?" Only what the server
/// allows the user now is offered, and nothing here moves money.
class SharedPeopleTab extends StatelessWidget {
  const SharedPeopleTab({
    super.key,
    required this.source,
    required this.group,
    required this.onPerson,
    required this.onAdd,
    required this.onInvite,
    required this.onRevoke,
    required this.onTask,
  });
  final SharedSource source;
  final SharedGroup group;
  final ValueChanged<String> onPerson;
  final VoidCallback onAdd, onInvite;
  final ValueChanged<OpenInvitation> onRevoke;
  final ValueChanged<SharedTask> onTask;

  @override
  Widget build(BuildContext context) {
    final android = !isDesktop(context);
    final g = group;
    final me = g.participant(source.actor ?? '');
    final choices = groupChoices(g, me);
    final everyone = PeopleCard(
      source: source,
      group: g,
      me: me,
      choices: choices,
      onPerson: onPerson,
      onAdd: onAdd,
      onInvite: onInvite,
    );
    final roles = RolesCard(members: sharedMembers(g, me));
    final invitations = choices.addPeople
        ? InvitationsCard(
            rows: openInvitations(g, source.intents, source.today),
            onInvite: onInvite,
            onRevoke: onRevoke,
          )
        : null;
    final tasks = source.complete
        ? sharedTasks(source, g, scope: SharedTaskScope.people)
        : const <SharedTask>[];
    final work = tasks.isEmpty
        ? null
        : SharedTasksCard(
            tasks: tasks,
            onOpen: onTask,
            title: 'Waiting or refused',
          );
    return DashboardGrid(
      key: const ValueKey('shared-people-grid'),
      cards: android
          ? null
          : [
              (everyone, 8, 12),
              (roles, 4, 12),
              ?(invitations == null
                  ? null
                  : (invitations, work == null ? 12 : 7, 12)),
              ?(work == null ? null : (work, invitations == null ? 12 : 5, 12)),
            ],
      stacked: [?work, everyone, roles, ?invitations],
    );
  }
}

class PeopleCard extends StatelessWidget {
  const PeopleCard({
    super.key,
    required this.source,
    required this.group,
    required this.me,
    required this.choices,
    required this.onPerson,
    required this.onAdd,
    required this.onInvite,
  });
  final SharedSource source;
  final SharedGroup group;
  final String? me;
  final GroupChoices choices;
  final ValueChanged<String> onPerson;
  final VoidCallback onAdd, onInvite;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final g = group, amount = source.amount;
    final whole = source.complete && g.complete;
    final positions = whole ? guarded(g.positions) : null;
    final members = sharedMembers(g, me);
    String? stands(SharedMember m) {
      final p = positions?[m.person];
      return p == null ? null : standsWords(m.person, p, me, amount);
    }

    String name(SharedMember m) => m.person == me ? '${m.name} (you)' : m.name;
    // What they share with the group, or their initial (0.8; picked 26
    // November).
    Widget picture(SharedMember m) =>
        PictureCircle(name: m.name, picture: source.pictureOf(g, m.person));
    String details(SharedMember m) => detailLine([
      if (m.left != null)
        'Left ${civilDay(m.left!)}'
      else if (m.joined != null)
        'Joined ${civilDay(m.joined!)}',
      if (m.joined == null && m.left == null) 'Added by an admin',
    ]);
    return OverviewCard(
      key: const ValueKey('people-everyone'),
      title: 'Everyone in this group',
      caption: '${members.length} ${members.length == 1 ? 'person' : 'people'}',
      stackBelow: periodBase + rowBase,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTable(
            key: const ValueKey('people-table'),
            columns: const [
              (label: 'Person', flex: 3, width: null),
              (label: 'Role', flex: 2, width: null),
            ],
            moneyColumns: const ['Where they stand'],
            rows: [
              for (final m in members)
                AppTableRow(
                  id: m.person,
                  money: [stands(m)],
                  spoken: [
                    name(m),
                    !m.active && m.role != MemberRole.deleted
                        ? 'Left'
                        : m.role.label,
                    details(m),
                    stands(m) ?? MoneyAmount.unknown,
                  ].join(', '),
                  onTap: () => onPerson(m.person),
                  cells: [
                    Row(
                      children: [
                        picture(m),
                        const SizedBox(width: Space.sm),
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(name(m), style: text.titleSmall),
                              Text(
                                details(m),
                                style: text.bodySmall?.copyWith(
                                  color: c.secondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: memberPill(m),
                    ),
                  ],
                  narrow: AdaptiveRow(
                    key: ValueKey('person-${m.person}'),
                    avatar: picture(m),
                    title: name(m),
                    // "Left 19 Sep 2026" already says it.
                    subtitle: detailLine([
                      if (m.active || m.role == MemberRole.deleted)
                        m.role.label,
                      details(m),
                    ]),
                    trailing: MoneyAmount(stands(m)),
                    // Three lines on a phone (16.5 review).
                    amountBelow: true,
                    onTap: () => onPerson(m.person),
                  ),
                ),
            ],
          ),
          const ListEnd(key: ValueKey('people-end')),
        ],
      ),
    );
  }
}

/// What each kind of person can do, for the kinds in this group.
class RolesCard extends StatelessWidget {
  const RolesCard({super.key, required this.members});
  final List<SharedMember> members;

  @override
  Widget build(BuildContext context) {
    final seen = <String, String>{};
    for (final m in members) {
      final label = !m.active && m.role != MemberRole.deleted
          ? 'Left'
          : m.role.label;
      seen[label] ??= m.can;
    }
    return OverviewCard(
      key: const ValueKey('people-roles'),
      title: 'What each can do',
      caption: 'Nobody can see anyone’s accounts',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final e in seen.entries) FactRow(e.key, e.value),
          const ListEnd(key: ValueKey('people-roles-end')),
        ],
      ),
    );
  }
}

/// Invite someone (16.6, R18): the group's open codes, each with who made
/// it, when it ends and who joined with it, and Turn off. On Windows it also
/// makes one ([onMake]) and offers an email invitation instead; a phone has
/// Invite someone as a card-sized button above it.
class InviteCodesCard extends StatelessWidget {
  const InviteCodesCard({
    super.key,
    required this.group,
    required this.codes,
    required this.today,
    this.onMake,
    this.onEmail,
    this.onTurnOff,
  });
  final SharedGroup group;
  final List<OpenCode> codes;
  final String today;
  final VoidCallback? onMake, onEmail;
  final ValueChanged<OpenCode>? onTurnOff;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final g = group;
    String ends(OpenCode c) {
      final day = civilDayOf(c.ends.toIso8601String());
      return day == null ? '' : 'Ends ${civilDay(day)}';
    }

    String joined(OpenCode c) => c.joined.isEmpty
        ? 'Nobody joined yet'
        : c.joined.length == 1
        ? '${g.personName(c.joined.single)} joined'
        : '${c.joined.length} joined';
    final buttons = Wrap(
      spacing: Space.sm,
      runSpacing: Space.sm,
      children: [
        if (onMake != null)
          AppButton(
            'Make invite code',
            key: const ValueKey('people-make-code'),
            icon: Icons.link,
            onPressed: onMake,
          ),
        if (onEmail != null)
          AppButton.tertiary(
            'Invite by email instead',
            key: const ValueKey('people-invite-email'),
            onPressed: onEmail,
          ),
      ],
    );
    return OverviewCard(
      key: const ValueKey('people-codes'),
      title: onMake == null ? 'Open invite codes' : 'Invite someone',
      caption: 'Anyone signed in with a code joins at once, for 7 days',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (codes.isEmpty)
            Text(
              'Make a code, then send it or its link. Admins can remove anyone who joins, as always.',
              style: text.bodyMedium,
            )
          else
            ListGroup(
              leading: true,
              children: [
                for (final c in codes)
                  AdaptiveRow(
                    key: ValueKey('code-${c.id}'),
                    leading: Icons.link,
                    title: c.forPerson == null
                        ? 'Code from ${g.personName(c.by)}'
                        : 'Code for ${g.personName(c.forPerson!)}, from ${g.personName(c.by)}',
                    subtitle: detailLine([ends(c), joined(c)]),
                    trailing: onTurnOff == null
                        ? null
                        : CardLink(
                            'Turn off',
                            key: ValueKey('code-off-${c.id}'),
                            chevron: false,
                            destructive: true,
                            onPressed: () => onTurnOff!(c),
                          ),
                  ),
              ],
            ),
          if (onMake != null || onEmail != null) ...[
            const SizedBox(height: Space.md),
            buttons,
          ],
          const ListEnd(key: ValueKey('people-codes-end')),
        ],
      ),
    );
  }
}

/// Took a place (16.6 review, my picks): places taken with a code for one
/// person that no admin has answered, each with the name they typed, their
/// Google email (asked of the server, for admins only) and when Undo ends,
/// with That's them and Undo.
class TookPlaceCard extends StatefulWidget {
  const TookPlaceCard({
    super.key,
    required this.source,
    required this.group,
    required this.claims,
    required this.onOk,
    required this.onUndo,
  });
  final SharedSource source;
  final SharedGroup group;
  final List<PlaceClaim> claims;
  final ValueChanged<PlaceClaim> onOk, onUndo;

  @override
  State<TookPlaceCard> createState() => _TookPlaceCardState();
}

class _TookPlaceCardState extends State<TookPlaceCard> {
  Map<String, String> emails = {};
  bool asked = false, failed = false;
  String _ids = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(TookPlaceCard old) {
    super.didUpdateWidget(old);
    _load();
  }

  Future<void> _load() async {
    final ids = [for (final c in widget.claims) c.id].join(',');
    if (ids == _ids && (asked || !widget.source.online)) return;
    _ids = ids;
    if (!widget.source.online) return;
    asked = true;
    try {
      final rows = await widget.source.writer.placeClaims(widget.group.id);
      if (!mounted) return;
      setState(() {
        failed = false;
        emails = {
          for (final r in rows)
            if (r['claim'] case final String id)
              if (r['email'] case final String email) id: email,
        };
      });
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final g = widget.group;
    String email(PlaceClaim claim) =>
        emails[claim.id] ??
        (!widget.source.online
            ? 'Connect to see their Google email'
            : failed
            ? 'Couldn’t get their Google email'
            : 'Getting their Google email');
    String until(PlaceClaim claim) {
      final day = civilDayOf(claim.until.toIso8601String());
      return day == null ? '' : 'Undo until ${civilDay(day)}';
    }

    return OverviewCard(
      key: const ValueKey('people-took-place'),
      title: 'Took a place',
      caption: 'Check it’s them. You can undo it for 7 days.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, claim) in widget.claims.indexed) ...[
            if (i > 0) const Divider(height: Space.lg),
            Text(
              '${claim.name.isEmpty ? 'Someone' : claim.name} took ${g.personName(claim.person)}’s place',
              key: ValueKey('took-${claim.id}'),
              style: text.titleSmall,
            ),
            const SizedBox(height: Space.xxs),
            Text(
              detailLine([email(claim), until(claim)]),
              style: text.bodySmall?.copyWith(color: c.secondary),
            ),
            const SizedBox(height: Space.sm),
            Wrap(
              spacing: Space.sm,
              runSpacing: Space.sm,
              children: [
                AppButton.secondary(
                  'That’s them',
                  key: ValueKey('took-ok-${claim.id}'),
                  icon: Icons.check,
                  onPressed: () => widget.onOk(claim),
                ),
                AppButton.destructive(
                  'Undo',
                  key: ValueKey('took-undo-${claim.id}'),
                  icon: Icons.undo,
                  onPressed: () => widget.onUndo(claim),
                ),
              ],
            ),
          ],
          const ListEnd(key: ValueKey('people-took-place-end')),
        ],
      ),
    );
  }
}

/// Invitations that may still be open.
class InvitationsCard extends StatelessWidget {
  const InvitationsCard({
    super.key,
    required this.rows,
    required this.onInvite,
    required this.onRevoke,
  });
  final List<OpenInvitation> rows;
  final VoidCallback onInvite;
  final ValueChanged<OpenInvitation> onRevoke;

  @override
  Widget build(BuildContext context) => OverviewCard(
    key: const ValueKey('people-invitations'),
    title: 'Email invitations',
    caption:
        'Sent in the last seven days. One that’s been used shows here too.',
    child: rows.isEmpty
        ? EmptyState(
            icon: Icons.mail_outline,
            title: 'No email invitations out',
            message:
                'For one Google account, or for someone to take the place of a person who isn’t registered.',
            action: AppButton.secondary(
              'Invite by email',
              key: const ValueKey('people-invite-first'),
              onPressed: onInvite,
            ),
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ListGroup(
                children: [
                  for (final r in rows)
                    AdaptiveRow(
                      key: ValueKey('invitation-${r.id}'),
                      title: r.email ?? 'An invitation',
                      subtitle: detailLine([
                        'Sent ${civilDay(r.sent)}',
                        'Ends ${civilDay(r.expires)}',
                      ]),
                      trailing: CardLink(
                        'Revoke',
                        key: ValueKey('revoke-${r.id}'),
                        chevron: false,
                        onPressed: () => onRevoke(r),
                      ),
                    ),
                ],
              ),
              const ListEnd(key: ValueKey('people-invitations-end')),
            ],
          ),
  );
}
