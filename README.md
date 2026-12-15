# atmos

Melt anything into weather. A norns script for dark, tuned, drifting textures from whatever you play into the audio input. Built for piano and synths, played from a monome grid.

Atmos grew out of [barcode](https://github.com/schollz/barcode) by schollz. It keeps barcode's core: one recording, six voices replaying it at different levels, pans, speeds, directions and loop points, each moved by its own slow LFO. On top of that it adds grid control, tuned intervals, darker tone, clock sync, crow and Just Friends outputs, and WAV bounce.

## requirements

- norns
- audio in (piano, synth, anything)
- monome grid 128 (16x8). Recommended. Everything core also works from norns keys and params.
- optional: crow, Just Friends, a MIDI clock source (e.g. Maschine+)

## install

In maiden: `;install https://github.com/jacbyrn/atmos`

## quick start

1. Press **REC** (grid row 7, key 1) or K3.
2. Play.
3. Press REC again. The six voices start smearing what you played right away.
4. Shape it on the grid.

Recording layers onto what's already in the buffer (overdub is on by default, like barcode). Double tap **CLEAR** to start fresh.

## grid (16x8)

```
      1  2  3  4  5  6  7  8  9 10 11 12 | 13 14 15 16
v1    .  .  .  .  .  .  .  .  .  .  .  . |  -  +  D  M
v2    .  .  .  .  .  .  .  .  .  .  .  . |  -  +  D  M
v3    .  .  .  .  .  .  .  .  .  .  .  . |  -  +  D  M
v4    .  .  .  .  .  .  .  .  .  .  .  . |  -  +  D  M
v5    .  .  .  .  .  .  .  .  .  .  .  . |  -  +  D  M
v6    .  .  .  .  .  .  .  .  .  .  .  . |  -  +  D  M
row7 REC UND CLR  . BfA BfB .  FRZ SCR WND .  BNC  . SYN  . ALT
row8 [------ tone ------]  .  [--- movement ---] [--- wash ---]
```

**Voice rows (1-6)**, one per voice

- **Cols 1-12** show the buffer. The bright key is the playhead (brighter = louder). The dim keys are the current loop.
  - Hold one key and press another: **pin** the loop between them. The loop stops drifting and holds still.
  - Tap one key: **free** the voice. Its loop goes back to drifting, starting from that spot.
  - ALT + tap: pin a tiny one-step loop there, for stutters.
- **13 / 14**: move the voice's interval down / up through the current harmony set.
- **15**: direction. Dim = auto (drifts like barcode), mid = forward, bright = reverse.
- **16**: mute. It glows with the voice's level. ALT + 16 solos that voice, and again unsolos.

**Row 7**

- **1 REC**: one-touch record. Blinks while recording.
- **2 UNDO**: undo the last recording.
- **3 CLEAR**: double tap to clear the current buffer.
- **5 / 6**: buffer A / B. Two separate recordings to flip between.
- **8 FREEZE**: stop all movement where it is.
- **9 SCRAMBLE**: reroll every LFO. Same recording, new take.
- **10 WANDER**: pitch wander depth 0-3. Voices drift through the harmony set.
- **12 BOUNCE**: record norns' output to a WAV. Press again to stop.
- **14 SYNC**: lock movement to the norns clock.
- **16 ALT**: hold for the alt actions above.

**Row 8**: faders

- **1-6 tone**: 250 Hz to fully open. The dark knob.
- **8-12 movement**: how fast everything drifts, 0.25x to 4x.
- **13-16 wash**: reverb send, off to heavy.

## norns controls

- K1 hold: shift
- K2: freeze. K3: record (K3 again stops)
- shift + K2: switch buffer A/B
- shift + K3: undo, then clear
- E1: level (rec level while recording)
- E2: tone. E3: movement
- shift + E1: wash. shift + E2: harmony. shift + E3: key

## harmony

Each voice plays the recording at a speed tuned to an interval in the current set:

- **octaves**: classic barcode (1/8x to 4x)
- **fifths**, **minor**, **minor9** (default), **phrygian**, **sus**, **drone**

**Key** sets the root note. It's used to name bounces and to tune Just Friends. Atmos doesn't detect what you played, so set it to the key you're in.

Tape warp (params) adds a slow wow to every voice, in cents. Tone drift lets each voice's lowpass wander around the tone setting.

## clock sync

With SYNC on, movement follows the norns clock, so textures breathe with your beat, and pinned loops snap to 16th notes. To lock to Maschine+, send MIDI clock from it and set norns PARAMETERS > CLOCK > source to midi.

## crow + just friends

In params > crow + just friends:

- **crow out 1-4**: send voice levels, pans, overall level, tone or voice 1's pitch out as CV. Range and slew are adjustable. Try voice levels into QPAS or Maths.
- **just friends**: when on, JF plays each voice's interval as it moves (over ii), and strikes a chord when a recording finishes. Tuned to **key**.

## bounce

BOUNCE records norns' main output to `audio/atmos/`, named like
`atmos_120bpm_C-minor9_261214-231500.wav`. Ready for a sample pack.

## credits

Core voice engine and LFO design from [barcode](https://github.com/schollz/barcode) by schollz (MIT). Thanks to the softcut docs and [cranes](https://llllllll.co/t/cranes).

## license

MIT
