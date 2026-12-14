--!strict
-- Grell, the cave guard. Seven and a half feet of plate and patience.
--
-- Phase 1 "Duel": a slow, readable sword fight that teaches deflect, block
-- and dodge. At half health Grell cuts Crone's sword hand (cutscene hook
-- "Grell_HandCut") and the sword is gone.
-- Phase 2 "Rage": the brawl. Crone goes at him bare-handed: tackle, clinch
-- (mash), three blows (timed), slip his counter (timed), lift (mash) and
-- slam (timed). The slam ends the fight.

local Types = require(script.Parent.Types)
local Brawl = require(script.Parent.Parent.Combat.Brawl)

local rage: Brawl.Script = {
	Id = "GrellRage",
	Start = "Charge",
	Stages = {
		Charge = {
			Id = "Charge",
			Kind = "Auto",
			Label = "",
			Intro = 0.7,
			Outro = 0.45,
			Puppet = { Gap = 3.2, Time = 0.7 },
			Success = { Next = "Clinch", BossDamage = 15, Impact = "Heavy", Anim = "Tackle" },
		},
		Clinch = {
			Id = "Clinch",
			Kind = "Mash",
			Action = "Attack",
			Label = "OVERPOWER",
			Intro = 0.35,
			Outro = 0.3,
			Mash = { Target = 100, Gain = 8, Decay = 12, MaxRate = 14, Duration = 5, Start = 15 },
			Puppet = { Gap = 3.0, Time = 0.25 },
			Success = { Next = "Pummel1", BossDamage = 25, Impact = "Light", Anim = "Overpower" },
			Fail = {
				Next = "Clinch",
				PlayerDamage = 14,
				Impact = "Hurt",
				Anim = "ThrownOff",
				Puppet = { Gap = 6.5, Time = 0.3 },
				Popup = "THROWN OFF",
			},
		},
		Pummel1 = {
			Id = "Pummel1",
			Kind = "Timed",
			Action = "Attack",
			Label = "STRIKE",
			Intro = 0.25,
			Outro = 0.28,
			TimeScale = 0.35,
			Timed = { At = 0.8, Early = 0.22, Late = 0.12, Perfect = 0.07 },
			Puppet = { Gap = 3.0, Time = 0.2 },
			Success = { Next = "Pummel2", BossDamage = 22, Impact = "Light", Anim = "Hit" },
			Perfect = { Next = "Pummel2", BossDamage = 30, Impact = "Heavy", Anim = "Hit" },
			Fail = { Next = "Counter", PlayerDamage = 8, Impact = "Hurt", Anim = "Blocked" },
		},
		Pummel2 = {
			Id = "Pummel2",
			Kind = "Timed",
			Action = "Attack",
			Label = "STRIKE",
			Intro = 0.2,
			Outro = 0.28,
			TimeScale = 0.35,
			Timed = { At = 0.7, Early = 0.2, Late = 0.12, Perfect = 0.07 },
			Success = { Next = "Pummel3", BossDamage = 22, Impact = "Light", Anim = "Hit" },
			Perfect = { Next = "Pummel3", BossDamage = 30, Impact = "Heavy", Anim = "Hit" },
			Fail = { Next = "Counter", PlayerDamage = 8, Impact = "Hurt", Anim = "Blocked" },
		},
		Pummel3 = {
			Id = "Pummel3",
			Kind = "Timed",
			Action = "Attack",
			Label = "STRIKE",
			Intro = 0.2,
			Outro = 0.4,
			TimeScale = 0.3,
			Timed = { At = 0.6, Early = 0.18, Late = 0.1, Perfect = 0.06 },
			Success = { Next = "Counter", BossDamage = 26, Impact = "Heavy", Anim = "Hit" },
			Perfect = { Next = "Counter", BossDamage = 36, Impact = "Heavy", Anim = "Hit" },
			Fail = { Next = "Counter", PlayerDamage = 8, Impact = "Hurt", Anim = "Blocked" },
		},
		-- Grell answers with his helmet. Slip it.
		Counter = {
			Id = "Counter",
			Kind = "Timed",
			Action = "Dodge",
			Label = "EVADE",
			Intro = 0.45,
			Outro = 0.35,
			TimeScale = 0.3,
			Timed = { At = 0.75, Early = 0.25, Late = 0.1, Perfect = 0.07 },
			Puppet = { Gap = 2.6, Pitch = -18, Time = 0.3 },
			Success = { Next = "Lift", Impact = "Light", Anim = "Slip" },
			Perfect = { Next = "Lift", BossDamage = 20, Impact = "Heavy", Anim = "SlipCounter", Popup = "COUNTER" },
			Fail = {
				Next = "Clinch",
				PlayerDamage = 18,
				Impact = "Hurt",
				Anim = "Headbutt",
				Puppet = { Gap = 6.5, Time = 0.3 },
			},
		},
		Lift = {
			Id = "Lift",
			Kind = "Mash",
			Action = "Attack",
			Label = "LIFT",
			Intro = 0.4,
			Outro = 0.3,
			Mash = { Target = 100, Gain = 7, Decay = 16, DecayRamp = 3, MaxRate = 14, Duration = 5.5, Start = 10 },
			Puppet = { Gap = 2.4, HeightByMeter = 3.25, Pitch = 8, PitchByMeter = 46, Time = 0.2 },
			Success = {
				Next = "Slam",
				Impact = "Rage",
				Anim = "Overhead",
				Puppet = { Gap = 1.2, Height = 3.8, Pitch = 80, Time = 0.3 },
			},
			Fail = {
				Next = "Pummel1",
				PlayerDamage = 16,
				Impact = "Hurt",
				Anim = "Dropped",
				Puppet = { Gap = 3.2, Height = 0, Pitch = 0, Time = 0.25 },
				Popup = "TOO HEAVY",
			},
		},
		Slam = {
			Id = "Slam",
			Kind = "Timed",
			Action = "Attack",
			Label = "SLAM",
			Intro = 0.3,
			Outro = 1.6,
			TimeScale = 0.2,
			Timed = { At = 1.0, Early = 0.3, Late = 0.2, Perfect = 0.08 },
			Puppet = { Gap = 1.2, Height = 3.8, Pitch = 85, Time = 0.2 },
			Success = {
				End = "Win",
				Kill = true,
				Impact = "Slam",
				Anim = "Slam",
				Puppet = { Gap = 5, Floored = true, Pitch = 90, Time = 0.42 },
			},
			Perfect = {
				End = "Win",
				Kill = true,
				Impact = "Slam",
				Anim = "Slam",
				Puppet = { Gap = 5, Floored = true, Pitch = 90, Time = 0.38 },
				Popup = "RUST WINS",
			},
			Fail = {
				Next = "Clinch",
				BossDamage = 30,
				PlayerDamage = 10,
				Impact = "Hurt",
				Anim = "TwistsFree",
				Puppet = { Gap = 5, Height = 0, Pitch = 0, Time = 0.3 },
			},
		},
	},
}

local Grell: Types.Definition = {
	Id = "Grell",
	Name = "Grell",
	Title = "Guard of the Low Gate",
	ModelName = "GOR_Boss_Grell",
	Arena = "Cave",
	Mannequin = "Grell",
	Weapon = "Falchion",
	Stats = {
		MaxHealth = 1200, -- 600 to disarm, the other half belongs to the brawl
		MaxPosture = 220,
		WalkSpeed = 9,
		PostureRegenBase = 26,
		PostureRegenMinFactor = 0.25,
		PostureRegenDelay = 1.8,
		BrokenTime = 3.2,
		CounterTime = 1.0,
		CounterDamageMultiplier = 1.5,
		CritFraction = 105 / 1200, -- retain the original critical damage
		IdleMin = 0.6,
		IdleMax = 1.4,
		ApproachTimeout = 3.5,
		TurnRate = 4,
		CloseRange = 8,
		MidRange = 13,
		Poise = 0.9, -- light on his feet for his size: a precise deflect cuts his chains
	},
	Phases = {
		{
			Id = "Duel",
			Floor = 0.5,
			Attacks = { "GuardChop", "Backhand", "OneTwo", "Shove" },
			Speed = 1,
			Idle = 1,
			Damage = 1,
			PostureRegen = 1,
			GuardAfter = 5, -- the first fight: he lets a long string in before he turns one
			Exit = "HandCut",
		},
		{
			Id = "Rage",
			Floor = 0,
			FloorHealth = 1,
			Attacks = {},
			Speed = 1,
			Idle = 1,
			Damage = 1,
			PostureRegen = 0,
		},
	},
	Enter = {
		Rage = { Brawl = "GrellRage" },
	},
	Exit = {
		HandCut = { Cutscene = "Grell_HandCut", CutsceneTime = 4.5, SetWeapon = "None", Callout = "RAGE" },
	},
	Brawls = { GrellRage = rage },
	Next = "Vane",
}

return Grell
