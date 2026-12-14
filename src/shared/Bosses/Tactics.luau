--!strict
-- Choose from the current phase's move set. All observations are visible
-- movements or fight state. No queued player inputs influence a decision.
local Attacks = require(script.Parent.Parent.EnemyAttacks)
local Types = require(script.Parent.Types)

local Tactics = {}

function Tactics.choose(
	list: { Attacks.Attack }, stats: Types.Stats, phase: string,
	last: string, previous: string, distance: number, strafe: number,
	pressure: number, health: number, roll: number
): Attacks.Attack?
	if #list == 0 then return nil end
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

return Tactics
