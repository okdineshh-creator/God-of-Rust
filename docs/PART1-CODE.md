# Part 1 combat and boss code

What the `part1-code` work added to `src/`, how the pieces talk, and what still
has to be seen running in Studio. Written 2026-12-09 while Studio was
unavailable: **none of this has been played in the engine yet.** It builds
(`rojo build`), type checks clean, and the pure logic has 82 unit tests.

## The fights

| Boss | Phase 1 | Between | Phase 2 |
| --- | --- | --- | --- |
| **Grell**, Guard of the Low Gate (cave) | Duel with the rusty sword: GuardChop, Backhand, OneTwo, Shove | At half health: cutscene hook `Grell_HandCut` (Crone loses the sword) | The rage brawl `GrellRage`: Charge, Clinch (mash), Pummel 1 to 3 (timed), Counter (timed dodge), Lift (mash), Slam (timed, kills) |
| **Haldor Vane**, The Iron Toll (clearing) | Duel: Overhead, Sweep, Combo, Grab | At half health: brawl `VaneSwordBreak`: Bind (timed guard), Struggle (mash that can be held but not won; the blade breaks on this beat), Thrown | Comeback with the broken sword and the rage meter; Vane is faster and adds TollChain, Thrust, Uproot. At 1 health: brawl `VaneFinisher`: Opening, Drag (mash), Strike (timed, kills). Failing the Drag heals him 12% and the phase goes on |

A death restarts at the phase reached (`Config.Encounter.RetryFromPhase`).
After Grell falls, the end panel offers Continue, which loads Vane.

All numbers are data: `src/shared/Bosses/Grell.luau`, `Vane.luau`,
`src/shared/EnemyAttacks.luau`, `src/shared/Config.luau`.

## Where things live

Pure logic, no Roblox APIs, unit tested (`src/shared/Combat/`):

- `MashMeter`, `TimedPress`: the two prompt kinds.
- `Brawl`: the sequencer. A script is stages (Auto, Mash or Timed), each with
  Intro, Prompt and Outro, and outcomes that name the next stage or end the brawl.
- `BossPhases`: health floors. Damage cannot skip a phase; the hit that reaches
  the floor starts the phase's scripted exit.
- `TimeScale`: slow motion as a dt multiplier with named requests.
- `ImpactFrames`: impact frame presets (Light, Heavy, Slam, Break, Rage, Hurt).
- `Rage`, `Deflect`, `RateLimiter`, `Payload`.

Server (`src/server/`):

- `Duel`: the player's state and every remote. `Encounter`: one boss fight and
  the events between its phases. `Enemy`: the boss state machine.
  `BrawlRunner` and `BrawlPuppet`: run a brawl and stage the two bodies until
  real animations do.

Client (`src/client/`):

- `BrawlClient` and `BrawlUI`: prompts, mash bar, timed ring, letterbox, rage
  meter, title card, phase pips. `ImpactFx`: the screen grade for impact
  frames. `TimeFlow`: the client's copy of slow motion.

## Remotes

Two RemoteEvents, made by the server (`shared/Net`).

`Action` (client to server), `(kind, data)`. Every call is rate limited per
kind (`Config.Remote`) and every field is type and range checked. The client
never sends damage, health, verdicts or cooldowns.

| kind | data | notes |
| --- | --- | --- |
| Attack | `{ kind = "Light" or "Heavy", step }` | the combo step is capped by the server |
| Guard | `{ down, t }` | `t` is clamped to arrival time; one press per incoming hit can deflect |
| Dodge | `{ t }` | |
| Heal, Crit, Rage | `{}` | Rage needs a full meter |
| Brawl | `{ a = "Attack" or "Guard" or "Dodge", t }` | a prompt press |
| Retry, Continue | `{}` | only when dead, or when the boss is dead |

`Combat` (server to client), `(event, data)`: Telegraph, Deflect, Block,
GuardBreak, PlayerHit, Dodged, Miss, Whoosh, EnemyHit, EnemyBroken,
PostureBreak, Crit, Healed, Dead, Victory, Reset, Encounter, Phase, Cutscene,
CutsceneBeat, CutsceneEnd, TimeScale, Weapon, RageOn, BrawlBegin, BrawlStage,
BrawlPrompt, BrawlProgress, BrawlResult, BrawlEnd. Payloads are listed at the
top of `server/Encounter.luau` and `server/BrawlRunner.luau`.

State the client reads from attributes:

- Character: Health, MaxHealth, Posture, MaxPosture, Heals, State, Weapon
  ("Rusty", "Broken", "None"), Rage (0 to 1), RageActive, RageEnabled,
  Scripted (held by a cutscene or brawl), Dressed.
- Boss model (CollectionService tag `GOR_Boss`): BossId, DisplayName, Title,
  PhaseCount, PhaseIndex, Phase, Health, MaxHealth, Posture, MaxPosture, State.

## Animation hooks

Every move fires `AnimHooks.fire(actor, name, params)` first. If the handler
returns true the procedural stand-in is skipped; otherwise the Rig pose (and,
in a brawl, the server puppet) plays. `shared/AnimDriver` registers the one
handler on each side; `server/init.server.luau` and `client/init.client.luau`
start it.

| Name | Fired by | params |
| --- | --- | --- |
| `<Boss>_Atk_<AttackId>` | server | phase "Windup" (duration to impact, hit index), "Strike", "Recover" |
| `<Boss>_<State>`: Idle, Recoil, Broken, BrokenEnd, Death, PhaseChange | server | |
| `Crone_<Move>`: Light1 to 3, Heavy, Guard, GuardEnd, Deflect, Dodge, Heal, Crit, Stagger, GuardBreak, Death, RageOn, SwordBreak, Disarm | client | duration where it has one |
| `<Boss>_<Script>_<Stage>` and `Crone_<Script>_<Stage>` | server for the boss, client for Crone | phase "Intro" (duration), "Prompt" (speed), "Progress" (progress 0 to 1, mash stages, Crone only), "Result" (verdict, anim suffix) |
| `Grell_HandCut` | both | phase "Cutscene" (duration) |

`AnimHooks.catalog(Catalog.ById)` returns every name the data can fire.

Until a cutscene exists for `Grell_HandCut`, the server holds both fighters for
4.5 s, lands one stand-in impact and takes the sword away.

## Checks

Tools: Rojo 7.7.1, luau-lsp 1.70.1 (with the Roblox `globalTypes.d.luau`),
Lune 0.10.4.

```
rojo build default.project.json -o build.rbxl
rojo sourcemap default.project.json -o sourcemap.json
luau-lsp analyze --definitions=globalTypes.d.luau --sourcemap=sourcemap.json src
lune run tests/run.luau
```

State at the last push: the build passes; 82 tests pass; the analyzer reports
0 errors in the combat code and 3 in `shared/AnimPlayer.luau` (animation work).
selene was not run (its Roblox standard library could not be downloaded here).

A read-only review (`roblox-reviewer`) covered remote security, lifecycle,
memory and typing. Its 19 findings, none critical, were fixed except the three
below.

Left as they are, on purpose:

- Dodge gives 0.38 s of invulnerability on a 0.55 s cooldown
  (`Config.Player`). That is tuning from the original duel, to be judged by feel.
- Player position is client-owned, as for any Roblox character.
- If the boss body is ever lost under the world, only a death resets it.

## First Studio session: what to look at

Debug hook (Studio only): `game.ServerStorage.DuelDebug:Invoke(op, arg)` from
the server command bar. Ops: `"snapshot"`, `"gate"` (drop the boss to the phase
floor, which starts its scripted exit), `"encounter", "Vane"`, `"rage"`,
`"weapon", "Broken"`, `"hurtEnemy"`, `"kill"`, `"force", attackId`.

1. Start: the Grell title card shows, the boss carries the GOR_Boss tag, the
   health bar reads his name, two phase pips.
2. `"gate"` on Grell: letterbox, 4.5 s hold, one impact, the sword disappears,
   then the brawl starts. Check each prompt reads, the mash bar answers the
   press, the timed ring closes on the key, and the Lift raises him with the bar.
3. The Slam: impact frames (dark, flash, dark), dust, slow motion, his body
   stays on the ground, then "GRELL FELLED" and Continue.
4. Continue: the clearing builds, Vane's title card. `"gate"`: the sword-break
   brawl. The blade must swap to the broken model on the Struggle beat.
5. Phase 2: the rage meter shows above health and fills on deflects; F at full
   plays the rage impact, tints the screen and slows heavy hits.
6. `"gate"` again: the finisher. Fail the Drag once to see the 12% heal.
7. Die in each phase and retry: the fight restarts in that phase with the
   right weapon; a retry into Grell phase 2 restarts the brawl.
8. Things that only the engine can answer: brawl camera framing and puppet
   heights (lying body, the lift), whether server anchoring of the player reads
   smoothly on the client, boss network ownership after a brawl
   (`root:GetNetworkOwner()` should be nil), prompt timing against real latency,
   and the look of the impact grades.
