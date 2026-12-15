import 'dart:async';
import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';

import 'release_identity.dart';
import 'update_key.dart';

// Updates (0.8, 3.19, R7). The app asks GitHub Releases for the latest
// release once a day, and trusts only a manifest signed with my update key:
// it lists the version, the build and every file with its size and SHA-256.
// Anything that doesn't verify, isn't newer, or has no file for this device is
// shown as nothing at all.

/// Where releases are published. The repository is public, so reading it
/// needs no account.
const updateRepository = 'RAbnza/salapiya-app';

/// The application the manifest must name.
const updateApplication = 'dev.salapiya.salapiya';

/// The two assets each release carries for the updater.
const manifestAssetName = 'salapiya-release.json';
const signatureAssetName = 'salapiya-release.json.sig';

/// A test feed for the updater's test builds, set with
/// --dart-define=SALAPIYA_UPDATE_FEED=<a release's API URL>. In a build that
/// doesn't name it, this is a constant empty string and the branch is
/// compiled out. Real release builds never name it.
const updateTestFeed = String.fromEnvironment('SALAPIYA_UPDATE_FEED');

/// The release the app asks about: the latest (which skips drafts and
/// pre-releases), or the test feed.
Uri get updateFeed => updateTestFeed.isEmpty
    ? Uri.parse(
        'https://api.github.com/repos/$updateRepository/releases/latest',
      )
    : Uri.parse(updateTestFeed);

/// A day between automatic checks, and an hour after one that failed.
const updateCheckEvery = Duration(days: 1);
const updateRetryAfterFailure = Duration(hours: 1);

/// The largest manifest, signature and release answer the app reads.
const _maxSmallBody = 512 * 1024;

enum UpdatePlatform { android, windows }

/// The build number in "0.7.0+9", or 0 when there isn't one.
int buildOf(String version) =>
    int.tryParse(version.split('+').elementAtOrNull(1) ?? '') ?? 0;

/// "0.7.0" from "0.7.0+9".
String versionNameOf(String version) => version.split('+').first;

/// One file a release offers, as the signed manifest lists it.
@immutable
class UpdateAsset {
  const UpdateAsset({
    required this.name,
    required this.platform,
    required this.abi,
    required this.size,
    required this.sha256,
    this.url,
  });
  final String name, abi, sha256;
  final UpdatePlatform platform;
  final int size;

  /// Where to download it, from the release's own asset list. Not signed:
  /// the size and hash are what's checked.
  final Uri? url;

  UpdateAsset at(Uri url) => UpdateAsset(
    name: name,
    platform: platform,
    abi: abi,
    size: size,
    sha256: sha256,
    url: url,
  );
}

/// The signed manifest, `salapiya-release.json`.
@immutable
class ReleaseManifest {
  const ReleaseManifest({
    required this.tag,
    required this.version,
    required this.build,
    required this.notes,
    required this.assets,
    this.published,
  });
  final String tag, version, notes;
  final int build;
  final DateTime? published;
  final List<UpdateAsset> assets;

  static final _version = RegExp(r'^\d+\.\d+\.\d+$');
  static final _hex = RegExp(r'^[0-9a-f]{64}$');

  /// Reads a manifest, or throws [FormatException] for anything that isn't
  /// exactly the shape `sign-release.mjs` writes.
  static ReleaseManifest parse(List<int> bytes) {
    final Object? json;
    try {
      json = jsonDecode(utf8.decode(bytes));
    } catch (_) {
      throw const FormatException('The manifest isn’t JSON.');
    }
    if (json is! Map) throw const FormatException('The manifest isn’t JSON.');
    T field<T>(Map m, String key) {
      final value = m[key];
      if (value is! T) throw FormatException('The manifest’s $key is wrong.');
      return value;
    }

    if (field<int>(json, 'schema') != 1) {
      throw const FormatException('The manifest’s schema is unknown.');
    }
    if (field<String>(json, 'app') != updateApplication) {
      throw const FormatException('The manifest is for another app.');
    }
    final version = field<String>(json, 'version');
    final build = field<int>(json, 'build');
    final tag = field<String>(json, 'tag');
    if (!_version.hasMatch(version) || build <= 0) {
      throw const FormatException('The manifest’s version is wrong.');
    }
    if (tag != 'salapiya-v$version') {
      throw const FormatException('The manifest’s tag is wrong.');
    }
    final assets = <UpdateAsset>[];
    for (final a in field<List>(json, 'assets')) {
      if (a is! Map) throw const FormatException('An asset is wrong.');
      final name = field<String>(a, 'name');
      final size = field<int>(a, 'size');
      final sha = field<String>(a, 'sha256');
      final platform = switch (field<String>(a, 'platform')) {
        'android' => UpdatePlatform.android,
        'windows' => UpdatePlatform.windows,
        _ => throw const FormatException('An asset’s platform is unknown.'),
      };
      // The name becomes a file name on the device.
      if (name.isEmpty ||
          name.contains('/') ||
          name.contains(r'\') ||
          name.contains('..') ||
          size <= 0 ||
          !_hex.hasMatch(sha)) {
        throw const FormatException('An asset is wrong.');
      }
      assets.add(
        UpdateAsset(
          name: name,
          platform: platform,
          abi: field<String>(a, 'abi'),
          size: size,
          sha256: sha,
        ),
      );
    }
    final published = json['published'];
    return ReleaseManifest(
      tag: tag,
      version: version,
      build: build,
      notes: (json['notes'] as Object?) is String
          ? (json['notes'] as String).trim()
          : '',
      assets: assets,
      published: published is String ? DateTime.tryParse(published) : null,
    );
  }
}

/// Whether [signature] (base64, one line) is my key's Ed25519 signature of
/// exactly [bytes]. Never throws.
Future<bool> verifyManifest(
  List<int> bytes,
  String signature, {
  String publicKey = salapiyaUpdatePublicKey,
}) async {
  try {
    final sig = base64.decode(signature.trim());
    final key = base64.decode(publicKey);
    if (sig.length != 64 || key.length != 32) return false;
    return await Ed25519().verify(
      bytes,
      signature: Signature(
        sig,
        publicKey: SimplePublicKey(key, type: KeyPairType.ed25519),
      ),
    );
  } catch (_) {
    return false;
  }
}

/// The file for this device: Windows' x64 setup; on an arm64 phone the
/// arm64 APK when the release has one (same versionCode, S10), otherwise the
/// universal APK.
UpdateAsset? pickAsset(
  ReleaseManifest manifest,
  UpdatePlatform platform, {
  bool arm64 = false,
}) {
  final mine = [
    for (final a in manifest.assets)
      if (a.platform == platform) a,
  ];
  UpdateAsset? withAbi(String abi) =>
      mine.where((a) => a.abi == abi).firstOrNull;
  return switch (platform) {
    UpdatePlatform.windows => withAbi('x64'),
    UpdatePlatform.android =>
      (arm64 ? withAbi('arm64-v8a') : null) ?? withAbi('universal'),
  };
}

/// What this device is, for [pickAsset]. Null where there's no updater.
UpdatePlatform? get currentUpdatePlatform => Platform.isAndroid
    ? UpdatePlatform.android
    : Platform.isWindows
    ? UpdatePlatform.windows
    : null;

/// Whether the app runs as arm64 code, so the arm64 APK fits.
bool get runsArm64 => Abi.current() == Abi.androidArm64;

/// A newer version this device can install.
@immutable
class UpdateOffer {
  const UpdateOffer(this.manifest, this.asset);
  final ReleaseManifest manifest;

  /// With its download address.
  final UpdateAsset asset;
  String get version => manifest.version;
}

/// One answer from the network, for [UpdateFetch].
@immutable
class UpdateResponse {
  const UpdateResponse(this.status, this.body, {this.headers = const {}});
  final int status;
  final List<int> body;

  /// Lower-case names.
  final Map<String, String> headers;
}

/// GETs [url] with [headers]. Tests pass their own; the app uses [httpFetch].
typedef UpdateFetch = Future<UpdateResponse> Function(
  Uri url,
  Map<String, String> headers,
);

/// The real fetch: `dart:io`, redirects followed, 20 seconds, small bodies
/// only. A refused connection or timeout throws, which the checker reads as
/// offline.
Future<UpdateResponse> httpFetch(Uri url, Map<String, String> headers) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 20)
    ..userAgent = 'Salapiya';
  try {
    final request = await client.getUrl(url);
    headers.forEach(request.headers.set);
    final response = await request.close().timeout(const Duration(seconds: 20));
    final body = BytesBuilder(copy: false);
    await for (final chunk in response.timeout(const Duration(seconds: 20))) {
      body.add(chunk);
      if (body.length > _maxSmallBody) {
        throw const HttpException('Too large');
      }
    }
    final out = <String, String>{};
    response.headers.forEach((name, values) {
      out[name.toLowerCase()] = values.join(',');
    });
    return UpdateResponse(response.statusCode, body.takeBytes(), headers: out);
  } finally {
    client.close(force: true);
  }
}

/// Where the checker keeps its notes: `life_device` in the real app (device
/// only, never synced or backed up), a map in tests.
abstract interface class UpdateStore {
  Future<String?> readUpdateNote(String key);
  Future<void> writeUpdateNote(String key, String value);
}

/// `life_device` keys. What's new keeps `update:seen` (`release_notes.dart`).
const updateCheckKey = 'update:check';
const updateAutoKey = 'update:auto';
const updateLaterKey = 'update:later';

/// Whether automatic checks are on (absent means on).
Future<bool> updatesAutomatic(UpdateStore store) async {
  final raw = await store.readUpdateNote(updateAutoKey);
  if (raw == null) return true;
  try {
    return (jsonDecode(raw) as Map)['on'] != false;
  } catch (_) {
    return true;
  }
}

Future<void> setUpdatesAutomatic(UpdateStore store, bool on) =>
    store.writeUpdateNote(updateAutoKey, jsonEncode({'on': on}));

/// What a check found.
sealed class UpdateCheck {
  const UpdateCheck();
}

/// Nothing was asked: not due yet, turned off, or offline.
class UpdateSkipped extends UpdateCheck {
  const UpdateSkipped(this.why);
  final UpdateSkip why;
}

enum UpdateSkip { notDue, off, offline }

/// GitHub answered and nothing newer is signed for this device.
class UpdateCurrent extends UpdateCheck {
  const UpdateCurrent();
}

class UpdateAvailable extends UpdateCheck {
  const UpdateAvailable(this.offer);
  final UpdateOffer offer;
}

/// GitHub asked to wait; nothing is sent before [until].
class UpdateWaiting extends UpdateCheck {
  const UpdateWaiting(this.until);
  final DateTime until;
}

/// The connection failed: the device is offline, or GitHub couldn't be
/// reached.
class UpdateUnreachable extends UpdateCheck {
  const UpdateUnreachable();
}

/// GitHub answered with something the app can't use.
class UpdateFailed extends UpdateCheck {
  const UpdateFailed();
}

/// The saved note: when the last check answered, its ETag, and the release
/// it described (the manifest's exact bytes and signature, and the release's
/// own asset list), so a 304 can be answered from it.
@immutable
class UpdateNote {
  const UpdateNote({
    this.at,
    this.tried,
    this.etag,
    this.tag,
    this.assets = const {},
    this.manifest,
    this.signature,
    this.waitUntil,
  });
  final DateTime? at, tried, waitUntil;
  final String? etag, tag, signature;

  /// The release's assets: name → (size, download address).
  final Map<String, (int, String)> assets;

  /// The manifest's bytes, base64.
  final String? manifest;

  static UpdateNote read(String? raw) {
    if (raw == null) return const UpdateNote();
    try {
      final m = jsonDecode(raw) as Map;
      DateTime? time(String key) =>
          m[key] is String ? DateTime.tryParse(m[key] as String) : null;
      return UpdateNote(
        at: time('at'),
        tried: time('tried'),
        waitUntil: time('waitUntil'),
        etag: m['etag'] as String?,
        tag: m['tag'] as String?,
        signature: m['sig'] as String?,
        manifest: m['manifest'] as String?,
        assets: {
          for (final e in ((m['assets'] as Map?) ?? const {}).entries)
            e.key as String: (
              (e.value as List)[0] as int,
              (e.value as List)[1] as String,
            ),
        },
      );
    } catch (_) {
      return const UpdateNote();
    }
  }

  String write() => jsonEncode({
    'at': ?at?.toUtc().toIso8601String(),
    'tried': ?tried?.toUtc().toIso8601String(),
    'waitUntil': ?waitUntil?.toUtc().toIso8601String(),
    'etag': ?etag,
    'tag': ?tag,
    'sig': ?signature,
    'manifest': ?manifest,
    'assets': {
      for (final e in assets.entries) e.key: [e.value.$1, e.value.$2],
    },
  });

  UpdateNote copy({
    DateTime? at,
    DateTime? tried,
    DateTime? waitUntil,
    bool clearWait = false,
  }) => UpdateNote(
    at: at ?? this.at,
    tried: tried ?? this.tried,
    waitUntil: clearWait ? null : waitUntil ?? this.waitUntil,
    etag: etag,
    tag: tag,
    assets: assets,
    manifest: manifest,
    signature: signature,
  );
}

/// Asks GitHub about the latest release and checks what it says.
class UpdateChecker {
  UpdateChecker({
    required this.store,
    required this.platform,
    this.fetch = httpFetch,
    this.arm64 = false,
    int? currentBuild,
    this.publicKey = salapiyaUpdatePublicKey,
    Uri? feed,
    DateTime Function()? now,
  }) : currentBuild = currentBuild ?? buildOf(salapiyaReleaseVersion),
       feed = feed ?? updateFeed,
       now = now ?? DateTime.now;
  final UpdateStore store;
  final UpdatePlatform platform;
  final UpdateFetch fetch;
  final bool arm64;
  final int currentBuild;
  final String publicKey;
  final Uri feed;
  final DateTime Function() now;

  static const _headers = {
    'user-agent': 'Salapiya',
    'accept': 'application/vnd.github+json',
  };

  Future<UpdateNote> _note() async =>
      UpdateNote.read(await store.readUpdateNote(updateCheckKey));
  Future<void> _save(UpdateNote note) =>
      store.writeUpdateNote(updateCheckKey, note.write());

  /// The offer the saved note holds, checked again, with no request. Null
  /// when it holds nothing newer for this device.
  Future<UpdateOffer?> saved() async => _offerFrom(await _note());

  /// When the last check answered.
  Future<DateTime?> lastChecked() async => (await _note()).at;

  /// Checks now. [automatic] checks honour the setting and the daily limit;
  /// a check I ask for doesn't. Neither sends anything while GitHub has asked
  /// to wait, or when [online] is false.
  Future<UpdateCheck> check({bool automatic = true, bool online = true}) async {
    if (automatic && !await updatesAutomatic(store)) {
      if (kDebugMode) debugPrint('update check: skipped, off');
      return const UpdateSkipped(UpdateSkip.off);
    }
    final note = await _note();
    final time = now();
    if (note.waitUntil case final until? when time.isBefore(until)) {
      return UpdateWaiting(until);
    }
    if (automatic &&
        ((note.at != null && time.difference(note.at!) < updateCheckEvery) ||
            (note.tried != null &&
                time.difference(note.tried!) < updateRetryAfterFailure))) {
      return const UpdateSkipped(UpdateSkip.notDue);
    }
    if (!online) return const UpdateSkipped(UpdateSkip.offline);
    if (kDebugMode) debugPrint('update check: request');
    final UpdateResponse answer;
    try {
      answer = await fetch(feed, {
        ..._headers,
        if (note.etag != null) 'if-none-match': note.etag!,
      });
    } catch (_) {
      // Offline or unreachable: nothing is saved, and the next open or
      // return tries again.
      return const UpdateUnreachable();
    }
    if (answer.status == 304) {
      await _save(note.copy(at: time, tried: time, clearWait: true));
      return _found(await _offerFrom(note));
    }
    if (answer.status == 403 || answer.status == 429) {
      final until = _waitUntil(answer, time);
      if (until != null) {
        await _save(note.copy(tried: time, waitUntil: until));
        return UpdateWaiting(until);
      }
    }
    if (answer.status != 200) {
      await _save(note.copy(tried: time));
      return const UpdateFailed();
    }
    try {
      final release = jsonDecode(utf8.decode(answer.body)) as Map;
      final assets = <String, (int, String)>{
        for (final a in (release['assets'] as List? ?? const []))
          if (a is Map &&
              a['name'] is String &&
              a['size'] is int &&
              a['browser_download_url'] is String)
            a['name'] as String: (
              a['size'] as int,
              a['browser_download_url'] as String,
            ),
      };
      String? manifest, signature;
      final signed =
          assets.containsKey(manifestAssetName) &&
          assets.containsKey(signatureAssetName);
      // A release without the updater's assets (0.7.0) offers nothing.
      if (assets[manifestAssetName] case (final size, final url)?
          when size <= _maxSmallBody) {
        final sig = assets[signatureAssetName];
        if (sig != null) {
          final m = await fetch(Uri.parse(url), const {
            'user-agent': 'Salapiya',
          });
          final s = await fetch(Uri.parse(sig.$2), const {
            'user-agent': 'Salapiya',
          });
          if (m.status == 200 && s.status == 200) {
            manifest = base64.encode(m.body);
            signature = utf8.decode(s.body, allowMalformed: true).trim();
          }
        }
      }
      final saved = UpdateNote(
        at: time,
        tried: time,
        // Only when the manifest came through: a 304 must never stand in
        // for a manifest that failed to download.
        etag: signed && manifest == null ? null : answer.headers['etag'],
        tag: release['tag_name'] as String?,
        assets: assets,
        manifest: manifest,
        signature: signature,
      );
      await _save(saved);
      return _found(await _offerFrom(saved));
    } catch (_) {
      await _save(note.copy(tried: time));
      return const UpdateFailed();
    }
  }

  UpdateCheck _found(UpdateOffer? offer) =>
      offer == null ? const UpdateCurrent() : UpdateAvailable(offer);

  /// Every rule in one place: signed by my key, the release's own tag, newer
  /// than this build, a file for this device that the release really holds
  /// at the size the manifest says.
  Future<UpdateOffer?> _offerFrom(UpdateNote note) async {
    final raw = note.manifest, sig = note.signature;
    if (raw == null || sig == null) return null;
    final List<int> bytes;
    try {
      bytes = base64.decode(raw);
    } catch (_) {
      return null;
    }
    if (!await verifyManifest(bytes, sig, publicKey: publicKey)) return null;
    final ReleaseManifest manifest;
    try {
      manifest = ReleaseManifest.parse(bytes);
    } on FormatException {
      return null;
    }
    if (manifest.tag != note.tag) return null;
    if (manifest.build <= currentBuild) return null;
    final asset = pickAsset(manifest, platform, arm64: arm64);
    if (asset == null) return null;
    final listed = note.assets[asset.name];
    if (listed == null || listed.$1 != asset.size) return null;
    final url = Uri.tryParse(listed.$2);
    if (url == null || url.scheme != 'https') return null;
    return UpdateOffer(manifest, asset.at(url));
  }

  /// GitHub's rate limit: `retry-after` seconds, or the reset time when
  /// nothing is left. Null for a 403 that isn't a rate limit.
  static DateTime? _waitUntil(UpdateResponse answer, DateTime time) {
    final retry = int.tryParse(answer.headers['retry-after'] ?? '');
    if (retry != null) return time.add(Duration(seconds: retry));
    if (answer.headers['x-ratelimit-remaining'] == '0') {
      final reset = int.tryParse(answer.headers['x-ratelimit-reset'] ?? '');
      return reset != null
          ? DateTime.fromMillisecondsSinceEpoch(reset * 1000, isUtc: true)
          : time.add(const Duration(hours: 1));
    }
    return null;
  }
}
