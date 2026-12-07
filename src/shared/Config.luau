--!strict
-- Tuning for the grey-box duel. Every combat number lives here so a playtest
-- can be rebalanced without touching logic.

local Config = {}

Config.Player = {
	MaxHealth = 100,
	MaxPosture = 100,
	PostureRegen = 22, -- per second, after the delay below
	PostureRegenDelay = 1.0,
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
	EarlyBlockWindow = 0.6, -- an early tap inside this still blocks the hit
	ServerTolerance = 0.06, -- extra slack when the server confirms timing
	ResolveGrace = 0.08, -- server waits this long after impact for late packets
	MaxClockSkew = 0.3, -- client timestamps older than this are clamped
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

Config.Feel = {
	HitStopDeflect = 0.08,
	HitStopHeavy = 0.09,
	HitStopCrit = 0.12,
	DefaultShake = 1.0,
	ShakeSteps = { 0, 0.5, 1.0, 1.5 },
}

return Config
