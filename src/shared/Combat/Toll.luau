--!strict
-- The thrown sword in Vane's last phase (Combat v08, section 1.6). Pure logic:
-- the segmented health of a phase with `Tolls`, and where a hurled sword lands.
-- The server (server/Enemy, server/Duel) owns the relic, the reel and the punch.
--
-- Health in such a phase is `count` equal segments of the pool he had
-- entering it (ceiling down to the phase floor). Ordinary blows wear the
-- current segment down but never cross its lower edge; in the last segment
-- they stop `Margin` above the floor, so only the last punch opens the exit.
-- A punch drops him to the lower edge of the segment he is in.

local Toll = {}

export type State = {
	count: number, -- segments: the punches that end him
	tolls: number, -- punches landed
	ceiling: number, -- health entering the phase
	floor: number, -- the phase floor
}

Toll.Margin = 1 -- ordinary blows in the last segment stop this far above the floor

function Toll.new(count: number, ceiling: number, floor: number): State
	return {
		count = math.max(1, math.floor(count)),
		tolls = 0,
		ceiling = ceiling,
		floor = math.min(floor, ceiling),
	}
end

-- Health at the lower edge of segment `index` (1 = the first, `count` = the floor).
function Toll.edgeOf(state: State, index: number): number
	local k = math.clamp(index, 0, state.count)
	return state.floor + (state.ceiling - state.floor) * (state.count - k) / state.count
end

-- Lower edge of the segment he is in now.
function Toll.edge(state: State): number
	return Toll.edgeOf(state, state.tolls + 1)
end

function Toll.done(state: State): boolean
	return state.tolls >= state.count
end

-- How much of an ordinary blow of `amount` lands from `health`.
function Toll.limit(state: State, health: number, amount: number): number
	if amount ~= amount or amount <= 0 then
		return 0
	end
	if Toll.done(state) then
		return amount
	end
	local edge = Toll.edge(state)
	if state.tolls + 1 >= state.count then
		edge += Toll.Margin -- the floor itself is the last punch's
	end
	return math.clamp(health - edge, 0, amount)
end

-- A punch landed: the count rises by one. Returns the health he drops to.
function Toll.punch(state: State): number
	if not Toll.done(state) then
		state.tolls += 1
	end
	return Toll.edgeOf(state, state.tolls)
end

local TAU = math.pi * 2
local STEPS = 24

-- Where a hurled sword lands: `distance` studs from (fromX, fromZ), kept within
-- `radius` of the arena centre, at least `clearPlayer` from the player and
-- `clearLast` from the last spot (when there is one). `roll` (0..1) picks the
-- first direction tried. When no direction meets every rule, the one that
-- misses them by the least is used.
function Toll.landing(
	fromX: number,
	fromZ: number,
	playerX: number,
	playerZ: number,
	lastX: number?,
	lastZ: number?,
	distance: number,
	radius: number,
	clearPlayer: number,
	clearLast: number,
	roll: number
): (number, number)
	local bestX, bestZ, bestScore = fromX, fromZ, -math.huge
	local start = math.clamp(if roll == roll then roll else 0, 0, 1) * TAU
	for i = 0, STEPS - 1 do
		local a = start + i * TAU / STEPS
		local x, z = fromX + math.cos(a) * distance, fromZ + math.sin(a) * distance
		local r = math.sqrt(x * x + z * z)
		if r > radius and r > 0 then
			x, z = x * radius / r, z * radius / r
		end
		local dp = math.sqrt((x - playerX) ^ 2 + (z - playerZ) ^ 2)
		local dl = if lastX and lastZ then math.sqrt((x - lastX) ^ 2 + (z - lastZ) ^ 2) else math.huge
		if dp >= clearPlayer and dl >= clearLast then
			return x, z
		end
		local score = math.min(dp - clearPlayer, dl - clearLast)
		if score > bestScore then
			bestX, bestZ, bestScore = x, z, score
		end
	end
	return bestX, bestZ
end

return Toll
