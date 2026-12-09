# When Roblox Studio is back: import checklist

Written 2026-12-09 while the Roblox account (123zaais) was banned for one day. Everything below was prepared
without Studio. Nothing in this list has run in Studio yet, so each step says what to expect and what to do
if it looks wrong. The ban lifts after 2026-12-10 18:05 IST; the owner re-activates the account, not Claude.

## 0. Rules that caused the ban (do not skip)

- The ban was for one texture: the full-body skin map inside the first GOR_Vane_v02.fbx import.
- Never upload a full-body or unclothed skin map. Only visible skin (head, neck, hands) may exist in a
  texture; the body under clothing must be masked out.
- Before every import run the guard. It must print `0 failed`:

      python3 art/tools/upload_guard.py art/characters

  The Mac's system python has no numpy. Run it where numpy and Pillow exist (the Linux VM of the Claude
  desktop app, or `pip install numpy pillow` in a venv). The exporters (vane2_export.py, crone3_export.py)
  run the same check and refuse to write an FBX that fails it.
- No game publishing, no paid services, no asset uploads beyond these imports without the owner's yes.

## 1. Package (all in the repo, nothing else is needed)

| What | File |
|---|---|
| Vane v02, skinned, 58 bones | art/characters/GOR_Vane_v02.fbx |
| Crone v03, skinned, 58 bones (owner's Crone v01/v02 untouched) | art/characters/GOR_Crone_v03.fbx |
| Trailer place | trailer/GOR_Trailer_v01.rbxl |
| Scene, look, audio builders | trailer/build/scene.luau, look.luau, audio.luau |
| Character setup after import | trailer/build/vane2_setup.luau, crone3_setup.luau |
| No-upload preview of both characters | trailer/build/vane2_local.luau, crone3_local.luau (+ emesh.luau) |
| Cinematic animation v02 installer | trailer/build/anim_v2_install.luau |
| Animation player, driver, 32 clips | src/shared/AnimPlayer.luau, AnimDriver.luau, AnimData/ |
| Game code (combat, bosses, brawl) | src/ (Rojo: `rojo build default.project.json`) |

## 2. Start the two local servers (Mac, repo folder)

    python3 -m http.server 8765          # Studio reads scripts and data from here
    python3 trailer/tools/recv.py        # 127.0.0.1:8766, Studio posts captures back

In Studio: Game Settings > Security > Allow HTTP Requests must be on for the trailer place.

## 3. Check the animation first, with no upload at all (recommended first step)

Open trailer/GOR_Trailer_v01.rbxl. In Edit mode run (Studio MCP execute_luau, or the command bar):

    loadstring(game:GetService("HttpService"):GetAsync("http://127.0.0.1:8765/trailer/build/vane2_local.luau"))()
    loadstring(game:GetService("HttpService"):GetAsync("http://127.0.0.1:8765/trailer/build/crone3_local.luau"))()
    loadstring(game:GetService("HttpService"):GetAsync("http://127.0.0.1:8765/trailer/build/anim_v2_install.luau"))()

The local route builds the characters as EditableMeshes in this session only (not saved, nothing uploaded).
It needs trailer/emesh/ data: if the folder is missing, regenerate it in Blender with art/tools/emesh_export.py.
It borrows the skeleton of the v01 models, which have no face bones, so faces stay still in this preview.
The installer returns a report. Expected:

    installed 5 clips + AnimPlayer + Anim (v02)
    director updated: <path>
    Crone: 53 or 58 bones, 3.53 studs per metre, faces 0, 0, -1 (or the scene's facing)
    Vane:  53 or 58 bones, 5.49 studs per metre

Then Play and set the workspace attribute GOR_Go (see section 6). Look for, in this order:

1. Both characters stand on the ground and face each other. If one is rotated 90 or 180 degrees, the model's
   pivot is not at the feet facing -Z: fix the pivot in the setup script, not the clips.
2. Limbs are not twisted or exploded. If they are, the importer changed the bone rest frames in a way the
   player does not expect: AnimPlayer.new() reads rest rotations from `root.CFrame:Inverse() * bone.WorldCFrame`;
   check that RootPart is unrotated relative to the model pivot.
3. Feet stay planted while walking (no skating). If Crone slides, his scale is not 3.52832 studs per metre;
   set the model attribute GOR_StudsPerMetre.
4. The blades meet at the hit (11.30 s) and sparks appear at the contact. Offline the two blade centre lines
   pass 0.33 studs apart there.

## 4. Real import (uploads meshes and textures to the owner's account)

Only after the guard passes and the owner is at the Mac or has re-approved screen control: the importer is a
GUI (File > Import 3D), there is no script for it. Claude's screen control was limited by the owner to this
importer, only while the Mac has been idle for 3 minutes, and that approval has expired: ask again first.

1. File > Import 3D, pick art/characters/GOR_Vane_v02.fbx. Keep "Rig" on, no "Merge meshes". Import.
2. Same for art/characters/GOR_Crone_v03.fbx.
3. Watch the Output window for moderation errors. Stop at the first one and tell the owner; do not retry.
4. Edit mode, run trailer/build/vane2_setup.luau, then trailer/build/crone3_setup.luau (same loadstring line
   as above with the file name changed). Each returns `bones 58 | scale ...` and the list of parts with their
   textures. A part listed with an empty texture needs its SurfaceAppearance re-linked (known Studio issue:
   one failed image turns the whole SurfaceAppearance white; use MeshPart.TextureID as the fallback).
5. Run trailer/build/look.luau, then anim_v2_install.luau, then save the place.

## 5. Things only Studio can answer (unverified, check and write the result in the handoff)

- Bind pose of the real imports (the local route was built but never seen: the ban dialog appeared first).
- Face bones: jaw, lids and brows are baked into the clips as real bone motion, so there is no sign to tune.
  Check that the jaw opens on Vane's shout (10.7 s) and Crone's lids close on blinks.
- Hair and beard alpha (AlphaMode Transparency is set by the setup scripts).
- The gameplay driver (src/shared/AnimDriver.luau) on a skinned player character. It needs the two calls
  `AnimDriver.startServer()` and `AnimDriver.startClient()` in the init scripts, and Crone v03 used as the
  player's character model (StarterCharacter) instead of the R15 stand-in.

## 6. Capture trailer v04 (in-engine, the real deliverable)

Studio only draws the 3D view when its window is on screen: it must be the front window and the Mac idle.

    workspace:SetAttribute("GOR_Speed", 1); workspace:SetAttribute("GOR_From", 0); workspace:SetAttribute("GOR_To", 15.4)
    workspace:SetAttribute("GOR_Go", os.clock())

Use start_stop_play + video_capture (Client, 30 s limit), then trailer/tools/cut.py trims at the white flash.
Mix the narrator lines (trailer/audio/vo/) as in v03. Save to /mnt/project-files/previews/ and trailer/preview/.

## 7. Offline checks you can run any time (no Studio)

    python3 tests/anim/make_test.py
    luau tests/anim/_combined.luau     # AnimPlayer against Blender's bone transforms
    luau tests/anim/_trailer.luau      # trailer/src/AnimV2.luau with both characters
    luau tests/anim/_driver.luau       # gameplay driver and every clip
    lune run tests/run.luau            # combat logic specs (rage brawl, bosses, timed presses)
    rojo build default.project.json -o /tmp/gor.rbxl

`luau` is the standalone CLI from github.com/luau-lang/luau releases; `lune` from github.com/lune-org/lune.
