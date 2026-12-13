import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:isolate';
import 'dart:math';

import 'package:cryptography/dart.dart';
import 'package:cryptography/cryptography.dart' show SecretKey;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

/// App lock (0.9, rule R10): an optional 6-digit PIN per profile on this
/// device, with fingerprint or Windows Hello. Access control only: the
/// database keeps its own key in the OS store (ARCHITECTURE §11).
///
/// What's kept, in secure storage under the profile and nowhere else (not
/// the database, a backup or sync): the salt, the iteration count, the
/// PBKDF2 hash, the wrong-try count and its wait, Lock after and whether
/// fingerprint or Windows Hello is on. Never the PIN.

/// One profile's lock as stored.
@immutable
class LockRecord {
  const LockRecord({
    required this.salt,
    required this.iterations,
    required this.hash,
    this.fails = 0,
    this.waitUntil,
    this.waitSeconds = 0,
    this.after = AppLock.defaultAfter,
    this.biometrics = false,
  });
  final Uint8List salt, hash;
  final int iterations, fails, waitSeconds;
  final DateTime? waitUntil;
  final Duration after;
  final bool biometrics;

  LockRecord copyWith({
    int? fails,
    DateTime? waitUntil,
    bool clearWait = false,
    int? waitSeconds,
    Duration? after,
    bool? biometrics,
  }) => LockRecord(
    salt: salt,
    iterations: iterations,
    hash: hash,
    fails: fails ?? this.fails,
    waitUntil: clearWait ? null : waitUntil ?? this.waitUntil,
    waitSeconds: clearWait ? 0 : waitSeconds ?? this.waitSeconds,
    after: after ?? this.after,
    biometrics: biometrics ?? this.biometrics,
  );

  String encode() => jsonEncode({
    'v': 1,
    'salt': base64Encode(salt),
    'iterations': iterations,
    'hash': base64Encode(hash),
    'fails': fails,
    'waitUntil': waitUntil?.toUtc().toIso8601String(),
    'waitSeconds': waitSeconds,
    'after': after.inSeconds,
    'biometrics': biometrics,
  });

  /// Null for anything this build can't read.
  static LockRecord? decode(String? raw) {
    if (raw == null) return null;
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      if (m['v'] != 1) return null;
      final salt = base64Decode(m['salt'] as String);
      final hash = base64Decode(m['hash'] as String);
      final iterations = m['iterations'] as int;
      if (salt.length != AppLock.saltBytes ||
          hash.length != AppLock.hashBytes ||
          iterations < AppLock.minIterations) {
        return null;
      }
      final after = Duration(seconds: m['after'] as int? ?? 60);
      return LockRecord(
        salt: salt,
        iterations: iterations,
        hash: hash,
        fails: m['fails'] as int? ?? 0,
        waitUntil: switch (m['waitUntil']) {
          final String at => DateTime.parse(at),
          _ => null,
        },
        waitSeconds: m['waitSeconds'] as int? ?? 0,
        after: AppLock.afterChoices.contains(after)
            ? after
            : AppLock.defaultAfter,
        biometrics: m['biometrics'] == true,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Where a profile's lock is kept.
abstract interface class LockVault {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// The OS store: Android Keystore, Windows Credential Manager.
class OsLockVault implements LockVault {
  const OsLockVault();
  static const _storage = FlutterSecureStorage();
  @override
  Future<String?> read(String key) => _storage.read(key: key);
  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);
  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// In memory: tests, and the demo build until it closes.
class MemoryLockVault implements LockVault {
  final Map<String, String> values = {};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
  @override
  Future<void> delete(String key) async => values.remove(key);
}

/// PBKDF2-HMAC-SHA256, 32 bytes.
abstract interface class PinHasher {
  Future<Uint8List> derive(String pin, Uint8List salt, int iterations);
}

/// The `cryptography` package's own PBKDF2, in pure Dart. Correct but slow
/// (about 3 s for 200,000 iterations on a PC), so it's the reference the
/// tests check against and the fallback where the OS one is missing.
class DartPinHasher implements PinHasher {
  const DartPinHasher();
  @override
  Future<Uint8List> derive(String pin, Uint8List salt, int iterations) =>
      Isolate.run(() async {
        final key = await DartPbkdf2(
          macAlgorithm: DartHmac.sha256(),
          iterations: iterations,
          bits: AppLock.hashBytes * 8,
        ).deriveKey(secretKey: SecretKey(utf8.encode(pin)), nonce: salt);
        return Uint8List.fromList(await key.extractBytes());
      });
}

/// The OS's own PBKDF2, off the UI thread: Android's
/// `PBKDF2WithHmacSHA256` (MainActivity) and Windows'
/// `BCryptDeriveKeyPBKDF2` (the runner), through `salapiya/lock`.
class OsPinHasher implements PinHasher {
  const OsPinHasher();
  @override
  Future<Uint8List> derive(String pin, Uint8List salt, int iterations) async {
    try {
      final hash = await AppLock.channel.invokeMethod<Uint8List>('pbkdf2', {
        'pin': pin,
        'salt': salt,
        'iterations': iterations,
      });
      if (hash != null && hash.length == AppLock.hashBytes) return hash;
    } on MissingPluginException {
      // An older runner, or a platform without it.
    } on PlatformException {
      // The same answer, slower.
    }
    return const DartPinHasher().derive(pin, salt, iterations);
  }
}

enum BiometricKind {
  fingerprint('fingerprint', 'Fingerprint', 'your fingerprint'),
  windowsHello('Windows Hello', 'Windows Hello', 'Windows Hello');

  const BiometricKind(this.name, this.title, this.yours);

  /// After "with" ("Unlock with fingerprint"), and on its own.
  final String name, title;

  /// As what I use ("or use your fingerprint").
  final String yours;
}

/// Fingerprint (Android) or Windows Hello.
abstract interface class LockBiometrics {
  /// What this device can use, or null.
  Future<BiometricKind?> available();

  /// True when it's me.
  Future<bool> check();
}

class OsBiometrics implements LockBiometrics {
  OsBiometrics();
  final _auth = LocalAuthentication();

  @override
  Future<BiometricKind?> available() async {
    if (kIsWeb) return null;
    try {
      if (!await _auth.isDeviceSupported()) return null;
      if (Platform.isWindows) return BiometricKind.windowsHello;
      if (Platform.isAndroid) {
        final enrolled = await _auth.getAvailableBiometrics();
        return enrolled.isEmpty ? null : BiometricKind.fingerprint;
      }
    } catch (_) {
      // No hardware, or the plugin isn't there: offered nowhere.
    }
    return null;
  }

  @override
  Future<bool> check() async {
    try {
      return await _auth.authenticate(
        localizedReason: 'Unlock Salapiya',
        // Android: the phone's own PIN doesn't open Salapiya. Windows Hello
        // can't choose; it offers what Windows has set up.
        biometricOnly: !kIsWeb && Platform.isAndroid,
      );
    } catch (_) {
      return false;
    }
  }
}

/// Hides the app-switcher preview on Android while the lock is on.
abstract interface class LockPrivacy {
  Future<void> set(bool on);
}

class OsLockPrivacy implements LockPrivacy {
  const OsLockPrivacy();
  @override
  Future<void> set(bool on) async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await AppLock.channel.invokeMethod<void>('privacy', on);
    } catch (_) {
      // An older build: the preview stays as before.
    }
  }
}

/// What a PIN try came to.
@immutable
class PinOutcome {
  const PinOutcome._(
    this.right, {
    this.triesLeft = 0,
    this.wait = Duration.zero,
    this.checked = true,
  });
  static const accepted = PinOutcome._(true);
  const PinOutcome.wrong({required int triesLeft, required Duration wait})
    : this._(false, triesLeft: triesLeft, wait: wait);

  /// Still waiting from earlier tries: nothing was checked.
  const PinOutcome.waiting(Duration wait)
    : this._(false, wait: wait, checked: false);
  final bool right;

  /// False when a wait meant the PIN wasn't looked at.
  final bool checked;

  /// Wrong tries left before a wait.
  final int triesLeft;

  /// The wait now running, if any.
  final Duration wait;
}

/// The open profile's lock: whether it's on, whether it's locked, and every
/// way in. One for the app ([instance]), so the Windows title bar outside
/// the navigator can read it.
class AppLock extends ChangeNotifier with WidgetsBindingObserver {
  AppLock({
    LockVault? vault,
    PinHasher? hasher,
    LockBiometrics? biometrics,
    LockPrivacy? privacy,
    DateTime Function()? clock,
    this.iterations,
  }) : vault = vault ?? (_underTest ? MemoryLockVault() : const OsLockVault()),
       hasher = hasher ?? const OsPinHasher(),
       biometrics = biometrics ?? OsBiometrics(),
       privacy = privacy ?? const OsLockPrivacy(),
       clock = clock ?? DateTime.now;

  static AppLock instance = AppLock();

  /// `flutter test` has no OS store to answer: the lock is kept in memory,
  /// as the shortcuts and the updater don't listen there either.
  static final _underTest =
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');
  static const channel = MethodChannel('salapiya/lock');

  final LockVault vault;
  final PinHasher hasher;
  final LockBiometrics biometrics;
  final LockPrivacy privacy;
  final DateTime Function() clock;

  /// A fixed count (tests); null measures this device when a PIN is set.
  final int? iterations;

  static const pinLength = 6, saltBytes = 16, hashBytes = 32;
  static const minIterations = 200000, maxIterations = 2000000;

  /// About half a second on this device, measured on a probe this size.
  static const _probe = 100000, _targetMs = 500;
  static const triesBeforeWait = 5;
  static const firstWait = Duration(seconds: 30),
      longestWait = Duration(hours: 1);
  static const defaultAfter = Duration(minutes: 1);
  static const afterChoices = [
    Duration.zero,
    Duration(minutes: 1),
    Duration(minutes: 5),
    Duration(minutes: 15),
  ];

  /// A trip the app makes itself (a file picker, Google's account list, the
  /// browser sign-in, a file opened in another app) locks only after this,
  /// or after Lock after if that's longer.
  static const tripGrace = Duration(minutes: 5);

  /// How soon after [leaving] the app has to go for it to count as a trip.
  static const tripArm = Duration(minutes: 1);

  static String keyOf(String profile) => 'salapiya.applock.v1.$profile';

  /// The wait after [fails] wrong tries: none before the fifth, then 30
  /// seconds, doubling each try after that, up to an hour.
  static Duration waitFor(int fails) {
    if (fails < triesBeforeWait) return Duration.zero;
    final step = min(fails - triesBeforeWait, 7);
    return Duration(
      seconds: min(firstWait.inSeconds << step, longestWait.inSeconds),
    );
  }

  String? _profile;
  LockRecord? _record;
  bool _locked = false, _ready = false, _checking = false, _observing = false;

  String? get profile => _profile;
  bool get ready => _ready;
  bool get enabled => _record != null;
  bool get locked => _locked;

  /// A PIN is being checked or set.
  bool get checking => _checking;
  Duration get after => _record?.after ?? defaultAfter;
  bool get biometricsOn => _record?.biometrics ?? false;
  int get fails => _record?.fails ?? 0;

  @visibleForTesting
  LockRecord? get record => _record;

  BiometricKind? _kind;

  /// Fingerprint or Windows Hello, when this device has it set up.
  BiometricKind? get kind => _kind;

  /// Asks the device again (Settings › Security shows it, and the lock
  /// screen opens with it).
  Future<BiometricKind?> refreshKind() async {
    final found = await biometrics.available();
    if (found != _kind) {
      _kind = found;
      notifyListeners();
    }
    return found;
  }

  /// Forgot PIN let me in: choose a new PIN next (the old one is kept if I
  /// leave that).
  bool newPinWanted = false;

  /// Reads [profile]'s lock. On, it starts locked: every launch locks.
  Future<void> open(String profile) async {
    if (_profile == profile && _ready) return;
    _profile = profile;
    _ready = false;
    LockRecord? found;
    try {
      found = LockRecord.decode(await vault.read(keyOf(profile)));
    } catch (_) {
      found = null;
    }
    if (_profile != profile) return;
    _record = found;
    _locked = found != null;
    _ready = true;
    _away = null;
    _observe();
    unawaited(privacy.set(enabled));
    notifyListeners();
    if (enabled) unawaited(refreshKind());
  }

  /// The demo's profile: kept in memory, read at once.
  void openDemo(String profile) {
    if (_profile == profile && _ready) return;
    _profile = profile;
    _record = null;
    _locked = false;
    _ready = true;
    _observe();
  }

  /// The profile closed (removed, or the app is going).
  void close() {
    _profile = null;
    _record = null;
    _locked = false;
    _ready = false;
    _away = null;
    _covered = false;
    _waiting.clear();
    unawaited(privacy.set(false));
    notifyListeners();
  }

  /// Removing a profile takes its lock with it.
  Future<void> forget(String profile) async {
    await vault.delete(keyOf(profile));
    if (_profile == profile) close();
  }

  void _observe() {
    if (_observing) return;
    try {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    } catch (_) {
      // No binding (pure tests): they call didChangeAppLifecycleState.
    }
  }

  @override
  void dispose() {
    if (_observing) WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // When it locks ----------------------------------------------------------

  DateTime? _away;
  bool _awayIsTrip = false;
  DateTime? _tripAt;
  int _outside = 0;

  /// Away starts when the app is hidden or paused (Android: home, Recents,
  /// the screen off; Windows: minimized), never at `inactive` alone (the
  /// shade, Windows losing focus, the fingerprint or Hello prompt).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!enabled) return;
    switch (state) {
      case AppLifecycleState.hidden || AppLifecycleState.paused:
        if (_away != null) return;
        final now = clock();
        _away = now;
        _awayIsTrip =
            _outside > 0 ||
            (_tripAt != null && now.difference(_tripAt!) < tripArm);
        _tripAt = null;
        if (!_awayIsTrip && after == Duration.zero) _lock(away: true);
      case AppLifecycleState.resumed:
        final since = _away;
        if (since == null) return;
        _away = null;
        final gone = clock().difference(since);
        final limit = _awayIsTrip && after < tripGrace ? tripGrace : after;
        // A clock set back while away locks too.
        if (gone.isNegative || gone >= limit) _lock(away: true);
      case AppLifecycleState.inactive || AppLifecycleState.detached:
        break;
    }
  }

  /// The app is about to send me somewhere itself (the browser sign-in):
  /// leaving within [tripArm] counts as a trip.
  void leaving() => _tripAt = clock();

  /// Runs [go], which sends me to another app and back (a file picker,
  /// Google's account list, a file opened elsewhere), as a trip.
  Future<T> outside<T>(Future<T> Function() go) async {
    _outside++;
    try {
      return await go();
    } finally {
      _outside--;
    }
  }

  /// [AppLock.instance]'s [outside], for the call sites.
  static Future<T> trip<T>(Future<T> Function() go) => instance.outside(go);

  /// Lock now (the profile menu, Settings › Security).
  void lockNow() {
    if (enabled && !_locked) _lock();
  }

  /// Locked by time away, not Lock now: the lock screen is already there
  /// when I come back, with no fade over the page.
  bool get lockedAway => _lockedAway;
  bool _lockedAway = false;

  void _lock({bool away = false}) {
    _locked = true;
    _lockedAway = away;
    notifyListeners();
  }

  // While locked -----------------------------------------------------------

  final List<VoidCallback> _waiting = [];

  /// The lock screen is still over the app (fading out after unlocking):
  /// what was held waits until it's gone, so a page it opens is on top.
  bool _covered = false;

  /// The lock screen's route came ([on]) or went; gone, what was held runs.
  void covered(bool on, {bool release = true}) {
    _covered = on;
    if (!on && release && !_locked) _release();
  }

  /// Runs [then] now, or once unlocked: a shortcut, an invite link, a
  /// reminder tap or a sign-in link that arrived while locked.
  void whenUnlocked(VoidCallback then) {
    if (_locked || _covered) {
      _waiting.add(then);
    } else {
      then();
    }
  }

  /// Forgot PIN's own Google sign-in: its link is let through while locked.
  bool forgotSignIn = false;

  /// For the sign-in link: held while locked unless it's Forgot PIN's.
  void holdSignIn(VoidCallback then) =>
      forgotSignIn ? then() : whenUnlocked(then);

  void _unlock() {
    forgotSignIn = false;
    if (!_locked) return;
    _locked = false;
    notifyListeners();
    if (!_covered) _release();
  }

  void _release() {
    final waiting = [..._waiting];
    _waiting.clear();
    for (final then in waiting) {
      then();
    }
  }

  // Ways in ----------------------------------------------------------------

  /// How long until the PIN can be tried again. A clock set back can't
  /// stretch it past the wait it started with.
  Duration waitLeft() {
    final r = _record;
    final until = r?.waitUntil;
    if (r == null || until == null) return Duration.zero;
    final now = clock();
    var left = until.difference(now);
    final full = Duration(seconds: r.waitSeconds);
    if (left > full) {
      left = full;
      _record = r.copyWith(waitUntil: now.add(full));
      unawaited(_write());
    }
    return left.isNegative ? Duration.zero : left;
  }

  /// Checks [pin]; right unlocks and clears the count. During a wait
  /// nothing is checked. Also used unlocked, to turn the lock off or change
  /// the PIN.
  Future<PinOutcome> tryPin(String pin) async {
    final r = _record;
    if (r == null) return PinOutcome.accepted;
    final wait = waitLeft();
    if (wait > Duration.zero) return PinOutcome.waiting(wait);
    _checking = true;
    notifyListeners();
    try {
      final hash = await hasher.derive(pin, r.salt, r.iterations);
      if (_same(hash, r.hash)) {
        await _clearFails();
        _unlock();
        return PinOutcome.accepted;
      }
      final fails = r.fails + 1;
      final next = waitFor(fails);
      _record = (_record ?? r).copyWith(
        fails: fails,
        waitUntil: next > Duration.zero ? clock().add(next) : null,
        clearWait: next == Duration.zero,
        waitSeconds: next.inSeconds,
      );
      await _write();
      return PinOutcome.wrong(
        triesLeft: max(0, triesBeforeWait - fails),
        wait: next,
      );
    } finally {
      _checking = false;
      notifyListeners();
    }
  }

  /// Fingerprint or Windows Hello, when it's on. Works during a PIN wait.
  Future<bool> tryBiometrics() async {
    if (!biometricsOn) return false;
    if (!await biometrics.check()) return false;
    await _clearFails();
    _unlock();
    return true;
  }

  /// Forgot PIN on a connected profile: a fresh Google sign-in with the
  /// profile's own account let me in.
  Future<void> unlockedBySignIn() async {
    await _clearFails();
    _unlock();
  }

  Future<void> _clearFails() async {
    final r = _record;
    if (r == null || (r.fails == 0 && r.waitUntil == null)) return;
    _record = r.copyWith(fails: 0, clearWait: true);
    await _write();
  }

  // Settings › Security ----------------------------------------------------

  /// Sets a new PIN (turning the lock on, or Change PIN). Lock after and
  /// fingerprint stay as they were.
  Future<void> setPin(String pin) async {
    final profile = _profile;
    if (profile == null) throw StateError('No profile is open.');
    if (!RegExp(r'^\d{6}$').hasMatch(pin)) {
      throw ArgumentError('A PIN is 6 digits.');
    }
    _checking = true;
    notifyListeners();
    try {
      final salt = _randomBytes(saltBytes);
      final count = iterations ?? await _measure();
      final hash = await hasher.derive(pin, salt, count);
      final old = _record;
      final turningOn = old == null;
      _record = LockRecord(
        salt: salt,
        iterations: count,
        hash: hash,
        after: old?.after ?? defaultAfter,
        biometrics: old?.biometrics ?? false,
      );
      await _write();
      if (turningOn) unawaited(privacy.set(true));
    } finally {
      _checking = false;
      notifyListeners();
    }
  }

  Future<void> setAfter(Duration after) async {
    final r = _record;
    if (r == null || !afterChoices.contains(after)) return;
    _record = r.copyWith(after: after);
    await _write();
    notifyListeners();
  }

  /// Turning it on asks for one fingerprint or Windows Hello check first.
  Future<bool> setBiometrics(bool on) async {
    final r = _record;
    if (r == null) return false;
    if (on && !await biometrics.check()) return false;
    _record = (_record ?? r).copyWith(biometrics: on);
    await _write();
    notifyListeners();
    return true;
  }

  /// Turns the lock off on this device; its record goes.
  Future<void> turnOff() async {
    final profile = _profile;
    if (profile == null) return;
    await vault.delete(keyOf(profile));
    _record = null;
    _unlock();
    unawaited(privacy.set(false));
    notifyListeners();
  }

  Future<void> _write() async {
    final profile = _profile, r = _record;
    if (profile == null || r == null) return;
    await vault.write(keyOf(profile), r.encode());
  }

  /// About half a second on this device, at least [minIterations].
  Future<int> _measure() async {
    final watch = Stopwatch()..start();
    await hasher.derive('000000', _randomBytes(saltBytes), _probe);
    final ms = max(1, watch.elapsedMilliseconds);
    final count = (_probe * _targetMs / ms).round();
    return (count.clamp(minIterations, maxIterations) / 10000).round() * 10000;
  }

  static Uint8List _randomBytes(int n) {
    final random = Random.secure();
    return Uint8List.fromList([
      for (var i = 0; i < n; i++) random.nextInt(256),
    ]);
  }

  /// Compares every byte, whatever differs first.
  static bool _same(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}
