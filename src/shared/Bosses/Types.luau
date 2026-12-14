--!strict
-- Shared types for boss definitions (data only).

local Combat = script.Parent.Parent.Combat
local BossPhases = require(Combat.BossPhases)
local Brawl = require(Combat.Brawl)

export type Stats = {
	MaxHealth: number,
	MaxPosture: number,
	WalkSpeed: number,
	PostureRegenBase: number,
	PostureRegenMinFactor: number,
	PostureRegenDelay: number,
	BrokenTime: number, -- critical strike window after a posture break
	CounterTime: number, -- recoil after a perfect deflect on a finishing hit
	CounterDamageMultiplier: number,
	CritFraction: number, -- share of max health a critical strike removes
	IdleMin: number,
	IdleMax: number,
	ApproachTimeout: number,
	TurnRate: number,
	CloseRange: number,
	MidRange: number,
	Poise: number, -- size and level: how hard a deflect staggers him (shared/Combat/Stagger)
}

-- What happens when a phase starts (Enter) or when its health floor is
-- reached (Exit). Steps run in this order: cutscene, brawl, then the changes.
export type Event = {
	Cutscene: string?, -- cutscene hook name; both fighters are frozen while it plays
	CutsceneTime: number?, -- seconds the server holds the fight for it
	Brawl: string?, -- brawl script id (key of Definition.Brawls)
	SetWeapon: ("Rusty" | "Broken" | "None")?, -- the player's weapon after the event
	Rage: boolean?, -- turn the rage meter on or off after the event
	BreakHeal: number?, -- if the brawl ends "Break": boss health restored (fraction of max) and the phase resumes
	Callout: string?, -- HUD title card after the event
}

export type Definition = {
	Id: string,
	Name: string, -- shown on the health bar
	Title: string, -- title card under the name
	ModelName: string,
	Arena: "Cave" | "Clearing",
	Mannequin: string, -- key of server/Mannequin specs (stand-in body)
	Weapon: "Great" | "Falchion" | "Pike", -- a phase may swap it (Phase.Weapon)
	Stats: Stats,
	Phases: { BossPhases.Phase },
	Enter: { [string]: Event }, -- keyed by phase Id
	Exit: { [string]: Event }, -- keyed by phase Exit name
	Brawls: { [string]: Brawl.Script },
	Next: string?, -- boss fought after this one
}

return {}
