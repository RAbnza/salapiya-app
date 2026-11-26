import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';

import '../local/local_store.dart';
import 'update_install.dart';
import 'updates.dart';

/// `life_device` as the updater's notes: this profile, this device, never
/// synced or in a backup. Only `update:` keys go through here.
class DeviceUpdateStore implements UpdateStore {
  const DeviceUpdateStore(this.store);
  final LocalStore store;
  @override
  Future<String?> readUpdateNote(String key) async {
    assert(key.startsWith('update:'));
    final rows = await store.db.getAll(
      'SELECT value FROM life_device WHERE key=?',
      [key],
    );
    return rows.isEmpty ? null : rows.single['value'] as String;
  }

  @override
  Future<void> writeUpdateNote(String key, String value) {
    assert(key.startsWith('update:'));
    return store.db.execute(
      'INSERT INTO life_device VALUES(?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value',
      [key, value],
    );
  }
}

/// Where a download is.
enum UpdatePhase { idle, downloading, installing }

/// The updater for one open profile: what's on offer, the last check, the
/// setting, and a download in progress. Made by the shell for a real
/// profile, never for the demo.
class UpdateController extends ChangeNotifier {
  UpdateController({
    required this.checker,
    this.online,
    this.downloads = updateDownloads,
    this.open = httpOpen,
  });
  final UpdateChecker checker;

  /// False while sync says it's waiting for a connection.
  final bool Function()? online;
  final Future<Directory> Function() downloads;
  final DownloadOpen open;
  UpdateStore get store => checker.store;

  UpdateOffer? offer;
  DateTime? lastChecked;
  bool automatic = true;

  /// A check I asked for is running, and what it found.
  bool checking = false;
  UpdateCheck? answer;

  /// The build Not now was chosen for, on the Overview.
  int? later;

  UpdatePhase phase = UpdatePhase.idle;
  int received = 0;

  /// What went wrong with the last download or hand-off, in plain words.
  String? problem;

  /// The shell's part in installing: the last backup and the waiting count
  /// for the before-install sheet, Backup & Recovery, and on Windows
  /// finishing writes and closing the database before the app quits.
  Future<({String at, bool changed})?> Function()? lastBackup;
  int Function()? waiting;
  VoidCallback? openBackup;
  Future<void> Function()? flush, closeData;

  /// A context that outlives the page Install was pressed on, for
  /// Android's permission sheet after a long download.
  BuildContext? Function()? host;
  bool _cancel = false, _disposed = false;

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  /// Reads what's saved (no request), clears old downloads, then checks if a
  /// day has passed.
  Future<void> start() async {
    try {
      automatic = await updatesAutomatic(store);
      final raw = await store.readUpdateNote(updateLaterKey);
      later = raw == null ? null : (jsonDecode(raw) as Map)['build'] as int?;
      offer = await checker.saved();
      lastChecked = await checker.lastChecked();
    } catch (_) {
      // Nothing saved can be read: it checks as if new.
    }
    _changed();
    unawaited(downloads().then(clearUpdateDownloads, onError: (_) {}));
    await checkIfDue();
  }

  /// The automatic check: honours the setting and the daily limit.
  Future<void> checkIfDue() async {
    if (checking || phase != UpdatePhase.idle) return;
    await _run(automatic: true);
  }

  /// Check for updates, in Help.
  Future<void> checkNow() async {
    if (checking) return;
    checking = true;
    answer = null;
    _changed();
    answer = await _run(automatic: false);
    checking = false;
    _changed();
  }

  Future<UpdateCheck> _run({required bool automatic}) async {
    UpdateCheck found;
    try {
      found = await checker.check(
        automatic: automatic,
        online: online?.call() ?? true,
      );
    } catch (_) {
      found = const UpdateFailed();
    }
    switch (found) {
      case UpdateAvailable(offer: final o):
        offer = o;
      case UpdateCurrent():
        offer = null;
      default:
    }
    if (found is UpdateAvailable || found is UpdateCurrent) {
      try {
        lastChecked = await checker.lastChecked();
      } catch (_) {}
    }
    _changed();
    return found;
  }

  Future<void> setAutomatic(bool on) async {
    automatic = on;
    _changed();
    await setUpdatesAutomatic(store, on);
    if (on) unawaited(checkIfDue());
  }

  /// Hides the Overview's notice for this version on this device.
  Future<void> notNow() async {
    later = offer?.manifest.build;
    _changed();
    await store.writeUpdateNote(updateLaterKey, jsonEncode({'build': later}));
  }

  bool get noticeShown => offer != null && later != offer!.manifest.build;

  /// Downloads the offer and checks it. Null when it stopped; [problem] says
  /// why, except for a cancel.
  Future<File?> download() async {
    final o = offer;
    if (o == null || phase != UpdatePhase.idle) return null;
    phase = UpdatePhase.downloading;
    received = 0;
    problem = null;
    _cancel = false;
    _changed();
    var shown = -1;
    try {
      final file = await downloadUpdate(
        o.asset,
        await downloads(),
        open: open,
        cancelled: () => _cancel,
        progress: (n) {
          received = n;
          // A redraw per percent, not per chunk.
          final percent = n * 100 ~/ o.asset.size;
          if (percent != shown) {
            shown = percent;
            _changed();
          }
        },
      );
      return file;
    } on UpdateDownloadException catch (e) {
      phase = UpdatePhase.idle;
      problem = switch (e.why) {
        DownloadProblem.cancelled => null,
        DownloadProblem.network => 'The download stopped, so nothing was installed. Check your connection and try again.',
        DownloadProblem.mismatch => 'The download didn’t match what the release lists, so it was deleted. Nothing was installed.',
        DownloadProblem.storage => 'The download couldn’t be saved on this device. Nothing was installed.',
      };
      _changed();
      return null;
    } catch (_) {
      phase = UpdatePhase.idle;
      problem = 'The download couldn’t be saved on this device. Nothing was installed.';
      _changed();
      return null;
    }
  }

  void cancelDownload() => _cancel = true;

  /// The download is checked and about to be handed over.
  void installing() {
    phase = UpdatePhase.installing;
    _changed();
  }

  /// The hand-off is done or didn't happen; [why] says what went wrong.
  void finished([String? why]) {
    phase = UpdatePhase.idle;
    problem = why;
    _changed();
  }

  @override
  void dispose() {
    _disposed = true;
    _cancel = true;
    super.dispose();
  }
}

/// The open profile's updater, for Help, Settings and the Overview. Null in
/// the demo and in tests that don't give one.
class UpdateScope extends InheritedNotifier<UpdateController> {
  const UpdateScope({
    super.key,
    UpdateController? updates,
    required super.child,
  }) : super(notifier: updates);
  static UpdateController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<UpdateScope>()?.notifier;
}
