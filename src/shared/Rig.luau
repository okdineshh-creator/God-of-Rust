--!strict
-- Procedural pose driver for R15 placeholders. Blends each joint between the
-- rest pose and named poses (see EnemyAttacks.Pose). Works with classic
-- Motor6D joints (C0) and the newer AnimationConstraint joints (by rotating
-- Attachment0, which is the constraint's equivalent of C0). No uploaded animations
-- are needed for the grey box. Call :Step(dt) every frame; a dt of 0 holds
-- the pose, which is how hit stop freezes a fighter.

local Rig = {}
Rig.__index = Rig

local JOINTS: { [string]: string } = {
	RightShoulder = "RightUpperArm",
	LeftShoulder = "LeftUpperArm",
	Waist = "UpperTorso",
	RightElbow = "RightLowerArm",
	LeftElbow = "LeftLowerArm",
}

local LEGS: { [string]: string } = {
	RightHip = "RightUpperLeg",
	LeftHip = "LeftUpperLeg",
	RightKnee = "RightLowerLeg",
	LeftKnee = "LeftLowerLeg",
	RightAnkle = "RightFoot",
	LeftAnkle = "LeftFoot",
	Root = "LowerTorso",
}

type Joint = { get: () -> CFrame, set: (CFrame) -> (), rest: CFrame, from: CFrame, to: CFrame }
export type Rig = typeof(setmetatable(
	{} :: { joints: { [string]: Joint }, legs: { [string]: Joint }, t: number, duration: number },
	Rig
))

local function rotation(angles: { number }): CFrame
	return CFrame.fromEulerAnglesYXZ(math.rad(angles[1]), math.rad(angles[2]), math.rad(angles[3]))
end

local function bind(model: Model, name: string, partName: string): Joint?
	local part = model:FindFirstChild(partName)
	local joint = part and part:FindFirstChild(name)
	if joint and joint:IsA("Motor6D") then
		local m = joint
		return {
			get = function()
				return m.C0
			end,
			set = function(cf)
				m.C0 = cf
			end,
			rest = m.C0,
			from = m.C0,
			to = m.C0,
		}
	elseif joint and joint:IsA("AnimationConstraint") and joint.Attachment0 then
		local a = joint.Attachment0 :: Attachment
		return {
			get = function()
				return a.CFrame
			end,
			set = function(cf)
				a.CFrame = cf
			end,
			rest = a.CFrame,
			from = a.CFrame,
			to = a.CFrame,
		}
	end
	return nil
end

function Rig.new(model: Model): Rig
	local joints: { [string]: Joint } = {}
	local legs: { [string]: Joint } = {}
	for name, partName in JOINTS do
		local joint = bind(model, name, partName)
		if joint then
			joints[name] = joint
		end
	end
	for name, partName in LEGS do
		local joint = bind(model, name, partName)
		if joint then
			legs[name] = joint
		end
	end
	return setmetatable({ joints = joints, legs = legs, t = 1, duration = 1 }, Rig)
end

-- Permanent base pose under every other pose (e.g. an injured arm).
function Rig.SetBase(self: Rig, pose: { [string]: { number } })
	for name, angles in pose do
		local j = self.joints[name]
		if j then
			j.rest = j.rest * rotation(angles)
			j.to = j.rest
			j.set(j.rest)
		end
	end
end

-- Directly offset a leg joint from rest (procedural walk); legs are not blended.
function Rig.SetLeg(self: Rig, name: string, offset: CFrame)
	local j = self.legs[name]
	if j then
		j.set(j.rest * offset)
	end
end

-- Blend to a pose (nil = rest) over duration seconds.
function Rig.To(self: Rig, pose: { [string]: { number } }?, duration: number)
	for name, joint in self.joints do
		joint.from = joint.get()
		local angles = pose and pose[name]
		joint.to = if angles then joint.rest * rotation(angles) else joint.rest
	end
	self.t = 0
	self.duration = math.max(duration, 1e-3)
end

function Rig.Step(self: Rig, dt: number)
	if self.t >= 1 then
		return
	end
	self.t = math.min(1, self.t + dt / self.duration)
	local a = 1 - (1 - self.t) ^ 3 -- ease out cubic
	for _, joint in self.joints do
		joint.set(joint.from:Lerp(joint.to, a))
	end
end

function Rig.Reset(self: Rig)
	for _, joint in self.joints do
		joint.set(joint.rest)
		joint.from, joint.to = joint.rest, joint.rest
	end
	for _, joint in self.legs do
		joint.set(joint.rest)
	end
	self.t = 1
end

return Rig
