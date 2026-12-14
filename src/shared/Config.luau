--!strict
-- Tuning for the duel, the rage brawl and the comeback. Every combat number
-- that is not part of a boss lives here so a playtest can be rebalanced
-- without touching logic. Boss stats, phases and brawl scripts are in
-- shared/Bosses; boss attacks are in shared/EnemyAttacks.

local Config = {}

Config.Player = {
	MaxHealth = 100,
	MaxPosture = 100,
	PostureRegen = 22, -- per second, after the delay below
	PostureRegenDelay = 1.0,
	-- Regen scales with health: PostureRegen * (MinFactor + (1 - MinFactor) * healthFraction)
	PostureRegenMinFactor = 0.45,
	WalkSpeed = 16,
	AttackWalkSpeed = 4,
	HealUses = 3,
	HealAmount = 40,
	HealTime = 0.9, -- vulnerable and slowed while drinking
	GuardBreakStun = 1.0,
	HitStun = 0.35,
	DodgeSpeed = 58,
	DodgeTime = 0.2,
	DodgeIFrames = 0.38,
	DodgeCooldown = 0.55,
}

-- Vane's base stats (shared/Bosses/Vane reads these; tuned in Studio as the Cave Warden).
Config.Enemy = {
	Name = "Cave Warden",
	MaxHealth = 600,
	MaxPosture = 300,
	Scale = 1.65, -- R15 placeholder scaled to roughly 2.9 m
	WalkSpeed = 11,
	-- Posture recovery per second = Base * (MinFactor + (1 - MinFactor) * healthFraction)
	PostureRegenBase = 30,
	PostureRegenMinFactor = 0.2,
	PostureRegenDelay = 1.6,
	BrokenTime = 3.0, -- critical strike window after posture break
	CounterTime = 0.9, -- recoil after a perfect deflect on a finishing hit
	CounterDamageMultiplier = 1.5,
	CritFraction = 0.30, -- critical strike removes 30% of max health
	IdleMin = 0.35,
	IdleMax = 1.1,
	ApproachTimeout = 3.5,
	TurnRate = 5, -- radians per second while tracking during wind-up
	CloseRange = 9,
	MidRange = 15,
}

Config.Deflect = {
	Window = 0.20, -- perfect deflect if pressed this long before impact
	MinWindow = 0.10,
	WhiffShrink = 0.04, -- each empty tap shrinks the next window ...
	WhiffDuration = 1.0, -- ... for this long
	WhiffLock = 4, -- this many empty taps in a row and the next presses only block (no mashing)
	EarlyBlockWindow = 0.6, -- an early tap inside this still blocks the hit
	ServerTolerance = 0.06, -- extra slack when the server confirms timing
	ResolveGrace = 0.08, -- server waits this long after impact for late packets
	MaxClockSkew = 0.3, -- client timestamps older than this are clamped
	PreciseWindow = 0.09, -- a perfect deflect pressed this close to impact is precise ...
	PreciseMult = 1.5, -- ... and hurts the boss's posture this much more, costing the player none
}

-- The boss turns a long string of blows and answers (shared/Combat/BossGuard).
-- How many blows he lets land first is per phase (Phase.GuardAfter).
Config.BossGuard = {
	Memory = 1.6, -- seconds between blows before the string starts over
	PostureShare = 0.5, -- a turned blow still does this share of its posture damage
	PlayerPosture = 10, -- and costs the player this much posture
	Riposte = 0.2, -- his idle is cut to this: the answer comes at once
}

-- The shattered state: a Shatter attack (Vane's iron heel) that connects
-- fills the player's posture and locks it. While locked the guard does
-- nothing. It drains after a delay, faster with every blow the player lands.
Config.Posture = {
	ShatterDelay = 1.5, -- fight seconds before the locked bar starts to drain
	ShatterRegen = 11, -- drain per fight second
	HitRelief = 10, -- removed by each light blow the player lands
	HeavyRelief = 22, -- removed by a heavy blow or a critical strike
	ShatterStun = 0.55, -- stun from the connecting hit
	ShatterPush = 9, -- studs the client pushes the player back
	HeelRespite = 6, -- seconds after the bar recovers before the boss may kick again
}

-- Where a boss blow lands (v08): the player's horizontal distance from the
-- boss's root must be at most the hit's Range (the measured reach of the
-- weapon or limb at the strike) plus this.
Config.Hit = {
	BodyRadius = 1.0,
}

-- One free rise (v08, shared/Combat/SecondWind): a duel hit that would kill
-- the player while the rage meter is full puts them Down instead.
Config.SecondWind = {
	Health = 50, -- health after the rise
	Window = 5, -- real seconds to press Rise before it is a normal death
	Invulnerable = 1.5, -- seconds of no damage after the rise
	BossIdle = 1.2, -- the boss waits at least this long after the rise
}

-- What a death costs (v09): the fight starts over from its first phase.
Config.Retry = {
	FromStart = true, -- a retry after a death resets to phase 1 (false: the phase reached, as in v08)
}

-- The arrival films (Vane's arrival, Grell's gate) and skipping them (v09).
Config.Intro = {
	Film = 7.25, -- seconds a film runs before the fight is handed over
	SkipAfter = 0.6, -- a film may be skipped once it is this old
}

-- A perfect evade (v09): a dodge pressed no more than PerfectWindow before the impact.
Config.Evade = {
	PerfectWindow = 0.14, -- seconds between the dodge stamp and the impact
	Slow = { Scale = 0.35, Duration = 0.28 }, -- time scale "Perfect", real seconds
	Rage = 10, -- added to the meter while it is enabled and not burning
}

-- Bodies do not bump (v09): the fighters never collide; the boss keeps this far off.
Config.Spacing = {
	Min = 3.2, -- studs, centre to centre: he never walks or lunges closer
}

-- The thrown sword in Vane's last phase (v08, shared/Combat/Toll).
Config.Toll = {
	Needed = 3, -- punches that end him
	TakeRange = 7, -- studs from the relic the player may take it
	TakeTime = 0.5, -- busy while pulling it out of the ground
	TakeGrace = 0.25, -- seconds after it is in the hands in which no blow lands
	Slash = { Windup = 0.5, Duration = 1.15, Damage = 60, Range = 13, Arc = 120 },
	Reel = 2.0, -- seconds he reels with the sword in him
	SlashFollow = 0.3, -- seconds after a cut that lands before the player can act again
	RushSpeed = 0.94, -- each punch that does not end him: wind-ups and recoveries times this
	RushIdle = 0.75, -- ... and the rests between his attacks times this
	PunchRange = 8,
	PunchWindup = 0.16,
	PunchDuration = 0.6,
	ThrowDistance = 16, -- studs from him the sword lands when he hurls it
	FlightTime = 0.9,
	DropDistance = 6, -- studs from the player it lands when knocked out of the hands
	PlayerClear = 9, -- a hurled sword lands at least this far from the player
	SpotClear = 12, -- ... and this far from where it lay last
	ArenaRadius = 30, -- ... and inside this radius of the arena centre
}

-- Lessons the server runs inside the duel (shared/Combat/Lessons has the
-- list). Per play session; a lesson that is Done never shows again.
Config.Lessons = {
	Enabled = true,
	SlowScale = 0.06, -- time scale while a lesson hit closes in (v08: was 0.22)
	SlowLead = 0.40, -- fight seconds before impact the slow begins (v08: was 0.30)
	SlowMax = 8, -- real seconds the slow may last at most (v08: was 3)
	DamageScale = 0.5, -- a lesson hit that still lands does this share of its damage
	Tries = 3, -- a missed slow lesson repeats up to this many times
}

Config.PlayerAttacks = {
	Light = {
		{ Windup = 0.13, Duration = 0.40, Damage = 20, Posture = 14, Range = 8.5, Arc = 110 },
		{ Windup = 0.13, Duration = 0.40, Damage = 22, Posture = 14, Range = 8.5, Arc = 110 },
		{ Windup = 0.18, Duration = 0.55, Damage = 30, Posture = 22, Range = 9.5, Arc = 90 },
	},
	Heavy = { Windup = 0.45, Duration = 0.95, Damage = 55, Posture = 45, Range = 10, Arc = 100, HitStop = 0.09 },
	ChainWindow = 0.55, -- press within this after a light ends to continue the chain
	HoldThreshold = 0.28, -- hold left mouse this long for a heavy
	Crit = { Duration = 1.1, Range = 10 },
}

-- Crone's attacks with the broken sword (Vane, phase 2): shorter reach,
-- quicker hands, lighter cuts that break posture faster.
Config.BrokenSword = {
	Light = {
		{ Windup = 0.10, Duration = 0.32, Damage = 15, Posture = 16, Range = 6.5, Arc = 110 },
		{ Windup = 0.10, Duration = 0.32, Damage = 16, Posture = 16, Range = 6.5, Arc = 110 },
		{ Windup = 0.14, Duration = 0.44, Damage = 22, Posture = 24, Range = 7, Arc = 90 },
	},
	Heavy = { Windup = 0.36, Duration = 0.8, Damage = 42, Posture = 48, Range = 7.5, Arc = 100, HitStop = 0.09 },
}

-- Rage meter (Vane, phase 2). See shared/Combat/Rage.
Config.Rage = {
	Max = 100,
	OnDeflect = 22,
	OnHit = 7,
	OnHurt = 14,
	OnBlock = 5,
	DecayDelay = 5,
	Decay = 4,
	ActiveTime = 8,
	DamageMult = 1.6,
	PostureMult = 1.5,
	Start = 35, -- the sword just broke
	HitSlowScale = 0.5, -- slow motion on a heavy blow while raging ...
	HitSlowTime = 0.22, -- ... for this many real seconds
}

-- Rage brawl (mash and timed prompts). Scripts are in shared/Bosses.
Config.Brawl = {
	PressTolerance = 0.06, -- server slack on timed presses
	PressGrace = 0.12, -- a timed prompt waits this long past its deadline for late packets
	ProgressRate = 12, -- mash meter updates sent to the client per second
	Puppet = true, -- server moves the fighters as stand-ins until real animations do
	EndGap = 7, -- studs between the fighters when a brawl hands back to the duel
	ResumeIdle = 1.4, -- seconds the boss waits before attacking again
}

-- The order of fights and what a retry does.
Config.Encounter = {
	First = "Grell",
	RetryFromPhase = true, -- a retry restarts at the phase the player reached
	PhaseIdle = 1.6, -- seconds the boss waits after a phase change
}

-- Remote call budgets per action kind (sustained per second, burst).
Config.Remote = {
	Limits = {
		Begin = { Rate = 1, Burst = 2 },
		Attack = { Rate = 6, Burst = 4 },
		Guard = { Rate = 24, Burst = 12 },
		Dodge = { Rate = 4, Burst = 3 },
		Heal = { Rate = 2, Burst = 2 },
		Crit = { Rate = 3, Burst = 2 },
		Rage = { Rate = 2, Burst = 2 },
		Brawl = { Rate = 20, Burst = 10 },
		Retry = { Rate = 1, Burst = 2 },
		Continue = { Rate = 1, Burst = 2 },
		Travel = { Rate = 4, Burst = 3 },
		Rise = { Rate = 2, Burst = 3 },
		Take = { Rate = 2, Burst = 2 },
		SkipIntro = { Rate = 2, Burst = 2 },
	},
	Default = { Rate = 4, Burst = 4 },
}

Config.Feel = {
	HitStopDeflect = 0.08,
	HitStopHeavy = 0.09,
	HitStopCrit = 0.12,
	DefaultShake = 1.0,
	ShakeSteps = { 0, 0.5, 1.0, 1.5 },
}

return Config
