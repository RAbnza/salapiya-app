import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

// What's new after an update (0.9, §15). Each version's notes are one plain
// text file, `assets/release_notes/<version>.txt`, bundled with the app so
// they show offline. The same file is the signed manifest's `notes` and the
// GitHub release's What's new, so the three never differ. A release adds its
// file and nothing else: the folder is listed once in pubspec.yaml, and
// `verify-release-source.py` and `release_notes_test.dart` refuse a version
// without one.
//
// The file: paragraphs with a blank line between them, "- " for a bullet,
// "## " for an area's heading. What comes before the first heading is the
// highlights, shown once at launch; All notes shows everything.

const releaseNotesFolder = 'assets/release_notes/';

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

/// Below zero when [a] is older than [b]. Both must parse.
int compareReleases(String a, String b) {
  final x = parseRelease(a)!, y = parseRelease(b)!;
  if (x.$1 != y.$1) return x.$1 - y.$1;
  if (x.$2 != y.$2) return x.$2 - y.$2;
  return x.$3 - y.$3;
}

/// Which versions' notes to show at launch, newest first. [seen] is the
/// saved note's version: none means a profile from before 0.9 (0.8 saved no
/// version), which sees only [current]'s. A profile already on [current] or
/// newer sees nothing; otherwise every version since [seen], up to
/// [current], each version once.
List<String> versionsToShow({
  required String? seen,
  required String current,
  required Iterable<String> available,
}) {
  final now = releaseNameOf(current);
  if (parseRelease(now) == null) return const [];
  final versions = {
    for (final v in available)
      if (parseRelease(v) != null && compareReleases(v, now) <= 0) v,
  };
  if (seen == null) return versions.contains(now) ? [now] : const [];
  if (parseRelease(seen) == null || compareReleases(seen, now) >= 0) {
    return const [];
  }
  return versions.where((v) => compareReleases(v, seen) > 0).toList()
    ..sort((a, b) => compareReleases(b, a));
}

enum NoteKind { paragraph, bullet, heading }

/// One line of a version's notes.
@immutable
class NoteBlock {
  const NoteBlock(this.kind, this.text);
  final NoteKind kind;
  final String text;
}

/// One version's notes.
@immutable
class ReleaseNotes {
  const ReleaseNotes(this.version, this.blocks);
  final String version;
  final List<NoteBlock> blocks;

  /// What comes before the first heading: the line on what the version is
  /// about, and its highlights.
  List<NoteBlock> get highlights =>
      blocks.takeWhile((b) => b.kind != NoteKind.heading).toList();

  /// Reads a notes file. A paragraph's lines join with a space; blank lines
  /// end a paragraph.
  static ReleaseNotes parse(String version, String text) {
    final blocks = <NoteBlock>[];
    final paragraph = <String>[];
    void endParagraph() {
      if (paragraph.isEmpty) return;
      blocks.add(NoteBlock(NoteKind.paragraph, paragraph.join(' ')));
      paragraph.clear();
    }

    for (final raw in const LineSplitter().convert(text)) {
      final line = raw.trim();
      if (line.isEmpty) {
        endParagraph();
      } else if (line.startsWith('## ')) {
        endParagraph();
        blocks.add(NoteBlock(NoteKind.heading, line.substring(3).trim()));
      } else if (line.startsWith('- ')) {
        endParagraph();
        blocks.add(NoteBlock(NoteKind.bullet, line.substring(2).trim()));
      } else {
        paragraph.add(line);
      }
    }
    endParagraph();
    return ReleaseNotes(version, blocks);
  }
}

/// Every version that has notes in [bundle], newest first.
Future<List<String>> releaseNoteVersions(AssetBundle bundle) async {
  final manifest = await AssetManifest.loadFromAssetBundle(bundle);
  final versions = [
    for (final asset in manifest.listAssets())
      if (asset.startsWith(releaseNotesFolder) && asset.endsWith('.txt'))
        asset.substring(releaseNotesFolder.length, asset.length - 4),
  ].where((v) => parseRelease(v) != null).toList();
  return versions..sort((a, b) => compareReleases(b, a));
}

/// [version]'s notes from [bundle], or null when it has none.
Future<ReleaseNotes?> loadReleaseNotes(
  AssetBundle bundle,
  String version,
) async {
  try {
    final text = await bundle.loadString('$releaseNotesFolder$version.txt');
    return ReleaseNotes.parse(version, text);
  } catch (_) {
    return null;
  }
}
