import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../app/tour_sample.dart';
import '../local/finance_domain.dart' show civilToday, newLocalId, reject;
import '../local/local_runtime.dart';
import '../profile/picture_data.dart';
import '../prototype/scenarios.dart';
import 'group_files.dart';
import 'group_glance.dart';
import 'group_tools.dart';
import 'shared_data.dart';
import 'shared_demo.dart';
import 'shared_domain.dart';
import 'shared_pages.dart' show SharedPrivateActions;
import 'shared_repository.dart';
import 'shared_screen.dart' show SharedNativeForms;

/// What Shared Expenses is showing, kept outside the section's screen. The
/// shell keys that screen on its tab, so anything held there is lost on every
/// tab change: the repository would reload and the chosen group reset.
class SharedHub extends ChangeNotifier {
  SharedHub(this.session) {
    // A section tour's sample (1.0) comes and goes.
    TourSample.listenable.addListener(_sampleChanged);
    _amountsHidden = this.session.hideAmounts;
    this.session.addListener(_sessionChanged);
    final session = this.session;
    if (session is LocalSession) {
      final repo = SharedRepository(
        session.runtime,
        session.localFinance.store,
      );
      this.repo = repo;
      private = SharedNativeForms(this, session);
      repo
        ..addListener(notifyListeners)
        ..open();
    }
  }
  final PrototypeSession session;

  /// Null in the demo build.
  SharedRepository? repo;
  SharedPrivateActions? private;

  /// The group chosen this session. Null until the user picks one.
  String? selected;

  /// The user asked to see every group, even if one would open by itself.
  bool choosing = false;

  /// The Groups tour's sample opens on its groups (1.0, picked 21 Dec), and
  /// the tour opens the Household from there. The profile's own [selected]
  /// and [choosing] stay as they were.
  bool sampleChoosing = false;

  void _sampleChanged() {
    if (!TourSample.on) sampleChoosing = false;
    notifyListeners();
  }

  late bool _amountsHidden;

  /// Hide amounts turned on or off: a group page already open listens to
  /// this hub only, so it kept its figures as they were (1.0, milestone 5).
  void _sessionChanged() {
    if (_amountsHidden == session.hideAmounts) return;
    _amountsHidden = session.hideAmounts;
    notifyListeners();
  }

  /// Opens Profile › Connection; the shell sets this.
  VoidCallback? openConnection;

  final _tools = <String, GroupToolsSource>{};

  /// Group attachments (R14): the private bucket once connected, kept per
  /// profile on this device; the demo's are in memory, and so are the tour
  /// sample's, so a tour never reaches the network.
  AttachmentStore get files => TourSample.on ? sampleGroupFiles : _files;
  late final AttachmentStore _files = () {
    final s = session;
    if (s is LocalSession && repo != null) {
      return SupabaseAttachments(
        client: () => s.runtime.connected.flow?.client,
        profile: () => s.profile.profileId,
      );
    }
    return demoAttachments();
  }();
  final _groceries = <String, GroupGroceries>{};

  /// A group's lists, tasks, notes, plans and repeating bills (0.8), read
  /// once a session and kept, so a change of tab doesn't reload them. A
  /// tour sample's group has the sample's own, in memory.
  GroupToolsSource toolsFor(SharedGroup g) =>
      isSampleGroup(g.id) ? sampleGroupTools(g.id) : _ownTools(g);

  GroupToolsSource _ownTools(SharedGroup g) => _tools[g.id] ??= () {
    final s = session;
    final GroupToolsSource tools = s is LocalSession && repo != null
        ? LocalGroupTools(s.localFinance.store, g.id)
        : demoGroupTools(g.id, civilToday());
    tools.addListener(notifyListeners);
    unawaited(tools.load());
    return tools;
  }();

  /// A group's shopping lists, in Life's shopping view.
  GroupGroceries groceriesFor(SharedGroup g) =>
      _groceries[g.id] ??= GroupGroceries(toolsFor(g));

  // A group's picture (Profile picture review 1): the newest `groupLook`,
  // a built-in id or a photo in the group's files. Photos are read once a
  // session and kept.
  final _lookPhotos = <String, Uint8List?>{};

  Map<String, String>? _look(SharedGroup g) =>
      repo != null ? repo!.looks[g.id] : toolsFor(g).look?.fields;

  /// The group's picture, or null for its initial. A photo still loading,
  /// or one that can't be read here (offline and not seen yet), shows the
  /// initial too.
  ProfilePicture? groupPicture(SharedGroup g) {
    final look = _look(g);
    if (look == null) return null;
    final file = GroupFile.parse(look['files'] ?? '');
    if (file == null) return parseBuiltIn(look['picture']);
    if (!_lookPhotos.containsKey(file.object)) {
      _lookPhotos[file.object] = null;
      unawaited(
        files.read(g.id, file).then((bytes) {
          if (bytes != null && squarePng(bytes, photoSide, maxPhotoPng)) {
            _lookPhotos[file.object] = bytes;
            notifyListeners();
          } else {
            // Tried again the next time it's asked for.
            _lookPhotos.remove(file.object);
          }
        }),
      );
    }
    final png = _lookPhotos[file.object];
    return png == null ? null : PhotoPicture(png);
  }

  /// Sets the group's picture; the server lets only the main admin and
  /// admins. A photo goes to the group's files first, so it needs a
  /// connection; the one it replaces is removed when this device can.
  Future<void> setGroupPicture(SharedGroup g, ProfilePicture picture) async {
    final tools = toolsFor(g);
    await tools.load();
    final was = tools.look;
    final old = GroupFile.parse(was?.fields['files'] ?? '');
    var fields = {
      'picture': picture is BuiltInPicture ? picture.id : '',
      'files': '',
    };
    if (picture is PhotoPicture) {
      if (!files.canAdd) reject('A photo for the group needs a connection.');
      final file = GroupFile(
        id: newLocalId(),
        ext: 'png',
        bytes: picture.png.length,
        name: 'Group picture.png',
      );
      await files.upload(g.id, file, picture.png);
      _lookPhotos[file.object] = picture.png;
      fields = {'picture': '', 'files': file.line};
    }
    await tools.saveList('groupLook', fields, was: was);
    if (old != null && old.line != fields['files']) {
      try {
        await files.remove(g.id, old);
      } catch (_) {
        // Another admin's upload stays; only the group's members read it.
      }
    }
    notifyListeners();
  }

  void choose(String id) {
    if (TourSample.on) {
      sampleChoosing = false;
      notifyListeners();
      return;
    }
    if (selected == id && !choosing) return;
    selected = id;
    choosing = false;
    notifyListeners();
  }

  void showChooser() {
    if (TourSample.on) {
      sampleChoosing = true;
      notifyListeners();
      return;
    }
    selected = null;
    choosing = true;
    notifyListeners();
  }

  String? get defaultGroup => session.sharedDefaultGroup;

  /// Saved with the profile's settings, so changing one can't lose the other.
  void setDefault(String? id) {
    session.sharedDefaultGroup = id;
    final local = session;
    if (local is LocalSession) local.runtime.settings.change(() {});
    notifyListeners();
  }

  /// Dismisses refused group changes on this device (Simpler groups). They
  /// stay on record and never send again; they stop being listed here and
  /// counted toward Needs review. Saved with the profile's settings, as the
  /// default group is; the newest 500 are kept.
  void dismiss(Iterable<String> ids) {
    final set = session.sharedDismissed..addAll(ids);
    while (set.length > 500) {
      set.remove(set.first);
    }
    final local = session;
    if (local is LocalSession) {
      local.runtime.settings.change(() {});
      unawaited(local.runtime.connected.refresh());
    }
    notifyListeners();
  }

  /// The group to show, or null when the user should choose one. What was
  /// chosen this session comes first, then the default if it can still be
  /// used. An only group opens by itself: archived and left ones don't count.
  /// A section tour's sample shows its Household, or its groups while
  /// [sampleChoosing]; the profile's own groups ([own]) go on as before
  /// under it.
  SharedGroup? group(SharedSource s) {
    if (TourSample.on && sampleChoosing) return null;
    final sample = TourSample.on ? sampleGroup(s) : null;
    if (sample != null) return sample;
    if (choosing) return null;
    SharedGroup? byId(String? id) =>
        s.groups.where((g) => g.id == id).firstOrNull;
    final chosen = byId(selected);
    if (chosen != null) return chosen;
    final current = sharedGroupRows(s).where((r) => r.current).toList();
    final fallback = current.where((r) => r.group.id == defaultGroup);
    if (fallback.isNotEmpty) return fallback.first.group;
    if (current.length == 1) return current.single.group;
    return s.groups.length == 1 ? s.groups.single : null;
  }

  /// My current groups for the Windows Overview (milestone 13). Read only:
  /// it reads the groups this hub already holds and each group's tools,
  /// which only read. It never opens the repository again, writes or
  /// reconciles, so the Overview and a group's own page show the same
  /// figures.
  GroupsGlance overview() {
    final s = source();
    return GroupsGlance(s, [
      for (final r in sharedGroupRows(s))
        if (r.current)
          GroupGlance(
            r,
            groupTools(r.group).isEmpty ? null : toolsFor(r.group),
          ),
    ]);
  }

  /// Shows the group with a payment waiting for the user. The count people
  /// follow here covers every group, so the one on show may have none.
  void focusWaiting() {
    final row = sharedGroupRows(source()).where((r) => r.toConfirm > 0);
    if (row.isNotEmpty) choose(row.first.group.id);
    // Nothing to confirm: a default or an only group still opens as usual.
  }

  /// What Groups shows: the profile's own groups, or a section tour's
  /// sample while it shows (1.0, milestone 4).
  SharedSource source() => TourSample.on ? sampleSharedSource(session) : own();

  /// The profile's own groups, whatever a tour shows. The shell's own
  /// counts and lists read these, so nothing outside the section changes
  /// under a tour's dim.
  SharedSource own() {
    final repo = this.repo;
    if (repo == null) {
      return demoSharedSource(session, pictureOf: groupPicture);
    }
    final local = session as LocalSession;
    final connected = repo.actor != null;
    return SharedSource(
      today: civilToday(),
      groups: repo.groups,
      loaded: repo.loaded,
      connected: connected,
      online: connected && repo.online,
      complete: session.complete,
      hidden: session.hideAmounts,
      amount: session.amount,
      writer: repo,
      profileName: session.profile.name,
      actor: repo.actor,
      intents: repo.intents,
      dismissed: session.sharedDismissed,
      drafts: repo.drafts,
      reviews: repo.reviews,
      current: local.localFinance.snapshot.current,
      accountName: (id) => local.localFinance.snapshot.accounts
          .where((a) => a.id == id)
          .firstOrNull
          ?.name,
      error: repo.error,
      pendingCount: local.runtime.connected.sharedPendingCount,
      needsReview: session.needsReview,
      syncLabel: session.syncLabel,
      onReview: openConnection,
      onConnect: openConnection,
      pictures: repo.pictures,
      groupPictures: {for (final g in repo.groups) g.id: ?groupPicture(g)},
    );
  }

  @override
  void dispose() {
    TourSample.listenable.removeListener(_sampleChanged);
    session.removeListener(_sessionChanged);
    for (final g in _groceries.values) {
      g.dispose();
    }
    for (final t in _tools.values) {
      t
        ..removeListener(notifyListeners)
        ..dispose();
    }
    repo?.removeListener(notifyListeners);
    repo?.dispose();
    super.dispose();
  }
}

/// Lets the record page and Money's share flow reach Shared Expenses.
class SharedScope extends InheritedNotifier<SharedHub> {
  const SharedScope({super.key, required SharedHub hub, required super.child})
    : super(notifier: hub);
  static SharedHub? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SharedScope>()?.notifier;
}
