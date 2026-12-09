--!nonstrict
-- GOR trailer animation v02: the opening cinematic played from clips keyframed in Blender
-- (art/anim/cinematic_v02.py -> src/shared/AnimData/Cine_*.luau) through src/shared/AnimPlayer.luau.
-- Drop-in for Anim.luau (v01): same beats, same cameras, same interface, so Director.client.luau runs either.
--   Anim.new({ crone = Model, vane = Model, groundY = number }) -> anim
--   anim:step(t) -> shot state     anim:reset()     anim:bladePoint(who, studsAlong)     anim:clashPoint()
-- Expects siblings named AnimPlayer and AnimData (trailer/build/anim_v2_install.luau puts them there),
-- or the Rojo-mapped ReplicatedStorage.Shared.AnimPlayer / AnimData.
-- STATUS: written while Studio was unavailable. The player maths is checked offline (tests/anim); this file is not yet run in Studio.
local RS = game:GetService("ReplicatedStorage")
local function find(name)
	local here = script.Parent:FindFirstChild(name)
	if here then return here end
	local shared = RS:FindFirstChild("Shared")
	local inst = shared and shared:FindFirstChild(name)
	assert(inst, "AnimV2: cannot find " .. name .. " beside this module or in ReplicatedStorage.Shared")
	return inst
end
local AnimPlayer = require(find("AnimPlayer"))
local Data = find("AnimData")

local Anim = {}
local V3 = Vector3.new
local function smooth(w) return w * w * (3 - 2 * w) end
local function lerp(a, b, w) return a + (b - a) * w end
local function seg(t, a, b) return math.clamp((t - a) / (b - a), 0, 1) end

local T_HIT = 11.30
local HITSTOP = 0.14
Anim.T_HIT = T_HIT
Anim.LENGTH = 15.0

-- each actor plays its clips back to back; a new clip starts on a camera cut
local SEGMENTS = {
	crone = { { 0, "Cine_Crone_A" }, { 3.4, "Cine_Crone_B" }, { 9.6, "Cine_Crone_C" } },
	vane = { { 0, "Cine_Vane_A" }, { 9.6, "Cine_Vane_B" } },
}
-- the sword at rest, in root space and in metres of the character's own scale (measured in Blender, art/tools/anim_rig.py):
-- direction of the blade, its reach from the wrist, and the offset from the wrist bone to the blade's centre line
local BLADE = {
	crone = { dir = V3(-0.3868, 0.3341, -0.8595), length = 0.9588, off = V3(0.0453, -0.0881, -0.0546) },
	vane = { dir = V3(0, 1, 0), length = 1.3828, off = V3(0.0196, 0, -0.0542) },
}

local tracks = {}
for who, list in SEGMENTS do
	tracks[who] = {}
	for i, s in list do tracks[who][i] = { t0 = s[1], track = AnimPlayer.track(require(Data:WaitForChild(s[2]))) } end
end

-- footfalls before the hit, in trailer time, for dust and step sounds: { t, who, foot }
Anim.STEPS = {}
for who, list in tracks do
	for _, s in list do
		for _, e in s.track.events do
			local name = e[2]
			local t = s.t0 + e[1]
			if string.sub(name, 1, 5) == "step_" and t < T_HIT then table.insert(Anim.STEPS, { t = t, who = who, foot = string.sub(name, 6, 6) }) end
		end
	end
end
table.sort(Anim.STEPS, function(a, b) return a.t < b.t end)
-- sword sounds that follow the new strike: { time, sound, volume, pitch }
Anim.WHOOSH = { { 10.42, "Whoosh_Fast", 0.5, 0.85 }, { 11.02, "Whoosh_Heavy", 0.95, 0.85 } }

local function pathX(z) return 5 * math.sin(z / 38) end

function Anim.new(ctx)
	local G = ctx.groundY
	local origin = CFrame.new(0, G, 0)
	local self = {}

	local function actor(who, model)
		local p = AnimPlayer.new(model)
		local a = { player = p, bones = p.bones, model = model, root = p.root, list = tracks[who], pos = Vector3.zero }
		a.bladeLocal = p.rest.hand_r:Inverse() * BLADE[who].dir.Unit   -- blade direction in the hand bone's own axes
		a.bladeStuds = BLADE[who].length * p.scale
		a.offLocal = p.rest.hand_r:Inverse() * (BLADE[who].off * p.scale)
		return a
	end
	local crone = actor("crone", ctx.crone)
	local vane = actor("vane", ctx.vane)
	self.crone = crone; self.vane = vane

	local function pose(a, t)
		local s = a.list[1]
		for i = #a.list, 1, -1 do if t >= a.list[i].t0 then s = a.list[i]; break end end
		local lt = t - s.t0
		local cf = AnimPlayer.rootCFrame(s.track, lt, origin)
		a.model:PivotTo(cf)
		a.player:play(s.track, lt)
		a.pos = cf.Position
	end

	------------------------------------------------ camera (unchanged from v01; shot 2 rides behind Crone)
	local function shot(t)
		if t < 3.4 then
			local u = t / 3.4
			local cz = 62 - 4.6 * t
			local pos = V3(lerp(pathX(86) + 8.5, pathX(79) + 7.2, u), G + lerp(1.35, 1.9, u), lerp(86, 79.5, u))
			local look = V3(pathX(cz) * 0.6, G + 5.2, cz - 14)
			return { pos = pos, look = look, fov = 40, focus = (pos - V3(pathX(cz), G + 4, cz)).Magnitude, radius = 16, near = 0.6, far = 0.22, id = 1 }
		elseif t < 6.4 then
			local u = (t - 3.4) / 3.0
			local pos = crone.pos + V3(lerp(2.0, 1.6, u), lerp(5.95, 5.75, u), lerp(3.6, 2.9, u))
			local look = V3(-1, G + 6.0, -13.5)
			return { pos = pos, look = look, fov = 30, focus = (pos - look).Magnitude, radius = 14, near = 0.7, far = 0.15, id = 2 }
		elseif t < 9.6 then
			local u = smooth((t - 6.4) / 3.2)
			local pos = V3(lerp(4.6, 3.8, u), G + lerp(1.1, 1.35, u), lerp(5.2, 4.0, u))
			local look = V3(-1, G + lerp(4.6, 6.6, smooth(seg(t, 6.9, 8.9))), lerp(-14.0, -12.4, u))
			return { pos = pos, look = look, fov = 46, focus = (pos - look).Magnitude, radius = 10, near = 0.35, far = 0.3, id = 3 }
		elseif t < 12.6 then
			local u = (t - 9.6) / 3.0
			local pos = V3(-18.5, G + 1.5, lerp(0.2, 1.6, u))
			local look = V3(0, G + lerp(5.0, 5.6, u), 0.8)
			return { pos = pos, look = look, fov = 44, focus = 18.5, radius = 9, near = 0.4, far = 0.35, id = 4 }
		else
			local u = seg(t, 12.6, 13.9)
			local pos = V3(lerp(0.9, 0.5, u), G + lerp(4.9, 5.1, u), lerp(10.4, 9.8, u))
			local look = V3(-1.5, G + 6.9, 0)
			return { pos = pos, look = look, fov = 32, focus = 8, radius = 5, near = 0.3, far = 0.5, id = 5 }
		end
	end

	function self:step(t)
		local ta = t   -- hitstop: poses freeze for 0.14 s on impact, camera keeps running
		if t > T_HIT then ta = T_HIT + math.max(0, t - T_HIT - HITSTOP) end
		pose(crone, ta)
		pose(vane, ta)
		local s = shot(t)
		local drift = V3(math.noise(t * 0.55, 1.3), math.noise(t * 0.55, 7.7), math.noise(t * 0.55, 4.1))
		s.pos += drift * 0.07; s.look += V3(drift.Z, drift.X, drift.Y) * 0.1
		s.fade = math.max(1 - seg(t, 0.05, 0.7), seg(t, 13.82, 13.9))   -- black overlay
		s.title = smooth(seg(t, 14.0, 14.5))
		s.hit = t >= T_HIT
		s.trail = t > 10.95 and t < T_HIT + 0.12   -- the down-stroke starts on frame 330 (11.0 s)
		s.t = t
		s.sinceHit = t - T_HIT
		return s
	end
	function self:reset() crone.player:reset(); vane.player:reset() end

	local function blade(a)
		local cf = a.bones.hand_r.TransformedWorldCFrame
		return cf.Position + cf.Rotation * a.offLocal, cf.Rotation * a.bladeLocal
	end
	-- a point on a sword, `along` studs from the hand
	function self:bladePoint(which, along)
		local p, d = blade((which == "crone") and crone or vane)
		return p + d * along
	end
	-- where the two blades are closest (the spark point of the clash); second result = gap between them in studs
	function self:clashPoint()
		local p1, d1 = blade(vane); local p2, d2 = blade(crone)
		local r = p1 - p2
		local b = d1:Dot(d2); local d = d1:Dot(r); local e = d2:Dot(r)
		local den = 1 - b * b
		local s1 = (den > 1e-4) and (b * e - d) / den or 0
		s1 = math.clamp(s1, 0, vane.bladeStuds)
		local s2 = math.clamp(e + b * s1, 0, crone.bladeStuds)
		local a, c = p1 + d1 * s1, p2 + d2 * s2
		return (a + c) / 2, (a - c).Magnitude   -- the point, and how far apart the two centre lines are there
	end
	return self
end
return Anim
