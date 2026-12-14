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

- December 14, 2026, branch `claude/project-thread-iooy8h` (on top of `66e1110`, the verified v06 Studio sync). Older state: `HANDOFF-TOTAL.md`.
- What changed (combat v07, contract in `docs/COMBAT-V07.md`): precise last-moment deflect; stagger by boss poise; posture shatter from Vane's kick (guard locked until it drains, hits speed it up); exactly three flasks; slow-motion lessons on Grell (deflect, evade) and Vane (kick, pike reap); Vane 2160 HP with three phases and a pike; bosses turn a long string of blows and answer (`shared/Combat/BossGuard`); red "cannot guard" sign, lesson cards, flask pips, broken-posture bar, low-health breath and vignette, serif UI style; hero and boss condition layer, sword draw, kick and pike poses; streamed-score support (`shared/Music`, `client/Score`) with the generated suite in `art/music/v07` (not uploaded, `Music.SuiteId = 0`).
- Files: `src/shared/{Config,EnemyAttacks,Music}.luau`, `src/shared/Bosses/*`, `src/shared/Combat/{Deflect,Stagger,Lessons,BossGuard,BossPhases,DuelMotion}.luau`, `src/server/{Duel,Enemy,Encounter}.luau`, `src/client/{init.client,HUD,Effects,Tutor,Danger,UIStyle,Condition,Cast,DuelPose,Score,BrawlUI,TouchControls,Wayfarer,Opening,Support}.luau`, `tests/specs/*`.
- Tests: Lune is not installed, so specs run inside Studio (Rojo build with `tests/specs` mapped to `ServerStorage.Specs`, then require each spec in Edit mode): 136 passed, 0 failed, 0 syntax errors in 106 scripts. Live: the owner played three builds from Grell to Vane's last phase with a clean Output (only the old `rbxassetid://203785492` asset-type warning), 60 fps, client script heap steady at 5 to 8 MB. Scripted checks: lessons show, repeat and settle; kick shatters and the bar reads BROKEN; boss guard turns the blow after 5 (Grell) and 4 (Vane) and he answers 0.2 s later.
- Not verified: how the danger sign, lesson card, hero sag, sword draw, kick and pike read on screen in every case (only one passive capture of the pike phase and GUI-only captures exist; my Studio windows were hidden); touch layout; the music in game; the kick respite in a live fight (unit-tested only).
- Open: the hero is nearly black in Vane's last phase (the actor rim light in `Cast.luau` has Range 9 from 9 studs up, so it barely reaches him); graphics pass; performance on a phone; owner's verdict on the music and a yes before any Roblox upload.
- Next action: fix the rim light and judge it in a visible Studio window, then build `~/GOD OF RUST/Part 1/GOR_Part1_v07.rbxl` for the owner once they confirm the feel.
