
-- GOR trailer director (client). Plays the 15 s timeline from ReplicatedStorage.GOR_Trailer.Anim when workspace attribute GOR_Go changes.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local StarterGui = game:GetService("StarterGui")
local UIS = game:GetService("UserInputService")
local RS = game:GetService("ReplicatedStorage")
local player = Players.LocalPlayer
local Anim = require(RS:WaitForChild("GOR_Trailer"):WaitForChild("Anim"))

task.spawn(function()
	for i = 1, 40 do
		local ok = pcall(function() StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, false); StarterGui:SetCore("TopbarEnabled", false) end)
		if ok then break end
		task.wait(0.25)
	end
end)
UIS.MouseIconEnabled = false

local gui = Instance.new("ScreenGui"); gui.Name = "GOR_TrailerGui"; gui.IgnoreGuiInset = true; gui.DisplayOrder = 1000; gui.ResetOnSpawn = false
local fade = Instance.new("Frame"); fade.Size = UDim2.fromScale(1, 1); fade.BackgroundColor3 = Color3.new(0, 0, 0); fade.BorderSizePixel = 0; fade.Parent = gui
local title = Instance.new("TextLabel"); title.BackgroundTransparency = 1; title.AnchorPoint = Vector2.new(0.5, 0.5); title.Position = UDim2.fromScale(0.5, 0.47); title.Size = UDim2.fromScale(0.8, 0.105)
title.Font = Enum.Font.Bodoni; title.TextScaled = true; title.Text = "G O D   O F   R U S T"; title.TextColor3 = Color3.fromRGB(224, 212, 196); title.TextTransparency = 1; title.ZIndex = 3; title.Parent = gui
local rule = Instance.new("Frame"); rule.AnchorPoint = Vector2.new(0.5, 0.5); rule.Position = UDim2.fromScale(0.5, 0.555); rule.Size = UDim2.new(0, 0, 0, 2); rule.BackgroundColor3 = Color3.fromRGB(150, 74, 42); rule.BorderSizePixel = 0; rule.BackgroundTransparency = 1; rule.ZIndex = 3; rule.Parent = gui
local sub = Instance.new("TextLabel"); sub.BackgroundTransparency = 1; sub.AnchorPoint = Vector2.new(0.5, 0.5); sub.Position = UDim2.fromScale(0.5, 0.60); sub.Size = UDim2.fromScale(0.5, 0.03)
sub.Font = Enum.Font.Bodoni; sub.TextScaled = true; sub.Text = "P A R T   O N E"; sub.TextColor3 = Color3.fromRGB(150, 140, 128); sub.TextTransparency = 1; sub.ZIndex = 3; sub.Parent = gui
gui.Parent = player:WaitForChild("PlayerGui")

local cam = workspace.CurrentCamera
cam.CameraType = Enum.CameraType.Scriptable
local G = 2.0
do
	local rp = RaycastParams.new(); rp.FilterType = Enum.RaycastFilterType.Include; rp.FilterDescendantsInstances = { workspace.Terrain }; rp.IgnoreWater = true
	local r = workspace:Raycast(Vector3.new(0, 40, -8), Vector3.new(0, -80, 0), rp)
	if r then G = r.Position.Y end
end
local anim = Anim.new({ crone = workspace:WaitForChild("Crone_v02"), vane = workspace:WaitForChild("Vane"), groundY = G })
local dof = Lighting:FindFirstChild("GOR_DepthOfField") or Instance.new("DepthOfFieldEffect", Lighting)
dof.Enabled = true

-- clash fx
local fx = Instance.new("Part"); fx.Name = "GOR_ClashFX"; fx.Anchored = true; fx.CanCollide = false; fx.CanQuery = false; fx.Transparency = 1; fx.Size = Vector3.new(0.3, 0.3, 0.3); fx.Parent = workspace
local sparks = Instance.new("ParticleEmitter"); sparks.Name = "Sparks"; sparks.Enabled = false; sparks.Rate = 0
sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"; sparks.Lifetime = NumberRange.new(0.35, 0.95); sparks.Speed = NumberRange.new(12, 34); sparks.SpreadAngle = Vector2.new(180, 180)
sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.16), NumberSequenceKeypoint.new(1, 0.04) })
sparks.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.7, 0.1), NumberSequenceKeypoint.new(1, 1) })
sparks.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 236, 190)), ColorSequenceKeypoint.new(0.4, Color3.fromRGB(255, 170, 70)), ColorSequenceKeypoint.new(1, Color3.fromRGB(200, 70, 20)) })
sparks.LightEmission = 1; sparks.LightInfluence = 0; sparks.Brightness = 6; sparks.Acceleration = Vector3.new(0, -46, 0); sparks.Drag = 1.6
sparks.Orientation = Enum.ParticleOrientation.VelocityParallel; sparks.Squash = NumberSequence.new(2.2); sparks.Parent = fx
local flash = Instance.new("PointLight"); flash.Color = Color3.fromRGB(255, 205, 150); flash.Range = 20; flash.Brightness = 0; flash.Shadows = true; flash.Parent = fx

local rng = Random.new()
local function setFrame(t)
	local s = anim:step(t)
	local shake = Vector3.zero
	if s.hit then
		local k = math.exp(-s.sinceHit * 8)
		shake = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-1, 1), rng:NextNumber(-1, 1)) * 0.3 * k
		flash.Brightness = 16 * math.exp(-s.sinceHit * 11)
	else
		flash.Brightness = 0
	end
	cam.FieldOfView = s.fov
	cam.CFrame = CFrame.lookAt(s.pos + shake, s.look + shake * 0.5)
	dof.FocusDistance = s.focus; dof.InFocusRadius = s.radius; dof.NearIntensity = s.near; dof.FarIntensity = s.far
	fade.BackgroundTransparency = 1 - s.fade
	title.TextTransparency = 1 - s.title; sub.TextTransparency = 1 - s.title * 0.9
	rule.BackgroundTransparency = 1 - s.title; rule.Size = UDim2.new(0.22 * s.title, 0, 0, 2)
	return s
end

local function playTake()
	-- sync marker: white 0.1 s, black 0.4 s, then t = 0
	local speed = workspace:GetAttribute("GOR_Speed") or 1
	for _, d in ipairs(workspace:GetDescendants()) do if d:IsA("ParticleEmitter") then d.TimeScale = speed end end
	workspace.Terrain.WaterWaveSpeed = 7 * speed
	fade.BackgroundTransparency = 0; fade.BackgroundColor3 = Color3.new(1, 1, 1); task.wait(0.2)
	fade.BackgroundColor3 = Color3.new(0, 0, 0)
	local from = workspace:GetAttribute("GOR_From") or 0
	local to = workspace:GetAttribute("GOR_To") or (Anim.LENGTH + 0.4)
	setFrame(from); fade.BackgroundTransparency = 0
	task.wait(0.4)
	local t0 = os.clock(); local emitted, lastT = false, from
	workspace:SetAttribute("GOR_Playing", true)
	while true do
		local t = from + (os.clock() - t0) * speed
		if t > to then break end
		local s = setFrame(math.min(t, Anim.LENGTH))
		if s.hit then
			fx.Position = anim:bladePoint("vane", 3.1)
			if not emitted then emitted = true; sparks:Emit(90) end
			local rate = (s.sinceHit < 0.5) and 60 or 22
			local n = rate * (t - lastT)
			if rng:NextNumber() < n then sparks:Emit(math.max(1, math.floor(n + 0.5))) end
		end
		lastT = t
		RunService.RenderStepped:Wait()
	end
	workspace:SetAttribute("GOR_Playing", false)
end

fade.BackgroundTransparency = 0
setFrame(0); fade.BackgroundTransparency = 0
workspace:GetAttributeChangedSignal("GOR_Go"):Connect(function() task.spawn(playTake) end)
workspace:SetAttribute("GOR_Ready", true)
