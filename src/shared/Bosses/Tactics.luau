--!strict
-- Choose from the current phase's move set. All observations are visible
-- movements or fight state. No queued player inputs influence a decision.
local Attacks = require(script.Parent.Parent.EnemyAttacks)
local Types = require(script.Parent.Types)

local Tactics = {}

-- What the boss can see of the player besides distance and strafe.
export type Context = {
	guard: number, -- 0..1: how much of the last few seconds the guard stance was up
	healing: boolean, -- the player is drinking a flask
	respite: boolean?, -- posture is shattered or only just back: no heel
}

Tactics.HeelGuard = 1.6 -- IronHeel weight x (1 + HeelGuard * guard)
Tactics.HealPunish = 2.5 -- thrusts at a drinking player (Comeback, LastToll)
Tactics.HealIdle = 0.15 -- idle cut short to this while the player drinks (Comeback, LastToll)

local function punishesHealing(phase: string): boolean
	return phase == "Comeback" or phase == "LastToll"
end

function Tactics.choose(
	list: { Attacks.Attack }, stats: Types.Stats, phase: string,
	last: string, previous: string, distance: number, strafe: number,
	pressure: number, health: number, roll: number, context: Context?
): Attacks.Attack?
	if #list == 0 then return nil end
	local guard = if context then math.clamp(context.guard, 0, 1) else 0
	local healing = context ~= nil and context.healing and punishesHealing(phase)
	local total = 0
	local weights: { number } = table.create(#list, 0)
	for i, attack in list do
		local id, odds = attack.Id, attack.Weights
		local w: number
		if distance <= stats.CloseRange then
			w = odds.Close
		elseif distance <= stats.MidRange then
			w = odds.Mid
		else
			w = if odds.Far > 0 then odds.Far else odds.Mid * .6
			if attack.Hits[1].Lunge >= 6 then w *= 1.26 end
		end
		if distance <= stats.CloseRange and pressure > .55 and (id == "Shove" or id == "Sweep") then
			w *= 1.42
		end
		if math.abs(strafe) > 5 then
			if attack.Hits[1].Arc >= 145 then w *= 1.45 end
			if attack.Hits[1].Arc < 65 then w *= .55 end
		end
		if phase == "LastToll" then
			if id == "TollChain" then w *= 1.65 end
			if id == "Uproot" and distance <= stats.CloseRange then w *= 1.25 end
		elseif phase == "Comeback" and id == "Thrust" and distance > stats.CloseRange then
			w *= 1.45
		elseif phase == "Duel" and health < .75 and id == "OneTwo" then
			w *= 1.8
		end
		-- A guard that stays up invites the heel.
		if id == "IronHeel" then
			w = if context and context.respite then 0 else w * (1 + Tactics.HeelGuard * guard)
		end
		-- A player drinking is a player standing still.
		if healing and (id == "Thrust" or id == "PikeThrust") then w *= Tactics.HealPunish end
		-- No immediate repeats when there is another viable choice. Reduce
		-- alternating pairs as well, so every move gets room to appear.
		if id == last then w = 0 elseif id == previous then w *= .42 end
		weights[i] = w
		total += w
	end
	if total <= 0 then return list[1] end
	local pick = math.clamp(roll, 0, 1) * total
	local fallback: Attacks.Attack? = nil
	for i, weight in weights do
		if weight > 0 then
			fallback = list[i]
			pick -= weight
			if pick <= 0 then return fallback end
		end
	end
	return fallback
end

-- The longest the boss may stand idle right now, or nil for no limit: in
-- Comeback and LastToll he does not wait while the player drinks.
function Tactics.idleCap(phase: string, context: Context?): number?
	if context and context.healing and punishesHealing(phase) then
		return Tactics.HealIdle
	end
	return nil
end

return Tactics
