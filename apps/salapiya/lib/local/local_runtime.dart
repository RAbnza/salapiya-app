import 'dart:io';
import 'dart:async';
import 'dart:typed_data';

import '../app/app_lock.dart' show AppLock;
import '../design_system/kit/tour_gate.dart';
import '../connected/connected_runtime.dart';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../gallery/settings.dart';
import '../prototype/scenarios.dart';
import 'local_finance_controller.dart';
import 'finance_domain.dart';
import 'local_profiles.dart';
import 'local_store.dart';
import '../life/groceries_source.dart' show LocalGroceries;
import '../shared/group_tools.dart' show GroupTaskDues;
import '../life/meals_source.dart' show MealsSource;
import '../life/life_controller.dart';
import '../profile/picture_data.dart';

class LocalRuntime extends ChangeNotifier {
  LocalRuntime(this.profiles, this.settings);
  final LocalProfiles profiles;
  final GallerySettings settings;
  LocalSession? session;
  late final connected = ConnectedRuntime(this);
  String? preferenceError;
  Future<void> _preferences = Future.value();

  /// What the last preference save wrote: while a guided tour runs, saves
  /// repeat it and change only the tour marks (1.0).
  Map<String, String> _saved = {};
  bool _disposed = false;
  static Future<LocalRuntime> open(GallerySettings settings) async {
    final support = await getApplicationSupportDirectory();
    final runtime = LocalRuntime(
      LocalProfiles(
        Directory(p.join(support.path, 'local-v1')),
        const OsProfileVault(),
      ),
      settings,
    );
    try {
      await runtime.reopen();
      unawaited(runtime.connected.restore());
      return runtime;
    } catch (_) {
      await runtime.profiles.close();
      runtime.dispose();
      rethrow;
    }
  }

  Future<void> reopen() async {
    final store = await profiles.reopen();
    if (store != null) await activate(store);
  }

  /// [show] and [lifeTabs] are what the question after the name chose. With
  /// them the profile starts with Getting started open.
  Future<void> create(
    String name,
    ThemeMode mode, {
    Set<String>? show,
    Map<String, bool>? lifeTabs,
  }) async {
    final store = await profiles.create(name, {
      'theme': mode.name,
      'show': ?show?.join(','),
      if (show != null) 'started': 'open',
    });
    await activate(store);
    if (lifeTabs == null) return;
    // Life keeps its own tabs. If this doesn't save, the profile still
    // opens, with every Life tab on.
    try {
      final life = session!.life as DurableLifeController;
      await life.saveViewPreferences({
        ...life.viewPreferences,
        'tabs': lifeTabs,
      });
    } catch (_) {}
  }

  Future<void> activate(LocalStore store) async {
    settings.removeListener(_persist);
    final previousSession = session;
    final preferences = await store.preferences();
    _saved = preferences;
    settings.themeMode =
        ThemeMode.values
            .where((m) => m.name == preferences['theme'])
            .firstOrNull ??
        ThemeMode.system;
    settings.effects = preferences['effects'] != 'false';
    settings.reduceMotion = preferences['reduceMotion'] == 'true';
    settings.sounds = preferences['sounds'] != 'false';
    settings.vibration = preferences['vibration'] != 'false';
    settings.compact = preferences['compact'] == 'true';
    settings.textScale = [
      1.0,
      1.5,
      2.0,
    ].where((v) => '$v' == preferences['textScale']).firstOrNull;
    final life = DurableLifeController(store);
    await life.initialize();
    final financialView = await store.financialView();
    final finance = LocalFinancialController(
      store,
      financialView.$1,
      accepted: financialView.$2,
    );
    // Debts whose paid-off moment has shown here (0.9, §10).
    finance.paidOffShown = {
      for (final id in (preferences['paidOffShown'] ?? '').split(','))
        if (id.isNotEmpty) id,
    };
    finance.onPaidOffShown = () => settings.change(() {});
    session = LocalSession(finance, this, life);
    previousSession?.dispose();
    session!.profile.name = await store.displayName();
    session!.profile.profileId = store.owner;
    session!.profile.devices.clear();
    session!.profile.devices['This installation'] =
        'Local only · encrypted storage';
    session!.hideAmounts = preferences['hideAmounts'] == 'true';
    session!.sharedDefaultGroup = preferences['sharedDefaultGroup'];
    session!.sharedSeenOnBehalf = {
      for (final id in (preferences['sharedSeenOnBehalf'] ?? '').split(','))
        if (id.isNotEmpty) id,
    };
    session!.sharedDismissed = {
      for (final id in (preferences['sharedDismissed'] ?? '').split(','))
        if (id.isNotEmpty) id,
    };
    // No saved choice (a profile from before What to show) stays null.
    session!.show = preferences['show'] == null
        ? null
        : {
            for (final t in preferences['show']!.split(','))
              if (t.isNotEmpty) t,
          };
    session!.calendarOff = {
      for (final t in (preferences['calendarOff'] ?? '').split(','))
        if (t.isNotEmpty) t,
    };
    // The picture: a built-in id, `photo` with its row, or the initial.
    final photo = preferences['picture'] == 'photo'
        ? await store.photo()
        : null;
    session!.profile.picture = photo != null
        ? PhotoPicture(photo)
        : parseBuiltIn(preferences['picture']) ?? const InitialPicture();
    session!.profile.sharePicture = preferences['pictureShare'] == 'true';
    session!.groceryNext = preferences['groceryNext'];
    session!.started = preferences['started'];
    session!.startedSkip = preferences['startedSkip'] == 'true';
    // Guided tours seen on this device (1.0).
    session!.toursSeen = {
      for (final id in (preferences['tours'] ?? '').split(','))
        if (id.isNotEmpty) id,
    };
    // Cook days remind under Meals (off until turned on); the source
    // exists from the start only when Meals is chosen.
    life.extraAgenda = (from, through) => [
      ...?session?._meals?.agenda(from, through),
      // My group tasks remind under Group tasks, off until turned on (0.8).
      ...?session?._groupTasks?.agenda(from, through),
    ];
    if (session!.show?.contains('meals') ?? false) session!.meals;
    if (!session!.local) session!.groupTasks;
    await life.startReminders(
      session!.finance,
      complete: () => session?.complete ?? false,
      // What may show is held at Private while App lock is on (R4), and a
      // reminder chimes only with Sounds on.
      locked: () => AppLock.instance.enabled,
      sounds: () => settings.sounds,
      watch: [AppLock.instance, settings],
    );
    settings.addListener(_persist);
    settings.change(() {});
    await connected.attach();
    notifyListeners();
  }

  void _persist() {
    final s = session;
    if (s == null || _disposed) return;
    var values = {
      'theme': settings.themeMode.name,
      'effects': '${settings.effects}',
      'reduceMotion': '${settings.reduceMotion}',
      'sounds': '${settings.sounds}',
      'vibration': '${settings.vibration}',
      'compact': '${settings.compact}',
      'textScale': '${settings.textScale}',
      'hideAmounts': '${s.hideAmounts}',
      'sharedDefaultGroup': ?s.sharedDefaultGroup,
      'sharedSeenOnBehalf': ?(s.sharedSeenOnBehalf.isEmpty
          ? null
          : s.sharedSeenOnBehalf.join(',')),
      'sharedDismissed': ?(s.sharedDismissed.isEmpty
          ? null
          : s.sharedDismissed.join(',')),
      // Debts whose paid-off moment has shown on this device (0.9).
      'paidOffShown': ?(s.localFinance.paidOffShown.isEmpty
          ? null
          : s.localFinance.paidOffShown.join(',')),
      // What to show, Getting started and the Calendar's newer sources. A
      // build from before 0.8 doesn't know these keys and drops them at its
      // next save, so everything shows there.
      'show': ?s.show?.join(','),
      'calendarOff': ?(s.calendarOff.isEmpty ? null : s.calendarOff.join(',')),
      'groceryNext': ?s.groceryNext,
      'started': ?s.started,
      if (s.startedSkip) 'startedSkip': 'true',
      // The profile picture (0.8). 0.7 drops these at its next save.
      'picture': ?s.profile.picture.preference,
      if (s.profile.sharePicture) 'pictureShare': 'true',
      // Guided tours seen (1.0). Older builds drop it at their next save.
      'tours': ?(s.toursSeen.isEmpty ? null : s.toursSeen.join(',')),
    };
    // While a guided tour runs, only its seen marks change (1.0).
    if (TourGate.running) {
      values = {..._saved}..remove('tours');
      if (s.toursSeen.isNotEmpty) values['tours'] = s.toursSeen.join(',');
    }
    _saved = values;
    final name = s.profile.name;
    _preferences = _preferences
        .then((_) => s.localFinance.store.savePreferences(name, values))
        .then((_) {
          preferenceError = null;
          if (!_disposed) notifyListeners();
        })
        .catchError((Object _) {
          preferenceError =
              'Preferences could not be saved. Check free storage and retry.';
          if (!_disposed) notifyListeners();
        });
  }

  Future<void> flushPreferences() => _preferences;
  Future<void> rename(String name) async {
    await flushPreferences();
    final store = session!.localFinance.store;
    await store.savePreferences(name, await store.preferences());
    session!.profile.name = name.trim();
    session!.profile.changed();
  }

  /// Saves the profile picture: the photo in `profile_picture` (any other
  /// choice deletes it), the choice in the preferences, then what my groups
  /// see when I share it.
  Future<void> setPicture(ProfilePicture picture) async {
    final s = session!;
    final store = s.localFinance.store;
    await flushPreferences();
    if (picture is PhotoPicture) {
      await store.savePhoto(picture.png);
    } else {
      await store.clearPhoto();
    }
    final wasShared = s.profile.sharePicture;
    s.profile.picture = picture;
    // The initial is what members see anyway; nothing stays shared.
    if (picture is InitialPicture) s.profile.sharePicture = false;
    _persist();
    await flushPreferences();
    s.profile.changed();
    if (wasShared) await sharePicture(explicit: picture is InitialPicture);
  }

  /// Show my picture in my groups. Off deletes the copy on the service.
  Future<void> setSharePicture(bool on) async {
    final s = session!;
    s.profile.sharePicture = on && s.profile.picture is! InitialPicture;
    _persist();
    await flushPreferences();
    s.profile.changed();
    await sharePicture(explicit: !on);
  }

  // The copy my groups get, made once per photo.
  Uint8List? _sharedFor;
  String? _shared;

  /// Queues what my groups should see, when this profile is connected and
  /// it differs from what was sent. A failure here never stops anything
  /// else: the next change or sync tries again.
  Future<void> sharePicture({bool explicit = false}) async {
    final s = session;
    if (s == null || s.local) return;
    try {
      final p = s.profile.picture;
      String? want;
      if (s.profile.sharePicture) {
        if (p is BuiltInPicture) want = p.id;
        if (p is PhotoPicture) {
          if (!identical(_sharedFor, p.png)) {
            _shared = sharedValue(p, await sharedCopy(p.png));
            _sharedFor = p.png;
          }
          want = _shared;
        }
      }
      // The upload picks it up like any other waiting change.
      await s.localFinance.store.queuePicture(want, explicit: explicit);
    } catch (_) {}
  }

  Future<void> close() async {
    await flushPreferences();
    await (session?.life as DurableLifeController?)?.close();
    await session?.closeSources();
    await connected.close();
    await profiles.close();
  }

  Future<void> removeLocalProfile(String expectedOwner) async {
    if (session?.localFinance.store.owner != expectedOwner) {
      reject('This profile changed. Open Remove again and check it.');
    }
    settings.removeListener(_persist);
    await flushPreferences();
    await connected.detachForLocalRemoval();
    await (session!.life as DurableLifeController).device
        ?.removeOwnedNotifications();
    await (session!.life as DurableLifeController).close();
    await session!.closeSources();
    await profiles.removeLocal(expectedOwner);
    // App lock's record goes with the profile (0.9).
    await AppLock.instance.forget(expectedOwner);
    final previous = session;
    session = null;
    previous?.dispose();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    settings.removeListener(_persist);
    session?.dispose();
    super.dispose();
  }
}

class LocalSession extends PrototypeSession {
  LocalSession(
    LocalFinancialController controller,
    this.runtime,
    DurableLifeController life,
  ) : super(financial: controller, lifeController: life, production: true) {
    controller.privacyHidden = () => hideAmounts;
    controller.syncLatest = runtime.connected.syncNow;
    runtime.connected.addListener(notifyListeners);
  }
  final LocalRuntime runtime;

  /// The connected account was deleted while this app was open. Not saved:
  /// nothing on the device records it, so a restart can't know.
  bool accountDeleted = false;
  LocalFinancialController get localFinance =>
      finance as LocalFinancialController;

  /// Groceries, on this profile's lists tables. Made the first time a
  /// screen asks, and stopped with the session.
  LocalGroceries get groceries =>
      _groceries ??= LocalGroceries(localFinance.store)
        ..addListener(_groceriesChanged);
  LocalGroceries? _groceries;
  bool _groceriesUsed = false;

  /// Meals, on the same lists tables through Groceries' source. Made the
  /// first time a screen asks, or at start when Meals is chosen, so cook
  /// days can remind.
  MealsSource get meals =>
      _meals ??= MealsSource(groceries)..addListener(_mealsChanged);
  MealsSource? _meals;
  bool _mealsUsed = false;

  /// My group tasks with a due date (0.8), for Life's Calendar and the Group
  /// tasks reminder type. Made at start on a profile that syncs.
  GroupTaskDues get groupTasks => _groupTasks ??= GroupTaskDues(
    localFinance.store,
    () => runtime.connected.binding?['remote_owner'] as String?,
  )..addListener(_groupTasksChanged);
  GroupTaskDues? _groupTasks;

  void _groupTasksChanged() {
    final life = this.life;
    if (life is DurableLifeController) unawaited(life.device?.reconcile());
    notifyListeners();
  }

  void _mealsChanged() {
    // A cook day added or moved changes what reminds.
    final life = this.life;
    if (life is DurableLifeController) unawaited(life.device?.reconcile());
    final used = _meals?.inUse ?? false;
    if (used == _mealsUsed) return;
    _mealsUsed = used;
    notifyListeners();
  }

  /// Life's tab row follows whether Groceries holds something, so the
  /// session says when that changes, not on every tick.
  void _groceriesChanged() {
    final used = _groceries?.inUse ?? false;
    if (used == _groceriesUsed) return;
    _groceriesUsed = used;
    notifyListeners();
  }

  @override
  bool get empty => finance.accounts.isEmpty;
  @override
  bool get local => !runtime.connected.connected;
  @override
  bool get complete => runtime.connected.complete;
  @override
  bool get pending => runtime.connected.pendingCount > 0;
  @override
  BigInt? get accepted => !complete
      ? null
      : local
      ? finance.liquid
      : localFinance.acceptedLiquid;
  @override
  BigInt? get projected => pending && complete ? finance.liquid : null;
  @override
  bool get needsReview =>
      runtime.connected.reviewCount > 0 ||
      runtime.connected.lifeReviewCount > 0;
  @override
  String get syncLabel => runtime.connected.label;
  @override
  String get coverage => runtime.connected.connected
      ? !complete
            ? 'Initial download incomplete. Complete balances are unavailable.'
            : '${finance.accounts.length} accounts · accepted history and $pendingCount waiting commands · PHP · Asia/Manila'
      : super.coverage;
  int get pendingCount =>
      runtime.connected.pendingCount + runtime.connected.lifePendingCount;

  /// Everything to review is a Life edit, so Life is where to look.
  bool get lifeOnlyReview =>
      runtime.connected.reviewCount == 0 &&
      runtime.connected.lifeReviewCount > 0;

  /// Stops Groceries, Meals and group tasks reading before the database
  /// closes, so a read they started isn't cut off (and lost) by the close.
  Future<void> closeSources() async {
    await _meals?.close();
    await _groceries?.close();
    await _groupTasks?.close();
  }

  @override
  void dispose() {
    runtime.connected.removeListener(notifyListeners);
    _meals?.dispose();
    _groceries?.dispose();
    _groupTasks?.dispose();
    super.dispose();
  }

  @override
  void togglePrivacy() {
    super.togglePrivacy();
    localFinance.changed();
    runtime._persist();
  }

  @override
  void setStarted(String? value, {bool? skip}) {
    super.setStarted(value, skip: skip);
    runtime._persist();
  }

  @override
  void setShow(Set<String> value) {
    super.setShow(value);
    runtime._persist();
  }

  @override
  void setCalendarOff(Set<String> value) {
    super.setCalendarOff(value);
    runtime._persist();
  }

  @override
  void setGroceryNext(String? id) {
    super.setGroceryNext(id);
    runtime._persist();
  }

  @override
  void markTourSeen(String tour) {
    if (toursSeen.contains(tour)) return;
    super.markTourSeen(tour);
    runtime._persist();
  }

  @override
  void reset() =>
      throw StateError('A production profile cannot be reset as a demo.');
  @override
  void select(OverviewScenario value) =>
      throw StateError('Production does not use synthetic scenarios.');
}
