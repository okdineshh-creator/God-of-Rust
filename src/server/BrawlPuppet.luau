--!strict
-- Stand-in staging for a brawl: holds both fighters and moves them through
-- the beats (close the gap, clinch, lift, slam, thrown back) until real
-- two-person animations exist. Positions come from the Puppet tables on the
-- brawl stages and outcomes (shared/Bosses).
--
-- Both roots are anchored for the length of the brawl, so the server owns
-- them. The fighters stay on the line between where they stood when it
-- began. When the gap changes the player covers most of it (Crone charges,
-- Crone is thrown back); the boss gives the rest.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Brawl = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Combat"):WaitForChild("Brawl"))

local Puppet = {}
Puppet.__index = Puppet

local PLAYER_SHARE = 0.7 -- how much of a gap change the player covers
local MAX_START_GAP = 12 -- farther apart than this, the boss is brought in first
local LYING_HEIGHT = 0.22 -- root height of a body on its back, as a fraction of standing root height

type Fields = {
	playerRoot: BasePart,
	bossRoot: BasePart,
	playerStart: Vector3,
	bossStart: Vector3,
	dir: Vector3, -- unit, player -> boss, flat
	startGap: number,
	standHeight: number, -- boss root height above the ground when standing
	gap: number,
	height: number,
	pitch: number,
	fromGap: number,
	fromHeight: number,
	fromPitch: number,
	toGap: number,
	toHeight: number,
	toPitch: number,
	heightByMeter: number,
	pitchByMeter: number,
	meter: number, -- smoothed
	t: number,
	time: number,
	active: boolean,
}

export type Puppet = typeof(setmetatable({} :: Fields, Puppet))

-- Root height of a body standing on the ground under it. A fighter can be
-- taken hold of in mid-step or a moment after being placed at a spawn, so
-- the staging never trusts the height it finds them at.
local function standing(root: BasePart, hum: Humanoid?, ignore: { Instance }): Vector3
	local pos = root.Position
	if not hum then
		return pos
	end
	local params = RaycastParams.new()
	local arena = workspace:FindFirstChild("Arena")
	if arena then
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { arena }
	else
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = ignore
	end
	local hit = workspace:Raycast(pos + Vector3.new(0, 2, 0), Vector3.new(0, -40, 0), params)
	if not hit then
		return pos
	end
	return Vector3.new(pos.X, hit.Position.Y + hum.HipHeight + root.Size.Y / 2, pos.Z)
end

function Puppet.new(playerRoot: BasePart, bossRoot: BasePart, bossHumanoid: Humanoid): Puppet
	local playerModel = playerRoot.Parent
	local playerHumanoid = if playerModel then playerModel:FindFirstChildOfClass("Humanoid") else nil
	local ignore: { Instance } = {}
	if playerModel then
		table.insert(ignore, playerModel)
	end
	if bossRoot.Parent then
		table.insert(ignore, bossRoot.Parent)
	end
	local p0 = standing(playerRoot, playerHumanoid, ignore)
	local b0 = standing(bossRoot, bossHumanoid, ignore)
	local flat = Vector3.new(b0.X - p0.X, 0, b0.Z - p0.Z)
	local dir = if flat.Magnitude > 0.5 then flat.Unit else playerRoot.CFrame.LookVector * Vector3.new(1, 0, 1)
	if dir.Magnitude < 0.5 then
		dir = Vector3.zAxis
	end
	dir = dir.Unit
	local gap = flat.Magnitude
	if gap > MAX_START_GAP then
		b0 = Vector3.new(p0.X, b0.Y, p0.Z) + dir * MAX_START_GAP
		gap = MAX_START_GAP
	elseif gap < 2 then
		b0 = Vector3.new(p0.X, b0.Y, p0.Z) + dir * 2
		gap = 2
	end
	local fields: Fields = {
		playerRoot = playerRoot,
		bossRoot = bossRoot,
		playerStart = p0,
		bossStart = b0,
		dir = dir,
		startGap = gap,
		standHeight = bossHumanoid.HipHeight + bossRoot.Size.Y / 2,
		gap = gap,
		height = 0,
		pitch = 0,
		fromGap = gap,
		fromHeight = 0,
		fromPitch = 0,
		toGap = gap,
		toHeight = 0,
		toPitch = 0,
		heightByMeter = 0,
		pitchByMeter = 0,
		meter = 0,
		t = 1,
		time = 0.2,
		active = false,
	}
	return setmetatable(fields, Puppet)
end

local function apply(self: Puppet)
	local shift = self.startGap - self.gap
	local playerPos = self.playerStart + self.dir * (shift * PLAYER_SHARE)
	local bossPos = self.bossStart - self.dir * (shift * (1 - PLAYER_SHARE))
	local height = self.height + self.heightByMeter * self.meter
	local pitch = self.pitch + self.pitchByMeter * self.meter
	self.playerRoot.CFrame = CFrame.lookAt(playerPos, playerPos + self.dir)
	local bossAt = bossPos + Vector3.new(0, height, 0)
	self.bossRoot.CFrame = CFrame.lookAt(bossAt, bossAt - self.dir) * CFrame.Angles(math.rad(pitch), 0, 0)
end

-- Take hold of both fighters.
function Puppet.Begin(self: Puppet)
	self.active = true
	for _, root in { self.playerRoot, self.bossRoot } do
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		root.Anchored = true
	end
	apply(self)
end

-- Blend to a staging pose. Fields left out keep their current target.
function Puppet.To(self: Puppet, pose: Brawl.Puppet?)
	if not pose then
		return
	end
	self.fromGap, self.fromHeight, self.fromPitch = self.gap, self.height + self.heightByMeter * self.meter, self.pitch + self.pitchByMeter * self.meter
	self.gap, self.height, self.pitch = self.fromGap, self.fromHeight, self.fromPitch
	self.toGap = pose.Gap or self.toGap
	if pose.Floored then
		self.toHeight = -self.standHeight * (1 - LYING_HEIGHT)
	elseif pose.Height then
		self.toHeight = pose.Height
	elseif pose.HeightByMeter then
		self.toHeight = 0
	end
	self.toPitch = pose.Pitch or (if pose.PitchByMeter then 0 else self.toPitch)
	self.heightByMeter = pose.HeightByMeter or 0
	self.pitchByMeter = pose.PitchByMeter or 0
	self.meter = 0
	self.t = 0
	self.time = math.max(pose.Time or 0.2, 1 / 60)
end

-- `meter` is the mash fill (0..1) for meter-driven poses.
function Puppet.Step(self: Puppet, dt: number, meter: number)
	if not self.active or dt <= 0 then
		return
	end
	if self.t < 1 then
		self.t = math.min(1, self.t + dt / self.time)
		local a = self.t * self.t * (3 - 2 * self.t) -- smoothstep
		self.gap = self.fromGap + (self.toGap - self.fromGap) * a
		self.height = self.fromHeight + (self.toHeight - self.fromHeight) * a
		self.pitch = self.fromPitch + (self.toPitch - self.fromPitch) * a
	end
	self.meter += (math.clamp(meter, 0, 1) - self.meter) * (1 - math.exp(-10 * dt))
	apply(self)
end

-- Let go. A living boss is stood back up `gap` studs away first.
function Puppet.End(self: Puppet, bossAlive: boolean, gap: number)
	if not self.active then
		return
	end
	self.active = false
	if bossAlive then
		self.heightByMeter, self.pitchByMeter = 0, 0
		self.gap, self.height, self.pitch = math.max(self.gap, gap), 0, 0
		self.t = 1
		apply(self)
		self.bossRoot.Anchored = false
	end
	if self.playerRoot.Parent then
		self.playerRoot.Anchored = false
	end
end

-- Where the two bodies meet, for sparks and dust.
function Puppet.ContactPoint(self: Puppet): Vector3
	return self.playerRoot.Position:Lerp(self.bossRoot.Position, 0.5) + Vector3.new(0, 1.2, 0)
end

-- The ground under the boss, for the slam.
function Puppet.GroundPoint(self: Puppet): Vector3
	local p = self.bossRoot.Position
	return Vector3.new(p.X, self.bossStart.Y - self.standHeight, p.Z)
end

return Puppet
