# atmos

Melt anything into weather. A norns script for dark, tuned, drifting textures from whatever you play into the audio input. Built for piano and synths, played from a monome grid.

Atmos grew out of [barcode](https://github.com/schollz/barcode) by schollz. It keeps barcode's core: one recording, six voices replaying it at different levels, pans, speeds, directions and loop points, each moved by its own slow LFO. On top of that it adds grid control, tuned intervals, darker tone, clock sync, crow and Just Friends outputs, and WAV bounce.

## requirements

- norns
- audio in (piano, synth, anything)
- monome grid 128 (16x8). Recommended. Everything core also works from norns keys and params.
- optional: crow, Just Friends, a MIDI keyboard (notes for the hub), a MIDI clock source (e.g. Maschine+)

## install

Download the zip, unzip, rename the folder to `atmos`, and drag it into `dust/code/` on norns (Finder > Go > Connect to Server > `smb://norns.local`). Or in maiden: `;install https://github.com/jacbyrn/atmos`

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
row7 REC UND CLR HUB BfA BfB .  FRZ SCR WND .  BNC  . SYN  . ALT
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
- **4 HUB**: flip rows 1-6 to the Hub page (see below). Rows 7-8 stay put.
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

## hub: atmos plays your modular

One REC press captures two things: the audio (smeared by the six voices, as always) and the **notes** you played. Notes come from MIDI (e.g. the MOX8) or, for single lines, from pitch tracking the audio input.

**Phrase smear.** Just Friends and crow each follow one or more smear voices. They play whatever part of the phrase that voice is scanning, at its speed, direction and interval. A voice at -24 plays your phrase two octaves down at a quarter speed; a reversed voice plays it backwards; a pinned loop repeats its slice. The modular becomes extra smear voices, always in step with the audio.

**Weather** blends from the exact phrase (0) toward the key and harmony set (1). Turned up, notes get swapped for chord tones at random, and voices that shift interval strike chord tones of their own.

**Echo** mode doubles what you play live instead, shifted by octave and delayed by beats. **Both** layers echo and smear.

### hub grid page (row 7 key 4)

```
      1   2   3  4  5  6  7  8   9  10 11 12 13 14 15 16
jf    ON MODE [follows v1-v6]    .  [--- octave -3..+3 ---]
crow  ON MODE [follows v1-v6]    .  [--- octave -3..+3 ---]
row3  [------ weather ------]
row4  Q-  16  8   4  .  MIDI PCH .   .  .  .  .  .  .  . OFF
row5
row6  [------- phrase + playheads -------]  .  .  .  IN
row7/8  unchanged
```

- **ON**: destination on/off. **MODE** cycles smear (dim), echo (mid), both (bright).
- **Follows**: toggle any number of voices. JF is polyphonic, so following several voices gives a smeared chord.
- **Octave**: col 13 is unshifted.
- **Q**: quantize notes to off, 1/16, 1/8 or 1/4 of the clock. Great for trap grooves.
- **MIDI / PCH**: where notes come from. **OFF**: all notes off.
- **Row 6** shows where the recorded notes sit in the buffer, with each followed voice's playhead. Key 16 blinks when notes arrive.

### hub params (params > hub)

notes from, midi in port and channel, pitch gate, weather; per destination: on, mode, follows voice 1-6, octave, pitch (voice interval or as played), echo delay; then quantize, dynamics (how much voice level shapes velocity), crow cv outs (3+4 by default, so crow 1+2 stay free for the CV sources above), crow gate level and glide.

When JF is a hub destination, the older "JF plays each voice's interval" behaviour steps aside.

### wiring

- **Notes in:** a USB-MIDI interface on norns, with the MOX8's 5-pin MIDI OUT into it. Set **midi in** to that port.
- **Clock:** Maschine+ 5-pin MIDI OUT into the same interface (its USB port can't talk to norns in standalone). Set PARAMETERS > CLOCK > source to midi.
- **Just Friends:** crow ii to JF. **crow cv:** out 3 = pitch (V/oct), out 4 = gate.
- Matriarch and Muse stay yours to play live.

## bounce

BOUNCE records norns' main output to `audio/atmos/`, named like
`atmos_120bpm_C-minor9_261214-231500.wav`. Ready for a sample pack.

## credits

Core voice engine and LFO design from [barcode](https://github.com/schollz/barcode) by schollz (MIT). Thanks to the softcut docs and [cranes](https://llllllll.co/t/cranes).

## license

MIT
