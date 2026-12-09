# GOD OF RUST — Full Handoff (2026-12-09)

Read this whole file before acting. It replaces nothing; CLAUDE-HANDOFF.md and AGENTS.md still apply.

## 1. Owner and rules (non-negotiable)
- Owner: Dinesh. Goal: original, realistic soulslike on Roblox (PC first), earns money. Target: polished Part 1 in 6 months.
- Owner approved the Part 1 design doc (https://claude.ai/artifact/PwC54FB8vqS6VQkNjTZSw7). **Do not ask for opinions or ideas. Just work.**
- Short replies, low tokens, no drop in quality.
- **Nothing may look or feel like Roblox**, movement included: custom character controller, custom rig, custom animations, custom camera, custom HUD. Default avatar, movement, camera, core GUI all disabled.
- Visuals: dark, realistic, firelit/hazy, warm-vs-cold contrast, close over-the-shoulder camera, "cloud-streamed real game", nothing blocky.
- Every model is greyboxed in Blender first. Owner previews and approves each scene, character, sword and movement before final build. Show previews as PNGs in /mnt/project-files/previews/.
- Lighting: LightingStyle = Realistic, PrioritizeLightingQuality on. (Lighting.Technology/"Future" no longer exists — never suggest it.)
- No publishing, paid services or asset uploads without the owner saying so.
- Original story only. Genre mechanics OK, no copying any existing game's names, characters, art or levels.

## 2. Game (Part 1, approved)
- Theme: "Iron is proud. Rust is patient. Rust always wins." No magic.
- Hero: Crone (working name), rusty sword. Mentor: Old Teodor. Region: the Verdant Reach (jungle valley).
- Fight 1 — cave: 7–8 ft armored guard Grell. Cutscene: Grell cuts the hero's hand. Then player-driven rage brawl: prompted mashing, slow-mo, impact frames, lift-and-slam.
- Fight 2 — jungle boss: Haldor Vane "the Iron Toll", giant armored swordsman. No helmet, long ponytail, French beard (moustache + pointed chin beard), keys at hip. Phase 1 duel → hero's sword breaks → phase 2 rage comeback.
- First frame (art brief): Crone over-shoulder; Vane seated eating by a riveted pot, rises past the shrine beam; tree groups, fallen-tree root, cart ruts, cool river-side light.

## 3. Current state
- Rojo project: Mac `/Users/dineshsalunke/Documents/Roblox/Soulslike` (cloud copy `/mnt/project-files/Soulslike/`, starter only). Branch `greybox-duel` on Mac has a tested grey-box duel; Studio place has scripts loaded but **unsaved** — save it first.
- Blender: `art/greybox/GOR_greybox_v01.blend` (collections GOR_Swords, GOR_ScaleFigures, GOR_Arena at x=60, GOR_Characters) and `art/greybox/GOR_artpass_v01.blend` (GOR_Staging, Cam_FirstFrame).
- Previews: /mnt/project-files/previews/01–05 (swords scale, arena map, drone view, character blockout v1/v2, first-frame sheet). Phone check: Vane reads; Crone's injured side and the Long Toll sword don't read yet.
- Open thread: "Build Roblox-ready characters for the fight preview" — blocked. Real Roblox-ready models only, no AI image overlays.
- Duel remaining: real sounds, real animations, touch controls, hand-check grab dodge + deflect window shrink.

## 4. Tools / connections (checked 2026-12-09)
| Tool | Status |
|---|---|
| Claude plugins (account) | None enabled |
| Gmail, Google Sheets | Connected |
| Google Drive, Calendar | Connect incomplete |
| Google Docs, Slides | Disconnected |
| Blender MCP (Mac) | Worked 12-07 (add-on v2.2). If stale: `uvx mcp-for-blender install-addon`, re-enable, Connect. |
| Roblox Studio MCP | Configured, Studio shows "MCP Ready", but cloud sessions can't see it. **Use Claude Code on the Mac** (Remote Control or local) for Studio work. |
| After Effects MCP (surehand) | Connected on Mac |
| Rojo 7.7.1 | Mac CLI + Studio plugin installed |
| ffmpeg (cloud) | Works for video stills/review |

Before starting: run `/mcp` in Claude Code on the Mac, confirm Blender + Roblox_Studio show tools. Fix anything missing first.

## 5. Team structure
**Lead: Fable 5.2 (`claude-fable-5-2`)** — owns the plan, the style bible, every review and merge, and all owner communication. Never builds large chunks itself; spawns and checks.
**Workers: Opus 5.5 (`claude-opus-5-5`) subagents** — each owns one workstream, one set of files, one live scene. Never two agents in the same .blend or Studio place at once.

### Workstreams
| # | Owner | Scope | Output | Done when |
|---|---|---|---|---|
| W0 | Fable | Save Studio place, merge state, write `docs/STYLE.md` (palette, scale 1 stud = 0.28 m, naming, folders) | STYLE.md, clean main | Rojo build passes |
| W1 | Opus A | Custom controller + camera (src/client/Controller, Camera): weighty movement, roll, sprint, lock-on, over-shoulder cam, all defaults off | Luau modules | Playtest: no default Roblox movement/camera/UI visible |
| W2 | Opus B | Combat core (src/shared/Combat): stamina/posture, deflect window, hitstop, impact frames, slow-mo, mash prompts, lift-and-slam | Luau + tests | Early deflect = damage, on-time = counter, retry resets |
| W3 | Opus C | Characters in Blender: Crone, Grell, Vane (designs above), R15-compatible custom rig, ≤10k tris each, PBR | .blend + FBX in art/characters | Phone-distance render reads; owner approves preview |
| W4 | Opus D | Weapons + props: rusty sword, broken sword, Long Toll, riveted pot, shrine beam, keys | art/props | Scale sheet preview approved |
| W5 | Opus E | Environments: cave arena, jungle arena (terrain, trees, root, cart ruts, river), lighting + atmosphere + fog | Studio place sections | First-frame match vs sheet 05 |
| W6 | Opus F | Animation + VFX + audio: attacks, wind-ups, recoveries, rage, sparks, dust, CC0 sounds | Animation assets, src/client/Fx | Each attack readable at combat cam |
| W7 | Opus G | Boss AI (src/server/AI): Grell + Vane state machines, 2 phases, sword-break transition, cutscenes | Luau | Full fight playable start to end |
| W8 | Opus H | Custom HUD/menus (no core GUI), touch controls | src/client/UI | Emulator check PC + phone |

**Order:** W0 → (W1, W2, W3, W4 in parallel) → W5, W6 → W7 → W8 → Fable integration playtest.
**Approval gates:** W3, W4, W5 previews and W1 movement clip go to the owner before final build.

### Consistency rules for all workers
- Read STYLE.md + this file first. Names: `GOR_<Type>_<Name>_v##`. One git branch per workstream, Fable merges.
- Each worker ends with: files changed, checks run, preview path, next step (5 lines max).
- Reuse approved assets; never overwrite owner-made work.

## 6. Kickoff prompt for the Fable lead (paste this)
> You are the lead for God of Rust. Read /Users/dineshsalunke/Documents/Roblox/Soulslike/HANDOFF-FULL.md (copy in project files), CLAUDE-HANDOFF.md and AGENTS.md. Run /mcp and confirm Blender and Roblox_Studio tools work; fix if not. Do W0 yourself, then spawn Opus 5.5 subagents for W1–W4 in parallel per Section 5, each with its own branch and files. Review every output against the rules in Section 1. Send preview PNGs to the owner at each approval gate. Don't ask the owner for ideas; just work. Keep replies short.
