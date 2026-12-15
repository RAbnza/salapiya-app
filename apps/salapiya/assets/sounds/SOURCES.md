# Where these sounds come from

I made all five for Salapiya with `tool/make_sounds.dart` (11 December 2026). They're synthesized, not recorded, and nothing in them comes from anyone else, so they're under the app's own terms. The script has no randomness: running it again (`dart run tool/make_sounds.dart` from `apps/salapiya`) writes the same files.

All five are soft glass tones in E major: a sine, a quiet octave above it and a faint bell partial, a 4 ms attack and a quick fade. Mono, 16-bit, 44.1 kHz, peaking at about −14 dBFS.

| File | Sound | Length | Size |
| --- | --- | --- | --- |
| `success.wav` | Two quick notes going up, E5 then B5 | 220 ms | 19 KB |
| `error.wav` | Two low muted notes stepping down, B3 then G♯3 | 240 ms | 21 KB |
| `soft_down.wav` | One low muted note, E4, dipping 4% | 180 ms | 16 KB |
| `paid_off.wav` | E5, G♯5, B5, E6 rising, then a shimmer that fades | 1.2 s | 104 KB |
| `chime.wav` | A two-note bell, B5 then E6 | 300 ms | 26 KB |

`Cue` in `lib/design_system/cue.dart` is the only code in the app that plays them. Since 0.9 a copy of `chime.wav` is also `android/app/src/main/res/raw/chime.wav`, the reminder channel's sound, because Android plays a channel's sound from there; keep the two the same. pubspec lists each file, so this note isn't bundled with the app.
