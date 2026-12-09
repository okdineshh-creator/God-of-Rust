
-- GOR trailer director (client). Plays the 15 s timeline from ReplicatedStorage.GOR_Trailer.Anim when workspace attribute GOR_Go changes.
-- Anim is either trailer/src/Anim.luau (v01, coded poses) or trailer/src/AnimV2.luau (v02, Blender clips); both have the same interface.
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
local anim = Anim.new({ crone = workspace:FindFirstChild("Crone") or workspace:WaitForChild("Crone_v02"), vane = workspace:WaitForChild("Vane"), groundY = G })
local dof = Lighting:FindFirstChild("GOR_DepthOfField") or Instance.new("DepthOfFieldEffect", Lighting)
dof.Enabled = true

-- clash fx
local fx = Instance.new("Part"); fx.Name = "GOR_ClashFX"; fx.Anchored = true; fx.CanCollide = false; fx.CanQuery = false; fx.Transparency = 1; fx.Size = Vector3.new(0.3, 0.3, 0.3); fx.Parent = workspace
local sparks = Instance.new("ParticleEmitter"); sparks.Name = "Sparks"; sparks.Enabled = false; sparks.Rate = 0
sparks.Texture = ""; sparks.Lifetime = NumberRange.new(0.35, 1.5); sparks.Speed = NumberRange.new(7, 62); sparks.SpreadAngle = Vector2.new(180, 180)
sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.17), NumberSequenceKeypoint.new(1, 0.05) })
sparks.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.7, 0.1), NumberSequenceKeypoint.new(1, 1) })
sparks.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 236, 190)), ColorSequenceKeypoint.new(0.4, Color3.fromRGB(255, 170, 70)), ColorSequenceKeypoint.new(1, Color3.fromRGB(200, 70, 20)) })
sparks.LightEmission = 1; sparks.LightInfluence = 0; sparks.Brightness = 6; sparks.Acceleration = Vector3.new(0, -46, 0); sparks.Drag = 1.6
sparks.Orientation = Enum.ParticleOrientation.VelocityParallel; sparks.Squash = NumberSequence.new(3.2); sparks.Parent = fx
local flash = Instance.new("PointLight"); flash.Color = Color3.fromRGB(255, 205, 150); flash.Range = 30; flash.Brightness = 0; flash.Shadows = true; flash.Parent = fx
local embers = sparks:Clone(); embers.Name = "Embers"; embers.Lifetime = NumberRange.new(1.2, 2.4); embers.Speed = NumberRange.new(3, 11); embers.Drag = 2.2; embers.Acceleration = Vector3.new(0.4, -9, 0)
embers.Texture = "rbxasset://textures/particles/sparkles_main.dds"; embers.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.22), NumberSequenceKeypoint.new(1, 0.05) }); embers.Squash = NumberSequence.new(0); embers.Brightness = 4; embers.Parent = fx
local core = Instance.new("ParticleEmitter"); core.Name = "Core"; core.Enabled = false; core.Texture = "rbxasset://textures/particles/sparkles_main.dds"; core.Lifetime = NumberRange.new(0.1, 0.16); core.Speed = NumberRange.new(0)
core.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(0.3, 3.0), NumberSequenceKeypoint.new(1, 0.4) }); core.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
core.Color = ColorSequence.new(Color3.fromRGB(255, 226, 180)); core.LightEmission = 1; core.LightInfluence = 0; core.Brightness = 3; core.Rotation = NumberRange.new(0, 360); core.Parent = fx
local function dustPart(name)
	local p = Instance.new("Part"); p.Name = name; p.Anchored = true; p.CanCollide = false; p.CanQuery = false; p.Transparency = 1; p.Size = Vector3.new(2.5, 0.2, 2.5); p.Parent = workspace
	local e = Instance.new("ParticleEmitter"); e.Enabled = false; e.Texture = "rbxasset://textures/particles/smoke_main.dds"; e.Lifetime = NumberRange.new(0.9, 1.9); e.Speed = NumberRange.new(2.5, 8); e.SpreadAngle = Vector2.new(78, 78)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.0), NumberSequenceKeypoint.new(1, 6.5) }); e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(0.4, 0.78), NumberSequenceKeypoint.new(1, 1) })
	e.Color = ColorSequence.new(Color3.fromRGB(116, 102, 88)); e.LightInfluence = 1; e.LightEmission = 0; e.Rotation = NumberRange.new(0, 360); e.RotSpeed = NumberRange.new(-40, 40); e.Drag = 2.4; e.Acceleration = Vector3.new(0, -1.5, 0); e.EmissionDirection = Enum.NormalId.Top; e.Parent = p
	return p, e
end
local dustV, dustVE = dustPart("GOR_DustVane")
local dustC, dustCE = dustPart("GOR_DustCrone")
local tracker = Instance.new("Part"); tracker.Name = "GOR_BladeTracker"; tracker.Anchored = true; tracker.CanCollide = false; tracker.CanQuery = false; tracker.Transparency = 1; tracker.Size = Vector3.new(0.2, 0.2, 0.2); tracker.Parent = workspace
local a0 = Instance.new("Attachment"); a0.Parent = tracker
local a1 = Instance.new("Attachment"); a1.Position = Vector3.new(0, 0, -5.4); a1.Parent = tracker
local trail = Instance.new("Trail"); trail.Attachment0 = a0; trail.Attachment1 = a1; trail.Lifetime = 0.09; trail.MinLength = 0.02; trail.FaceCamera = false; trail.LightEmission = 0.35; trail.LightInfluence = 0.5
trail.Color = ColorSequence.new(Color3.fromRGB(214, 222, 232)); trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.86), NumberSequenceKeypoint.new(1, 1) }); trail.Enabled = false; trail.Parent = tracker
local baseExposure = Lighting.ExposureCompensation
local stepMarks = { 10.25, 10.98 }

-- audio: beds follow the timeline, one-shots fire at cue times. All sounds live in SoundService.GOR_Audio (licensed Creator Store audio).
local AF = game:GetService("SoundService"):WaitForChild("GOR_Audio")
local T = Anim.T_HIT
local function ramp(t, a, b) return math.clamp((t - a) / (b - a), 0, 1) end
local beds = {
	{ name = "Amb_Jungle", offset = 3, vol = function(t) return 4.0 * ramp(t, 0, 1.2) * (1 - ramp(t, 13.72, 13.84)) end },
	{ name = "Amb_Fire", offset = 0, vol = function(t)
		local v = (t < 3.4) and 0.04 or (t < 6.4) and 0.2 or (t < 9.6) and 0.4 or 0.26
		return v * (1 - ramp(t, 13.72, 13.84)) end },
	{ name = "Music_Shadows", offset = 0.5, vol = function(t)
		return (0.38 + 0.3 * ramp(t, 2, 10.8)) * ramp(t, 0, 0.8) * (1 - 0.45 * ramp(t, T - 0.05, T + 0.05) * (1 - ramp(t, 11.9, 12.8))) * (1 - ramp(t, 13.7, 13.84)) end },
}
local cues = {
	-- Crone on the path, coming toward the lens
	{ 0.27, "Step_A", 0.10, 0.95 }, { 0.80, "Step_B", 0.13, 0.9 }, { 1.33, "Step_A", 0.17, 0.97 }, { 1.86, "Step_B", 0.22, 0.9 }, { 2.40, "Step_A", 0.28, 0.95 }, { 2.93, "Step_B", 0.34, 0.9 },
	{ 3.50, "Step_A", 0.36, 0.93 }, { 4.03, "Step_B", 0.36, 0.9 }, { 4.56, "Step_A", 0.36, 0.96 }, { 5.10, "Step_B", 0.34, 0.9 }, { 5.72, "Step_A", 0.26, 0.85 },
	-- Vane rises
	{ 7.10, "Armor_Clink", 0.5, 0.8 }, { 8.70, "Step_B", 0.5, 0.6 }, { 8.72, "Dirt_Impact", 1.6, 0.8 },
	-- the charge
	{ 9.70, "Step_A", 0.3, 1.0 }, { 10.01, "Step_B", 0.32, 1.0 }, { 10.42, "Step_A", 0.34, 1.0 }, { 10.84, "Step_B", 0.36, 0.9 },
	{ 10.25, "Step_B", 0.7, 0.55 }, { 10.25, "Dirt_Impact", 2.0, 0.7 }, { 10.98, "Step_A", 0.8, 0.55 }, { 10.98, "Dirt_Impact", 2.2, 0.65 },
	{ 10.60, "Whoosh_Fast", 0.55, 0.9 }, { 10.82, "Whoosh_Heavy", 0.9, 0.85 },
	-- the clash
	{ T - 0.05, "Clash_Sword", 0.7, 0.92 }, { T - 0.02, "Clash_Metal", 0.7, 0.7 }, { T - 0.03, "Clash_Boom", 0.5, 1.0 },
	-- cut to black
	{ 13.78, "Sting_Storm", 0.8, 1.0 },
}
if Anim.STEPS then
	-- v02 animation (trailer/src/AnimV2.luau): footfalls and sword sounds follow the clips, not hand-timed marks
	local keep = {}
	for _, c in ipairs(cues) do
		local n = c[2]
		if not (string.sub(n, 1, 5) == "Step_" or n == "Dirt_Impact" or string.sub(n, 1, 7) == "Whoosh_") then table.insert(keep, c) end
	end
	cues = keep
	for i, st in ipairs(Anim.STEPS) do
		if st.who == "crone" then
			local vol = (st.t < 3.4) and (0.10 + 0.08 * st.t) or (st.t < 9.6) and 0.36 or 0.34
			table.insert(cues, { st.t, (i % 2 == 0) and "Step_A" or "Step_B", vol, (st.t > 9.6) and 1.0 or 0.92 })
		else
			table.insert(cues, { st.t, "Step_B", 0.7, 0.55 }); table.insert(cues, { st.t, "Dirt_Impact", 2.0, 0.7 })
		end
	end
	for _, w in ipairs(Anim.WHOOSH) do table.insert(cues, w) end
end
table.sort(cues, function(x, y) return x[1] < y[1] end)
local live = {}
local function stopAudio()
	for _, b in ipairs(beds) do AF[b.name]:Stop() end
	for _, s in ipairs(live) do s:Destroy() end
	table.clear(live)
end
local function startBeds(from, speed)
	for _, b in ipairs(beds) do
		local s = AF[b.name]; s.Looped = true; s.PlaybackSpeed = speed; s.Volume = b.vol(from); s.TimePosition = (b.offset + from) % math.max(s.TimeLength, 1); s:Play()
	end
end
local function oneShot(name, vol, pitch, speed)
	local s = AF[name]:Clone(); s.Name = name .. "_shot"; s.Looped = false; s.Volume = vol; s.PlaybackSpeed = pitch * speed; s.Parent = AF
	table.insert(live, s); s:Play()
end
local function stepAudio(lastT, t, speed)
	for _, b in ipairs(beds) do AF[b.name].Volume = b.vol(t) end
	for _, c in ipairs(cues) do
		if c[1] > lastT and c[1] <= t then oneShot(c[2], c[3], c[4], speed) end
	end
end

local rng = Random.new()
local function setFrame(t)
	local s = anim:step(t)
	local shake = Vector3.zero
	local roll, punch = 0, 0
	if s.hit then
		local k = math.exp(-s.sinceHit * 5.5)
		shake = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-1, 1), rng:NextNumber(-1, 1)) * 0.75 * k
		roll = rng:NextNumber(-1, 1) * 0.022 * k
		punch = 4.5 * math.exp(-s.sinceHit * 7)
		flash.Brightness = 30 * math.exp(-s.sinceHit * 10)
		Lighting.ExposureCompensation = baseExposure + 0.6 * math.exp(-s.sinceHit * 16)
	else
		flash.Brightness = 0
		Lighting.ExposureCompensation = baseExposure
	end
	local p1, p2 = anim:bladePoint("vane", 2.0), anim:bladePoint("vane", 7.4)
	tracker.CFrame = CFrame.lookAt(p1, p2)
	trail.Enabled = s.trail
	cam.FieldOfView = s.fov - punch
	cam.CFrame = CFrame.lookAt(s.pos + shake, s.look + shake * 0.4) * CFrame.Angles(0, 0, roll)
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
	stopAudio()
	if workspace:GetAttribute("GOR_SyncClick") then oneShot("Clash_Metal2", 0.8, 1.0, 1) end
	fade.BackgroundTransparency = 0; fade.BackgroundColor3 = Color3.new(1, 1, 1); task.wait(0.2)
	fade.BackgroundColor3 = Color3.new(0, 0, 0)
	local from = workspace:GetAttribute("GOR_From") or 0
	local to = workspace:GetAttribute("GOR_To") or (Anim.LENGTH + 0.4)
	setFrame(from); fade.BackgroundTransparency = 0
	task.wait(0.4)
	local t0 = os.clock(); local emitted, lastT = false, from
	local aConn
	if not workspace:GetAttribute("GOR_Mute") then
		startBeds(from, speed)
		local aLast = from
		aConn = RunService.Heartbeat:Connect(function()
			local ta = from + (os.clock() - t0) * speed
			if ta > to then return end
			stepAudio(aLast, ta, speed); aLast = ta
		end)
	end
	workspace:SetAttribute("GOR_Playing", true)
	while true do
		local t = from + (os.clock() - t0) * speed
		if t > to then break end
		local s = setFrame(math.min(t, Anim.LENGTH))
		if s.hit then
			fx.Position = anim.clashPoint and anim:clashPoint() or anim:bladePoint("vane", 3.1)
			if not emitted then
				emitted = true; sparks:Emit(420); embers:Emit(150); core:Emit(2)
				task.delay(0.03 / speed, function() sparks:Emit(240) end); task.delay(0.08 / speed, function() sparks:Emit(160) end)
				dustV.Position = (Anim.STEPS and anim.vane.bones.foot_r or anim.vane.bones.foot_l).TransformedWorldCFrame.Position; dustVE:Emit(30)   -- lead foot under the blow
				dustC.Position = anim.crone.bones.foot_r.TransformedWorldCFrame.Position; dustCE:Emit(18)
			end
			local rate = (s.sinceHit < 0.7) and 170 or 45
			local n = rate * (t - lastT)
			if rng:NextNumber() < n then sparks:Emit(math.max(1, math.floor(n + 0.5))); embers:Emit(1) end
		end
		if Anim.STEPS then
			for _, st in ipairs(Anim.STEPS) do
				if st.who == "vane" and lastT < st.t and t >= st.t then
					dustV.Position = anim.vane.bones["foot_" .. st.foot].TransformedWorldCFrame.Position; dustVE:Emit(12)
				end
			end
		else
			for _, m in ipairs(stepMarks) do
				if lastT < m and t >= m then
					local foot = (m < 10.5) and anim.vane.bones.foot_r or anim.vane.bones.foot_l
					dustV.Position = foot.TransformedWorldCFrame.Position; dustVE:Emit(12)
				end
			end
		end
		lastT = t
		RunService.RenderStepped:Wait()
	end
	if aConn then aConn:Disconnect() end
	for _, b in ipairs(beds) do AF[b.name]:Stop() end
	workspace:SetAttribute("GOR_Playing", false)
end

fade.BackgroundTransparency = 0
setFrame(0); fade.BackgroundTransparency = 0
workspace:GetAttributeChangedSignal("GOR_Go"):Connect(function() task.spawn(playTake) end)
workspace:SetAttribute("GOR_Ready", true)
