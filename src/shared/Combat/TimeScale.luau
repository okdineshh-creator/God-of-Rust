--!strict
-- Slow motion. Pure logic: a set of named requests, each a scale (1 = real
-- time) and an optional lifetime in real seconds. The world runs at the
-- slowest live request, eased so the change never pops.
--
-- Roblox has no global time scale, so everything that should slow down
-- multiplies its own dt by :Get(): the boss state machine on the server, the
-- pose rig, movement and camera on the client. The server sends each request
-- to the client, which runs its own copy of this module.

local TimeScale = {}
TimeScale.__index = TimeScale

type Request = { scale: number, remaining: number? }

export type TimeScale = typeof(setmetatable(
	{} :: { requests: { [string]: Request }, value: number, target: number, rate: number },
	TimeScale
))

local MIN_SCALE = 0.05

-- `rate` is how fast the value eases toward its target (per real second).
function TimeScale.new(rate: number?): TimeScale
	return setmetatable({ requests = {}, value = 1, target = 1, rate = rate or 14 }, TimeScale)
end

local function retarget(self: TimeScale)
	local target = 1
	for _, request in self.requests do
		target = math.min(target, request.scale)
	end
	self.target = target
end

-- Ask for slow motion. `duration` is real seconds; nil holds until :Clear(id).
function TimeScale.Set(self: TimeScale, id: string, scale: number, duration: number?)
	if scale ~= scale then
		return
	end
	self.requests[id] = { scale = math.clamp(scale, MIN_SCALE, 1), remaining = duration }
	retarget(self)
end

function TimeScale.Clear(self: TimeScale, id: string)
	if self.requests[id] then
		self.requests[id] = nil
		retarget(self)
	end
end

function TimeScale.ClearAll(self: TimeScale)
	table.clear(self.requests)
	self.target = 1
end

-- Advance by real seconds; returns the current scale.
function TimeScale.Step(self: TimeScale, realDt: number): number
	if realDt <= 0 then
		return self.value
	end
	local expired = false
	for id, request in self.requests do
		local remaining = request.remaining
		if remaining then
			remaining -= realDt
			if remaining <= 0 then
				self.requests[id] = nil
				expired = true
			else
				request.remaining = remaining
			end
		end
	end
	if expired then
		retarget(self)
	end
	local alpha = 1 - math.exp(-self.rate * realDt)
	self.value += (self.target - self.value) * alpha
	if math.abs(self.target - self.value) < 0.002 then
		self.value = self.target
	end
	return self.value
end

function TimeScale.Get(self: TimeScale): number
	return self.value
end

function TimeScale.IsSlow(self: TimeScale): boolean
	return self.target < 1 or self.value < 0.999
end

return TimeScale
