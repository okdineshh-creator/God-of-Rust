--!strict
-- Custom character controller, replacing Roblox's default movement feel:
-- weighted acceleration and deceleration, turning with momentum (a heavy
-- body leans into a turn instead of snapping), hold-to-run, no jump, and a
-- procedural stride and breathing driven by actual ground speed.
-- The default PlayerModule controls (keyboard and thumbstick) are disabled.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Movement = {}
Movement.running = false
Movement.touchVector = Vector2.zero -- set by TouchControls, x right, y forward

local WALK = 11
local RUN = 19
local ACCEL = 34 -- studs/s^2 when speeding up
local DECEL = 48 -- studs/s^2 when slowing (a planted stop, not a slide)
local TURN_RATE = 9 -- radians/s at walking speed
local RUN_TURN_RATE = 4.5 -- wider arcs when running

local velocity = Vector3.zero
local stridePhase = 0
local breath = 0

function Movement.init()
	local player = Players.LocalPlayer
	task.spawn(function()
		local ok, module = pcall(function()
			return require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule") :: ModuleScript) :: any
		end)
		if ok and module then
			module:GetControls():Disable()
		end
	end)
end

local function inputVector(): Vector2
	local v = Vector2.zero
	if UserInputService:GetFocusedTextBox() == nil then
		if UserInputService:IsKeyDown(Enum.KeyCode.W) or UserInputService:IsKeyDown(Enum.KeyCode.Up) then
			v += Vector2.new(0, 1)
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.S) or UserInputService:IsKeyDown(Enum.KeyCode.Down) then
			v -= Vector2.new(0, 1)
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.D) or UserInputService:IsKeyDown(Enum.KeyCode.Right) then
			v += Vector2.new(1, 0)
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.A) or UserInputService:IsKeyDown(Enum.KeyCode.Left) then
			v -= Vector2.new(1, 0)
		end
	end
	v += Movement.touchVector
	if v.Magnitude > 1 then
		v = v.Unit
	end
	return v
end

export type Context = {
	humanoid: Humanoid,
	root: BasePart,
	rig: any,
	yaw: number, -- camera yaw
	lockTarget: BasePart?,
	speedCap: number, -- 0 when stunned, small while attacking, etc.
	frozen: boolean, -- hit stop
}

function Movement.step(dt: number, ctx: Context)
	local hum, root = ctx.humanoid, ctx.root
	hum.AutoRotate = false
	if ctx.frozen then
		hum:Move(Vector3.zero)
		return
	end

	-- Desired velocity, relative to the camera's heading.
	local input = inputVector()
	local forward = Vector3.new(-math.sin(ctx.yaw), 0, -math.cos(ctx.yaw))
	local right = Vector3.new(-forward.Z, 0, forward.X)
	local wish = forward * input.Y + right * input.X
	local running = Movement.running and input.Magnitude > 0.5 and ctx.lockTarget == nil
	local top = math.min(if running then RUN else WALK, ctx.speedCap)
	local target = if wish.Magnitude > 0.05 then wish.Unit * top * math.min(1, input.Magnitude) else Vector3.zero

	-- Weighted acceleration toward it.
	local diff = target - velocity
	local rate = if target.Magnitude > velocity.Magnitude then ACCEL else DECEL
	local stepLen = rate * dt
	velocity = if diff.Magnitude <= stepLen then target else velocity + diff.Unit * stepLen
	local speed = velocity.Magnitude

	if speed > 0.05 then
		hum.WalkSpeed = speed
		hum:Move(velocity.Unit)
	else
		hum:Move(Vector3.zero)
	end

	-- Facing: the lock target, else the travel direction, turned with momentum.
	local look = root.CFrame.LookVector
	local face: Vector3? = nil
	if ctx.lockTarget then
		local to = ctx.lockTarget.Position - root.Position
		face = Vector3.new(to.X, 0, to.Z)
	elseif speed > 0.5 then
		face = velocity
	end
	if face and face.Magnitude > 0.1 then
		local current = math.atan2(-look.X, -look.Z)
		local want = math.atan2(-face.X, -face.Z)
		local delta = (want - current + math.pi) % (2 * math.pi) - math.pi
		local turn = (if running then RUN_TURN_RATE else TURN_RATE) * dt
		if ctx.lockTarget then
			turn = 14 * dt
		end
		local yaw = current + math.clamp(delta, -turn, turn)
		root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, yaw, 0)
	end

	-- Procedural stride and breathing.
	local rig = ctx.rig
	if rig then
		local amount = math.clamp(speed / RUN, 0, 1)
		stridePhase += dt * (4 + speed * 0.42)
		breath += dt * 1.6
		local swing = math.sin(stridePhase) * math.rad(10 + 30 * amount) * math.min(1, speed / 2)
		local knee = math.rad(12 + 40 * amount) * math.min(1, speed / 2)
		rig:SetLeg("RightHip", CFrame.Angles(swing, 0, 0))
		rig:SetLeg("LeftHip", CFrame.Angles(-swing, 0, 0))
		rig:SetLeg("RightKnee", CFrame.Angles(-knee * math.max(0, math.sin(stridePhase + 1.3)), 0, 0))
		rig:SetLeg("LeftKnee", CFrame.Angles(-knee * math.max(0, -math.sin(stridePhase + 1.3)), 0, 0))
		-- Body bob and lean go on the root joint offset of the lower torso.
		local bob = math.abs(math.sin(stridePhase)) * 0.12 * amount + math.sin(breath) * 0.02
		local lean = math.rad(-8 * amount)
		rig:SetLeg("Root", CFrame.new(0, -bob, 0) * CFrame.Angles(lean, 0, 0))
	end
end

function Movement.reset()
	velocity = Vector3.zero
end

return Movement
