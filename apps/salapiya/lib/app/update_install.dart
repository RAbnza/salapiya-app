import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app_lock.dart' show AppLock;
import 'updates.dart';

// Downloading and handing over an update (0.8, 3.19). The file goes to a
// folder of its own, is checked against the signed manifest's size and
// SHA-256 as it arrives, and only a file that matches is handed to Android's
// installer or Windows setup. Anything else is deleted and nothing changes.

/// Why a download stopped. Every one of them leaves nothing behind.
enum DownloadProblem { cancelled, network, mismatch, storage }

class UpdateDownloadException implements Exception {
  const UpdateDownloadException(this.why);
  final DownloadProblem why;
  @override
  String toString() => 'UpdateDownloadException(${why.name})';
}

/// Opens [url] for reading. Tests pass their own; the app uses [httpOpen].
typedef DownloadOpen = Future<Stream<List<int>>> Function(Uri url);

/// The real download: redirects followed (GitHub sends release files from
/// another host), a plain User-Agent, and a stall of 30 seconds ends it.
Future<Stream<List<int>>> httpOpen(Uri url) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 20)
    ..userAgent = 'Salapiya';
  try {
    final request = await client.getUrl(url);
    final response = await request.close();
    if (response.statusCode != 200) {
      throw HttpException('HTTP ${response.statusCode}');
    }
    Stream<List<int>> body() async* {
      try {
        await for (final chunk in response.timeout(
          const Duration(seconds: 30),
        )) {
          yield chunk;
        }
      } finally {
        client.close(force: true);
      }
    }

    return body();
  } catch (_) {
    client.close(force: true);
    rethrow;
  }
}

class _Digest implements Sink<crypto.Digest> {
  crypto.Digest? value;
  @override
  void add(crypto.Digest data) => value = data;
  @override
  void close() {}
}

/// Downloads [asset] into [folder] as `<name>.part`, hashing as it goes,
/// stopping as soon as it's longer than the manifest says, and renames it to
/// `<name>` only when its size and SHA-256 match. On any failure both files
/// are deleted and [UpdateDownloadException] says why.
Future<File> downloadUpdate(
  UpdateAsset asset,
  Directory folder, {
  DownloadOpen open = httpOpen,
  void Function(int received)? progress,
  bool Function()? cancelled,
}) async {
  final url = asset.url;
  if (url == null) {
    throw const UpdateDownloadException(DownloadProblem.mismatch);
  }
  final part = File(p.join(folder.path, '${asset.name}.part'));
  final done = File(p.join(folder.path, asset.name));
  IOSink? sink;
  try {
    try {
      await folder.create(recursive: true);
      if (await done.exists()) await done.delete();
      sink = part.openWrite();
    } on FileSystemException {
      throw const UpdateDownloadException(DownloadProblem.storage);
    }
    final digest = _Digest();
    final hasher = crypto.sha256.startChunkedConversion(digest);
    var received = 0;
    try {
      final stream = await open(url);
      await for (final chunk in stream) {
        if (cancelled?.call() ?? false) {
          throw const UpdateDownloadException(DownloadProblem.cancelled);
        }
        received += chunk.length;
        if (received > asset.size) {
          throw const UpdateDownloadException(DownloadProblem.mismatch);
        }
        hasher.add(chunk);
        sink.add(chunk);
        progress?.call(received);
      }
    } on UpdateDownloadException {
      rethrow;
    } on FileSystemException {
      throw const UpdateDownloadException(DownloadProblem.storage);
    } catch (_) {
      throw const UpdateDownloadException(DownloadProblem.network);
    }
    hasher.close();
    try {
      await sink.flush();
      await sink.close();
    } catch (_) {
      throw const UpdateDownloadException(DownloadProblem.storage);
    }
    sink = null;
    if (received != asset.size || '${digest.value}' != asset.sha256) {
      throw const UpdateDownloadException(DownloadProblem.mismatch);
    }
    try {
      return await part.rename(done.path);
    } on FileSystemException {
      throw const UpdateDownloadException(DownloadProblem.storage);
    }
  } catch (error) {
    try {
      await sink?.close();
    } catch (_) {}
    for (final file in [part, done]) {
      try {
        if (await file.exists()) await file.delete();
      } catch (_) {}
    }
    if (error is UpdateDownloadException) rethrow;
    throw const UpdateDownloadException(DownloadProblem.storage);
  }
}

/// Only the updater's own files, so nothing else in the folder is touched.
final _updateFile = RegExp(
  r'^Salapiya-\d+\.\d+\.\d+-(android(-arm64)?\.apk|windows-x64-setup\.exe)(\.part)?$',
);

/// Deletes downloads left from an earlier run: an installed update, one
/// Android's installer was closed on, or one that was cut off.
Future<void> clearUpdateDownloads(Directory folder) async {
  try {
    if (!await folder.exists()) return;
    await for (final entry in folder.list()) {
      if (entry is File && _updateFile.hasMatch(p.basename(entry.path))) {
        try {
          await entry.delete();
        } catch (_) {
          // Setup may still be closing; the next start takes it.
        }
      }
    }
  } catch (_) {}
}

/// Where downloads go: `%LOCALAPPDATA%\Salapiya\updates` on Windows, and the
/// app's private cache on Android (the folder its FileProvider shares).
Future<Directory> updateDownloads() async {
  if (Platform.isWindows) {
    final base =
        Platform.environment['LOCALAPPDATA'] ??
        (await getApplicationSupportDirectory()).path;
    return Directory(p.join(base, 'Salapiya', 'updates'));
  }
  return Directory(
    p.join((await getTemporaryDirectory()).path, 'salapiya-updates'),
  );
}

/// Android's side (`MainActivity`, channel `salapiya/update`).
class AndroidUpdates {
  const AndroidUpdates();
  static const _channel = MethodChannel('salapiya/update');

  /// Whether "Install unknown apps" is on for Salapiya (always on below
  /// Android 8, where it's one switch for the whole phone).
  Future<bool> canInstall() async =>
      await _channel.invokeMethod<bool>('canInstall') ?? false;

  /// Opens Salapiya's own "Install unknown apps" page.
  Future<void> openInstallSettings() {
    AppLock.instance.leaving();
    return _channel.invokeMethod<void>('openInstallSettings');
  }

  /// Hands [apk] to Android's installer, which asks me to confirm, checks
  /// the signature and refuses a lower versionCode.
  Future<bool> install(File apk) async {
    AppLock.instance.leaving();
    return await _channel.invokeMethod<bool>('install', {'path': apk.path}) ??
        false;
  }
}

/// Starts Windows setup silently; `/RELAUNCH` makes it open Salapiya again
/// when it's done (a `[Run]` entry in salapiya.iss). Throws if setup can't
/// start, before anything is closed.
Future<void> startWindowsSetup(File setup) => Process.start(setup.path, const [
  '/SILENT',
  '/SUPPRESSMSGBOXES',
  '/NORESTART',
  '/RELAUNCH',
], mode: ProcessStartMode.detached);
