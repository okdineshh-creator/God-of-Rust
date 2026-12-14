--!strict
-- One free rise (Combat v08, section 1.2). Pure logic: may a hit that would
-- kill the player put them Down instead? The duel (server/Duel) owns the Down
-- state, the window and the Rise action.

local SecondWind = {}

export type Facts = {
	rageEnabled: boolean, -- the meter exists in this phase
	rageFraction: number, -- 0..1, before the killing hit adds to it
	rageActive: boolean, -- the rage is burning
	used: boolean, -- already risen this attempt
	scripted: boolean, -- inside a brawl or cutscene
	lastPhase: boolean, -- the boss is in his last phase (v09: the rise belongs to it)
}

function SecondWind.ready(facts: Facts): boolean
	return facts.lastPhase
		and facts.rageEnabled
		and not facts.rageActive
		and facts.rageFraction >= 1
		and not facts.used
		and not facts.scripted
end

return SecondWind
