--!strict
-- Haldor Vane, "the Iron Toll". A giant with a long sword and a ring of other
-- people's keys.
--
-- Phase 1 "Duel" (100% to 60%): the full sword fight (the set tuned as the
-- Cave Warden). At 60% he brings the Long Toll down on Crone's blade: bind
-- (timed deflect), struggle (a mash that cannot be won, only fought), and the
-- rusty sword breaks.
-- Phase 2 "Comeback" (60% to 30%): Crone fights on with the broken sword.
-- Shorter reach, quicker hands, and a rage meter that builds on deflects and
-- blows. Vane is faster, can cross the field with a thrust, and kicks a guard
-- that stays up (IronHeel shatters the player's posture).
-- Phase 3 "LastToll" (30% to 1 hp): he takes up the pike. Long thrusts, a
-- low reap that cannot be guarded, a plunge from far off, the three-toll
-- chain and the heel. At one health the player has to drag him down (mash)
-- and end it (timed).

local Types = require(script.Parent.Types)
local Shared = script.Parent.Parent
local Config = require(Shared.Config)
local Brawl = require(Shared.Combat.Brawl)

local swordBreak: Brawl.Script = {
	Id = "VaneSwordBreak",
	Start = "Bind",
	Stages = {
		Bind = {
			Id = "Bind",
			Kind = "Timed",
			Action = "Guard",
			Label = "DEFLECT",
			Intro = 1.1,
			Outro = 0.35,
			TimeScale = 0.3,
			Timed = { At = 0.85, Early = 0.25, Late = 0.12, Perfect = 0.07 },
			Puppet = { Gap = 5.5, Time = 0.6 },
			Success = { Next = "Struggle", Impact = "Heavy", Anim = "Caught" },
			Perfect = { Next = "Struggle", Impact = "Heavy", Anim = "Caught" },
			Fail = { Next = "Struggle", PlayerDamage = 22, Impact = "Hurt", Anim = "CaughtLate" },
		},
		-- The bind. Vane leans his whole weight on it; the meter can be held
		-- but never won. How hard the player fights decides how much it hurts.
		Struggle = {
			Id = "Struggle",
			Kind = "Mash",
			Action = "Guard",
			Label = "RESIST",
			Intro = 0.3,
			Outro = 1.3,
			TimeScale = 0.6,
			Mash = { Target = 100, Gain = 7, Decay = 10, DecayRamp = 14, MaxRate = 14, Duration = 3.4, Start = 55, Cap = 90 },
			Puppet = { Gap = 4.6, Pitch = -12, Time = 0.3 },
			Success = { Next = "Thrown", Impact = "Break", Anim = "Snap", Popup = "THE BLADE BREAKS", Weapon = "Broken" },
			Fail = {
				Next = "Thrown",
				PlayerDamage = 30,
				MitigateByScore = 0.8,
				Impact = "Break",
				Anim = "Snap",
				Popup = "THE BLADE BREAKS",
				Weapon = "Broken",
			},
		},
		Thrown = {
			Id = "Thrown",
			Kind = "Auto",
			Label = "",
			Intro = 0.9,
			Outro = 0.7,
			Puppet = { Gap = 14, Time = 0.9 },
			Success = { End = "Win", Anim = "Rise", Impact = "Landing" },
		},
	},
}

local finisher: Brawl.Script = {
	Id = "VaneFinisher",
	Start = "Opening",
	Stages = {
		Opening = {
			Id = "Opening",
			Kind = "Auto",
			Label = "",
			Intro = 0.6,
			Outro = 0.3,
			Puppet = { Gap = 3.4, Time = 0.6 },
			Success = { Next = "Drag", Impact = "Light", Anim = "Inside" },
		},
		Drag = {
			Id = "Drag",
			Kind = "Mash",
			Action = "Attack",
			Label = "DRAG HIM DOWN",
			Intro = 0.35,
			Outro = 0.45,
			Mash = { Target = 100, Gain = 7, Decay = 14, MaxRate = 14, Duration = 5, Start = 10 },
			Puppet = { Gap = 3.2, PitchByMeter = -35, Time = 0.2 },
			Success = {
				Next = "Strike",
				Impact = "Heavy",
				Anim = "Kneels",
				Puppet = { Gap = 3.2, Height = -2.2, Pitch = -40, Time = 0.3 },
			},
			Fail = {
				End = "Break",
				PlayerDamage = 20,
				Impact = "Hurt",
				Anim = "ShakenOff",
				Puppet = { Gap = 8, Height = 0, Pitch = 0, Time = 0.3 },
				Popup = "SHAKEN OFF",
			},
		},
		Strike = {
			Id = "Strike",
			Kind = "Timed",
			Action = "Attack",
			Label = "END IT",
			Intro = 0.4,
			Outro = 2.0,
			TimeScale = 0.2,
			Timed = { At = 1.0, Early = 0.3, Late = 0.2, Perfect = 0.08 },
			Success = {
				End = "Win",
				Kill = true,
				Impact = "Slam",
				Anim = "Falls",
				Puppet = { Gap = 5, Floored = true, Pitch = 90, Time = 0.5 },
			},
			Perfect = {
				End = "Win",
				Kill = true,
				Impact = "Slam",
				Anim = "Falls",
				Puppet = { Gap = 5, Floored = true, Pitch = 90, Time = 0.5 },
				Popup = "RUST ALWAYS WINS",
			},
			Fail = {
				End = "Break",
				PlayerDamage = 15,
				Impact = "Hurt",
				Anim = "ShakenOff",
				Puppet = { Gap = 8, Height = 0, Pitch = 0, Time = 0.3 },
			},
		},
	},
}

local base = Config.Enemy
-- Extend the duel without also multiplying the damage of a critical strike.
-- 3.6 = 2160 health (v07: was 3 = 1800).
local endurance = 3.6

local Vane: Types.Definition = {
	Id = "Vane",
	Name = "Haldor Vane",
	Title = "The Iron Toll",
	ModelName = "GOR_Boss_Vane",
	Arena = "Clearing",
	Mannequin = "Vane",
	Weapon = "Great",
	Stats = {
		MaxHealth = base.MaxHealth * endurance,
		MaxPosture = base.MaxPosture,
		WalkSpeed = base.WalkSpeed,
		PostureRegenBase = base.PostureRegenBase,
		PostureRegenMinFactor = base.PostureRegenMinFactor,
		PostureRegenDelay = base.PostureRegenDelay,
		BrokenTime = base.BrokenTime,
		CounterTime = base.CounterTime,
		CounterDamageMultiplier = base.CounterDamageMultiplier,
		CritFraction = base.CritFraction / endurance,
		IdleMin = base.IdleMin,
		IdleMax = base.IdleMax,
		ApproachTimeout = base.ApproachTimeout,
		TurnRate = base.TurnRate,
		CloseRange = base.CloseRange,
		MidRange = base.MidRange,
		Poise = 1.2, -- a giant: deflects rock him less, and less again each phase
	},
	Phases = {
		{
			-- Confidence: slower to start, lighter hands.
			Id = "Duel",
			Floor = 0.6,
			Attacks = { "Overhead", "Sweep", "Combo", "Grab" },
			Speed = 1,
			Idle = 1.15,
			Damage = 0.9,
			PostureRegen = 1,
			Poise = 1.0,
			GuardAfter = 4,
			Exit = "SwordBreak",
		},
		{
			-- Sharper, and the iron heel breaks a guard that stays up.
			Id = "Comeback",
			Floor = 0.3,
			Attacks = { "Overhead", "Sweep", "Combo", "Grab", "Thrust", "IronHeel" },
			Speed = 0.9,
			Idle = 0.7,
			Damage = 1.15,
			PostureRegen = 0.9,
			Poise = 1.2,
			GuardAfter = 3,
			Exit = "LastBell",
		},
		{
			-- The pike: reach, a low reap and a plunge from across the field.
			Id = "LastToll",
			Floor = 0,
			FloorHealth = 1,
			Attacks = { "PikeThrust", "PikeReap", "PikeVault", "TollChain", "IronHeel" },
			Speed = 0.88,
			Idle = 0.62,
			Damage = 1.2,
			PostureRegen = 0.8,
			Poise = 1.4,
			GuardAfter = 3,
			Weapon = "Pike",
			Exit = "Finisher",
		},
	},
	Enter = {},
	Exit = {
		SwordBreak = { Brawl = "VaneSwordBreak", SetWeapon = "Broken", Rage = true, Callout = "RUST IS PATIENT" },
		LastBell = { Callout = "THE LAST TOLL" },
		Finisher = { Brawl = "VaneFinisher", BreakHeal = 0.12 },
	},
	Brawls = { VaneSwordBreak = swordBreak, VaneFinisher = finisher },
	Next = nil,
}

return Vane
