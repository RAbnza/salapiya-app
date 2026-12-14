import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/app/app_lock.dart';
import 'package:salapiya/app/release_identity.dart';
import 'package:salapiya/app/release_notes.dart';
import 'package:salapiya/app/release_notes_views.dart';
import 'package:salapiya/app/update_controller.dart';
import 'package:salapiya/app/updates.dart' show UpdateStore;
import 'package:salapiya/design_system/theme.dart';

import 'local_test_support.dart';

// What's new after an update (0.9, §15): the notes, the rule for what shows,
// the mark a new profile starts with, and the sheet, dialog and page.

class _Store implements UpdateStore {
  final notes = <String, String>{};
  @override
  Future<String?> readUpdateNote(String key) async => notes[key];
  @override
  Future<void> writeUpdateNote(String key, String value) async =>
      notes[key] = value;
}

class _Hasher implements PinHasher {
  @override
  Future<Uint8List> derive(String pin, Uint8List salt, int iterations) async =>
      Uint8List.fromList([
        for (var i = 0; i < AppLock.hashBytes; i++)
          (pin.codeUnitAt(i % pin.length) + salt[i % salt.length] + i) & 0xff,
      ]);
}

class _NoBiometrics implements LockBiometrics {
  @override
  Future<BiometricKind?> available() async => null;
  @override
  Future<bool> check() async => false;
}

class _Privacy implements LockPrivacy {
  @override
  Future<void> set(bool on) async {}
}

/// A button that runs [open] with a context under the app's navigator.
Widget _host(
  void Function(BuildContext) open, {
  TargetPlatform platform = TargetPlatform.windows,
  Brightness brightness = Brightness.light,
  bool highContrast = false,
}) => MaterialApp(
  theme: SalapiyaTheme.build(
    brightness,
    highContrast: highContrast,
    platform: platform,
  ),
  home: Scaffold(
    body: Builder(
      builder: (context) => TextButton(
        key: const ValueKey('open'),
        onPressed: () => open(context),
        child: const Text('Open'),
      ),
    ),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the notes', () {
    test('the version this build ships has its notes', () async {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      final version = RegExp(
        r'^version: (\S+)$',
        multiLine: true,
      ).firstMatch(pubspec)![1]!;
      expect(salapiyaReleaseVersion, version);
      final notes = await loadReleaseNotes(rootBundle, releaseNameOf(version));
      expect(
        notes,
        isNotNull,
        reason:
            'Add $releaseNotesFolder'
            '${releaseNameOf(version)}.txt before releasing $version.',
      );
      expect(
        notes!.highlights.where((b) => b.kind == NoteKind.bullet),
        isNotEmpty,
      );
    });

    test('every version’s notes are plain text with highlights', () async {
      final versions = await releaseNoteVersions(rootBundle);
      expect(versions, containsAllInOrder(['0.9.0', '0.8.0']));
      for (final version in versions) {
        final text = await rootBundle.loadString(
          '$releaseNotesFolder$version.txt',
        );
        for (final mark in ['**', '](', '<', '`']) {
          expect(text.contains(mark), isFalse, reason: '$version has $mark');
        }
        final notes = ReleaseNotes.parse(version, text);
        expect(notes.highlights.first.kind, NoteKind.paragraph);
        expect(
          notes.highlights.where((b) => b.kind == NoteKind.bullet),
          isNotEmpty,
          reason: '$version has no highlights',
        );
      }
    });

    test('a file reads as highlights, then headed areas', () {
      final notes = ReleaseNotes.parse('1.0.0', '''
The 1.0 update. One line
that wraps.

- First
- Second

## Debts
- A
Then a paragraph.
## Forms
- B
''');
      expect(notes.blocks.map((b) => (b.kind, b.text)), [
        (NoteKind.paragraph, 'The 1.0 update. One line that wraps.'),
        (NoteKind.bullet, 'First'),
        (NoteKind.bullet, 'Second'),
        (NoteKind.heading, 'Debts'),
        (NoteKind.bullet, 'A'),
        (NoteKind.paragraph, 'Then a paragraph.'),
        (NoteKind.heading, 'Forms'),
        (NoteKind.bullet, 'B'),
      ]);
      expect(notes.highlights, hasLength(3));
    });
  });

  group('what shows', () {
    const all = ['0.8.0', '0.9.0', '0.10.0', '1.0.0'];
    test('a profile from before 0.9 sees only this version’s', () {
      expect(versionsToShow(seen: null, current: '0.9.0+21', available: all), [
        '0.9.0',
      ]);
    });
    test('nothing again on the same version, a new build or a downgrade', () {
      for (final current in ['0.9.0+21', '0.9.0+22', '0.8.0+20']) {
        expect(
          versionsToShow(seen: '0.9.0', current: current, available: all),
          isEmpty,
        );
      }
    });
    test('a skipped version shows each one since, newest first', () {
      expect(
        versionsToShow(seen: '0.9.0', current: '1.0.0+30', available: all),
        ['1.0.0', '0.10.0'],
      );
      // Versions are numbers, not text: 0.10 is after 0.9.
      expect(compareReleases('0.10.0', '0.9.0'), greaterThan(0));
    });
    test('a version without notes shows nothing', () {
      expect(
        versionsToShow(seen: null, current: '1.1.0+31', available: all),
        isEmpty,
      );
    });
    test('the saved note', () {
      expect(seenVersionOf(seenNote('0.9.0+21')), '0.9.0');
      expect(seenVersionOf(null), isNull);
      expect(seenVersionOf('not json'), isNull);
      expect(seenVersionOf('{"version":"soon"}'), isNull);
    });
  });

  group('a new profile', () {
    test('starts marked with the version it was made on', () async {
      final f = await LocalFixture.open();
      addTearDown(f.close);
      final saved = await DeviceUpdateStore(f.store)
          .readUpdateNote(updateSeenKey);
      expect(seenVersionOf(saved), releaseNameOf(salapiyaReleaseVersion));
    });

    test('an existing profile opening again isn’t marked', () async {
      final f = await LocalFixture.open();
      addTearDown(f.close);
      // A profile from 0.8 has no note; opening it runs the same start.
      await f.store.db.execute('DELETE FROM life_device WHERE key=?', [
        updateSeenKey,
      ]);
      await f.store.initializeProfile('Synthetic private owner', {});
      expect(
        await DeviceUpdateStore(f.store).readUpdateNote(updateSeenKey),
        isNull,
      );
    });
  });

  group('at launch', () {
    test('an updated profile has them due; a new one never', () async {
      final store = _Store();
      final first = await whatsNewDue(store, current: '0.9.0+21');
      expect(first.notes.map((n) => n.version), ['0.9.0']);
      expect(first.since, isNull);
      // Reading saves nothing: showing does (below).
      expect(store.notes, isEmpty);

      final seen = _Store()..notes[updateSeenKey] = seenNote('0.9.0+21');
      expect((await whatsNewDue(seen, current: '0.9.0+21')).notes, isEmpty);
      // A build-only release shows nothing again.
      expect((await whatsNewDue(seen, current: '0.9.0+22')).notes, isEmpty);
    });

    test(
      'a version without notes is saved at once, with nothing to show',
      () async {
        final store = _Store();
        expect((await whatsNewDue(store, current: '7.0.0+99')).notes, isEmpty);
        expect(seenVersionOf(store.notes[updateSeenKey]), '7.0.0');
      },
    );

    test(
      'a launch that opened something leaves them for the next open',
      () async {
        final store = _Store();
        final skipped = await whatsNewDue(
          store,
          current: '0.9.0+21',
          skip: () => true,
        );
        expect(skipped.notes, isEmpty);
        expect(store.notes, isEmpty);
        expect(
          (await whatsNewDue(store, current: '0.9.0+21')).notes,
          hasLength(1),
        );
      },
    );

    test('from an earlier version, each one since', () async {
      final store = _Store()..notes[updateSeenKey] = seenNote('0.8.0+20');
      final due = await whatsNewDue(store, current: '0.9.0+21');
      expect(due.notes.map((n) => n.version), ['0.9.0']);
      expect(due.since, '0.8.0');
    });
  });

  group('the sheet, the dialog and the page', () {
    Future<List<ReleaseNotes>> notes(WidgetTester tester) async =>
        (await tester.runAsync(
          () async => [(await loadReleaseNotes(rootBundle, '0.9.0'))!],
        ))!;

    for (final (platform, sheet) in [
      (TargetPlatform.windows, false),
      (TargetPlatform.android, true),
    ]) {
      testWidgets('${platform.name}: the highlights with Done and All notes, '
          'in every theme', (tester) async {
        final shown = await notes(tester);
        for (final (brightness, contrast) in [
          (Brightness.light, false),
          (Brightness.dark, false),
          (Brightness.light, true),
          (Brightness.dark, true),
        ]) {
          await tester.pumpWidget(
            _host(
              (context) => showWhatsNew(context, shown),
              platform: platform,
              brightness: brightness,
              highContrast: contrast,
            ),
          );
          await tester.tap(find.byKey(const ValueKey('open')));
          await tester.pumpAndSettle();
          expect(find.text('What’s new in 0.9.0'), findsOneWidget);
          expect(
            find.byType(BottomSheet),
            sheet ? findsOneWidget : findsNothing,
          );
          expect(find.byType(Dialog), sheet ? findsNothing : findsOneWidget);
          // The highlights only: no area headings.
          expect(find.textContaining('The 0.9 update.'), findsOneWidget);
          expect(find.text('Debts'), findsNothing);
          expect(
            find.text('Help › About keeps every version’s notes.'),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('Done'));
          await tester.pumpAndSettle();
          expect(find.byKey(const ValueKey('whats-new-body')), findsNothing);
        }
      });
    }

    testWidgets(
      'All notes opens every version in full, newest first, this one marked',
      (tester) async {
        final shown = await notes(tester);
        await tester.pumpWidget(
          _host((context) async {
            if (await showWhatsNew(context, shown) && context.mounted) {
              openReleaseNotes(context);
            }
          }),
        );
        await tester.tap(find.byKey(const ValueKey('open')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('All notes'));
        await tester.pumpAndSettle();
        expect(find.byType(ReleaseNotesPage), findsOneWidget);
        // The page reads the bundled files.
        for (
          var i = 0;
          i < 10 &&
              find
                  .byKey(const ValueKey('release-notes-0.8.0'))
                  .evaluate()
                  .isEmpty;
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump();
        }
        final current = releaseNameOf(salapiyaReleaseVersion);
        expect(find.text('$current · This version'), findsOneWidget);
        final cards = find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith('release-notes-'),
        );
        expect(
          tester
              .widgetList(cards)
              .map((w) => (w.key! as ValueKey<String>).value),
          containsAllInOrder(['release-notes-0.9.0', 'release-notes-0.8.0']),
        );
        // In full: the areas show here.
        expect(find.text('Security and reminders'), findsOneWidget);
      },
    );

    testWidgets('several versions show under their numbers', (tester) async {
      final shown = [
        ReleaseNotes.parse(
          '1.0.0',
          'The 1.0 update.\n\n- One\n\n## Debts\n- A',
        ),
        ReleaseNotes.parse('0.10.0', 'The 0.10 update.\n\n- Two'),
      ];
      await tester.pumpWidget(
        _host((context) => showWhatsNew(context, shown, since: '0.9.0')),
      );
      await tester.tap(find.byKey(const ValueKey('open')));
      await tester.pumpAndSettle();
      expect(find.text('What’s new since 0.9.0'), findsOneWidget);
      expect(find.text('1.0.0'), findsOneWidget);
      expect(find.text('0.10.0'), findsOneWidget);
      expect(find.text('A'), findsNothing);
    });

    AppLock unlockedLock() {
      final lock = AppLock(
        vault: MemoryLockVault(),
        hasher: _Hasher(),
        biometrics: _NoBiometrics(),
        privacy: _Privacy(),
        iterations: AppLock.minIterations,
      );
      addTearDown(lock.dispose);
      return lock;
    }

    testWidgets('showing saves the version, so the next open shows nothing', (
      tester,
    ) async {
      final store = _Store();
      final due = (await tester.runAsync(
        () => whatsNewDue(store, current: '0.9.0+21'),
      ))!;
      await tester.pumpWidget(
        _host(
          (context) => showWhatsNewUnlocked(
            () => context,
            due.notes,
            store: store,
            lock: unlockedLock(),
            current: '0.9.0+21',
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('open')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('whats-new-body')), findsOneWidget);
      expect(seenVersionOf(store.notes[updateSeenKey]), '0.9.0');
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      final again = (await tester.runAsync(
        () => whatsNewDue(store, current: '0.9.0+21'),
      ))!;
      expect(again.notes, isEmpty);
    });

    testWidgets('a shell that goes before showing saves nothing', (
      tester,
    ) async {
      // At launch the shell is built under the lock's fade-out, then again
      // on its own; the first may go before its reads finish.
      final store = _Store();
      final shown = await notes(tester);
      showWhatsNewUnlocked(
        () => null,
        shown,
        store: store,
        lock: unlockedLock(),
      );
      await tester.pump();
      expect(store.notes, isEmpty);
    });

    testWidgets(
      'All notes opens even after the shell that showed it has gone',
      (tester) async {
        final shown = await notes(tester);
        var alive = true;
        await tester.pumpWidget(
          _host(
            (context) => showWhatsNewUnlocked(
              () => alive ? context : null,
              shown,
              store: _Store(),
              lock: unlockedLock(),
            ),
          ),
        );
        await tester.tap(find.byKey(const ValueKey('open')));
        await tester.pumpAndSettle();
        alive = false;
        await tester.tap(find.text('All notes'));
        await tester.pumpAndSettle();
        expect(find.byType(ReleaseNotesPage), findsOneWidget);
      },
    );

    testWidgets('with App lock locked, only after unlocking', (tester) async {
      final lock = AppLock(
        vault: MemoryLockVault(),
        hasher: _Hasher(),
        biometrics: _NoBiometrics(),
        privacy: _Privacy(),
        iterations: AppLock.minIterations,
      );
      addTearDown(lock.dispose);
      await tester.runAsync(() async {
        await lock.open('p1');
        await lock.setPin('482915');
      });
      lock.lockNow();
      expect(lock.locked, isTrue);
      final shown = await notes(tester);
      await tester.pumpWidget(
        _host(
          (context) => showWhatsNewUnlocked(
            () => context,
            shown,
            store: _Store(),
            lock: lock,
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('open')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('whats-new-body')), findsNothing);
      await tester.runAsync(() => lock.tryPin('482915'));
      expect(lock.locked, isFalse);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('whats-new-body')), findsOneWidget);
    });
  });
}
