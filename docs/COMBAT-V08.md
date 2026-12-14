# Combat v08: round 2 design and build contract

Owner notes (14 Dec 2026, after playing the v07 test builds), in short: more chances against Vane (one free rise when the rage meter is full); a cleaner, sharper UI with a clear "Q or middle mouse to focus" prompt; lesson slow motion far slower; out-of-reach blows must not land; hurt voices for the hero and angry grunts for the boss; the boss's mood visible in his whole body; movement and poses that ease in and out and read as human, proud at high health and desperate at low; a longer, more intense fight; and a rebuilt third phase: he throws his sword away and takes the spear, never stops attacking, cannot be posture-broken, every missed evade costs exactly half the health bar, his triple thrust drives a guarding player back and nearly breaks the guard, and the thrown sword can be picked up after an evade: one great slash staggers him two seconds, a punch follows, and three of those end him in a cutscene. Only the best players should clear it.

`docs/COMBAT-V07.md` stays in force except where this file changes it. Names, numbers and event shapes here are final for v08. Tune numbers only after a playtest and say which and why.

Do not break: the story beats (hand cut, THE BLADE BREAKS, RUST IS PATIENT, rage from 35, RUST ALWAYS WINS), remote safety (no number that matters comes from the client; every new action is rate limited and validated), single player per server, "nothing looks like Roblox", no magic (iron, rust, leather, cloth, wood, mud, moss). No asset uploads by agents. Audio ids only from `src/client/Effects.luau` and `src/shared/Voices.luau`.

## 1. Rules

### 1.1 Reach matches what is seen (bug fix)
Measured in Studio on 14 Dec: the server counted a hit at `Range + 1.5` from the boss's root, and several ranges were far past the visible weapon (Vane's grab landed at 10.5 studs while his hand reaches 4.7; Grell's backhand at 11.5 against a 7.8 blade tip; Grell's shove at 9.5 against 3).

- New `Config.Hit = { BodyRadius = 1.0 }`. A hit lands only if the player's horizontal distance is at most `hit.Range + BodyRadius` (was `+ 1.5`). `Range` now means the measured reach of the weapon or limb at the strike.
- New ranges. Vane: Overhead 10.5 (was 11), Sweep 10.5 (12.5), Combo 10.5 / 10.5 (10.5 / 11), Grab 6 (9), Thrust 14 (14.5), IronHeel 6.5 (8.5), TollChain 10.5 / 10.5 / 10.5, PikeThrust 18 (20), PikeReap 15 (17), PikeVault 11.5 (12). Grell: GuardChop 8.2 (9.5), Backhand 7.8 (10), OneTwo 8 / 8.8 (9.5 / 9.5), Shove 5 (8), Uproot 5.5 (11.5).
- The approach rule (`reach = Range + Lunge * 0.8`, start at `reach * 0.8`) is unchanged, so he simply walks closer before he swings.

### 1.2 Second wind (one free rise)
`Config.SecondWind = { Health = 50, Window = 5, Invulnerable = 1.5, BossIdle = 1.2 }`.
- When a duel hit would kill the player and the rage meter is enabled, full (fraction 1) and not burning, and the second wind has not been used this attempt: the player is not dead but **Down** (new player state `"Down"`, health 0). Server sends `Downed { window }`. The boss stops (he has no target while the player is Down) and stands over him.
- Action `Rise` (new, rate limited) within `Window` seconds: rage meter emptied, health = `Health`, posture 0 and unlocked, state Idle, no damage for `Invulnerable` seconds, boss idle at least `BossIdle`. Server sends `Risen { health }`.
- Window runs out: a normal death (`Dead`).
- Used once per attempt; a retry, a rest or a new encounter gives it back. Character attribute `SecondWind: boolean` (true while unused). Not inside a brawl or cutscene.
- A retry already returns to the phase reached (`Config.Encounter.RetryFromPhase`); that stays.

### 1.3 Lessons: far slower
`Config.Lessons`: `SlowScale 0.06` (was 0.22), `SlowLead 0.40` (0.30), `SlowMax 8` (3). The hit hangs for about six real seconds; the asked-for press still clears the slow at once. New lesson `Thrusts`: Vane, LastToll, attack `PikeTriple`, `At = 2`, `After = "Reap"`, action Dodge, slow.

### 1.4 Vane: longer, and a new last phase
`endurance = 4.0` (2400 health, was 2160): the owner asked for a longer fight. Duel and Comeback are unchanged.

New optional `Phase` fields (shared/Combat/BossPhases):
- `Unbreakable: boolean?` his posture never fills (posture damage is dropped, no Broken state, no critical strike).
- `Maim: number?` every Unblockable attack that lands in this phase does exactly `Maim * Player.MaxHealth`, whatever its Damage, the phase Damage scale or a lesson.
- `Tolls: number?` see 1.6.

LastToll becomes:
`Attacks = { "PikeThrust", "PikeTriple", "PikeReap", "PikeVault", "PikeSkewer" }, Speed = 0.85, Idle = 0.4, Damage = 1.2, PostureRegen = 0.8, Poise = 1.6, Weapon = "Pike", Unbreakable = true, Maim = 0.5, Tolls = 3, GuardAfter = nil, Exit = "Finisher"`. No IronHeel and no TollChain here.

Attacks (shared/EnemyAttacks):
- **PikeThrust** unchanged but Range 18; Weights 0.6 / 1.6 / 1.6.
- **PikeTriple** (new, guardable): three hits, Windup 0.62 / 0.40 / 0.44, Damage 22 / 22 / 26, BlockPosture 32 each, DeflectPosture 30 / 30 / 45, Range 18, Arc 30, Lunge 6 / 4 / 5, Recovery 1.25, Weights 1.6 / 2.0 / 1.0. New optional `Hit.GuardPush = 7`: a blocked hit drives the player back 7 studs. Three blocks cost 96 posture: almost a guard break from a clean bar, a guard break from anything else. So each thrust is to be evaded.
- **PikeReap**: Range 15; Weights 1.6 / 1.6 / 0.4.
- **PikeVault**: Range 11.5; Weights 0 / 0.9 / 2.6.
- **PikeSkewer** (new, Unblockable): a charging thrust. Windup 0.9, Damage 40, Range 18, Arc 24, Lunge 14, Recovery 1.5, Weights 0.8 / 1.6 / 1.8.
- `Motion.clip`: PikeTriple -> "Combo", PikeSkewer -> "Sweep".

### 1.5 The player holding a guard against the triple
`Block` gains `push: number?` and `from: Vector3?`; the client moves the body back like the Shatter push.

### 1.6 The thrown sword (the Long Toll)
`Config.Toll = { Needed = 3, TakeRange = 7, TakeTime = 0.5, Slash = { Windup = 0.5, Duration = 1.15, Damage = 60, Range = 13, Arc = 120 }, Reel = 2.0, PunchRange = 8, PunchWindup = 0.16, PunchDuration = 0.6, ThrowDistance = 16, FlightTime = 0.9, DropDistance = 6 }`.

- When LastToll begins (first time, a retry or a debug jump) Vane hurls his sword away: it lands `ThrowDistance` studs from him, inside the arena, clear of the player. The server owns a marker: an anchored, invisible, non-colliding `Part` named `TollRelic` in `workspace` at the landing point, with attributes `State` (`"Flying"`, then `"Ground"` after `FlightTime`; `"Held"`; `"Lodged"`), `From: Vector3` (where the flight started) and `FlightTime: number`. It is removed when the phase or the encounter ends.
- Action `Take` (new, rate limited): valid when the relic is `Ground`, the player is Idle and within `TakeRange`. The player is busy and open for `TakeTime` (state `"Attack"`), then holds it: `Weapon = "Toll"`, relic `Held`, event `TollTaken {}`. Nothing gates it but danger: he never stops, so the safe moment is right after an evade, while he recovers.
- With the Toll in hand every attack press (light or heavy) is the great slash (`Slash`). Guard, dodge and flask work as usual. A clean hit taken while holding it knocks it out of the hands: relic `Flying` to a point `DropDistance` studs away, `Weapon` back to `"Broken"`, event `TollLost { why = "Hit" }`.
- A slash that connects: `Damage` (inside the segment, see below), the sword stays in him (relic `Lodged`, `Weapon = "Broken"`), and Vane **reels** for `Reel` seconds: new boss state `"Reel"` (no attacks, no turning, any attack in progress is cut). Event `TollSlash { pos, stagger }`. A slash that misses is only a long recovery; he keeps the sword.
- While he reels, an attack press within `PunchRange` is the **punch**: it lands `PunchWindup` later, the toll count rises by one, and his health drops to the next third of the phase's pool. Event `TollPunch { count, of, pos }`. At most one punch per reel.
- When the reel ends (punched or not) he tears the sword out and hurls it away again (relic `Flying` then `Ground` at a new spot at least 12 studs from the last one). No punch: event `TollLost { why = "Late" }`, count unchanged.
- Health in this phase is three segments (thirds of the health he had entering it). Ordinary blows and the slash wear the current segment down but cannot cross its lower edge; only a punch breaks a segment. The third punch takes him to the phase floor and the fight ends.
- Boss attributes: `Tolls: number`, `TollsMax: number` (0 outside such a phase), `Unbreakable: boolean`.
- The end: `Exit.Finisher` becomes a brawl of Auto stages only (he sags on the lodged blade, kneels, falls; popup RUST ALWAYS WINS; kills him). It cannot fail. The old mash-and-timed finisher is removed from the flow.

### 1.7 Boss guard
Unchanged, but never in an `Unbreakable` phase (`GuardAfter = nil` there).

## 2. Wire contract

Player states: existing plus `"Down"`.
Character attributes: existing plus `SecondWind: boolean`; `Weapon` may be `"Toll"`.
Boss attributes: existing plus `Tolls`, `TollsMax`, `Unbreakable`; `State` may be `"Reel"`.
`workspace.TollRelic` as in 1.6.

Actions (client to server), new: `Rise {}`, `Take {}`.

Events (server to client), new or changed:
- `Downed { window: number }`, `Risen { health: number }`
- `Block { pos, push: number?, from: Vector3? }`
- `TollTaken {}`, `TollSlash { pos: Vector3, stagger: number }`, `TollPunch { count: number, of: number, pos: Vector3 }`, `TollLost { why: "Hit" | "Late" }`
- `PlayerHit`, `EnemyHit`, `Crit`, `Phase` unchanged (the voices hang off them).

Hero action names for `Cast.act(name, params, windup)` (the UI side calls, the body side plays; unknown names must be safe no-ops on both sides): `Crone_Take { duration }`, `Crone_TollSlash { duration }` (windup passed as the third argument), `Crone_Punch { duration }`, `Crone_Down {}`, `Crone_Rise { duration }`.

Keys: the focus keys stay Q, middle mouse and R3. `F` (and gamepad Y, and the touch critical button) is contextual: `Take` when the relic is on the ground within reach, otherwise the critical strike. `Rise` is Space, or any attack or evade input while Down.

## 3. Who owns which files

- **Server and shared rules**: `src/shared/Config.luau`, `EnemyAttacks.luau`, `Bosses/*`, `Combat/*`, `src/server/Duel.luau`, `Enemy.luau`, `Encounter.luau`, `BrawlRunner.luau`, `tests/specs/*`.
- **Client UI and feedback**: `src/client/init.client.luau`, `HUD.luau`, `Effects.luau`, `Tutor.luau`, `Danger.luau`, `UIStyle.luau`, `TouchControls.luau`, `BrawlUI.luau`, `ImpactFx.luau`.
- **Client body**: `src/client/Cast.luau`, `DuelPose.luau`, `Condition.luau`, `Movement.luau`, `BrawlPoses.luau`, `CameraRig.luau`.
- `src/shared/Voices.luau` belongs to the supervisor (asset ids only). Read it, do not edit it.

Nobody edits another owner's files. If you need something from another owner, use the contract above or leave a `-- TODO(v08):` note and report it.

## 4. Client behaviour

UI and feedback:
1. Focus prompt: while a fight is live and the player is not locked on, a small clear prompt "Q / middle mouse  FOCUS" (glyph for the current `PreferredInput`); it leaves when the lock is taken and returns after 4 s unlocked.
2. A cleaner HUD: one type scale and spacing from `UIStyle`, crisp 1 px strokes, no blurry scaled text, bars and prompts aligned to one grid, nothing overlapping at 1280x720 or on a phone. Keep the look in `docs/STYLE.md`.
3. Second wind: a small ember mark by the rage bar while `SecondWind` is true and the meter is full. On `Downed`: the screen drains, a large "RISE" with the key glyph and a ring that empties over `window`; the press sends `Rise`. On `Risen`: a hard breath in, the colour returns. FALLEN shows only on `Dead`.
4. Lessons at the new slow: the card stays readable for the whole slow, with a ring that closes on the moment to press.
5. LastToll: the boss posture bar is replaced by three toll marks (`Tolls` of `TollsMax`) when `Unbreakable`; the health bar shows the two segment notches. On an Unblockable telegraph the Danger sign and "EVADE" show every time (already built). A prompt "F  TAKE HIS SWORD" on a BillboardGui over `workspace.TollRelic` when it is `Ground` and within 14 studs, brighter for 2.5 s after a `Dodged`; with the Toll in hand a hint "one cut" then on `TollSlash` a hard prompt "STRIKE HIM" until the reel ends; `TollPunch` fills a toll mark with a heavy bell; `TollLost` a dull clatter and a short line.
6. Blocked triple: on `Block` with `push`, move the body back `push` studs from `from` over 0.16 s and shake the camera; the posture bar flashes.
7. Voices (`shared/Voices`): the hero cries out on `PlayerHit` (harder list at 30 damage or more, and on `Shatter`), groans on `Downed`, gasps on `Risen`; the boss grunts in anger on `EnemyHit` when heavy or counter and on `Crit`, snarls on `Phase`, roars on `TollPunch` and when LastToll begins. Random pick, small pitch spread, never the same one twice in a row, at most one voice per actor at a time, routed through the combat mix. An empty list plays nothing.
8. Inputs: `F` contextual as in section 2; while holding the Toll the attack inputs send `Attack` as usual (the server makes it the slash) and call `Cast.act("Crone_TollSlash", ...)` with the `Config.Toll.Slash` timings; during a reel within `PunchRange` they call `Cast.act("Crone_Punch", ...)`.

Body:
1. Everything eases: no pose or weight may start or stop on a linear ramp; use smoothstep or a critically damped spring for blends, the condition layer and the stride. `Movement`: acceleration and braking follow an ease curve (a quick but soft start, a planted, slightly longer stop), the body leans into acceleration and turns, the stride and bob scale smoothly with speed. Keep top speeds and the dodge distance.
2. Hero by health: above 70% an upright, proud guard, blade forward, slow breath, small deliberate weight shifts; 35% to 70% lower and tighter; under 35% he fights for his life (hunch, guard arm trembling, ragged breath, a stumble on the first step after a hit, slower recovery to stance). `Crone_Down`: to one knee, sword hand on the ground, head down; `Crone_Rise`: he drives up off the knee.
3. Boss mood by phase and health, in the whole body, also between attacks: Duel composed and sure (upright, slow breath, blade low, he walks); Comeback angered (shoulders forward, head down, faster breath, shorter impatient steps, the blade twitching); LastToll out of his mind (hunched over the pike, heaving, head jerking, never still, wide restless stance). On taking a heavy blow he flinches toward the side it came from and snarls back to stance.
4. LastToll opens with the throw (he hurls the sword aside, takes the pike in both hands). Show the sword from `workspace.TollRelic`: `Flying` (a turning arc from `From` over `FlightTime`), `Ground` (stuck in the soil at an angle, a faint cold glint, no glow), hidden when `Held` or `Lodged`. In the hero's hands when his `Weapon` is `"Toll"` (two-handed, it is too big for him; his own blade hidden).
5. New poses: `Crone_Take` (a pull from the ground), `Crone_TollSlash` (a full-body two-handed cut that carries him round), `Crone_Punch` (a short driving right hand), boss `State == "Reel"` (bent over the lodged blade, staggering, two seconds), PikeTriple (three driving thrusts) and PikeSkewer (a run behind the levelled pike).
6. The hero must read clearly against Vane's dusk clearing: he was nearly black in the last phase. Make the actor rim and fill light reach him (the rim sits 7 studs up with a range of 9) without lighting the ground like a lamp.

## 5. Changes after the first live runs (14 Dec 2026)

- `Config.Toll.SlashFollow = 0.3`: a great slash that lands frees the player after 0.3 s (was the full 1.15 s swing), so the punch can be reached inside the 2 s reel.
- `Config.Toll.TakeGrace = 0.25`: no blow lands while the sword is being pulled out (0.5 s) or for 0.25 s after. In the owner's runs the sword was knocked away within a second of half the pick-ups, which read as unfair. Keeping it long enough to cut is still the hard part.
- PikeTriple hit 3 uses the "Sweep" clip (the Combo clip has two contacts). `GuardBreak` carries `push` and `from` like `Block`.
- The reel hooks (`Vane_Reel`, `Vane_ReelEnd`) do not reach the client (no clip); the pose keys off the boss attribute `State == "Reel"`.
- `Config.Toll.RushSpeed = 0.94`, `RushIdle = 0.75`: after each punch that does not end him, his wind-ups and recoveries are 6% shorter and his rests 25% shorter (owner, 14 Dec: easy to learn, but the boss must not be easy to kill). After two punches: speed 0.85 to 0.75, idle 0.4 to 0.225. A retry starts the phase fresh.
- The FOCUS prompt stays hidden while a lesson or hint card is on screen.
