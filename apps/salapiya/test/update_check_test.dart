import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/app/update_controller.dart';
import 'package:salapiya/app/update_install.dart';
import 'package:salapiya/app/updates.dart';

// The updater's checks, with fixtures and no network: a key pair made here,
// a fake GitHub, and a map for `life_device`.

class _Store implements UpdateStore {
  final notes = <String, String>{};
  @override
  Future<String?> readUpdateNote(String key) async => notes[key];
  @override
  Future<void> writeUpdateNote(String key, String value) async =>
      notes[key] = value;
}

/// GitHub, as a map of answers. Every request is kept.
class _GitHub {
  final answers = <String, UpdateResponse>{};
  final asked = <(Uri, Map<String, String>)>[];
  Object? throws;
  Future<UpdateResponse> fetch(Uri url, Map<String, String> headers) async {
    asked.add((url, headers));
    if (throws case final error?) throw error;
    return answers['$url'] ?? const UpdateResponse(404, []);
  }
}

final _feed = Uri.parse(
  'https://api.github.com/repos/RAbnza/salapiya-app/releases/latest',
);
const _base = 'https://github.com/RAbnza/salapiya-app/releases/download';
final _sha = 'a' * 64;

Map<String, Object?> _manifest({
  String version = '0.9.0',
  int build = 30,
  String? tag,
  String app = 'dev.salapiya.salapiya',
  List<Map<String, Object?>>? assets,
}) => {
  'schema': 1,
  'app': app,
  'tag': tag ?? 'salapiya-v$version',
  'version': version,
  'build': build,
  'published': '2026-11-26T00:00:00Z',
  'notes': 'Profile pictures.\nFaster logging.',
  'assets':
      assets ??
      [
        {
          'name': 'Salapiya-$version-android.apk',
          'platform': 'android',
          'abi': 'universal',
          'size': 88,
          'sha256': _sha,
        },
        {
          'name': 'Salapiya-$version-android-arm64.apk',
          'platform': 'android',
          'abi': 'arm64-v8a',
          'size': 34,
          'sha256': _sha,
        },
        {
          'name': 'Salapiya-$version-windows-x64-setup.exe',
          'platform': 'windows',
          'abi': 'x64',
          'size': 17,
          'sha256': _sha,
        },
      ],
};

void main() {
  late SimpleKeyPair key, other;
  late String publicKey;

  setUpAll(() async {
    key = await Ed25519().newKeyPair();
    other = await Ed25519().newKeyPair();
    publicKey = base64.encode((await key.extractPublicKey()).bytes);
  });

  Future<String> signed(List<int> bytes, [SimpleKeyPair? by]) async =>
      base64.encode((await Ed25519().sign(bytes, keyPair: by ?? key)).bytes);

  /// Publishes a release on the fake GitHub: its answer, the manifest and
  /// the signature. [releaseAssets] overrides what the release itself lists.
  Future<void> publish(
    _GitHub github,
    Map<String, Object?> manifest, {
    String? tag,
    List<int>? bytes,
    String? signature,
    Map<String, int>? releaseAssets,
    String etag = '"one"',
  }) async {
    final body = bytes ?? utf8.encode('${jsonEncode(manifest)}\n');
    final sig = signature ?? await signed(body);
    final name = tag ?? manifest['tag'] as String;
    final listed =
        releaseAssets ??
        {
          for (final a in manifest['assets'] as List)
            (a as Map)['name'] as String: a['size'] as int,
        };
    github.answers['$_feed'] = UpdateResponse(
      200,
      utf8.encode(
        jsonEncode({
          'tag_name': name,
          'assets': [
            for (final e in {
              ...listed,
              manifestAssetName: body.length,
              signatureAssetName: sig.length,
            }.entries)
              {
                'name': e.key,
                'size': e.value,
                'browser_download_url': '$_base/$name/${e.key}',
              },
          ],
        }),
      ),
      headers: {'etag': etag},
    );
    github.answers['$_base/$name/$manifestAssetName'] = UpdateResponse(
      200,
      body,
    );
    github.answers['$_base/$name/$signatureAssetName'] = UpdateResponse(
      200,
      utf8.encode(sig),
    );
  }

  UpdateChecker checker(
    _GitHub github,
    _Store store, {
    UpdatePlatform platform = UpdatePlatform.windows,
    bool arm64 = false,
    int currentBuild = 20,
    DateTime Function()? now,
  }) => UpdateChecker(
    store: store,
    platform: platform,
    arm64: arm64,
    fetch: github.fetch,
    currentBuild: currentBuild,
    publicKey: publicKey,
    feed: _feed,
    now: now,
  );

  test('a good signature offers the newer version, with its file', () async {
    final github = _GitHub(), store = _Store();
    await publish(github, _manifest());
    final found = await checker(github, store).check();
    expect(found, isA<UpdateAvailable>());
    final offer = (found as UpdateAvailable).offer;
    expect(offer.version, '0.9.0');
    expect(offer.manifest.build, 30);
    expect(offer.manifest.notes, 'Profile pictures.\nFaster logging.');
    expect(offer.asset.name, 'Salapiya-0.9.0-windows-x64-setup.exe');
    expect(
      '${offer.asset.url}',
      '$_base/salapiya-v0.9.0/Salapiya-0.9.0-windows-x64-setup.exe',
    );
    // Only a plain User-Agent, no account or identifiers.
    final (url, headers) = github.asked.first;
    expect(url, _feed);
    expect(headers.keys.toSet(), {'user-agent', 'accept'});
    expect(headers['user-agent'], 'Salapiya');
  });

  test('a manifest signed by Node (sign-release.mjs) verifies', () async {
    // Made once with node:crypto's Ed25519 and a throwaway key.
    const node = '7KEEFJRkNF+dlwFrl+fnnddln6/Z5XrL36KfwRtGF2s=';
    final bytes = base64.decode(
      'ewogICJzY2hlbWEiOiAxLAogICJhcHAiOiAiZGV2LnNhbGFwaXlhLnNhbGFwaXlhIiwKICAidGFnIjogInNhbGFwaXlhLXYwLjkuMCIsCiAgInZlcnNpb24iOiAiMC45LjAiLAogICJidWlsZCI6IDMwLAogICJwdWJsaXNoZWQiOiAiMjAyNi0xMS0yNlQwMDowMDowMFoiLAogICJub3RlcyI6ICJOb2RlLXNpZ25lZCBmaXh0dXJlLiIsCiAgImFzc2V0cyI6IFsKICAgIHsKICAgICAgIm5hbWUiOiAiU2FsYXBpeWEtMC45LjAtd2luZG93cy14NjQtc2V0dXAuZXhlIiwKICAgICAgInBsYXRmb3JtIjogIndpbmRvd3MiLAogICAgICAiYWJpIjogIng2NCIsCiAgICAgICJzaXplIjogMywKICAgICAgInNoYTI1NiI6ICJhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhIgogICAgfQogIF0KfQo=',
    );
    const sig =
        'c+PVglry1XRAxbQkB7XaZzwVrVUrRkGfk4QmYjJxs7j9R0Ov+EHRPp+vnwmocICfWRb0ywPeEEUWFLJbDUbICw==';
    expect(await verifyManifest(bytes, sig, publicKey: node), isTrue);
    expect(ReleaseManifest.parse(bytes).build, 30);
    final changed = [...bytes]..[20] ^= 1;
    expect(await verifyManifest(changed, sig, publicKey: node), isFalse);
    // The app's own key didn't sign it.
    expect(await verifyManifest(bytes, sig), isFalse);
  });

  test('a tampered manifest shows nothing', () async {
    final github = _GitHub(), store = _Store();
    final bytes = utf8.encode('${jsonEncode(_manifest())}\n');
    final sig = await signed(bytes);
    // One digit changed after signing: build 30 → 90.
    final tampered = utf8.encode(
      utf8.decode(bytes).replaceFirst('"build":30', '"build":90'),
    );
    await publish(github, _manifest(), bytes: tampered, signature: sig);
    expect(await checker(github, store).check(), isA<UpdateCurrent>());
  });

  test('a manifest signed with another key shows nothing', () async {
    final github = _GitHub(), store = _Store();
    final bytes = utf8.encode('${jsonEncode(_manifest())}\n');
    await publish(
      github,
      _manifest(),
      bytes: bytes,
      signature: await signed(bytes, other),
    );
    expect(await checker(github, store).check(), isA<UpdateCurrent>());
  });

  test('a missing or broken signature shows nothing', () async {
    for (final sig in ['', 'not base64!', base64.encode(List.filled(64, 0))]) {
      final github = _GitHub(), store = _Store();
      await publish(github, _manifest(), signature: sig);
      expect(await checker(github, store).check(), isA<UpdateCurrent>());
    }
  });

  test('a file the release doesn\'t hold, or at another size, shows '
      'nothing', () async {
    var github = _GitHub(), store = _Store();
    // The manifest lists the setup; the release never uploaded it.
    await publish(
      github,
      _manifest(),
      releaseAssets: {'Salapiya-0.9.0-android.apk': 88},
    );
    expect(await checker(github, store).check(), isA<UpdateCurrent>());

    github = _GitHub();
    store = _Store();
    await publish(
      github,
      _manifest(),
      releaseAssets: {'Salapiya-0.9.0-windows-x64-setup.exe': 18},
    );
    expect(await checker(github, store).check(), isA<UpdateCurrent>());

    // No Windows file in the manifest at all.
    github = _GitHub();
    store = _Store();
    await publish(
      github,
      _manifest(
        assets: [
          {
            'name': 'Salapiya-0.9.0-android.apk',
            'platform': 'android',
            'abi': 'universal',
            'size': 88,
            'sha256': _sha,
          },
        ],
      ),
    );
    expect(await checker(github, store).check(), isA<UpdateCurrent>());
  });

  test('another app, another tag, or a release without a manifest shows '
      'nothing', () async {
    for (final (manifest, tag) in [
      (_manifest(app: 'dev.other.app'), null),
      (_manifest(tag: 'salapiya-v0.9.1'), 'salapiya-v0.9.1'),
      (_manifest(), 'salapiya-v0.8.9'),
    ]) {
      final github = _GitHub(), store = _Store();
      await publish(github, manifest, tag: tag);
      expect(await checker(github, store).check(), isA<UpdateCurrent>());
    }
    // 0.7.0: three assets and no manifest.
    final github = _GitHub(), store = _Store();
    github.answers['$_feed'] = UpdateResponse(
      200,
      utf8.encode(
        jsonEncode({
          'tag_name': 'salapiya-v0.7.0',
          'assets': [
            {
              'name': 'Salapiya-0.7.0-android.apk',
              'size': 88,
              'browser_download_url': '$_base/salapiya-v0.7.0/x.apk',
            },
          ],
        }),
      ),
    );
    expect(await checker(github, store).check(), isA<UpdateCurrent>());
    expect(github.asked, hasLength(1));
  });

  test('an older or equal build is never offered', () async {
    for (final current in [30, 31, 99]) {
      final github = _GitHub(), store = _Store();
      await publish(github, _manifest());
      expect(
        await checker(github, store, currentBuild: current).check(),
        isA<UpdateCurrent>(),
        reason: 'running build $current',
      );
    }
    final github = _GitHub(), store = _Store();
    await publish(github, _manifest());
    expect(
      await checker(github, store, currentBuild: 29).check(),
      isA<UpdateAvailable>(),
    );
  });

  test('304 answers from the saved release, with no download', () async {
    final github = _GitHub(), store = _Store();
    await publish(github, _manifest());
    var time = DateTime.utc(2026, 11, 26, 9);
    final c = checker(github, store, now: () => time);
    expect(await c.check(), isA<UpdateAvailable>());
    expect(github.asked, hasLength(3));
    github.answers['$_feed'] = const UpdateResponse(304, []);
    time = time.add(const Duration(days: 1, minutes: 1));
    expect(await c.check(), isA<UpdateAvailable>());
    expect(github.asked, hasLength(4));
    expect(github.asked.last.$2['if-none-match'], '"one"');
    expect(await c.lastChecked(), time);
    // And with no request at all, on the next start.
    expect((await c.saved())?.version, '0.9.0');
    expect(github.asked, hasLength(4));
  });

  test('a manifest that failed to download is fetched again, not taken '
      'from a 304', () async {
    final github = _GitHub(), store = _Store();
    await publish(github, _manifest());
    final sigUrl = '$_base/salapiya-v0.9.0/$signatureAssetName';
    final sig = github.answers[sigUrl]!;
    github.answers[sigUrl] = const UpdateResponse(502, []);
    var time = DateTime.utc(2026, 11, 26, 9);
    final c = checker(github, store, now: () => time);
    expect(await c.check(), isA<UpdateCurrent>());
    expect(
      github.asked.where((a) => a.$2.containsKey('if-none-match')),
      isEmpty,
    );
    github.answers[sigUrl] = sig;
    time = time.add(const Duration(minutes: 5));
    expect(await c.check(automatic: false), isA<UpdateAvailable>());
    expect(github.asked.last.$1.toString(), sigUrl);
  });

  test('a rate limit waits, and nothing is sent before it ends', () async {
    final github = _GitHub(), store = _Store();
    var time = DateTime.utc(2026, 11, 26, 9);
    final reset = DateTime.utc(2026, 11, 26, 10);
    github.answers['$_feed'] = UpdateResponse(
      403,
      const [],
      headers: {
        'x-ratelimit-remaining': '0',
        'x-ratelimit-reset': '${reset.millisecondsSinceEpoch ~/ 1000}',
      },
    );
    final c = checker(github, store, now: () => time);
    final first = await c.check(automatic: false);
    expect(first, isA<UpdateWaiting>());
    expect((first as UpdateWaiting).until, reset);
    // Even one I ask for waits.
    time = time.add(const Duration(minutes: 30));
    expect(await c.check(automatic: false), isA<UpdateWaiting>());
    expect(github.asked, hasLength(1));
    // Retry-After counts in seconds.
    final g2 = _GitHub(), s2 = _Store();
    g2.answers['$_feed'] = const UpdateResponse(
      429,
      [],
      headers: {'retry-after': '120'},
    );
    final at = DateTime.utc(2026, 11, 26, 9);
    final waited = await checker(g2, s2, now: () => at).check();
    expect((waited as UpdateWaiting).until, at.add(const Duration(minutes: 2)));
    // After the wait, it asks again.
    time = reset.add(const Duration(minutes: 1));
    await publish(github, _manifest());
    expect(await c.check(automatic: false), isA<UpdateAvailable>());
  });

  test('offline means no check, and nothing is saved', () async {
    final github = _GitHub(), store = _Store();
    expect(
      await checker(github, store).check(online: false),
      isA<UpdateSkipped>().having((s) => s.why, 'why', UpdateSkip.offline),
    );
    expect(github.asked, isEmpty);
    // A connection that fails reads the same way.
    github.throws = const SocketException('Network is unreachable');
    expect(await checker(github, store).check(), isA<UpdateUnreachable>());
    expect(store.notes, isEmpty);
  });

  test('the setting off sends no request at all', () async {
    final github = _GitHub(), store = _Store();
    await publish(github, _manifest());
    await setUpdatesAutomatic(store, false);
    expect(await updatesAutomatic(store), isFalse);
    expect(
      await checker(github, store).check(),
      isA<UpdateSkipped>().having((s) => s.why, 'why', UpdateSkip.off),
    );
    expect(github.asked, isEmpty);
    // Check for updates in Help still asks.
    expect(
      await checker(github, store).check(automatic: false),
      isA<UpdateAvailable>(),
    );
  });

  test('automatic checks wait a day, or an hour after a failure', () async {
    final github = _GitHub(), store = _Store();
    await publish(github, _manifest());
    var time = DateTime.utc(2026, 11, 26, 9);
    final c = checker(github, store, now: () => time);
    await c.check();
    final asked = github.asked.length;
    time = time.add(const Duration(hours: 23));
    expect(
      await c.check(),
      isA<UpdateSkipped>().having((s) => s.why, 'why', UpdateSkip.notDue),
    );
    expect(github.asked, hasLength(asked));
    // A server error: tried again only after an hour.
    final g2 = _GitHub(), s2 = _Store();
    g2.answers['$_feed'] = const UpdateResponse(500, []);
    var t2 = DateTime.utc(2026, 11, 26, 9);
    final c2 = checker(g2, s2, now: () => t2);
    expect(await c2.check(), isA<UpdateFailed>());
    t2 = t2.add(const Duration(minutes: 30));
    expect(await c2.check(), isA<UpdateSkipped>());
    t2 = t2.add(const Duration(minutes: 31));
    expect(await c2.check(), isA<UpdateFailed>());
    expect(g2.asked, hasLength(2));
  });

  test('the right file per platform and ABI', () {
    final manifest = ReleaseManifest.parse(
      utf8.encode(jsonEncode(_manifest())),
    );
    expect(
      pickAsset(manifest, UpdatePlatform.windows)?.name,
      'Salapiya-0.9.0-windows-x64-setup.exe',
    );
    expect(
      pickAsset(manifest, UpdatePlatform.android, arm64: true)?.name,
      'Salapiya-0.9.0-android-arm64.apk',
    );
    expect(
      pickAsset(manifest, UpdatePlatform.android)?.name,
      'Salapiya-0.9.0-android.apk',
    );
    // An arm64 phone falls back to the universal APK when there's no arm64.
    final universalOnly = ReleaseManifest.parse(
      utf8.encode(
        jsonEncode(
          _manifest(
            assets: [
              {
                'name': 'Salapiya-0.9.0-android.apk',
                'platform': 'android',
                'abi': 'universal',
                'size': 88,
                'sha256': _sha,
              },
            ],
          ),
        ),
      ),
    );
    expect(
      pickAsset(universalOnly, UpdatePlatform.android, arm64: true)?.name,
      'Salapiya-0.9.0-android.apk',
    );
    expect(pickAsset(universalOnly, UpdatePlatform.windows), isNull);
  });

  test('an arm64 phone is offered the arm64 APK by the checker', () async {
    final github = _GitHub(), store = _Store();
    await publish(github, _manifest());
    final found = await checker(
      github,
      store,
      platform: UpdatePlatform.android,
      arm64: true,
    ).check();
    expect(
      (found as UpdateAvailable).offer.asset.name,
      'Salapiya-0.9.0-android-arm64.apk',
    );
  });

  test('a file name that could leave the downloads folder is refused', () {
    for (final name in ['../x.exe', r'a\b.exe', 'a/b.apk', '']) {
      expect(
        () => ReleaseManifest.parse(
          utf8.encode(
            jsonEncode(
              _manifest(
                assets: [
                  {
                    'name': name,
                    'platform': 'windows',
                    'abi': 'x64',
                    'size': 1,
                    'sha256': _sha,
                  },
                ],
              ),
            ),
          ),
        ),
        throwsFormatException,
      );
    }
  });

  test('the build number comes from the version', () {
    expect(buildOf('0.7.0+9'), 9);
    expect(buildOf('0.7.81+11'), 11);
    expect(buildOf('0.7.0'), 0);
    expect(versionNameOf('0.7.81+11'), '0.7.81');
  });
  group('downloads', () {
    late Directory folder;
    setUp(() => folder = Directory.systemTemp.createTempSync('salapiya-up-'));
    tearDown(() => folder.deleteSync(recursive: true));

    final bytes = List<int>.generate(3000, (i) => i % 251);
    UpdateAsset asset({int? size, String? sha}) => UpdateAsset(
      name: 'Salapiya-0.9.0-windows-x64-setup.exe',
      platform: UpdatePlatform.windows,
      abi: 'x64',
      size: size ?? bytes.length,
      sha256: sha ?? crypto.sha256.convert(bytes).toString(),
      url: Uri.parse('$_base/salapiya-v0.9.0/setup.exe'),
    );
    DownloadOpen chunks(List<int> data, {Object? failAt}) =>
        (_) async =>
            Stream.fromIterable([
              for (var i = 0; i < data.length; i += 1000)
                data.sublist(i, (i + 1000).clamp(0, data.length)),
            ]).map((c) {
              if (failAt != null && c.first == data[2000]) throw failAt;
              return c;
            });
    List<String> left() => [
      for (final f in folder.listSync()) f.uri.pathSegments.last,
    ];

    test('a matching file is kept under its own name', () async {
      final seen = <int>[];
      final file = await downloadUpdate(
        asset(),
        folder,
        open: chunks(bytes),
        progress: seen.add,
      );
      expect(file.readAsBytesSync(), bytes);
      expect(left(), ['Salapiya-0.9.0-windows-x64-setup.exe']);
      expect(seen.last, bytes.length);
    });

    test('a hash mismatch deletes the file and never hands it over', () async {
      await expectLater(
        downloadUpdate(asset(sha: 'b' * 64), folder, open: chunks(bytes)),
        throwsA(
          isA<UpdateDownloadException>().having(
            (e) => e.why,
            'why',
            DownloadProblem.mismatch,
          ),
        ),
      );
      expect(left(), isEmpty);
      // Through the controller, nothing comes back to hand over.
      final store = _Store();
      final controller =
          UpdateController(
              checker: UpdateChecker(
                store: store,
                platform: UpdatePlatform.windows,
                fetch: _GitHub().fetch,
              ),
              downloads: () async => folder,
              open: chunks(bytes),
            )
            ..offer = UpdateOffer(
              ReleaseManifest.parse(utf8.encode(jsonEncode(_manifest()))),
              asset(sha: 'b' * 64),
            );
      expect(await controller.download(), isNull);
      expect(controller.phase, UpdatePhase.idle);
      expect(controller.problem, contains('didn’t match'));
      expect(left(), isEmpty);
      controller.dispose();
    });

    test('a longer file stops as soon as it passes the listed size', () async {
      await expectLater(
        downloadUpdate(asset(size: 1500), folder, open: chunks(bytes)),
        throwsA(
          isA<UpdateDownloadException>().having(
            (e) => e.why,
            'why',
            DownloadProblem.mismatch,
          ),
        ),
      );
      expect(left(), isEmpty);
    });

    test('a download cut off midway cleans up and changes nothing', () async {
      await expectLater(
        downloadUpdate(
          asset(),
          folder,
          open: chunks(bytes, failAt: const SocketException('gone')),
        ),
        throwsA(
          isA<UpdateDownloadException>().having(
            (e) => e.why,
            'why',
            DownloadProblem.network,
          ),
        ),
      );
      expect(left(), isEmpty);
      // One that never starts, too.
      await expectLater(
        downloadUpdate(
          asset(),
          folder,
          open: (_) async => throw const SocketException('offline'),
        ),
        throwsA(isA<UpdateDownloadException>()),
      );
      expect(left(), isEmpty);
    });

    test('cancel deletes what arrived', () async {
      var chunksIn = 0;
      await expectLater(
        downloadUpdate(
          asset(),
          folder,
          open: chunks(bytes),
          progress: (_) => chunksIn++,
          cancelled: () => chunksIn >= 1,
        ),
        throwsA(
          isA<UpdateDownloadException>().having(
            (e) => e.why,
            'why',
            DownloadProblem.cancelled,
          ),
        ),
      );
      expect(left(), isEmpty);
    });

    test('clearing leaves anything that isn’t an update download', () async {
      for (final name in [
        'Salapiya-0.9.0-windows-x64-setup.exe',
        'Salapiya-0.9.0-android.apk.part',
        'Salapiya-0.9.0-android-arm64.apk',
        'notes.txt',
        'salapiya-private-release.p12',
      ]) {
        File('${folder.path}/$name').writeAsStringSync('x');
      }
      await clearUpdateDownloads(folder);
      expect(left()..sort(), ['notes.txt', 'salapiya-private-release.p12']);
    });
  });
}
