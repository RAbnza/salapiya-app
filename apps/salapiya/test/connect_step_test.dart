import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/design_system/kit/kit.dart';
import 'package:salapiya/gallery/settings.dart';
import 'package:salapiya/onboarding/connect_step.dart';
import 'package:salapiya/profile/profile_data.dart';
import 'package:salapiya/profile/profile_demo.dart';
import 'package:salapiya/prototype/scenarios.dart';

import 'onboarding_pages_test.dart' show show;

/// The demo's profile with the connection set by hand, recording what
/// leaving asks for.
class _Facts extends DemoProfile {
  _Facts(super.session, this.current);
  ConnectionFacts current;
  final calls = <String>[];
  @override
  ConnectionFacts facts() => current;
  @override
  Future<void> signOut() async => calls.add('signOut');
  @override
  Future<void> keepProfile() async => calls.add('keepProfile');
  @override
  Future<void> cancelSignIn() async => calls.add('cancelSignIn');
}

void main() {
  group('Create profile\'s Connect to Google (9.5)', () {
    late PrototypeSession session;
    late GallerySettings settings;
    setUp(() {
      session = PrototypeSession();
      settings = GallerySettings();
    });
    tearDown(() {
      session.dispose();
      settings.dispose();
    });

    Future<_Facts> open(
      WidgetTester tester,
      ConnectionFacts facts, {
      VoidCallback? onDone,
      TargetPlatform platform = TargetPlatform.android,
    }) async {
      final actions = _Facts(session, facts);
      addTearDown(actions.dispose);
      await show(
        tester,
        ConnectStepPage(
          session: session,
          settings: settings,
          actions: actions,
          onDone: onDone,
        ),
        platform: platform,
        size: platform == TargetPlatform.android
            ? const Size(412, 900)
            : const Size(1200, 900),
      );
      await tester.pumpAndSettle();
      return actions;
    }

    Future<void> press(WidgetTester tester, String key) async {
      final target = find.byKey(ValueKey(key));
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    testWidgets('step 4 of 4, after the profile is made: Google\'s button '
        'and Not now, and no Back to a step that\'s done', (tester) async {
      for (final platform in const [
        TargetPlatform.android,
        TargetPlatform.windows,
      ]) {
        var done = 0;
        await open(
          tester,
          const ConnectionFacts(),
          onDone: () => done++,
          platform: platform,
        );
        expect(find.text('Step 4 of 4'), findsOneWidget);
        expect(find.text('Connect to Google?'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('connection-connect')),
          findsOneWidget,
        );
        expect(find.byType(BackButton), findsNothing);
        expect(find.byKey(const ValueKey('connect-done')), findsNothing);
        await press(tester, 'connect-later');
        expect(done, 1, reason: platform.name);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('Bills shared with others on says it needs a Google sign-in, '
        'here or later in Connection', (tester) async {
      session.setShow({'Planning'});
      await open(tester, const ConnectionFacts());
      expect(find.byKey(const ValueKey('connect-groups-note')), findsNothing);
      session.setShow({'Planning', 'groups'});
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('connect-groups-note')), findsOneWidget);
      expect(find.textContaining('Profile › Connection'), findsWidgets);
    });

    testWidgets('an account with a profile already: Use that profile needs '
        'no backup, and Not now keeps this one', (tester) async {
      final actions = await open(
        tester,
        const ConnectionFacts(
          signedIn: true,
          otherProfile: true,
          email: 'amihan@example.com',
          cloudName: 'Amihan',
        ),
        onDone: () {},
      );
      expect(find.byKey(const ValueKey('connection-saveBackup')), findsNothing);
      expect(find.textContaining('Save a backup first'), findsNothing);
      final use = tester.widget<AppButton>(
        find.byKey(const ValueKey('connection-useCloudProfile')),
      );
      expect(use.onPressed, isNotNull);
      await press(tester, 'connect-later');
      expect(actions.calls, ['keepProfile']);
    });

    testWidgets('an account chosen but not connected signs out on Not now', (
      tester,
    ) async {
      final actions = await open(
        tester,
        const ConnectionFacts(signedIn: true, email: 'amihan@example.com'),
        onDone: () {},
      );
      await press(tester, 'connect-later');
      expect(actions.calls, ['signOut']);
    });

    testWidgets('once connected, Done', (tester) async {
      await open(
        tester,
        const ConnectionFacts(bound: 'connected', email: 'amihan@example.com'),
      );
      expect(find.byKey(const ValueKey('connect-done')), findsOneWidget);
      expect(find.byKey(const ValueKey('connect-later')), findsNothing);
      expect(find.byKey(const ValueKey('connect-groups-note')), findsNothing);
    });
  });
}
