import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../profile/picture_chooser.dart';
import '../../../profile/picture_data.dart';
import '../../../shared/group_home_tab.dart';
import '../../../shared/group_lists_tab.dart';
import '../../../shared/group_notes_tab.dart';
import '../../../shared/group_polls_tab.dart';
import '../../../shared/group_tasks_tab.dart';
import '../../../shared/group_tool_forms.dart';
import '../../../shared/group_tools.dart';
import '../../../shared/shared_chooser.dart';
import '../../../shared/shared_data.dart';
import '../../../shared/shared_domain.dart';
import '../../../shared/shared_header.dart';
import '../../../shared/shared_history_tab.dart';
import '../../../shared/shared_hub.dart';
import '../../../shared/shared_lifecycle_tab.dart';
import '../../../shared/shared_pages.dart';
import '../../../shared/shared_payment_form.dart';
import '../../../shared/shared_payments_tab.dart';
import '../../../shared/shared_people_data.dart' show groupChoices;
import '../../../shared/shared_records_tab.dart';

import '../../../app/app_tour.dart' show SectionTourOffer;
import '../../../app/shell_navigation.dart';
import '../../../design_system/kit/kit.dart';
import '../../../design_system/theme.dart';
import '../../../prototype/scenarios.dart';
import '../application/financial_controller.dart';

/// A bill-splitting group's tabs (Simpler groups): Home, Payments, History, My
/// Records and Manage Group. A group with tools adds a tab per tool
/// (`groupTabs`).
const sharedTabs = billTabs;

/// The section's frame, on both builds: the header, the tabs and the notices.
/// Every tab is the same on both; only the private forms need a real profile.
class SharedScreen extends StatefulWidget {
  const SharedScreen({
    super.key,
    required this.session,
    this.initial = 'Home',
    this.hub,
  });
  final PrototypeSession session;

  /// Null opens on the group's first tab: Home when it has tools (0.8).
  final String? initial;

  /// The shell's, so what the section shows survives a change of tab.
  final SharedHub? hub;
  @override
  State<SharedScreen> createState() => _SharedScreenState();
}

class _SharedScreenState extends State<SharedScreen> {
  late String tab = widget.initial ?? '';
  SharedHub? own;
  SharedHub get hub => widget.hub ?? (own ??= SharedHub(widget.session));
  SharedFlows get flows => SharedFlows(hub);
  FinancialController get c => widget.session.finance;
  String money(BigInt v) => widget.session.amount(v);

  @override
  void dispose() {
    own?.dispose();
    super.dispose();
  }

  final _tabs = GlobalKey();

  void select(String next) {
    ShellNavigation.reportTab(context, next, of: AppDestination.shared);
    // A phone's page scrolls under the pinned tabs: the new tab opens at its
    // top, not at the last tab's scroll position (0.9, §7).
    if (next != tab) PinnedTabs.settle(_tabs);
    setState(() => tab = next);
  }

  /// The tab to show for [g]: Home until one is chosen; a tab from before
  /// Simpler groups lands where its content went (Bills and Balances on
  /// Home, People in Manage Group, Lists and Plan in Plans); a tab the group
  /// doesn't have (a tool turned off, another group) falls back to Home.
  String shownFor(SharedGroup? g) {
    if (g == null) return tab;
    final tabs = groupTabs(
      g,
      member: g.active(g.participant(hub.source().actor ?? '')),
    );
    return groupTabFor(tab, tabs);
  }

  List<QuickAction> headerActions(SharedSource source, SharedGroup? g) {
    if (g == null) {
      return source.groups.isEmpty
          ? const []
          : [
              (
                label: 'Create a group',
                icon: Icons.add,
                onSelected: () => flows.createGroup(context),
              ),
              (
                label: 'Join with a code',
                icon: Icons.vpn_key_outlined,
                onSelected: () => flows.joinGroup(context),
              ),
            ];
    }
    if (cantAdd(source, g) != null) return const [];
    return [
      (
        label: 'Add shared expense',
        icon: Icons.add,
        onSelected: () => flows.addBill(context, group: g),
      ),
      if (g.people.length > 1)
        (
          label: 'Log a payment between members',
          icon: Icons.payments_outlined,
          onSelected: () => flows.startPayment(context, group: g),
        ),
    ];
  }

  /// Under the tabs, only when they apply.
  List<Widget> notices(SharedSource source, SharedGroup? g) {
    final me = g?.participant(source.actor ?? '');
    return [
      // The tour's first-time offer (1.0) heads the notices.
      ?SectionTourOffer.of(context, AppDestination.shared),
      if (source.error != null)
        InlineNotice(source.error!, tone: NoticeTone.error, live: true),
      if (!source.complete)
        const InlineNotice(
          'Amounts show once all your records have downloaded.',
          title: 'Still getting your records from your other device',
          tone: NoticeTone.warning,
        ),
      if (source.connected && !source.online)
        const InlineNotice(
          'New bills and payments wait here. Other changes need a connection.',
          title: 'You’re offline',
        ),
      if (source.pendingCount > 0)
        InlineNotice(
          '${source.pendingCount} ${source.pendingCount == 1 ? 'change is' : 'changes are'} waiting for the group.',
          live: true,
        ),
      if (source.needsReview) SyncReviewNotice(onReview: source.onReview),
      if (g != null && !g.active(me))
        const InlineNotice(
          'You’ve left this group, so these are only your earlier records.',
        )
      else if (g != null && g.archived)
        const InlineNotice(
          'This group is archived. Its records stay here, and it can’t change.',
        ),
    ];
  }

  /// What shows when there's no group to look at.
  Widget noGroup(SharedSource source) {
    if (!source.loaded) {
      return const SurfaceCard(
        key: ValueKey('shared-loading'),
        child: LoadingSkeleton.lines(label: 'your groups', lines: 4),
      );
    }
    // A section tour's first step points at these (1.0, milestone 4).
    if (!source.connected) {
      return TourTarget(
        id: 'groups-lead',
        child: SurfaceCard(
          key: const ValueKey('shared-connect'),
          child: EmptyState(
            icon: Icons.cloud_off_outlined,
            title: 'Groups need a Google sign-in',
            message:
                'Other people are in a group, so Salapiya has to know who’s '
                'who. Everything else keeps working without it.',
            action: source.onConnect == null
                ? null
                : AppButton(
                    'Set up sign-in',
                    key: const ValueKey('shared-connect-action'),
                    icon: Icons.cloud_outlined,
                    onPressed: source.onConnect!,
                  ),
          ),
        ),
      );
    }
    final offline = !source.online;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TourTarget(
          id: 'groups-lead',
          child: SurfaceCard(
            key: const ValueKey('shared-empty'),
            child: EmptyState(
              icon: Icons.people_outline,
              title: offline ? 'Connect to see your groups' : 'No groups yet',
              message: offline ? 'Your groups come down when you’re online.' : 'Create a group to start sharing bills, or join one with a code.',
              action: offline
                  ? null
                  : AppButton(
                      'Create a group',
                      key: const ValueKey('shared-create'),
                      icon: Icons.add,
                      onPressed: () => flows.createGroup(context),
                    ),
            ),
          ),
        ),
        if (!offline) ...[
          const SizedBox(height: Space.xs),
          Center(
            child: CardLink(
              'Join with a code',
              key: const ValueKey('shared-join'),
              onPressed: () => flows.joinGroup(context),
            ),
          ),
        ],
        if (source.drafts.isNotEmpty) ...[
          SizedBox(height: Space.cardGapOf(context)),
          OverviewCard(
            key: const ValueKey('shared-drafts'),
            title: 'Saved drafts',
            child: ListGroup(
              leading: true,
              children: [
                for (final d in source.drafts)
                  AdaptiveRow(
                    key: ValueKey('shared-draft-${d['id']}'),
                    leading: Icons.edit_note,
                    title: draftTitle(
                      object(jsonDecode(d['payload'] as String)),
                      null,
                    ),
                    subtitle: 'Draft · its group isn’t here yet',
                    onTap: () => flows.openDraft(context, d['id'] as String),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget body(SharedSource source, SharedGroup g) {
    final tools = GroupToolFlows(hub, g);
    if (tab == 'Home') {
      return GroupHomeTab(
        key: ValueKey('group-home-tab-${g.id}'),
        source: source,
        group: g,
        flows: flows,
        tools: tools,
        onSelect: select,
      );
    }
    if (tab == 'Plans' || tab == 'Shopping') {
      return GroupPlansTab(
        key: ValueKey('group-lists-tab-${g.id}'),
        hub: hub,
        source: source,
        group: g,
        flows: tools,
      );
    }
    if (tab == 'Tasks') {
      return GroupTasksTab(
        key: ValueKey('group-tasks-tab-${g.id}'),
        source: source,
        group: g,
        flows: tools,
      );
    }
    if (tab == GroupTool.polls.label) {
      return GroupPollsTab(
        key: ValueKey('group-polls-tab-${g.id}'),
        source: source,
        group: g,
        flows: tools,
      );
    }
    if (tab == 'Notes') {
      return GroupNotesTab(
        key: ValueKey('group-notes-tab-${g.id}'),
        source: source,
        group: g,
        flows: tools,
      );
    }
    if (tab == 'Payments') {
      return SharedPaymentsTab(
        key: ValueKey('shared-payments-tab-${g.id}'),
        source: source,
        group: g,
        onOpen: (p) => flows.openPayment(context, g, p.id),
        onConfirm: source.online
            ? (p) => flows.answer(context, g, p.id, PaymentAnswer.confirm)
            : null,
        onConfirmFor: source.online
            ? (p) => flows.answer(context, g, p.id, PaymentAnswer.confirmFor)
            : null,
        onConfirmMyself: source.online
            ? (p) => flows.answer(context, g, p.id, PaymentAnswer.confirmMyself)
            : null,
        onPage: () => flows.openPaymentsList(context, g),
      );
    }
    if (tab == 'My Records') {
      return SharedRecordsTab(
        key: ValueKey('shared-records-tab-${g.id}'),
        source: source,
        group: g,
        onOpen: (r) => flows.openRecord(context, g, r),
      );
    }
    if (tab == 'History') {
      final me = g.participant(source.actor ?? '');
      // The Groups tour's step (1.0): the tab is one card.
      final history = SharedHistoryTab(
        key: ValueKey('shared-history-tab-${g.id}'),
        source: source,
        group: g,
        onRow: (r) {
          if (r.bill != null) {
            flows.openBill(context, g, r.bill!);
          } else if (r.payment != null) {
            flows.openPayment(context, g, r.payment!);
          }
        },
        onPage: () => flows.openHistoryList(context, g),
        tools: groupTools(g).isEmpty
            ? null
            : toolHistoryRows(tools.tools, g, me),
      );
      return TourTarget(id: 'group-history', child: history);
    }
    // Manage Group, with People merged in (Simpler groups).
    return SharedLifecycleTab(
      key: ValueKey('shared-lifecycle-tab-${g.id}'),
      source: source,
      group: g,
      onTransfer: () => flows.transfer(context, g),
      onRemove: () => flows.remove(context, g),
      onArchive: () => flows.archive(context, g),
      onLeave: () {
        final me = g.participant(source.actor ?? '');
        if (me != null) flows.leave(context, g, me);
      },
      onTask: (t) => flows.openTask(context, g, t),
      onRename: () => flows.rename(context, g),
      onMakeAdmin: () => flows.role(context, g, admin: true),
      onRemoveAdmin: (p) => flows.role(context, g, admin: false, person: p),
      onPerson: (p) => flows.openPerson(context, g, p),
      onAdd: () => flows.addPerson(context, g),
      onInvite: () => flows.makeCode(context, g),
      onInviteEmail: () => flows.invite(context, g),
      onTurnOff: (c) => flows.turnOffCode(context, g, c),
      onPlaceOk: (c) => flows.placeOk(context, g, c),
      onUndoPlace: (c) => flows.undoPlace(context, g, c),
      onRevoke: (i) => flows.revoke(context, g, i),
      onDismiss: hub.dismiss,
      tools: tools,
      onPicture: groupPicture(context, source, g),
    );
  }

  /// Changes a group's picture, for the main admin and admins while the
  /// group is open (Profile picture review 1); null for everyone else.
  VoidCallback? groupPicture(
    BuildContext context,
    SharedSource source,
    SharedGroup g,
  ) {
    if (!groupChoices(g, g.participant(source.actor ?? '')).rename) {
      return null;
    }
    return () => showPictureChooser(
      context,
      name: g.name,
      current: source.groupPictures[g.id] ?? const InitialPicture(),
      save: (p) => hub.setGroupPicture(g, p),
      title: 'Group picture',
      photoNote:
          'Everyone in this group sees it. Adding a photo needs a connection.',
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([c, widget.session, hub]),
    builder: (context, _) {
      final source = hub.source();
      final g = hub.group(source);
      final shown = shownFor(g);
      if (shown != tab) {
        tab = shown;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            ShellNavigation.reportTab(
              context,
              shown,
              of: AppDestination.shared,
            );
          }
        });
      }
      final member = g == null || g.active(g.participant(source.actor ?? ''));
      final tabs = groupTabs(g, member: member);
      // Asked to choose, or several groups and none to open by itself.
      final chooser = g == null && source.loaded && source.groups.isNotEmpty;
      final me = g?.participant(source.actor ?? '');
      final toConfirm = g == null
          ? 0
          : g.settlements.values
                .where((s) => s['state'] == 'pending' && s['recipient'] == me)
                .length;
      final gap = SizedBox(height: Space.cardGapOf(context));
      // Buttons a step smaller on a phone (review 5).
      return (isDesktop(context)
          ? (Widget w) => w
          : (Widget w) => CompactButtons(child: w))(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SharedHeader(
              key: const ValueKey('shared-header'),
              source: source,
              group: g,
              actions: headerActions(source, g),
              toConfirm: toConfirm,
              onToConfirm: () => select('Payments'),
              onChoose: hub.choose,
              onCreate: () => flows.createGroup(context),
              onJoin: () => flows.joinGroup(context),
              onAll: hub.showChooser,
              onAbout: () {
                if (g != null) flows.openGroup(context, g);
              },
              count: chooser ? source.groups.length : 0,
              onPicture: g == null ? null : groupPicture(context, source, g),
            ),
            if (g != null) ...[
              // Android's header row is already a 48 target; keep the tabs close.
              SizedBox(height: isDesktop(context) ? Space.lg : Space.xs),
              // The tab row stays in view on a phone while the group's tab
              // scrolls under it.
              PinnedTabs(
                key: _tabs,
                // The tabs in their groups: expenses, the tools, the group's
                // own, with a short divider between (picked 25 November).
                tabs: TourTarget(
                  id: 'groups-tabs',
                  child: AppTabs<String>(
                    key: const ValueKey('shared-tabs'),
                    tabs: [for (final t in tabs) (t, t)],
                    breaks: groupTabBreaks(g, member: member),
                    selected: tab,
                    onSelected: select,
                    tourIds: (t) => 'groups-tab-$t',
                  ),
                ),
                gap: Space.cardGapOf(context) + Space.xs,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final n in notices(source, g)) ...[n, gap],
                    SwipeTabs<String>(
                      tabs: tabs,
                      selected: tab,
                      onSelected: select,
                      child: body(source, g),
                    ),
                  ],
                ),
              ),
            ] else ...[
              if (isDesktop(context))
                SizedBox(height: Space.cardGapOf(context) + Space.xs),
              for (final n in notices(source, g)) ...[n, gap],
              if (chooser)
                SharedGroupChooser(
                  key: const ValueKey('shared-group-chooser'),
                  source: source,
                  defaultGroup: hub.defaultGroup,
                  onOpen: hub.choose,
                  onAbout: (r) => flows.openGroup(context, r.group),
                  onDefault: hub.setDefault,
                  onCreate: () => flows.createGroup(context),
                  onJoin: () => flows.joinGroup(context),
                )
              else
                noGroup(source),
            ],
          ],
        ),
      );
    },
  );
}
