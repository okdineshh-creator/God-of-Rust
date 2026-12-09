--!strict
-- Drone-style combat camera: spring-follow over the right shoulder, slow
-- idle drift, trauma-based impact shake (scaled by a player setting) and a
-- lock-on that frames both fighters.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Effects = require(script.Parent:WaitForChild("Effects"))

local CameraRig = {}
CameraRig.lockTarget = nil :: BasePart?
CameraRig.shakeStrength = 1.0
CameraRig.mouseFree = false -- true on menus (death screen)

local SENSITIVITY = 0.0032
local SHOULDER = Vector3.new(2.1, 0.7, 9.5)
local FOLLOW_STIFFNESS = 12 -- higher = tighter spring
local LOOK_STIFFNESS = 16
local MAX_SHAKE_ANGLE = math.rad(3)
local MAX_SHAKE_OFFSET = 0.35

local yaw, pitch = 0, -0.2
local camPos: Vector3? = nil
local lookPos: Vector3? = nil
local clock = 0
local touchDelta = Vector2.zero

-- Touch: drag on free screen space (not the thumbstick or buttons) to look.
UserInputService.InputChanged:Connect(function(input, processed)
	-- (the left part of the screen belongs to the movement stick)
	if
		input.UserInputType == Enum.UserInputType.Touch
		and not processed
		and input.Position.X > workspace.CurrentCamera.ViewportSize.X * 0.45
	then
		touchDelta += Vector2.new(input.Delta.X, input.Delta.Y)
	end
end)

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function lerpAngle(a: number, b: number, t: number): number
	local d = (b - a + math.pi) % (2 * math.pi) - math.pi
	return a + d * t
end

local function damp(stiffness: number, dt: number): number
	return 1 - math.exp(-stiffness * dt)
end

function CameraRig.yaw(): number
	return yaw
end

-- When the Warden stands between (or around) the camera, fade him locally
-- instead of letting his armor fill the screen.
local faded = false
local function fadeOccluder(camPos: Vector3)
	local enemy = workspace:FindFirstChild("CaveWarden") :: Model?
	if not enemy then
		return
	end
	local cf, size = enemy:GetBoundingBox()
	local p = cf:PointToObjectSpace(camPos)
	local inside = math.abs(p.X) < size.X / 2 + 1.5 and math.abs(p.Y) < size.Y / 2 + 1.5 and math.abs(p.Z) < size.Z / 2 + 1.5
	if inside ~= faded then
		faded = inside
		for _, d in enemy:GetDescendants() do
			if d:IsA("BasePart") then
				d.LocalTransparencyModifier = if inside then 0.75 else 0
			end
		end
	end
end

local function step(dt: number)
	local camera = workspace.CurrentCamera
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	camera.CameraType = Enum.CameraType.Scriptable
	UserInputService.MouseBehavior = if CameraRig.mouseFree then Enum.MouseBehavior.Default else Enum.MouseBehavior.LockCenter
	UserInputService.MouseIconEnabled = CameraRig.mouseFree
	clock += dt

	local stopped = Effects.isStopped()
	local target = CameraRig.lockTarget
	if target and not target.Parent then
		CameraRig.lockTarget = nil
		target = nil
	end

	if not CameraRig.mouseFree then
		local delta = UserInputService:GetMouseDelta() + touchDelta * 2
		touchDelta = Vector2.zero
		if not target then
			yaw -= delta.X * SENSITIVITY
		end
		pitch = math.clamp(pitch - delta.Y * SENSITIVITY, -1.1, 0.55)
	end

	local rootPos = root.Position
	local pivot = rootPos + Vector3.new(0, 2.0, 0)
	local distance = SHOULDER.Z
	local focus: Vector3
	if target then
		local tPos = target.Position
		local flat = Vector3.new(tPos.X - rootPos.X, 0, tPos.Z - rootPos.Z)
		if flat.Magnitude > 0.5 then
			local wantYaw = math.atan2(-flat.X, -flat.Z)
			yaw = lerpAngle(yaw, wantYaw, damp(9, dt))
		end
		pitch += (-0.16 - pitch) * damp(3, dt)
		distance += math.clamp(flat.Magnitude * 0.12, 0, 5)
		focus = rootPos:Lerp(tPos, 0.5) + Vector3.new(0, 3.2, 0) -- frame both bodies, Warden is tall
	else
		focus = pivot + CFrame.fromEulerAnglesYXZ(pitch, yaw, 0).LookVector * 30
	end

	local rot = CFrame.fromEulerAnglesYXZ(pitch, yaw, 0)
	local desired = pivot + rot * Vector3.new(SHOULDER.X, SHOULDER.Y, distance)

	-- Keep the drone out of walls (world only: fighters never push the camera).
	local arena = workspace:FindFirstChild("Arena")
	rayParams.FilterDescendantsInstances = if arena then { arena } else { character }
	rayParams.FilterType = if arena then Enum.RaycastFilterType.Include else Enum.RaycastFilterType.Exclude
	local hit = workspace:Raycast(pivot, desired - pivot, rayParams)
	if hit then
		desired = hit.Position + hit.Normal * 0.6
	end

	if not stopped then
		camPos = if camPos then camPos:Lerp(desired, damp(FOLLOW_STIFFNESS, dt)) else desired
		lookPos = if lookPos then lookPos:Lerp(focus, damp(LOOK_STIFFNESS, dt)) else focus
	end
	local pos = camPos :: Vector3
	local look = lookPos :: Vector3

	-- Idle drift: a slow hand-held float so a static frame never feels dead.
	local drift = Vector3.new(math.noise(clock * 0.35, 1.3), math.noise(clock * 0.3, 7.1), 0) * 0.12
	local cf = CFrame.lookAt(pos, look) * CFrame.new(drift) * CFrame.Angles(0, 0, math.noise(clock * 0.25, 3.3) * math.rad(0.6))

	-- Impact shake.
	local t = Effects.trauma
	if t > 0 then
		local s = t * t * CameraRig.shakeStrength
		local n = clock * 28
		cf *= CFrame.new(math.noise(n, 11) * MAX_SHAKE_OFFSET * s, math.noise(n, 23) * MAX_SHAKE_OFFSET * s, 0)
			* CFrame.Angles(
				math.noise(n, 31) * MAX_SHAKE_ANGLE * s,
				math.noise(n, 41) * MAX_SHAKE_ANGLE * s,
				math.noise(n, 53) * MAX_SHAKE_ANGLE * s
			)
		if not stopped then
			Effects.trauma = math.max(0, t - dt * 1.8)
		end
	end

	camera.CFrame = cf
	camera.Focus = CFrame.new(look)
	fadeOccluder(cf.Position)
end

function CameraRig.start()
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		local look = root.CFrame.LookVector
		yaw = math.atan2(-look.X, -look.Z)
	end
	RunService:BindToRenderStep("GoRCamera", Enum.RenderPriority.Camera.Value + 1, step)
end

function CameraRig.snapBehind(root: BasePart)
	local look = root.CFrame.LookVector
	yaw = math.atan2(-look.X, -look.Z)
	pitch = -0.2
	camPos, lookPos = nil, nil
end

return CameraRig
