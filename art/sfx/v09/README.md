# Combat sounds v09

Purpose-made impact and parry sounds, generated on 2026-12-14 with Higgsfield
(model `mirelo_text_to_audio`) from our own text prompts. Nothing here is
taken from another game or a sound library.

- `raw/` holds the takes exactly as generated (19 files, 2 to 3 s each).
- `wav/` holds the 14 takes that are a single clean blow, cut by
  `sfx_cut.py` so the blow starts on the first frame (the loudest 5 ms of
  each sits within 0.11 s of the start, most within 0.04 s), normalised to
  -1 dBFS, with a short fade at the end. These are the ones to upload.

Dropped takes: `parry_a`, `block_a`, `heavy_a`, `toll_slash` (several hits in
one take) and `swing` (a flutter, not one whoosh).

| File | Cue in `src/client/Effects.luau` (`OVERRIDE`) |
|---|---|
| `parry_b`, `deflect_a`, `deflect_b` | `Deflect` |
| `parry_precise` | `DeflectPrecise` |
| `block_b`, `pike_block` | `Block` |
| `hit_a`, `hit_b`, `hit_c` | `Hit` (player's blade on the boss), `Hurt` |
| `heavy_b`, `pike_hit` | `Heavy`, `Wound` |
| `guardbreak` | `GuardBreak` |
| `punch` | the punches of the last phase |
| `swing_heavy` | `SwingHeavy` |

They play in game only after upload to Roblox as audio assets owned by the
project owner; until then the game uses its layered library cues.
