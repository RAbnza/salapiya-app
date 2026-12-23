import 'dart:async' show Completer, unawaited;
import 'dart:io' show Platform;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system/craft.dart';
import '../design_system/kit/kit.dart';
import '../design_system/measured_layout.dart';
import '../design_system/theme.dart';
import '../gallery/settings.dart';
import '../prototype/fixtures.dart';
import '../prototype/scenarios.dart';
import 'app_lock.dart';
import 'app_tour.dart';
import 'demo_routes.dart';
import 'getting_started.dart';
import 'history_data.dart';
import 'history_page.dart';
import 'launch_actions.dart';
import 'overview.dart';
import 'overview_home.dart' show lifeChosen;
import 'previews.dart';
import 'profile_utilities.dart';
import 'release_identity.dart' show salapiyaReleaseVersion;
import 'release_notes.dart' show ReleaseNotes;
import 'release_notes_views.dart';
import 'section_tours.dart';
import 'tour_sample.dart';
import 'shell_navigation.dart';
import 'shell_tools.dart';
import 'title_bar.dart';
import 'update_controller.dart';
import 'updates.dart';
import '../features/finance/contracts/financial_models.dart';
import '../features/finance/presentation/financial_editor.dart';
import '../features/finance/presentation/money_screen.dart';
import '../features/finance/presentation/debts_screen.dart';
import '../features/finance/presentation/shared_screen.dart';
import '../features/life/presentation/life_screen.dart';
import '../features/life/application/life_controller.dart';
import '../local/local_runtime.dart';
import '../local/local_finance_controller.dart';
import '../finance/demo_book.dart';
import '../finance/debt_screen.dart' show debtsTabsShown;
import '../finance/finance_screen.dart';
import '../finance/money_editor.dart';
import '../life/life_controller.dart';
import '../life/life_domain.dart' show LifeType;
import '../life/life_cards.dart' show lifeDetails, lifeIcon;
import '../life/life_hub.dart';
import '../life/career_forms.dart' show openApplicationForm;
import '../life/progress_forms.dart' show openEntryForm;
import '../life/groceries_forms.dart' show openAddToGroceries;
import '../life/groceries_source.dart' show groceriesOf, groceriesShown;
import '../life/groceries_tab.dart' show openGroceryList;
import '../life/meals_forms.dart' show openLogFood;
import '../life/meals_tab.dart' show addDish;
import '../local/finance_domain.dart' show civilToday;
import '../profile/picture_chooser.dart';
import '../profile/picture_view.dart' show EditablePicture;
import '../profile/profile_data.dart' show settingsTabs;
import '../profile/profile_source.dart' show pictureSaver;
import '../profile/what_to_show.dart' show sectionsOff;
import '../shared/group_lists_tab.dart' show openPlanPage, planOverMonths;
import '../shared/group_polls_tab.dart' show GroupPollFlows;
import '../shared/group_tool_forms.dart' show GroupToolFlows;
import '../shared/group_tools.dart'
    show GroupTool, groupTabGroups, groupTabs, groupTools;
import '../shared/join_codes.dart' show openClaims;
import '../shared/shared_hub.dart';
import '../shared/shared_cards.dart' show confirmedForIcon;
import '../shared/shared_data.dart' show personLabel;
import '../shared/shared_pages.dart' show SharedFlows, unopenedForMe;

/// A create action: a fixed key (it also names the route, `action/<key>`),
/// the glossary label, and an icon.
typedef NewItem = (String key, String label, IconData icon);

/// Create actions under one heading. A section with a single group shows no
/// heading (§2 App shell).
typedef NewGroup = ({String? heading, List<NewItem> items});

class SalapiyaShell extends StatefulWidget {
  const SalapiyaShell({super.key, required this.settings, this.session});
  final GallerySettings settings;
  final PrototypeSession? session;
  @override
  State<SalapiyaShell> createState() => _SalapiyaShellState();
}

class _SalapiyaShellState extends State<SalapiyaShell> {
  /// Closes a page or form pushed in the content while a guided tour runs.
  final tourGuard = TourRouteGuard();

  @override
  void initState() {
    super.initState();
    // The demo build's own book (16.7), opened at launch so its forms are
    // the real ones by the time they're tapped.
    if (const bool.fromEnvironment('SALAPIYA_DEMO') && !session.production) {
      DemoBook.ensure(session);
    }
    final life = lifeHubOf(session);
    life.openTab = (tab) =>
        navigation.select(AppDestination.life, tab: lifeTab(tab));
    life.openSettings = openSettings;
    life.openProfile = (tab) => _openPage(false, tab);
    navigation.places[AppDestination.shared] = () {
      final source = sharedHub.own();
      if (source.groups.length < 2 && !sharedHub.choosing) return null;
      return (
        label: sharedHub.group(source)?.name,
        home: sharedHub.showChooser,
      );
    };
    navigation.openHistory = (part, scope, query) {
      history.show(
        scope: HistoryScope.values.where((s) => s.label == scope).firstOrNull,
        query: query,
      );
      navigation.select(AppDestination.history, tab: part ?? 'All');
    };
    history.openGroup = (group) {
      sharedHub.choose(group);
      navigation.select(AppDestination.shared, tab: 'History');
    };
    if (updates case final u?) {
      // Once a day at most, when the app opens or comes back.
      _returns = AppLifecycleListener(onResume: u.checkIfDue);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) u.start();
      });
    }
    AppLock.instance.addListener(lockChanged);
    // A section's first-time tour offer (1.0) waits on all of these.
    AppLock.instance.addListener(scheduleOffer);
    TourGate.listenable.addListener(scheduleOffer);
    navigation.addListener(scheduleOffer);
    session.addListener(scheduleOffer);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      LaunchActions.instance.addListener(launchArrived);
      runLaunch();
      final life = session.life;
      if (life is DurableLifeController && life.device != null) {
        life.device!.navigate = (item) {
          if (!mounted) return;
          openedAtLaunch = true;
          // A reminder tapped while locked opens once unlocked (0.9, §1).
          if (AppLock.instance.locked) {
            AppLock.instance.whenUnlocked(
              () => life.device?.navigate?.call(item),
            );
            return;
          }
          if (item == null) {
            lifeHubOf(session)
                .setProblem('This changed, so its reminder no longer applies.');
            navigation.select(AppDestination.life, tab: lifeTab('Calendar'));
            return;
          }
          openLifeSource(
            navigation.navigatorKey.currentContext ?? context,
            session,
            item,
          );
        };
        life.device!.openPendingTap();
      }
      unawaited(
        whatsNewAtLaunch().whenComplete(() {
          // What's new, when due, is open by the next frame (1.0).
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            whatsNewChecked = true;
            maybeAskTour();
            scheduleOffer();
          });
        }),
      );
    });
    session.addListener(maybeAskTour);
  }

  /// What's new has been looked at, and shown when it was due.
  bool whatsNewChecked = false;
  bool askingTour = false;

  /// "Want a quick look around?" (1.0): once, for a profile made a moment
  /// ago (`offerTour`), after What's new, once unlocked, and only while
  /// nothing is over the shell (Connect to Google, a sheet). Called again
  /// when any of those changes.
  void maybeAskTour() {
    if (askingTour || !session.offerTour || !whatsNewChecked || !mounted) {
      return;
    }
    if (session.tourSeen(tourAskedMark)) {
      session.offerTour = false;
      return;
    }
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    askingTour = true;
    AppLock.instance.whenUnlocked(() => unawaited(askTour()));
  }

  Future<void> askTour() async {
    final route = ModalRoute.of(context);
    if (!mounted || !session.offerTour || !(route?.isCurrent ?? true)) {
      askingTour = false;
      return;
    }
    // Asked is asked, whatever the answer, so it never comes back.
    session.offerTour = false;
    session.markTourSeen(tourAskedMark);
    final show = await askForTour(context);
    askingTour = false;
    if (show && mounted) {
      await startAppTour();
    } else {
      scheduleOffer();
    }
  }

  /// The section showing its first-time tour offer on this visit (1.0,
  /// milestone 3). Its mark was saved as it showed, so it isn't offered
  /// again; leaving the section takes the notice away.
  AppDestination? offering;
  bool offerQueued = false;

  void scheduleOffer() {
    if (offerQueued || !mounted) return;
    offerQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      offerQueued = false;
      checkOffer();
    });
  }

  /// Offers the section on screen its tour, the first time it opens: only a
  /// profile made on 1.0 (`ask` in its marks; a restored, downloaded or
  /// updated one has none), never during a tour, the first-run question,
  /// What's new, the lock screen or under a page.
  void checkOffer() {
    if (!mounted) return;
    final here = navigation.destination;
    // Leaving Groups takes the Plan tour's offer away.
    if (here != AppDestination.shared) planOffer = false;
    if (offering == here) return;
    // Left the section: its notice goes, and the next may be due.
    if (offering != null) setState(() => offering = null);
    final id = SectionTours.of(here);
    if (id == null ||
        !session.tourSeen(tourAskedMark) ||
        session.tourSeen(id) ||
        TourGate.running ||
        startingTour ||
        session.offerTour ||
        askingTour ||
        !whatsNewChecked ||
        AppLock.instance.locked ||
        navigation.hasPages ||
        !(ModalRoute.of(context)?.isCurrent ?? true)) {
      return;
    }
    // Offered is offered, whatever the answer (picked 21 Dec).
    session.markTourSeen(id);
    setState(() => offering = here);
  }

  /// The offer's Show me or Not now.
  void answerOffer(AppDestination section, bool show) {
    setState(() => offering = null);
    if (!show) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(startSectionTour(section));
    });
  }

  /// A shortcut, an invite link or a tapped reminder opened something at
  /// launch, so What's new waits for the next open (0.9, §15).
  bool openedAtLaunch = false;

  /// What's new after an update (0.9, §15): once per profile on this device,
  /// on a real profile, after App lock is unlocked. A new profile starts
  /// marked, so it sees nothing.
  Future<void> whatsNewAtLaunch() async {
    final local = this.local;
    if (local == null) return;
    final ({List<ReleaseNotes> notes, String? since}) due;
    try {
      due = await whatsNewDue(
        DeviceUpdateStore(local.localFinance.store),
        skip: () => openedAtLaunch,
      );
    } catch (_) {
      return;
    }
    showWhatsNewUnlocked(
      () => mounted ? navigation.navigatorKey.currentContext ?? context : null,
      due.notes,
      store: DeviceUpdateStore(local.localFinance.store),
      since: due.since,
    );
  }

  late final PrototypeSession session = widget.session ?? PrototypeSession();
  final navigation = ShellNavigation();

  /// The updater (0.8, 3.19): a real profile on Android or Windows only, so
  /// never the demo, and never under `flutter test`, whose shells give
  /// their own.
  late final UpdateController? updates = _makeUpdates();
  AppLifecycleListener? _returns;
  UpdateController? _makeUpdates() {
    final local = this.local, platform = currentUpdatePlatform;
    if (local == null ||
        platform == null ||
        Platform.environment.containsKey('FLUTTER_TEST')) {
      return null;
    }
    final store = local.localFinance.store;
    final updates = UpdateController(
      checker: UpdateChecker(
        store: DeviceUpdateStore(store),
        platform: platform,
        arm64: platform == UpdatePlatform.android && runsArm64,
      ),
      online: () => session.syncLabel != 'Waiting for connection',
    );
    updates.lastBackup = store.lastBackup;
    updates.waiting = () =>
        local.pendingCount + local.runtime.connected.sharedPendingCount;
    updates.openBackup = () => openSettings('Backup & Recovery');
    updates.flush = local.runtime.flushPreferences;
    updates.closeData = local.runtime.close;
    updates.host = () => navigation.navigatorKey.currentContext;
    return updates;
  }

  /// Outlives the section's screen, which is keyed on its tab, so the group
  /// on show and its records survive a change of tab.
  late final sharedHub = SharedHub(session)
    ..openConnection = () => utilities('Connection');

  /// History's index and what its section shows; also read by the Windows
  /// Overview's Recent and by search.
  late final history = HistoryFeed(session, sharedHub);

  /// Android has no Overview (R11): its dock starts at Money, the app opens
  /// there and Back lands there. Since 16.6 (R19) What to show can turn
  /// Money, Debts and Life off while they hold nothing; with Money off a
  /// phone opens on the first section that's on: Groups when it was chosen,
  /// then Life. Worked out on every build, so a section comes
  /// back as soon as it's turned on or holds something.
  void placeSections() {
    final desktop = isDesktop(context);
    final off = sectionsOff(session);
    navigation
      ..hidden = {if (!desktop) AppDestination.overview, ...off}
      ..home = desktop
          ? AppDestination.overview
          : !off.contains(AppDestination.money)
          ? AppDestination.money
          // The first section that's on (16.6 review): Groups when chosen,
          // then Life, then Groups.
          : (session.show?.contains('groups') ?? false) ||
                off.contains(AppDestination.life)
          ? AppDestination.shared
          : AppDestination.life;
    if (navigation.hidden.contains(navigation.destination)) {
      navigation.destination = navigation.home;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    placeSections();
    // Whatever was over the shell has closed: the question may be due (1.0).
    if (ModalRoute.of(context)?.isCurrent ?? false) {
      WidgetsBinding.instance.addPostFrameCallback((_) => maybeAskTour());
      scheduleOffer();
    }
  }

  final scrolls = [for (final _ in AppDestination.values) ScrollController()];
  final newMenu = MenuController();
  final newFirstItem = FocusNode(debugLabel: 'New menu first item');
  bool? expanded;
  bool opening = false;
  double dockHeight = 0;
  void launchArrived() =>
      WidgetsBinding.instance.addPostFrameCallback((_) => runLaunch());

  /// Lock now shows in the profile menu only while the lock is on.
  late bool lockOn = AppLock.instance.enabled;
  void lockChanged() {
    if (mounted && AppLock.instance.enabled != lockOn) {
      setState(() => lockOn = AppLock.instance.enabled);
    }
  }

  /// Launcher shortcuts (0.8, S9): the waiting one, once the shell is up.
  /// Each opens what the + would; before the first download Log expense
  /// isn't offered, so Money opens instead.
  void runLaunch() {
    if (!mounted) return;
    // A shortcut or an invite link that came while locked waits (0.9, §1).
    if (AppLock.instance.locked) {
      AppLock.instance.whenUnlocked(runLaunch);
      return;
    }
    NewItem? item(AppDestination d, String label) =>
        newItemsFor(d).where((i) => i.$2 == label).firstOrNull;
    // An invite link (16.6): Groups, then Join with a code filled in.
    if (LaunchActions.instance.takeJoin() case final code?) {
      openedAtLaunch = true;
      navigation.select(AppDestination.shared);
      SharedFlows(sharedHub).joinGroup(
        navigation.navigatorKey.currentContext ?? context,
        code: code,
      );
    }
    final action = LaunchActions.instance.take();
    if (action != null) openedAtLaunch = true;
    switch (action) {
      case null:
        return;
      case LaunchAction.logExpense:
        navigation.select(AppDestination.money);
        if (item(AppDestination.money, 'Log expense') case final i?) runNew(i);
      case LaunchAction.groceries:
        openGroceries();
      case LaunchAction.addTask:
        final i = item(AppDestination.life, 'Add task');
        i == null ? navigation.select(AppDestination.life) : runNew(i);
    }
  }

  @override
  void dispose() {
    _returns?.dispose();
    updates?.dispose();
    LaunchActions.instance.removeListener(launchArrived);
    AppLock.instance.removeListener(lockChanged);
    session.removeListener(maybeAskTour);
    session.removeListener(scheduleOffer);
    AppLock.instance.removeListener(scheduleOffer);
    TourGate.listenable.removeListener(scheduleOffer);
    final life = session.life;
    if (life is DurableLifeController) life.device?.navigate = null;
    for (final controller in scrolls) {
      controller.dispose();
    }
    navigation.dispose();
    newFirstItem.dispose();
    history.dispose();
    sharedHub.dispose();
    profileTab.dispose();
    settingsTab.dispose();
    if (widget.session == null) session.dispose();
    super.dispose();
  }

  void select(AppDestination destination) => navigation.select(destination);

  /// The current section chosen again (16.6): the dock on Android, the
  /// sidebar's row on Windows. It goes straight to the section's start,
  /// without asking: its first shown tab (History's All), Groups' chooser
  /// when there are two or more groups, and the top of the page. Pages close
  /// first, and one that refuses (an unsaved form's exit guard) keeps me
  /// where I am.
  Future<void> toStart(AppDestination destination) async {
    if (navigation.hasPages && !await navigation.closePages()) return;
    if (destination == AppDestination.shared &&
        navigation.places[destination]?.call() != null &&
        !sharedHub.choosing) {
      sharedHub.showChooser();
    }
    await navigation.select(destination, tab: startOf(destination));
    await toTop(destination);
  }

  /// [destination]'s page scrolled to the top.
  Future<void> toTop(AppDestination destination) async {
    final scroll = scrolls[destination.index];
    if (mounted && scroll.hasClients && scroll.offset > 0) {
      final time = Motion.of(context, Motion.medium);
      time == Duration.zero
          ? scroll.jumpTo(0)
          : await scroll.animateTo(0, duration: time, curve: Motion.enter);
    }
  }

  /// Away from [destination]'s start: another tab, a group open among two or
  /// more, a page open, or scrolled down.
  bool awayFromStart(AppDestination destination) {
    if (navigation.destination != destination) return false;
    final start = startOf(destination);
    final scroll = scrolls[destination.index];
    return navigation.hasPages ||
        (start != null && navigation.tab != null && navigation.tab != start) ||
        (destination == AppDestination.shared &&
            !sharedHub.choosing &&
            navigation.places[destination]?.call() != null) ||
        (scroll.hasClients && scroll.offset > 0);
  }

  /// The dock: the current section again goes to its start.
  void dockSelect(AppDestination destination) =>
      destination == navigation.destination
      ? unawaited(toStart(destination))
      : select(destination);

  /// [tab] if Life shows it on this device, or else the first tab it shows.
  String lifeTab(String tab) {
    final shown = lifeShownTabs(lifeHubOf(session));
    return shown.contains(tab) ? tab : shown.first;
  }

  /// [tab] if [destination] shows it (What to show), or else the first tab
  /// it shows, so a link to a tab that's turned off still lands somewhere.
  String? shownTab(AppDestination destination, String? tab) =>
      switch (destination) {
        AppDestination.money when tab != null =>
          moneyShownTabs(session).contains(tab)
              ? tab
              : moneyShownTabs(session).first,
        AppDestination.life when tab != null => lifeTab(tab),
        _ => tab,
      };

  /// The bell's Coming up: [LifeSource.comingUp], the one list Money's
  /// Needs you line counts too, with amounts as Hide amounts says. Read when
  /// the panel opens.
  List<ComingNotice> coming() {
    final context = navigation.navigatorKey.currentContext ?? this.context;
    final source = lifeSource(context, session);
    return [
      for (final r in source.comingUp())
        ComingNotice(
          r.title,
          icon: lifeIcon(r),
          detail: detailLine(lifeDetails(context, r)),
          late: r.late,
          amount: r.money && r.amount != null ? source.amount(r.amount!) : null,
          onTap: () => source.actions.openRow(r),
        ),
    ];
  }

  /// Life › Calendar, on today.
  void openCalendar() {
    lifeHubOf(session).select(civilToday());
    navigation.select(AppDestination.life, tab: lifeTab('Calendar'));
  }

  /// Opens [page] in the content area, so the Windows sidebar stays.
  Future<void> open(Widget page, String name, {String? title}) async {
    final content = navigation.navigatorKey.currentContext;
    if (opening || content == null) return;
    opening = true;
    try {
      await openDemoPage<void>(content, page, name, title: title);
    } finally {
      opening = false;
    }
  }

  /// Overview links go to the section and tab that hold the source.
  void source(PreviewSource source) {
    if (source == PreviewSource.settlement) sharedHub.focusWaiting();
    final tab = switch (source) {
      PreviewSource.accounts => 'Accounts',
      PreviewSource.activity => 'Activity',
      PreviewSource.cards => 'Cards',
      PreviewSource.planning || PreviewSource.electricity => 'Planning',
      PreviewSource.reports => 'Reports',
      PreviewSource.debt || PreviewSource.debtHistory => null,
      PreviewSource.group => 'Bills',
      PreviewSource.settlement => 'Payments',
      PreviewSource.privateReview => 'My Records',
      PreviewSource.task => 'Tasks',
      PreviewSource.learning => 'Learning',
      PreviewSource.books => 'Books',
      PreviewSource.career => 'Career',
      PreviewSource.agenda => 'Calendar',
    };
    navigation.select(
      source.destination,
      tab: shownTab(source.destination, tab),
    );
  }

  /// The tab Profile shows, and the tab Settings shows.
  final profileTab = ValueNotifier('Profile');
  final settingsTab = ValueNotifier('General');

  /// Opens Profile on [section]: who this profile is and where its data is.
  void utilities([String section = 'Profile']) => _openPage(false, section);

  /// Opens Settings on [section]: how the app behaves on this device. With
  /// none, Windows opens on General and a phone on its list of rows (F18),
  /// where a section opens as a page over the rows.
  void openSettings([String? section]) =>
      _openPage(true, section ?? (isDesktop(context) ? 'General' : ''));

  /// If the page is already on top, it moves to [section] and doesn't open a
  /// second copy. The two pages don't stack: the other one closes first,
  /// with a phone's Settings section open over its rows.
  Future<void> _openPage(bool settingsPage, String section) async {
    final name = settingsPage ? 'settings' : 'profile';
    final other = settingsPage ? 'profile' : 'settings';
    bool of(String? page, String n) => page == n || '$page'.startsWith('$n/');
    (settingsPage ? settingsTab : profileTab).value = section;
    final names = [for (final p in navigation.pages) p.name];
    final top = names.lastOrNull;
    if (of(top, name)) {
      // On a phone no section means Settings' rows, and Profile means
      // Profile's rows (9.5): a page open over them closes.
      final list = settingsPage ? section.isEmpty : section == 'Profile';
      if (list && top != name) {
        navigation.navigatorKey.currentState?.pop();
      }
      return;
    }
    if (of(top, other)) {
      final first = names.indexWhere((n) => of(n, other));
      for (var i = first; i < names.length; i++) {
        navigation.navigatorKey.currentState?.pop();
      }
      // [open] holds until its page has finished closing, which takes the
      // page's exit transition; the other page is gone, so this one can open.
      await Future<void>.delayed(Duration.zero);
      if (!mounted) return;
      opening = false;
    }
    await open(
      ProfileUtilities(
        settings: widget.settings,
        session: session,
        settingsPage: settingsPage,
        tab: settingsPage ? settingsTab : profileTab,
        hub: sharedHub,
        goTo: (destination, tab) =>
            navigation.select(destination, tab: shownTab(destination, tab)),
        // A link to the other page's tab swaps pages; "Settings" is its
        // start, and "Profile" Profile's (9.5).
        onOtherPage: (tab) => tab == 'Settings'
            ? openSettings()
            : settingsTabs.contains(tab)
            ? openSettings(tab)
            : utilities(tab),
      ),
      name,
      title: settingsPage ? 'Settings' : 'Profile',
    );
  }

  LocalSession? get local =>
      session is LocalSession ? session as LocalSession : null;

  /// The app tour (1.0) on the section on screen, in the steps this
  /// platform and width have. Marked seen in the profile when it ends.
  Future<TourEnd> startAppTour() {
    if (offering != null) setState(() => offering = null);
    final desktop = isDesktop(context);
    final rail = desktop && WidthClass.of(context) != WidthClass.compact;
    final off = sectionsOff(session);
    return startTour(
      navigation.navigatorKey.currentContext ?? context,
      appTour(
        desktop: desktop,
        sheetProfile: !rail,
        shown: navigation.shown,
        groupsOnly: off.containsAll(const {
          AppDestination.money,
          AppDestination.debts,
          AppDestination.life,
        }),
      ),
      marks: session,
    );
  }

  /// The Overview keeps its tab itself, so a section tour brings it back to
  /// Summary by building it anew.
  int overviewStart = 0;

  /// The tab the Overview opens on when it's built anew: where a tour
  /// started, when it ends (picked 22 Dec). Null is Summary.
  String? overviewTab;

  /// The tab a section that keeps its own shows (the Overview's), by label.
  final currentTabs = <AppDestination, String>{};

  /// [section]'s tab now, by label: where a tour started.
  String? tabNow(AppDestination section) => section == AppDestination.overview
      ? currentTabs[section]
      : navigation.tabOf(section);

  /// The tab [section]'s tour button can tour on its own, by its chapter:
  /// once the section's tour has been seen (finished, skipped or offered),
  /// and only where the tab is a chapter of it (picked 22 Dec). Groups'
  /// own list of groups is "Your groups"; a profile with no group has only
  /// the whole tour.
  String? tabChapter(AppDestination section) {
    final id = SectionTours.of(section);
    if (id == null || !session.tourSeen(id)) return null;
    final tab = tabNow(section);
    final own = sharedHub.own();
    final chapter = switch (section) {
      AppDestination.shared =>
        own.groups.isEmpty
            ? null
            : sharedHub.group(own) == null
            ? 'Your groups'
            : tab,
      AppDestination.money when tab != null => tabLabel(
        tab,
        short: !isDesktop(context),
      ),
      _ => tab,
    };
    if (chapter == null) return null;
    return sectionTour(section).steps.any((s) => s.chapter == chapter)
        ? chapter
        : null;
  }

  /// The tabs a section reports it shows, for its tour's words (the
  /// Overview's).
  final shownTabs = <AppDestination, List<String>>{};

  /// [section]'s tour button (1.0): its own tour, from its first tab at the
  /// top, or [chapter]'s alone from the tab I'm on (picked 22 Dec), and
  /// back on the tab I started from when it ends. While it runs the section
  /// shows the sample (`TourSample`), loaded before the write gate turns on.
  Future<void> startSectionTour(
    AppDestination section, {
    String? chapter,
  }) async {
    if (SectionTours.of(section) == null) return;
    if (TourGate.running || startingTour) return;
    if (offering != null) setState(() => offering = null);
    // No offer pops in while the section moves to its start.
    startingTour = true;
    final from = tabNow(section);
    final restoreHistory = navigation.keepHistory();
    final TourEnd end;
    try {
      await TourSample.prepare();
      if (!mounted) return;
      // The section as it is first: an empty one's lead points at where to
      // start, and its Show me turns the sample on (picked 21 Dec). One with
      // records has no lead, so the sample shows as the tour starts.
      if (!await toSectionStart(section, tab: chapter == null ? null : from)) {
        return;
      }
      final lead = sectionLead(
        section,
        start: groupsStart(),
        onShow: () {
          // The Groups tour opens on the sample's groups; a tab's tour
          // inside a group, on the sample's Household.
          sharedHub.sampleChoosing =
              section == AppDestination.shared &&
              (chapter == null || chapter == 'Your groups');
          TourSample.show();
        },
      );
      final tour = sectionTour(section);
      end = await startTour(
        navigation.navigatorKey.currentContext ?? context,
        withLead(chapter == null ? tour : tabTour(tour, chapter), lead),
        marks: session,
      );
    } finally {
      startingTour = false;
      // However the tour ended, the profile's own records come back.
      TourSample.hide();
    }
    if (mounted && end != TourEnd.empty) {
      await toSectionStart(section, tab: from);
      if (mounted) restoreHistory();
    }
  }

  bool startingTour = false;

  /// The Plan tour (1.0, milestone 4): Groups' sample, from its first tab
  /// at the top, the pages closed (a plan's own page too). When it ends I'm
  /// back where I started it, the section and tab, and [reopen] opens the
  /// plan's page again (picked 22 Dec; it used to end on Groups' list).
  Future<void> startPlanTour([TourReopen? reopen]) async {
    // Without a page to come back to it's the Plans tab: its own tour, the
    // same steps the Groups tour has there (picked 22 Dec).
    if (reopen == null) {
      planOffer = false;
      return startSectionTour(AppDestination.shared, chapter: 'Plans');
    }
    if (TourGate.running || startingTour) return;
    if (offering != null) setState(() => offering = null);
    planOffer = false;
    startingTour = true;
    final section = navigation.destination;
    final from = tabNow(section);
    final restoreHistory = navigation.keepHistory();
    final TourEnd end;
    try {
      await TourSample.prepare();
      if (!mounted) return;
      // My plan's page closes and the sample's House renovation opens where
      // it was, so the tour starts inside a plan.
      if (!await toSectionStart(section, tab: from) || !mounted) return;
      sharedHub.sampleChoosing = false;
      TourSample.show();
      final sample = sharedHub.group(sharedHub.source());
      final plan = sample == null ? null : planOverMonths(sharedHub, sample);
      final page = navigation.navigatorKey.currentContext;
      if (sample == null || plan == null || page == null || !page.mounted) {
        return;
      }
      openPlanPage(page, sharedHub, sample, plan);
      await opened();
      if (!mounted) return;
      end = await startTour(
        navigation.navigatorKey.currentContext ?? context,
        planTour(desktop: isDesktop(context), grid: tourGrid()),
        marks: session,
      );
      // The sample's page closes while it still shows the sample.
      await closeAll();
    } finally {
      startingTour = false;
      TourSample.hide();
    }
    if (mounted && end != TourEnd.empty) {
      if (!await toSectionStart(section, tab: from)) return;
      restoreHistory();
      final page = navigation.navigatorKey.currentContext;
      if (page != null && page.mounted) reopen(page);
    }
  }

  /// The Plan tour's offer shows on the Plans tab or a plan's page, the
  /// first time either opens, under the same rules as a section's; it stays
  /// until it's answered or I leave Groups.
  bool planOffer = false;

  bool planOfferDue() =>
      planOffer ||
      (session.tourSeen(tourAskedMark) &&
          !session.tourSeen(SectionTours.plan) &&
          !TourGate.running &&
          !TourSample.on &&
          !startingTour &&
          !session.offerTour &&
          !askingTour &&
          !AppLock.instance.locked);

  void planOffered() {
    if (planOffer) return;
    planOffer = true;
    session.markTourSeen(SectionTours.plan);
  }

  void answerPlanOffer(bool show, [TourReopen? reopen]) {
    planOffer = false;
    if (!show) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(startPlanTour(reopen));
    });
  }

  /// The sections' content width, as last laid out, for a section tour's
  /// steps.
  double contentWidth = 0;

  /// The page just opened, there and laid out.
  Future<void> opened() async {
    final routes = navigation.pageRoutes;
    final top = routes.isEmpty ? null : routes.last;
    final motion = top is TransitionRoute ? top.animation : null;
    if (motion != null && motion.status != AnimationStatus.completed) {
      final done = Completer<void>();
      void status(AnimationStatus s) {
        if (s == AnimationStatus.completed && !done.isCompleted) {
          done.complete();
        }
      }

      motion.addStatusListener(status);
      await done.future.timeout(const Duration(seconds: 2), onTimeout: () {});
      motion.removeStatusListener(status);
    }
    for (var i = 0; i < 2; i++) {
      WidgetsBinding.instance.scheduleFrame();
      await WidgetsBinding.instance.endOfFrame;
    }
  }

  /// Every page closed, and gone.
  Future<void> closeAll() async {
    final closing = [
      for (final route in navigation.pageRoutes)
        if (route is TransitionRoute) route.completed,
    ];
    if (!await navigation.closePages()) return;
    await Future.wait(closing);
  }

  /// [section]'s first tab, or [tab], at the top, with the pages closed,
  /// built and laid out. False when a page refused to close or I went
  /// elsewhere. Unlike the section's own start, a group I have open stays
  /// open: the tours show the sample's groups themselves.
  Future<bool> toSectionStart(AppDestination section, {String? tab}) async {
    final closing = [
      for (final route in navigation.pageRoutes)
        if (route is TransitionRoute) route.completed,
    ];
    if (!await navigation.closePages()) return false;
    await Future.wait(closing);
    if (!mounted) return false;
    if (section == AppDestination.overview) {
      setState(() {
        overviewStart++;
        overviewTab = tab;
      });
    }
    await navigation.select(section, tab: tab ?? startOf(section));
    await toTop(section);
    for (var i = 0; i < 2; i++) {
      WidgetsBinding.instance.scheduleFrame();
      await WidgetsBinding.instance.endOfFrame;
    }
    return mounted && navigation.destination == section;
  }

  /// The tour of [section] in the steps this platform and What to show
  /// leave.
  GuidedTour sectionTour(AppDestination section) {
    final desktop = isDesktop(context);
    final off = sectionsOff(session);
    // The layout a tab will have, since a tab not open yet can't be measured:
    // the cards' grid, and Polls & Questions and Notes beside their list.
    final grid = tourGrid();
    final split = !narrowAt(context, contentWidth, rowBase * 2);
    return switch (section) {
      AppDestination.money => moneyTour(
        desktop: desktop,
        shown: moneyShownTabs(session),
      ),
      AppDestination.debts => debtsTour(desktop: desktop),
      AppDestination.overview => overviewTour(
        shown: shownTabs[AppDestination.overview] ?? const [],
        life: {
          for (final t in lifeTabs)
            if (lifeChosen(session, t)) t,
        },
        moneyOff: off.contains(AppDestination.money),
      ),
      AppDestination.life => lifeTour(
        desktop: desktop,
        shown: lifeShownTabs(lifeHubOf(session)),
        grid: grid,
      ),
      AppDestination.shared => groupsTour(
        desktop: desktop,
        grid: grid,
        split: split,
      ),
      _ => historyTour(desktop: desktop, parts: historyParts(session)),
    };
  }

  /// Whether the sections' cards will sit in a grid (`DashboardGrid`, a
  /// step down at large text), for a tour's steps.
  bool tourGrid() {
    final scale = MediaQuery.textScalerOf(context).scale(1);
    return (scale >= 1.5 ? contentWidth / 1.5 : contentWidth) >=
        DashboardGrid.two;
  }

  /// Where the profile stands with its own groups, for the Groups tour's
  /// lead.
  GroupsStart groupsStart() {
    final own = sharedHub.own();
    return own.groups.isNotEmpty
        ? GroupsStart.own
        : own.connected
        ? GroupsStart.none
        : GroupsStart.signIn;
  }

  /// Help's "Take the tour again": the pages close (Settings, a phone's
  /// Settings rows and Help), and once they've gone the app tour starts on
  /// the section under them. A page that refuses to close keeps me there.
  Future<void> replayTour() async {
    final closing = [
      for (final route in navigation.pageRoutes)
        if (route is TransitionRoute) route.completed,
    ];
    if (!await navigation.closePages()) return;
    await Future.wait(closing);
    if (!mounted) return;
    await startAppTour();
  }

  /// Settings' doors at the end of the profile sheet (Android and Windows
  /// below 600). On Windows the sidebar footer has Settings and Help, and Go
  /// to has them all. The demo has no Backup & Recovery row, as before.
  List<SidebarLink> get settingsLinks => [
    (
      label: 'Settings',
      icon: Icons.settings_outlined,
      onSelected: openSettings,
    ),
    if (local != null)
      (
        label: 'Backup & Recovery',
        icon: Icons.restore,
        onSelected: () => openSettings('Backup & Recovery'),
      ),
    (
      label: 'Help',
      icon: Icons.help_outline,
      onSelected: () => openSettings('Help'),
    ),
  ];

  /// Android, and Windows below 600: the profile button's sheet. The profile
  /// on top, then the same doors as the Windows profile menu and the sidebar
  /// footer.
  Future<void> profileSheet() async {
    final chosen = await showAppSheet<SidebarLink>(
      context,
      // The picture and the name head the sheet (picked 24 November).
      title: '',
      body: Builder(
        builder: (sheet) {
          final text = Theme.of(sheet).textTheme;
          ListRow row(SidebarLink link) => ListRow(
            key: ValueKey('profile-menu-${link.label}'),
            title: link.label,
            leading: link.icon,
            onTap: () => Navigator.pop(sheet, link),
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Centred, a picture's size. Tapping it, with its pencil,
              // opens the chooser over the sheet (picked 26 November).
              Center(
                child: ListenableBuilder(
                  listenable: session.profile,
                  builder: (sheet, _) => EditablePicture(
                    key: const ValueKey('profile-sheet-change-picture'),
                    pictureKey: const ValueKey('profile-sheet-picture'),
                    name: session.profile.name,
                    picture: session.profile.picture,
                    onTap: () => showPictureChooser(
                      sheet,
                      name: session.profile.name,
                      current: session.profile.picture,
                      save: pictureSaver(session),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: Space.sm),
              Semantics(
                header: true,
                child: Text(
                  session.profile.name,
                  textAlign: TextAlign.center,
                  style: text.titleLarge,
                ),
              ),
              const SizedBox(height: Space.xs),
              Center(
                child: SyncStatusButton(
                  key: const ValueKey('profile-sheet-sync'),
                  status: status,
                  onTap: () => Navigator.pop(sheet, (
                    label: 'Sync',
                    icon: status.icon,
                    onSelected: syncDetails,
                  )),
                ),
              ),
              const SizedBox(height: Space.sm),
              ListGroup(
                leading: true,
                children: [for (final link in profileLinks) row(link)],
              ),
              const SectionRule(),
              // The app tour's Settings and Help step (1.0).
              TourTarget(
                id: AppTourTargets.settings,
                child: ListGroup(
                  leading: true,
                  children: [for (final link in settingsLinks) row(link)],
                ),
              ),
              const SizedBox(height: Space.md),
              Text(
                'Salapiya ${salapiyaReleaseVersion.split('+').first}',
                key: const ValueKey('profile-sheet-version'),
                textAlign: TextAlign.center,
                style: text.bodySmall?.copyWith(
                  color: CraftTheme.of(sheet).secondary,
                ),
              ),
            ],
          );
        },
      ),
      primary: null,
      secondary: const ModalAction.cancel(label: 'Close'),
    );
    chosen?.onSelected();
  }

  /// The profile menu: shortcuts into Profile. The demo's has only Profile.
  /// Lock now joins them while the app lock is on (0.9, §1).
  List<SidebarLink> get profileLinks => [
    (label: 'Profile', icon: Icons.person_outline, onSelected: utilities),
    if (local != null)
      for (final (label, icon) in const [
        ('Connection', Icons.cloud_outlined),
        ('Devices', Icons.devices_outlined),
      ])
        (label: label, icon: icon, onSelected: () => utilities(label)),
    if (lockOn)
      (
        label: 'Lock now',
        icon: Icons.lock_outline,
        onSelected: AppLock.instance.lockNow,
      ),
  ];

  /// Each section's tabs, mirroring the tab lists in the section screens.
  Map<AppDestination, List<String>> get sectionTabs {
    // A section that's off (R19) lists no tabs, in Go to or anywhere.
    return {
      for (final e in _sectionTabs.entries)
        if (!navigation.hidden.contains(e.key)) e.key: e.value,
    };
  }

  Map<AppDestination, List<String>> get _sectionTabs {
    return {
      AppDestination.money: moneyShownTabs(session),
      // Debts' History tab became History › Debts (0.8); a phone has no
      // Payments tab (milestone 11), its cards are a page.
      AppDestination.debts: [
        for (final t in debtsTabsShown(android: !isDesktop(context))) t.label,
      ],
      // A group with tools adds Home and a tab per tool (0.8).
      AppDestination.shared: () {
        final s = sharedHub.own(), g = sharedHub.group(s);
        return groupTabs(
          g,
          member: g == null || g.active(g.participant(s.actor ?? '')),
        );
      }(),
      AppDestination.life: lifeShownTabs(lifeHubOf(session)),
    };
  }

  /// Groups' eyebrows in the sidebar tree (Simpler groups): Expenses over
  /// Home and Payments, Tools over the tools that are on, Group over History,
  /// My Records and Manage Group.
  Map<AppDestination, Map<int, String>> get tabHeadings {
    final s = sharedHub.own(), g = sharedHub.group(s);
    if (g == null) return const {};
    final groups = groupTabGroups(
      g,
      member: g.active(g.participant(s.actor ?? '')),
    );
    final out = <int, String>{};
    var at = 0;
    for (final (i, tabs) in groups.indexed) {
      out[at] = i == 0
          ? 'Expenses'
          : i == groups.length - 1
          ? 'Group'
          : 'Tools';
      at += tabs.length;
    }
    return {AppDestination.shared: out};
  }

  /// Payments between members waiting for your confirmation.
  int get toConfirm =>
      local?.runtime.connected.needMyConfirmation ??
      (session.receipt == DemoReceipt.awaiting ? 1 : 0);

  /// What needs the user, from existing counts only.
  List<SidebarNotice> get notices {
    // Group changes too, as the sync status counts them (Connection splits
    // them by section).
    final local = this.local;
    final waiting = local == null
        ? (session.pending ? 1 : 0)
        : local.pendingCount + local.runtime.connected.sharedPendingCount;
    // Payments someone confirmed for me, until I open or answer them.
    final forMe = unopenedForMe(sharedHub, own: true);
    // Places taken with a code for one person, in groups I'm an admin of
    // (16.6 review).
    final shared = sharedHub.own();
    final took = [
      for (final g in shared.groups)
        if (g.administers(g.participant(shared.actor ?? '')))
          for (final c in openClaims(g)) (g, c),
    ];
    return [
      if (took.isNotEmpty)
        SidebarNotice(
          took.length == 1
              ? 'Someone took ${took.single.$1.personName(took.single.$2.person)}’s place'
              : '${took.length} places taken with a code',
          icon: Icons.how_to_reg_outlined,
          tone: PillTone.warning,
          detail: 'Groups › Manage Group',
          onTap: () {
            sharedHub.choose(took.first.$1.id);
            navigation.select(AppDestination.shared, tab: 'Manage Group');
          },
        ),
      if (toConfirm > 0)
        SidebarNotice(
          toConfirm == 1
              ? '1 payment to confirm'
              : '$toConfirm payments to confirm',
          icon: Icons.how_to_reg_outlined,
          tone: PillTone.warning,
          detail: 'Groups › Payments',
          onTap: () {
            sharedHub.focusWaiting();
            navigation.select(AppDestination.shared, tab: 'Payments');
          },
        ),
      if (forMe.isNotEmpty)
        SidebarNotice(
          forMe.length == 1
              ? '${personLabel(forMe.single.$1, forMe.single.$3.by, null)} confirmed a payment for you'
              : '${forMe.length} payments confirmed for you',
          icon: confirmedForIcon,
          tone: PillTone.information,
          detail: 'Groups › Payments',
          onTap: () async {
            final (g, payment, _) = forMe.first;
            final one = forMe.length == 1;
            sharedHub.choose(g.id);
            await navigation.select(AppDestination.shared, tab: 'Payments');
            final content = navigation.navigatorKey.currentContext;
            if (!one || content == null || !content.mounted) return;
            if (navigation.hasPages) return;
            SharedFlows(sharedHub).openPayment(content, g, payment);
          },
        ),
      if (waiting > 0)
        SidebarNotice(
          '$waiting waiting to sync',
          icon: Icons.cloud_upload_outlined,
          detail: 'Profile › Connection',
          onTap: () => utilities('Connection'),
        ),
      if (local != null && !session.local && session.syncLabel == 'Signed out')
        SidebarNotice(
          'Sync needs you to sign in',
          icon: Icons.no_accounts_outlined,
          detail: 'Profile › Connection',
          tone: PillTone.warning,
          onTap: () => utilities('Connection'),
        ),
      if (session.needsReview)
        SidebarNotice(
          'Sync needs review',
          icon: Icons.error_outline,
          detail: local?.lifeOnlyReview == true
              ? 'Life › Changes to check'
              : 'Profile › Connection',
          tone: PillTone.warning,
          // Only Life's edits: they're looked at in Life, not on Connection.
          onTap: () => local?.lifeOnlyReview == true
              ? openLifeChecks(
                  navigation.navigatorKey.currentContext ?? context,
                  session,
                )
              : utilities('Connection'),
        ),
      // A newer version, last in Needs you (0.8, 3.19).
      if (updates?.offer case final offer?)
        SidebarNotice(
          'Salapiya ${offer.version} is available',
          icon: Icons.system_update_alt_outlined,
          tone: PillTone.information,
          detail: 'Settings › Help',
          onTap: () => openSettings('Help'),
        ),
    ];
  }

  /// Go to: sections, their tabs, create actions and settings pages.
  List<GoToEntry> get goToEntries {
    final created = <String>{};
    return [
      for (final destination in navigation.shown)
        GoToEntry(
          destination.label,
          icon: destinationIcon(destination),
          id: 'choose-${destination.name}',
          group: 'Sections',
          onSelected: () => select(destination),
        ),
      for (final MapEntry(key: destination, value: tabs) in sectionTabs.entries)
        for (final tab in tabs)
          GoToEntry(
            tabLabel(tab),
            where: destination.label,
            icon: destinationIcon(destination),
            group: 'Tabs',
            onSelected: () => navigation.select(destination, tab: tab),
          ),
      for (final destination in navigation.shown)
        for (final item in newItemsFor(destination))
          // One entry per label: Debts' and Money's debt payment share one.
          if (created.add(item.$2))
            GoToEntry(
              item.$2,
              where: 'New',
              icon: item.$3,
              group: 'New',
              onSelected: () => runNew(item),
            ),
      for (final link in profileLinks)
        GoToEntry(
          link.label,
          where: link.label == 'Profile' || link.label == 'Lock now'
              ? null
              : 'Profile',
          icon: link.icon,
          group: 'Profile',
          onSelected: link.onSelected,
        ),
      for (final (label, icon, tab) in <(String, IconData, String?)>[
        ('Settings', Icons.settings_outlined, null),
        ('Notifications', Icons.notifications_none, 'Notifications'),
        // Reminders used to be a Life tab; this is where they went.
        ('Reminders', Icons.notifications_none, 'Notifications'),
        if (local != null)
          ('Backup & Recovery', Icons.restore, 'Backup & Recovery'),
        ('Help', Icons.help_outline, 'Help'),
        ('Security', Icons.lock_outline, 'Security'),
      ])
        GoToEntry(
          label,
          where: tab == null
              ? null
              : label == tab
              ? 'Settings'
              : 'Settings › $tab',
          icon: icon,
          group: 'Settings',
          onSelected: () => openSettings(tab),
        ),
    ];
  }

  void goTo() => showGoTo(context, goToEntries, records: searchResults);

  /// Search's records: History's, then open grocery lists with the words
  /// in their name, store or items, and Add "‹words›" to groceries.
  List<GoToEntry> searchResults(String query) => [
    ...historyResults(query),
    ...groceryResults(query),
  ];

  List<GoToEntry> groceryResults(String query) {
    final words = query.trim();
    if (words.isEmpty || !groceriesShown(session)) return const [];
    final g = groceriesOf(session);
    final terms = words.toLowerCase().split(RegExp(r'\s+'));
    BuildContext content() => navigation.navigatorKey.currentContext ?? context;
    return [
      for (final l
          in g.open.where((l) => terms.every(l.searchWords.contains)).take(5))
        GoToEntry(
          l.name,
          where: 'Groceries · ${l.count} in the cart',
          icon: Icons.shopping_basket_outlined,
          id: 'goto-grocery-${l.id}',
          group: 'In Groceries',
          onSelected: () => openGroceryList(content(), session, l.id),
        ),
      GoToEntry(
        'Add “$words” to groceries',
        where: 'New',
        icon: Icons.add_shopping_cart_outlined,
        id: 'goto-add-to-groceries',
        group: 'New',
        onSelected: () => openAddToGroceries(
          content(),
          session: session,
          source: g,
          picked: session.groceryNext,
          initial: words,
        ),
      ),
    ];
  }

  /// Groceries' way in, kept for the launcher shortcuts (milestone 14):
  /// Life › Groceries when it shows, else the Add to groceries field. Nothing
  /// native calls it yet.
  void openGroceries() {
    if (groceriesShown(session)) {
      navigation.select(AppDestination.life, tab: 'Groceries');
    } else {
      openAddToGroceries(
        navigation.navigatorKey.currentContext ?? context,
        session: session,
        source: groceriesOf(session),
        picked: session.groceryNext,
      );
    }
  }

  /// Search's records: History's first five matches for [query], then "See
  /// all N in History", which opens History with the same words.
  List<GoToEntry> historyResults(String query) {
    final content = navigation.navigatorKey.currentContext ?? context;
    final found = history.index(content).where(query: query);
    if (found.isEmpty) return const [];
    return [
      for (final e in found.take(5))
        GoToEntry(
          e.words.title.isEmpty ? e.words.what : e.words.title,
          where: '${e.words.what} · ${e.part.label}',
          icon: destinationIcon(switch (e.part) {
            HistoryPart.money => AppDestination.money,
            HistoryPart.debts => AppDestination.debts,
            HistoryPart.groups => AppDestination.shared,
            HistoryPart.life => AppDestination.life,
          }),
          amount: e.words.amount,
          id: 'goto-record-${e.id}',
          group: goToRecords,
          onSelected: () => history.open(
            navigation.navigatorKey.currentContext ?? context,
            e,
          ),
        ),
      GoToEntry(
        'See all ${found.length} in History',
        icon: Icons.history,
        id: 'goto-records-all',
        group: goToRecords,
        onSelected: () => navigation.openHistory?.call(null, null, query),
      ),
    ];
  }

  List<NewGroup> get newGroups => newGroupsFor(navigation.destination);
  List<NewItem> get newItems => newItemsFor(navigation.destination);

  /// Every create action of [destination], in order: what Quick create, Go
  /// to and the Windows header's quick actions read.
  List<NewItem> newItemsFor(AppDestination destination) => [
    for (final group in newGroupsFor(destination)) ...group.items,
  ];

  /// The + sheet's and the New menu's groups. Only actions offered here
  /// (the first download, the production build) are kept; a group left
  /// empty goes.
  List<NewGroup> newGroupsFor(AppDestination destination) {
    const debtPayment = (
      'Record debt payment',
      'Log a debt payment',
      Icons.event_note_outlined,
    );
    const everyday = <NewItem>[
      ('Add expense', 'Log expense', Icons.remove_circle_outline),
      ('Record income', 'Log income', Icons.add_circle_outline),
      ('Transfer money', 'Log a transfer', Icons.swap_horiz),
    ];
    // Quick split (0.8, S4), while groups are on.
    const split = ('Split a bill', 'Split a bill', Icons.call_split);
    final withGroups = groupsShown(session);
    // What to show: an action for a tab or topic that isn't on doesn't
    // list. Each section's own actions always do.
    final money = moneyShownTabs(session);
    final life = lifeShownTabs(lifeHubOf(session));
    final debts = debtsShown(session);
    // With Money off (R19), logging leaves New: a groups-only setup lists
    // Groups' own actions there instead.
    final off = sectionsOff(session);
    final moneyOff = off.contains(AppDestination.money);
    const groupItems = <NewItem>[
      ('Split a bill', 'Split a bill', Icons.call_split),
      ('Add shared expense', 'Add shared expense', Icons.people_outline),
      (
        'Report payment',
        'Log a payment between members',
        Icons.payments_outlined,
      ),
    ];
    // The open group's tools (0.8): Add to a list and Add a task while on.
    final tools = groupTools(sharedHub.group(sharedHub.own()));
    // Log expense and Log income come first everywhere (0.8, F12), then the
    // section's own.
    const log = (
      heading: 'Log',
      items: <NewItem>[
        ('Add expense', 'Log expense', Icons.remove_circle_outline),
        ('Record income', 'Log income', Icons.add_circle_outline),
      ],
    );
    final List<NewGroup> groups = switch (destination) {
      AppDestination.overview when moneyOff => [
        (heading: null, items: groupItems),
      ],
      AppDestination.history when moneyOff => [
        (heading: null, items: groupItems),
      ],
      AppDestination.overview => [
        (
          heading: null,
          items: [
            ...everyday,
            if (debts) debtPayment,
            if (withGroups) ...[
              split,
              (
                'Add shared expense',
                'Add shared expense',
                Icons.people_outline,
              ),
            ],
            if (life.contains('Tasks'))
              ('Add task', 'Add task', Icons.check_circle_outline),
          ],
        ),
      ],
      AppDestination.money => [
        (
          heading: 'Log',
          items: [
            ...everyday,
            if (money.contains('Cards'))
              (
                'Pay credit card',
                'Log a card payment',
                Icons.credit_card_outlined,
              ),
            if (debts) debtPayment,
            // A phone has no Overview, so Money's + reaches it (0.8).
            if (withGroups) split,
          ],
        ),
        (
          heading: 'Plan',
          items: [
            if (money.contains('Planning')) ...[
              ('budget', formTitles['budget']!, Icons.pie_chart_outline),
              (
                'savingsGoal',
                formTitles['savingsGoal']!,
                Icons.savings_outlined,
              ),
              ('recurrence', formTitles['recurrence']!, Icons.repeat),
            ],
          ],
        ),
        (
          heading: 'Cards and accounts',
          items: [
            if (money.contains('Cards')) ...[
              (
                'creditCard',
                formTitles['creditCard']!,
                Icons.add_card_outlined,
              ),
              (
                'payLater',
                formTitles['payLater']!,
                Icons.shopping_bag_outlined,
              ),
            ],
            ('account', 'Add account', Icons.account_balance_wallet_outlined),
          ],
        ),
        (
          heading: 'Import and files',
          items: [
            if (money.contains('Import'))
              ('import', 'Import a file', Icons.upload_file_outlined),
            if (money.contains('Files'))
              ('attach', 'Attach a file', Icons.attach_file),
          ],
        ),
      ],
      AppDestination.history => [
        (
          heading: null,
          items: [
            ...everyday,
            if (life.contains('Tasks'))
              ('Add task', 'Add task', Icons.check_circle_outline),
          ],
        ),
      ],
      AppDestination.debts => [
        if (!moneyOff) log,
        (
          heading: 'Debts',
          items: [
            ('Record payment', 'Log a debt payment', Icons.event_note_outlined),
            ('Add existing debt', 'Add a debt', Icons.add),
            (
              'Record borrowing',
              'Log a new loan',
              Icons.account_balance_outlined,
            ),
          ],
        ),
      ],
      AppDestination.shared => [
        if (!moneyOff) log,
        (
          heading: 'Groups',
          items: [
            split,
            ('Add shared expense', 'Add shared expense', Icons.people_outline),
            (
              'Report payment',
              'Log a payment between members',
              Icons.payments_outlined,
            ),
            if (tools.contains(GroupTool.lists))
              ('Add to a list', 'Add to a list', Icons.playlist_add),
            if (tools.contains(GroupTool.tasks))
              ('Add a group task', 'Add a task', Icons.add_task),
            // Polls & Questions (Simpler groups) while it's on.
            if (tools.contains(GroupTool.polls)) ...[
              ('Start a poll', 'Start a poll', Icons.how_to_vote_outlined),
              ('Ask a question', 'Ask a question', Icons.help_outline),
            ],
          ],
        ),
      ],
      AppDestination.life => [
        if (!moneyOff) log,
        (
          heading: 'Life',
          items: [
            ('Add task', 'Add task', Icons.check_circle_outline),
            ('Add event', 'Add event', Icons.event_outlined),
            if (life.contains('Groceries'))
              (
                'Add to groceries',
                'Add to groceries',
                Icons.add_shopping_cart_outlined,
              ),
            if (life.contains('Meals')) ...[
              ('Log food', 'Log what you ate', Icons.restaurant_outlined),
              ('Add a dish', 'Add a recipe', Icons.menu_book_outlined),
            ],
            if (life.contains('Learning'))
              (
                'Add a learning goal',
                'Add a learning goal',
                Icons.school_outlined,
              ),
            if (life.contains('Books'))
              ('Add a book', 'Add a book', Icons.auto_stories_outlined),
            if (life.contains('Career'))
              ('Add an application', 'Add an application', Icons.work_outline),
          ],
        ),
      ],
    };
    bool offered(NewItem item) =>
        (session.complete || !_needDownload.contains(item.$1)) &&
        (!session.production || _productionKeys.contains(item.$1));
    return [
      for (final group in groups)
        if (group.items.where(offered).toList() case final items
            when items.isNotEmpty)
          (heading: group.heading, items: items),
    ];
  }

  /// What the real build can open.
  static const _productionKeys = {
    'Add expense',
    'Record income',
    'Transfer money',
    'Record payment',
    'Record debt payment',
    'Add existing debt',
    'Record borrowing',
    'Pay credit card',
    'Add shared expense',
    'Split a bill',
    'Report payment',
    'Add task',
    'Add event',
    'Add a learning goal',
    'Add a book',
    'Add an application',
    'Add to groceries',
    'Log food',
    'Add a dish',
    ..._moneyForms,
    'account',
    'import',
    'attach',
  };

  /// Money's forms on `MoneyActions.form`, by their operation.
  static const _moneyForms = {
    'budget',
    'savingsGoal',
    'recurrence',
    'creditCard',
    'payLater',
  };

  /// These open no form until the first download has finished, so they
  /// aren't offered before then (Money offers its three only once its
  /// records are complete).
  static const _needDownload = {
    'Add expense',
    'Record income',
    'Transfer money',
    'Add shared expense',
    'Split a bill',
    'Report payment',
    'account',
    'import',
    'attach',
  };

  void runNew(NewItem item) {
    final (key, label, _) = item;
    final content = navigation.navigatorKey.currentContext ?? context;
    if (_moneyForms.contains(key)) {
      moneySourceOf(content, session).actions.form(key, label);
    } else if (key == 'account') {
      moneySourceOf(content, session).actions.addAccount();
    } else if (key == 'import') {
      moneySourceOf(content, session).actions.importFile();
    } else if (key == 'attach') {
      moneySourceOf(content, session).actions.attachFile();
    } else if (key == 'Add task') {
      editLifeEntry(content, session, LifeKind.task);
    } else if (key == 'Add event') {
      editPersonalEvent(content, session);
    } else if (key == 'Add a learning goal') {
      openEntryForm(content, session, LifeType.learning);
    } else if (key == 'Add a book') {
      openEntryForm(content, session, LifeType.book);
    } else if (key == 'Add an application') {
      openApplicationForm(content, session);
    } else if (key == 'Add to groceries') {
      openAddToGroceries(
        content,
        session: session,
        source: groceriesOf(session),
        picked: session.groceryNext,
      );
    } else if (key == 'Log food') {
      openLogFood(content, session: session);
    } else if (key == 'Add a dish') {
      addDish(content, session);
    } else if (key == 'Add shared expense' && session.complete) {
      SharedFlows(sharedHub).addBill(content);
    } else if (key == 'Split a bill' && session.complete) {
      SharedFlows(sharedHub).quickSplit(content);
    } else if (key == 'Report payment' && session.complete) {
      SharedFlows(sharedHub).startPayment(content);
    } else if (key == 'Add to a list' ||
        key == 'Add a group task' ||
        key == 'Start a poll' ||
        key == 'Ask a question') {
      final g = sharedHub.group(sharedHub.own());
      if (g == null) return;
      final flows = GroupToolFlows(sharedHub, g);
      if (key == 'Start a poll') {
        flows.startPoll(content);
      } else if (key == 'Ask a question') {
        flows.askQuestion(content);
      } else if (key == 'Add a group task') {
        flows.task(content);
      } else {
        final lists = [
          for (final l in flows.tools.things)
            if (!l.archived) l,
        ];
        // The newest open list; with none yet, New list.
        lists.isEmpty
            ? flows.newList(content)
            : flows.thing(content, lists.last);
      }
    } else {
      void form() => open(actionPage(key, label), 'action/$key', title: label);
      // Logging needs an account to log on: Add account comes first.
      final accounts = _needAccounts[key];
      accounts == null
          ? form()
          : needAccount(
              content,
              session.finance,
              form,
              complete: session.complete,
              count: accounts,
            );
    }
  }

  /// Runs the create action called [label], whichever section offers it:
  /// Getting started and the Overview's empty cards name theirs this way.
  void runNewLabelled(String label) {
    for (final destination in AppDestination.values) {
      for (final item in newItemsFor(destination)) {
        if (item.$2 == label) return runNew(item);
      }
    }
  }

  /// How many accounts each of these needs before its form is any use.
  static const _needAccounts = {
    'Add expense': 1,
    'Record income': 1,
    'Transfer money': 2,
    'Record payment': 1,
    'Record debt payment': 1,
    'Pay credit card': 1,
  };

  /// Android's New: one scrolling list, every group under its heading, then
  /// a section line and Calculator under Utilities (24 November). Money's is
  /// long, so it opens on Log expense, Log income, Log a transfer and Add
  /// account, each under its own group's heading, and More shows the whole
  /// list in place (F12).
  Future<void> showNewSheet() async {
    final all = newGroups;
    final money = navigation.destination == AppDestination.money;
    const top = {'Add expense', 'Record income'};
    const pinned = {'Transfer money', 'account'};
    // Money's short list keeps each item under its own group's heading.
    final short = <NewGroup>[
      for (final g in all)
        if ([
              for (final item in g.items)
                if (top.contains(item.$1) || pinned.contains(item.$1)) item,
            ]
            case final items when items.isNotEmpty)
          (heading: g.heading, items: items),
    ];
    var more = false;
    const calculator = ('calculator', 'Calculator', Icons.calculate_outlined);
    final chosen = await showAppSheet<NewItem>(
      context,
      title: 'New',
      primary: null,
      // The rows' own padding brings their icons under the title, and the
      // headings start there too (0.9, §7).
      bodySide: Space.dialogPadding - ListRow.horizontalPadding,
      body: StatefulBuilder(
        builder: (context, setSheet) {
          ListGroup rows(List<NewItem> items) => ListGroup(
            leading: true,
            endIndent: ListRow.horizontalPadding,
            children: [
              for (final item in items)
                ListRow(
                  key: ValueKey('new-${item.$2}'),
                  title: item.$2,
                  leading: item.$3,
                  onTap: () => Navigator.pop(context, item),
                ),
            ],
          );
          List<Widget> grouped(List<NewGroup> groups) => [
            for (final (i, group) in groups.indexed) ...[
              if (i > 0) const _NewGroupLine(),
              if (groups.length > 1 && group.heading != null)
                _NewHeading(group.heading!),
              rows(group.items),
            ],
          ];
          // Every group under its heading, with the same full-width line
          // between each (0.9, §7; was a thick line before Utilities only);
          // Money's opens on a short list and More shows the whole one,
          // nothing twice; Calculator is under Utilities, always last.
          final hasMore =
              short.expand((g) => g.items).length <
              all.expand((g) => g.items).length;
          // The app tour's What's in New step points at the whole list (1.0).
          return TourTarget(
            id: AppTourTargets.newList,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!money || short.isEmpty)
                  ...grouped(all)
                else ...[
                  ...grouped(more ? all : short),
                  if (hasMore)
                    ListGroup(
                      leading: true,
                      children: [
                        ListRow(
                          key: const ValueKey('new-more'),
                          title: more ? 'Fewer' : 'More',
                          leading: more ? Icons.expand_less : Icons.expand_more,
                          // It opens in place, not a page (0.9, 9.7).
                          chevron: false,
                          onTap: () => setSheet(() => more = !more),
                        ),
                      ],
                    ),
                ],
                const _NewGroupLine(),
                const _NewHeading('Utilities'),
                ListGroup(
                  leading: true,
                  children: [
                    ListRow(
                      key: const ValueKey('new-calculator'),
                      title: calculator.$2,
                      leading: calculator.$3,
                      onTap: () => Navigator.pop(context, calculator),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
    if (chosen == null || !mounted) return;
    if (chosen == calculator) {
      await showCalculatorSheet(context);
    } else {
      runNew(chosen);
    }
  }

  Widget actionPage(String key, String label) {
    // The demo build's book once it's open (16.7): the real forms.
    final live = session.production || session.empty
        ? null
        : DemoBook.controller;
    if ((session.production || live != null) &&
        [
          'Record payment',
          'Record debt payment',
          'Add existing debt',
          'Record borrowing',
          'Pay credit card',
        ].contains(key)) {
      return NativeFinanceEditor(
        controller: live ?? session.finance as LocalFinancialController,
        operation: switch (key) {
          'Add existing debt' => 'debtImport',
          'Record borrowing' => 'borrowing',
          'Pay credit card' => 'cardPayment',
          _ => 'debtPayment',
        },
        title: label,
      );
    }
    final action = switch (key) {
      'Add expense' => FinancialAction.expense,
      'Record income' => FinancialAction.income,
      'Transfer money' => FinancialAction.transfer,
      'Record payment' || 'Record debt payment' => FinancialAction.debtPayment,
      'Add existing debt' => FinancialAction.debtImport,
      'Record borrowing' => FinancialAction.borrowing,
      'Pay credit card' => FinancialAction.cardPayment,
      'Add shared expense' => FinancialAction.sharedBill,
      'Report payment' => FinancialAction.settlement,
      _ => null,
    };
    if (action == null) return DemoActionPage(label: label);
    if (!session.complete) {
      return const DemoPage(
        title: 'History unavailable',
        child: Text(
          'Complete the demo snapshot before recording financial actions. Your balances are not known yet.',
        ),
      );
    }
    final finance = live ?? session.finance;
    return finance is LocalFinancialController &&
            moneyFormActions.contains(action)
        ? MoneyEditor(
            controller: finance,
            action: action,
            // On an account's or a card's page, Log expense starts on it.
            initial: action == FinancialAction.expense
                ? finance.expenseFromPage(navigation.pages.lastOrNull?.name)
                : null,
          )
        : FinancialEditor(controller: finance, action: action);
  }

  /// System Back and Esc: close the top page. On Android (picked 24
  /// November), then go to the section's start, then to Money's start, then
  /// leave the app. It never steps back into another section.
  void back(bool desktop) {
    if (navigation.hasPages) {
      navigation.navigatorKey.currentState?.maybePop();
    } else if (!desktop) {
      stepBack();
    }
  }

  /// Where a section starts: its first shown tab (History's All chip).
  String? startOf(AppDestination destination) =>
      sectionTabs[destination]?.firstOrNull ??
      ShellNavigation.defaultTabs[destination];

  /// On a section's start: no ← there, and its logo instead.
  bool get atStart {
    final start = startOf(navigation.destination);
    return start == null || navigation.tab == null || navigation.tab == start;
  }

  /// Android's ← and the system gesture with no page open: the section's
  /// start, then Money's.
  void stepBack() => atStart
      ? navigation.select(navigation.home, tab: startOf(navigation.home))
      : navigation.select(
          navigation.destination,
          tab: startOf(navigation.destination),
        );

  /// Whether Android's Back has somewhere to go before leaving the app.
  bool get canStepBack => !atStart || navigation.destination != navigation.home;

  /// A section's own create actions, without the Log expense and Log income
  /// every New lists first: what a section's Windows header shows.
  List<NewItem> ownItemsFor(AppDestination destination) => [
    for (final group in newGroupsFor(destination))
      if (group.heading != 'Log') ...group.items,
  ];

  /// What sync has to say on Android's status row. "On this device only"
  /// and "Synced" say nothing that needs me, so the row goes (F6).
  bool get statusQuiet {
    final label = status.label.replaceFirst('Demo · ', '');
    return label == 'On this device only' || label == 'Synced';
  }

  /// The bell's sheet, opened from Money's Needs you line.
  void openNotifications() => NotificationsButton(
    notices: notices,
    coming: coming,
    onSeeAll: openCalendar,
    onSettings: () => openSettings('Notifications'),
  ).sheet(context);

  /// Money's Needs you line on a phone: what the bell's Needs you lists, and
  /// how much of Coming up is overdue, in a few words. Null with nothing.
  String? get needsYou {
    final local = this.local;
    final waiting = local == null
        ? (session.pending ? 1 : 0)
        : local.pendingCount + local.runtime.connected.sharedPendingCount;
    final overdue = coming().where((r) => r.late).length;
    final forMe = unopenedForMe(sharedHub, own: true).length;
    final parts = [
      if (overdue > 0) '$overdue overdue',
      if (toConfirm > 0) '$toConfirm to confirm',
      if (forMe > 0) '$forMe confirmed for you',
      if (waiting > 0) '$waiting waiting to sync',
      if (local != null && !session.local && session.syncLabel == 'Signed out')
        'Sign in to sync',
      if (session.needsReview) 'Sync needs review',
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  void pointer(PointerDownEvent event) {
    if (event.buttons & kBackMouseButton != 0) {
      navigation.goBack();
    } else if (event.buttons & kForwardMouseButton != 0) {
      navigation.goForward();
    }
  }

  /// The sync state: the connection's label with an icon for each state.
  /// The demo names the state its scenario shows, in the same words.
  ShellStatus get status {
    final label = !session.production
        ? !session.complete
              ? 'First download not finished'
              : session.needsReview
              ? 'Needs review'
              : session.local
              ? 'On this device only'
              : session.pending || session.scenario == OverviewScenario.waiting
              ? 'Waiting for connection'
              : 'Synced'
        : session.local
        ? 'On this device only'
        : session.syncLabel;
    final (icon, tone) = session.needsReview
        ? (Icons.error_outline, PillTone.warning)
        : switch (label) {
            'On this device only' => (Icons.lock_outline, PillTone.neutral),
            'Synced' => (Icons.cloud_done_outlined, PillTone.neutral),
            'Syncing' => (Icons.cloud_sync_outlined, PillTone.neutral),
            'Waiting for connection' => (
              Icons.cloud_off_outlined,
              PillTone.neutral,
            ),
            'Sync paused' => (Icons.pause_circle_outline, PillTone.neutral),
            'Signed out' => (Icons.no_accounts_outlined, PillTone.neutral),
            'First download not finished' => (
              Icons.cloud_download_outlined,
              PillTone.warning,
            ),
            _ => (Icons.cloud_outlined, PillTone.neutral),
          };
    return (
      label: session.production ? label : 'Demo · $label',
      icon: icon,
      tone: tone,
    );
  }

  /// The title bar's sync status opens the sync details.
  void syncDetails() => local == null ? utilities() : utilities('Connection');

  /// Opens the New menu with its first item focused, so Esc and the arrow
  /// keys reach the menu before an open page. Focus returns when it closes.
  FocusNode? beforeNewMenu;
  void openNewMenu() {
    beforeNewMenu = FocusManager.instance.primaryFocus;
    newMenu.open();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (newMenu.isOpen) newFirstItem.requestFocus();
    });
  }

  /// Windows: the New menu (Ctrl+N).
  Widget newButton(bool compact) => AppMenuAnchor(
    controller: newMenu,
    onClose: () {
      final previous = beforeNewMenu;
      beforeNewMenu = null;
      if (previous?.context != null && previous!.canRequestFocus) {
        previous.requestFocus();
      }
    },
    // Sections with a heading and a divider between them; the arrow keys
    // pass over the headings, which aren't focusable.
    // The app tour's What's in New step points at the whole menu (1.0).
    menuChildren: [
      TourTarget(
        id: AppTourTargets.newList,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (g, group) in newGroups.indexed) ...[
              if (g > 0) const Divider(height: Space.sm),
              if (newGroups.length > 1 && group.heading != null)
                _NewHeading(
                  group.heading!,
                  padding: const EdgeInsets.fromLTRB(
                    Space.md,
                    Space.sm,
                    Space.md,
                    Space.xs,
                  ),
                ),
              for (final (i, item) in group.items.indexed)
                MenuItemButton(
                  focusNode: g == 0 && i == 0 ? newFirstItem : null,
                  leadingIcon: Icon(item.$3),
                  onPressed: () => runNew(item),
                  child: Text(item.$2),
                ),
            ],
          ],
        ),
      ),
    ],
    builder: (context, controller, _) {
      void toggle() => controller.isOpen ? controller.close() : openNewMenu();
      return TourTarget(
        id: AppTourTargets.newButton,
        onActivate: openNewMenu,
        child: compact
            ? AppIconButton(
                key: const ValueKey('shell-new'),
                icon: Icons.add,
                tooltip: 'New',
                onPressed: toggle,
              )
            : AppBarButton(
                'New',
                key: const ValueKey('shell-new'),
                icon: Icons.add,
                onTap: toggle,
              ),
      );
    },
  );

  /// Windows: the location and New above the content; Go to and the sync
  /// state are in the title bar when it is shown ([titleBar]). Android, and
  /// Windows below 600: the app bar, then the status row (§2 Android parity).
  Widget header(
    BuildContext context, {
    required bool desktop,
    required bool rail,
    required bool titleBar,
  }) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final width = WidthClass.of(context);
    final crumbs = navigation.breadcrumb;
    if (rail) {
      // Windows with the sidebar: an app bar level with the sidebar's logo
      // row, with its own divider, below the title bar. Hide amounts, the
      // profile and the sync state live in the sidebar or the title bar.
      return Container(
        height: Space.appBarHeight,
        padding: EdgeInsets.symmetric(horizontal: Space.pageGutter(width)),
        decoration: BoxDecoration(
          color: c.surface,
          border: Border(bottom: BorderSide(color: c.divider)),
        ),
        child: Row(
          children: [
            Expanded(
              // The Overview's lone crumb only repeated its page heading
              // (0.9, §7), so the heading names the page there; any page
              // opened on it brings the trail back.
              child:
                  navigation.destination == AppDestination.overview &&
                      crumbs.length == 1
                  ? const SizedBox.shrink(key: ValueKey('breadcrumb-hidden'))
                  : Semantics(
                      header: true,
                      child: ShellBreadcrumb(crumbs: crumbs),
                    ),
            ),
            const SizedBox(width: Space.md),
            if (!titleBar) ...[
              TourTarget(
                id: AppTourTargets.goTo,
                child: width == WidthClass.medium
                    ? AppIconButton(
                        key: const ValueKey('shell-goto'),
                        icon: Icons.search,
                        tooltip: 'Go to (Ctrl+K)',
                        onPressed: goTo,
                      )
                    : SizedBox(
                        width: Space.sidebarWidth,
                        child: GoToField(onTap: goTo),
                      ),
              ),
              const SizedBox(width: Space.sm),
            ],
            newButton(false),
          ],
        ),
      );
    }
    // The app tour taps through to its sheet (1.0).
    final profile = TourTarget(
      id: AppTourTargets.profile,
      onActivate: profileSheet,
      child: Tooltip(
        message: 'Profile and settings',
        excludeFromSemantics: true,
        child: Semantics(
          container: true,
          button: true,
          label: 'Profile and settings',
          onTap: profileSheet,
          excludeSemantics: true,
          child: SizedBox.square(
            dimension: hitTarget(context),
            child: Pressable(
              key: const ValueKey('shell-profile'),
              onTap: profileSheet,
              radius: Radii.pill,
              child: Center(
                child: ProfileInitial(
                  name: session.profile.name,
                  picture: session.profile.picture,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    // On Android the status row shows only when sync has something to say
    // (F6); then Hide amounts moves into the app bar. Windows below 600
    // without the title bar keeps its row.
    final statusRow = !(desktop && titleBar) && (desktop || !statusQuiet);
    // Windows keeps New and its menu button for Go to; Android has the
    // search button. On Windows the title bar has the bell when it is shown.
    final actions = [
      if (desktop) ...[
        newButton(width == WidthClass.compact),
        const SizedBox(width: Space.sm),
      ],
      if (!desktop)
        TourTarget(
          id: AppTourTargets.goTo,
          child: AppIconButton(
            key: const ValueKey('shell-goto'),
            icon: Icons.search,
            tooltip: 'Go to',
            onPressed: goTo,
          ),
        ),
      if (!(desktop && titleBar))
        TourTarget(
          id: AppTourTargets.bell,
          child: NotificationsButton(
            notices: notices,
            coming: coming,
            onSeeAll: openCalendar,
            onSettings: () => openSettings('Notifications'),
          ),
        ),
      if (!statusRow && !(desktop && titleBar))
        TourTarget(
          id: AppTourTargets.hide,
          child: HideAmountsButton(
            hidden: session.hideAmounts,
            onPressed: session.togglePrivacy,
          ),
        ),
      profile,
    ];
    final bar = desktop
        ? Row(
            children: [
              TourTarget(
                id: AppTourTargets.goTo,
                child: AppIconButton(
                  key: const ValueKey('shell-destinations'),
                  icon: Icons.menu,
                  tooltip: 'Go to (Ctrl+K)',
                  onPressed: goTo,
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: Semantics(
                  container: true,
                  header: true,
                  child: Text.rich(
                    TextSpan(
                      children: [
                        for (final (i, crumb) in crumbs.indexed)
                          TextSpan(
                            text: '${i == 0 ? '' : ' › '}${crumb.label}',
                            style: TextStyle(
                              color: i == crumbs.length - 1
                                  ? c.text
                                  : c.secondary,
                            ),
                          ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodyMedium,
                  ),
                ),
              ),
              const SizedBox(width: Space.sm),
              ...actions,
            ],
          )
        : _AppBarRow(
            // Phones use the dock's names, so the bar keeps one row. A
            // phone's History says only "History": its chips show the part
            // (24 November); Windows below 600 says which chip is on.
            title: desktop && navigation.destination == AppDestination.history
                ? history.heading(HistoryPart.named(navigation.tab))
                : width == WidthClass.compact
                ? dockLabel(navigation.destination)
                : navigation.destination.label,
            // Android: the Salapiya mark on every tab of a dock section; a
            // tab is a peer, not a page, so it has no ← (picked 12 December,
            // was the ← away from a section's start). Pages bring their own
            // ←, and the system gesture still steps back through stepBack.
            logo: desktop
                ? navigation.destination == AppDestination.overview
                : true,
            actions: actions,
          );
    // The status row is as tall as its targets, and its spare height under
    // the pill is the header's gap on Android. On Windows the title bar
    // shows the sync state and Hide amounts instead, so the row is dropped.
    return Padding(
      padding: EdgeInsets.fromLTRB(
        Space.pageGutter(width),
        Space.sm,
        Space.pageGutter(width),
        statusRow && !desktop ? 0 : Space.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          bar,
          if (statusRow)
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: hitTarget(context)),
              child: Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: SyncStatusButton(
                        status: status,
                        onTap: syncDetails,
                      ),
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  TourTarget(
                    id: AppTourTargets.hide,
                    child: HideAmountsButton(
                      hidden: session.hideAmounts,
                      onPressed: session.togglePrivacy,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget section(AppDestination destination) => switch (destination) {
    AppDestination.overview => Overview(
      key: ValueKey(overviewStart),
      startTab: overviewTab,
      session: session,
      open: source,
      actions: [
        for (final item in newItemsFor(AppDestination.overview).take(4))
          (label: item.$2, icon: item.$3, onSelected: () => runNew(item)),
      ],
      onNew: runNewLabelled,
      history: history,
      onHistory: () => select(AppDestination.history),
      groups: sharedHub,
    ),
    AppDestination.money => MoneyScreen(
      key: ValueKey((session.finance, navigation.revisionOf(destination))),
      session: session,
      initial: navigation.tabOf(destination)!,
      actions: [
        for (final item in newItemsFor(AppDestination.money).take(3))
          (label: item.$2, icon: item.$3, onSelected: () => runNew(item)),
      ],
      home: isDesktop(context)
          ? null
          : (
              onNew: runNewLabelled,
              onDebts: () => select(AppDestination.debts),
              needsYou: needsYou,
              onNeedsYou: openNotifications,
            ),
    ),
    AppDestination.debts => DebtsScreen(
      key: ValueKey((session.finance, navigation.revisionOf(destination))),
      session: session,
      initial: navigation.tabOf(destination),
      actions: [
        for (final item in ownItemsFor(AppDestination.debts))
          (label: item.$2, icon: item.$3, onSelected: () => runNew(item)),
      ],
    ),
    AppDestination.shared => SharedScreen(
      key: ValueKey(navigation.revisionOf(destination)),
      session: session,
      // Nothing chosen yet: the group's start, Home when it has tools.
      initial: navigation.chose(destination)
          ? navigation.tabOf(destination)
          : null,
      hub: sharedHub,
    ),
    AppDestination.life => LifeScreen(
      key: ValueKey(navigation.revisionOf(destination)),
      session: session,
      initial: navigation.tabOf(destination)!,
      actions: [
        for (final item in ownItemsFor(AppDestination.life))
          (label: item.$2, icon: item.$3, onSelected: () => runNew(item)),
      ],
    ),
    AppDestination.history => HistoryPage(
      key: ValueKey(navigation.revisionOf(destination)),
      feed: history,
      part: HistoryPart.named(navigation.tabOf(destination)),
    ),
  };

  /// The five destinations, each keeping its own scroll position. Content is
  /// capped at `Space.contentMaxWidth` and centered.
  Widget destinations(bool showDock) => LayoutBuilder(
    builder: (context, box) {
      final width = WidthClass.of(context);
      final gutter = Space.pageGutter(width);
      final side = (box.maxWidth - Space.contentMaxWidth) / 2;
      final inset = side > gutter ? side : gutter;
      contentWidth = box.maxWidth - inset * 2;
      // Tab change (0.9, §10): the new destination fades in on Windows; on
      // a phone it slides in from its side of the dock as the old one
      // slides out. Every destination keeps its state, as in an
      // IndexedStack.
      return TabFade(
        index: navigation.destination.index,
        children: [
          for (final destination in AppDestination.values)
            // A destination this platform doesn't have isn't built (Android's
            // Overview).
            if (navigation.hidden.contains(destination))
              const SizedBox.shrink()
            else
              // A section's tabs swipe from anywhere in it, the empty space
              // below a short tab included.
              SwipeArea(
                child: Scrollbar(
                  controller: scrolls[destination.index],
                  child: SingleChildScrollView(
                    key: PageStorageKey('destination-${destination.name}'),
                    controller: scrolls[destination.index],
                    // On Android the status row's spare height under the pill is
                    // most of the gap above the page; 4 more, as pages start
                    // (`SectionPage`), keeps it at large text, where the pill
                    // fills the row.
                    padding: EdgeInsets.fromLTRB(
                      inset,
                      isDesktop(context) ? Space.pageTop(width) : Space.xs,
                      inset,
                      Space.pageBottom(width) + (showDock ? dockHeight : 0),
                    ),
                    child: section(destination),
                  ),
                ),
              ),
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) => UpdateScope(
    updates: updates,
    // The sections' tour buttons and Help's "Take the tour again" (1.0).
    child: AppTourScope(
      startFor: (section) => unawaited(startSectionTour(section)),
      tabTour: tabChapter,
      startTab: (section, chapter) =>
          unawaited(startSectionTour(section, chapter: chapter)),
      currentTabs: currentTabs,
      replay: replayTour,
      offering: offering,
      answerOffer: answerOffer,
      shownTabs: shownTabs,
      startPlan: ([reopen]) => unawaited(startPlanTour(reopen)),
      planOfferDue: planOfferDue,
      planOffered: planOffered,
      answerPlanOffer: answerPlanOffer,
      child: Builder(builder: shell),
    ),
  );

  /// The shell itself, under [UpdateScope].
  Widget shell(BuildContext context) => ShellNavigationScope(
    navigation: navigation,
    child: SharedScope(
      hub: sharedHub,
      child: ListenableBuilder(
        listenable: Listenable.merge([
          session,
          navigation,
          sharedHub,
          history,
          widget.settings,
          ?local?.runtime.connected,
          ?updates,
        ]),
        builder: (context, _) {
          // What to show can turn a section off or bring it back (R19).
          placeSections();
          final desktop = isDesktop(context);
          final width = WidthClass.of(context);
          final titleBar = TitleBarScope.maybeOf(context) != null;
          final rail = desktop && width != WidthClass.compact;
          final canExpand = width.index >= WidthClass.expanded.index;
          final isExpanded =
              canExpand && (expanded ?? !widget.settings.compact);
          final paged = navigation.hasPages;
          // On a phone the header and the dock belong to the destinations'
          // route, so a page slides in over them and they move back with
          // the screen under it, instead of vanishing as it starts (0.9,
          // §10). Covered by a page, they're offstage.
          final showDock =
              !desktop && MediaQuery.viewInsetsOf(context).bottom == 0;
          final Widget dock = Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: MeasureSize(
              onChanged: (size) {
                if (mounted && dockHeight != size.height) {
                  setState(() => dockHeight = size.height);
                }
              },
              child: ShellBottomBar(
                destinations: navigation.shown,
                selected: navigation.destination,
                select: dockSelect,
                onNew: showNewSheet,
              ),
            ),
          );
          final Widget home = desktop
              ? destinations(false)
              : Column(
                  children: [
                    header(
                      context,
                      desktop: false,
                      rail: rail,
                      titleBar: titleBar,
                    ),
                    Expanded(
                      // The scroll viewport extends behind the dock. Only
                      // its trailing content padding reserves final-item
                      // clearance.
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          TourCover(
                            bottom: showDock ? dockHeight : 0,
                            child: destinations(showDock),
                          ),
                          if (showDock) dock,
                        ],
                      ),
                    ),
                  ],
                );
          return TitleBarSlot(
            items: TitleBarItems(
              navigation: navigation,
              status: status,
              notices: notices,
              hideAmounts: session.hideAmounts,
              sidebarWidth: rail
                  ? (isExpanded ? Space.sidebarWidth : Space.railWidth)
                  : 0,
              onGoTo: goTo,
              onStatus: syncDetails,
              onHideAmounts: session.togglePrivacy,
              onCalendar: () => openCalendar(),
              coming: coming,
              onNotificationSettings: () => openSettings('Notifications'),
              calendar: lifeShownTabs(lifeHubOf(session)).contains('Calendar'),
            ),
            child: _BackScope(
              canPop: !paged && (desktop || !canStepBack),
              onBack: () => back(desktop),
              child: CallbackShortcuts(
                bindings: {
                  if (desktop) ...{
                    const SingleActivator(
                      LogicalKeyboardKey.arrowLeft,
                      alt: true,
                    ): navigation.goBack,
                    const SingleActivator(
                      LogicalKeyboardKey.arrowRight,
                      alt: true,
                    ): navigation.goForward,
                    const SingleActivator(
                      LogicalKeyboardKey.keyN,
                      control: true,
                    ): openNewMenu,
                    const SingleActivator(
                      LogicalKeyboardKey.keyK,
                      control: true,
                    ): goTo,
                    const SingleActivator(
                      LogicalKeyboardKey.keyH,
                      control: true,
                    ): session.togglePrivacy,
                  },
                },
                child: Shortcuts(
                  shortcuts: const {
                    SingleActivator(LogicalKeyboardKey.escape): DismissIntent(),
                  },
                  child: Actions(
                    actions: {DismissIntent: _CloseMenu(newMenu)},
                    child: Listener(
                      onPointerDown: desktop ? pointer : null,
                      child: Focus(
                        autofocus: true,
                        child: Scaffold(
                          body: SafeArea(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                // Stable Row/Expanded ancestry preserves destination controllers on resize.
                                if (rail)
                                  ShellSidebar(
                                    navigation: navigation,
                                    awayFromStart: awayFromStart,
                                    toStart: (d) => unawaited(toStart(d)),
                                    expanded: isExpanded,
                                    profileName: session.profile.name,
                                    profilePicture: session.profile.picture,
                                    status: titleBar ? null : status,
                                    titleBar: titleBar,
                                    quickCreate: [
                                      for (final item in newItems.take(3))
                                        (
                                          label: item.$2,
                                          icon: item.$3,
                                          onSelected: () => runNew(item),
                                        ),
                                    ],
                                    profileLinks: profileLinks,
                                    tabs: sectionTabs,
                                    tabHeadings: tabHeadings,
                                    badges: {AppDestination.shared: toConfirm},
                                    notices: notices,
                                    hideAmounts: session.hideAmounts,
                                    onHideAmounts: session.togglePrivacy,
                                    themeMode: widget.settings.themeMode,
                                    onThemeMode: (mode) =>
                                        widget.settings.change(
                                          () =>
                                              widget.settings.themeMode = mode,
                                        ),
                                    onSettings: openSettings,
                                    onHelp: () => openSettings('Help'),
                                    toggle: canExpand
                                        ? () => setState(
                                            () => expanded = !isExpanded,
                                          )
                                        : null,
                                  )
                                else
                                  const SizedBox.shrink(),
                                Expanded(
                                  child: Column(
                                    children: [
                                      if (desktop)
                                        header(
                                          context,
                                          desktop: desktop,
                                          rail: rail,
                                          titleBar: titleBar,
                                        ),
                                      Expanded(
                                        child: Stack(
                                          fit: StackFit.expand,
                                          children: [
                                            // A route's modal barrier hides what is painted
                                            // before it from screen readers, up to the nearest
                                            // container; this keeps the sidebar and header.
                                            Semantics(
                                              container: true,
                                              child: Navigator(
                                                key: navigation.navigatorKey,
                                                observers: [
                                                  navigation.observer,
                                                  tourGuard,
                                                ],
                                                pages: [
                                                  MaterialPage<void>(
                                                    key: const ValueKey(
                                                      'shell-destinations',
                                                    ),
                                                    child: home,
                                                  ),
                                                ],
                                                onDidRemovePage: (_) {},
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}

/// A group's heading in the + sheet and the New menu: the bell panel's
/// eyebrow. A heading to screen readers, never a focus stop.
/// The line between the New sheet's groups: a full-width hairline, the same
/// between every group (0.9, §7).
class _NewGroupLine extends StatelessWidget {
  const _NewGroupLine();
  @override
  Widget build(BuildContext context) => Divider(
    key: const ValueKey('new-group-line'),
    height: Space.lg,
    thickness: 1,
    indent: ListRow.horizontalPadding,
    endIndent: ListRow.horizontalPadding,
    color: CraftTheme.of(context).divider,
  );
}

class _NewHeading extends StatelessWidget {
  const _NewHeading(
    this.label, {
    this.padding = const EdgeInsets.fromLTRB(
      ListRow.horizontalPadding,
      0,
      ListRow.horizontalPadding,
      Space.xs,
    ),
  });
  final String label;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) => Padding(
    key: ValueKey('new-heading-$label'),
    padding: padding,
    child: Semantics(
      header: true,
      child: Text(
        label.toUpperCase(),
        semanticsLabel: label,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: CraftTheme.of(context).secondary),
      ),
    ),
  );
}

/// Back in the shell. With a menu open it never leaves the app: the app
/// closes the menu instead (1.0).
class _BackScope extends StatelessWidget {
  const _BackScope({
    required this.canPop,
    required this.onBack,
    required this.child,
  });
  final bool canPop;
  final VoidCallback onBack;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: AppMenuAnchor.anyOpen,
    builder: (context, open, child) => PopScope(
      canPop: canPop && !open,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) onBack();
      },
      child: child!,
    ),
    child: child,
  );
}

/// Esc closes the New menu while it is open; otherwise the key passes on to
/// the page or the app.
class _CloseMenu extends DismissAction {
  _CloseMenu(this.menu);
  final MenuController menu;
  @override
  bool isEnabled(DismissIntent intent) => menu.isOpen;
  @override
  void invoke(DismissIntent intent) => menu.close();
}

/// Android's app bar row: the logo, the title, and the actions
/// at the end. When the title doesn't fit beside them (at large text), it
/// drops to its own line under them, rather than being cut or broken.
class _AppBarRow extends StatelessWidget {
  const _AppBarRow({
    required this.title,
    required this.logo,
    required this.actions,
  });
  final String title;
  final bool logo;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final style = Theme.of(context).textTheme.titleLarge;
      final painter = TextPainter(
        text: TextSpan(text: title, style: style),
        textScaler: MediaQuery.textScalerOf(context),
        textDirection: Directionality.of(context),
        maxLines: 1,
      )..layout();
      final needed =
          (logo ? Space.xl + Space.sm : 0) +
          painter.width +
          Space.sm +
          actions.length * hitTarget(context);
      painter.dispose();
      final heading = Semantics(
        container: true,
        header: true,
        child: Text(title, style: style),
      );
      const mark = BrandMark(size: Space.xl);
      if (needed <= box.maxWidth) {
        return ConstrainedBox(
          constraints: BoxConstraints(minHeight: hitTarget(context)),
          child: Row(
            children: [
              if (logo) ...[mark, const SizedBox(width: Space.sm)],
              Expanded(child: heading),
              const SizedBox(width: Space.sm),
              ...actions,
            ],
          ),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [if (logo) mark, const Spacer(), ...actions]),
          heading,
        ],
      );
    },
  );
}
