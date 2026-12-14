# God of Rust score, v07 draft

`GOR_Suite_v07.mp3` is one original instrumental suite, 3:30, generated on 14 Dec 2026 with
Higgsfield (model `elevenlabs_music_v2_5`, instrumental only). One five-note D minor cello
motif runs through all three sections so the title theme follows the player into both fights.

| Section | Enters at | Loops | Used for |
| --- | --- | --- | --- |
| Title | 0:00.84 | 0:20.71 to 1:17.60 | title, forge memory, cave approach, road, end |
| Grell | 1:24.50 | 1:28.97 to 1:52.98 | Grell duel |
| Vane | 2:00.00 | 2:14.09 to 3:10.10 | Vane duel and the last toll |

Loop points were found by matching the spectrum on both sides of the seam; they live in
`src/shared/Music.luau`. Measured: -13.0 LUFS integrated, true peak -0.6 dBFS, no clipping.

Not uploaded to Roblox. Until the owner uploads it and puts the asset id in
`Music.SuiteId`, the game plays the procedural score in `src/client/Score.luau`.
