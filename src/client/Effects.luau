--!strict
-- Client feedback: sparks, sounds, screen flashes, hit stop and the shared
-- camera trauma value that CameraRig reads.

local Debris = game:GetService("Debris")

local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Effects = {}
local generation = 0

Effects.trauma = 0 -- 0..1, decays in CameraRig
Effects.stoppedUntil = 0 -- hit stop end (os.clock)

-- One set of reusable spatial voices. Each sound keeps its asset, including
-- when borrowed again by another hit. Only metallic layers enter the room.
local mix = Instance.new("SoundGroup")
mix.Name, mix.Parent = "GOR_Combat", SoundService
local metal = Instance.new("SoundGroup")
metal.Name, metal.Parent = "Steel", mix
local comp = Instance.new("CompressorSoundEffect")
comp.Threshold, comp.Attack, comp.Release, comp.Ratio = -7, .003, .12, 4
comp.Parent = mix
local eq = Instance.new("EqualizerSoundEffect")
eq.LowGain, eq.MidGain, eq.HighGain = -5, 1, 1.4
eq.Priority, eq.Parent = 1, metal
local room = Instance.new("ReverbSoundEffect")
room.DecayTime, room.Density, room.Diffusion = 1.13, .64, .88
room.DryLevel, room.WetLevel = 0, -15
room.Priority, room.Parent = 2, metal

-- The same original set of project cues (PSE and APM), remixed by contact.
local EDGE, HAMMER, BELL = 9119747138, 9116669675, 9116670099
local PLATE, DIRT, BOOM, BREAK = 9113154271, 9114087861, 1837830314, 9125819216
local AIR, RUSH = 9120718279, 9125959352
local WATER = "rbxasset://sounds/impact_water.mp3"
type Asset = number | string
type Layer = { asset: Asset, rate: number, gain: number, delay: number }
type Cue = { Layer }
local function L(asset: Asset, rate: number, gain: number, delay: number?): Layer
	return { asset=asset, rate=rate, gain=gain, delay=delay or 0 }
end

-- A held guard rings lower and resolves quickly. A timed deflect has a
-- brighter attack, a tuned second strike and a longer inharmonic decay.
local bank: {[string]: {Cue}} = {
	Block = {
		{L(EDGE,.87,.61), L(PLATE,.78,.28), L(BELL,1.03,.21,.028)},
		{L(HAMMER,1.17,.49), L(EDGE,.97,.57), L(PLATE,.94,.21,.035)},
		{L(EDGE,.79,.68), L(DIRT,1.14,.23), L(HAMMER,1.32,.22,.04)},
		{L(PLATE,.88,.31), L(EDGE,1.02,.56), L(BELL,.86,.26,.032)},
	},
	Deflect = {
		{L(EDGE,1.16,.86), L(HAMMER,1.38,.39), L(BELL,1.52,.35,.038)},
		{L(HAMMER,1.12,.44), L(EDGE,1.31,.79), L(BELL,1.78,.34,.052)},
		{L(EDGE,1.09,.84), L(BELL,1.37,.38), L(HAMMER,1.63,.3,.043)},
		{L(EDGE,1.25,.83), L(HAMMER,1.03,.36), L(BELL,1.61,.41,.032)},
	},
	GuardBreak = {
		{L(BREAK,.8,.79), L(BOOM,1.3,.37), L(PLATE,.67,.34,.052)},
		{L(BREAK,.91,.76), L(BOOM,1.11,.35), L(HAMMER,.74,.3,.06)},
	},
	Hit = {
		{L(HAMMER,.95,.31), L(DIRT,1.25,.67), L(PLATE,1.1,.24,.02)},
		{L(PLATE,1.17,.43), L(DIRT,.97,.72)},
		{L(DIRT,1.38,.67), L(HAMMER,.81,.36,.022)},
	},
	Hurt = {{L(DIRT,.85,.78), L(PLATE,.75,.38,.03)}},
	Wound = {
		{L(DIRT,.83,.78), L(HAMMER,.73,.29), L(PLATE,.95,.35,.027)},
		{L(DIRT,.97,.75), L(PLATE,.79,.38), L(HAMMER,1.19,.21,.038)},
	},
	Swing = {{L(AIR,1.15,.38)}, {L(AIR,1.03,.36), L(PLATE,1.28,.09)}},
	SwingHeavy = {{L(RUSH,.95,.54)}, {L(RUSH,.8,.45), L(AIR,1.21,.15,.035)}},
	EnemySwing = {{L(RUSH,1.08,.33)}, {L(AIR,.78,.31), L(PLATE,.7,.11)}},
	Heavy = {
		{L(DIRT,.9,.8), L(BOOM,1.25,.39), L(HAMMER,.8,.4,.02)},
		{L(DIRT,.78,.72), L(BOOM,1.41,.43), L(PLATE,.62,.38,.038)},
	},
	Crit = {
		{L(BOOM,.85,.72), L(EDGE,.8,.69), L(DIRT,.7,.79,.03)},
		{L(BOOM,.76,.67), L(EDGE,1.13,.6), L(DIRT,.82,.76,.032), L(BELL,.73,.26,.09)},
	},
	Warn = {{L(BELL,.5,.69)}},
	RageOn = {{L(BOOM,.7,.77), L(BELL,.42,.48,.03)}},
	SwordBreak = {{L(EDGE,1.45,.85), L(BREAK,.9,.81,.02), L(BELL,.8,.35,.05)}},
	Heal = {{L(WATER,1.4,.5)}},
	Evade = {{L(AIR,.82,.26), L(PLATE,1.14,.13)}, {L(RUSH,1.52,.24), L(PLATE,.91,.14)}},
}

type Voice = { sound: Sound, emitter: Attachment }
type Pool = { voices: {Voice}, cursor: number }
local pools: {[Asset]: Pool} = {}
local preload: {Instance} = {}
local function reserve(asset: Asset, count: number)
	local voices: {Voice} = {}
	for i=1,count do
		local emitter = Instance.new("Attachment")
		emitter.Name, emitter.Parent = "GOR_Emitter", workspace.Terrain
		local s = Instance.new("Sound")
		s.SoundId = if typeof(asset)=="number" then "rbxassetid://"..asset else asset
		s.Name = "Voice_"..tostring(asset)
		s.SoundGroup = if asset==EDGE or asset==HAMMER or asset==BELL then metal else mix
		s.RollOffMinDistance, s.RollOffMaxDistance = 18, 82
		s.Parent = emitter
		voices[i] = { sound=s, emitter=emitter }
		if i==1 then table.insert(preload,s) end
	end
	pools[asset] = { voices=voices, cursor=0 }
end
for _,asset in {EDGE, HAMMER, BELL, BOOM, AIR, RUSH} do reserve(asset,3) end
for _,asset in {PLATE, DIRT} do reserve(asset,5) end
reserve(BREAK,2)
reserve(WATER,1)

task.spawn(function()
	local provider = game:GetService("ContentProvider")
	pcall(function() provider:PreloadAsync(preload) end)
end)

local function emit(asset: Asset, pos: Vector3?, rate: number, gain: number)
	local pool = pools[asset]
	pool.cursor = pool.cursor % #pool.voices + 1
	local v = pool.voices[pool.cursor]
	local s = v.sound
	if s.Playing then s:Stop() end
	if pos then
		v.emitter.WorldPosition = pos
		s.Parent = v.emitter
	else
		s.Parent = mix
	end
	s.PlaybackSpeed, s.Volume, s.TimePosition = rate, gain, 0
	s:Play()
end

local rng = Random.new()
local previous: {[string]: number} = {}
function Effects.play(name: string, pos: Vector3?)
	local options = bank[name]
	if not options then return end
	-- Uniformly sample every take except the last one that played.
	local last = previous[name]
	local index = rng:NextInteger(1, if last and #options>1 then #options-1 else #options)
	if last and #options>1 and index>=last then index+=1 end
	previous[name] = index
	local rate = rng:NextNumber(.965,1.035)
	local gain = rng:NextNumber(.945,1.025)
	local token = generation
	for _,layer in options[index] do
		if layer.delay>0 then
			task.delay(layer.delay,function()
				if token==generation then emit(layer.asset,pos,layer.rate*rate,layer.gain*gain) end
			end)
		else
			emit(layer.asset,pos,layer.rate*rate,layer.gain*gain)
		end
	end
end

-- Accumulate distance under the boots. Pushing into a wall, seated poses,
-- knockback and displacements on reset must never trigger running sounds.
local previousRoot: BasePart? = nil
local previousPos, phase, side, evading = Vector3.zero, .48, -1, false
function Effects.travel(root: BasePart, hum: Humanoid, dt: number)
	local pos = root.Position
	if previousRoot~=root then
		previousRoot, previousPos, phase, evading = root, pos, .48, false
		local running=root:FindFirstChild("Running")
		if running and running:IsA("Sound") then running.Volume=0
		elseif running and running:IsA("AudioPlayer") then running.Volume=0 end
		return
	end
	local delta = pos-previousPos
	previousPos = pos
	local state = root.Parent and root.Parent:GetAttribute("State")
	local dodge = state=="Dodge"
	if dodge and not evading then Effects.play("Evade",pos) end
	evading = dodge
	local ground = hum.FloorMaterial
	local distance = Vector2.new(delta.X,delta.Z).Magnitude
	local speed = distance/math.max(dt,.001)
	if root.Anchored or dodge or state=="Dead" or hum.MoveDirection.Magnitude<.04
		or ground==Enum.Material.Air or speed>28 or speed<.6 then return end
	phase += distance / (1.5+.14*speed)
	if phase<1 then return end
	phase %= 1
	side = -side
	local hard = ground==Enum.Material.Slate or ground==Enum.Material.Rock or ground==Enum.Material.WoodPlanks
	local pace = math.clamp(speed/18,.12,1)
	local foot = pos + root.CFrame.RightVector*(side*.55) - Vector3.yAxis*hum.HipHeight
	local rate = (if hard then 1.51 else 1.15) + side*.07 + rng:NextNumber(-.095,.095)
	emit(DIRT,foot,rate,.046+pace*.095)
	if side>0 or pace>.81 then
		emit(PLATE,foot, rng:NextNumber(.94,1.24),.019+pace*.046)
	end
end

function Effects.spark(pos: Vector3, color: Color3, count: number, size: number?)
	local holder = Instance.new("Attachment")
	holder.WorldPosition = pos
	holder.Parent = workspace.Terrain
	local p = Instance.new("ParticleEmitter")
	p.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0,Color3.fromRGB(255,247,192)),
		ColorSequenceKeypoint.new(.32,color),
		ColorSequenceKeypoint.new(1,Color3.fromRGB(163,46,8)),
	})
	p.Orientation = Enum.ParticleOrientation.VelocityParallel
	p.Squash = NumberSequence.new(-.64)
	p.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	p.LightEmission = 1
	p.LightInfluence = 0
	p.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, (size or 1) * 0.35),
		NumberSequenceKeypoint.new(1, 0),
	})
	p.Lifetime = NumberRange.new(0.15, 0.43)
	p.Speed = NumberRange.new(16, 37)
	p.SpreadAngle = Vector2.new(180, 180)
	p.Drag = 6
	p.Acceleration = Vector3.new(0, -40, 0)
	p.Rate = 0
	p.Parent = holder
	p:Emit(count)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 14 * (size or 1)
	light.Brightness = 3.4
	light.Parent = holder
	TweenService:Create(light, TweenInfo.new(0.18), { Brightness = 0 }):Play()
	Debris:AddItem(holder, 0.6)
end

function Effects.shake(amount: number)
	Effects.trauma = math.min(1, Effects.trauma + amount)
end

-- A short visual accent. Never seize physics ownership during a hit.
function Effects.hitStop(duration: number)
	Effects.stoppedUntil = math.max(Effects.stoppedUntil,os.clock()+math.min(.053,duration))
end

function Effects.isStopped(): boolean
	return os.clock() < Effects.stoppedUntil
end

-- Brief full-screen tint (white for deflect, red for danger).
local flashFrame: Frame? = nil
function Effects.reset()
	generation += 1
	previousRoot=nil
	for _,pool in pools do
		for _,voice in pool.voices do
			if voice.sound.Playing then voice.sound:Stop() end
		end
	end
	Effects.stoppedUntil,Effects.trauma = 0,0
	if flashFrame then flashFrame.BackgroundTransparency=1 end
end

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
	h.FillTransparency = 0.79
	h.OutlineTransparency = .16
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Parent = model
	TweenService:Create(h, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		FillTransparency = 1,
		OutlineTransparency = 1,
	}):Play()
	Debris:AddItem(h, duration + 0.05)
end

return Effects
