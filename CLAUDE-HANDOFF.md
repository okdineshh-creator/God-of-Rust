# Two-day handoff for Claude Code

## Owner’s purpose

Build an original, story-driven Roblox Souls-like that can eventually earn income. The owner will pitch the story and expects to design the main character manually. The visual target is a believable human swordsman with realistic proportions, worn cloth, lacquered armor, and convincing weapon materials. The generated images from the planning chat are concept references. Real quality must be judged at gameplay distance in Studio. The owner values scope and quality and wants to save AI usage by reducing repeated work.

The references have different jobs. Sekiro inspires readable deflections and posture. Ghost of Tsushima and Yōtei inspire composition and atmosphere. Nioh inspires weapon depth, Elden Ring inspires discovery, and Phantom Blade inspires fast choreography. These are directions to discuss. The owner has yet to choose the story, setting, progression systems, or launch scope. Earlier business advice proposed free entry and optional cosmetics after playtesting. Monetization remains a later decision.

## Start here

For the next two days Claude is the primary collaborator. On the first prompt, absorb this brief and invite the owner’s pitch or first task. Once that arrives, carry the requested milestone through implementation and verification. This handoff itself authorizes orientation. The suggested milestones below are available when the owner wants to start. Work locally and use the existing subscriptions and free tools. Publishing, asset uploads, and paid services are separate owner decisions.

Project on Mac: `/Users/dineshsalunke/Documents/Roblox/Soulslike`. Open Claude Code in that folder. Invoke `/soulslike-dev` for the reusable workflow. The project has a local Git repository. Check the working tree before editing. The starter contains a baseplate and Rojo example scripts. Combat, final characters, authored levels, and playtest results are still ahead.

## Tools and ownership

| Tool | Installed state and use |
|---|---|
| Roblox Studio and official assistant plugin 0.2.3 | Installed for Claude Code and Codex. Claude uses the local catalog pointing to the official Roblox repo. Codex and ChatGPT Desktop share the registered Roblox_Studio connection. Last live probe returned zero tools. |
| Rojo 7.7.1 | Apple Silicon CLI in ~/.local/bin/rojo and Studio plugin in ~/Documents/Roblox/Plugins. default.project.json maps src/client, src/server, and src/shared. Change mapped Luau on disk. Use rojo serve and connect the Studio plugin when live script sync is needed. |
| Blender 5.3 and Blender MCP | Blender connector configured in both assistants. Claude’s connector reported connected, with offline package startup and telemetry disabled. Confirm access to the active Blender scene when first needed. Give a single assistant ownership of a live scene at a time. |
| Upload to Roblox 1.0.5 | Enabled in Blender and its dependencies loaded successfully. An authenticated asset upload has not been tested. Use Studio’s importer for a locally exported rig when working on the manual character. |
| Graphics, sound and diagnostics | Use Blender for mesh and material preparation. Use CC0 Poly Haven textures and Studio SurfaceAppearance for PBR materials. Use Studio Animation Editor, Terrain Editor, Lighting, Trails, particles, UI tools, Creator Store audio, MicroProfiler and Device Emulator as needed. These are built-ins or asset sources. No separate audio engine was selected. |

Local install record: `~/Documents/Codex Setup/Roblox setup.md`. Keep original models and high-resolution source textures. Evaluate skinning, silhouette, material response, and attack readability from the combat camera before pursuing fine surface detail.

## First connection and build check

1. Open the local Soulslike.rbxl file in Studio. With the place open, use Assistant → ⋯ → Settings → MCP Servers → Enable Studio as MCP server. In Claude Code reconnect the macOS Roblox plugin via /mcp if needed. Ask it to list open Studio places and identify Soulslike before editing.
2. Run the following from the project directory to verify the mapped source independently of the live connection. The temporary output preserves any scene work saved in Soulslike.rbxl.

```sh
build_dir=$(mktemp -d)
rojo build default.project.json -o "$build_dir/Soulslike.rbxl"
```

3. Track Studio-authored art in a saved place or local asset files. A fresh Rojo build contains only what the project maps or defines. Preserve Studio-only changes before rebuilding a working place. A successful build verifies packaging. A Studio playtest verifies behavior.

## Suggested development path

**Day one, if the owner approves a prototype.** Translate the pitch into a short brief, then build one room, one sword, and a placeholder rig. Give one opponent a visible wind-up and recovery. Implement attack, timed deflect, damage, death, and a quick retry. Use keyboard and touch inputs for the same actions. Finish with a playable duel. Verify that an early deflect takes damage, an on-time deflect opens a counter, and retry restores both fighters.

**Day two, guided by the first playtest.** Fix the biggest readability or responsiveness issue first. Add a second enemy attack if the original fight is readable. Integrate the owner’s model if available and source distinct impact and parry sounds. Capture the same camera angle before and after a visual change. Check touch layout in the emulator and measure on a real device when available. Record improvements and open problems for Codex. These are proposed milestones, not time guarantees.

## Usage and continuity

Use Sonnet for normal builds and fixes, Haiku for tightly specified small work, and Opus for a bounded architecture question or difficult diagnosis. Check the models offered in /model. Keep one assistant on each task. Use a Python or shell command for repeatable checks and give Claude the relevant error excerpt. Capture images when a visual decision needs evidence. When the session allowance is low, save the checkpoint before beginning a new feature. Leave extra paid usage off unless the owner requests it.

## Latest checkpoint

- December 8, 2026, branch `greybox-duel`: playable grey-box duel plus a polish pass. Player (R15 + rusty sword) vs the Cave Warden (R15 scaled 1.65, greatsword, iron plates and a cloth tabard) in a runtime-built cave arena.
- Code: `src/shared` (Config tuning, EnemyAttacks data, Rig pose driver, Net remotes), `src/server` (Arena, Enemy state machine, Duel authority + Studio-only `ServerStorage.DuelDebug` hook: snapshot / kill / hurtEnemy / forceGrab), `src/client` (controller/input + touch buttons, CameraRig, HUD, Effects).
- Important: Studio now builds avatars with AnimationConstraint joints, not Motor6D. `Rig` supports both (it rotates Attachment0 for constraints). Before this fix, procedural poses did nothing.
- Verified in Studio playtests (scripts synced into the open place over a local HTTP server; Rojo plugin not connected): early tap -> Block (posture up, no HP loss); on-time tap -> Deflect, counter (Recoil) on finishing hits; posture break -> Crit; death -> Retry restores both; dodge i-frames 5/5 on normal attacks and 3/3 on the grab; standing still in a grab -> hit 3/3; 3 empty taps then a -0.19 s press -> Block 4/4 (window shrink works); the 3 ProSoundEffects sounds load. Rojo build passes.
- Fixed this pass: whiff detection now applies at press time; Warden lunge stops 3.5 studs short (it used to shove the player out of range); the camera ignores fighters for collision and fades the Warden when inside him.
- Not yet verified by hand: camera, hit stop and shake feel; touch layout on a device; Warden fade (the Studio viewport rendered black in the last screenshots, probably because Studio was unfocused).
- Owner note (Dec 8) on the characters blockout: the 2.9 m figure (Vane) has no helmet, a long ponytail and a French beard. The Blender lineup already matched. In game, the 2.9 m fighter's helmet is replaced with hair cap, ponytail, moustache and pointed beard, with warm skin. Also fixed: armor pieces were 1.65x too big (the Humanoid rescales parts parented straight to the character), so they now live in an `Armor` sub-model.
- Owner rule (Dec 8): nothing may look or feel like Roblox, movement included. Done in the de-Roblox pass:
  - StarterPlayer (project file): LoadCharacterAppearance false, jump power 0, no mouse-lock option. `src/character` stubs replace the default Animate and Health scripts.
  - `server/Mannequin.luau`: hides the R15 body and welds rounded, realistically proportioned forms on top. Crone (player, 6.5 studs ~1.83 m, broad back, full beard, high ponytail, sash, right bracer, injured left arm held to the ribs through `Rig:SetBase`) and Vane (10.3 studs, French beard, long ponytail, iron chest, low shoulder plates, tabard, key cluster).
  - `client/Movement.luau`: default PlayerModule controls are disabled. Weighted acceleration (0 to 11 in ~0.3 s) and planted stops, turning with momentum, hold Shift to run (19), tap Shift to dodge, no jump (verified: Space does nothing). Procedural stride, body bob and breathing.
  - All CoreGui and TextChatService chat are off. `client/TouchControls.luau` has our own floating stick and round buttons.
  - Cave roof, stalactites and a cool light shaft, so there's no Roblox sky. The Sky has no sun, moon or stars, and the Baseplate is hidden.
  - Still Roblox: the top-left Roblox menu button (can't be removed). Lighting uses Unified Lighting: LightingStyle=Realistic and PrioritizeLightingQuality=true (project file, also set in the open place). Lighting.Technology no longer exists. The bodies are primitive forms until the owner's models and real animations arrive.
- Next action: owner playtest. Then author Animation Editor clips for the Warden's moves, source swing/flesh-hit sounds, and start the opening cutscene (the wake-up and the first loss).
