# Combat v09 contract (round 3, 14 Dec 2026)

Builds on `docs/COMBAT-V08.md`; everything there still holds unless this file changes it.
Owner's words for this round: the boss is "still beatable with easy effort"; after the one rise in
phase 3 a death should restart "from the starting", the cutscene plays again and can be skipped;
"I can still feel like blocks are touching"; "even a single half second matters"; voices "still not
that perfect"; walking should move "according to the terrain"; keep the graphics as they are;
easy to learn, never easy to win, nothing forced.

Combat numbers live only in `src/shared/Config.luau`, `EnemyAttacks.luau`, `Bosses/`.
Theme: iron, rust, leather, cloth, wood, mud, moss. No magic, no glow effects, nothing that looks like Roblox.

## 1. Rules (server)

### 1.1 A death starts the fight over
- `Config.Retry = { FromStart = true }`. `Retry` after a death resets the encounter to phase 1
  (`Encounter:Reset(false)`), full health, three flasks, rage 0, relic gone. Lessons that are done stay done.
- `Reset` event gains `fromStart = true`.
- Vane only: after such a retry his arrival film plays again (`Arrival { start, replay = true }`),
  exactly as on first arrival (player scripted "Cutscene", `ArrivalEnd` after 7.25 s).
- New action `SkipIntro {}` (rate limit `Config.Remote.Limits.SkipIntro = { Rate = 2, Burst = 2 }`):
  valid while an arrival film is playing and at least `Config.Intro.SkipAfter = 0.6` s old. It ends the
  film at once: same code path as the timer (`ArrivalEnd { skipped = true }`, then what the timer would send).
  Works for Grell's gate film and Vane's arrival, first time and replays.

### 1.2 The rise belongs to the last phase
- `SecondWind.Facts` gains `lastPhase: boolean`; `ready` requires it. Duel passes the boss's
  `BossPhases:IsLast()`. One rise per attempt, as before.
- Character attribute `SecondWind` = not used **and** the boss is in his last phase (the HUD mark follows it).

### 1.3 A perfect evade
- `Config.Evade = { PerfectWindow = 0.14, Slow = { Scale = 0.35, Duration = 0.28 }, Rage = 10 }`.
- A dodge whose stamp is no more than `PerfectWindow` before the impact is perfect:
  `Dodged { id, perfect = true }`, `TimeScale { id = "Perfect", scale, duration }` (real seconds, via the
  existing time scale stack), rage `+Rage` (only while the meter is enabled, never during a release).
- No other reward. It does not lengthen his recovery and does not change damage.
- Not during a lesson slow (the lesson already owns the time scale).

### 1.4 Spacing: bodies do not bump
- Player and boss bodies never push each other physically (collision group or equivalent; weapons and
  the world unaffected).
- `Config.Spacing = { Min = 3.2 }` studs centre to centre. The boss never walks or lunges closer than
  `Min` (lunges stop short); when the player walks into him the boss does not slide. The client keeps the
  player out of `Min` (Body list). The server clamps nothing on the player.
- Attack ranges are unchanged (v08 reach rule holds).

### 1.5 Impact time is exact
- The `Telegraph` event's `impact` (server time) is the single truth for when a boss blow lands; when a
  flinch, a slow or a phase speed moves it, a fresh `Telegraph` with the new `impact` is sent (already so).
- The player's own blows: `Swing { kind, impact }` is sent to the owner when the server accepts an attack
  (light, heavy, counter, toll slash, punch), `impact` = server time the blow is judged.
  The client drives the strike frame from it.

## 2. Wire additions

| Direction | Name | Payload |
|---|---|---|
| C to S | `SkipIntro` | `{}` |
| S to C | `Arrival` | adds `replay: boolean?` |
| S to C | `ArrivalEnd` | adds `skipped: boolean?` |
| S to C | `Reset` | adds `fromStart: boolean?` |
| S to C | `Dodged` | adds `perfect: boolean?` |
| S to C | `TimeScale` | new id `"Perfect"` |
| S to C | `Swing` | `{ kind: string, impact: number }` |

Debug: `DuelDebug` gains `die` (kill the player now, no rise) so the restart can be tested.

## 3. File ownership

| Builder | Files |
|---|---|
| Server | `src/server/*`, `src/shared/Config.luau`, `src/shared/Combat/*`, `src/shared/Bosses/*`, `src/shared/EnemyAttacks.luau`, `tests/specs/*` |
| Feel (client) | `src/client/init.client.luau`, `Effects.luau`, `ImpactFx.luau`, `HUD.luau`, `Arrival.luau`, `CameraRig.luau`, `Tutor.luau`, `Danger.luau`, `TouchControls.luau` |
| Body (client) | `src/client/Cast.luau`, `DuelPose.luau`, `Condition.luau`, `Movement.luau`, new `src/client/FootPlant.luau`, `src/shared/Footwork.luau`, `src/shared/Rig.luau` |
| Supervisor | `docs/*`, `src/shared/Voices.luau`, `src/shared/VoiceStarts.luau`, `src/shared/VoiceLevels.luau`, `.github/*` |

One builder per file. Each side nil-checks what the other side adds, so the halves can land in any order.

## 4. Client behaviour

### 4.1 Feel
1. **Skip.** While an arrival film plays (after 0.6 s) the prompt row shows `SPACE  SKIP` (pad: A, touch: tap);
   Space, evade or a tap sends `SkipIntro`. On a `replay` the letterbox comes in faster.
2. **Contact.** Every blow that lands, either way, reads as one moment at the blade:
   - the moment is `impact` (Telegraph or Swing), not the arrival of the result event; when the result
     arrives late, effects still key off the blade's position;
   - `Cast.bladePoint(who)` (Body, may be nil) gives the world point on the blade nearest the victim: sparks,
     rust flecks or cloth threads burst there, never at the victim's root;
   - `Cast.freeze(seconds)` (Body, may be nil) holds both bodies for the hit-stop
     (`Config.HitStop*`; add `HitStopLight = 0.05` on the client side constants if none exists, do not edit Config);
   - the health bar loses its chunk on that same frame; the ghost bar drains after;
   - a guarded blow sparks where the two weapons meet; a deflect rings and throws both weapons back.
3. **Perfect evade.** `Dodged.perfect`: a short, dry whoosh, a 1-frame white-less desaturation pulse (no glow),
   the word-free feedback only. No popup text.
4. **Voices.** `Voices.HeroEffort`, `HeroEffortHeavy`, `BossEffort`, `BossEffortHeavy`, `HeroDeath`, `BossDeath`
   (Supervisor adds the lists; nil-check). Efforts fire at swing start (hero) and at wind-up end (boss), never
   two voices of one fighter at once, never the same clip twice running, pitch varied by ±5%.
   `require(Shared.VoiceStarts)[id]` (seconds, may be nil; module may be empty) is where a clip's sound
   begins: start playback there (`Sound.TimePosition`).
   `require(Shared.VoiceLevels)[id]` (may be nil) multiplies the clip's volume so all clips sit at one loudness.
5. Nothing new on screen stays longer than it is needed. No extra prompts.

### 4.2 Body
1. **Feet on the ground.** New `FootPlant`: each foot ray-casts to the ground (terrain and parts, never
   characters or weapons); the ankle sits on the hit, pitched and rolled to the surface (at most 25°);
   the hips drop so the lower foot reaches; on a slope the chest leans a little against it. Hero and bosses,
   roaming and in a duel.
2. **No sliding.** The step cycle advances by distance travelled, not by time; a planted foot stays where it
   was put (world space) until it lifts; stopping settles the feet; turning on the spot takes small steps.
3. **Keep out.** The hero cannot walk inside `Config.Spacing.Min` of the boss (nil-check the config; default 3.2):
   his movement slides around that circle, eased, no bounce.
4. **Strike frames.** A boss blow's strike pose is reached exactly at the Telegraph's `impact`, whatever the
   phase speed, flinch or slow; the hero's at `Swing.impact`. Wind-ups stretch or squeeze to fit; the strike
   itself keeps its speed.
5. **`Cast.bladePoint(who: "Hero" | "Boss"): Vector3?`** and **`Cast.freeze(seconds: number)`** as in 4.1.
6. Blows that land move the victim: a short eased slide (0.4 to 0.9 studs by weight) away from the blade's
   travel, feet re-planting after.
