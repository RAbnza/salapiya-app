import 'package:flutter/material.dart';

import '../app/demo_routes.dart';
import '../app/shell_navigation.dart' show ProfileInitial;
import '../app/update_controller.dart';
import '../app/update_views.dart';
import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../gallery/settings.dart';
import '../life/life_hub.dart' show lifeHubOf, lifeSource;
import '../life/reminder_data.dart' show setReminders;
import '../life/reminders_tab.dart' show LifeRemindersTab;
import '../local/local_runtime.dart';
import '../prototype/scenarios.dart';
import '../shared/shared_hub.dart';
import 'backup_pages.dart';
import 'backup_tab.dart';
import 'connection_tab.dart';
import 'devices_tab.dart';
import 'help_tab.dart';
import 'profile_actions.dart';
import 'profile_data.dart';
import 'profile_demo.dart';
import 'profile_source.dart';
import 'profile_tab.dart';
import 'security_tab.dart';
import 'what_to_show.dart';

/// Profile (who this profile is and where its data is) or, with
/// [settingsPage], Settings (how the app behaves on this device). One frame,
/// two pages with their own tabs. Each tab answers its own question (§2).
class ProfilePage extends StatefulWidget {
  const ProfilePage({
    super.key,
    required this.session,
    required this.settings,
    this.settingsPage = false,
    this.tab,
    this.hub,
    this.goTo,
    this.actions,
    this.onOtherPage,
  });
  final PrototypeSession session;
  final GallerySettings settings;

  /// Settings, not Profile.
  final bool settingsPage;

  /// The tab on show. The shell holds it, so a link to another tab moves this
  /// page there and doesn't open a second copy.
  final ValueNotifier<String>? tab;
  final SharedHub? hub;
  final ProfileGoTo? goTo;

  /// Stands in for the real ones, for tests.
  final ProfileActions? actions;

  /// Opens a tab that lives on the other page (At a glance's Backup &
  /// recovery, Backup's Connection); the shell sets this.
  final ValueChanged<String>? onOtherPage;
  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  late final tab =
      widget.tab ?? ValueNotifier(widget.settingsPage ? 'General' : 'Profile');
  List<String> get tabs => widget.settingsPage ? settingsTabs : profileTabs;
  late final session = widget.session;
  late final DemoProfile? demo = session is LocalSession
      ? null
      : widget.actions is DemoProfile
      ? widget.actions as DemoProfile
      : DemoProfile(session);
  late final ProfileActions actions =
      widget.actions ?? demo ?? LocalProfileActions(session as LocalSession);
  late final Listenable changes = Listenable.merge([
    widget.settings,
    session,
    if (session case final LocalSession local) local.runtime,
    // Notifications shows Life's reminders.
    lifeHubOf(session),
    ?demo,
    ?widget.hub,
  ]);

  /// Lasts across tab changes, so switching profile doesn't lose it.
  bool backupSaved = false;
  BackupNote? note;
  bool noteLoaded = false;
  String? backupFailed;

  @override
  void initState() {
    super.initState();
    // After the first frame: nothing here should notify while it builds.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      loadNote();
      showTabPage();
    });
    demo?.addListener(loadNote);
    tab.addListener(forgetNote);
    tab.addListener(showTabPage);
  }

  /// A phone's Settings is a list of rows (0.9, F18), and since 9.5 so is a
  /// phone's Profile; each row opens its tab as a page. Windows keeps the
  /// tabs.
  bool get rows => mounted && !isDesktop(context);

  /// The tabs a phone opens as pages over its rows. Profile's own tab is the
  /// list itself, with This profile on top.
  List<String> get pageTabs =>
      widget.settingsPage ? settingsTabs : const ['Connection', 'Devices'];

  /// The tab value that means the list, with no page open over it.
  String get listTab => widget.settingsPage ? '' : 'Profile';

  /// The tab open as a page over the rows, and which opening it was.
  String? tabPage;
  int tabPages = 0;

  /// Opens the tab [tab] names as a page over the rows: a row's tap, a link
  /// from the shell (Help, Go to, Connection) or from another tab, which
  /// takes the open page's place. Its ← comes back to the rows.
  Future<void> showTabPage() async {
    if (!rows) return;
    final want = tab.value;
    if (!pageTabs.contains(want) || want == tabPage) return;
    final first = tabPage == null;
    final mine = ++tabPages;
    tabPage = want;
    final page = _SettingsTabPage(state: this, tab: want);
    final name = '${widget.settingsPage ? 'settings' : 'profile'}/$want';
    if (first) {
      await openDemoPage<void>(context, page, name, title: want);
    } else {
      await replaceDemoPage(context, page, name, title: want);
    }
    if (mine != tabPages || !mounted) return;
    tabPage = null;
    if (tab.value == want) tab.value = listTab;
  }

  /// Opens the other page: Profile from Settings, Settings from Profile
  /// (9.5). The shell swaps them, so they never stack.
  VoidCallback? get toOtherPage => switch (widget.onOtherPage) {
    null => null,
    final other => () => other(widget.settingsPage ? 'Profile' : 'Settings'),
  };

  /// A demo action's note belongs to the tab it happened on.
  void forgetNote() => demo?.note = null;

  @override
  void dispose() {
    demo?.removeListener(loadNote);
    tab.removeListener(forgetNote);
    tab.removeListener(showTabPage);
    if (widget.actions == null) demo?.dispose();
    super.dispose();
  }

  Future<void> loadNote() async {
    if (!mounted) return;
    try {
      final found = await actions.lastBackup();
      if (mounted) {
        setState(() {
          note = found;
          noteLoaded = true;
          if (demo != null) {
            backupFailed = demo!.backup == DemoBackup.failed
                ? 'The backup didn’t save. Your records haven’t changed.'
                : null;
          }
        });
      }
    } catch (_) {
      // The tab still says how to make one.
      if (mounted) setState(() => noteLoaded = true);
    }
  }

  /// [at] is where its pages open from: a phone's tab page passes its own
  /// context, because this page's route is under it and opens nothing.
  ProfileSource source([BuildContext? at]) => profileSource(
    at ?? context,
    session,
    widget.settings,
    actions: actions,
    listenable: changes,
    demoReviews: demo?.reviews ?? const [],
    demoListChecks: demo?.listChecks ?? const [],
    demoFiles: demo?.files,
    hub: widget.hub,
    goTo: widget.goTo,
  );

  void openSave([BuildContext? at]) => openDemoPage<void>(
    at ?? context,
    BackupSavePage(
      source: source(at),
      onSaved: () {
        setState(() {
          backupSaved = true;
          backupFailed = null;
        });
        loadNote();
      },
      onFailed: (why) => setState(() => backupFailed = why),
    ),
    'profile/backup',
    title: 'Save a backup',
  );

  void openCheck([BuildContext? at]) => openDemoPage<void>(
    at ?? context,
    BackupCheckPage(source: source(at)),
    'profile/backup-check',
    title: 'Check a backup',
  );

  /// [at] as for [source]: a phone's tab page passes its own context.
  Widget body(ProfileSource source, String shown, [BuildContext? at]) {
    final here = at ?? context;
    final settings = widget.settings;
    void toTab(String t) {
      if (tabs.contains(t)) {
        tab.value = t;
      } else {
        widget.onOtherPage?.call(t);
      }
    }

    return switch (shown) {
      'Help' => HelpTab(
        source: source,
        onTab: toTab,
        onStart: () => session.setStarted('open', skip: false),
      ),
      'Notifications' => switch (UpdateScope.maybeOf(here)) {
        null => LifeRemindersTab(
          source: lifeSource(here, session),
          hub: lifeHubOf(session),
        ),
        // Updates last, the whole width (0.8).
        final updates => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LifeRemindersTab(
              source: lifeSource(here, session),
              hub: lifeHubOf(session),
            ),
            SizedBox(height: Space.cardGapOf(here)),
            UpdatesCard(updates: updates),
          ],
        ),
      },
      'Connection' => ConnectionTab(
        source: source,
        backupSaved: backupSaved,
        onSaveBackup: () => openSave(here),
        current: () => this.source(here),
      ),
      'Devices' => DevicesTab(
        // A state in the demo starts its list over.
        key: ValueKey(demo?.device),
        source: source,
        onTab: toTab,
      ),
      'Backup & Recovery' => BackupTab(
        source: source,
        note: note,
        loaded: noteLoaded,
        failed: backupFailed,
        onSave: () => openSave(here),
        onCheck: () => openCheck(here),
        onTab: toTab,
      ),
      'General' => GeneralTab(
        source: source,
        whatToShow: WhatToShowCard(session: session),
      ),
      'Security' => SecurityTab(
        connected: source.connection.connected,
        onSaveBackup: () => toTab('Backup & Recovery'),
      ),
      _ => ProfileTab(
        source: source,
        note: note,
        noteLoaded: noteLoaded,
        onTab: toTab,
        onSettings: toOtherPage,
        demoTools: source.demo
            ? DemoToolsCard(session: session, settings: settings)
            : null,
      ),
    };
  }

  /// The rows a phone's Settings shows (F18): each tab, what it's for, and
  /// a chevron.
  Widget settingsList(BuildContext context) => ListenableBuilder(
    listenable: changes,
    builder: (context, _) {
      final problem = source().preferenceError;
      return SectionPage(
        title: 'Settings',
        caption: 'How the app behaves on this device',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (problem != null) ...[
              InlineNotice(problem, tone: NoticeTone.error, live: true),
              SizedBox(height: Space.cardGapOf(context)),
            ],
            // Profile, on top of Settings (9.5).
            if (toOtherPage case final open?) ...[
              SurfaceCard(
                child: ListGroup(
                  leading: true,
                  children: [
                    ListRow(
                      key: const ValueKey('settings-profile'),
                      avatar: ProfileInitial(
                        name: session.profile.name,
                        picture: session.profile.picture,
                        size: Space.xxl,
                      ),
                      title: session.profile.name,
                      subtitle: 'Profile, connection and devices',
                      onTap: open,
                    ),
                  ],
                ),
              ),
              SizedBox(height: Space.cardGapOf(context)),
            ],
            SurfaceCard(
              key: const ValueKey('settings-rows'),
              child: ListGroup(
                leading: true,
                children: [
                  for (final t in settingsRows)
                    ListRow(
                      key: ValueKey('settings-row-$t'),
                      title: t,
                      subtitle: profileCaption(t),
                      leading: switch (t) {
                        'General' => Icons.tune,
                        'Notifications' => Icons.notifications_outlined,
                        'Security' => Icons.lock_outline,
                        'Backup & Recovery' => Icons.restore,
                        _ => Icons.help_outline,
                      },
                      onTap: () {
                        // The same tab again still opens it.
                        if (tab.value == t && tabPage == null) {
                          showTabPage();
                        } else {
                          tab.value = t;
                        }
                      },
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );

  /// One Settings tab as a page over a phone's rows.
  Widget tabBody(BuildContext context, String shown) => ListenableBuilder(
    listenable: changes,
    builder: (context, _) {
      final current = source(context);
      final problem = current.preferenceError;
      final reminders = shown == 'Notifications'
          ? lifeSource(context, session).reminders
          : null;
      final set = reminders == null ? null : setReminders(reminders.rows);
      return SectionPage(
        title: shown,
        caption: set == null
            ? profileCaption(shown)
            : '$set ${set == 1 ? 'reminder' : 'reminders'} set on this device',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (problem != null) ...[
              InlineNotice(problem, tone: NoticeTone.error, live: true),
              SizedBox(height: Space.cardGapOf(context)),
            ],
            if (demo != null &&
                const [
                  'Connection',
                  'Devices',
                  'Backup & Recovery',
                ].contains(shown)) ...[
              DemoStateBar(tab: shown, demo: demo!),
            ],
            body(current, shown, context),
          ],
        ),
      );
    },
  );

  /// A phone's Profile (9.5): This profile, then Connection, Devices and
  /// Backup & Recovery as rows, then the way to Settings. Connection and
  /// Devices open as pages over it.
  Widget profileList(BuildContext context) => ListenableBuilder(
    listenable: changes,
    builder: (context, _) {
      final current = source();
      final problem = current.preferenceError;
      return SectionPage(
        title: 'Profile',
        caption: profileCaption('Profile'),
        child: Column(
          key: const ValueKey('profile-rows'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (problem != null) ...[
              InlineNotice(problem, tone: NoticeTone.error, live: true),
              SizedBox(height: Space.cardGapOf(context)),
            ],
            body(current, 'Profile'),
          ],
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) => !rows
      ? tabbed(context)
      : widget.settingsPage
      ? settingsList(context)
      : profileList(context);

  /// Windows, and Profile everywhere: the tabs.
  Widget tabbed(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([changes, tab]),
    builder: (context, _) {
      final current = source();
      // A tab from the other page falls back to this page's first.
      final shown = tabs.contains(tab.value) ? tab.value : tabs.first;
      final problem = current.preferenceError;
      // The demo's state bar is for Connection, Devices and Backup & Recovery.
      final showing =
          demo != null &&
          const ['Connection', 'Devices', 'Backup & Recovery'].contains(shown);
      // Notifications counts what the tab counts, as Life's header did.
      final reminders = shown == 'Notifications'
          ? lifeSource(context, session).reminders
          : null;
      final set = reminders == null ? null : setReminders(reminders.rows);
      return SectionPage(
        title: widget.settingsPage ? 'Settings' : 'Profile',
        caption: set == null
            ? profileCaption(shown)
            : '$set ${set == 1 ? 'reminder' : 'reminders'} set on this device',
        // The other page, at the end of the heading (9.5).
        actions: [
          if (toOtherPage case final open?)
            widget.settingsPage
                ? _OtherPageButton(
                    key: const ValueKey('settings-profile'),
                    label: '${session.profile.name} · Profile',
                    spoken: 'Profile, ${session.profile.name}',
                    leading: ProfileInitial(
                      name: session.profile.name,
                      picture: session.profile.picture,
                      size: Space.xl,
                    ),
                    onPressed: open,
                  )
                : _OtherPageButton(
                    key: const ValueKey('profile-settings'),
                    label: 'Settings',
                    leading: Icon(
                      Icons.settings_outlined,
                      size: Space.lg,
                      color: CraftTheme.of(context).primary,
                    ),
                    onPressed: open,
                  ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppTabs<String>(
              key: ValueKey(
                widget.settingsPage ? 'settings-tabs' : 'profile-tabs',
              ),
              tabs: [for (final t in tabs) (t, t)],
              selected: shown,
              onSelected: (t) => tab.value = t,
            ),
            SizedBox(height: Space.cardGapOf(context)),
            SwipeTabs<String>(
              tabs: tabs,
              selected: shown,
              onSelected: (t) => tab.value = t,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (problem != null) ...[
                    InlineNotice(problem, tone: NoticeTone.error, live: true),
                    SizedBox(height: Space.cardGapOf(context)),
                  ],
                  if (showing) DemoStateBar(tab: shown, demo: demo!),
                  body(current, shown),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// Windows' way to the other page at the end of Profile's and Settings'
/// heading (9.5): a chip with the picture or the gear, and a chevron.
class _OtherPageButton extends StatelessWidget {
  const _OtherPageButton({
    super.key,
    required this.label,
    required this.leading,
    required this.onPressed,
    this.spoken,
  });
  final String label;
  final String? spoken;
  final Widget leading;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    return TouchArea(
      onTap: onPressed,
      child: Semantics(
        container: true,
        button: true,
        onTap: onPressed,
        label: spoken ?? label,
        excludeSemantics: true,
        child: Pressable(
          onTap: onPressed,
          color: c.surface,
          border: Border.all(color: c.highContrast ? c.text : c.divider),
          child: Container(
            constraints: const BoxConstraints(minHeight: Space.pointerTarget),
            padding: const EdgeInsets.symmetric(
              horizontal: Space.md,
              vertical: Space.xs,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                leading,
                const SizedBox(width: Space.sm),
                Flexible(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                ),
                const SizedBox(width: Space.xs),
                Icon(Icons.chevron_right, size: Space.lg, color: c.secondary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One Settings tab as a page over a phone's rows (0.9, F18).
class _SettingsTabPage extends StatelessWidget {
  const _SettingsTabPage({required this.state, required this.tab});
  final _ProfilePageState state;
  final String tab;
  @override
  Widget build(BuildContext context) => state.tabBody(context, tab);
}
