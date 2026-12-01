import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

/// Opens Google's account list over the app and hands back a Google ID token
/// made for [hashedNonce]. Android only: Windows has no such list.
typedef GooglePicker = Future<String> Function(String hashedNonce);

/// The list was closed without choosing. Sign-in stops.
class PickerCancelled implements Exception {
  const PickerCancelled();
}

/// The list couldn't open or answer, so the browser takes over.
class PickerUnavailable implements Exception {
  const PickerUnavailable();
}

/// One sign-in's nonce. Google gets [hashed] and puts it in the ID token; the
/// service gets [raw] and hashes it the same way. Neither is ever stored.
({String raw, String hashed}) newNonce([Random? random]) {
  final source = random ?? Random.secure();
  final raw = base64Url
      .encode(List<int>.generate(32, (_) => source.nextInt(256)))
      .replaceAll('=', '');
  return (raw: raw, hashed: sha256.convert(utf8.encode(raw)).toString());
}

const _channel = MethodChannel('salapiya/google_picker');

/// Credential Manager's Sign in with Google, through `MainActivity`.
/// [webClientId] is the web OAuth client the service checks tokens against.
GooglePicker androidGooglePicker(String webClientId) => (hashedNonce) async {
  try {
    final token = await _channel.invokeMethod<String>('pick', {
      'serverClientId': webClientId,
      'hashedNonce': hashedNonce,
    });
    if (token == null || token.isEmpty) throw const PickerUnavailable();
    return token;
  } on PlatformException catch (e) {
    throw e.code == 'cancelled'
        ? const PickerCancelled()
        : const PickerUnavailable();
  } on MissingPluginException {
    throw const PickerUnavailable();
  }
};
