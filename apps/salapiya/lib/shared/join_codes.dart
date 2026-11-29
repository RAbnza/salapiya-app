import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import 'shared_domain.dart';

/// Invite codes and links (0.8, milestone 16.6, R18). A code is 7 letters
/// and numbers with no look-alikes (no 0, O, 1, I or L), made on the device
/// that asks for it; the server keeps only its SHA-256 hash, and so does
/// this app. Typing ignores case, spaces and dashes.
const joinCodeAlphabet = '23456789ABCDEFGHJKMNPQRSTUVWXYZ';
const joinCodeLength = 7;

/// How long a code lasts, as the server counts it.
const joinCodeDays = 7;

/// The link page on the public `salapiya-app` GitHub Pages. The code goes
/// after `#`, so it never reaches GitHub's servers or another site.
const joinLinkBase = 'https://rabnza.github.io/salapiya-app/join/';

/// The app's own link, which the page's button opens.
const joinScheme = 'salapiya';

/// A new code, from the system's secure random source.
String newJoinCode([Random? random]) {
  final r = random ?? Random.secure();
  return [
    for (var i = 0; i < joinCodeLength; i++)
      joinCodeAlphabet[r.nextInt(joinCodeAlphabet.length)],
  ].join();
}

/// [raw] as it's stored: upper case, no spaces or dashes. Null unless it's
/// a whole code.
String? normalJoinCode(String raw) {
  final c = raw.toUpperCase().replaceAll(RegExp(r'[\s-]'), '');
  if (c.length != joinCodeLength) return null;
  for (final ch in c.split('')) {
    if (!joinCodeAlphabet.contains(ch)) return null;
  }
  return c;
}

/// "K7M 2QXP": easier to read out and type.
String spacedJoinCode(String code) =>
    code.length == joinCodeLength ? '${code.substring(0, 3)} ${code.substring(3)}' : code;

/// What the server and the app keep of a code.
String joinCodeHash(String code) =>
    sha256.convert(utf8.encode(code)).toString();

/// The web link for [code].
String joinLink(String code) => '$joinLinkBase#$code';

/// The code a link carries: `salapiya://join/K7M2QXP`, or the web link with
/// the code after `#`. Null for anything else (the OAuth callback, a
/// launcher shortcut).
String? joinCodeFromLink(String? raw) {
  if (raw == null) return null;
  final uri = Uri.tryParse(raw.trim());
  if (uri == null) return null;
  if (uri.scheme == joinScheme && uri.host == 'join') {
    final path = uri.pathSegments.where((s) => s.isNotEmpty).firstOrNull;
    return normalJoinCode(path ?? uri.fragment);
  }
  final base = Uri.parse(joinLinkBase);
  if (uri.scheme == 'https' &&
      uri.host == base.host &&
      uri.path.startsWith(base.path.substring(0, base.path.length - 1))) {
    return normalJoinCode(uri.fragment);
  }
  return null;
}

/// One code in the group document: who made it, when it ends, and who
/// joined with it. The document never holds the code or its hash.
class OpenCode {
  const OpenCode({
    required this.id,
    required this.by,
    required this.made,
    required this.ends,
    required this.joined,
    this.off,
    this.forPerson,
  });
  final String id;

  /// A code for one person who isn't registered (16.6 review): whoever joins
  /// with it takes their place. It works once.
  final String? forPerson;

  /// The maker's place in the group.
  final String by;
  final DateTime made, ends;
  final DateTime? off;

  /// Who joined with it, by their place in the group.
  final List<String> joined;

  /// Not turned off and not ended at [now]. The server also stops a code
  /// whose maker is no longer an admin; [codesOf] leaves those out.
  bool openAt(DateTime now) =>
      off == null &&
      ends.isAfter(now) &&
      (forPerson == null || joined.isEmpty);
}

DateTime? _time(Object? raw) =>
    raw is String ? DateTime.tryParse(raw.replaceFirst(' ', 'T')) : null;

/// The group's codes, newest first. [open] keeps only the ones that still
/// let someone in at [now], made by someone who's still an admin.
List<OpenCode> codesOf(SharedGroup g, {DateTime? now, bool open = false}) {
  final raw = g.data['codes'];
  if (raw is! Map) return const [];
  final at = now ?? DateTime.now();
  final codes = <OpenCode>[];
  for (final e in raw.entries) {
    final v = e.value;
    if (v is! Map) continue;
    final made = _time(v['made']), ends = _time(v['expires']);
    final by = v['by'];
    if (made == null || ends == null || by is! String) continue;
    final code = OpenCode(
      id: e.key as String,
      by: by,
      made: made,
      ends: ends,
      off: _time(v['off']),
      forPerson: v['for'] as String?,
      joined: [
        for (final p in (v['joined'] as List?) ?? const [])
          if (p is String) p,
      ],
    );
    if (open &&
        !(code.openAt(at) &&
            g.administers(by) &&
            (code.forPerson == null ||
                (g.people[code.forPerson]?['kind'] == 'manual' &&
                    g.active(code.forPerson))))) {
      continue;
    }
    codes.add(code);
  }
  codes.sort((a, b) => b.made.compareTo(a.made));
  return codes;
}

/// What a looked-up code says about its group, before joining.
class CodeLookup {
  const CodeLookup(this.code, this.data);
  final String code;
  final SharedJson data;
  String get name => data['name'] as String? ?? 'A group';
  int get people => (data['people'] as num?)?.toInt() ?? 0;
  String? get by => data['by'] as String?;
  DateTime? get ends => _time(data['expires']);
  bool get member => data['member'] == true;

  /// Whose place the code is for, by name; null for an ordinary code.
  String? get place => data['place'] as String?;
  String get disclosure =>
      data['disclosure'] as String? ??
      'Joining shares the group’s bills, payments and history with you. Your own accounts and money stay private.';
}

/// A place someone took with a code for one person (16.6 review). For 7 days
/// an admin can undo it, unless an admin already said it's them.
class PlaceClaim {
  const PlaceClaim({
    required this.id,
    required this.person,
    required this.name,
    required this.at,
    required this.until,
    this.checked,
    this.undone,
  });
  final String id;

  /// The place that was taken, and the name the joiner typed.
  final String person, name;
  final DateTime at, until;
  final DateTime? checked, undone;

  bool openAt(DateTime now) =>
      checked == null && undone == null && until.isAfter(now);
}

/// The group's taken places that still wait for an admin, oldest first.
List<PlaceClaim> openClaims(SharedGroup g, {DateTime? now}) {
  final raw = g.data['claims'];
  if (raw is! Map) return const [];
  final at = now ?? DateTime.now();
  final claims = <PlaceClaim>[];
  for (final e in raw.entries) {
    final v = e.value;
    if (v is! Map) continue;
    final made = _time(v['at']), until = _time(v['until']);
    final person = v['participant'];
    if (made == null || until == null || person is! String) continue;
    final c = PlaceClaim(
      id: e.key as String,
      person: person,
      name: v['name'] as String? ?? '',
      at: made,
      until: until,
      checked: _time(v['checked']),
      undone: _time(v['undone']),
    );
    if (c.openAt(at)) claims.add(c);
  }
  claims.sort((a, b) => a.at.compareTo(b.at));
  return claims;
}
