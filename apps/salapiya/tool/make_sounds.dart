// Makes Salapiya's five sounds (0.9 plan §10, DESIGN_SYSTEM Sound and
// haptics): soft glass tones in E major, mono 16-bit 44.1 kHz WAV, written
// to assets/sounds/. Nothing random, so the same script always makes the
// same files. Run from apps/salapiya:
//
//   dart run tool/make_sounds.dart
//
// assets/sounds/SOURCES.md describes each sound; change both together.

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

const rate = 44100;

/// The loudest sample, as a share of full scale: about −14 dBFS, quiet
/// beside the phone's own sounds.
const peak = .2;

// E major, by octave.
const e3 = 164.81, gs3 = 207.65, b3 = 246.94;
const e4 = 329.63;
const e5 = 659.26, gs5 = 830.61, b5 = 987.77;
const e6 = 1318.51, b6 = 1975.53;

/// One struck note: a sine with a soft octave and a faint bell partial, a
/// 4 ms attack and an exponential decay of [tau] seconds. [glide] bends the
/// pitch by that share over the note (−.04 dips 4%). [bright] scales the
/// upper partials: 1 is glass, lower is muted.
class Note {
  const Note(
    this.at,
    this.hz, {
    this.tau = .08,
    this.gain = 1,
    this.glide = 0,
    this.bright = 1,
    this.shimmer = false,
  });
  final double at, hz, tau, gain, glide, bright;

  /// A slow 6 Hz sway in loudness, for the paid-off tail.
  final bool shimmer;

  double sample(double t, double length) {
    final local = t - at;
    if (local < 0) return 0;
    final attack = math.min(1.0, local / .004);
    final decay = math.exp(-local / tau);
    final bend = 1 + glide * (local / length).clamp(0.0, 1.0);
    final phase = 2 * math.pi * hz * bend * local;
    final tone =
        math.sin(phase) +
        .25 * bright * math.sin(2 * phase) +
        .06 * bright * math.sin(2.76 * phase);
    final sway = shimmer ? .75 + .25 * math.sin(2 * math.pi * 6 * local) : 1;
    return gain * attack * decay * sway * tone;
  }
}

final sounds = <String, (double, List<Note>)>{
  // Two quick notes going up: E5 then B5.
  'success': (
    .22,
    const [
      Note(0, e5, tau: .07),
      Note(.07, b5, tau: .07),
    ],
  ),
  // Two low notes stepping down, muted: B3 then G♯3. Not a buzzer.
  'error': (
    .24,
    const [
      Note(0, b3, tau: .06, bright: .3),
      Note(.09, gs3, tau: .07, bright: .3),
    ],
  ),
  // One low muted note that dips a little: E4, 4% down.
  'soft_down': (.18, const [Note(0, e4, tau: .05, glide: -.04, bright: .4)]),
  // Four notes rising, E5 G♯5 B5 E6, then a shimmer that fades.
  'paid_off': (
    1.2,
    const [
      Note(0, e5, tau: .25),
      Note(.09, gs5, tau: .25),
      Note(.18, b5, tau: .25),
      Note(.27, e6, tau: .35),
      Note(.27, b6, tau: .4, gain: .25, shimmer: true),
      Note(.27, e3, tau: .3, gain: .3, bright: .2),
    ],
  ),
  // A two-note bell, high and clear: B5 then E6.
  'chime': (
    .3,
    const [
      Note(0, b5, tau: .09),
      Note(.1, e6, tau: .09),
    ],
  ),
};

void main() {
  final dir = Directory('assets/sounds')..createSync(recursive: true);
  for (final MapEntry(key: name, value: (length, notes)) in sounds.entries) {
    final count = (length * rate).round();
    final raw = List<double>.generate(count, (i) {
      final t = i / rate;
      return notes.fold(0.0, (sum, n) => sum + n.sample(t, length));
    });
    // 10 ms fade at the end, so nothing clicks.
    final fade = (.01 * rate).round();
    for (var i = 0; i < fade; i++) {
      raw[count - 1 - i] *= i / fade;
    }
    final top = raw.fold(0.0, (m, v) => math.max(m, v.abs()));
    final pcm = Int16List(count);
    for (var i = 0; i < count; i++) {
      pcm[i] = (raw[i] / top * peak * 32767).round();
    }
    final file = File('${dir.path}/$name.wav')..writeAsBytesSync(wav(pcm));
    stdout.writeln('${file.path}  ${file.lengthSync()} bytes');
  }
}

/// A mono 16-bit PCM WAV file.
Uint8List wav(Int16List pcm) {
  final data = pcm.lengthInBytes;
  final b = ByteData(44 + data);
  void text(int at, String s) {
    for (var i = 0; i < s.length; i++) {
      b.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  text(0, 'RIFF');
  b.setUint32(4, 36 + data, Endian.little);
  text(8, 'WAVE');
  text(12, 'fmt ');
  b.setUint32(16, 16, Endian.little);
  b.setUint16(20, 1, Endian.little); // PCM
  b.setUint16(22, 1, Endian.little); // mono
  b.setUint32(24, rate, Endian.little);
  b.setUint32(28, rate * 2, Endian.little);
  b.setUint16(32, 2, Endian.little);
  b.setUint16(34, 16, Endian.little);
  text(36, 'data');
  b.setUint32(40, data, Endian.little);
  for (var i = 0; i < pcm.length; i++) {
    b.setInt16(44 + i * 2, pcm[i], Endian.little);
  }
  return b.buffer.asUint8List();
}
