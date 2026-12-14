--!strict
-- AnimPlayer: plays clips baked in Blender (art/tools/anim_rig.py -> src/shared/AnimData) on a skinned model.
-- No Animation assets and no uploads: a clip is plain data and every frame sets Bone.Transform directly.
-- Works on any model that uses the shared 58-bone skeleton (RootPart holding the Bones): Crone, Vane, Grell.
--
--   local player = AnimPlayer.new(model)                      -- once per character
--   local walk = AnimPlayer.track(require(AnimData.Crone_Walk)) -- once per clip (decoded and cached)
--   player:play(walk, t)                                      -- every frame
--   player:apply(AnimPlayer.blend(player:sample(a, ta), player:sample(b, tb), w))   -- crossfade

local AnimPlayer = {}
AnimPlayer.__index = AnimPlayer

export type Clip = {
	name: string, fps: number, frames: number, loop: boolean, scale: number, speed: number?,
	bones: { string }, rot: string, posBones: { string }, pos: string, root: string,
	fixed: { [string]: { number } }, events: { { any } },
}
export type Track = {
	name: string, fps: number, frames: number, length: number, loop: boolean,
	speed: number, -- locomotion loops: ground speed the feet were animated for, studs per second (0 otherwise)
	bones: { string }, rot: buffer, posBones: { string }, pos: buffer, root: buffer,
	arms: { [number]: { CFrame } }?, fixed: { [string]: CFrame }, events: { { any } },
}
export type Pose = { rot: { [string]: CFrame }, pos: { [string]: Vector3 } }

local HIP_HEIGHT_M = 0.965 -- rest pelvis height of the shared skeleton, Blender metres
local WORLD_STUDS_PER_M = 3.52832 -- 1 stud = 0.28343 m (docs/STYLE.md)

local LUT = table.create(256, 0)
do
	local chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
	for i = 1, #chars do LUT[string.byte(chars, i) + 1] = i - 1 end
end

local function decode(s: string): buffer
	local n = #s
	if n == 0 then return buffer.create(0) end
	local pad = (string.sub(s, n, n) == "=" and 1 or 0) + (string.sub(s, n - 1, n - 1) == "=" and 1 or 0)
	local size = (n // 4) * 3 - pad
	local out = buffer.create(size)
	local o = 0
	for i = 1, n, 4 do
		local a, b, c, d = string.byte(s, i, i + 3)
		local v = LUT[a + 1] * 262144 + LUT[b + 1] * 4096 + LUT[c + 1] * 64 + LUT[d + 1]
		if o < size then buffer.writeu8(out, o, v // 65536) end
		if o + 1 < size then buffer.writeu8(out, o + 1, (v // 256) % 256) end
		if o + 2 < size then buffer.writeu8(out, o + 2, v % 256) end
		o += 3
	end
	return out
end

local cache: { [any]: Track } = setmetatable({}, { __mode = "k" }) :: any

function AnimPlayer.track(clip: Clip): Track
	local cached = cache[clip]
	if cached then return cached end
	local fixed: { [string]: CFrame } = {}
	for name, q in clip.fixed do fixed[name] = CFrame.new(0, 0, 0, q[1], q[2], q[3], q[4]) end
	local t: Track = {
		name = clip.name, fps = clip.fps, frames = clip.frames, length = (clip.frames - 1) / clip.fps, loop = clip.loop,
		speed = (clip.speed or 0) * WORLD_STUDS_PER_M,
		bones = clip.bones, rot = decode(clip.rot), posBones = clip.posBones, pos = decode(clip.pos), root = decode(clip.root),
		fixed = fixed, events = clip.events,
	}
	cache[clip] = t
	return t
end

function AnimPlayer.new(model: Model, studsPerMetre: number?)
	local root = (model:FindFirstChild("RootPart") or model.PrimaryPart) :: BasePart
	assert(root, "AnimPlayer: model has no RootPart")
	local self = setmetatable({}, AnimPlayer)
	self.model = model
	self.root = root
	self.bones = {} :: { [string]: Bone }
	self.rest = {} :: { [string]: CFrame } -- rest rotation of each bone in root space
	self.restInv = {} :: { [string]: CFrame }
	local inv = root.CFrame:Inverse()
	local hip = 0
	for _, d in root:GetDescendants() do
		if d:IsA("Bone") then
			d.Transform = CFrame.identity
			self.bones[d.Name] = d
			local rel = inv * d.WorldCFrame
			self.rest[d.Name] = rel.Rotation
			self.restInv[d.Name] = rel.Rotation:Inverse()
			if d.Name == "pelvis" then hip = rel.Position.Y end
		end
	end
	local attr = model:GetAttribute("GOR_StudsPerMetre")
	self.scale = studsPerMetre or (if typeof(attr) == "number" then attr else nil) or (if hip > 0 then hip / HIP_HEIGHT_M else WORLD_STUDS_PER_M)
	return self
end

local function frameAt(track: Track, t: number): (number, number, number)
	local f = t * track.fps
	local last = track.frames - 1
	if track.loop then
		f = f % last -- the last frame of a loop equals the first
	else
		f = math.clamp(f, 0, last)
	end
	local i0 = math.floor(f)
	local i1 = math.min(i0 + 1, last)
	return i0, i1, f - i0
end

local function quat(b: buffer, o: number): CFrame
	return CFrame.new(0, 0, 0, buffer.readi16(b, o) / 32767, buffer.readi16(b, o + 2) / 32767, buffer.readi16(b, o + 4) / 32767, buffer.readi16(b, o + 6) / 32767)
end

-- Some straight-arm IK keys from the bake flip to the alternate elbow
-- solution for one frame. Reconstruct an arc once when warming the gameplay
-- clip. Pin contacts, starts and ends. Cinematics retain their exact bake.
function AnimPlayer.prepareArms(track: Track)
	if track.arms or track.loop then return end
	local pins: {[number]: boolean} = {}
	for _,event in track.events do
		if event[2]=="hit" then pins[math.round(event[1]*track.fps)+1]=true end
	end
	local arms: {[number]: { CFrame }} = {}
	local n = track.frames
	for k,name in track.bones do
		if not (name:find("arm_") or name:find("^hand_")) then continue end
		local keys={ }
		for i=1,n do keys[i]=quat(track.rot,((i-1)*#track.bones+k-1)*8) end
		local side=name:sub(-2)
		local upper,lower=table.find(track.bones,"upperarm"..side),table.find(track.bones,"lowerarm"..side)
		local wrist=name:find("^hand_") and upper and lower and arms[upper] and arms[lower]
		local function arm(i: number, k: number): CFrame
			return quat(track.rot,((i-1)*#track.bones+k-1)*8)
		end
		if wrist and upper and lower then
			for i=1,n do keys[i]=arm(i,upper)*arm(i,lower)*keys[i] end
		end
		local nextKeys = table.clone(keys)
		-- Average about the centre key so the near-180 degree turn takes
		-- the shorter arc on either side. No filtering across a hit.
		local passes=if n<=29 then 2 else 9
		for _=1,passes do
			for i=2,n-1 do
				if not pins[i] then
					local a=keys[i]:Lerp(keys[i-1],.5)
					local b=keys[i]:Lerp(keys[i+1],.5)
					nextKeys[i]=a:Lerp(b,.5)
				end
			end
			keys,nextKeys=nextKeys,keys
		end
		if wrist and upper and lower then
			for i=1,n do keys[i]=(arms[upper][i]*arms[lower][i]):Inverse()*keys[i] end
		end
		arms[k]=keys
	end
	track.arms=arms
end

-- Pose of a clip at time t (seconds). Pass `into` to reuse a table.
function AnimPlayer.sample(_self: any, track: Track, t: number, into: Pose?): Pose
	local pose: Pose = into or { rot = {}, pos = {} }
	if into then
		table.clear(into.rot)
		table.clear(into.pos)
	end
	local i0, i1, a = frameAt(track, t)
	local nb = #track.bones
	for k, name in track.bones do
		local keys=track.arms and track.arms[k]
		if keys then
			pose.rot[name]=keys[i0+1]:Lerp(keys[i1+1],a)
			continue
		end
		local q0 = quat(track.rot, (i0 * nb + k - 1) * 8)
		pose.rot[name] = if a > 0.001 then q0:Lerp(quat(track.rot, (i1 * nb + k - 1) * 8), a) else q0
	end
	for name, cf in track.fixed do pose.rot[name] = cf end
	local np = #track.posBones
	for k, name in track.posBones do
		local o0 = (i0 * np + k - 1) * 12
		local o1 = (i1 * np + k - 1) * 12
		local p0 = Vector3.new(buffer.readf32(track.pos, o0), buffer.readf32(track.pos, o0 + 4), buffer.readf32(track.pos, o0 + 8))
		local p1 = Vector3.new(buffer.readf32(track.pos, o1), buffer.readf32(track.pos, o1 + 4), buffer.readf32(track.pos, o1 + 8))
		pose.pos[name] = p0:Lerp(p1, a)
	end
	return pose
end

-- Crossfade two poses: w = 0 gives a, w = 1 gives b.
function AnimPlayer.blend(a: Pose, b: Pose, w: number, into: Pose?): Pose
	if w <= 0 then return a elseif w >= 1 then return b end
	local out: Pose = into or { rot = {}, pos = {} }
	if into then
		table.clear(out.rot)
		table.clear(out.pos)
	end
	for name, cf in a.rot do out.rot[name] = cf:Lerp(b.rot[name] or CFrame.identity, w) end
	for name, cf in b.rot do if not a.rot[name] then out.rot[name] = CFrame.identity:Lerp(cf, w) end end
	for name, p in a.pos do out.pos[name] = p:Lerp(b.pos[name] or Vector3.zero, w) end
	for name, p in b.pos do if not a.pos[name] then out.pos[name] = Vector3.zero:Lerp(p, w) end end
	return out
end

function AnimPlayer:apply(pose: Pose)
	local rest: { [string]: CFrame } = self.rest
	local restInv: { [string]: CFrame } = self.restInv
	local scale: number = self.scale
	for name, bone in self.bones do
		local q = pose.rot[name]
		local t = if q then restInv[name] * q * rest[name] else CFrame.identity
		local p = pose.pos[name]
		if p then t = CFrame.new(restInv[name] * (p * scale)) * t end
		bone.Transform = t
	end
end

function AnimPlayer:play(track: Track, t: number)
	self._pose = AnimPlayer.sample(self, track, t, self._pose)
	self:apply(self._pose)
end

function AnimPlayer:reset()
	for _, bone in self.bones do bone.Transform = CFrame.identity end
end

-- Where the clip puts the model at time t: `origin` is the CFrame of the clip's own origin in the world
-- (cinematics: CFrame.new(0, groundY, 0); gameplay moves: the character's CFrame when the move began).
function AnimPlayer.rootCFrame(track: Track, t: number, origin: CFrame?): CFrame
	local i0, i1, a = frameAt(track, t)
	local b = track.root
	local function at(i: number): (Vector3, number)
		local o = i * 16
		return Vector3.new(buffer.readf32(b, o), buffer.readf32(b, o + 4), buffer.readf32(b, o + 8)) * WORLD_STUDS_PER_M, buffer.readf32(b, o + 12)
	end
	local p0, y0 = at(i0)
	local p1, y1 = at(i1)
	local dy = (y1 - y0 + math.pi) % (2 * math.pi) - math.pi
	local cf = CFrame.new(p0:Lerp(p1, a)) * CFrame.Angles(0, y0 + dy * a, 0)
	return if origin then origin * cf else cf
end

-- Events ({time, name}) that fall in (t0, t1]: use for footsteps, hit frames, sparks.
function AnimPlayer.events(track: Track, t0: number, t1: number): { string }
	local out = {}
	for _, e in track.events do
		local te = e[1] :: number
		if te > t0 and te <= t1 then table.insert(out, e[2] :: string) end
	end
	return out
end

return AnimPlayer
