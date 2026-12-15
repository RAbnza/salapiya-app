import 'dart:convert';

// Keep aligned with pubspec.yaml; checked by verify-release-source.py.
// Test builds for the updater (0.7.80+10, 0.7.81+11; 0.8.90+90, 0.8.91+91)
// pass their own with --dart-define=SALAPIYA_VERSION_OVERRIDE=…; every other
// build reads this one.
const salapiyaReleaseVersion = String.fromEnvironment(
  'SALAPIYA_VERSION_OVERRIDE',
  defaultValue: '0.9.0+21',
);

// What the store needs of What's new, kept here without Flutter: the local
// store also runs in plain Dart processes (the crash tests' workers), which
// can't load Flutter. `release_notes.dart` exports these.

/// `life_device`: the version whose notes were last shown on this device, or
/// that a new profile started on. This profile, this device; never synced or
/// in a backup.
const updateSeenKey = 'update:seen';

/// What [updateSeenKey] holds.
String seenNote(String version) =>
    jsonEncode({'version': releaseNameOf(version)});

/// The version in a saved [updateSeenKey] note, or null.
String? seenVersionOf(String? raw) {
  if (raw == null) return null;
  try {
    final v = (jsonDecode(raw) as Map)['version'];
    return v is String && parseRelease(v) != null ? v : null;
  } catch (_) {
    return null;
  }
}

/// "0.9.0" from "0.9.0+21": notes key on the version, not the build, so a
/// build-only release shows nothing new.
String releaseNameOf(String version) => version.split('+').first;

/// (0, 9, 0) from "0.9.0", or null.
(int, int, int)? parseRelease(String version) {
  final m = RegExp(r'^(\d+)\.(\d+)\.(\d+)$').firstMatch(version);
  if (m == null) return null;
  return (int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
}
