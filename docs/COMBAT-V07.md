# Combat v07: design and build contract

Owner brief (14 Dec 2026): Sekiro and Ghost of Tsushima feel. The last-moment parry must be the most satisfying thing in the game and must stagger the enemy by its size and level. Posture bars matter. Exactly three flasks. The hero must look alive (heaving when hurt, sagging when his posture is gone). Grell teaches a newcomer how to play. Vane is longer, in three phases: 1 normal, 2 a guard-breaking kick that turns the posture bar red for a long time, 3 a spear-length weapon with a vivid red "cannot be guarded" sign and a slow-motion lesson on when to press Space.

This file is the contract between the server work, the client UI work and the client body work. Names, numbers and event shapes here are final for v07. Tune numbers only after a playtest and say which and why.

Do not break: the story beats (hand cut, THE BLADE BREAKS, RUST IS PATIENT, rage from 35, finisher can fail and heal 12%, RUST ALWAYS WINS), remote safety (no number that matters comes from the client), single player per server, and the "nothing looks like Roblox" rule. No asset uploads. Use only audio asset ids already in `src/client/Effects.luau`.

## 1. Rules

### 1.1 Deflect tiers
- `Config.Deflect.Window` stays 0.20 s. New `PreciseWindow = 0.09`: a press no more than 0.09 s before impact (plus the usual `ServerTolerance` on the late side) is a **precise** deflect.
- Perfect deflect: boss takes `DeflectPosture`. Precise: `DeflectPosture * PreciseMult (1.5)` and the player pays no posture (a normal perfect still costs 4).
- New pure module `shared/Combat/Stagger.luau`:
  - `Stagger.recoil(counterTime, poise, precise)` = clamp(counterTime / poise + (precise and 0.25 or 0), 0.35, 1.6)
  - `Stagger.interrupts(poise, precise, isLast)` = isLast or (precise and poise <= 1.0)
  - `Stagger.flinch(poise)` = 0.12 / poise (seconds added to the next wind-up of a chain that was deflected but not interrupted)
- Poise: new `Stats.Poise` on a boss and optional `Phase.Poise` multiplier. Effective poise = Stats.Poise * (Phase.Poise or 1). Grell 0.9. Vane 1.2 with phase multipliers 1.0, 1.2, 1.4. So a precise deflect cuts Grell's chain and opens him for about 1.36 s, while Vane in his last phase gives about 0.54 s (0.79 s when precise). Size and level decide the stagger.

### 1.2 Player posture
- Regen scales with health: `PostureRegen * (PostureRegenMinFactor 0.45 + 0.55 * healthFraction)`, still x1.5 while guarding.
- Guard break from blocking too much is unchanged (stun 1.0 s, posture back to 40%).
- New **shattered** state (`postureLocked`): caused by any boss attack with `Shatter = true` that connects (guarded or not; only a dodge avoids it). Posture is set to max and locked. While locked the guard does nothing (hits land clean, no deflect). Dodge, move and attack still work. Recovery: after `Config.Posture.ShatterDelay` 1.5 s it drains at `ShatterRegen` 11 per second; each blow the player lands removes `HitRelief` 10 (light) or `HeavyRelief` 22 (heavy). At 0 it unlocks. The connecting hit also stuns for `ShatterStun` 0.55 s and pushes the player back `ShatterPush` 9 studs (client applies the push).

### 1.3 Flasks
Exactly 3 (`HealUses = 3`, 40 health each, 0.9 s). Refilled only by death, rest at the fire and a new encounter. No change in numbers; the HUD shows three pips.

### 1.4 Vane (2160 health, was 1800: `endurance = 3.6`)
| Phase | Health | Attacks | Speed | Idle | Damage | Regen | Poise | Notes |
|---|---|---|---|---|---|---|---|---|
| Duel | 100% to 60% | Overhead, Sweep, Combo, Grab | 1 | 1.15 | 0.9 | 1 | 1.0 | confidence |
| Comeback | 60% to 30% | Overhead, Sweep, Combo, Grab, Thrust, IronHeel | 0.9 | 0.7 | 1.15 | 0.9 | 1.2 | kick, sharper |
| LastToll | 30% to 1 hp | PikeThrust, PikeReap, PikeVault, TollChain, IronHeel | 0.88 | 0.62 | 1.2 | 0.8 | 1.4 | `Weapon = "Pike"` |

Exits are unchanged: SwordBreak brawl after Duel, THE LAST TOLL callout after Comeback, finisher at 1 hp.

New attacks (`shared/EnemyAttacks.luau`; optional fields `Shatter: boolean?`, `Push: number?`):
- **IronHeel** (kick): Unblockable, Shatter. Windup 0.85 (was 0.62 in the first draft; phase Speed made that 0.56 s, and the first playtest took three hits out of three), Damage 14, Range 8.5, Arc 75, Lunge 6, Recovery 1.55. Weights Close 1.5, Mid 0.9, Far 0.
- **PikeThrust**: deflectable. Windup 0.58, Damage 30, BlockPosture 34, DeflectPosture 60, Range 20, Arc 28, Lunge 9, Recovery 1.05. Weights 0.7 / 2.4 / 2.6.
- **PikeReap** (low sweep): Unblockable. Windup 1.05, Damage 38, Range 17, Arc 210, Lunge 4, Recovery 1.5. Weights 1.4 / 1.6 / 0.6.
- **PikeVault** (far plunge): Unblockable. Windup 1.1, Damage 42, Range 12, Arc 50, Lunge 22, Recovery 1.6. Weights 0 / 0.8 / 3.

Sharper AI (`shared/Bosses/Tactics.luau`, visible state only):
- `guard` (0..1): how much of the last few seconds the player's guard stance was up. IronHeel weight x (1 + 1.6 * guard).
- `respite`: true while the player's posture is shattered and for `Config.Posture.HeelRespite` (6 s) after it recovers. IronHeel weight is 0, so every shatter is followed by a window to strike back.
- `healing` (boolean): the player is drinking. In Comeback and LastToll, Thrust and PikeThrust weight x 2.5 and the boss cuts his idle short (timer to at most 0.15 s).

### 1.5 Lessons (server decides, client shows)
`Config.Lessons = { Enabled = true, SlowScale = 0.22, SlowLead = 0.30, SlowMax = 3.0, DamageScale = 0.5, Tries = 3 }`. Lessons are per play session and survive retries; once Done they never show again that session.

| Id | Where | Trigger | Assist |
|---|---|---|---|
| Deflect | Grell, Duel | his first attack is forced to GuardChop; `SlowLead` game-seconds before impact the fight slows to `SlowScale` | any guard press during the slow is a perfect deflect of that hit, and the slow clears at the press |
| Evade | Grell, Duel | after Deflect is Done, his second attack from then is forced to Shove; same slow | a dodge press during the slow avoids that hit, and the slow clears at the press |
| Heel | Vane, Comeback | his first attack of the phase is forced to IronHeel; slow like Reap | a dodge in the slow succeeds (changed after the first playtest: unslowed, it taught nothing) |
| Reap | Vane, LastToll | his first attack of the phase is forced to PikeReap; same slow as above | a dodge press during the slow avoids that hit |

A lesson hit that still lands does `DamageScale` damage. A missed slow lesson repeats on that boss's next matching attack, up to `Tries`, then is marked Done. Client-only hints with no server part: Focus (Q), Guard (hold to block, posture fills), Flask (R, three only), Critical (F).


## 1.7 The boss guard (added after the second live run)

The owner beat Vane in about two minutes by stringing light attacks: strings of four to six blows landed between his attacks and he never answered them. Rule, in `shared/Combat/BossGuard.luau`:

- The boss counts the player's string of landed blows. It starts over after `Config.BossGuard.Memory` (1.6 s) without a blow.
- He lets the first `Phase.GuardAfter` blows land: Grell 5, Vane 4 / 3 / 3. The next blow that reaches him while he is neutral (Idle or Approach: not attacking, recovering, staggered or broken) is turned on his blade.
- A turned blow does no health damage, `PostureShare` (0.5) of its posture damage, costs the player `PlayerPosture` (10), and cuts his idle to `Riposte` (0.2 s), so his answer comes at once. The server sends `EnemyDeflect { pos, heavy }`.
- Blows into his wind-up, his recovery, his recoil after a deflect, or his broken posture always land. The player's rage ignores the guard.

So damage now comes from openings (his recoveries, deflects, posture breaks, rage), not from mashing in neutral.

## 2. Wire contract

Character attributes (server sets): existing `Health MaxHealth Posture MaxPosture Heals State Weapon Rage RageActive RageEnabled Scripted`, new `PostureLocked: boolean`.

Boss model attributes: existing `Health MaxHealth Posture MaxPosture State Phase PhaseIndex PhaseCount BossId DisplayName Title`, new `Poise: number` (effective), `WeaponKind: string` ("Great", "Falchion" or "Pike"; from `Phase.Weapon or def.Weapon`).

Combat remote events (server to client), new or changed fields in bold:
- `Telegraph { id, label, hit, impact, unblockable, **shatter: boolean**, **reach: number** }`
- `Deflect { pos, counter, **precise: boolean**, **stagger: number** }` (`stagger` = seconds the boss is open, 0 when none)
- **`Shatter { pos, from: Vector3, push: number }`** the player was hit by a Shatter attack
- **`PostureRecovered {}`** the lock ended
- **`Lesson { id: string, state: "Show" | "Done" | "Missed", action: "Guard" | "Dodge"?, slow: boolean }`**
- Everything else unchanged.

Animation clip mapping for new attacks (`shared/Combat/DuelMotion.luau` `Motion.clip`): IronHeel -> "Grab", PikeThrust -> "Sweep", PikeReap -> "Grab", PikeVault -> "Overhead". The body work adds procedural overlays on top (kick leg, two-handed pike grip).

## 3. Who owns which files

- **Server and shared rules**: `src/shared/Config.luau`, `EnemyAttacks.luau`, `Bosses/*`, `Combat/*`, `src/server/Duel.luau`, `Enemy.luau`, `Encounter.luau`, `tests/specs/*`.
- **Client UI and feedback**: `src/client/init.client.luau`, `HUD.luau`, `Effects.luau`, `BrawlUI.luau`, `TouchControls.luau`, `Wayfarer.luau` (fonts only), new `UIStyle.luau`, `Tutor.luau`, `Danger.luau`.
- **Client body**: `src/client/Cast.luau`, `DuelPose.luau`. Public additions: `Cast.draw(actor)` (sword draw gesture, called by the UI side on `Encounter` and `ArrivalEnd`). Everything else the body side reads from attributes (`Health`, `Posture`, `PostureLocked`, `State`, `WeaponKind`, `Phase`).

Nobody edits another owner's files. If you need something from another owner, use the contract above or leave a `-- TODO(v07):` note and report it.

## 4. Client behaviour

UI and feedback:
1. `UIStyle.luau`: one place for fonts and palette. No `Enum.Font.Gotham*` or `Antique` anywhere in `src/client`. Titles Garamond, labels Merriweather (`Font.new("rbxasset://fonts/families/Merriweather.json", weight)`).
2. HUD: three flask pips; posture bar turns deep red and pulses while `PostureLocked`, with a small "BROKEN" tag; low-health edge vignette that pulses with the breath below 35% health. Replace the always-on control hint block with a quieter one that fades after 12 s.
3. `Danger.luau`: the red sign. On an unblockable telegraph: a vivid red sigil (our own mark, not a kanji and not an emoji: a broken ring with a vertical bar, built from frames or a text glyph in Garamond) on a BillboardGui above the boss's head, punching in at scale 1.6 and settling to 1, AlwaysOnTop, visible until impact; the existing red outline stays; a two-layer sting (low BELL plus high EDGE). Replace the "E V A D E" popup with a small "EVADE" under the sigil. Must read at a glance against a dark firelit scene.
4. `Tutor.luau`: lesson card (bottom centre: key glyph for the current `PreferredInput`, a verb, one short line), shown on `Lesson Show`, a quick success tick on `Done`, shake on `Missed`. A soft dark vignette while a lesson slow is active. Client hints (Focus, Guard, Flask, Critical) use the same card without slow, each once per session.
5. Reactions: precise deflect is bigger than a normal one (brighter, larger spark, higher bell, 2 extra frames of hit stop, popup "PRECISE"); `Shatter` (popup "POSTURE BROKEN", red flash, camera strike, push the body back `push` studs away from `from` over 0.18 s with the existing dodge LinearVelocity, cancel guard); `PostureRecovered` (soft chime, bar returns to amber); guard press while locked plays a dull thud and a small "posture broken" popup instead of the guard pose.
6. Call `Cast.draw(character)` and `Cast.draw(boss)` when a fight opens (`Encounter` for a new boss, `ArrivalEnd`), guarded with `if Cast.draw then`.
7. Low-health breath: a quiet looping breath made from the existing AIR and RUSH assets (slow rate, low-passed feel, one pulse per breath) while health is under 35% and the fight is live.
8. Epilogue text: write "Part Two" (the Garamond "II" renders as one glyph).

Body:
1. Condition layer on Crone's visible rig, driven by attributes and smoothed: under 35% health a forward hunch, dropped head, faster deeper breathing with the shoulders rising; above 70% posture or while locked the sword arm sags and the stance wobbles; both stack. It must sit under attack and deflect poses, not fight them.
2. `Cast.draw(actor)`: a 0.6 s draw (hand to the hip, blade swept out to guard) for Crone, and Vane or Grell bringing the weapon up from rest. No new assets.
3. Pike: when the boss's `WeaponKind` is "Pike", show a long iron pike (shaft about 15 studs, corroded head) in his hands and hide the sword; return to the sword on reset. Built from parts for now, flagged for a Blender pass.
4. IronHeel: a visible front kick with the right leg on the strike (use the existing leg solver). PikeThrust, PikeReap and PikeVault: two-handed pike grip, a straight thrust, a low wide sweep and a high plunge.
5. Shatter: Crone reels back (existing stagger, held 0.55 s).
