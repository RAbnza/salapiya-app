import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../finance/debt_cards.dart' show civilDay;
import '../profile/picture_data.dart' show ProfilePicture;
import 'group_tool_forms.dart' show GroupToolFlows;
import 'group_tools.dart';
import 'join_codes.dart';
import 'shared_cards.dart';
import 'shared_data.dart';
import 'shared_domain.dart';
import 'shared_header.dart' show GroupInitial;
import 'shared_people_data.dart';
import 'shared_people_tab.dart'
    show InvitationsCard, InviteCodesCard, PeopleCard, RolesCard, TookPlaceCard;
import 'shared_person_pages.dart' show memberPill;

/// Manage Group (People merged in by Simpler groups, picked 25 November): "who's
/// in this group, and what can I do to it as a whole?" People first, then the
/// group's own settings, then what changes the whole group. Only what the
/// server allows the user now is offered, with what each one does.
class SharedLifecycleTab extends StatelessWidget {
  const SharedLifecycleTab({
    super.key,
    required this.source,
    required this.group,
    required this.onTransfer,
    required this.onRemove,
    required this.onArchive,
    required this.onLeave,
    required this.onTask,
    this.onRename,
    this.onMakeAdmin,
    this.onRemoveAdmin,
    this.onPerson,
    this.onAdd,
    this.onInvite,
    this.onRevoke,
    this.onInviteEmail,
    this.onTurnOff,
    this.onPlaceOk,
    this.onUndoPlace,
    this.onDismiss,
    this.tools,
    this.onPicture,
  });
  final SharedSource source;
  final SharedGroup group;
  final VoidCallback onTransfer, onRemove, onArchive, onLeave;
  final ValueChanged<SharedTask> onTask;
  final VoidCallback? onRename, onMakeAdmin, onAdd, onInvite;
  final ValueChanged<String>? onRemoveAdmin, onPerson;
  final ValueChanged<OpenInvitation>? onRevoke;

  /// Invite codes (16.6): [onInvite] makes one, [onInviteEmail] sends an
  /// email invitation as before, and [onTurnOff] stops a code.
  final VoidCallback? onInviteEmail;
  final ValueChanged<OpenCode>? onTurnOff;

  /// A place taken with a code for one person (16.6 review): That's them,
  /// and Undo.
  final ValueChanged<PlaceClaim>? onPlaceOk, onUndoPlace;

  /// Changes the group's picture: the main admin's and admins' (Profile
  /// picture review 1).
  final VoidCallback? onPicture;

  /// Dismisses refused changes on this device (Simpler groups).
  final ValueChanged<List<String>>? onDismiss;

  /// The group's tools (0.8): the Tools card switches them.
  final GroupToolFlows? tools;

  @override
  Widget build(BuildContext context) {
    final android = !isDesktop(context);
    final g = group, me = g.participant(source.actor ?? '');
    final choices = groupChoices(g, me);
    final can = _CanCard(
      group: g,
      me: me,
      choices: choices,
      onTransfer: onTransfer,
      onRemove: onRemove,
      onArchive: onArchive,
      onLeave: onLeave,
      onRename: onRename,
    );
    final about = _AboutCard(
      group: g,
      me: me,
      picture: source.groupPictures[g.id],
      onPicture: onPicture,
    );
    final admins = _AdminsCard(
      group: g,
      me: me,
      choices: choices,
      onMakeAdmin: onMakeAdmin,
      onRemoveAdmin: onRemoveAdmin,
      onPerson: onPerson,
    );
    final tasks = source.complete
        ? [
            ...sharedTasks(source, g, scope: SharedTaskScope.people),
            ...sharedTasks(source, g, scope: SharedTaskScope.group),
          ]
        : const <SharedTask>[];
    final refused = [
      for (final t in tasks)
        if (t.kind == SharedTaskKind.refused) t.id,
    ];
    final work = tasks.isEmpty
        ? null
        : OverviewCard(
            key: const ValueKey('shared-attention'),
            title: 'Waiting or refused',
            caption: refused.isEmpty
                ? null
                : 'A refused change stays on record and never sends again',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListGroup(
                  leading: true,
                  children: [
                    for (final t in tasks)
                      AdaptiveRow(
                        key: ValueKey('shared-task-${t.id}'),
                        leading: SharedTasksCard.icon(t.kind),
                        title: t.title,
                        subtitle: t.detail,
                        pill: t.kind == SharedTaskKind.refused
                            ? refusedPill
                            : null,
                        onTap: () => onTask(t),
                      ),
                  ],
                ),
                if (refused.isNotEmpty && onDismiss != null) ...[
                  const SizedBox(height: Space.sm),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: AppButton.secondary(
                      refused.length == 1
                          ? 'Dismiss the refused change'
                          : 'Dismiss all ${refused.length} refused',
                      key: const ValueKey('shared-dismiss-all'),
                      onPressed: () => onDismiss!(refused),
                    ),
                  ),
                ],
                const ListEnd(),
              ],
            ),
          );
    final flows = tools;
    final toolsCard = flows == null || !g.active(me)
        ? null
        : ToolsCard(group: g, me: me, flows: flows);
    final people = PeopleCard(
      source: source,
      group: g,
      me: me,
      choices: choices,
      onPerson: onPerson ?? (_) {},
      onAdd: onAdd ?? () {},
      onInvite: onInvite ?? () {},
    );
    final roles = FoldCard(
      key: const ValueKey('people-roles'),
      icon: Icons.badge_outlined,
      title: 'What each role can do',
      summary: 'Main admin, admin, member, not registered',
      children: [RolesCard(members: sharedMembers(g, me))],
    );
    final invitations = choices.addPeople && onRevoke != null
        ? InvitationsCard(
            rows: openInvitations(g, source.intents, source.today),
            onInvite: onInviteEmail ?? onInvite ?? () {},
            onRevoke: onRevoke!,
          )
        : null;
    // Invite someone and Add a person are this tab's own actions (16.6,
    // picked by default while I was away): their own cards on Windows,
    // card-sized buttons on a phone; never text links.
    final inviting = choices.addPeople && onAdd != null && onInvite != null;
    final codes = inviting ? codesOf(g, open: true) : const <OpenCode>[];
    final claims = inviting ? openClaims(g) : const <PlaceClaim>[];
    final took = claims.isEmpty || onPlaceOk == null || onUndoPlace == null
        ? null
        : TookPlaceCard(
            source: source,
            group: g,
            claims: claims,
            onOk: onPlaceOk!,
            onUndo: onUndoPlace!,
          );
    final inviteCard = inviting
        ? InviteCodesCard(
            group: g,
            codes: codes,
            today: source.today,
            onMake: android ? null : onInvite,
            onEmail: onInviteEmail,
            onTurnOff: onTurnOff,
          )
        : null;
    final addCard = inviting && !android
        ? OverviewCard(
            key: const ValueKey('people-add-card'),
            title: 'Add a person',
            caption: 'Someone who isn’t registered',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'They won’t sign in. You log and answer payments for them, and they can take their place later with an email invitation.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: Space.md),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: AppButton.secondary(
                    'Add a person',
                    key: const ValueKey('people-add'),
                    icon: Icons.person_add_alt_outlined,
                    onPressed: onAdd,
                  ),
                ),
              ],
            ),
          )
        : null;
    final buttons = inviting && android
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ActionCardButton(
                  key: const ValueKey('people-invite'),
                  icon: Icons.link,
                  label: 'Invite someone',
                  line: 'A code and a link',
                  primary: true,
                  onPressed: onInvite!,
                ),
              ),
              SizedBox(width: Space.cardGapOf(context)),
              Expanded(
                child: ActionCardButton(
                  key: const ValueKey('people-add'),
                  icon: Icons.person_add_alt_outlined,
                  label: 'Add a person',
                  line: 'Someone not registered',
                  onPressed: onAdd!,
                ),
              ),
            ],
          )
        : null;
    // The Groups tour's steps (1.0). A phone's invite card is its open
    // codes; Windows' makes them.
    Widget target(String id, Widget card) => TourTarget(id: id, child: card);
    Widget? maybe(String id, Widget? card) =>
        card == null ? null : target(id, card);
    final tookCard = maybe('group-took', took);
    final workCard = maybe('group-waiting-refused', work);
    final invite = maybe(android ? 'group-codes' : 'group-invite', inviteCard);
    final add = maybe('group-add-person', addCard);
    final everyone = target('group-people', people);
    final aboutCard = target('group-about', about);
    final adminsCard = target('group-admins', admins);
    final rolesCard = target('group-roles', roles);
    final tool = maybe('group-tools-card', toolsCard);
    final canCard = target('group-can', can);
    final invited = maybe('group-invitations', invitations);
    final side = SideStack(top: aboutCard, rest: adminsCard);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (buttons != null) ...[
          target('group-invite-add', IntrinsicHeight(child: buttons)),
          SizedBox(height: Space.cardGapOf(context)),
        ],
        DashboardGrid(
          key: const ValueKey('shared-lifecycle-grid'),
          cards: android
              ? null
              : [
                  ?(tookCard == null ? null : (tookCard, 12, 12)),
                  ?(workCard == null ? null : (workCard, 12, 12)),
                  if (invite != null && add != null) ...[
                    (invite, 7, 12),
                    (add, 5, 12),
                  ],
                  (everyone, 8, 12),
                  (side, 4, 12),
                  (rolesCard, 12, 12),
                  if (tool != null) ...[
                    (tool, 6, 12),
                    (canCard, 6, 12),
                  ] else
                    (canCard, 12, 12),
                  ?(invited == null ? null : (invited, 12, 12)),
                ],
          stacked: [
            ?tookCard,
            ?workCard,
            if (codes.isNotEmpty) ?invite,
            everyone,
            rolesCard,
            ?invited,
            aboutCard,
            adminsCard,
            ?tool,
            canCard,
          ],
        ),
      ],
    );
  }
}

/// Manage Group › Tools (0.8): Expenses is always on; Lists, Tasks, Plan and
/// Notes switch on and off for the main admin and admins. A tool that holds
/// something reads "In use" and can't be turned off, as What to show does.
class ToolsCard extends StatelessWidget {
  const ToolsCard({
    super.key,
    required this.group,
    required this.me,
    required this.flows,
  });
  final SharedGroup group;
  final String? me;
  final GroupToolFlows flows;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final on = groupTools(group);
    final may = canChangeTools(group, me) && flows.source.online;
    return OverviewCard(
      key: const ValueKey('manage-tools'),
      title: 'Tools',
      caption: 'What this group keeps besides its bills',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListGroup(
            children: [
              const SwitchRow(
                label: 'Expenses',
                note: 'Bills, payments and balances · Always on',
                value: true,
                onChanged: null,
              ),
              for (final t in GroupTool.values)
                () {
                  final used = on.contains(t) && toolInUse(flows.tools, t);
                  return SwitchRow(
                    key: ValueKey('tool-row-${t.name}'),
                    switchKey: ValueKey('tool-switch-${t.name}'),
                    label: t.label,
                    note: used ? '${t.line} · In use' : t.line,
                    value: on.contains(t),
                    onChanged: !may || used
                        ? null
                        : (yes) => flows.setTools(context, [
                            for (final x in GroupTool.values)
                              if (x == t ? yes : on.contains(x)) x,
                          ]),
                  );
                }(),
            ],
          ),
          const SizedBox(height: Space.sm),
          Text(
            canChangeTools(group, me)
                ? flows.source.online
                      ? 'Turning one on shows its tab to everyone. A tool in use stays on until its lists are finished.'
                      : 'Changing tools needs a connection.'
                : 'Only admins change tools.',
            style: text.bodySmall?.copyWith(color: c.secondary),
          ),
        ],
      ),
    );
  }
}

class _CanCard extends StatelessWidget {
  const _CanCard({
    required this.group,
    required this.me,
    required this.choices,
    required this.onTransfer,
    required this.onRemove,
    required this.onArchive,
    required this.onLeave,
    this.onRename,
  });
  final SharedGroup group;
  final String? me;
  final GroupChoices choices;
  final VoidCallback onTransfer, onRemove, onArchive, onLeave;
  final VoidCallback? onRename;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final g = group;
    final owner = g.mainAdmin;
    final ownerGone = owner != null && g.people[owner]?['kind'] == 'deleted';
    final note = ownerGone
        ? 'The main admin’s account was deleted, so this group stays archived. Nobody can restore it.'
        : choices.mustHandOver
        ? choices.transfer
              ? 'As the main admin, you can’t leave. Make someone else the main admin first.'
              : 'As the main admin, you can’t leave. Someone with an account has to join first, or you can archive the group.'
        : !choices.any
        ? null
        : g.isAdmin(me)
        ? 'Only the main admin removes people, archives the group or changes admins. Everyone can still add bills while they’re away.'
        : 'Only admins change the group. If they’re away, everyone can still add bills, and nobody can take over as main admin.';
    return OverviewCard(
      key: const ValueKey('lifecycle-can'),
      title: 'What you can do',
      caption: 'All of these need a connection',
      child: !choices.any
          ? const EmptyState(
              icon: Icons.logout,
              title: 'You’ve left this group',
              message: 'Your earlier records stay here. To come back, ask an admin for a new invitation.',
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListGroup(
                  leading: true,
                  children: [
                    if (choices.transfer)
                      AdaptiveRow(
                        key: const ValueKey('lifecycle-transfer'),
                        leading: Icons.swap_horiz,
                        title: 'Make someone else the main admin',
                        subtitle: 'They run the group and you become a member.',
                        onTap: onTransfer,
                      ),
                    if (choices.rename && onRename != null)
                      AdaptiveRow(
                        key: const ValueKey('lifecycle-rename'),
                        leading: Icons.edit_outlined,
                        title: 'Rename this group',
                        subtitle: 'Everyone sees the new name. History keeps the old one.',
                        onTap: onRename,
                      ),
                    if (choices.remove)
                      AdaptiveRow(
                        key: const ValueKey('lifecycle-remove'),
                        leading: Icons.person_remove_outlined,
                        title: 'Remove someone',
                        subtitle:
                            'They can’t add anything. Their balance stays.',
                        onTap: onRemove,
                      ),
                    if (choices.archive)
                      AdaptiveRow(
                        key: const ValueKey('lifecycle-archive'),
                        leading: Icons.inventory_2_outlined,
                        title: 'Archive this group',
                        subtitle: 'Nobody can add bills. Everything stays.',
                        onTap: onArchive,
                      ),
                    if (choices.restore)
                      AdaptiveRow(
                        key: const ValueKey('lifecycle-restore'),
                        leading: Icons.unarchive_outlined,
                        title: 'Restore this group',
                        subtitle: 'People can add bills and payments again.',
                        onTap: onArchive,
                      ),
                    if (choices.leave)
                      AdaptiveRow(
                        key: const ValueKey('lifecycle-leave'),
                        leading: Icons.logout,
                        title: 'Leave this group',
                        subtitle: 'You can’t add anything. Your balance stays.',
                        onTap: onLeave,
                      ),
                  ],
                ),
                if (note != null) ...[
                  const SizedBox(height: Space.sm),
                  Text(
                    note,
                    key: const ValueKey('lifecycle-note'),
                    style: text.bodySmall?.copyWith(color: c.secondary),
                  ),
                ],
                const ListEnd(key: ValueKey('lifecycle-can-end')),
              ],
            ),
    );
  }
}

class _AboutCard extends StatelessWidget {
  const _AboutCard({
    required this.group,
    required this.me,
    this.picture,
    this.onPicture,
  });
  final SharedGroup group;
  final String? me;
  final ProfilePicture? picture;
  final VoidCallback? onPicture;

  @override
  Widget build(BuildContext context) {
    final g = group;
    final owner = g.mainAdmin;
    final joined = me == null ? null : sharedMember(g, me!);
    final started = [
      for (final e in g.data['activity'] as List)
        if (e['op'] == 'create') civilDayOf(e['at'] as String?),
    ].firstOrNull;
    return OverviewCard(
      key: const ValueKey('lifecycle-about'),
      title: 'This group',
      caption: 'Leaving or archiving never erases records or clears balances',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The group's picture, and Change picture under its name for an
          // admin, so large text never pushes it off (review 1).
          Row(
            children: [
              GroupInitial(g.name, picture: picture, size: Space.xxxl),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      g.name,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (onPicture != null)
                      CardLink(
                        'Change picture',
                        key: const ValueKey('lifecycle-change-picture'),
                        onPressed: onPicture!,
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.sm),
          FactRow(
            'Status',
            !g.active(me)
                ? 'You’ve left'
                : g.archived
                ? 'Archived'
                : 'Active',
          ),
          if (owner != null) FactRow('Main admin', personLabel(g, owner, me)),
          if (joined != null && g.active(me))
            FactRow('You’re', joined.role.label),
          FactRow('People', '${g.people.length}'),
          if (started != null) FactRow('Started', civilDay(started)),
          const ListEnd(key: ValueKey('lifecycle-about-end')),
        ],
      ),
    );
  }
}

/// Who runs the group: the main admin, then each admin. The main admin makes
/// and removes admins here; everyone else reads it.
class _AdminsCard extends StatelessWidget {
  const _AdminsCard({
    required this.group,
    required this.me,
    required this.choices,
    this.onMakeAdmin,
    this.onRemoveAdmin,
    this.onPerson,
  });
  final SharedGroup group;
  final String? me;
  final GroupChoices choices;
  final VoidCallback? onMakeAdmin;
  final ValueChanged<String>? onRemoveAdmin, onPerson;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final g = group;
    final rows = groupAdmins(g);
    final canAdd =
        choices.roles && onMakeAdmin != null && adminCandidates(g).isNotEmpty;
    return OverviewCard(
      key: const ValueKey('lifecycle-admins'),
      title: 'Admins',
      caption: rows.length <= 1
          ? 'Only the main admin so far'
          : '${rows.length} people run this group',
      trailing: canAdd
          ? CardLink(
              'Make someone an admin',
              key: const ValueKey('lifecycle-make-admin'),
              onPressed: onMakeAdmin!,
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListGroup(
            children: [
              for (final m in rows)
                AdaptiveRow(
                  key: ValueKey('admin-${m.person}'),
                  title: m.person == me ? '${m.name} (you)' : m.name,
                  trailing: Wrap(
                    spacing: Space.md,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      memberPill(m),
                      if (choices.roles &&
                          onRemoveAdmin != null &&
                          m.role == MemberRole.admin)
                        CardLink(
                          'Remove',
                          key: ValueKey('admin-remove-${m.person}'),
                          chevron: false,
                          destructive: true,
                          onPressed: () => onRemoveAdmin!(m.person),
                        ),
                    ],
                  ),
                  onTap: onPerson == null ? null : () => onPerson!(m.person),
                ),
            ],
          ),
          const SizedBox(height: Space.sm),
          Text(
            'Admins invite and add people, rename the group and people who aren’t registered, and can confirm a payment for the person who received it. They get a notice and can say it’s not right.',
            key: const ValueKey('lifecycle-admins-note'),
            style: text.bodySmall?.copyWith(color: c.secondary),
          ),
          const ListEnd(key: ValueKey('lifecycle-admins-end')),
        ],
      ),
    );
  }
}
