--!strict
-- Voice cues (asset ids only). Filled by the supervisor from Roblox's own
-- licensed catalogue; an empty list plays nothing. See docs/COMBAT-V08.md,
-- section 4 (voices).

export type Bank = { [string]: { number } }

local Voices: Bank = {
	HeroHurt = {}, -- a short cry of pain
	HeroHurtHard = {}, -- a harder one: 30 damage or more, or a shattered posture
	HeroDown = {}, -- the groan as he drops to a knee
	HeroRise = {}, -- the breath in as he gets back up
	BossHurt = {}, -- an angry grunt on a heavy blow
	BossSnarl = {}, -- a phase change
	BossRoar = {}, -- the last phase begins; a toll is struck
}

return Voices
