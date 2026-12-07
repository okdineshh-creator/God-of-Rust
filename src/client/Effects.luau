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

-- Placeholder sounds. Swap the ids for sourced impact/parry sounds later;
-- built-in rbxasset sounds keep the grey box audible without uploads.
local SOUNDS: { [string]: { id: string, speed: number, volume: number } } = {
	Deflect = { id = "rbxasset://sounds/impact_explosion_03.mp3", speed = 2.6, volume = 0.9 },
	DeflectRing = { id = "rbxasset://sounds/volume_slider.ogg", speed = 0.55, volume = 1 },
	Block = { id = "rbxasset://sounds/impact_explosion_03.mp3", speed = 1.6, volume = 0.5 },
	GuardBreak = { id = "rbxasset://sounds/impact_explosion_03.mp3", speed = 0.8, volume = 0.9 },
	Hit = { id = "rbxasset://sounds/action_jump_land.mp3", speed = 0.7, volume = 1 },
	Hurt = { id = "rbxasset://sounds/action_get_up.mp3", speed = 0.8, volume = 0.8 },
	Swing = { id = "rbxasset://sounds/action_swim.mp3", speed = 2.2, volume = 0.35 },
	Heavy = { id = "rbxasset://sounds/impact_explosion_03.mp3", speed = 1.1, volume = 0.7 },
	Crit = { id = "rbxasset://sounds/impact_explosion_03.mp3", speed = 0.6, volume = 1 },
	Warn = { id = "rbxasset://sounds/volume_slider.ogg", speed = 0.35, volume = 1 },
	Heal = { id = "rbxasset://sounds/impact_water.mp3", speed = 1.4, volume = 0.5 },
}

function Effects.play(name: string, pos: Vector3?)
	local spec = SOUNDS[name]
	if not spec then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = spec.id
	sound.PlaybackSpeed = spec.speed
	sound.Volume = spec.volume
	if pos then
		local holder = Instance.new("Attachment")
		holder.WorldPosition = pos
		holder.Parent = workspace.Terrain
		sound.Parent = holder
		sound.RollOffMinDistance = 20
		Debris:AddItem(holder, 4)
	else
		sound.Parent = SoundService
		Debris:AddItem(sound, 4)
	end
	sound:Play()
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
	if root then
		root.Anchored = true
	end
	task.spawn(function()
		while os.clock() < Effects.stoppedUntil do
			task.wait()
		end
		for _, track in tracks do
			track:AdjustSpeed(1)
		end
		if root then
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
