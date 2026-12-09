--!strict
-- Client feedback: sparks, sounds, screen flashes, hit stop and the shared
-- camera trauma value that CameraRig reads.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Effects = {}
Effects.trauma = 0 -- 0..1, decays in CameraRig
Effects.stoppedUntil = 0 -- hit stop end (os.clock)

-- All sounds are Roblox-licensed Creator Store audio (Pro Sound Effects, APM), the same vetted set the
-- cinematic uses (trailer/build/audio.luau). Each entry is one or more layers; pitch varies a little per play.
type Layer = { id: string, speed: number, volume: number, delay: number? }
local function L(id: number, speed: number, volume: number, delay: number?): Layer
	return { id = "rbxassetid://" .. id, speed = speed, volume = volume, delay = delay }
end
local SOUNDS: { [string]: { Layer } } = {
	Deflect = { L(9119747138, 1.15, 1), L(9116669675, 1.35, 0.45, 0.02) },
	DeflectRing = { L(9116670099, 1.6, 0.3, 0.04) },
	Block = { L(9116653976, 1.0, 0.7), L(9113154271, 0.9, 0.35) },
	GuardBreak = { L(9125819216, 0.8, 1), L(1837830314, 1.3, 0.35) },
	Hit = { L(9114087861, 1.25, 0.9), L(9113154271, 1.1, 0.3, 0.02) },
	Hurt = { L(9114087861, 0.85, 0.9), L(9113154271, 0.75, 0.4, 0.03) },
	Swing = { L(9120718279, 1.15, 0.4) },
	SwingHeavy = { L(9125959352, 0.95, 0.6) },
	Heavy = { L(9114087861, 0.9, 1), L(1837830314, 1.25, 0.45), L(9116669675, 0.8, 0.4, 0.02) },
	Crit = { L(1837830314, 0.85, 0.9), L(9119747138, 0.8, 0.8), L(9114087861, 0.7, 1, 0.03) },
	Warn = { L(9116670099, 0.5, 0.7) },
	-- Rage catching: the crit's low layer under a slowed ring.
	RageOn = { L(1837830314, 0.7, 0.8), L(9116670099, 0.42, 0.5, 0.03) },
	-- The sword snapping: a deflect ring pitched up over the guard break.
	SwordBreak = { L(9119747138, 1.45, 1), L(9125819216, 0.9, 0.9, 0.02), L(9116670099, 0.8, 0.35, 0.05) },
	Heal = { { id = "rbxasset://sounds/impact_water.mp3", speed = 1.4, volume = 0.5 } },
}
local rng = Random.new()

function Effects.play(name: string, pos: Vector3?)
	local layers = SOUNDS[name]
	if not layers then
		return
	end
	local holder: Attachment? = nil
	if pos then
		local a = Instance.new("Attachment")
		a.WorldPosition = pos
		a.Parent = workspace.Terrain
		Debris:AddItem(a, 5)
		holder = a
	end
	local jitter = rng:NextNumber(0.95, 1.05)
	for _, spec in layers do
		local sound = Instance.new("Sound")
		sound.SoundId = spec.id
		sound.PlaybackSpeed = spec.speed * jitter
		sound.Volume = spec.volume
		if holder then
			sound.Parent = holder
			sound.RollOffMinDistance = 20
		else
			sound.Parent = SoundService
			Debris:AddItem(sound, 5)
		end
		if spec.delay then
			task.delay(spec.delay, sound.Play, sound)
		else
			sound:Play()
		end
	end
end

function Effects.spark(pos: Vector3, color: Color3, count: number, size: number?)
	local holder = Instance.new("Attachment")
	holder.WorldPosition = pos
	holder.Parent = workspace.Terrain
	local p = Instance.new("ParticleEmitter")
	p.Color = ColorSequence.new(Color3.new(1, 1, 1), color)
	p.LightEmission = 1
	p.LightInfluence = 0
	p.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, (size or 1) * 0.35),
		NumberSequenceKeypoint.new(1, 0),
	})
	p.Lifetime = NumberRange.new(0.12, 0.35)
	p.Speed = NumberRange.new(25, 55)
	p.SpreadAngle = Vector2.new(180, 180)
	p.Drag = 6
	p.Acceleration = Vector3.new(0, -40, 0)
	p.Rate = 0
	p.Parent = holder
	p:Emit(count)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 14 * (size or 1)
	light.Brightness = 6
	light.Parent = holder
	TweenService:Create(light, TweenInfo.new(0.18), { Brightness = 0 }):Play()
	Debris:AddItem(holder, 0.6)
end

function Effects.shake(amount: number)
	Effects.trauma = math.min(1, Effects.trauma + amount)
end

-- Freeze the local fighter's animation and motion for a few frames.
function Effects.hitStop(duration: number)
	local character = Players.LocalPlayer.Character
	local endAt = os.clock() + duration
	if endAt <= Effects.stoppedUntil then
		return
	end
	local already = os.clock() < Effects.stoppedUntil
	Effects.stoppedUntil = endAt
	if already or not character then
		return
	end
	local hum = character:FindFirstChildOfClass("Humanoid")
	local animator = hum and hum:FindFirstChildOfClass("Animator")
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local tracks = if animator then animator:GetPlayingAnimationTracks() else {}
	for _, track in tracks do
		track:AdjustSpeed(0)
	end
	-- While a brawl or cutscene holds the character the server owns its
	-- anchoring: leave the root alone.
	local held = root ~= nil and character:GetAttribute("Scripted") ~= true
	if root and held then
		root.Anchored = true
	end
	task.spawn(function()
		while os.clock() < Effects.stoppedUntil do
			task.wait()
		end
		for _, track in tracks do
			track:AdjustSpeed(1)
		end
		if root and held and character:GetAttribute("Scripted") ~= true then
			root.Anchored = false
		end
	end)
end

function Effects.isStopped(): boolean
	return os.clock() < Effects.stoppedUntil
end

-- Brief full-screen tint (white for deflect, red for danger).
local flashFrame: Frame? = nil
function Effects.bindFlash(frame: Frame)
	flashFrame = frame
end

function Effects.flash(color: Color3, strength: number, duration: number)
	local f = flashFrame
	if not f then
		return
	end
	f.BackgroundColor3 = color
	f.BackgroundTransparency = 1 - strength
	TweenService:Create(f, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		BackgroundTransparency = 1,
	}):Play()
end

-- Red outline pulse on a model for unblockable warnings.
function Effects.warnHighlight(model: Model, duration: number)
	local h = Instance.new("Highlight")
	h.FillColor = Color3.fromRGB(255, 30, 20)
	h.OutlineColor = Color3.fromRGB(255, 60, 40)
	h.FillTransparency = 0.45
	h.OutlineTransparency = 0
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Parent = model
	TweenService:Create(h, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		FillTransparency = 1,
		OutlineTransparency = 1,
	}):Play()
	Debris:AddItem(h, duration + 0.05)
end

return Effects
