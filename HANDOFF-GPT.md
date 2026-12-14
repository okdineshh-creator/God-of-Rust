# GOD OF RUST: handoff to GPT (Codex), 2026-12-15, 03:30 IST

The owner said "handoff to gpt" and then: "just to inform and direct to continue where you left". So this
file is short. It tells you what is true right now and where to pick up. The full detail is in
**`HANDOFF-CLAUDE-PRO.md`** (same folder, written 3.5 hours earlier by Claude, the previous assistant).
Read that file next; its section numbers are used below.

`HANDOFF-ASTRA.md` (14 Dec, untracked in the main folder, not on this branch) is **superseded**. It
describes the old `greybox-duel` state and calls the game unproven in the engine. Since then three rounds of
combat (v07, v08, v09) were built on this branch and the owner played two of them. Its section 1 (what the
game is) and section 3 (the owner's bar) are still good background. Where it disagrees with this file,
`HANDOFF-CLAUDE-PRO.md` or the contracts `docs/COMBAT-V07.md`, `V08.md`, `V09.md`, those win.

## Stop conditions

Each of these ends the task until the owner has answered in their own words. A yes covers that one action.

1. **No public release.** One private game exists and stays private. Never press "Release publicly", never
   change its audience, never create a second game. Ask before you republish a build over it.
2. **No full-body or unclothed skin texture, anywhere.** The Roblox account was banned for a day on 9 Dec
   over one. `python3 -I art/tools/upload_guard.py art/characters` must print `0 failed` before any export.
3. **No upload of any kind without the owner's yes** (audio, image, mesh, Import 3D, the Blender add-on,
   Luau that creates an asset). The only standing yeses are the music suite and the 14 generated sounds,
   and both still wait on blocker B below. Do not copy files elsewhere to get around Studio's folder check.
4. **Never edit `GOR_Crone_v01.blend` or `GOR_Crone_v02.fbx`**, and never overwrite a version the owner has
   seen. New work takes the next version number.
5. **Stay off `main`.** Push only to `claude/project-thread-iooy8h`. No pull request, force-push or history
   rewrite unless the owner asks.
6. **No security or account setting changed for them** (this includes "Allow Mesh / Image APIs") and
   nothing paid, without a yes.
7. Never use the Windows laptop `LAPTOP-2V89KCFP`. Ask before any mouse or keyboard control of the Mac.
8. If a moderation message, ban dialog, failed guard, refused upload or refused push appears: stop, tell
   the owner in one line, do not retry.

Everything local and reversible is yours to decide. Do it, then report in a few lines, result first. The
owner is not technical ("iam really pooor in this things"): when they must click something, give the exact
clicks. Times in IST. When you change a combat number, say which and why.

## Where things stand

- Repo `okdineshh-creator/God-of-Rust`, branch `claude/project-thread-iooy8h`, CI green. Round 3 (combat
  v09) is commit `daac93c`. It passed 156 specs and a short Studio run. **The owner has not played it.**
- Checked out at `/Users/dineshsalunke/Documents/Roblox/Soulslike/.claude/worktrees/laughing-chandrasekhar-dcd5e7`.
  Codex already has that folder as a project. The main folder `/Users/dineshsalunke/Documents/Roblox/Soulslike`
  is on the old `greybox-duel` branch and holds untracked files that are not yours (`HANDOFF-ASTRA.md`, two
  audit files, `art/anim/Shoes_Ad.blend`): leave them, never run `git clean` there. If the worktree folder
  is ever gone, run `git fetch origin` and `git switch claude/project-thread-iooy8h` in the main folder.
- Private game: **https://www.roblox.com/games/130596700822634** (place 130596700822634, universe
  10787587195). It holds the v09 release build. Roblox reported it as private.
- No Studio window was open when this was written.

## The two blockers (both wait on the owner)

**A. "Allow Mesh / Image APIs" is off for the published game.** The fighters are built at run time with
EditableMesh, so in the published place the log says `EditableMesh is not accessible. Go to the Security
Tab in Experience Settings` and `[Cast] Could not build both rigs`, and Begin Game never lights up. The owner
hit exactly this ("why cna i begin the game"). New since the Claude handoff: the switch is enforced in
Studio too once the place is opened from the cloud. The owner has the steps (Stop, File, Experience
Settings, Security, turn it on, Save, Play) and has not said whether they did it or want it done.
A build opened from a local `.rbxl` file is not affected: every earlier test ran that way with the cast
ready. So testing is not blocked. Check with `ReplicatedStorage.Wardrobe:GetAttribute("Status")` in Play
(`Ready` or `Failed`).

**B. The upload folder is not approved.** Roblox Studio, Assistant, Settings, MCP Permissions: the owner
must approve `/Users/dineshsalunke/Documents/Roblox/Soulslike`. Until then the music
(`art/music/v07/GOR_Suite_v07.mp3`) and the 14 sounds (`art/sfx/v09/wav/`) cannot be uploaded. The recipe
is in section 7 of `HANDOFF-CLAUDE-PRO.md`.

## Continue here

1. Give the owner something they can begin today. Build a fresh local file and open it in Studio:
   `~/.local/bin/rojo build default.project.json -o "/Users/dineshsalunke/GOD OF RUST/Part 1/GOR_Part1_v09b.rbxl"`
   (always a new file name; the existing `GOR_Part1_v09.rbxl` there is the same build). For a build with the
   unit specs use the new `test.project.json`. Confirm `Wardrobe` is `Ready` and Output is clean, then tell
   the owner which window to press Play in. Starting Play yourself pulls the owner into that window.
2. Ask the owner once about blocker A and blocker B.
3. Ask them to play v09 and say how the walking, the contact and the sounds feel. Nobody has judged the new
   planted feet by eye. Fix what they report first. Their theme: seamless, real contact, half a second
   matters, and the boss must not be easy.
4. Then follow section 11 of `HANDOFF-CLAUDE-PRO.md` in order: uploads once B is cleared, Vane's armor from
   the owner's reference (section 6; scripted, never run), the angry pose for his arrival, parry loudness by
   timing, effort and death voices.

Done for this handoff means: the owner has played v09 and you have their notes, or you have told them
plainly what stopped that.

## Small things that differ from the Claude file

- Tool names there start `mcp__plugin_roblox-studio_macos__`. In Codex the same tools come from the
  `Roblox_Studio` server (`open_place`, `start_stop_play`, `execute_luau`, `get_console_output`,
  `screen_capture`, `save_place`, `close_place`, `open_cloud_invoke`). Confirm it lists a Studio first.
- Scratch paths under `/private/tmp/claude-501/...` may be gone. Rebuild from the branch as in step 1.
- "Claude's local notes" and the Higgsfield credit balance do not apply to you.
- `.agents/skills/soulslike-dev/SKILL.md` appeared untracked on 15 Dec. Its advice on Sonnet, Haiku and Opus
  is for Claude and can be ignored. At a milestone, update the checkpoint at the bottom of `CLAUDE-HANDOFF.md`.
- Commits are authored as the repo owner's GitHub noreply address already set in this folder's git config.
  Pushing from this folder works.
