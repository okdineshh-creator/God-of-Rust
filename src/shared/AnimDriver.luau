--!nonstrict
-- AnimDriver: plays the Blender-made clips (shared/AnimData) on the skinned characters during gameplay.
-- It answers the hooks the combat code fires (shared/AnimHooks): Crone_<Move>, <Boss>_Atk_<Id>, <Boss>_<State>.
--
--   Client (once):  require(Shared.AnimDriver).startClient()
--   Server (once):  require(Shared.AnimDriver).startServer()
--
-- Bone.Transform does not replicate, so every pose is set on the client. The server handler only publishes
-- what the boss is doing as an attribute on the boss model; each client plays it. A model is driven only if it is
-- a skinned character (its root part holds the bone "pelvis"); for the R15 stand-ins every hook returns false
-- and the game keeps using its procedural poses.
--
-- Layers: locomotion (Idle and Run/Walk loops, blended and time-scaled by ground speed) and one action on top,
-- faded in and out. Boss attacks are time-warped so the clip's "hit" event lands exactly when the game resolves
-- the blow, whatever the phase speed is.
-- STATUS: written while Studio was unavailable (account ban, Dec 2026). Logic is not yet run in Studio.
local RunService = game:GetService("RunService")
local AnimPlayer = require(script.Parent.AnimPlayer)
local Data = script.Parent:WaitForChild("AnimData")

local AnimDriver = {}
local Driver = {}
Driver.__index = Driver

local FADE_IN = 0.08
local FADE_OUT = 0.16
local ATTR = "GOR_AnimEvent" -- "<seq>|<name>|<phase>|<duration>|<hit>|<speed>"

-- moves that keep their last pose, and moves that hand over to a loop
local HOLD = { Death = true }
local THEN_LOOP = { Broken = "BrokenLoop", GuardUp = "Guard" }
local LOOPS = { Guard = true, BrokenLoop = true }
-- hooks that end a held or looping action
local ENDS = { GuardEnd = "Guard", Idle = "*" }

local trackCache = {}
local function getTrack(name: string)
	local t = trackCache[name]
	if t == nil then
		local m = Data:FindFirstChild(name)
		t = if m then AnimPlayer.track(require(m)) else false
		trackCache[name] = t
	end
	return t or nil
end
local function hitTimes(track): { number }
	local out = {}
	for _, e in track.events do if e[2] == "hit" then table.insert(out, e[1]) end end
	table.sort(out)
	return out
end

local drivers = setmetatable({}, { __mode = "k" })

-- Returns the driver for a skinned model, or nil for anything else. `set` = clip name prefix ("Crone", "Vane", "Grell").
function AnimDriver.attach(model: Model, set: string?)
	local known = drivers[model]
	if known ~= nil then return known or nil end
	local root = model:FindFirstChild("RootPart") or model.PrimaryPart
	if not root or not root:FindFirstChild("pelvis", true) then
		drivers[model] = false
		return nil
	end
	local prefix = set or model:GetAttribute("GOR_AnimSet")
	if not prefix then
		for _, p in { "Crone", "Vane", "Grell" } do if string.find(model.Name, p, 1, true) then prefix = p end end
	end
	prefix = prefix or model.Name
	local self = setmetatable({
		model = model, root = root, prefix = prefix, player = AnimPlayer.new(model),
		idle = getTrack(prefix .. "_Idle"), move = getTrack(prefix .. "_Run") or getTrack(prefix .. "_Walk"),
		idleT = 0, moveT = 0, speed = 0, lastPos = root.Position,
		action = nil, out = nil, -- current action, and the one fading out
		onEvent = nil, -- function(driver, eventName) for footsteps, swings, hits
	}, Driver)
	drivers[model] = self
	return self
end

function AnimDriver.get(model: Model) return drivers[model] or nil end

-- Start an action clip by its short name ("Light1", "Atk_Overhead"). opts: loop, hold, rate, fadeIn.
function Driver:play(short: string, opts)
	local track = getTrack(self.prefix .. "_" .. short)
	if not track then return false end
	opts = opts or {}
	if self.action then self.out = { pose = self.pose, t = 0, len = opts.fadeIn or FADE_IN } end
	self.action = {
		short = short, track = track, t = 0, rate = opts.rate or 1, fade = 0, fadeIn = opts.fadeIn or FADE_IN,
		loop = opts.loop or track.loop or LOOPS[short] or false, hold = opts.hold or HOLD[short] or false,
		hits = hitTimes(track), stopAt = nil, ending = nil,
	}
	return true
end

-- End the current action (a loop or a held pose) with a fade back to locomotion.
function Driver:stop(short: string?)
	local a = self.action
	if a and (short == nil or short == "*" or a.short == short) and not a.ending then a.ending = 0 end
end

-- Boss attack phases. Windup: make hit number `hit` land `duration` seconds from now.
function Driver:attack(short: string, phase: string, duration: number?, hit: number?)
	local a = self.action
	if not a or a.short ~= short then
		if not self:play(short) then return false end
		a = self.action
	end
	local h = a.hits[hit or 1] or a.hits[#a.hits]
	if phase == "Windup" and h and duration and duration > 0.01 then
		a.rate = math.clamp(math.max(h - a.t, 0.01) / duration, 0.25, 4)
		a.stopAt = h -- never run past the hit before the game says it landed
	elseif phase == "Strike" then
		if h and a.t < h then a.t = h end
		a.rate = 1; a.stopAt = nil
	elseif phase == "Recover" then
		a.stopAt = nil
		local left = a.track.length - a.t
		a.rate = if duration and duration > 0.05 then math.clamp(left / duration, 0.5, 2.5) else 1
	end
	return true
end

function Driver:update(dt: number)
	-- ground speed from how far the root moved
	local pos = self.root.Position
	local d = pos - self.lastPos
	self.lastPos = pos
	local sp = if dt > 0 then Vector3.new(d.X, 0, d.Z).Magnitude / dt else 0
	if sp > 200 then sp = 0 end -- teleport
	self.speed += (sp - self.speed) * math.min(1, dt * 12)

	local pose = nil
	if self.idle then
		self.idleT += dt
		pose = AnimPlayer.sample(nil, self.idle, self.idleT)
	end
	local mv = self.move
	if mv and mv.speed > 0 then
		local w = math.clamp(self.speed / (mv.speed * 0.45), 0, 1)
		if w > 0.01 then
			local before = self.moveT
			self.moveT += dt * math.clamp(self.speed / mv.speed, 0.5, 1.7)
			local m = AnimPlayer.sample(nil, mv, self.moveT)
			pose = if pose then AnimPlayer.blend(pose, m, w) else m
			if self.onEvent and w > 0.5 then
				local len = mv.length
				for _, e in AnimPlayer.events(mv, before % len, self.moveT % len) do self.onEvent(self, e) end
			end
		else
			self.moveT = 0
		end
	end

	local a = self.action
	if a then
		local before = a.t
		a.t += dt * a.rate
		if a.stopAt and a.t > a.stopAt then a.t = a.stopAt end
		local len = a.track.length
		if a.t >= len and not a.loop then
			local nextLoop = THEN_LOOP[a.short]
			if nextLoop and getTrack(self.prefix .. "_" .. nextLoop) then
				self:play(nextLoop, { fadeIn = 0.05 })
				a = self.action
			elseif a.hold then
				a.t = len
			elseif not a.ending then
				a.ending = FADE_OUT -- already at its last frame, which matches the stance: drop it
			end
		end
		if self.onEvent and not a.loop then
			for _, e in AnimPlayer.events(a.track, before, a.t) do self.onEvent(self, e) end
		end
		a.fade = math.min(1, a.fade + dt / a.fadeIn)
		local w = a.fade
		-- one-shots fade out over their last FADE_OUT seconds; stopped loops fade from the moment they were stopped
		if a.ending then
			a.ending += dt
			w *= 1 - math.clamp(a.ending / FADE_OUT, 0, 1)
		elseif not a.loop and not a.hold then
			w *= math.clamp((len - a.t) / FADE_OUT, 0, 1)
		end
		local ap = AnimPlayer.sample(nil, a.track, a.t)
		pose = if pose then AnimPlayer.blend(pose, ap, w) else ap
		if a.ending and a.ending >= FADE_OUT then self.action = nil end
	end
	-- crossfade from the action that was interrupted
	local o = self.out
	if o and pose then
		o.t += dt
		local w = 1 - math.clamp(o.t / o.len, 0, 1)
		if w <= 0 or not o.pose then self.out = nil else pose = AnimPlayer.blend(pose, o.pose, w) end
	end
	if pose then
		self.pose = pose
		self.player:apply(pose)
	end
end

------------------------------------------------------------------------------------------ hooks
-- name = "<Set>_<Short>"; returns the short part if the name belongs to this driver's set
local function shortName(driver, name: string): string?
	local p = driver.prefix .. "_"
	if string.sub(name, 1, #p) == p then return string.sub(name, #p + 1) end
	return nil
end

-- Plays one hook on one driver. Returns true if a clip took it.
function AnimDriver.handle(driver, name: string, params): boolean
	local short = shortName(driver, name)
	if not short then return false end
	params = params or {}
	local ends = ENDS[short]
	if ends then
		driver:stop(ends)
		return true
	end
	if string.sub(short, 1, 4) == "Atk_" then
		return driver:attack(short, params.phase or "Windup", params.duration, params.hit)
	end
	if short == "Guard" then
		return driver:play(if getTrack(driver.prefix .. "_GuardUp") then "GuardUp" else "Guard")
	end
	if short == "BrokenEnd" then
		driver.action = nil -- leave the kneel loop without a fade to standing first
	end
	local rate = 1
	local track = getTrack(driver.prefix .. "_" .. short)
	if track and params.duration and params.duration > 0.05 and not HOLD[short] and not THEN_LOOP[short] and short ~= "Dodge" then
		-- a state with a set length (recoil 0.9 s, guard break 1.0 s): fit the clip to it, within reason
		rate = math.clamp(track.length / params.duration, 0.6, 1.6)
	end
	return driver:play(short, { rate = rate * (params.speed or 1) })
end

local function encode(seq: number, name: string, p): string
	return string.format("%d|%s|%s|%.3f|%d|%.3f", seq, name, p.phase or "", p.duration or 0, p.hit or 0, p.speed or 1)
end
local function decode(s: string)
	local parts = string.split(s, "|")
	if #parts < 6 then return nil end
	local dur, hit, speed = tonumber(parts[4]) or 0, tonumber(parts[5]) or 0, tonumber(parts[6]) or 1
	return parts[2], { phase = if parts[3] ~= "" then parts[3] else nil, duration = if dur > 0 then dur else nil, hit = if hit > 0 then hit else nil, speed = speed }
end

-- Server: publish boss hooks to the clients. Returns true (skip the stand-in) only for skinned models.
function AnimDriver.startServer()
	local hooks = script.Parent:FindFirstChild("AnimHooks")
	if not hooks then return false end
	local seq = 0
	require(hooks).setHandler(function(actor: Model, name: string, params)
		local root = actor:FindFirstChild("RootPart") or actor.PrimaryPart
		if not root or not root:FindFirstChild("pelvis", true) then return false end
		local short = string.match(name, "^[^_]+_(.+)$")
		if not short or not (ENDS[short] or Data:FindFirstChild(name)) then return false end
		seq += 1
		actor:SetAttribute(ATTR, encode(seq, name, params or {}))
		return true
	end)
	return true
end

-- Client: drive every attached model each frame, answer the player's own hooks, and follow what the server publishes.
function AnimDriver.startClient()
	local watched = setmetatable({}, { __mode = "k" })
	local function watch(model: Model)
		if watched[model] then return end
		watched[model] = true
		model:GetAttributeChangedSignal(ATTR):Connect(function()
			local v = model:GetAttribute(ATTR)
			local driver = AnimDriver.attach(model)
			if typeof(v) ~= "string" or not driver then return end
			local name, params = decode(v)
			if name then AnimDriver.handle(driver, name, params) end
		end)
	end
	-- a skinned character is recognised by its "pelvis" bone, whenever that arrives
	local function scan(inst: Instance)
		if inst:IsA("Bone") and inst.Name == "pelvis" then
			local model = inst:FindFirstAncestorOfClass("Model")
			if model then
				watch(model)
				AnimDriver.attach(model)
			end
		end
	end
	for _, d in workspace:GetDescendants() do scan(d) end
	workspace.DescendantAdded:Connect(function(d)
		if d:IsA("Bone") and d.Name == "pelvis" then task.defer(scan, d) end
	end)
	workspace.DescendantRemoving:Connect(function(d)
		if drivers[d] then drivers[d] = nil end
	end)
	local hooks = script.Parent:FindFirstChild("AnimHooks")
	if hooks then
		require(hooks).setHandler(function(actor: Model, name: string, params)
			local driver = AnimDriver.attach(actor)
			if not driver then return false end
			return AnimDriver.handle(driver, name, params)
		end)
	end
	RunService:BindToRenderStep("GOR_AnimDriver", Enum.RenderPriority.Character.Value + 1, function(dt)
		for model, driver in drivers do
			if driver and model.Parent then driver:update(dt) end
		end
	end)
	return true
end

return AnimDriver
