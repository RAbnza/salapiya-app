import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/app.dart';
import 'package:salapiya/app/app_lock.dart';
import 'package:salapiya/app/launch_actions.dart';
import 'package:salapiya/app/lock_screen.dart';
import 'package:salapiya/app/shell.dart';
import 'package:salapiya/app/shell_navigation.dart';
import 'package:salapiya/design_system/theme.dart';
import 'package:salapiya/prototype/scenarios.dart' show AppDestination;

/// Quick and deterministic; the real hash is checked against PBKDF2's
/// published vectors below.
class FakeHasher implements PinHasher {
  FakeHasher({this.delay = Duration.zero});
  final Duration delay;
  final counts = <int>[];

  static Uint8List hashOf(String pin, List<int> salt) => Uint8List.fromList([
    for (var i = 0; i < AppLock.hashBytes; i++)
      (pin.codeUnitAt(i % pin.length) * 7 + salt[i % salt.length] + i) & 0xff,
  ]);

  @override
  Future<Uint8List> derive(String pin, Uint8List salt, int iterations) async {
    counts.add(iterations);
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    return hashOf(pin, salt);
  }
}

class FakeBiometrics implements LockBiometrics {
  FakeBiometrics({this.kind = BiometricKind.fingerprint, this.passes = true});
  BiometricKind? kind;
  bool passes;
  int checks = 0;
  @override
  Future<BiometricKind?> available() async => kind;
  @override
  Future<bool> check() async {
    checks++;
    return passes;
  }
}

class FakePrivacy implements LockPrivacy {
  final calls = <bool>[];
  @override
  Future<void> set(bool on) async => calls.add(on);
}

class FakeAccount implements LockAccount {
  FakeAccount({this.connected = false, this.answer});
  @override
  final bool connected;

  /// What a fresh sign-in comes to: null is verified.
  String? answer;
  final calls = <String>[];
  @override
  int get waiting => 2;
  @override
  Future<String?> signInAgain() async {
    calls.add('signIn');
    return answer;
  }

  @override
  Future<void> cancelSignIn() async => calls.add('cancel');
  @override
  Future<void> removeProfile() async => calls.add('remove');
}

const pin = '482915';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MemoryLockVault vault;
  late DateTime now;
  late FakePrivacy privacy;
  late FakeBiometrics bio;

  setUp(() {
    vault = MemoryLockVault();
    now = DateTime.utc(2026, 12, 13, 9);
    privacy = FakePrivacy();
    bio = FakeBiometrics();
  });

  AppLock make({PinHasher? hasher, int? iterations = AppLock.minIterations}) {
    final lock = AppLock(
      vault: vault,
      hasher: hasher ?? FakeHasher(),
      biometrics: bio,
      privacy: privacy,
      clock: () => now,
      iterations: iterations,
    );
    addTearDown(lock.dispose);
    return lock;
  }

  /// A profile with the lock on, unlocked.
  Future<AppLock> on([String profile = 'p1']) async {
    final lock = make();
    await lock.open(profile);
    await lock.setPin(pin);
    return lock;
  }

  group('what is kept', () {
    test('only the salt, count, hash and counters; never the PIN', () async {
      final lock = await on();
      expect(vault.values.keys, [AppLock.keyOf('p1')]);
      final raw = vault.values.values.single;
      final stored = jsonDecode(raw) as Map<String, dynamic>;
      expect(stored.keys.toSet(), {
        'v',
        'salt',
        'iterations',
        'hash',
        'fails',
        'waitUntil',
        'waitSeconds',
        'after',
        'biometrics',
      });
      expect(raw, isNot(contains(pin)));
      final bytes = [
        ...base64Decode(stored['salt'] as String),
        ...base64Decode(stored['hash'] as String),
      ];
      expect(String.fromCharCodes(bytes), isNot(contains(pin)));
      expect(base64Decode(stored['salt'] as String), hasLength(16));
      expect(base64Decode(stored['hash'] as String), hasLength(32));
      expect(privacy.calls.last, isTrue, reason: 'Recents preview hidden');
      expect(lock.enabled, isTrue);

      // Another PIN gets another salt.
      await lock.setPin(pin);
      final again = jsonDecode(vault.values.values.single) as Map;
      expect(again['salt'], isNot(stored['salt']));

      // Removing the profile takes its lock with it.
      await lock.forget('p1');
      expect(vault.values, isEmpty);
      expect(lock.enabled, isFalse);
    });

    test('a profile keeps its own lock', () async {
      await on('p1');
      final other = make();
      await other.open('p2');
      expect(other.enabled, isFalse);
      expect(other.locked, isFalse);
    });

    test('turning it off removes the record', () async {
      final lock = await on();
      await lock.turnOff();
      expect(vault.values, isEmpty);
      expect(privacy.calls.last, isFalse);
    });

    test('a PIN is 6 digits', () async {
      final lock = make();
      await lock.open('p1');
      for (final bad in ['12345', '1234567', '12a456', '']) {
        expect(() => lock.setPin(bad), throwsArgumentError, reason: bad);
      }
      expect(vault.values, isEmpty);
    });
  });

  group('the hash', () {
    test('never below 200,000 iterations', () async {
      // A slow device: the half-second probe says fewer, the floor holds.
      final slow = FakeHasher(delay: const Duration(milliseconds: 400));
      final lock = make(hasher: slow, iterations: null);
      await lock.open('p1');
      await lock.setPin(pin);
      expect(slow.counts.first, 100000, reason: 'the probe');
      expect(lock.record!.iterations, AppLock.minIterations);
      expect(slow.counts.last, AppLock.minIterations);

      // A fast one: more, up to the cap, in steps of 10,000.
      final fast = FakeHasher();
      final quick = make(hasher: fast, iterations: null);
      await quick.open('p3');
      await quick.setPin(pin);
      final n = quick.record!.iterations;
      expect(n, greaterThanOrEqualTo(AppLock.minIterations));
      expect(n, lessThanOrEqualTo(AppLock.maxIterations));
      expect(n % 10000, 0);

      // A record under the floor isn't read.
      final weak = jsonDecode(vault.values[AppLock.keyOf('p1')]!) as Map;
      weak['iterations'] = AppLock.minIterations - 1;
      expect(LockRecord.decode(jsonEncode(weak)), isNull);
    });

    test('PBKDF2-HMAC-SHA256 matches the published vectors', () async {
      String hex(List<int> b) =>
          [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();
      final salt = Uint8List.fromList(utf8.encode('salt'));
      const hasher = DartPinHasher();
      expect(
        hex(await hasher.derive('password', salt, 1)),
        '120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b',
      );
      expect(
        hex(await hasher.derive('password', salt, 4096)),
        'c5e478d59288c841aa530db6845c4c8d962893a001ce4e11a4963873aa98134a',
      );
    });
  });

  group('wrong PINs', () {
    test('the wait table: 5 tries, 30 s, doubling, an hour at most', () {
      for (var i = 0; i < 5; i++) {
        expect(AppLock.waitFor(i), Duration.zero);
      }
      expect(
        [for (var i = 5; i <= 13; i++) AppLock.waitFor(i).inSeconds],
        [30, 60, 120, 240, 480, 960, 1920, 3600, 3600],
      );
      expect(AppLock.waitFor(500), const Duration(hours: 1));
    });

    test('5 wrong, then waits that double and survive a restart', () async {
      final lock = await on();
      lock.lockNow();
      for (var left = 4; left >= 1; left--) {
        final o = await lock.tryPin('000000');
        expect(o.right, isFalse);
        expect(o.triesLeft, left);
        expect(o.wait, Duration.zero);
        expect(pinMessage(o), contains(left == 1 ? '1 try left' : '$left'));
      }
      var o = await lock.tryPin('000000');
      expect(o.wait, const Duration(seconds: 30));
      expect(pinMessage(o), 'Wrong PIN. Try again in 0:30.');

      // During the wait nothing is checked, even the right PIN.
      now = now.add(const Duration(seconds: 10));
      o = await lock.tryPin(pin);
      expect(o.checked, isFalse);
      expect(lock.locked, isTrue);
      expect(lock.fails, 5);

      // A restart keeps the count and the wait.
      final again = make();
      await again.open('p1');
      expect(again.locked, isTrue);
      expect(again.fails, 5);
      expect(again.waitLeft(), const Duration(seconds: 20));

      // A clock set back can't stretch the wait.
      now = now.subtract(const Duration(days: 1));
      expect(again.waitLeft(), const Duration(seconds: 30));
      now = now.add(const Duration(days: 1));

      now = now.add(const Duration(seconds: 30));
      o = await again.tryPin('111111');
      expect(o.wait, const Duration(seconds: 60));
      now = now.add(const Duration(minutes: 1));
      o = await again.tryPin('111111');
      expect(o.wait, const Duration(seconds: 120));

      // The right PIN clears it all.
      now = now.add(const Duration(minutes: 2));
      expect((await again.tryPin(pin)).right, isTrue);
      expect(again.locked, isFalse);
      expect(again.fails, 0);
      expect(again.waitLeft(), Duration.zero);
      expect(again.record!.waitUntil, isNull);
    });

    test('fingerprint works during a wait and clears it', () async {
      final lock = await on();
      expect(await lock.setBiometrics(true), isTrue);
      lock.lockNow();
      for (var i = 0; i < 5; i++) {
        await lock.tryPin('000000');
      }
      expect(lock.waitLeft(), greaterThan(Duration.zero));
      expect(await lock.tryBiometrics(), isTrue);
      expect(lock.locked, isFalse);
      expect(lock.fails, 0);
    });

    test('turning fingerprint on needs one check', () async {
      final lock = await on();
      bio.passes = false;
      expect(await lock.setBiometrics(true), isFalse);
      expect(lock.biometricsOn, isFalse);
      bio.passes = true;
      expect(await lock.setBiometrics(true), isTrue);
      expect(lock.biometricsOn, isTrue);
      expect(lock.record!.biometrics, isTrue);
    });
  });

  group('when it locks', () {
    test('every launch', () async {
      await on();
      final next = make();
      await next.open('p1');
      expect(next.locked, isTrue);
    });

    test('after each Lock after, counted from leaving', () async {
      for (final after in AppLock.afterChoices) {
        final lock = await on('after-${after.inMinutes}');
        await lock.setAfter(after);
        expect(lock.locked, isFalse);

        // Losing focus alone (the shade, another window, a prompt) never
        // counts.
        lock.didChangeAppLifecycleState(AppLifecycleState.inactive);
        now = now.add(const Duration(hours: 1));
        lock.didChangeAppLifecycleState(AppLifecycleState.resumed);
        expect(lock.locked, isFalse, reason: '$after inactive');

        lock.didChangeAppLifecycleState(AppLifecycleState.hidden);
        lock.didChangeAppLifecycleState(AppLifecycleState.paused);
        if (after == Duration.zero) {
          expect(lock.locked, isTrue, reason: 'Immediately locks as it goes');
          continue;
        }
        now = now.add(after - const Duration(seconds: 1));
        lock.didChangeAppLifecycleState(AppLifecycleState.resumed);
        expect(lock.locked, isFalse, reason: '$after, a second short');

        lock.didChangeAppLifecycleState(AppLifecycleState.paused);
        now = now.add(after);
        lock.didChangeAppLifecycleState(AppLifecycleState.resumed);
        expect(lock.locked, isTrue, reason: '$after');
      }
    });

    test('a clock set back while away locks', () async {
      final lock = await on();
      await lock.setAfter(const Duration(minutes: 15));
      lock.didChangeAppLifecycleState(AppLifecycleState.paused);
      now = now.subtract(const Duration(minutes: 3));
      lock.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(lock.locked, isTrue);
    });

    test('a trip the app makes itself gets 5 minutes', () async {
      final lock = await on();
      await lock.setAfter(Duration.zero);
      // A file picker with Immediately: back within 5 minutes, unlocked.
      await lock.outside(() async {
        lock.didChangeAppLifecycleState(AppLifecycleState.paused);
        expect(lock.locked, isFalse);
        now = now.add(const Duration(minutes: 4));
        lock.didChangeAppLifecycleState(AppLifecycleState.resumed);
      });
      expect(lock.locked, isFalse);

      // The browser sign-in: leaving within a minute counts.
      lock.leaving();
      now = now.add(const Duration(seconds: 20));
      lock.didChangeAppLifecycleState(AppLifecycleState.paused);
      now = now.add(const Duration(minutes: 6));
      lock.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(lock.locked, isTrue, reason: 'longer than the grace');
      expect((await lock.tryPin(pin)).right, isTrue);

      // A leave long after it isn't a trip.
      lock.leaving();
      now = now.add(const Duration(minutes: 2));
      lock.didChangeAppLifecycleState(AppLifecycleState.paused);
      expect(lock.locked, isTrue);
    });

    test('Lock now only while on', () async {
      final lock = make();
      await lock.open('p1');
      lock.lockNow();
      expect(lock.locked, isFalse);
      await lock.setPin(pin);
      lock.lockNow();
      expect(lock.locked, isTrue);
    });
  });

  group('held until unlock', () {
    test('links and taps wait, in order; a sign-in link for Forgot PIN '
        'goes through', () async {
      final lock = await on();
      final ran = <String>[];
      lock.whenUnlocked(() => ran.add('now'));
      expect(ran, ['now']);
      ran.clear();

      lock.lockNow();
      lock.whenUnlocked(() => ran.add('shortcut'));
      lock.whenUnlocked(() => ran.add('reminder'));
      lock.holdSignIn(() => ran.add('sign-in'));
      expect(ran, isEmpty);

      lock.forgotSignIn = true;
      lock.holdSignIn(() => ran.add('forgot sign-in'));
      expect(ran, ['forgot sign-in']);

      expect((await lock.tryPin(pin)).right, isTrue);
      expect(ran, ['forgot sign-in', 'shortcut', 'reminder', 'sign-in']);
      expect(lock.forgotSignIn, isFalse);
    });

    /// The demo, its lock on and locked with Lock now.
    Future<(ShellNavigation, AppLock)> lockedDemo(WidgetTester tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(412, 900);
      addTearDown(tester.view.reset);
      // The OS hash, answered here.
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        AppLock.channel,
        (call) async {
          if (call.method != 'pbkdf2') return null;
          final args = call.arguments as Map;
          return FakeHasher.hashOf(
            args['pin'] as String,
            args['salt'] as List<int>,
          );
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          AppLock.channel,
          null,
        ),
      );
      await tester.pumpWidget(const SalapiyaApp());
      await tester.pumpAndSettle();
      final navigation = ShellNavigation.of(
        tester.element(
          find
              .descendant(
                of: find.byType(SalapiyaShell),
                matching: find.byType(Scaffold),
              )
              .first,
        ),
      );
      final lock = AppLock.instance;
      await lock.setPin(pin);
      lock.lockNow();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('lock-screen')), findsOneWidget);
      return (navigation, lock);
    }

    Future<void> unlock(WidgetTester tester, AppLock lock) async {
      for (final d in pin.split('')) {
        await tester.tap(find.byKey(ValueKey('pin-key-$d')));
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(lock.locked, isFalse);
      expect(find.byKey(const ValueKey('lock-screen')), findsNothing);
    }

    testWidgets('an invite link waits for the PIN, then opens Groups', (
      tester,
    ) async {
      final (navigation, lock) = await lockedDemo(tester);
      final before = navigation.destination;
      expect(before, isNot(AppDestination.shared));
      LaunchActions.instance.arrive('salapiya://join/K7M2QXP');
      await tester.pumpAndSettle();
      expect(navigation.destination, before, reason: 'held while locked');
      await unlock(tester, lock);
      expect(navigation.destination, AppDestination.shared);
      expect(tester.takeException(), isNull);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));

    testWidgets('a shortcut that opens a page waits until the lock has gone', (
      tester,
    ) async {
      final (navigation, lock) = await lockedDemo(tester);
      LaunchActions.instance.arrive('salapiya-action:add-task');
      await tester.pumpAndSettle();
      expect(navigation.pages, isEmpty, reason: 'held while locked');
      await unlock(tester, lock);
      expect(
        [for (final p in navigation.pages) p.title],
        ['Add task'],
        reason: 'opened on top once the lock screen left',
      );
      expect(tester.takeException(), isNull);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  });

  group('the lock screen', () {
    Future<void> show(
      WidgetTester tester,
      AppLock lock,
      LockAccount account, {
      TargetPlatform platform = TargetPlatform.android,
      Size size = const Size(412, 900),
      Brightness brightness = Brightness.light,
    }) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          themeAnimationDuration: Duration.zero,
          theme: SalapiyaTheme.build(brightness, platform: platform),
          home: LockScreen(lock: lock, account: account),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> enter(WidgetTester tester, String digits) async {
      for (final d in digits.split('')) {
        await tester.tap(find.byKey(ValueKey('pin-key-$d')));
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    Finder key(String k) => find.byKey(ValueKey(k));

    testWidgets('a wrong PIN says how many tries are left; a right one '
        'unlocks', (tester) async {
      final lock = await on();
      lock.lockNow();
      await show(tester, lock, FakeAccount());
      expect(find.text('Salapiya is locked'), findsOneWidget);
      await enter(tester, '000000');
      expect(
        tester.widget<Text>(key('pin-message')).data,
        'Wrong PIN. 4 tries left before a wait.',
      );
      await enter(tester, pin);
      expect(lock.locked, isFalse);
    });

    testWidgets('the pad waits after 5 wrong PINs', (tester) async {
      final lock = await on();
      lock.lockNow();
      await show(tester, lock, FakeAccount());
      for (var i = 0; i < 5; i++) {
        await enter(tester, '000000');
      }
      Text message() => tester.widget<Text>(key('pin-message'));
      expect(message().data, 'Try again in 0:30.');
      // It counts down; a screen reader hears it every 10 seconds.
      now = now.add(const Duration(seconds: 12));
      await tester.pump(const Duration(seconds: 1));
      expect(message().data, 'Try again in 0:18.');
      expect(message().semanticsLabel, 'Try again in 0:20.');
      await enter(tester, pin);
      expect(lock.locked, isTrue, reason: 'the pad is off during a wait');
      // Over: the words go with it.
      now = now.add(const Duration(seconds: 18));
      await tester.pump(const Duration(seconds: 1));
      expect(message().data, '');
    });

    testWidgets('every size, theme and platform lays out', (tester) async {
      final lock = await on();
      lock.lockNow();
      for (final (platform, size) in const [
        (TargetPlatform.android, Size(320, 640)),
        (TargetPlatform.android, Size(412, 900)),
        (TargetPlatform.windows, Size(500, 700)),
        (TargetPlatform.windows, Size(1200, 800)),
      ]) {
        for (final brightness in Brightness.values) {
          await show(
            tester,
            lock,
            FakeAccount(),
            platform: platform,
            size: size,
            brightness: brightness,
          );
          expect(
            key('lock-brand-panel'),
            platform == TargetPlatform.windows && size.width >= 600
                ? findsOneWidget
                : findsNothing,
          );
          expect(tester.takeException(), isNull, reason: '$platform $size');
        }
      }
    });

    testWidgets('Forgot PIN: fingerprint, then a new PIN', (tester) async {
      final lock = await on();
      await lock.setBiometrics(true);
      await lock.refreshKind();
      lock.lockNow();
      bio.passes = false; // The prompt on opening is turned down.
      await show(tester, lock, FakeAccount(connected: true));
      expect(lock.locked, isTrue);
      bio.passes = true;
      await tester.tap(key('lock-forgot'));
      await tester.pumpAndSettle();
      expect(key('forgot-biometric'), findsOneWidget);
      expect(find.text('Sign in with Google instead'), findsOneWidget);
      await tester.tap(key('forgot-biometric'));
      await tester.pumpAndSettle();
      expect(lock.locked, isFalse);
      expect(lock.newPinWanted, isTrue);
    });

    testWidgets('Forgot PIN: a fresh Google sign-in', (tester) async {
      final lock = await on();
      lock.lockNow();
      final account = FakeAccount(
        connected: true,
        answer: 'That’s a different Google account.',
      );
      await show(tester, lock, account);
      await tester.tap(key('lock-forgot'));
      await tester.pumpAndSettle();
      expect(key('forgot-biometric'), findsNothing);
      expect(key('forgot-remove'), findsNothing);
      await tester.tap(key('forgot-google'));
      await tester.pumpAndSettle();
      expect(find.text('That’s a different Google account.'), findsOneWidget);
      expect(lock.locked, isTrue);
      expect(lock.forgotSignIn, isFalse);

      account.answer = null;
      await tester.tap(key('forgot-google'));
      await tester.pumpAndSettle();
      expect(account.calls, ['signIn', 'signIn']);
      expect(lock.locked, isFalse);
      expect(lock.newPinWanted, isTrue);
    });

    testWidgets('Forgot PIN on a local profile: remove it here', (
      tester,
    ) async {
      final lock = await on();
      lock.lockNow();
      final account = FakeAccount();
      await show(tester, lock, account);
      await tester.tap(key('lock-forgot'));
      await tester.pumpAndSettle();
      expect(key('forgot-google'), findsNothing);
      await tester.tap(key('forgot-remove'));
      await tester.pumpAndSettle();
      expect(find.textContaining('2 waiting changes'), findsOneWidget);
      await tester.enterText(key('typed-confirmation'), 'REMOVE LOCAL');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove profile'));
      await tester.pumpAndSettle();
      expect(account.calls, ['remove']);
    });
  });

  testWidgets('a later lock covers the page and keeps it', (tester) async {
    final lock = await on();
    final field = TextEditingController(text: 'draft');
    addTearDown(field.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: SalapiyaTheme.build(Brightness.light),
        home: AppLockGate(
          lock: lock,
          account: FakeAccount(),
          child: Scaffold(body: TextField(controller: field)),
        ),
      ),
    );
    lock.lockNow();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('lock-screen')), findsOneWidget);
    expect(find.byType(TextField), findsNothing, reason: 'nothing under it');
    await tester.pumpAndSettle();
    for (final d in pin.split('')) {
      await tester.tap(find.byKey(ValueKey('pin-key-$d')));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('lock-screen')), findsNothing);
    expect(find.text('draft'), findsOneWidget);
  });

  testWidgets('a lock from time away is there at once; Lock now fades in', (
    tester,
  ) async {
    final lock = await on();
    await tester.pumpWidget(
      MaterialApp(
        theme: SalapiyaTheme.build(Brightness.light),
        home: AppLockGate(
          lock: lock,
          account: FakeAccount(),
          child: const Scaffold(body: Text('page')),
        ),
      ),
    );
    double opacity() => tester
        .widget<FadeTransition>(
          find
              .ancestor(
                of: find.byKey(const ValueKey('lock-screen')),
                matching: find.byType(FadeTransition),
              )
              .first,
        )
        .opacity
        .value;

    await lock.setAfter(Duration.zero);
    lock.didChangeAppLifecycleState(AppLifecycleState.paused);
    expect(lock.lockedAway, isTrue);
    await tester.pump();
    expect(opacity(), 1, reason: 'no fade over the page on return');
    lock.didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect((await lock.tryPin(pin)).right, isTrue);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('lock-screen')), findsNothing);

    lock.lockNow();
    expect(lock.lockedAway, isFalse);
    await tester.pump();
    expect(opacity(), 0, reason: 'Lock now starts its fade');
    await tester.pumpAndSettle();
    expect(opacity(), 1);
  });
}
