--!strict
-- The client's copy of the fight's slow motion. The server sends TimeScale
-- events (see server/Duel.slow); everything the client animates multiplies
-- its dt by TimeFlow.get(). Purely presentation: no verdict depends on it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TimeScale = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Combat"):WaitForChild("TimeScale"))

local TimeFlow = {}

local flow = TimeScale.new()

-- A TimeScale event: { id, scale?, duration? } or { clear = true }.
function TimeFlow.apply(data: { [string]: any })
	if data.clear then
		flow:ClearAll()
		return
	end
	local id = data.id
	if typeof(id) ~= "string" then
		return
	end
	local scale = data.scale
	if typeof(scale) == "number" then
		local duration = data.duration
		flow:Set(id, scale, if typeof(duration) == "number" then duration else nil)
	else
		flow:Clear(id)
	end
end

-- Advance by real seconds; returns the current scale (1 = normal speed).
function TimeFlow.step(realDt: number): number
	return flow:Step(realDt)
end

function TimeFlow.get(): number
	return flow:Get()
end

function TimeFlow.reset()
	flow:ClearAll()
end

return TimeFlow
