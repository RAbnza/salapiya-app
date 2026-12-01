import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/app.dart';
import 'package:salapiya/gallery/settings.dart';
import 'package:salapiya/local/finance_domain.dart';
import 'package:salapiya/local/local_profiles.dart';
import 'package:salapiya/local/local_runtime.dart';
import 'package:salapiya/local/local_store.dart';

import 'local_money_journey.dart';
import 'local_test_support.dart';

/// Leaves a form as Back or Esc does; it has no Close button of its own.
Future<void> close(WidgetTester tester, Finder inside) async {
  await tester
      .state<NavigatorState>(
        find.ancestor(of: inside, matching: find.byType(Navigator)).first,
      )
      .maybePop();
  await localSettle(tester);
}

void main() {
  for (final mobile in [false, true]) {
    for (final theme in ['light', 'dark']) {
      testWidgets(
        'P3 $theme ${mobile ? 'Android' : 'Windows'} long names, 200% text, keyboard and durable offline draft',
        (tester) async {
          debugDefaultTargetPlatformOverride = mobile
              ? TargetPlatform.android
              : TargetPlatform.windows;
          addTearDown(() => debugDefaultTargetPlatformOverride = null);
          tester.view.physicalSize = mobile
              ? const Size(412, 900)
              : const Size(1440, 1000);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final f = (await tester.runAsync(LocalFixture.open))!;
          final settings = GallerySettings();
          final runtime = LocalRuntime(
            LocalProfiles(f.directory, MemoryProfileVault()),
            settings,
          );
          final actor = newLocalId(),
              group = newLocalId(),
              person = newLocalId();
          final invitation = newLocalId();
          final source = newLocalId(), missingPurchase = newLocalId();
          const name =
              'Family gathering with a long descriptive group name for a narrow screen';
          try {
            await tester.runAsync(() async {
              await f.store.savePreferences('UI fixture', {
                'theme': theme,
                'textScale': '2.0',
              });
              await f.store.stageConnection(
                actor,
                'synthetic@example.test',
                newLocalId(),
              );
              await f.store.db.execute(
                "UPDATE connected_profile SET phase='connected'",
              );
              final document = jsonEncode({
                'id': group,
                'name': name,
                'owner': person,
                'version': 1,
                'complete': true,
                'archived': false,
                'people': {
                  person: {
                    'name':
                        'A participant with a deliberately long display name',
                    'user': actor,
                    'active': true,
                    'kind': 'registered',
                  },
                },
                'bills': {
                  source: {
                    'creator': person,
                    'revisions': [
                      {
                        'id': source,
                        'name': 'Earlier accepted shared source',
                        'date': '2026-10-26',
                        'total': '10000',
                        'paid': {person: '10000'},
                        'shares': {person: '10000'},
                        'method': 'equal',
                      },
                    ],
                    'refunds': [],
                  },
                },
                'settlements': {},
                'activity': [
                  {
                    'id': invitation,
                    'op': 'invite',
                    // Invitations stay open for seven days, so it's sent today.
                    'at': '${civilToday()}T00:00:00Z',
                  },
                ],
              });
              await f.store.db.execute(
                'INSERT INTO p3_group(id,owner_id,group_id,version,document) VALUES(?,?,?,?,?)',
                ['$group:$actor', actor, group, 1, document],
              );
              await runtime.activate(f.store);
              await f.store.saveDraft('shared-purchase:$source', source, {
                'privateSource': missingPurchase,
                'group': group,
                'bill': source,
              });
            });
            await tester.pumpWidget(
              SalapiyaApp(
                production: true,
                settings: settings,
                localRuntime: runtime,
              ),
            );
            await localSettle(tester);
            await localTap(tester, find.byKey(const ValueKey('nav-shared')));
            await localWait(
              tester,
              () => find.text(name).evaluate().isNotEmpty,
            );
            await localAction(tester, 'Add shared expense');
            final field = find.descendant(
              of: find.byKey(const ValueKey('native-name')),
              matching: find.byType(TextField),
            );
            await localWait(tester, () => field.evaluate().isNotEmpty);
            await tester.ensureVisible(field);
            await tester.tap(field);
            await tester.runAsync(
              () => tester.enterText(field, 'Recoverable keyboard bill'),
            );
            await tester.sendKeyEvent(LogicalKeyboardKey.tab);
            await localSettle(tester);
            expect(FocusManager.instance.primaryFocus, isNotNull);
            // Native SQLite work started by a widget callback can depend on
            // debounce timers in the fake clock. Keep pumping while reading it.
            var persisted = false, readFinished = false;
            final reading = f.store.db
                .getAll('SELECT payload FROM shared_draft')
                .then((drafts) {
                  persisted = drafts.any(
                    (d) => (d['payload'] as String).contains(
                      'Recoverable keyboard bill',
                    ),
                  );
                })
                .whenComplete(() => readFinished = true);
            for (var i = 0; i < 300 && !readFinished; i++) {
              await tester.pump(const Duration(milliseconds: 20));
              await tester.runAsync(
                () => Future<void>.delayed(const Duration(milliseconds: 10)),
              );
            }
            expect(readFinished, isTrue);
            await reading;
            expect(persisted, isTrue);
            await close(tester, field);
            await localTap(tester, find.text('Keep draft & close'));
            var intentsRead = false;
            final intents = f.store.db
                .getAll('SELECT id FROM shared_intent')
                .whenComplete(() => intentsRead = true);
            for (var i = 0; i < 300 && !intentsRead; i++) {
              await tester.pump(const Duration(milliseconds: 20));
              await tester.runAsync(
                () => Future<void>.delayed(const Duration(milliseconds: 10)),
              );
            }
            expect(intentsRead, isTrue);
            expect(await intents, isEmpty);
            expect(tester.takeException(), isNull);
            // Suggested payments are in How the group adds up (Simpler
            // groups), from the Everyone card's menu on Home.
            await localTap(tester, find.byKey(const ValueKey('Home')));
            await localTap(
              tester,
              find.byKey(const ValueKey('balances-who-owes-menu')),
            );
            await localTap(
              tester,
              find.byKey(const ValueKey('everyone-group-sum')),
            );
            expect(
              find.textContaining('A proposal. Nothing changes'),
              findsOneWidget,
            );
            await Navigator.of(
              tester.element(find.byKey(const ValueKey('group-sum'))),
            ).maybePop();
            await localSettle(tester);
            expect(tester.takeException(), isNull);
            // Explicit rejected-receipt UI fixture, not a hosted authority test.
            final refused = newLocalId();
            // The app runs on the fake clock, so its own database work (the
            // sync's reconcile, the group's reload) only moves while the clock
            // is pumped. Awaited inside runAsync alone, these writes could
            // wait on that work for ever. Keep pumping while they run, as the
            // reads above do.
            var seeded = false;
            final seeding = (() async {
              await f.store.saveSharedIntent(
                refused,
                actor,
                group,
                jsonEncode({
                  'contract': 3,
                  'group': group,
                  'version': 1,
                  'op': 'bill',
                  'values': {
                    'name': 'Retained rejected purchase',
                    'date': '2026-10-26',
                    'total': '10000',
                    'paid': {person: '10000'},
                    'shares': {person: '10000'},
                    'method': 'equal',
                  },
                }),
                queued: false,
              );
              await f.store.recordSharedReceipt(refused, actor, {
                'id': refused,
                'owner_id': actor,
                'group_id': group,
                'outcome': 'rejected',
                'reason':
                    'Fixture sources changed; review current participants.',
              });
              await f.store.saveDraft('shared-purchase:$refused', refused, {
                'privateSource': missingPurchase,
                'group': group,
                'bill': refused,
              });
            })().whenComplete(() => seeded = true);
            for (var i = 0; i < 300 && !seeded; i++) {
              await tester.pump(const Duration(milliseconds: 20));
              await tester.runAsync(
                () => Future<void>.delayed(const Duration(milliseconds: 10)),
              );
            }
            expect(seeded, isTrue);
            await seeding;
            // A refused bill needs me: on Home's Needs you (a phone's is the
            // summary's last line, which opens it).
            await localTap(tester, find.byKey(const ValueKey('Home')));
            final line = find.byKey(const ValueKey('home-needs-line'));
            final checking = find.descendant(
              of: line,
              // The journey's earlier draft is one; the refused bill makes two.
              matching: find.textContaining('2 to check', findRichText: true),
            );
            await localWait(
              tester,
              () =>
                  checking.evaluate().isNotEmpty ||
                  find
                      .byKey(ValueKey('shared-task-$refused'))
                      .evaluate()
                      .isNotEmpty,
            );
            if (line.evaluate().isNotEmpty) await localTap(tester, line);
            final saved = find.byKey(ValueKey('shared-task-$refused'));
            await localWait(tester, () => saved.evaluate().isNotEmpty);
            await localTap(tester, saved);
            expect(find.text('Retained rejected purchase'), findsWidgets);
            await localTap(tester, find.text('Fix it'));
            await localWait(tester, () => field.evaluate().isNotEmpty);
            expect(
              tester.widget<TextField>(field).controller!.text,
              'Retained rejected purchase',
            );
            var linkRead = false, linkCopied = false;
            final links = f.store.db
                .getAll(
                  "SELECT command_id,values_json FROM local_draft WHERE operation LIKE 'shared-purchase:%'",
                )
                .then((rows) {
                  linkCopied = rows.any(
                    (r) =>
                        r['command_id'] != refused &&
                        r['command_id'] != source &&
                        (jsonDecode(r['values_json'] as String)
                                as Map)['privateSource'] ==
                            missingPurchase,
                  );
                })
                .whenComplete(() => linkRead = true);
            for (var i = 0; i < 300 && !linkRead; i++) {
              await tester.pump(const Duration(milliseconds: 20));
              await tester.runAsync(
                () => Future<void>.delayed(const Duration(milliseconds: 10)),
              );
            }
            expect(linkRead, isTrue);
            await links;
            expect(linkCopied, isTrue);
            await close(tester, field);
            await localTap(tester, find.text('Keep draft & close'));
            // It still needs me: its row on Windows, the Needs you line on a
            // phone (the sheet closed when its row opened the form).
            expect(
              saved.evaluate().isNotEmpty || line.evaluate().isNotEmpty,
              isTrue,
            );
            expect(tester.takeException(), isNull);
            await localTap(tester, find.byKey(const ValueKey('Manage Group')));
            final revoke = find.byKey(ValueKey('revoke-$invitation'));
            await localWait(tester, () => revoke.evaluate().isNotEmpty);
            await localTap(tester, revoke);
            // Offline here, so it says so before a form opens.
            expect(find.text('This needs a connection'), findsOneWidget);
            expect(find.text('Revoke this invitation?'), findsNothing);
            await localTap(tester, find.text('Close').last);
            expect(tester.takeException(), isNull);
            await localTap(tester, find.byKey(const ValueKey('Home')));
            await localTap(tester, find.text('Earlier accepted shared source'));
            await localTap(tester, find.byKey(const ValueKey('bill-menu')));
            await localTap(
              tester,
              find.byKey(ValueKey('private-bill-$source')),
            );
            await localWait(
              tester,
              () => find
                  .textContaining('The purchase you saved changed.')
                  .evaluate()
                  .isNotEmpty,
            );
            expect(
              find.byKey(const ValueKey('native-select-account')),
              findsNothing,
            );
            expect(tester.takeException(), isNull);
          } finally {
            debugDefaultTargetPlatformOverride = null;
            await tester.pumpWidget(const SizedBox.shrink());
            await tester.pumpAndSettle();
            var closed = false;
            final closing = (() async {
              await runtime.close();
              runtime.dispose();
              settings.dispose();
              await f.close();
            })().whenComplete(() => closed = true);
            for (var i = 0; i < 300 && !closed; i++) {
              await tester.pump(const Duration(milliseconds: 20));
              await tester.runAsync(
                () => Future<void>.delayed(const Duration(milliseconds: 10)),
              );
            }
            expect(closed, isTrue);
            await closing;
          }
        },
      );
    }
  }
}
