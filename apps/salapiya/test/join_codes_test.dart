import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/app/launch_actions.dart';
import 'package:salapiya/shared/join_codes.dart';
import 'package:salapiya/shared/shared_domain.dart';

/// Invite codes and links (0.8, 16.6, R18): the code, the link and what the
/// group document says about its codes.
void main() {
  test('a code is 7 characters with no look-alikes', () {
    final random = Random(7);
    for (var i = 0; i < 200; i++) {
      final code = newJoinCode(random);
      expect(code.length, 7);
      expect(normalJoinCode(code), code);
      expect(code, isNot(matches(RegExp('[01ILO]'))));
    }
    expect(joinCodeAlphabet.length, 31);
  });

  test('typing ignores case, spaces and dashes; anything else is no code', () {
    expect(normalJoinCode(' k7m-2qxp '), 'K7M2QXP');
    expect(normalJoinCode('K7M 2QXP'), 'K7M2QXP');
    expect(normalJoinCode('K7M2QX'), isNull);
    expect(normalJoinCode('K7M2QXPP'), isNull);
    expect(normalJoinCode('K7M2QX0'), isNull, reason: 'No zero');
    expect(normalJoinCode('K7M2QXO'), isNull, reason: 'No O');
    expect(spacedJoinCode('K7M2QXP'), 'K7M 2QXP');
    expect(
      joinCodeHash('K7M2QXP'),
      sha256.convert(utf8.encode('K7M2QXP')).toString(),
    );
  });

  test('a link carries its code after #; other links are not codes', () {
    expect(joinLink('K7M2QXP'), '$joinLinkBase#K7M2QXP');
    expect(joinCodeFromLink(joinLink('K7M2QXP')), 'K7M2QXP');
    expect(
      joinCodeFromLink('https://rabnza.github.io/salapiya-app/join#k7m2qxp'),
      'K7M2QXP',
    );
    expect(joinCodeFromLink('salapiya://join/K7M2QXP'), 'K7M2QXP');
    expect(joinCodeFromLink('salapiya://join/K7M2QXP/'), 'K7M2QXP');
    expect(joinCodeFromLink('salapiya://join/'), isNull);
    expect(joinCodeFromLink('https://example.com/join/#K7M2QXP'), isNull);
    expect(
      joinCodeFromLink('dev.salapiya.p0://auth/callback?code=K7M2QXP'),
      isNull,
    );
    expect(joinCodeFromLink('salapiya-action:log-expense'), isNull);
    expect(joinCodeFromLink(null), isNull);
  });

  test('open codes: not turned off, not ended, made by an admin still', () {
    final now = DateTime.utc(2026, 11, 29, 12);
    String at(int days) =>
        now.add(Duration(days: days)).toIso8601String().replaceFirst('T', ' ');
    final g = SharedGroup({
      'id': 'g',
      'name': 'Household',
      'owner': 'ana',
      'admins': ['ben'],
      'people': {
        'ana': {'user': 'u1', 'kind': 'registered', 'active': true},
        'ben': {'user': 'u2', 'kind': 'registered', 'active': true},
        'cy': {'user': 'u3', 'kind': 'registered', 'active': true},
      },
      'codes': {
        'live': {
          'by': 'ana',
          'made': at(-1),
          'expires': at(6),
          'joined': ['cy'],
        },
        'admin': {'by': 'ben', 'made': at(-2), 'expires': at(5), 'joined': []},
        'off': {'by': 'ana', 'made': at(-3), 'expires': at(4), 'off': at(-1)},
        'ended': {'by': 'ana', 'made': at(-8), 'expires': at(-1)},
        'member': {'by': 'cy', 'made': at(-1), 'expires': at(6)},
      },
    });
    expect(
      [for (final c in codesOf(g, now: now)) c.id],
      ['live', 'member', 'admin', 'off', 'ended'],
    );
    expect(
      [for (final c in codesOf(g, now: now, open: true)) c.id],
      ['live', 'admin'],
    );
    expect(codesOf(g, now: now).first.joined, ['cy']);
    expect(codesOf(SharedGroup({'id': 'x', 'name': 'Old'})), isEmpty);
  });

  test('a code for one person works once; taken places wait for an admin', () {
    final now = DateTime.utc(2026, 11, 29, 12);
    String at(int days) => now.add(Duration(days: days)).toIso8601String();
    final g = SharedGroup({
      'id': 'g',
      'name': 'Household',
      'owner': 'ana',
      'people': {
        'ana': {'user': 'u1', 'kind': 'registered', 'active': true},
        'lola': {'user': 'u2', 'kind': 'registered', 'active': true},
        'tito': {'user': null, 'kind': 'manual', 'active': true},
      },
      'codes': {
        'used': {
          'by': 'ana',
          'made': at(-1),
          'expires': at(6),
          'for': 'lola',
          'joined': ['lola'],
        },
        'fresh': {'by': 'ana', 'made': at(-1), 'expires': at(6), 'for': 'tito'},
      },
      'claims': {
        'c1': {
          'participant': 'lola',
          'name': 'Lola S',
          'at': at(-1),
          'until': at(6),
        },
        'c2': {
          'participant': 'lola',
          'name': 'X',
          'at': at(-2),
          'until': at(5),
          'undone': at(-1),
        },
        'c3': {
          'participant': 'lola',
          'name': 'Y',
          'at': at(-3),
          'until': at(4),
          'checked': at(-2),
        },
        'c4': {
          'participant': 'lola',
          'name': 'Z',
          'at': at(-9),
          'until': at(-2),
        },
      },
    });
    expect([for (final c in codesOf(g, now: now, open: true)) c.id], ['fresh']);
    expect(
      codesOf(g, now: now).firstWhere((c) => c.id == 'used').forPerson,
      'lola',
    );
    final open = openClaims(g, now: now);
    expect([for (final c in open) c.id], ['c1']);
    expect(open.single.person, 'lola');
    expect(open.single.name, 'Lola S');
  });

  test('a link reaching the app waits once, and twice at once runs once', () {
    final links = LaunchActions.instance;
    final at = DateTime(2026, 11, 29);
    links.arrive('salapiya://join/K7M2QXP', now: at);
    links.arrive(joinLink('K7M2QXP'), now: at.add(const Duration(seconds: 1)));
    expect(links.takeJoin(), 'K7M2QXP');
    expect(links.takeJoin(), isNull);
    expect(links.take(), isNull, reason: 'Not a shortcut');
    links.arrive('salapiya-action:log-expense', now: at);
    expect(links.takeJoin(), isNull);
    expect(links.take(), LaunchAction.logExpense);
  });
}
