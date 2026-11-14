import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salapiya/p0/auth_runtime.dart';
import 'package:salapiya/p0/google_auth_proof.dart';
import 'package:salapiya/p0/google_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'an active attempt expires before a late callback can exchange',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      const vault = FlutterSecureStorage(),
          scope = 'salapiya.p2.active-expiry-test';
      var now = DateTime.utc(2026, 10, 25);
      final auth = await initializeProofAuth(
        'https://p0proof.supabase.co',
        'synthetic-public-client',
        scope: scope,
        detectSessionInUri: false,
      );
      final flow = GoogleAuthProof(auth, scope, vault, now: () => now);
      try {
        await vault.write(
          key: '$scope.attempt',
          value: jsonEncode({
            'version': 1,
            'owner': null,
            'started': now.toIso8601String(),
          }),
        );
        await vault.write(key: flow.verifierSlot, value: 'synthetic-verifier');
        await flow.restoreAttempt();
        expect(flow.pending, isTrue);
        now = now.add(const Duration(minutes: 16));
        await flow.handle(
          Uri.parse(
            'dev.salapiya.p0://auth/callback?code=synthetic-expired-code',
          ),
        );
        expect(flow.outcome, 'expired_attempt_preserved_local_data');
        expect(flow.client.auth.currentSession, isNull);
        expect(await vault.read(key: flow.verifierSlot), isNull);
      } finally {
        await flow.close();
      }
    },
  );
  test('restart restores guarded attempt; cancel destroys verifier and late callback cannot exchange', () async {
    FlutterSecureStorage.setMockInitialValues({});
    const vault = FlutterSecureStorage();
    const scope = 'salapiya.p0.google.test';
    final auth = await initializeProofAuth(
      'https://p0proof.supabase.co',
      'synthetic-public-client',
      scope: scope,
      detectSessionInUri: false,
    );
    final flow = GoogleAuthProof(auth, scope, vault);
    try {
      await vault.write(
        key: '$scope.attempt',
        value: jsonEncode({
          'version': 1,
          'owner': 'bound-owner',
          'started': DateTime.now().toUtc().toIso8601String(),
        }),
      );
      await vault.write(key: flow.verifierSlot, value: 'synthetic-verifier');
      await vault.write(
        key: '$scope.profile',
        value: 'preserved-local-profile',
      );
      await flow.restoreAttempt();
      expect(flow.pending, true);
      expect(flow.outcome, 'interrupted_attempt_restored');
      await flow.cancel();
      expect(await vault.read(key: flow.verifierSlot), isNull);
      expect(await vault.read(key: '$scope.attempt'), isNull);
      await flow.handle(
        Uri.parse('dev.salapiya.p0://auth/callback?code=synthetic-late-code'),
      );
      expect(flow.outcome, 'late_callback_ignored');
      expect(auth.client.auth.currentSession, isNull);
      expect(
        await vault.read(key: '$scope.profile'),
        'preserved-local-profile',
      );
    } finally {
      await flow.close();
    }
  });
  test(
    'expired attempt cannot survive restart or retain a usable verifier',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      const vault = FlutterSecureStorage();
      const scope = 'salapiya.p0.google.expiry-test';
      final auth = await initializeProofAuth(
        'https://p0proof.supabase.co',
        'synthetic-public-client',
        scope: scope,
        detectSessionInUri: false,
      );
      final flow = GoogleAuthProof(auth, scope, vault);
      try {
        await vault.write(
          key: '$scope.attempt',
          value: jsonEncode({
            'version': 1,
            'owner': null,
            'started': DateTime.now()
                .toUtc()
                .subtract(const Duration(minutes: 16))
                .toIso8601String(),
          }),
        );
        await vault.write(
          key: flow.verifierSlot,
          value: 'synthetic-expired-verifier',
        );
        await flow.restoreAttempt();
        expect(flow.pending, false);
        expect(flow.outcome, 'expired_attempt_preserved_local_data');
        expect(await vault.read(key: flow.verifierSlot), isNull);
      } finally {
        await flow.close();
      }
    },
  );

  group('Google’s account list on Android', () {
    const vault = FlutterSecureStorage();
    late List<String> hashes, raws, tokens;
    late int browsers;

    Future<GoogleAuthProof> open(
      String scope,
      GooglePicker picker, {
      GoogleExchange? exchange,
      bool browserOpens = true,
    }) async {
      FlutterSecureStorage.setMockInitialValues({});
      hashes = [];
      raws = [];
      tokens = [];
      browsers = 0;
      final auth = await initializeProofAuth(
        'https://p0proof.supabase.co',
        'synthetic-public-client',
        scope: scope,
        detectSessionInUri: false,
      );
      late GoogleAuthProof flow;
      return flow = GoogleAuthProof(
        auth,
        scope,
        vault,
        picker: (hashed) {
          hashes.add(hashed);
          return picker(hashed);
        },
        exchange:
            exchange ??
            (token, raw) async {
              tokens.add(token);
              raws.add(raw);
              return session('owner-1');
            },
        browser: (_) async {
          browsers++;
          // The SDK saves its verifier before the browser opens.
          await vault.write(key: flow.verifierSlot, value: 'synthetic');
          return browserOpens;
        },
      );
    }

    test('one attempt at a time; the nonce goes hashed to Google and raw to '
        'the service; only the session is stored', () async {
      const scope = 'salapiya.p8.picker.nonce-test';
      final choosing = Completer<String>();
      final flow = await open(scope, (_) => choosing.future);
      try {
        final first = flow.start();
        expect(flow.choosing, isTrue);
        expect(flow.pending, isFalse);
        expect(flow.outcome, 'choosing_google_account');
        await expectLater(flow.start(), throwsStateError);
        expect(await vault.readAll(), isEmpty);
        choosing.complete('synthetic-id-token');
        await first;
        expect(flow.outcome, 'google_code_exchange_verified');
        expect(flow.choosing, isFalse);
        expect(tokens, ['synthetic-id-token']);
        expect(
          hashes.single,
          sha256.convert(utf8.encode(raws.single)).toString(),
        );
        expect(hashes.single, isNot(raws.single));
        final stored = await vault.readAll();
        expect(stored.keys, ['$scope.session']);
        expect(stored.values.single, isNot(contains('synthetic-id-token')));
        expect(stored.values.single, isNot(contains(raws.single)));
        expect(stored.values.single, isNot(contains(hashes.single)));
        expect(browsers, 0);

        await flow.start();
        expect(raws, hasLength(2));
        expect(raws[1], isNot(raws[0]));
        expect(hashes[1], sha256.convert(utf8.encode(raws[1])).toString());
      } finally {
        await flow.close();
      }
    });

    test('a result that arrives after cancelling is ignored', () async {
      const scope = 'salapiya.p8.picker.late-test';
      final choosing = Completer<String>();
      final flow = await open(scope, (_) => choosing.future);
      try {
        final first = flow.start();
        await flow.cancel();
        expect(flow.choosing, isFalse);
        choosing.complete('synthetic-late-token');
        await first;
        expect(flow.outcome, 'late_callback_ignored');
        expect(tokens, isEmpty);
        expect(browsers, 0);
        expect(await vault.readAll(), isEmpty);
      } finally {
        await flow.close();
      }
    });

    test('closing the list stops, with no browser', () async {
      const scope = 'salapiya.p8.picker.cancel-test';
      final flow = await open(
        scope,
        (_) async => throw const PickerCancelled(),
      );
      try {
        await flow.start();
        expect(flow.outcome, 'provider_cancelled');
        expect(flow.choosing, isFalse);
        expect(flow.pending, isFalse);
        expect(tokens, isEmpty);
        expect(browsers, 0);
        expect(await vault.readAll(), isEmpty);
      } finally {
        await flow.close();
      }
    });

    test('a list that can’t open hands over to the browser flow', () async {
      const scope = 'salapiya.p8.picker.fallback-test';
      final flow = await open(
        scope,
        (_) async => throw const PickerUnavailable(),
      );
      try {
        await flow.start(expectedOwner: 'bound-owner');
        expect(browsers, 1);
        expect(flow.pending, isTrue);
        expect(flow.outcome, 'picker_unavailable_browser_opened');
        expect(tokens, isEmpty);
        final attempt = jsonDecode(
          (await vault.read(key: '$scope.attempt'))!,
        ) as Map<String, dynamic>;
        expect(attempt['owner'], 'bound-owner');
        expect(await vault.read(key: flow.verifierSlot), isNotNull);
        await flow.cancel();
        expect(await vault.readAll(), isEmpty);
      } finally {
        await flow.close();
      }
    });

    test('no Google Play services (no channel) also opens the browser, and a '
        'browser that won’t open says so', () async {
      const scope = 'salapiya.p8.picker.missing-test';
      // Nothing answers the channel in a test, as on a device without it.
      final flow = await open(
        scope,
        androidGooglePicker('synthetic-web-client'),
        browserOpens: false,
      );
      try {
        await flow.start();
        expect(browsers, 1);
        expect(flow.pending, isFalse);
        expect(flow.outcome, 'browser_launch_failed');
        expect(await vault.readAll(), isEmpty);
      } finally {
        await flow.close();
      }
    });

    test('a token the service refuses stops, with no browser', () async {
      const scope = 'salapiya.p8.picker.refused-test';
      final flow = await open(
        scope,
        (_) async => 'synthetic-id-token',
        exchange: (_, _) async => throw const AuthException('Nonces mismatch'),
      );
      try {
        await flow.start();
        expect(flow.outcome, 'callback_failed_local_data_preserved');
        expect(browsers, 0);
        expect(flow.pending, isFalse);
        expect(await vault.readAll(), isEmpty);
        // The guard is released, so trying again is allowed.
        await flow.start();
      } finally {
        await flow.close();
      }
    });

    test('another Google account than the profile’s isn’t kept', () async {
      const scope = 'salapiya.p8.picker.owner-test';
      final flow = await open(scope, (_) async => 'synthetic-id-token');
      try {
        await flow.start(expectedOwner: 'bound-owner');
        expect(flow.outcome, 'wrong_account_local_data_preserved');
        expect(await vault.read(key: '$scope.session'), isNull);
        expect(browsers, 0);
      } finally {
        await flow.close();
      }
    });

    test('a sign-in without a Google identity isn’t kept', () async {
      const scope = 'salapiya.p8.picker.identity-test';
      final flow = await open(
        scope,
        (_) async => 'synthetic-id-token',
        exchange: (_, _) async => session('owner-1', provider: 'email'),
      );
      try {
        await flow.start();
        expect(flow.outcome, 'callback_failed_local_data_preserved');
        expect(await vault.read(key: '$scope.session'), isNull);
      } finally {
        await flow.close();
      }
    });
  });

  test('a nonce is new each time, and its hash is the SHA-256 in hex', () {
    final a = newNonce(), b = newNonce();
    expect(a.raw, isNot(b.raw));
    expect(a.raw.length, greaterThanOrEqualTo(43));
    expect(a.hashed, matches(RegExp(r'^[0-9a-f]{64}$')));
    expect(a.hashed, sha256.convert(utf8.encode(a.raw)).toString());
  });
}

/// A session as the service would answer, with nothing real in it.
Session session(String owner, {String provider = 'google'}) {
  String part(Map<String, Object> json) =>
      base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  return Session(
    accessToken:
        '${part({'alg': 'none'})}.'
        '${part({'sub': owner, 'exp': 4102444800})}.synthetic',
    tokenType: 'bearer',
    user: User(
      id: owner,
      appMetadata: const {},
      userMetadata: const {},
      aud: 'authenticated',
      createdAt: '2026-11-15T00:00:00Z',
      identities: [
        UserIdentity(
          id: 'synthetic-identity',
          userId: owner,
          identityData: const {},
          identityId: 'synthetic-identity-id',
          provider: provider,
          createdAt: '2026-11-15T00:00:00Z',
          lastSignInAt: '2026-11-15T00:00:00Z',
        ),
      ],
    ),
  );
}
