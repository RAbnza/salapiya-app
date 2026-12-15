import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/app.dart';
import 'package:salapiya/app/app_lock.dart';
import 'package:salapiya/app/shell_navigation.dart';
import 'package:salapiya/connected/connection_view.dart';
import 'package:salapiya/design_system/kit/kit.dart';
import 'package:salapiya/design_system/theme.dart';
import 'package:salapiya/gallery/settings.dart';
import 'package:salapiya/life/life_settings.dart';
import 'package:salapiya/local/finance_domain.dart';
import 'package:salapiya/local/local_profiles.dart';
import 'package:salapiya/local/local_runtime.dart';
import 'package:salapiya/local/local_store.dart';
import 'package:salapiya/p0/portable_recovery.dart';
import 'package:salapiya/profile/backup_pages.dart';
import 'package:salapiya/profile/connection_pages.dart';
import 'package:salapiya/profile/connection_tab.dart';
import 'package:salapiya/profile/devices_tab.dart';
import 'package:salapiya/profile/profile_actions.dart';
import 'package:salapiya/profile/profile_data.dart';
import 'package:salapiya/profile/profile_demo.dart';
import 'package:salapiya/profile/picture_chooser.dart';
import 'package:salapiya/profile/picture_data.dart';
import 'package:salapiya/profile/profile_page.dart';
import 'package:salapiya/profile/profile_source.dart';
import 'package:salapiya/profile/profile_tab.dart';
import 'package:salapiya/prototype/scenarios.dart';
import 'package:salapiya/shared/shared_hub.dart';

import 'app_lock_test.dart' show FakeBiometrics, FakeHasher, FakePrivacy;
import 'local_money_journey.dart' show localWait;
import 'local_test_support.dart';
import 'p1_widgets_test.dart' show closeWithWidgetClock;

const windows = TargetPlatform.windows, android = TargetPlatform.android;

const sizes = [
  (android, 320.0),
  (android, 360.0),
  (android, 412.0),
  (windows, 720.0),
  (windows, 1200.0),
  (windows, 1440.0),
];

/// Stands in for the runtime, and remembers what it was asked.
class FakeActions extends DemoProfile {
  FakeActions(super.session, this.current);
  ConnectionFacts current;
  final calls = <String>[];
  List<Map<String, dynamic>> rows = const [];
  Object? devicesError, deleteError;
  bool signsInOnConnect = true;

  void update(ConnectionFacts next) {
    current = next;
    notifyListeners();
  }

  @override
  ConnectionFacts facts() => current;
  @override
  Future<void> connect() async => calls.add('connect');
  @override
  Future<void> lookup() async => calls.add('lookup');
  @override
  Future<void> confirmConnection() async => calls.add('confirm');
  @override
  Future<void> useCloudProfile() async => calls.add('use');
  @override
  Future<void> keepProfile() async => calls.add('keep');
  @override
  Future<void> signOut() async => calls.add('signOut');
  @override
  Future<void> syncNow() async => calls.add('sync');
  @override
  Future<void> setPaused(bool paused) async => calls.add('paused $paused');
  @override
  Future<void> send(String id) async => calls.add('send $id');
  @override
  Future<void> revoke(DeviceRow device) async =>
      calls.add('revoke ${device.id}');
  @override
  Future<void> removeProfile() async => calls.add('remove');
  @override
  Future<List<Map<String, dynamic>>> devices() async {
    calls.add('devices');
    if (devicesError case final e?) throw e;
    return rows;
  }

  @override
  Future<bool> deleteAccount() async {
    calls.add('delete');
    if (deleteError case final e?) throw e;
    return false;
  }
}

const connected = ConnectionFacts(
  bound: 'connected',
  signedIn: true,
  email: 'mara@example.test',
  lastSync: '2026-11-01T02:14:00.000Z',
);

ConnectionFacts copy(
  ConnectionFacts f, {
  String? signInOutcome,
  bool? signingIn,
  bool? busy,
  bool? deleted,
  int? moneyWaiting,
}) => ConnectionFacts(
  bound: f.bound,
  signedIn: f.signedIn,
  signingIn: signingIn ?? f.signingIn,
  busy: busy ?? f.busy,
  email: f.email,
  lastSync: f.lastSync,
  deleted: deleted ?? f.deleted,
  signInOutcome: signInOutcome ?? f.signInOutcome,
  moneyWaiting: moneyWaiting ?? f.moneyWaiting,
);

Map<String, dynamic> device(
  String id, {
  bool current = false,
  bool active = true,
}) => {
  'session_id': '00000000-0000-4000-8000-00000000000$id',
  'label': current ? 'Windows installation' : 'Android installation',
  'current': current,
  'active': active,
  'revoked_at': null,
  'last_seen_at': '2026-11-01T02:14:00.000Z',
  'registered_at': '2026-10-01T02:14:00.000Z',
};

void main() {
  Future<void> app(
    WidgetTester tester,
    Widget child, {
    TargetPlatform platform = windows,
    double width = 1200,
    double text = 1,
    Brightness brightness = Brightness.light,
    double height = 3000,
  }) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        themeAnimationDuration: Duration.zero,
        theme: SalapiyaTheme.build(brightness, platform: platform),
        home: MediaQuery(
          data: MediaQueryData(
            size: Size(width, height),
            textScaler: TextScaler.linear(text),
          ),
          child: child,
        ),
      ),
    );
    await tester.pump();
  }

  Widget page(
    PrototypeSession session,
    GallerySettings settings,
    ProfileActions actions,
    String tab,
  ) => ProfilePage(
    key: UniqueKey(),
    session: session,
    settings: settings,
    settingsPage: settingsTabs.contains(tab),
    tab: ValueNotifier(tab),
    actions: actions,
  );

  ({PrototypeSession session, GallerySettings settings}) demo() {
    final session = PrototypeSession();
    final settings = GallerySettings();
    addTearDown(() {
      session.dispose();
      settings.dispose();
    });
    return (session: session, settings: settings);
  }

  FakeActions fake(PrototypeSession session, ConnectionFacts facts) {
    final actions = FakeActions(session, facts);
    addTearDown(actions.dispose);
    return actions;
  }

  void clean(WidgetTester tester, String label) {
    final error = tester.takeException();
    expect(error, isNull, reason: '$label: $error');
  }

  Finder key(String name) => find.byKey(ValueKey(name));

  /// Types [phrase] and presses [label] in a typed confirmation.
  Future<void> confirmTyped(
    WidgetTester tester,
    String phrase,
    String label,
  ) async {
    await tester.enterText(key('typed-confirmation'), phrase);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(AppButton, label));
    await tester.pumpAndSettle();
  }

  bool enabled(WidgetTester tester, String label) =>
      tester
          .widget<AppButton>(find.widgetWithText(AppButton, label))
          .onPressed !=
      null;

  group('sweep', () {
    testWidgets('Connection, in every state', (tester) async {
      final d = demo();
      final actions = DemoProfile(d.session);
      addTearDown(actions.dispose);
      for (final phase in ConnectionPhase.values) {
        actions.phase = phase;
        for (final (platform, width) in sizes) {
          for (final text in [1.0, 2.0]) {
            await app(
              tester,
              page(d.session, d.settings, actions, 'Connection'),
              platform: platform,
              width: width,
              text: text,
            );
            await tester.pump();
            expect(find.text(phaseWords(actions.facts()).$1), findsWidgets);
            clean(tester, '$phase $platform $width $text');
          }
        }
      }
    });

    testWidgets('Devices, in every state', (tester) async {
      final d = demo();
      final actions = DemoProfile(d.session)..phase = ConnectionPhase.synced;
      addTearDown(actions.dispose);
      for (final state in DemoDevices.values) {
        actions.device = state;
        for (final (platform, width) in sizes) {
          for (final text in [1.0, 2.0]) {
            await app(
              tester,
              page(d.session, d.settings, actions, 'Devices'),
              platform: platform,
              width: width,
              text: text,
            );
            await tester.pump();
            await tester.pump();
            clean(tester, '$state $platform $width $text');
          }
        }
      }
    });

    testWidgets('Backup & Recovery, in every state', (tester) async {
      final d = demo();
      final actions = DemoProfile(d.session);
      addTearDown(actions.dispose);
      for (final state in DemoBackup.values) {
        actions.backup = state;
        for (final (platform, width) in sizes) {
          for (final text in [1.0, 2.0]) {
            await app(
              tester,
              page(d.session, d.settings, actions, 'Backup & Recovery'),
              platform: platform,
              width: width,
              text: text,
            );
            await tester.pump();
            await tester.pump();
            clean(tester, '$state $platform $width $text');
          }
        }
      }
    });

    testWidgets('both themes, hidden, incomplete and empty', (tester) async {
      final d = demo();
      final actions = DemoProfile(d.session)
        ..phase = ConnectionPhase.needsReview;
      addTearDown(actions.dispose);
      for (final tab in const ['Connection', 'Devices', 'Backup & Recovery']) {
        for (final (platform, width) in sizes) {
          for (final brightness in Brightness.values) {
            await app(
              tester,
              page(d.session, d.settings, actions, tab),
              platform: platform,
              width: width,
              brightness: brightness,
            );
            await tester.pump();
            clean(tester, '$tab $platform $width $brightness');
          }
          d.session.togglePrivacy();
          await app(
            tester,
            page(d.session, d.settings, actions, tab),
            platform: platform,
            width: width,
          );
          await tester.pump();
          expect(find.textContaining('₱'), findsNothing);
          clean(tester, 'hidden $tab $platform $width');
          d.session.togglePrivacy();
        }
      }
      actions.phase = null;
      for (final scenario in [
        OverviewScenario.incomplete,
        OverviewScenario.empty,
      ]) {
        d.session.select(scenario);
        for (final tab in const [
          'Connection',
          'Devices',
          'Backup & Recovery',
        ]) {
          await app(tester, page(d.session, d.settings, actions, tab));
          await tester.pump();
          expect(find.textContaining('₱'), findsNothing);
          clean(tester, '$scenario $tab');
        }
      }
      d.session.reset();
    });
  });

  group('Connection', () {
    Future<void> offers(
      WidgetTester tester,
      ConnectionFacts facts,
      List<String> expected,
    ) async {
      final d = demo();
      final actions = fake(d.session, facts);
      await app(tester, page(d.session, d.settings, actions, 'Connection'));
      for (final action in ConnectionAction.values) {
        expect(
          key('connection-${action.name}'),
          expected.contains(action.name) ? findsOneWidget : findsNothing,
          reason: action.name,
        );
      }
    }

    testWidgets('each state offers only what it allows', (tester) async {
      await offers(tester, const ConnectionFacts(), ['connect']);
      await offers(tester, const ConnectionFacts(configured: false), const []);
      await offers(tester, const ConnectionFacts(signingIn: true), [
        'cancelSignIn',
      ]);
      await offers(tester, const ConnectionFacts(signedIn: true), [
        'review',
        'dontConnect',
      ]);
      await offers(
        tester,
        const ConnectionFacts(signedIn: true, otherProfile: true),
        ['saveBackup', 'useCloudProfile', 'keepProfile'],
      );
      await offers(tester, const ConnectionFacts(bound: 'staged'), [
        'reconnect',
      ]);
      await offers(
        tester,
        const ConnectionFacts(bound: 'staged', signedIn: true),
        ['resumeConnection', 'cancelConnection'],
      );
      await offers(tester, const ConnectionFacts(bound: 'restored'), [
        'reconnect',
      ]);
      await offers(
        tester,
        const ConnectionFacts(bound: 'connected', expired: true),
        ['reconnect'],
      );
      await offers(tester, connected, ['syncNow']);
      await offers(
        tester,
        const ConnectionFacts(bound: 'connected', paused: true, signedIn: true),
        const [],
      );
    });

    testWidgets('while Android’s account list is open the state stays and '
        'the Google button is busy', (tester) async {
      final d = demo();
      final actions = fake(
        d.session,
        const ConnectionFacts(
          bound: 'connected',
          expired: true,
          busy: true,
          signInOutcome: 'choosing_google_account',
        ),
      );
      await app(tester, page(d.session, d.settings, actions, 'Connection'));
      expect(find.text('Signed out'), findsOneWidget);
      expect(find.text('Waiting for Google'), findsNothing);
      expect(key('connection-cancelSignIn'), findsNothing);
      expect(
        tester.widget<GoogleSignInButton>(key('connection-reconnect')).busy,
        isTrue,
      );
    });

    testWidgets('the account list that couldn’t open: Waiting for Google '
        'with a neutral notice', (tester) async {
      final d = demo();
      final actions = fake(
        d.session,
        const ConnectionFacts(
          signingIn: true,
          signInOutcome: 'picker_unavailable_browser_opened',
        ),
      );
      await app(tester, page(d.session, d.settings, actions, 'Connection'));
      expect(find.text('Waiting for Google'), findsOneWidget);
      final notice = tester.widget<InlineNotice>(
        find.descendant(
          of: key('connection-sync'),
          matching: find.byType(InlineNotice),
        ),
      );
      expect(notice.message, contains('account list isn’t available'));
      expect(notice.tone, NoticeTone.information);
      expect(key('connection-cancelSignIn'), findsOneWidget);
    });

    testWidgets('signed out shows no switch and no Sign out', (tester) async {
      final d = demo();
      final actions = fake(
        d.session,
        const ConnectionFacts(bound: 'connected', expired: true),
      );
      await app(tester, page(d.session, d.settings, actions, 'Connection'));
      expect(key('connection-sync-switch'), findsNothing);
      expect(key('connection-sign-out'), findsNothing);
      expect(find.text('Signed out'), findsOneWidget);
    });

    testWidgets('Last synced reads in Manila, with no raw time', (
      tester,
    ) async {
      final d = demo();
      final actions = fake(d.session, connected);
      await app(tester, page(d.session, d.settings, actions, 'Connection'));
      expect(find.text('mara@example.test'), findsOneWidget);
      expect(find.textContaining('10:14 AM'), findsOneWidget);
      expect(find.textContaining('2026-11-01'), findsNothing);
      expect(find.textContaining('Z'), findsNothing);
    });

    testWidgets('the Google email shows on Connection and not on Profile', (
      tester,
    ) async {
      final d = demo();
      final actions = fake(d.session, connected);
      await app(tester, page(d.session, d.settings, actions, 'Profile'));
      expect(find.text('mara@example.test'), findsNothing);
    });

    testWidgets('Review connection checks the account, then discloses', (
      tester,
    ) async {
      final d = demo();
      final actions = fake(
        d.session,
        const ConnectionFacts(signedIn: true, email: 'mara@example.test'),
      );
      await app(tester, page(d.session, d.settings, actions, 'Connection'));
      await tester.tap(key('connection-review'));
      await tester.pumpAndSettle();
      expect(actions.calls, ['lookup']);
      expect(find.text('Turn on sync?'), findsOneWidget);
      expect(find.textContaining('mara@example.test'), findsWidgets);
      expect(find.textContaining('end-to-end encrypted'), findsWidgets);
      expect(find.textContaining('Supabase and PowerSync'), findsOneWidget);
      await tester.tap(find.text('Turn on sync'));
      await tester.pumpAndSettle();
      expect(actions.calls, ['lookup', 'confirm']);
    });

    testWidgets('a different profile stops at the tab, with no disclosure', (
      tester,
    ) async {
      final d = demo();
      final actions = _Colliding(d.session);
      addTearDown(actions.dispose);
      await app(tester, page(d.session, d.settings, actions, 'Connection'));
      await tester.tap(key('connection-review'));
      await tester.pumpAndSettle();
      expect(find.text('Turn on sync?'), findsNothing);
      expect(find.text('This account has a different profile'), findsOneWidget);
      expect(key('connection-useCloudProfile'), findsOneWidget);
    });

    testWidgets('Use that profile stays off until a backup is saved', (
      tester,
    ) async {
      final d = demo();
      final actions = fake(
        d.session,
        const ConnectionFacts(
          signedIn: true,
          otherProfile: true,
          cloudName: 'Other',
        ),
      );
      await app(tester, page(d.session, d.settings, actions, 'Connection'));
      expect(enabled(tester, 'Use that profile'), isFalse);
      await tester.tap(key('connection-keepProfile'));
      await tester.pump();
      expect(actions.calls, ['keep']);
    });

    testWidgets('a tab change doesn’t lose a saved backup', (tester) async {
      final d = demo();
      final actions = fake(
        d.session,
        const ConnectionFacts(signedIn: true, otherProfile: true),
      );
      await app(tester, page(d.session, d.settings, actions, 'Connection'));
      await tester.tap(key('connection-saveBackup'));
      await tester.pumpAndSettle();
      await tester.tap(key('backup-kept'));
      await tester.pump();
      await tester.tap(key('backup-save-file'));
      await tester.pumpAndSettle();
      await tester.tap(key('backup-done'));
      await tester.pumpAndSettle();
      await tester.tap(key('Devices'));
      await tester.pumpAndSettle();
      await tester.tap(key('Connection'));
      await tester.pumpAndSettle();
      expect(enabled(tester, 'Use that profile'), isTrue);
    });

    testWidgets('Sign out says what stays waiting', (tester) async {
      final d = demo();
      final actions = fake(d.session, copy(connected, moneyWaiting: 2));
      await app(tester, page(d.session, d.settings, actions, 'Connection'));
      await tester.tap(key('connection-sign-out'));
      await tester.pumpAndSettle();
      expect(find.textContaining('2 changes stay waiting'), findsOneWidget);
      expect(
        find.textContaining('records stay on this device'),
        findsOneWidget,
      );
      expect(actions.calls, isEmpty);
      await tester.tap(find.widgetWithText(AppButton, 'Sign out'));
      await tester.pumpAndSettle();
      expect(actions.calls, ['signOut']);
    });

    testWidgets('the switch pauses and resumes, and needs no confirmation', (
      tester,
    ) async {
      final d = demo();
      final actions = fake(d.session, connected);
      await app(tester, page(d.session, d.settings, actions, 'Connection'));
      await tester.tap(key('connection-sync-switch'));
      await tester.pump();
      expect(actions.calls, ['paused true']);
    });

    testWidgets('group refusals say where they are, and Life’s link goes', (
      tester,
    ) async {
      final d = demo();
      final actions = fake(
        d.session,
        const ConnectionFacts(
          bound: 'connected',
          signedIn: true,
          sharedReview: 2,
        ),
      );
      await app(tester, page(d.session, d.settings, actions, 'Connection'));
      expect(find.textContaining('2 to check there'), findsOneWidget);
      // Nothing can clear them, so they don't hold the state on Needs review.
      expect(find.text('Synced'), findsOneWidget);
    });

    testWidgets('an error from a step shows on the tab', (tester) async {
      final d = demo();
      final actions = fake(
        d.session,
        const ConnectionFacts(
          bound: 'connected',
          signedIn: true,
          error: 'The connection dropped.',
        ),
      );
      await app(tester, page(d.session, d.settings, actions, 'Connection'));
      expect(find.text('The connection dropped.'), findsOneWidget);
    });
  });

  group('a change to check', () {
    testWidgets('sends under its own id, and only while nothing runs', (
      tester,
    ) async {
      final d = demo();
      final actions = DemoProfile(d.session)
        ..phase = ConnectionPhase.needsReview;
      addTearDown(actions.dispose);
      await app(tester, page(d.session, d.settings, actions, 'Connection'));
      final row = actions.reviews.last;
      await tester.tap(key('review-${row.id}'));
      await tester.pumpAndSettle();
      expect(find.byType(ChangePage), findsOneWidget);
      await tester.tap(key('change-send'));
      await tester.pump();
      expect(actions.note, contains('nothing happened'));
    });

    testWidgets('a retry after a lost answer uses the same id', (tester) async {
      final d = demo();
      final actions = _Sending(d.session);
      addTearDown(actions.dispose);
      await app(tester, page(d.session, d.settings, actions, 'Connection'));
      final row = actions.reviews.last;
      await tester.tap(key('review-${row.id}'));
      await tester.pumpAndSettle();
      await tester.tap(key('change-send'));
      await tester.pump();
      await tester.tap(key('change-send'));
      await tester.pump();
      expect(actions.sent, [row.id, row.id]);
    });

    testWidgets('with amounts hidden, its page shows no figure', (
      tester,
    ) async {
      final d = demo();
      d.session.togglePrivacy();
      final actions = DemoProfile(d.session)
        ..phase = ConnectionPhase.needsReview;
      addTearDown(actions.dispose);
      await app(tester, page(d.session, d.settings, actions, 'Connection'));
      await tester.tap(key('review-${actions.reviews.first.id}'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('View details'));
      await tester.pumpAndSettle();
      expect(find.textContaining('₱'), findsNothing);
      expect(find.text('Amount hidden'), findsOneWidget);
      expect(find.text('kind'), findsNothing);
    });
  });

  group('a list change to check', () {
    testWidgets('shows on its own card and the Lists row, apart from money', (
      tester,
    ) async {
      final d = demo();
      final actions = _Choosing(d.session);
      addTearDown(actions.dispose);
      await app(tester, page(d.session, d.settings, actions, 'Connection'));
      final row = actions.listChecks.single;
      expect(key('connection-list-checks'), findsOneWidget);
      expect(
        find.descendant(
          of: key('connection-list-checks'),
          matching: find.text(row.title),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: key('connection-reviews'),
          matching: find.text(row.title),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: key('waiting-lists'),
          // Short subtitles keep together with non-breaking spaces.
          matching: find.byWidgetPredicate(
            (w) => w is Text && w.data?.replaceAll(' ', ' ') == '1 to check',
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets('Keep theirs and Use mine each go under its own id', (
      tester,
    ) async {
      final d = demo();
      final actions = _Choosing(d.session);
      addTearDown(actions.dispose);
      await app(tester, page(d.session, d.settings, actions, 'Connection'));
      final row = actions.listChecks.single;
      await tester.tap(key('list-check-${row.id}'));
      await tester.pumpAndSettle();
      expect(find.byType(ListChangePage), findsOneWidget);
      expect(key('list-change-why'), findsOneWidget);
      expect(
        find.descendant(
          of: key('list-change-what'),
          matching: find.text('Weekly groceries'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: key('list-change-what'),
          matching: find.text('Sunday market'),
        ),
        findsOneWidget,
      );
      await tester.tap(key('list-keep-theirs'));
      await tester.pump();
      await tester.tap(key('list-use-mine'));
      await tester.pump();
      expect(actions.chosen, ['theirs ${row.id}', 'mine ${row.id}']);
      clean(tester, 'list change page');
    });

    testWidgets('fits on a phone at 200% in both themes', (tester) async {
      final d = demo();
      final actions = _Choosing(d.session);
      addTearDown(actions.dispose);
      for (final brightness in Brightness.values) {
        await app(
          tester,
          page(d.session, d.settings, actions, 'Connection'),
          platform: android,
          width: 320,
          text: 2,
          brightness: brightness,
        );
        // A phone's Connection opens as a page over Profile's rows (9.5).
        await tester.pumpAndSettle();
        final row = key('list-check-${actions.listChecks.single.id}');
        await tester.ensureVisible(row);
        await tester.pumpAndSettle();
        await tester.tap(row);
        await tester.pumpAndSettle();
        expect(key('list-keep-theirs'), findsOneWidget);
        clean(tester, 'list change at 320, $brightness');
      }
    });
  });

  group('Profile picture', () {
    testWidgets('Change picture opens the chooser; a built-in picture and '
        'its colour save', (tester) async {
      for (final (platform, width) in const [
        (windows, 1200.0),
        (android, 412.0),
      ]) {
        final d = demo();
        final actions = fake(d.session, connected);
        await app(
          tester,
          page(d.session, d.settings, actions, 'Profile'),
          platform: platform,
          width: width,
        );
        expect(
          find.descendant(
            of: key('profile-picture'),
            matching: find.text(d.session.profile.name[0].toUpperCase()),
          ),
          findsOneWidget,
        );
        await tester.tap(key('profile-change-picture'));
        await tester.pumpAndSettle();
        expect(find.text('Profile picture'), findsOneWidget);
        await tester.tap(find.text('Built-in'));
        await tester.pumpAndSettle();
        // Twelve pictures and six colours, not every pair.
        expect(
          find.byWidgetPredicate((w) => '${w.key}'.contains('picture-icon-')),
          findsNWidgets(12),
        );
        expect(
          find.byWidgetPredicate((w) => '${w.key}'.contains('picture-colour-')),
          findsNWidgets(6),
        );
        await tester.tap(key('picture-icon-sun'));
        await tester.tap(key('picture-colour-2'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save picture'));
        await tester.pumpAndSettle();
        expect(d.session.profile.picture, const BuiltInPicture('sun', 2));
        expect(
          find.descendant(
            of: key('profile-picture'),
            matching: find.byIcon(Icons.wb_sunny),
          ),
          findsOneWidget,
        );
        // The demo can't share; nothing offers it.
        expect(key('profile-share-picture'), findsNothing);
        // The picture itself opens the chooser too (my review, 27 November).
        await tester.tap(key('profile-picture-button'));
        await tester.pumpAndSettle();
        expect(find.text('Profile picture'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        clean(tester, '$platform');
      }
    });

    Future<List<ProfilePicture>> chooser(
      WidgetTester tester,
      PhotoPicker pick, {
      TargetPlatform platform = windows,
    }) async {
      final saved = <ProfilePicture>[];
      await app(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => AppButton(
              'Open',
              onPressed: () => showPictureChooser(
                context,
                name: 'Mara',
                current: const InitialPicture(),
                save: (p) async => saved.add(p),
                pick: pick,
              ),
            ),
          ),
        ),
        platform: platform,
        width: platform == windows ? 1200 : 412,
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Photo'));
      await tester.pumpAndSettle();
      return saved;
    }

    Future<void> choosePhoto(WidgetTester tester) async {
      await tester.runAsync(() async {
        await tester.tap(key('picture-choose-photo'));
        for (var i = 0; i < 20; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          await tester.pump();
        }
      });
      await tester.pump();
    }

    testWidgets('a photo too small is refused, and says why', (tester) async {
      await chooser(
        tester,
        () async => encodePngRgb(100, 100, Uint8List(100 * 100 * 4)),
      );
      await choosePhoto(tester);
      expect(
        find.text('This picture is too small. Choose one at least 128 × 128.'),
        findsOneWidget,
      );
      expect(key('picture-cropper'), findsNothing);
    });

    for (final platform in const [windows, android]) {
      testWidgets('a photo is cropped and saved at 256 × 256 on $platform', (
        tester,
      ) async {
        final saved = await chooser(
          tester,
          () async => encodePngRgb(300, 200, Uint8List(300 * 200 * 4)),
          platform: platform,
        );
        // Choose a photo lines up with Save and Cancel on a phone.
        expect(
          tester.getSize(key('picture-choose-photo')).width,
          platform == android
              ? moreOrLessEquals(
                  tester
                      .getSize(find.widgetWithText(AppButton, 'Cancel'))
                      .width,
                )
              : lessThan(Space.formMaxWidth / 2),
        );
        await choosePhoto(tester);
        expect(key('picture-cropper'), findsOneWidget);
        // Windows shows the result at 64 and 28 beside it.
        expect(
          find.text('Sidebar'),
          platform == windows ? findsOneWidget : findsNothing,
        );
        await tester.runAsync(() async {
          await tester.tap(find.text('Save picture'));
          for (var i = 0; i < 20 && saved.isEmpty; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
            await tester.pump();
          }
        });
        await tester.pumpAndSettle();
        final photo = saved.single as PhotoPicture;
        expect(pictureHeader(photo.png)?.width, photoSide);
        expect(pictureHeader(photo.png)?.height, photoSide);
        clean(tester, '$platform');
      });
    }

    testWidgets('Show my picture in my groups: only where it can share, off '
        'by default, and not with the initial', (tester) async {
      final d = demo();
      final actions = fake(d.session, connected);
      final calls = <bool>[];
      ProfileSource source({
        required ProfilePicture picture,
        required bool share,
      }) => ProfileSource(
        settings: d.settings,
        name: 'Mara',
        profileId: 'p',
        demo: false,
        connected: true,
        hidden: false,
        syncLine: 'Synced',
        rename: (_) async {},
        togglePrivacy: () {},
        openLifeSettings: () {},
        openLifeChecks: () {},
        actions: actions,
        connection: connected,
        listenable: d.session,
        picture: picture,
        sharePicture: share,
        setPicture: (_) async {},
        setSharePicture: (on) async => calls.add(on),
      );
      Future<void> show(ProfileSource s) => app(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: ProfileTab(source: s, onTab: (_) {}),
          ),
        ),
      );
      await show(source(picture: const InitialPicture(), share: false));
      expect(find.text('Choose a picture first'), findsOneWidget);
      expect(
        tester.widget<SwitchRow>(find.byType(SwitchRow)).onChanged,
        isNull,
      );
      await show(
        source(picture: const BuiltInPicture('leaf', 3), share: false),
      );
      expect(find.textContaining('Nothing is shared until'), findsOneWidget);
      tester.widget<SwitchRow>(find.byType(SwitchRow)).onChanged!(true);
      expect(calls, [true]);
      await show(source(picture: const BuiltInPicture('leaf', 3), share: true));
      expect(
        find.textContaining('Turning this off deletes the copy'),
        findsOneWidget,
      );
      expect(tester.widget<SwitchRow>(find.byType(SwitchRow)).value, isTrue);
      clean(tester, 'share');
    });
  });

  group('Devices', () {
    testWidgets('lists after the first frame, this device first', (
      tester,
    ) async {
      final d = demo();
      final actions = fake(d.session, connected)
        ..rows = [device('2'), device('1', current: true)];
      await app(tester, page(d.session, d.settings, actions, 'Devices'));
      await tester.pumpAndSettle();
      expect(actions.calls, ['devices']);
      expect(find.text('This device'), findsOneWidget);
      expect(find.textContaining('2 active sign-ins'), findsOneWidget);
      final here = tester.getTopLeft(find.text('Windows')).dy;
      final other = tester.getTopLeft(find.text('Android')).dy;
      expect(here, lessThan(other));
      // No id, no raw time.
      expect(find.textContaining('00000000'), findsNothing);
      expect(find.textContaining('T02:14'), findsNothing);
    });

    testWidgets('an earlier sign-in never reads last seen null', (
      tester,
    ) async {
      final d = demo();
      final actions = fake(d.session, connected)
        ..rows = [
          {
            'session_id': '00000000-0000-4000-8000-000000000009',
            'label': 'Earlier sign-in; device unknown',
            'current': false,
            'active': true,
            'revoked_at': null,
            'last_seen_at': null,
            'registered_at': null,
          },
        ];
      await app(tester, page(d.session, d.settings, actions, 'Devices'));
      await tester.pumpAndSettle();
      expect(find.textContaining('null'), findsNothing);
      expect(find.textContaining('Not recorded'), findsWidgets);
    });

    testWidgets('offline says it needs a connection, and can try again', (
      tester,
    ) async {
      final d = demo();
      final actions = fake(d.session, connected)
        ..devicesError = StateError('offline');
      await app(tester, page(d.session, d.settings, actions, 'Devices'));
      await tester.pumpAndSettle();
      expect(find.textContaining('needs a connection'), findsOneWidget);
      actions
        ..devicesError = null
        ..rows = [device('1', current: true)];
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('This device'), findsOneWidget);
    });

    testWidgets('signed out doesn’t reach for the list', (tester) async {
      final d = demo();
      final actions = fake(
        d.session,
        const ConnectionFacts(bound: 'connected', expired: true),
      );
      await app(tester, page(d.session, d.settings, actions, 'Devices'));
      await tester.pumpAndSettle();
      expect(actions.calls, isEmpty);
      expect(find.text('Sign in to see your devices'), findsOneWidget);
      expect(key('delete-account'), findsNothing);
    });

    testWidgets('a local profile has no list and only Remove', (tester) async {
      final d = demo();
      final actions = fake(d.session, const ConnectionFacts());
      await app(tester, page(d.session, d.settings, actions, 'Devices'));
      await tester.pumpAndSettle();
      expect(actions.calls, isEmpty);
      expect(key('devices-list'), findsNothing);
      expect(key('remove-profile'), findsOneWidget);
      expect(key('delete-account'), findsNothing);
    });

    testWidgets('Revoke needs its exact phrase', (tester) async {
      final d = demo();
      final actions = fake(d.session, connected)
        ..rows = [device('1', current: true), device('2')];
      await app(tester, page(d.session, d.settings, actions, 'Devices'));
      await tester.pumpAndSettle();
      await tester.tap(key('revoke-00000000-0000-4000-8000-000000000002'));
      await tester.pumpAndSettle();
      expect(find.text('Revoke this sign-in?'), findsOneWidget);
      expect(enabled(tester, 'Revoke sign-in'), isFalse);
      await tester.enterText(key('typed-confirmation'), 'revoke');
      await tester.pump();
      expect(enabled(tester, 'Revoke sign-in'), isFalse);
      await confirmTyped(tester, 'REVOKE', 'Revoke sign-in');
      expect(actions.calls, contains('revoke ${device('2')['session_id']}'));
      expect(find.textContaining('Sign-in revoked'), findsOneWidget);
    });

    testWidgets('revoking this device says it signs out too', (tester) async {
      final d = demo();
      final actions = fake(d.session, connected)
        ..rows = [device('1', current: true)];
      await app(tester, page(d.session, d.settings, actions, 'Devices'));
      await tester.pumpAndSettle();
      await tester.tap(key('revoke-00000000-0000-4000-8000-000000000001'));
      await tester.pumpAndSettle();
      expect(find.textContaining('This device signs out too'), findsOneWidget);
    });

    testWidgets('Delete takes a fresh sign-in, then its phrase', (
      tester,
    ) async {
      final d = demo();
      final actions = fake(d.session, connected);
      await app(tester, page(d.session, d.settings, actions, 'Devices'));
      await tester.pumpAndSettle();
      expect(find.text('Sign in with Google again first'), findsOneWidget);
      expect(find.text('Delete'), findsNothing);

      await tester.tap(key('delete-account'));
      await tester.pump();
      expect(actions.calls, contains('connect'));
      actions.update(copy(connected, signingIn: true));
      await tester.pump();
      expect(key('delete-cancel-sign-in'), findsOneWidget);
      actions.update(
        copy(connected, signInOutcome: 'google_code_exchange_verified'),
      );
      await tester.pump();
      expect(find.text('Delete'), findsOneWidget);

      await tester.tap(key('delete-account'));
      await tester.pumpAndSettle();
      expect(enabled(tester, 'Delete account'), isFalse);
      await confirmTyped(tester, 'DELETE CONNECTED ACCOUNT', 'Delete account');
      expect(actions.calls, contains('delete'));
    });

    testWidgets('Delete’s sign-in through Android’s account list: the row '
        'waits while it’s open, then opens Delete', (tester) async {
      final d = demo();
      final actions = fake(d.session, connected);
      await app(tester, page(d.session, d.settings, actions, 'Devices'));
      await tester.pumpAndSettle();
      await tester.tap(key('delete-account'));
      await tester.pump();
      // No browser attempt is out: the list is open and the request is busy.
      actions.update(
        copy(connected, busy: true, signInOutcome: 'choosing_google_account'),
      );
      await tester.pump();
      expect(find.text('Choose your Google account'), findsOneWidget);
      expect(key('delete-cancel-sign-in'), findsNothing);
      expect(key('delete-account'), findsNothing);
      actions.update(
        copy(connected, signInOutcome: 'google_code_exchange_verified'),
      );
      await tester.pump();
      expect(find.text('Delete'), findsOneWidget);
      expect(
        find.text('You can delete it for the next five minutes'),
        findsOneWidget,
      );
    });

    testWidgets('closing the account list doesn’t open Delete', (tester) async {
      final d = demo();
      final actions = fake(d.session, connected);
      await app(tester, page(d.session, d.settings, actions, 'Devices'));
      await tester.pumpAndSettle();
      await tester.tap(key('delete-account'));
      await tester.pump();
      actions.update(
        copy(connected, busy: true, signInOutcome: 'choosing_google_account'),
      );
      await tester.pump();
      actions.update(copy(connected, signInOutcome: 'provider_cancelled'));
      await tester.pump();
      expect(find.text('Delete'), findsNothing);
      expect(find.text('Sign in again'), findsOneWidget);
    });

    testWidgets('Delete’s row says why the browser opened', (tester) async {
      final d = demo();
      final actions = fake(d.session, connected);
      await app(tester, page(d.session, d.settings, actions, 'Devices'));
      await tester.pumpAndSettle();
      await tester.tap(key('delete-account'));
      await tester.pump();
      actions.update(
        copy(
          connected,
          signingIn: true,
          signInOutcome: 'picker_unavailable_browser_opened',
        ),
      );
      await tester.pump();
      expect(
        find.textContaining('account list isn’t available on this device'),
        findsOneWidget,
      );
      expect(key('delete-cancel-sign-in'), findsOneWidget);
    });

    testWidgets('a sign-in that didn’t finish doesn’t open Delete', (
      tester,
    ) async {
      final d = demo();
      final actions = fake(d.session, connected);
      await app(tester, page(d.session, d.settings, actions, 'Devices'));
      await tester.pumpAndSettle();
      await tester.tap(key('delete-account'));
      await tester.pump();
      actions.update(copy(connected, signingIn: true));
      await tester.pump();
      actions.update(
        copy(connected, signInOutcome: 'cancelled_local_data_preserved'),
      );
      await tester.pump();
      expect(find.text('Delete'), findsNothing);
      expect(find.text('Sign in again'), findsOneWidget);
    });

    testWidgets('Delete’s five minutes end by themselves', (tester) async {
      final d = demo();
      final actions = fake(d.session, connected);
      await app(tester, page(d.session, d.settings, actions, 'Devices'));
      await tester.pumpAndSettle();
      await tester.tap(key('delete-account'));
      await tester.pump();
      actions.update(copy(connected, signingIn: true));
      await tester.pump();
      actions.update(
        copy(connected, signInOutcome: 'google_code_exchange_verified'),
      );
      await tester.pump();
      expect(find.text('Delete'), findsOneWidget);
      await tester.pump(deleteWindow);
      expect(find.text('Delete'), findsNothing);
      expect(find.text('Sign in again'), findsOneWidget);
    });

    testWidgets('a lost answer asks for a fresh sign-in and no second send', (
      tester,
    ) async {
      final d = demo();
      final actions = fake(d.session, connected)
        ..deleteError = StateError('lost');
      await app(tester, page(d.session, d.settings, actions, 'Devices'));
      await tester.pumpAndSettle();
      await tester.tap(key('delete-account'));
      await tester.pump();
      actions.update(copy(connected, signingIn: true));
      await tester.pump();
      actions.update(
        copy(connected, signInOutcome: 'google_code_exchange_verified'),
      );
      await tester.pump();
      await tester.tap(key('delete-account'));
      await tester.pumpAndSettle();
      await confirmTyped(tester, 'DELETE CONNECTED ACCOUNT', 'Delete account');
      expect(actions.calls.where((c) => c == 'delete'), hasLength(1));
      expect(
        find.textContaining('couldn’t confirm the deletion'),
        findsOneWidget,
      );
      expect(find.text('Sign in again'), findsOneWidget);
    });

    testWidgets('after deletion, only Remove is left', (tester) async {
      final d = demo();
      final actions = fake(d.session, copy(connected, deleted: true));
      await app(tester, page(d.session, d.settings, actions, 'Devices'));
      await tester.pumpAndSettle();
      expect(key('devices-list'), findsNothing);
      expect(key('delete-account'), findsNothing);
      expect(key('remove-profile'), findsOneWidget);
      await tester.tap(key('Connection'));
      await tester.pumpAndSettle();
      expect(find.text('Connected account deleted'), findsOneWidget);
      for (final action in ConnectionAction.values) {
        expect(key('connection-${action.name}'), findsNothing);
      }
    });

    testWidgets('Remove counts what’s waiting, and waits for a request', (
      tester,
    ) async {
      final d = demo();
      final actions = fake(d.session, copy(connected, moneyWaiting: 3));
      await app(tester, page(d.session, d.settings, actions, 'Devices'));
      await tester.pumpAndSettle();
      await tester.tap(key('remove-profile'));
      await tester.pumpAndSettle();
      expect(find.textContaining('3 waiting changes'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      actions.update(copy(connected, busy: true));
      await tester.pumpAndSettle();
      expect(key('remove-profile'), findsNothing);
      expect(find.textContaining('current request'), findsOneWidget);
    });
  });

  group('Backup & Recovery', () {
    Future<void> withProfile(
      WidgetTester tester,
      Future<void> Function(LocalRuntime, GallerySettings) body,
    ) async {
      final directory = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('salapiya-backup-ui-'),
      ))!;
      final settings = GallerySettings();
      final runtime = LocalRuntime(
        LocalProfiles(directory, MemoryProfileVault()),
        settings,
      );
      await tester.runAsync(() => runtime.create('Rendel', ThemeMode.system));
      try {
        await body(runtime, settings);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await closeWithWidgetClock(tester, runtime.close);
        runtime.dispose();
        settings.dispose();
        await tester.runAsync(() => directory.delete(recursive: true));
      }
    }

    Widget real(
      LocalRuntime runtime,
      GallerySettings settings,
      LocalProfileActions actions,
    ) => ProfilePage(
      key: UniqueKey(),
      session: runtime.session!,
      settings: settings,
      settingsPage: true,
      tab: ValueNotifier('Backup & Recovery'),
      actions: actions,
    );

    Future<void> untilSecret(WidgetTester tester) => localWait(
      tester,
      () => tester
          .widget<TextField>(
            find.descendant(
              of: key('backup-secret'),
              matching: find.byType(TextField),
            ),
          )
          .controller!
          .text
          .isNotEmpty,
    );

    testWidgets(
      'What’s in a backup names lists, and where group lists come from',
      (tester) async {
        final d = demo();
        final actions = DemoProfile(d.session);
        addTearDown(actions.dispose);
        await app(
          tester,
          page(d.session, d.settings, actions, 'Backup & Recovery'),
        );
        final inside = key('backup-inside');
        expect(
          find.descendant(of: inside, matching: find.text('Lists')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: inside,
            matching: find.textContaining(
              'Group lists come back from the group',
            ),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: inside,
            matching: find.textContaining('history, lists, waiting'),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets('a save goes through its steps and clears the secret', (
      tester,
    ) async {
      await withProfile(tester, (runtime, settings) async {
        Uint8List? sealed;
        final actions = LocalProfileActions(
          runtime.session!,
          saver: (name, bytes) async {
            sealed = bytes;
            return Uri.file(name);
          },
        );
        await app(tester, real(runtime, settings, actions), height: 1200);
        await localWait(
          tester,
          () => find.text('No backup on this device yet').evaluate().isNotEmpty,
        );
        await tester.tap(key('backup-save'));
        await tester.pumpAndSettle();
        await untilSecret(tester);

        final field = tester.widget<TextField>(
          find.descendant(
            of: key('backup-secret'),
            matching: find.byType(TextField),
          ),
        );
        final secret = field.controller!.text;
        // Masked, and kept from the keyboard's learning.
        expect(field.obscureText, isTrue);
        expect(field.enableIMEPersonalizedLearning, isFalse);
        expect(field.autocorrect, isFalse);
        expect(field.enableSuggestions, isFalse);
        expect(enabled(tester, 'Save backup'), isFalse);

        await tester.tap(key('backup-secret-show'));
        await tester.pump();
        expect(
          tester
              .widget<TextField>(
                find.descendant(
                  of: key('backup-secret'),
                  matching: find.byType(TextField),
                ),
              )
              .obscureText,
          isFalse,
        );
        // Leaving the app hides it again.
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(
          tester
              .widget<TextField>(
                find.descendant(
                  of: key('backup-secret'),
                  matching: find.byType(TextField),
                ),
              )
              .obscureText,
          isTrue,
        );

        await tester.tap(key('backup-kept'));
        await tester.pump();
        await tester.tap(key('backup-save-file'));
        await localWait(
          tester,
          () => key('backup-saved').evaluate().isNotEmpty,
        );
        expect(find.textContaining(secret), findsNothing);
        expect(find.byType(EditableText), findsNothing);

        // The file opens with that secret, and holds the profile.
        final opened = await tester.runAsync(
          () => LocalBackup.unseal(sealed!, secret),
        );
        expect(opened!['name'], 'Rendel');

        // The secret went nowhere durable.
        final store = runtime.session!.localFinance.store;
        final drafts = await tester.runAsync(store.drafts);
        expect('$drafts', isNot(contains(secret)));
        final preferences = await tester.runAsync(store.preferences);
        expect('$preferences', isNot(contains(secret)));

        await tester.tap(key('backup-done'));
        await localWait(
          tester,
          () => find.textContaining('Last backup').evaluate().isNotEmpty,
        );
        expect(find.text('Nothing has changed since.'), findsOneWidget);
      });
    });

    testWidgets('closing the save window records nothing', (tester) async {
      await withProfile(tester, (runtime, settings) async {
        final actions = LocalProfileActions(
          runtime.session!,
          saver: (_, _) async => null,
        );
        await app(tester, real(runtime, settings, actions), height: 1200);
        await tester.tap(key('backup-save'));
        await tester.pumpAndSettle();
        await untilSecret(tester);
        await tester.tap(key('backup-kept'));
        await tester.pump();
        await tester.tap(key('backup-save-file'));
        await localWait(
          tester,
          () => find.textContaining('Not saved').evaluate().isNotEmpty,
        );
        final store = runtime.session!.localFinance.store;
        expect(await tester.runAsync(store.lastBackup), isNull);
      });
    });

    testWidgets('a bad secret you typed errors on its field', (tester) async {
      await withProfile(tester, (runtime, settings) async {
        final actions = LocalProfileActions(
          runtime.session!,
          saver: (_, _) async => Uri.file('x'),
        );
        await app(tester, real(runtime, settings, actions), height: 1200);
        await tester.tap(key('backup-save'));
        await tester.pumpAndSettle();
        await untilSecret(tester);
        await tester.tap(find.text('One I have'));
        await tester.pump();
        await tester.enterText(
          find.descendant(
            of: key('backup-secret'),
            matching: find.byType(TextField),
          ),
          'c2hvcnQ=',
        );
        await tester.pump();
        await tester.tap(key('backup-kept'));
        await tester.pump();
        await tester.tap(key('backup-save-file'));
        await localWait(
          tester,
          () => find
              .text('Enter the whole recovery secret.')
              .evaluate()
              .isNotEmpty,
        );
        expect(key('backup-saved'), findsNothing);
      });
    });

    testWidgets('the partial warning shows until the download is done', (
      tester,
    ) async {
      final d = demo();
      d.session.select(OverviewScenario.incomplete);
      final actions = DemoProfile(d.session);
      addTearDown(actions.dispose);
      await app(
        tester,
        page(d.session, d.settings, actions, 'Backup & Recovery'),
      );
      await tester.tap(key('backup-save'));
      await tester.pumpAndSettle();
      expect(find.textContaining('only what has downloaded'), findsOneWidget);
      d.session.reset();
    });

    testWidgets('Copy reaches the clipboard, and says to clear it', (
      tester,
    ) async {
      final d = demo();
      final actions = DemoProfile(d.session);
      addTearDown(actions.dispose);
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await app(
        tester,
        page(d.session, d.settings, actions, 'Backup & Recovery'),
      );
      await tester.tap(key('backup-save'));
      await tester.pumpAndSettle();
      await tester.tap(key('backup-secret-copy'));
      await tester.pumpAndSettle();
      expect(copied, await actions.newSecret());
      expect(find.textContaining('Clear your clipboard'), findsOneWidget);
    });

    group('Check a backup', () {
      Future<(String, Uint8List)> sealed(LocalRuntime runtime) async {
        final secret = await PortableRecovery.newRecoverySecret();
        final store = runtime.session!.localFinance.store;
        return (
          secret,
          await LocalBackup.seal(await LocalBackup.capture(store), secret),
        );
      }

      Future<void> enter(WidgetTester tester, String secret) async {
        await tester.enterText(
          find.descendant(
            of: key('backup-secret'),
            matching: find.byType(TextField),
          ),
          secret,
        );
        await tester.pump();
      }

      testWidgets('says what’s inside, and changes nothing', (tester) async {
        await withProfile(tester, (runtime, settings) async {
          final (secret, bytes) = (await tester.runAsync(
            () => sealed(runtime),
          ))!;
          final actions = LocalProfileActions(
            runtime.session!,
            picker: () async => bytes,
          );
          await app(tester, real(runtime, settings, actions), height: 1500);
          await tester.tap(key('backup-check'));
          await tester.pumpAndSettle();
          await enter(tester, secret);
          await tester.tap(key('backup-choose'));
          await localWait(
            tester,
            () => key('backup-contents').evaluate().isNotEmpty,
          );
          expect(find.text('It’s a backup of this profile'), findsOneWidget);
          expect(find.text('Rendel'), findsOneWidget);
          expect(find.text('No files listed'), findsOneWidget);
          expect(
            find.descendant(
              of: key('backup-contents'),
              matching: find.text('Lists'),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: key('backup-contents'),
              matching: find.text('None'),
            ),
            findsOneWidget,
          );
          // No raw time, format number or profile id.
          expect(find.textContaining('T0'), findsNothing);
          expect(find.textContaining('format'), findsNothing);
          expect(
            find.textContaining(runtime.session!.localFinance.store.owner),
            findsNothing,
          );
          expect(find.textContaining('never replaces'), findsOneWidget);
          final store = runtime.session!.localFinance.store;
          expect(await tester.runAsync(store.lastBackup), isNull);
        });
      });

      testWidgets('a wrong secret errors on its field', (tester) async {
        await withProfile(tester, (runtime, settings) async {
          final (_, bytes) = (await tester.runAsync(() => sealed(runtime)))!;
          final other = (await tester.runAsync(
            PortableRecovery.newRecoverySecret,
          ))!;
          final actions = LocalProfileActions(
            runtime.session!,
            picker: () async => bytes,
          );
          await app(tester, real(runtime, settings, actions), height: 1500);
          await tester.tap(key('backup-check'));
          await tester.pumpAndSettle();
          await enter(tester, other);
          await tester.tap(key('backup-choose'));
          final refused = find.text('This secret doesn’t open this backup.');
          await localWait(tester, () => refused.evaluate().isNotEmpty);
          expect(key('backup-contents'), findsNothing);
        });
      });

      testWidgets('a file that isn’t a backup says so, off the secret', (
        tester,
      ) async {
        await withProfile(tester, (runtime, settings) async {
          final secret = (await tester.runAsync(
            PortableRecovery.newRecoverySecret,
          ))!;
          final actions = LocalProfileActions(
            runtime.session!,
            picker: () async => List.filled(64, 1),
          );
          await app(tester, real(runtime, settings, actions), height: 1500);
          await tester.tap(key('backup-check'));
          await tester.pumpAndSettle();
          await enter(tester, secret);
          await tester.tap(key('backup-choose'));
          final refused = find.text(
            'This file isn’t a complete Salapiya backup.',
          );
          await localWait(tester, () => refused.evaluate().isNotEmpty);
        });
      });

      testWidgets('closing the file window does nothing', (tester) async {
        await withProfile(tester, (runtime, settings) async {
          final actions = LocalProfileActions(
            runtime.session!,
            picker: () async => null,
          );
          await app(tester, real(runtime, settings, actions), height: 1500);
          await tester.tap(key('backup-check'));
          await tester.pumpAndSettle();
          expect(enabled(tester, 'Choose backup file'), isFalse);
          await enter(tester, 'anything');
          await tester.tap(key('backup-choose'));
          await tester.pumpAndSettle();
          expect(key('backup-contents'), findsNothing);
          expect(tester.takeException(), isNull);
        });
      });
    });
  });

  group('the demo', () {
    testWidgets('Show a state is on the three tabs, and changes the tab', (
      tester,
    ) async {
      final d = demo();
      for (final tab in const ['Connection', 'Devices', 'Backup & Recovery']) {
        await app(
          tester,
          ProfilePage(
            key: UniqueKey(),
            session: d.session,
            settings: d.settings,
            settingsPage: settingsTabs.contains(tab),
            tab: ValueNotifier(tab),
          ),
        );
        expect(find.text('Show a state'), findsWidgets, reason: tab);
      }
      await app(
        tester,
        ProfilePage(
          key: UniqueKey(),
          session: d.session,
          settings: d.settings,
          settingsPage: true,
          tab: ValueNotifier('Help'),
        ),
      );
      expect(find.text('Show a state'), findsNothing);
    });

    testWidgets('a real profile never shows it', (tester) async {
      final directory = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('salapiya-real-ui-'),
      ))!;
      final settings = GallerySettings();
      final runtime = LocalRuntime(
        LocalProfiles(directory, MemoryProfileVault()),
        settings,
      );
      await tester.runAsync(() => runtime.create('Rendel', ThemeMode.system));
      await app(
        tester,
        ProfilePage(
          session: runtime.session!,
          settings: settings,
          tab: ValueNotifier('Connection'),
        ),
      );
      expect(find.text('Show a state'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await closeWithWidgetClock(tester, runtime.close);
      runtime.dispose();
      settings.dispose();
      await tester.runAsync(() => directory.delete(recursive: true));
    });
  });

  group('a Review link', () {
    testWidgets('goes where the bell goes when the shell is there', (
      tester,
    ) async {
      final d = demo();
      final hub = SharedHub(d.session);
      addTearDown(hub.dispose);
      var opened = 0;
      hub.openConnection = () => opened++;
      final runtime = LocalRuntime(
        LocalProfiles(Directory.systemTemp, MemoryProfileVault()),
        d.settings,
      );
      addTearDown(runtime.dispose);
      await app(
        tester,
        SharedScope(
          hub: hub,
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () => openConnection(context, runtime),
              child: const Text('Review'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Review'));
      await tester.pump();
      expect(opened, 1);
    });
  });

  group('the bell', () {
    Future<void> shell(
      WidgetTester tester,
      Future<void> Function(LocalRuntime) body,
    ) async {
      final directory = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('salapiya-bell-ui-'),
      ))!;
      final settings = GallerySettings();
      final runtime = LocalRuntime(
        LocalProfiles(directory, MemoryProfileVault()),
        settings,
      );
      tester.view.physicalSize = const Size(1400, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await tester.runAsync(() async {
          await runtime.create('Rendel', ThemeMode.system);
          await runtime.session!.localFinance.store.stageConnection(
            '11111111-1111-4111-8111-111111111111',
            'synthetic@example.test',
            newLocalId(),
          );
          await runtime.session!.localFinance.store.db.execute(
            "UPDATE connected_profile SET phase='connected'",
          );
          await runtime.connected.attach();
        });
        await tester.pumpWidget(
          SalapiyaApp(
            production: true,
            settings: settings,
            localRuntime: runtime,
          ),
        );
        await tester.pumpAndSettle();
        await body(runtime);
      } finally {
        debugDefaultTargetPlatformOverride = null;
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await closeWithWidgetClock(tester, runtime.close);
        runtime.dispose();
        settings.dispose();
      }
    }

    testWidgets('waiting and review open Connection', (tester) async {
      await shell(tester, (runtime) async {
        runtime.connected
          ..pendingCount = 1
          ..reviewCount = 1
          ..changed();
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(ShellSidebar),
            matching: find.text('Sync needs review'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(ConnectionTab), findsOneWidget);
      });
    });

    testWidgets('Debts’ review notice opens Connection', (tester) async {
      await shell(tester, (runtime) async {
        runtime.connected
          ..reviewCount = 1
          ..changed();
        ShellNavigation.of(tester.element(find.byType(ShellSidebar)))
            .select(AppDestination.debts);
        await tester.pumpAndSettle();
        final review = find.descendant(
          of: find.byType(SyncReviewNotice),
          matching: find.text('Review'),
        );
        expect(review, findsOneWidget);
        await tester.tap(review);
        await tester.pumpAndSettle();
        expect(find.byType(ConnectionTab), findsOneWidget);
      });
    });

    testWidgets('the waiting row counts the group’s changes too', (
      tester,
    ) async {
      await shell(tester, (runtime) async {
        runtime.connected
          ..pendingCount = 1
          ..sharedPendingCount = 2
          ..changed();
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byType(ShellSidebar),
            matching: find.text('3 waiting to sync'),
          ),
          findsOneWidget,
        );
      });
    });

    testWidgets('only Life’s refused edits open Changes to check', (
      tester,
    ) async {
      await shell(tester, (runtime) async {
        runtime.connected
          ..reviewCount = 0
          ..lifeReviewCount = 1
          ..changed();
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(ShellSidebar),
            matching: find.text('Sync needs review'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(ConnectionTab), findsNothing);
        expect(find.text('Changes to check'), findsWidgets);
      });
    });
  });

  group('Security and a phone’s Settings', () {
    /// A lock kept in memory, with a quick hash and a fingerprint.
    AppLock testLock() {
      final before = AppLock.instance;
      final lock = AppLock(
        vault: MemoryLockVault(),
        hasher: FakeHasher(),
        biometrics: FakeBiometrics(),
        privacy: FakePrivacy(),
        iterations: AppLock.minIterations,
      )..openDemo('security');
      AppLock.instance = lock;
      addTearDown(() {
        AppLock.instance = before;
        lock.dispose();
      });
      return lock;
    }

    Future<void> pin(WidgetTester tester, String digits) async {
      for (final d in digits.split('')) {
        await tester.tap(key('pin-key-$d'));
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    testWidgets('a phone lists Settings as rows; each opens as a page', (
      tester,
    ) async {
      testLock();
      final d = demo();
      final actions = DemoProfile(d.session);
      addTearDown(actions.dispose);
      final tab = ValueNotifier('');
      addTearDown(tab.dispose);
      await app(
        tester,
        ProfilePage(
          session: d.session,
          settings: d.settings,
          settingsPage: true,
          tab: tab,
          actions: actions,
        ),
        platform: android,
        width: 412,
        height: 900,
      );
      await tester.pumpAndSettle();
      final rows = [
        for (final t in settingsRows) tester.getTopLeft(key('settings-row-$t')),
      ];
      expect(settingsRows, [
        'General',
        'Notifications',
        'Security',
        'Backup & Recovery',
        'Help',
      ]);
      for (var i = 1; i < rows.length; i++) {
        expect(rows[i].dy, greaterThan(rows[i - 1].dy));
      }
      expect(find.text('App lock on this device'), findsOneWidget);

      await tester.tap(key('settings-row-Security'));
      await tester.pumpAndSettle();
      expect(key('security-app-lock'), findsOneWidget);
      expect(tab.value, 'Security');
      Navigator.of(tester.element(key('security-app-lock'))).pop();
      await tester.pumpAndSettle();
      expect(key('security-app-lock'), findsNothing);
      expect(key('settings-rows'), findsOneWidget);
      expect(tab.value, '');

      // A link opens its section over the rows; a link from one section to
      // another takes its place, so ← lands on the rows.
      tab.value = 'Help';
      await tester.pumpAndSettle();
      expect(key('settings-rows'), findsNothing);
      tab.value = 'Security';
      await tester.pumpAndSettle();
      expect(key('security-app-lock'), findsOneWidget);
      Navigator.of(tester.element(key('security-app-lock'))).pop();
      await tester.pumpAndSettle();
      expect(key('settings-rows'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a phone’s Settings page opens its own links: Life '
        'preferences, Save a backup, Check a backup', (tester) async {
      testLock();
      final d = demo();
      final actions = DemoProfile(d.session);
      addTearDown(actions.dispose);
      final tab = ValueNotifier('');
      addTearDown(tab.dispose);
      await app(
        tester,
        ProfilePage(
          session: d.session,
          settings: d.settings,
          settingsPage: true,
          tab: tab,
          actions: actions,
        ),
        platform: android,
        width: 412,
        height: 1400,
      );
      await tester.pumpAndSettle();

      // The tab's page is over the rows, so its links open from the page.
      await tester.tap(key('settings-row-General'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(key('profile-life-settings'));
      await tester.tap(key('profile-life-settings'));
      await tester.pumpAndSettle();
      expect(find.byType(LifeSettings), findsOneWidget);
      Navigator.of(tester.element(find.byType(LifeSettings))).pop();
      await tester.pumpAndSettle();
      expect(find.byType(LifeSettings), findsNothing);
      expect(key('profile-life-settings'), findsOneWidget);

      tab.value = 'Backup & Recovery';
      await tester.pumpAndSettle();
      await tester.ensureVisible(key('backup-save'));
      await tester.tap(key('backup-save'));
      await tester.pumpAndSettle();
      expect(find.byType(BackupSavePage), findsOneWidget);
      Navigator.of(tester.element(find.byType(BackupSavePage))).pop();
      await tester.pumpAndSettle();
      await tester.ensureVisible(key('backup-check'));
      await tester.tap(key('backup-check'));
      await tester.pumpAndSettle();
      expect(find.byType(BackupCheckPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a phone lists Profile as rows; Connection and Devices open '
        'as pages, and Settings is the last row (9.5)', (tester) async {
      testLock();
      final d = demo();
      final actions = DemoProfile(d.session);
      addTearDown(actions.dispose);
      final tab = ValueNotifier('Profile');
      addTearDown(tab.dispose);
      final other = <String>[];
      await app(
        tester,
        ProfilePage(
          session: d.session,
          settings: d.settings,
          tab: tab,
          actions: actions,
          onOtherPage: other.add,
        ),
        platform: android,
        width: 412,
        height: 1400,
      );
      await tester.pumpAndSettle();
      expect(key('profile-rows'), findsOneWidget);
      expect(key('profile-tabs'), findsNothing);
      expect(find.text('At a glance'), findsNothing);
      double top(String k) => tester.getTopLeft(key(k)).dy;
      expect(top('profile-glance'), greaterThan(top('profile-this')));
      expect(top('profile-settings'), greaterThan(top('glance-backup')));

      await tester.tap(key('glance-devices'));
      await tester.pumpAndSettle();
      expect(tab.value, 'Devices');
      expect(key('profile-rows'), findsNothing);
      Navigator.of(tester.element(find.byType(DevicesTab))).pop();
      await tester.pumpAndSettle();
      expect(key('profile-rows'), findsOneWidget);
      expect(tab.value, 'Profile');

      // A link opens its page over the rows; another link takes its place,
      // so ← lands on the rows.
      tab.value = 'Connection';
      await tester.pumpAndSettle();
      expect(key('connection-sync'), findsOneWidget);
      tab.value = 'Devices';
      await tester.pumpAndSettle();
      expect(key('connection-sync'), findsNothing);
      Navigator.of(tester.element(find.byType(DevicesTab))).pop();
      await tester.pumpAndSettle();
      expect(key('profile-rows'), findsOneWidget);

      // Backup & Recovery is Settings' tab; Settings itself is the last row.
      await tester.tap(key('glance-backup'));
      await tester.pumpAndSettle();
      await tester.tap(key('profile-settings'));
      await tester.pumpAndSettle();
      expect(other, ['Backup & Recovery', 'Settings']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Settings leads to Profile and Profile to Settings, on both '
        'platforms; with nowhere to go, neither shows', (tester) async {
      testLock();
      for (final (platform, width) in const [
        (android, 412.0),
        (windows, 1200.0),
      ]) {
        for (final settingsPage in const [true, false]) {
          final d = demo();
          final actions = DemoProfile(d.session);
          addTearDown(actions.dispose);
          final other = <String>[];
          final button = settingsPage ? 'settings-profile' : 'profile-settings';
          final where = '$platform ${settingsPage ? 'Settings' : 'Profile'}';
          for (final linked in const [false, true]) {
            await app(
              tester,
              ProfilePage(
                key: UniqueKey(),
                session: d.session,
                settings: d.settings,
                settingsPage: settingsPage,
                tab: ValueNotifier(
                  settingsPage
                      ? (platform == windows ? 'General' : '')
                      : 'Profile',
                ),
                actions: actions,
                onOtherPage: linked ? other.add : null,
              ),
              platform: platform,
              width: width,
              height: 1400,
            );
            await tester.pumpAndSettle();
            expect(
              key(button),
              linked ? findsOneWidget : findsNothing,
              reason: '$where $linked',
            );
          }
          if (settingsPage && platform == android) {
            // The profile card sits above the rows, with the name.
            expect(
              tester.getTopLeft(key('settings-profile')).dy,
              lessThan(tester.getTopLeft(key('settings-rows')).dy),
            );
            expect(
              find.descendant(
                of: key('settings-profile'),
                matching: find.text(d.session.profile.name),
              ),
              findsOneWidget,
            );
          }
          await tester.ensureVisible(key(button));
          await tester.tap(key(button));
          await tester.pumpAndSettle();
          expect(other, [settingsPage ? 'Profile' : 'Settings'], reason: where);
          if (platform == windows) {
            // Windows keeps the tabs.
            expect(
              key(settingsPage ? 'settings-tabs' : 'profile-tabs'),
              findsOneWidget,
            );
          }
        }
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('Windows keeps five tabs, Security the fifth', (tester) async {
      testLock();
      final d = demo();
      final actions = DemoProfile(d.session);
      addTearDown(actions.dispose);
      expect(settingsTabs, [
        'General',
        'Notifications',
        'Backup & Recovery',
        'Help',
        'Security',
      ]);
      await app(tester, page(d.session, d.settings, actions, 'Security'));
      await tester.pumpAndSettle();
      expect(key('settings-rows'), findsNothing);
      expect(key('security-app-lock'), findsOneWidget);
      expect(key('security-how'), findsOneWidget);
      // App lock is the wider card, beside How it works.
      final lockBox = tester.getRect(key('security-app-lock'));
      final howBox = tester.getRect(key('security-how'));
      expect(lockBox.width, greaterThan(howBox.width));
      expect(howBox.left, greaterThan(lockBox.left));
    });

    testWidgets('Set up, Lock after, Lock now, Change PIN and turning off', (
      tester,
    ) async {
      for (final (platform, width) in const [
        (windows, 1200.0),
        (android, 412.0),
      ]) {
        final lock = testLock();
        final d = demo();
        final actions = DemoProfile(d.session);
        addTearDown(actions.dispose);
        await app(
          tester,
          ProfilePage(
            key: UniqueKey(),
            session: d.session,
            settings: d.settings,
            settingsPage: true,
            tab: ValueNotifier('Security'),
            actions: actions,
          ),
          platform: platform,
          width: width,
          height: 1000,
        );
        await tester.pumpAndSettle();
        expect(find.text('Off'), findsOneWidget);
        expect(key('security-after'), findsNothing);

        await tester.tap(key('security-switch'));
        await tester.pumpAndSettle();
        expect(find.text('Set up App lock'), findsWidgets);
        expect(find.text('Step 1 of 3'), findsOneWidget);
        await pin(tester, '135790');
        expect(find.text('Step 2 of 3'), findsOneWidget);
        await pin(tester, '135799');
        expect(
          find.text('The PINs don’t match. Enter it again, or choose another.'),
          findsOneWidget,
        );
        expect(lock.enabled, isFalse);
        await pin(tester, '135790');
        expect(find.text('Step 3 of 3'), findsOneWidget);
        // The pair (9.7): two equal halves side by side on Windows; on a
        // phone stacked, each as wide as Close under them.
        final use = tester.getRect(key('pin-setup-biometric'));
        final skip = tester.getRect(key('pin-setup-skip'));
        expect(use.width, moreOrLessEquals(skip.width), reason: '$platform');
        if (platform == windows) {
          expect(use.top, skip.top);
          expect(use.right, lessThan(skip.left));
        } else {
          final close = tester.getRect(
            find.widgetWithText(AppButton, 'Close'),
          );
          expect(use.bottom, lessThan(skip.top));
          expect(use.width, moreOrLessEquals(close.width));
        }
        await tester.tap(key('pin-setup-biometric'));
        await tester.pumpAndSettle();
        expect(key('pin-setup-saved'), findsOneWidget);
        expect(find.text('App lock is on'), findsOneWidget);
        expect(lock.enabled, isTrue);
        expect(lock.biometricsOn, isTrue);
        await tester.tap(find.widgetWithText(AppButton, 'Close'));
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('5 minutes'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('5 minutes'));
        await tester.pumpAndSettle();
        expect(lock.after, const Duration(minutes: 5));

        await tester.ensureVisible(key('security-lock-now'));
        await tester.tap(key('security-lock-now'));
        await tester.pump();
        expect(lock.locked, isTrue);
        expect((await lock.tryPin('135790')).right, isTrue);
        await tester.pumpAndSettle();

        await tester.ensureVisible(key('security-change'));
        await tester.tap(key('security-change'));
        await tester.pumpAndSettle();
        expect(find.text('Enter your current PIN'), findsOneWidget);
        await pin(tester, '000000');
        expect(
          find.text('Wrong PIN. 4 tries left before a wait.'),
          findsOneWidget,
        );
        await pin(tester, '135790');
        await pin(tester, '246802');
        await pin(tester, '246802');
        expect(find.text('PIN changed'), findsOneWidget);
        await tester.tap(find.widgetWithText(AppButton, 'Close'));
        await tester.pumpAndSettle();
        expect(lock.after, const Duration(minutes: 5), reason: 'kept');

        await tester.ensureVisible(key('security-switch'));
        await tester.pumpAndSettle();
        await tester.tap(key('security-switch'));
        await tester.pumpAndSettle();
        expect(find.text('Turn off App lock'), findsWidgets);
        await pin(tester, '246802');
        expect(find.text('App lock is off'), findsOneWidget);
        expect(lock.enabled, isFalse);
        await tester.tap(find.widgetWithText(AppButton, 'Close'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$platform');
      }
    });

    testWidgets('Security in every size, theme and text size', (tester) async {
      final lock = testLock();
      final d = demo();
      final actions = DemoProfile(d.session);
      addTearDown(actions.dispose);
      for (final on in [false, true]) {
        if (on) await lock.setPin('135790');
        for (final (platform, width) in sizes) {
          for (final brightness in Brightness.values) {
            for (final text in [1.0, 2.0]) {
              await app(
                tester,
                ProfilePage(
                  key: UniqueKey(),
                  session: d.session,
                  settings: d.settings,
                  settingsPage: true,
                  tab: ValueNotifier('Security'),
                  actions: actions,
                ),
                platform: platform,
                width: width,
                brightness: brightness,
                text: text,
              );
              await tester.pumpAndSettle();
              expect(key('security-app-lock'), findsOneWidget);
              clean(tester, '$on $platform $width $brightness $text');
            }
          }
        }
      }
    });
  });
}

/// Finds a different profile while looking the account up.
class _Colliding extends FakeActions {
  _Colliding(PrototypeSession session)
    : super(session, const ConnectionFacts(signedIn: true));
  @override
  Future<void> lookup() async => update(
    const ConnectionFacts(
      signedIn: true,
      otherProfile: true,
      cloudName: 'Other',
    ),
  );
}

/// Records every send, as a retry after a lost answer would make.
class _Choosing extends DemoProfile {
  _Choosing(super.session) {
    phase = ConnectionPhase.needsReview;
  }
  final chosen = <String>[];
  @override
  Future<void> keepTheirs(String id) async => chosen.add('theirs $id');
  @override
  Future<void> useMine(String id) async => chosen.add('mine $id');
}

class _Sending extends DemoProfile {
  _Sending(super.session) {
    phase = ConnectionPhase.needsReview;
  }
  final sent = <String>[];
  @override
  Future<void> send(String id) async => sent.add(id);
}
