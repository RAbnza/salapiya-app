import 'package:flutter/material.dart';

import '../app/demo_routes.dart';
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
    WidgetsBinding.instance.addPostFrameCallback((_) => loadNote());
    demo?.addListener(loadNote);
    tab.addListener(forgetNote);
  }

  /// A demo action's note belongs to the tab it happened on.
  void forgetNote() => demo?.note = null;

  @override
  void dispose() {
    demo?.removeListener(loadNote);
    tab.removeListener(forgetNote);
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

  ProfileSource source() => profileSource(
    context,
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

  void openSave() => openDemoPage<void>(
    context,
    BackupSavePage(
      source: source(),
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

  void openCheck() => openDemoPage<void>(
    context,
    BackupCheckPage(source: source()),
    'profile/backup-check',
    title: 'Check a backup',
  );

  Widget body(ProfileSource source, String shown) {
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
      'Notifications' => switch (UpdateScope.maybeOf(context)) {
        null => LifeRemindersTab(
          source: lifeSource(context, session),
          hub: lifeHubOf(session),
        ),
        // Updates last, the whole width (0.8).
        final updates => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LifeRemindersTab(
              source: lifeSource(context, session),
              hub: lifeHubOf(session),
            ),
            SizedBox(height: Space.cardGapOf(context)),
            UpdatesCard(updates: updates),
          ],
        ),
      },
      'Connection' => ConnectionTab(
        source: source,
        backupSaved: backupSaved,
        onSaveBackup: openSave,
        current: this.source,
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
        onSave: openSave,
        onCheck: openCheck,
        onTab: toTab,
      ),
      'General' => GeneralTab(
        source: source,
        whatToShow: WhatToShowCard(session: session),
      ),
      _ => ProfileTab(
        source: source,
        note: note,
        noteLoaded: noteLoaded,
        onTab: toTab,
        demoTools: source.demo
            ? DemoToolsCard(session: session, settings: settings)
            : null,
      ),
    };
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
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
