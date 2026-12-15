import 'dart:async';
import 'dart:convert';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_runtime.dart';
import 'enrollment_proof.dart';
import 'google_picker.dart';

/// Trades a Google ID token and the raw nonce for a session.
typedef GoogleExchange = Future<Session?> Function(
  String idToken,
  String rawNonce,
);

// A single-attempt lifecycle guard around the maintained Supabase PKCE flow.
// Supabase owns OAuth state validation and code exchange. No tokens/URIs in logs.
//
// With a [picker] (Android), Google's account list opens over the app first:
// a new nonce each attempt, its SHA-256 to Google, the raw one to Supabase
// with the ID token. The browser flow is what's left when the list can't open.
class GoogleAuthProof extends ChangeNotifier {
  GoogleAuthProof(
    this.auth,
    this.scope,
    this.vault, {
    DateTime Function()? now,
    this.picker,
    this.exchange,
    this.browser,
    void Function(void Function() then)? hold,
  }) : now = now ?? DateTime.now,
       hold = hold ?? _now;
  static void _now(void Function() then) => then();

  /// Holds a callback link until it may be handled: App lock keeps one that
  /// arrives while locked until unlock (0.9).
  final void Function(void Function() then) hold;
  final DateTime Function() now;

  /// Null on Windows, and in a build without the web client ID.
  final GooglePicker? picker;

  /// Null uses `signInWithIdToken`; tests stand in for the service.
  final GoogleExchange? exchange;

  /// Null uses [connectProofGoogle]; tests stand in for the browser.
  final Future<bool> Function(SupabaseClient client)? browser;
  final Supabase auth;
  final String scope;
  final FlutterSecureStorage vault;
  StreamSubscription<Uri>? _links;
  Map<String, dynamic>? _attempt;

  /// The account list is open for this attempt. Kept in memory only: there's
  /// nothing to carry on with after a restart.
  Object? _choosing;
  bool _handling = false;
  String outcome = 'ready';

  /// A browser attempt is out, waiting for its callback.
  bool get pending => _attempt != null;
  bool get choosing => _choosing != null;
  SupabaseClient get client => auth.client;
  String get verifierSlot => '$scope.pkce.supabase.auth.token-code-verifier';

  Future<void> listen() async {
    await restoreAttempt();
    final links = AppLinks();
    _links = links.uriLinkStream.listen((uri) {
      hold(() => unawaited(handle(uri)));
    });
    final initial = await links.getInitialLink();
    if (initial != null) hold(() => unawaited(handle(initial)));
    notifyListeners();
  }

  Future<void> restoreAttempt() async {
    final saved = await vault.read(key: '$scope.attempt');
    if (saved != null) {
      final attempt = jsonDecode(saved) as Map<String, dynamic>;
      if (now().toUtc().difference(
            DateTime.parse(attempt['started'] as String),
          ) <
          const Duration(minutes: 15)) {
        _attempt = attempt;
        outcome = 'interrupted_attempt_restored';
      } else {
        await cancel();
        outcome = 'expired_attempt_preserved_local_data';
      }
    }
  }

  Future<void> start({String? expectedOwner}) async {
    if (_handling || pending || choosing) {
      throw StateError('Finish or cancel the current attempt');
    }
    final pick = picker;
    if (pick == null) return _startBrowser(expectedOwner);
    final attempt = Object();
    _choosing = attempt;
    outcome = 'choosing_google_account';
    notifyListeners();
    // Locals only: the nonce and the ID token are never stored or logged.
    final nonce = newNonce();
    final String token;
    try {
      token = await pick(nonce.hashed);
    } on PickerCancelled {
      if (identical(_choosing, attempt)) {
        _choosing = null;
        outcome = 'provider_cancelled';
        notifyListeners();
      }
      return;
    } catch (_) {
      // Cancelled here while the list was open: nothing more to do.
      if (!identical(_choosing, attempt)) return;
      _choosing = null;
      return _startBrowser(expectedOwner, fellBack: true);
    }
    if (!identical(_choosing, attempt)) {
      if (!choosing && !pending && !_handling) {
        outcome = 'late_callback_ignored';
        notifyListeners();
      }
      return;
    }
    _choosing = null;
    _handling = true;
    try {
      final session = await (exchange ?? _signInWithToken)(token, nonce.raw);
      if (session == null) throw StateError('Session unavailable');
      await _accept(session, expectedOwner);
    } catch (_) {
      outcome = 'callback_failed_local_data_preserved';
    } finally {
      _handling = false;
      notifyListeners();
    }
  }

  Future<Session?> _signInWithToken(String idToken, String rawNonce) async =>
      (await client.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
        nonce: rawNonce,
      )).session;

  Future<void> _startBrowser(
    String? expectedOwner, {
    bool fellBack = false,
  }) async {
    _attempt = {
      'version': 1,
      'owner': expectedOwner,
      'started': now().toUtc().toIso8601String(),
    };
    await vault.write(key: '$scope.attempt', value: jsonEncode(_attempt));
    outcome = fellBack
        ? 'picker_unavailable_browser_opened'
        : 'waiting_for_google';
    notifyListeners();
    try {
      if (!await (browser ?? connectProofGoogle)(client)) {
        throw StateError('Browser unavailable');
      }
      if (await vault.read(key: verifierSlot) == null) {
        throw StateError('Missing secure verifier');
      }
    } catch (_) {
      await cancel();
      outcome = 'browser_launch_failed';
      notifyListeners();
    }
  }

  Future<void> cancel() async {
    if (_handling) throw StateError('Code exchange in progress');
    _attempt = null;
    _choosing = null;
    await vault.delete(key: '$scope.attempt');
    await vault.delete(key: verifierSlot);
    outcome = 'cancelled_local_data_preserved';
    notifyListeners();
  }

  Future<void> handle(Uri uri) async {
    if (!isProofCallback(uri) || _handling) return;
    if (!pending) {
      outcome = 'late_callback_ignored';
      notifyListeners();
      return;
    }
    if (now().toUtc().difference(
          DateTime.parse(_attempt!['started'] as String),
        ) >=
        const Duration(minutes: 15)) {
      await cancel();
      outcome = 'expired_attempt_preserved_local_data';
      notifyListeners();
      return;
    }
    _handling = true;
    try {
      if (uri.queryParameters.containsKey('error')) {
        outcome = 'provider_cancelled';
        return;
      }
      if (await vault.read(key: verifierSlot) == null) {
        throw StateError('Verifier unavailable');
      }
      final response = await client.auth.getSessionFromUrl(uri);
      await _accept(response.session, _attempt?['owner']);
    } catch (_) {
      outcome = 'callback_failed_local_data_preserved';
    } finally {
      _attempt = null;
      _handling = false;
      await vault.delete(key: '$scope.attempt');
      await vault.delete(key: verifierSlot);
      notifyListeners();
    }
  }

  /// The end of both paths: a Google identity, the account this profile
  /// expects, and the session saved before anyone is told.
  Future<void> _accept(Session session, Object? expected) async {
    final google =
        session.user.identities?.any(
          (identity) => identity.provider == 'google',
        ) ??
        false;
    if (!google) throw StateError('Google identity required');
    if (expected != null && session.user.id != expected) {
      await client.auth.signOut(scope: SignOutScope.local);
      outcome = 'wrong_account_local_data_preserved';
    } else {
      // Await storage rather than relying on the SDK's asynchronous listener.
      await vault.write(
        key: '$scope.session',
        value: jsonEncode(session.toJson()),
      );
      outcome = 'google_code_exchange_verified';
    }
  }

  Future<void> close() async {
    await _links?.cancel();
    await auth.dispose();
    dispose();
  }
}
