--!strict
-- The boss turns a long string of blows (Combat v07, section 1.7). Pure logic.
--
-- He lets the first `after` blows of a string land. From then on, a blow that
-- reaches him while he is neutral (not attacking, recovering, staggered or
-- broken) is turned on his blade: no health lost, and he answers at once. The
-- string starts over after `Memory` seconds without a blow, and when he turns
-- one. Blows landed while he is committed to an attack, recovering from one,
-- or open after a deflect always land: those are the openings.

local BossGuard = {}

export type Config = {
	Memory: number, -- seconds between blows before the string starts over
	PostureShare: number, -- share of the blow's posture damage a turned blow still does
	PlayerPosture: number, -- posture the player takes from a turned blow
	Riposte: number, -- his idle is cut to this many seconds: the answer
}

export type Tracker = { chain: number, last: number }

function BossGuard.new(): Tracker
	return { chain = 0, last = -math.huge }
end

function BossGuard.reset(tracker: Tracker)
	tracker.chain = 0
	tracker.last = -math.huge
end

-- A blow is about to land at `now`. `after` is the phase's GuardAfter (nil:
-- he never guards). `neutral`: he could bring his blade up. `raging`: the
-- player's rage is on, which no guard stops. True when he turns the blow.
function BossGuard.turns(tracker: Tracker, config: Config, after: number?, now: number, neutral: boolean, raging: boolean): boolean
	if now - tracker.last > config.Memory then
		tracker.chain = 0
	end
	tracker.last = now
	if after and neutral and not raging and tracker.chain >= after then
		tracker.chain = 0
		return true
	end
	tracker.chain += 1
	return false
end

return BossGuard
