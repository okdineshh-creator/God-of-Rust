--!strict
-- Voice cues (asset ids only). Every id is from Roblox's own licensed sound
-- library (the "Pro Sound Effects" catalogue on the Creator Store), so nothing
-- here is uploaded by us and nothing is lifted from another game. An empty
-- list plays nothing. See docs/COMBAT-V08.md, section 4 (voices).
--
-- Chosen from the catalogue descriptions and lengths, not by ear: if one
-- sounds wrong in play, delete its id here and nothing else needs to change.

export type Bank = { [string]: { number } }

local Voices: Bank = {
	-- "Male Scream Short Yelling Bursts": short throaty shouts, 0.7 to 0.9 s.
	HeroHurt = { 9125652443, 9125653559, 9125652427, 9125652662, 9125651364, 9125652666, 9125652675 },
	-- The longer ones of the same set, 1.1 to 1.6 s: 30 damage or more, or a shattered posture.
	HeroHurtHard = { 9125652432, 9125652963, 9125651079, 9125652466, 9125652683, 9125651408 },
	-- "Male Screams In Pain Injury Yells Agony": the groan as he drops to a knee.
	HeroDown = { 9116454870, 9116455270 },
	-- Gasps and a pained inhale: the breath in as he gets back up.
	HeroRise = { 9114029889, 9125572953, 9125573322 },
	-- The boss uses other takes of the yelling set, played lower (see Pitch).
	BossHurt = { 9125652949, 9125650883, 9125651373, 9125651635, 9125652147 },
	BossSnarl = { 9125651083, 9125652683 },
	BossRoar = { 9125652676, 9116454961, 9116455473 },
	-- v09: efforts on swings and death cries. Filled from the same licensed
	-- catalogue; an empty list plays nothing.
	HeroEffort = {},
	HeroEffortHeavy = {},
	BossEffort = {},
	BossEffortHeavy = {},
	HeroDeath = {},
	BossDeath = {},
}

return Voices
