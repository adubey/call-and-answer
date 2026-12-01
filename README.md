# Call and Answer

<img src="Resources/AppIcon-preview.png" width="128" align="right" alt="App icon">

A call-and-answer music game for preschoolers, for a **Novation Launchkey MK2**.
The Mac plays a short phrase of a simple song, lighting the matching colored pad; the child
plays it back on the pads. Get it right and the next phrase comes up; too many wrong
presses and the app makes a gentle "uh-oh" sound and plays the phrase again.

The pad colors match a common kids' rainbow xylophone: **violet is the lowest note
(C) and crimson the highest (C)**: violet, blue, teal, green, yellow, orange, red, crimson.

## Features

- Songs split into small phrases: Twinkle Twinkle, Mary Had a Little Lamb, Hot Cross Buns,
  Row Row Row Your Boat, Old MacDonald, Ode to Joy, and a color-scale warm-up.
- **Notes at a time** (2-4, default 2). Songs are split only at hand-picked breaks that follow
  the words and the music, so a group like "twinkle twinkle" is never cut, even at 2.
- Forgiving: 2 wrong presses are fine; the 3rd triggers the error sound and a replay.
  The phrase also replays after 20 seconds of silence.
- **Free Play**: press any pad to hear it and see it blink.
- Top row = xylophone sound; bottom row = the same notes with a piano sound
  (either row counts as a correct answer in a song).
- Speed slider, on-screen pads (so it works without the controller for testing).
- No "success" jingle on a correct answer; it only flashes the pads, so the song isn't interrupted.

## Requirements

- macOS 13 or later, Xcode Command Line Tools (`xcode-select --install`); full Xcode is not needed.
- Optional: a Launchkey MK2 (any size; it uses the 2 rows of 8 pads) connected over USB.

## Build and run

```sh
./build.sh
open "Call and Answer.app"
```

The Launchkey is switched to Basic mode. Pad presses are read from its MIDI port and pad
colors are sent to its InControl port, as described in the
[Launchkey MK2 Programmer's Reference Guide](https://fael-downloads-prod.focusrite.com/customer/dev/s3fs-public/novation/downloads/10535/launchkey-mk2-programmers-reference-guide.pdf).

## Customizing

- **Songs and breaks:** `data/songs.txt`. Each note has its lyric syllable and length, and the
  breaks between notes are marked by strength. The format is described at the top of the file.
  Songs marked `reviewed` have breaks chosen by a person and are training data for a model
  that suggests breaks.
- **Pad colors:** `ledColors` in `Sources/CallAndAnswer/Pads.swift` (indexes into the Launchkey's 0-127 color table).
- **Difficulty:** `mistakeLimit` and `idleReplaySeconds` in `Sources/CallAndAnswer/Trainer.swift`.
- **Icon:** edit `tools/make_icon.swift`, then run `tools/make_icon.sh`.

## Tests

The game logic is tested headlessly (no hardware or audio needed):

```sh
"Call and Answer.app/Contents/MacOS/CallAndAnswer" --selftest
```

## Layout

| File | Purpose |
|---|---|
| `data/songs.txt` | Songs: notes, rhythm, lyrics and breaks |
| `Songs.swift` | Reads the song file and splits songs at their breaks |
| `Trainer.swift` | The call-and-answer logic (phrases, mistakes, replays, free play) |
| `Launchkey.swift` | CoreMIDI: pad presses in, pad LED colors out |
| `Synth.swift` | Xylophone and piano sounds, generated in code |
| `AppModel.swift`, `ContentView.swift` | Wiring and the SwiftUI window |
| `SelfTest.swift` | Headless tests |
