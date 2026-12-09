# GOD OF RUST: total handoff (2026-12-09, 22:15 IST)

For a fresh Claude that has never seen this project. Read this file first, then the files it points to.
It was written when the owner said "Stop. Create me a total handoff file from here". All work stopped at
that point and everything is committed and pushed. Nothing is running and nothing is scheduled.

The older files still apply and are not repeated in full here:
`HANDOFF-FULL.md` (the owner's own brief: rules, game design, workstreams W0 to W8), `CLAUDE-HANDOFF.md`
(tool install record), `AGENTS.md` (repo working rules), `docs/STYLE.md` (palette, scale, naming).

---

## 1. The state in ten lines

1. Roblox soulslike, Part 1 = two boss fights (Grell in a cave, Haldor Vane in a jungle clearing) plus a
   15 second cinematic that is both the trailer and the in-game opening.
2. The owner rated the first in-engine trailer 3/10 (blocky characters, no faces, robotic motion, no impact).
   Everything since then answers that: new characters, a real keyframe animation system, audio and voice.
3. New characters exist in Blender and as FBX: Vane v02 and Crone v03, both on one shared 58 bone skeleton.
4. A keyframe animation pipeline (Blender to Luau clips) is built, with 32 exported clips and a player and
   a gameplay driver in `src/shared/`.
5. The Part 1 combat and boss code (rage brawl, both bosses with two phases, sword break, finisher, UI)
   is written and merged.
6. **None of items 3 to 5 has ever run in Roblox Studio.** The Roblox account was banned for one day
   before the first import could be seen. All of it is checked only offline (section 9).
7. The ban ends after 2026-12-10 18:05 IST. The owner re-activates the account. Claude never touches the
   ban dialog or the login.
8. The first thing to do when Studio is back is `docs/IMPORT-CHECKLIST.md`, top to bottom.
9. The GitHub repo is public. Its old history still contains four files that should not be public
   (section 8). The owner has an open choice about that.
10. In-engine trailer versions v01, v02 and v03 exist with the OLD blocky characters. The next real
    deliverable is trailer v04 captured in Studio with the new characters and animation.

---

## 2. Owner, people and hard rules

- The game and the Mac belong to Dinesh. The Claude project is run from the account "Dorinkashi".
  GitHub account: `okdineshh-creator`, repo `okdineshh-creator/God-of-Rust` (public). Time zone IST (UTC+5:30).
- Work only on the MacBook Air, repo at `/Users/dineshsalunke/Documents/Roblox/Soulslike`.
  **Never run anything on the Windows laptop `LAPTOP-2V89KCFP`.** Remote Control tends to offer it. Refuse it.
- Do not ask the owner for ideas or opinions. Just work. Replies short, result first.
- Owner said on 2026-12-09: "From now on choose any option that is recommended by you". Take your own
  recommended option and report it. This does not cover the limits below.
- Limits that always need the owner's explicit yes: publishing the game, any paid service, any Roblox
  upload beyond the imports in the checklist, rewriting GitHub history, anything on the Windows laptop.
- Never overwrite owner-made work. The owner's own Crone (v01, v02) is untouched. New versions get new
  names: `GOR_<Type>_<Name>_v##`.
- Honesty about footage: no AI-generated video or overlays, no Blender render passed off as in-engine.
  Blender previews are labelled "BLENDER" in the file name and on screen. If a true Studio capture is not
  possible, say so plainly.
- Look: nothing may look or feel like default Roblox. Dark, realistic, firelit, hazy. Lighting is
  `LightingStyle = Realistic` with `PrioritizeLightingQuality`. Original story only.
- Prefer scripts and tool calls over cursor and keyboard control. The owner worries about credit use.
- Subagents are allowed for side work (research, review, docs). One agent per `.blend` file or Studio place.
- Screen control: the owner pressed the emergency stop once. After that they allowed cursor and keyboard
  control only inside Studio's 3D importer, only when the Mac has been idle for 3 minutes or more
  (check `HIDIdleTime`), and Studio may be brought to the front by script only after the same idle time.
  That access has expired. Ask again before any click. Never script clicks or keystrokes around it.

### Roblox ban and upload rules (read before any import)

- Account `123zaais` was banned for 1 day on 2026-12-09. It can be re-activated after
  2026-12-10 18:05 IST. Studio shows a "Banned for 1 Day" dialog with Quit and Log out. Leave it alone.
- Cause: one texture, the full-body skin map that was embedded in the first `GOR_Vane_v02.fbx` import
  (asset "base_color_texture", id 114564615767161). That upload was made by Claude.
- Rule from the owner: never upload a full-body or unclothed skin map. A texture may contain only skin
  that is visible in the game (head, neck, hands). The body under clothing and armour must not exist in
  the texture at all.
- No such maps in the public repo either. No unclothed base renders anywhere outside the Mac's local
  `backups/` folder (gitignored), and never in a chat thread.
- The guard: `python3 art/tools/upload_guard.py art/characters` must print `0 failed` before every import.
  It needs numpy and Pillow, which the Mac's system python lacks (use a venv, or the Linux VM of the
  Claude desktop app). The exporters `vane2_export.py` and `crone3_export.py` run the same check and
  refuse to write an FBX that fails.
- If the importer shows any moderation error, stop at the first one and tell the owner. Do not retry.

---

## 3. Story and characters (approved by the owner)

Design document: https://claude.ai/artifact/PwC54FB8vqS6VQkNjTZSw7. Storyboard:
`concept-art/god-of-rust-part-1-storyboard.png`.

- Theme: "Iron is proud. Rust is patient. Rust always wins." No magic.
- Hero: **Crone** (working name), an old swordsman with a rusty sword. Mentor: Old Teodor.
  Region: the Verdant Reach, a jungle valley.
- Fight 1, cave: **Grell**, Guard of the Low Gate, 7 to 8 ft, armoured. At half health a cutscene:
  Grell cuts the hero's hand and the sword is lost. Then a player-driven rage brawl: prompted mashing,
  timed presses, slow motion, impact frames, lift and slam.
- Fight 2, jungle: **Haldor Vane, "the Iron Toll"**, a giant armoured swordsman with the Long Toll sword.
  No helmet, long ponytail, French beard (moustache and pointed chin beard), keys at the hip.
  Phase 1 duel, then the hero's sword breaks, then a phase 2 comeback with the broken sword and a rage meter,
  then a finisher.
- First frame of the cinematic: Crone over the shoulder; Vane seated, eating by a riveted pot, rises past the
  shrine beam; tree groups, a fallen-tree root, cart ruts, cool river-side light.
- Narrator lines in trailer v03: "Iron is proud." / "Rust, is patient." / "Rust always wins."

---

## 4. What exists, piece by piece

"Checked offline" means the tests in section 9. "Seen in Studio" means a person or a capture saw it run.

### 4.1 Characters and art (Blender)

| Piece | Files | State |
|---|---|---|
| Vane v02 | `art/characters/GOR_Vane_v02.blend`, `.fbx`; tools `art/tools/vane2_head.py`, `vane2_armor.py`, `vane2_export.py` | Finished in Blender. MPFB base, ponytail, French beard, armour with rims and rivets, 58 bones including jaw, brows, lids. About 108k triangles, parts named `V2_*`. Skin texture masked to head and neck. Never seen in Studio. |
| Crone v03 | `art/characters/GOR_Crone_v03.blend`, `.fbx`; tools `crone3_head.py`, `crone3_export.py`, `lookdev.py` | Finished in Blender. New head, beard and face rig; the owner's v02 clothing reused. 58 bones, about 59k triangles, parts `C3_*`. Never seen in Studio. |
| Owner's Crone v01, v02 | `art/characters/GOR_Crone_v01.blend`, `GOR_Crone_v02.fbx` | Owner-made. Do not change. v02 is already in `Soulslike.rbxl` (53 bones). |
| Vane v01 | `art/characters/GOR_Vane_v01.blend`, `.fbx` | The blocky one used in trailers v01 to v03. Kept for reference. |
| Grell | none | **Not started.** |
| Swords | inside the character files (`GOR_Crone_Sword`, `Vane_LongToll`) | Exist. The **broken sword model is not started**. |
| Jungle kit | `art/env/GOR_EnvKit_v01.blend`, `.fbx`; `art/tools/envkit_build.py`; `art/textures/polyhaven*` (CC0) | Used by the trailer scene. |
| Grey-box stage | `art/greybox/*.blend` | The first blockouts, kept. |
| Look-dev stills | `/mnt/project-files/previews/GOR_Char_Vane_v02_blender_lookdev.jpg`, `GOR_Char_Crone_v03_blender_lookdev.jpg` | Blender renders, labelled as such. The owner has not commented on them yet. |

Note on budget: `HANDOFF-FULL.md` asked for 10k triangles per character. The new characters are far above
that because "blocky" was the owner's main complaint. Performance on a real target device is unmeasured.
Measure before cutting detail (AGENTS.md says the same).

### 4.2 Animation system (Blender to Luau)

- Blender scene: `art/anim/GOR_Anim_v01.blend` (Crone v03 and Vane v02 on a preview stage).
- Tools: `art/tools/anim_rig.py` (class `Char`: `key`, `bake`, `export`, `foot_events`),
  `anim_moves.py` (walk and run with planted feet), `anim_preview.py` (strips, views, movies).
- Session start, one line in Blender's Python:
  `exec(open('<repo>/art/anim/session.py').read())`. It fills `bpy.app.driver_namespace['A']`
  (`A['c']` Crone, `A['v']` Vane, `A['C']` the cinematic, `A['REPO']`) and `['P']` (preview helpers).
- How it works: sparse keys per channel, eased interpolation with overlap, an analytic two-bone IK solver
  (no Blender constraints), then a dense FK bake and export. Character space: +x is the character's left,
  -y is forward, +z is up, metres. Feet are keyed in world space, hands in character space.
- Clip file: `src/shared/AnimData/<Name>.luau`, a table with `fps, frames, loop, scale, speed, bones`,
  `rot` (base64 int16 quaternions per bone per frame), `pos`, `root` track, `events = {{t, name}}`.
- Runtime: `src/shared/AnimPlayer.luau` (`track, new, sample, blend, apply, play, reset, rootCFrame, events`).
  `Bone.Transform = restInv * q * rest`. Axis map Blender (x, y, z) to Roblox root space (-x, z, y).
- Scales: world 1 stud = 0.28343 m (3.52832 studs per metre, Crone). Vane's rig is 1.5564 times larger:
  5.4914 studs per armature metre.

Clips (32, all checked offline, none seen in Studio):

| Set | Source script | Clips |
|---|---|---|
| Cinematic v02, 15 s at 30 fps, hit at 11.30 s | `art/anim/cinematic_v02.py` (`build(A)`, `export_all(A, repo)`) | `Cine_Crone_A/B/C`, `Cine_Vane_A/B` with `step_l`, `step_r` and `hit` events |
| Crone gameplay | `art/anim/moves_v01.py` (`build(A)`, `export_all`) | Idle, Run, Light1, Light2, Light3, Heavy, Guard, GuardUp, Deflect, Dodge, Stagger, GuardBreak, Heal, Crit, Death |
| Vane gameplay | same | Idle, Walk, Atk_Overhead, Atk_Sweep, Atk_Combo, Atk_Grab, Recoil, Broken, BrokenLoop, BrokenEnd, Death, PhaseChange |

Timings of the gameplay clips were taken from `src/shared/Config.luau` and `EnemyAttacks.luau`, so each
attack's hit event lands on the game's impact time.

Gameplay driver: `src/shared/AnimDriver.luau`. `attach(model)` works on any skinned model whose root part
has a bone named `pelvis`. It blends idle and run by measured ground speed, plays actions on top, warps
attack clips so the hit lands on time, and fires clip events. `startServer()` and `startClient()` are
already called from `src/server/init.server.luau` and `src/client/init.client.luau`. It answers the hook
names from `src/shared/AnimHooks.luau`. If it has no clip for a hook it returns false and the old
procedural stand-in plays.

**No clips yet for:** Vane phase 2 attacks (TollChain, Thrust, Uproot), every brawl beat (GrellRage,
VaneSwordBreak, VaneFinisher), `Crone_RageOn`, `Crone_SwordBreak`, `Crone_Disarm`, all of Grell,
the `Grell_HandCut` cutscene.

Blender motion previews (not in-engine, labelled):
`/mnt/project-files/previews/GOR_Cinematic_v02_motion_preview_BLENDER.mp4` (the whole cinematic) and
`GOR_Moves_Crone_v01_motion_preview_BLENDER_partial.mp4` (Crone gameplay moves Idle to Heal; Crit, Death
and all Vane moves were not rendered when work stopped; render them with `reel()` in `moves_v01.py`).

### 4.3 Trailer and cinematic (Studio)

- Place: `trailer/GOR_Trailer_v01.rbxl` (a copy of `Soulslike.rbxl`, game scripts off).
- Builders, run in Edit mode: `trailer/build/scene.luau` (terrain, kit, lighting), `look.luau` (tuned
  lighting and fixes; run after scene), `audio.luau` (16 sounds under `SoundService.GOR_Audio`).
- Runtime: `trailer/src/Director.client.luau` (camera, FX, audio cues, take control),
  `trailer/src/Anim.luau` (v01 procedural poser), `trailer/src/AnimV2.luau` (drop-in that plays the
  keyframe clips; installed by `trailer/build/anim_v2_install.luau`, which keeps the old one as `Anim_v01`).
- Character setup after a real import: `trailer/build/vane2_setup.luau`, `crone3_setup.luau`.
- Versions delivered (all in `trailer/preview/` and `/mnt/project-files/previews/`):
  - v01: first take. **Owner: 3/10.** Blocky characters, no expressions, no voice, music or SFX, fight looks
    like coded joints, no impact. Shot 4 note: more sparks, a good sound effect, smoother ease in and out.
  - v02: one real-time take with audio, stronger clash FX, hitstop. Same v01 characters.
  - v03: v02 picture plus the narrator voice. The voice is `kokoro-onnx`, voice `bm_george`, speed 0.8
    (`trailer/tools/vo_kokoro.py`, wavs in `trailer/audio/vo/`). Claude cannot hear audio: the owner must
    judge the voice and mix. No owner verdict on v02 or v03 yet.
  - v04 (not made): new characters plus keyframe animation. Blocked by the ban. Steps in the checklist.
- Capture facts learned the hard way: Studio draws the 3D view only when its window is on screen. Hidden
  behind other apps gives blank frames, 6 to 15 fps and dropped audio. For a take, Studio must be the front
  window and the Mac idle. `video_capture` has a 30 s limit and does record game audio.
  Take control is by workspace attributes `GOR_Speed`, `GOR_From`, `GOR_To`, `GOR_Mute`, then set `GOR_Go`.
  A white flash and a short black mark the start; `trailer/tools/cut.py` trims there.
- Known Studio quirks: FBX imports 100 times too big (scripts rescale); a SurfaceAppearance turns white if
  one of its images failed (fall back to `MeshPart.TextureID`); smooth terrain sits about 2 studs above
  the voxel height written.
- Audio licence note (Claude's reading, not legal advice): the library tracks used are licensed by Roblox
  for use inside experiences. Before the trailer goes on YouTube or similar, the owner should confirm that
  use or swap the music. `Step_A` and `Step_B` are community uploads: replace before release.
- No-upload preview route: `trailer/build/emesh.luau`, `vane2_local.luau`, `crone3_local.luau` build the
  new characters as EditableMeshes for the current Studio session only (preview only, nothing uploaded,
  not saved with the place). Data comes from `art/tools/emesh_export.py` into `trailer/emesh/`
  (gitignored; present on the Mac, regenerate if missing). `vane2_local` ran once without error but was never seen; `crone3_local` has never run.

### 4.4 Game code (`src/`, mapped by Rojo)

Full reference: **`docs/PART1-CODE.md`** (fight flow, remotes, attributes, hook names, checks, the first
Studio session list, debug commands). Summary:

- Pure logic in `src/shared/Combat/` (MashMeter, TimedPress, Brawl, BossPhases, TimeScale, ImpactFrames,
  Rage, Deflect, RateLimiter, Payload), data in `src/shared/Bosses/`, `EnemyAttacks.luau`, `Config.luau`.
- Server: `Duel` (player state and every remote), `Encounter` (one boss fight), `Enemy` (boss state
  machine), `BrawlRunner`, `BrawlPuppet`, `Arena`, `Mannequin`.
- Client: `Movement`, `CameraRig`, `HUD`, `Effects`, `TouchControls`, `BrawlClient`, `BrawlUI`,
  `ImpactFx`, `TimeFlow`.
- Two remotes, server-authoritative, every call rate limited and range checked.
- State: builds with Rojo, 82 unit tests pass, a read-only review found 19 issues (none critical),
  16 fixed. **Never played in Studio.**
- Left on purpose: dodge invulnerability tuning (0.38 s on a 0.55 s cooldown), no recovery if the boss
  falls out of the world, `Grell_HandCut` is a 4.5 s stand-in.
- Known defect: `luau-lsp` reports 3 type errors in `src/shared/AnimPlayer.luau` (lines 68, 150, 152).
  They are strict-typing complaints; the module passes its runtime tests. Not fixed.
- Studio debug: `game.ServerStorage.DuelDebug:Invoke("gate")`, also `"encounter","Vane"`, `"rage"`,
  `"weapon","Broken"`, `"snapshot"`.

### 4.5 Workstreams from HANDOFF-FULL.md

| # | Scope | Where it stands |
|---|---|---|
| W0 | Clean main, STYLE.md | Done. |
| W1 | Custom controller and camera | Grey-box level in `src/client/Movement.luau`, `CameraRig.luau`. Not reviewed against its "done when" in Studio. |
| W2 | Combat core | Written, unit tested, not played. |
| W3 | Characters | Vane v02 and Crone v03 done in Blender, not imported. Grell not started. Owner preview approval still open. |
| W4 | Weapons and props | Two swords exist. Broken sword, pot, shrine beam, keys as separate approved props: not done. |
| W5 | Environments | Trailer clearing exists (`scene.luau`). Game arenas are grey-box (`src/server/Arena.luau`). Cave not built. |
| W6 | Animation, VFX, audio | System and 32 clips done offline. Story-beat clips missing. Trailer VFX and audio exist; game sounds are placeholders. |
| W7 | Boss AI | Written, unit tested, not played. |
| W8 | HUD, menus, touch | `HUD.luau`, `BrawlUI.luau`, `TouchControls.luau` exist. Not checked in the emulator. |

---

## 5. When Studio is back (in this order)

1. Owner re-activates the Roblox account after 2026-12-10 18:05 IST and closes the dialog.
2. Follow **`docs/IMPORT-CHECKLIST.md`**. Its order: start the two local servers; run the no-upload preview
   and the v02 animation first; only then run the guard and the real import of the two FBX files through
   File > Import 3D (a GUI: the owner does it, or re-approves screen control); run the setup scripts;
   save the place; capture trailer v04.
3. Write down what Studio answered for each "unverified" item (section 6) in this file or a new handoff.
4. Game side: use Crone v03 as the player character (StarterCharacter) so `AnimDriver` has bones to
   drive, then go through "First Studio session" in `docs/PART1-CODE.md`.

## 6. Never verified in Studio (treat as unknown)

- Bind pose and orientation of the real imports and of the local preview.
- Face bones in motion (jaw on Vane's shout at 10.7 s, Crone's blinks). Hair and beard alpha.
- Feet staying planted at the scales above. Blades meeting at 11.30 s (offline the centre lines pass
  0.33 studs apart).
- `AnimDriver` on a skinned player character, and its server-to-client attribute `GOR_AnimEvent`.
- All combat code: brawl camera, puppet heights, prompt timing under latency, impact grades.
- Impact VFX and audio changes made after trailer v03.

## 7. Next work after the import (suggested order)

1. Trailer v04 in-engine with the new characters. Send it to the owner. This is the open 3/10 answer.
2. Wire the same cinematic as the in-game opening cutscene (the owner asked for both uses).
3. Fix what Studio shows wrong in the 32 clips and the driver. Fix the 3 AnimPlayer type errors.
4. Missing clips: sword-break and finisher beats, rage brawl beats, Vane phase 2 attacks, RageOn, Disarm.
5. Grell: character in Blender on the same 58 bone skeleton, then his clips and the hand-cut cutscene.
6. Broken sword model and remaining props. Cave arena. Real game sounds.
7. Owner approval gates from HANDOFF-FULL.md: character, weapon and environment previews, movement clip.
8. Performance check on a real device before reducing any detail.

---

## 8. GitHub

- Repo `okdineshh-creator/God-of-Rust`, **public** (the owner chose "Push to the public repo now").
  `main` and `greybox-duel` are the same commit: the one that adds this file. `part1-code` (b94002a) is
  fully merged into it.
- Commit author must be `Dinesh Salunke <300578270+okdineshh-creator@users.noreply.github.com>`.
  GitHub rejects pushes that expose the private email.
- Because it is public: no secrets, no personal data, no unclothed renders, no full-body skin maps.
- The Mac can fetch but **cannot push** (no GitHub credentials there). During this work, pushes went
  through a cloud clone: Mac commit, `git bundle create backups/bundle/inc_<n>.bundle origin/main..greybox-duel`,
  copy the bundle to the cloud session, `git fetch <bundle> greybox-duel && git merge --ff-only FETCH_HEAD`,
  `git push origin HEAD:main HEAD:greybox-duel`, then on the Mac `git fetch origin` and
  `git branch -f main greybox-duel`. A Claude that works directly on the Mac needs the owner to sign in
  once (`gh auth login`) or must use the same route.
- Never force-push without the owner's yes.
- Local only on the Mac (gitignored): `backups/` (bundles, look-dev sheets, base renders, reels),
  `trailer/emesh/`, `trailer/capture/`. Branch `backup/pre-push-main` holds the pre-rewrite history.

### Open decision: old history still holds four bad files

Every file at the tip is clean. Four old blobs remain reachable in history:

| Blob | What | Commit |
|---|---|---|
| 3e7acc94f30e0ece69cc869b864760aa3ec327c8 | old `GOR_Vane_Skin_v02.png` (full-body skin map) | 70d6164 |
| ef926be9c80598f7a5fec4839ac6ffd2d54410f9 | `GOR_Vane_v02.fbx` embedding it | 70d6164 |
| ad7e968abbfd787d129908e6c75bd8cb9ff987ee | `GOR_Vane_v02.fbx` embedding it | 7b5a7c2 |
| 64d5bff14cd0e119465e35709380ef4be6ff5d5e | `GOR_Vane_v02.blend` with a thumbnail of the unclothed base | 44c301a |

The owner was asked on 2026-12-09 21:10 IST to pick one: force-push a cleaned history (recommended),
make the repo private, or leave it. **No answer yet. Do not force-push without it.** If the owner says yes:
in a fresh clone run
`git filter-repo --force --strip-blobs-with-ids <file with the four ids> --refs main ^c186e35`,
check the tree is identical to the old tip, `git push --force-with-lease origin main greybox-duel`
(and `part1-code` if it still exists), then on the Mac `git fetch origin` and move the local branches to the
new tips. Tell the owner that GitHub can keep serving the old commits by id until it garbage-collects;
a complete purge needs GitHub Support or a private repo.

---

## 9. Checks you can run with no Studio

```
python3 tests/anim/make_test.py
luau tests/anim/_combined.luau     # AnimPlayer against Blender's own bone transforms
luau tests/anim/_trailer.luau      # trailer AnimV2 with both characters, blade gap at the hit
luau tests/anim/_driver.luau       # gameplay driver and every exported clip
lune run tests/run.luau            # 82 combat logic tests
rojo build default.project.json -o /tmp/gor.rbxl
rojo sourcemap default.project.json -o sourcemap.json
luau-lsp analyze --definitions=globalTypes.d.luau --sourcemap=sourcemap.json src
```

Last results: the three animation tests PASS on the final tree (2026-12-09 22:10 IST). The combat thread
reported: build passes, 82 pass, 0 analyzer errors in combat code, 3 in AnimPlayer. `selene` was not run.
Tools: `luau` CLI from github.com/luau-lang/luau releases, `lune` 0.10.4, `luau-lsp` 1.70.1, Rojo 7.7.1.
The `luau` CLI isolates module globals, which is why `make_test.py` joins mocks and sources into one file.

---

## 10. Toolchain on the Mac

| Tool | Notes |
|---|---|
| Blender 5.3 + Blender MCP | The reliable way to get a real macOS shell is `execute_blender_code` with `subprocess` (git, ffmpeg in `/opt/homebrew/bin`, rojo in `~/.local/bin/rojo`). Never call `read_factory_settings`: it kills the MCP. Use `read_homefile(use_empty=True)` in its own call. |
| MPFB 2.0.18 (in Blender) | Human base for both characters, with skin, hair, eye and teeth packs. |
| Roblox Studio + Studio MCP | `execute_luau`, `start_stop_play`, `video_capture`, `screen_capture`. Disconnected while banned. Open with `open -b com.Roblox.RobloxStudio <place>`; the studio id changes on each reopen. Login `123zaais`. |
| Rojo 7.7.1 | CLI and Studio plugin. `default.project.json` maps `src/`. |
| Claude desktop Linux VM (`device_bash`) | Sees the repo as a mounted folder. Good for file writes and numpy scripts. No Blender, no rojo. Git commits made there were unreliable: commit from the Mac shell. |
| Local servers | `python3 -m http.server 8765` in the repo (Studio reads scripts with `HttpService:GetAsync`), `python3 trailer/tools/recv.py` on 8766 (Studio posts files back). HTTP requests must be enabled in the place. |
| After Effects MCP | Connected on the Mac, not used so far. |
| Voice | `kokoro-onnx` (free, local). Run from `trailer/tools/vo_kokoro.py`. |
| Textures | Poly Haven CC0 through its public API (`art/textures/polyhaven*`). |

---

## 11. File map

```
HANDOFF-TOTAL.md            this file
HANDOFF-FULL.md             owner's brief, rules, game design, workstreams
CLAUDE-HANDOFF.md           first tool-install record
AGENTS.md, CLAUDE.md        repo working rules
docs/STYLE.md               palette, scale, naming, folders
docs/IMPORT-CHECKLIST.md    what to do when Studio is back
docs/PART1-CODE.md          combat and boss code reference
concept-art/                storyboard
default.project.json        Rojo mapping
Soulslike.rbxl              game place (owner's Crone v02 inside)
src/client, server, shared  game code
src/shared/AnimPlayer.luau, AnimDriver.luau, AnimHooks.luau, AnimData/   animation runtime and 32 clips
tests/anim/, tests/specs/, tests/run.luau     offline tests
art/characters/             character .blend, .fbx, textures
art/anim/                   GOR_Anim_v01.blend, session.py, cinematic_v02.py, moves_v01.py
art/tools/                  Blender build, export, preview and guard scripts
art/env/, art/textures/     jungle kit and CC0 textures
art/greybox/                first blockouts
trailer/GOR_Trailer_v01.rbxl, trailer/build/, trailer/src/, trailer/tools/, trailer/audio/vo/
trailer/preview/            trailer v01 to v03 and stills
```

Outside the repo, in the Claude project files (`/mnt/project-files/`): `docs/HANDOFF-TOTAL.md` (copy of
this file), `docs/HANDOFF-FULL.md`, `previews/` (all trailer versions, stills, look-dev sheets, Blender
motion previews).

---

## 12. Kickoff prompt for the next Claude (paste this)

> You are continuing God of Rust. Read HANDOFF-TOTAL.md in the repo root, then HANDOFF-FULL.md,
> docs/IMPORT-CHECKLIST.md and docs/PART1-CODE.md. Work only on the MacBook Air, never the Windows laptop.
> Do not touch the Roblox login or any ban dialog. Check whether the Roblox account is active again; if it
> is, run docs/IMPORT-CHECKLIST.md from the top, starting with the no-upload preview, and report what
> Studio shows for every item in section 6 of the handoff. Run the upload guard before any import. Then
> capture trailer v04 in-engine and send it to me. Do not ask me for ideas; take your recommended option
> and tell me what you did. Keep replies short.
