import 'dart:async';
import 'dart:io' show Platform;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'theme.dart';

/// The five sounds (DESIGN_SYSTEM Sound and haptics), in `assets/sounds/`.
enum CueSound {
  success('success'),
  error('error'),
  softDown('soft_down'),
  paidOff('paid_off'),
  chime('chime');

  const CueSound(this.file);
  final String file;
  String get asset => 'sounds/$file.wav';
}

/// The Android haptics a cue can give. Windows has none.
enum CueHaptic { success, error, light, heavy, selection }

/// Where cues go: the speaker and the vibration motor, or a test's record.
abstract class CueOutput {
  Future<void> play(CueSound sound);
  Future<void> haptic(CueHaptic haptic);
}

/// The one API for feedback (0.9 plan §10). Screens never play a sound or
/// a haptic themselves; they call these, which pick the matching sound and
/// haptic and respect Settings › Appearance › Sounds and Vibration. A
/// change to the sound set then touches this file only.
///
/// A sound starts on its motion's key frame (the tick landing, the row
/// leaving), so a pattern calls its cue then, not on the tap.
abstract final class Cue {
  /// Replaced in tests with a recording output.
  static CueOutput output = SystemCueOutput();

  /// A saved record: the success tick lands.
  static void saved(BuildContext context) =>
      _cue(context, CueSound.success, const [CueHaptic.success]);

  /// A refused save: the field shakes.
  static void error(BuildContext context) =>
      _cue(context, CueSound.error, const [CueHaptic.error]);

  /// Reversed or deleted: a reversal saves, or a row is deleted.
  static void softDown(BuildContext context) =>
      _cue(context, CueSound.softDown, const [CueHaptic.light]);

  /// A debt paid off: the moment's tick lands. Heavy, then success.
  static void paidOff(BuildContext context) => _cue(
    context,
    CueSound.paidOff,
    const [CueHaptic.heavy, CueHaptic.success],
  );

  /// A notification shown in the app (Notifications, milestone 9).
  static void chime(BuildContext context) =>
      _cue(context, CueSound.chime, const []);

  /// A toggle, a segmented choice or a tab changed: the selection tick, no
  /// sound (no sound on presses or navigation).
  static void selection(BuildContext context) =>
      _cue(context, null, const [CueHaptic.selection]);

  static void _cue(
    BuildContext context,
    CueSound? sound,
    List<CueHaptic> haptics,
  ) {
    final preferences = CraftPreferences.peek(context);
    final android = Theme.of(context).platform == TargetPlatform.android;
    final out = output;
    if (sound != null && (preferences?.sounds ?? true)) {
      unawaited(_safely(() => out.play(sound)));
    }
    if (android && (preferences?.vibration ?? true) && haptics.isNotEmpty) {
      unawaited(
        _safely(() async {
          for (final (i, h) in haptics.indexed) {
            if (i > 0) await Future<void>.delayed(Motion.short);
            await out.haptic(h);
          }
        }),
      );
    }
  }

  /// Loads the sounds ahead of the first cue, so it isn't late.
  static void warmUp() {
    final out = output;
    if (out is SystemCueOutput) unawaited(_safely(out.warmUp));
  }

  /// A cue never breaks what it accompanies: with no audio device, or no
  /// Media Foundation on Windows, it's silent.
  static Future<void> _safely(Future<void> Function() run) async {
    try {
      await run();
    } catch (_) {}
  }
}

/// The real output: one player per sound, made on first use, and
/// `HapticFeedback`. Under `flutter test` it plays nothing.
class SystemCueOutput implements CueOutput {
  SystemCueOutput({bool? silent})
    : silent =
          silent ??
          (kIsWeb || Platform.environment.containsKey('FLUTTER_TEST'));

  /// No sound at all: tests, where there's no audio plugin.
  final bool silent;

  static const _channel = MethodChannel('salapiya/sound');
  final _players = <CueSound, Future<AudioPlayer>>{};
  int? _sdk;

  bool get _android => !kIsWeb && Platform.isAndroid;

  Future<AudioPlayer> _player(CueSound sound) =>
      _players.putIfAbsent(sound, () async {
        final player = AudioPlayer(playerId: 'cue-${sound.file}');
        if (_android) {
          // A sound effect: muted with the phone's system sounds, and it
          // never pauses music the way media would.
          await player.setAudioContext(
            AudioContext(
              android: const AudioContextAndroid(
                contentType: AndroidContentType.sonification,
                usageType: AndroidUsageType.assistanceSonification,
                audioFocus: AndroidAudioFocus.none,
              ),
            ),
          );
          await player.setPlayerMode(PlayerMode.lowLatency);
        }
        await player.setReleaseMode(ReleaseMode.stop);
        await player.setSource(AssetSource(sound.asset));
        return player;
      });

  Future<void> warmUp() async {
    if (silent) return;
    for (final sound in CueSound.values) {
      await _player(sound);
    }
  }

  /// The phone is on silent or vibrate, or Do Not Disturb is on.
  Future<bool> _quiet() async {
    if (!_android) return false;
    try {
      return await _channel.invokeMethod<bool>('quiet') ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<void> play(CueSound sound) async {
    if (silent || await _quiet()) return;
    final player = await _player(sound);
    await player.stop();
    await player.resume();
  }

  @override
  Future<void> haptic(CueHaptic haptic) async {
    // Flutter's success and error haptics need Android 11 (API 30); before
    // it, a light tap stands in.
    _sdk ??= await _channel.invokeMethod<int>('sdk').catchError((_) => 30);
    final modern = (_sdk ?? 30) >= 30;
    await switch (haptic) {
      CueHaptic.success when modern => HapticFeedback.successNotification(),
      CueHaptic.error when modern => HapticFeedback.errorNotification(),
      CueHaptic.success || CueHaptic.error => HapticFeedback.lightImpact(),
      CueHaptic.light => HapticFeedback.lightImpact(),
      CueHaptic.heavy => HapticFeedback.heavyImpact(),
      CueHaptic.selection => HapticFeedback.selectionClick(),
    };
  }
}
