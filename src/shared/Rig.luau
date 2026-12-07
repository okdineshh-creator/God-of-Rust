--!strict
-- Procedural pose driver for R15 placeholders. Blends Motor6D.C0 between the
-- rest pose and named poses (see EnemyAttacks.Pose). No uploaded animations
-- are needed for the grey box. Call :Step(dt) every frame; a dt of 0 holds
-- the pose, which is how hit stop freezes a fighter.

local Rig = {}
Rig.__index = Rig

local JOINTS = {
	RightShoulder = "RightUpperArm",
	LeftShoulder = "LeftUpperArm",
	Waist = "UpperTorso",
	RightElbow = "RightLowerArm",
}

type Joint = { motor: Motor6D, rest: CFrame, from: CFrame, to: CFrame }
export type Rig = typeof(setmetatable(
	{} :: { joints: { [string]: Joint }, t: number, duration: number },
	Rig
))

local function rotation(angles: { number }): CFrame
	return CFrame.fromEulerAnglesYXZ(math.rad(angles[1]), math.rad(angles[2]), math.rad(angles[3]))
end

function Rig.new(model: Model): Rig
	local joints = {}
	for name, partName in JOINTS do
		local part = model:FindFirstChild(partName)
		local motor = part and part:FindFirstChild(name)
		if motor and motor:IsA("Motor6D") then
			joints[name] = { motor = motor, rest = motor.C0, from = motor.C0, to = motor.C0 }
		end
	end
	return setmetatable({ joints = joints, t = 1, duration = 1 }, Rig)
end

-- Blend to a pose (nil = rest) over duration seconds.
function Rig.To(self: Rig, pose: { [string]: { number } }?, duration: number)
	for name, joint in self.joints do
		joint.from = joint.motor.C0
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
		if joint.motor.Parent then
			joint.motor.C0 = joint.from:Lerp(joint.to, a)
		end
	end
end

function Rig.Reset(self: Rig)
	for _, joint in self.joints do
		joint.motor.C0 = joint.rest
		joint.from, joint.to = joint.rest, joint.rest
	end
	self.t = 1
end

return Rig
