# 0010: Synthesise board sounds in code

**Context.** Sound makes stepping through a game feel physical: you *hear* a capture or a
check before you've read anything. The obvious way to get sounds is to copy another chess
site's files. Those are someone else's copyrighted assets, and this repo is public.

**Decision.**
- `SoundPlayer` (App/Audio) builds every sound at launch from a few sine "partials" with
  exponential decay, plus a 6 ms burst of noise for the wooden "tock". About 40 lines of
  maths, no audio files.
- *Which* sound to play is chess knowledge, so it's in ReviewCore as `SoundCue`
  (mate > check > promotion > castling > capture > move) and is unit tested.
- A second chime marks only standout grades (brilliant/great, mistake/miss/blunder). If
  every move chimed, the chime would stop meaning anything.
- Audio session `.ambient`: follows the silent switch and mixes with music.
- Each sound has a matching haptic. Settings → Feel turns either off.

**Rejected.**
- *Bundled WAV/MP3s:* licensing, plus a design/recording step for each change.
- *System sounds (`AudioServicesPlaySystemSound`):* there's no way to control them, and none
  sounds like a chess piece.

**Consequence.** To change a sound, change numbers in `Synth.notes(for:)`. The sounds are
simple. If they ever feel cheap, recorded samples can replace them behind the same
`SoundCue` without touching the logic.
