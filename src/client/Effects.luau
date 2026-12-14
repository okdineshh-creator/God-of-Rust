--!strict
-- Client feedback: sparks, sounds, screen flashes, hit stop and the shared
-- camera trauma value that CameraRig reads.

local Debris = game:GetService("Debris")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Voices = require(Shared:WaitForChild("Voices"))
-- Per-clip start (seconds) and loudness (volume multiplier), measured in
-- Studio. Any id may be missing from either: start 0, level 1.
local function lookup(found: any): { [any]: number }
	return if typeof(found) == "table" then found else {}
end
local VoiceStarts = lookup(require(Shared:WaitForChild("VoiceStarts")))
local VoiceLevels = lookup(require(Shared:WaitForChild("VoiceLevels")))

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

-- Seconds of silence at the head of each asset (measured; filled later).
-- A pooled sound starts there so the attack lands on the frame it is played.
local START: {[Asset]: number} = {}

-- Purpose-made single-shot sounds by cue name (asset ids; filled once they
-- are uploaded). A cue listed here plays one of these instead of its layers.
local OVERRIDE: {[string]: {number}} = {}

-- Cues that mark a blow meeting a body or a blade. All their layers start on
-- the same frame (a flam reads as a second hit) and one cannot sound twice
-- within CONTACT_GAP (two reactions for one blow).
local CONTACT: {[string]: boolean} = {
	Block = true, Deflect = true, DeflectPrecise = true, Hit = true, Hurt = true, Wound = true,
	Heavy = true, Crit = true, GuardBreak = true, TollSlash = true, TollBell = true, Shatter = true,
	BossBreak = true,
}
local CONTACT_GAP = 0.06

-- A held guard is a dull, low knock with no ring: iron on leather and mud,
-- so the ear tells it from a deflect. A timed deflect has a bright attack,
-- a tuned second strike and a longer inharmonic decay; a precise one rings
-- higher again with a second bell. The boss's posture break is the heaviest
-- thing in the game.
local bank: {[string]: {Cue}} = {
	Block = {
		{L(EDGE,.74,.48), L(PLATE,.7,.36), L(DIRT,.92,.3,.012)},
		{L(HAMMER,.9,.5), L(EDGE,.8,.42), L(PLATE,.8,.27,.03)},
		{L(EDGE,.7,.5), L(DIRT,1.02,.33), L(HAMMER,1.05,.24,.035)},
		{L(PLATE,.78,.38), L(EDGE,.84,.44), L(DIRT,.86,.25,.028)},
	},
	Deflect = {
		{L(EDGE,1.16,.86), L(HAMMER,1.38,.39), L(BELL,1.52,.35,.038)},
		{L(HAMMER,1.12,.44), L(EDGE,1.31,.79), L(BELL,1.78,.34,.052)},
		{L(EDGE,1.09,.84), L(BELL,1.37,.38), L(HAMMER,1.63,.3,.043)},
		{L(EDGE,1.25,.83), L(HAMMER,1.03,.36), L(BELL,1.61,.41,.032)},
	},
	DeflectPrecise = {
		{L(EDGE,1.24,.92), L(HAMMER,1.46,.4), L(BELL,1.96,.44,.026), L(BELL,2.45,.25,.082)},
		{L(EDGE,1.33,.88), L(HAMMER,1.2,.42), L(BELL,2.12,.42,.03), L(BELL,2.62,.22,.09)},
	},
	BossBreak = {
		{L(BOOM,.6,.92), L(BREAK,.7,.86,.012), L(HAMMER,.58,.56,.03), L(DIRT,.62,.8,.02), L(BELL,.36,.5,.075)},
		{L(BOOM,.55,.9), L(BREAK,.64,.84,.014), L(HAMMER,.66,.5,.028), L(DIRT,.56,.82,.022), L(BELL,.33,.48,.08)},
	},
	Shatter = {{L(BREAK,.84,.78), L(BOOM,.92,.6), L(DIRT,.72,.7,.018), L(PLATE,.6,.36,.045)}},
	Thud = {{L(DIRT,.6,.5), L(PLATE,.52,.28,.012)}, {L(DIRT,.68,.46), L(PLATE,.58,.26,.012)}},
	Chime = {{L(BELL,1.32,.2), L(BELL,1.98,.11,.09)}},
	Danger = {{L(BELL,.44,.76), L(EDGE,1.72,.5,.012)}},
	Tick = {{L(BELL,2.25,.15), L(PLATE,1.7,.1)}},
	Miss = {{L(DIRT,.78,.22), L(PLATE,.66,.12,.02)}},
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
	-- v09: a perfect evade. Air only (no metal, so no room): short and dry.
	PerfectEvade = {{L(AIR,1.38,.42), L(RUSH,1.9,.13,.018)}, {L(AIR,1.27,.4), L(RUSH,1.76,.12,.02)}},
	-- v08: the second wind and the thrown sword.
	Downed = {{L(DIRT,.5,.8), L(PLATE,.46,.36,.04), L(BELL,.3,.3,.12)}},
	RiseBreath = {{L(AIR,.58,.72), L(RUSH,.74,.34,.05), L(DIRT,.8,.3,.22)}},
	TollBell = {
		{L(BELL,.3,.95), L(BOOM,.52,.74), L(HAMMER,.42,.55,.02), L(BELL,.45,.42,.07), L(DIRT,.6,.6,.03)},
		{L(BELL,.33,.92), L(BOOM,.48,.76), L(HAMMER,.46,.5,.025), L(BELL,.5,.38,.08), L(DIRT,.66,.58,.03)},
	},
	TollSlash = {{L(EDGE,.7,.9), L(BOOM,.7,.7,.01), L(BREAK,.6,.6,.02), L(DIRT,.7,.7,.03), L(BELL,.5,.32,.08)}},
	Clatter = {
		{L(PLATE,.55,.55), L(EDGE,.52,.3,.03), L(DIRT,.72,.45,.05), L(PLATE,.7,.28,.15)},
		{L(PLATE,.6,.5), L(DIRT,.66,.46,.04), L(EDGE,.48,.26,.07), L(PLATE,.78,.24,.18)},
	},
	Take = {{L(DIRT,.9,.4), L(EDGE,.62,.34,.06)}},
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
	s.PlaybackSpeed, s.Volume, s.TimePosition = rate, gain, START[asset] or 0
	s:Play()
end

-- Single shots (OVERRIDE): a small pool per id, built on first use.
local function emitShot(id: number, pos: Vector3?, rate: number, gain: number)
	if not pools[id] then
		reserve(id, 2)
	end
	emit(id, pos, rate, gain)
end

local rng = Random.new()
local previous: {[string]: number} = {}
local contactAt: {[string]: number} = {}
-- `power` 0..1 (default 0.6): how hard the blow or how close the parry was.
-- It scales the cue from about 0.55 to 1.15 of its gain and drops the pitch
-- by up to 4% as it grows (heavier is lower).
function Effects.play(name: string, pos: Vector3?, power: number?)
	local contact = CONTACT[name] == true
	if contact then
		local now = os.clock()
		if now - (contactAt[name] or -math.huge) < CONTACT_GAP then
			return -- one blow, one sound
		end
		contactAt[name] = now
	end
	local p = math.clamp(power or 0.6, 0, 1)
	local weight = 0.55 + 0.6 * p
	local tone = 1.04 - 0.08 * p
	local shots = OVERRIDE[name]
	if shots and #shots > 0 then
		local last = previous[name]
		local index = rng:NextInteger(1, if last and #shots>1 then #shots-1 else #shots)
		if last and #shots>1 and index>=last then index+=1 end
		previous[name] = index
		emitShot(shots[index], pos, tone*rng:NextNumber(.985,1.015), weight*rng:NextNumber(.96,1.02))
		return
	end
	local options = bank[name]
	if not options then return end
	-- Uniformly sample every take except the last one that played.
	local last = previous[name]
	local index = rng:NextInteger(1, if last and #options>1 then #options-1 else #options)
	if last and #options>1 and index>=last then index+=1 end
	previous[name] = index
	local rate = rng:NextNumber(.965,1.035) * (if power then tone else 1)
	local gain = rng:NextNumber(.945,1.025) * (if power then weight else 1)
	local token = generation
	for _,layer in options[index] do
		if layer.delay>0 and not contact then
			task.delay(layer.delay,function()
				if token==generation then emit(layer.asset,pos,layer.rate*rate,layer.gain*gain) end
			end)
		else
			emit(layer.asset,pos,layer.rate*rate,layer.gain*gain)
		end
	end
end

-- Voices (shared/Voices: asset id lists). One speaker per actor ("Hero" for
-- the Hero* lists, "Boss" for the rest), so an actor never says two things at
-- once. A line ranks death > hurt hard (and the groan, the roar) > hurt >
-- effort: a higher one cuts the line playing, a lower one is dropped, an
-- equal one waits it out unless `force` cuts it. Random pick, never the same
-- take twice in a row, pitch within 5% of the base. Each clip starts where
-- its sound begins (VoiceStarts) at a matched loudness (VoiceLevels). Hero
-- lines are heard flat (non-positional); boss lines come from where he
-- stands. An empty or missing list plays nothing.
-- `pitch`: the base playback speed (the random spread goes on top);
-- Boss* lists default to 0.78 so his voice sits below the hero's.
export type VoiceOptions = { volume: number?, force: boolean?, actor: string?, pitch: number? }
type Speaker = { sound: Sound, emitter: Attachment }
local speakers: {[string]: Speaker} = {}
local lastVoice: {[string]: number} = {}
local lastVoiceId: {[string]: any} = {}
local speakerRank: {[string]: number} = {}
local speakerToken: {[string]: number} = {}
local function rank(listName: string): number
	if string.find(listName, "Death", 1, true) then
		return 4
	elseif string.find(listName, "HurtHard", 1, true) or string.find(listName, "Down", 1, true)
		or string.find(listName, "Roar", 1, true) then
		return 3
	elseif string.find(listName, "Effort", 1, true) then
		return 1
	end
	return 2
end
local function speaker(actor: string): Speaker
	local known = speakers[actor]
	if known and known.emitter.Parent then
		return known
	end
	local emitter = Instance.new("Attachment")
	emitter.Name, emitter.Parent = "GOR_Voice_"..actor, workspace.Terrain
	local s = Instance.new("Sound")
	s.Name = "Voice"
	s.SoundGroup = mix
	s.RollOffMinDistance, s.RollOffMaxDistance = 26, 140
	s.Parent = emitter
	local made: Speaker = { sound = s, emitter = emitter }
	speakers[actor] = made
	return made
end

function Effects.voice(listName: string, pos: Vector3?, opts: VoiceOptions?): boolean
	local list = (Voices :: any)[listName]
	if typeof(list) ~= "table" then
		return false
	end
	local count = #list
	if count == 0 then
		return false
	end
	local o: VoiceOptions = opts or {}
	local actor = o.actor or (if string.sub(listName, 1, 4) == "Hero" then "Hero" else "Boss")
	local v = speaker(actor)
	local s = v.sound
	local level = rank(listName)
	if s.Playing then
		-- One voice per actor at a time: only a more important line cuts in.
		local current = speakerRank[actor] or 0
		if level < current or (level == current and not o.force) then
			return false
		end
	end
	local last = lastVoice[listName]
	local index = rng:NextInteger(1, if last and count > 1 then count - 1 else count)
	if last and count > 1 and index >= last then
		index += 1
	end
	local id = list[index]
	if count > 1 and id == lastVoiceId[actor] then
		index = index % count + 1 -- never the same take twice in a row, across lists too
		id = list[index]
	end
	if typeof(id) ~= "number" and typeof(id) ~= "string" then
		return false
	end
	lastVoice[listName] = index
	lastVoiceId[actor] = id
	if s.Playing then
		s:Stop()
	end
	s.SoundId = if typeof(id) == "number" then "rbxassetid://" .. id else id
	if pos then
		v.emitter.WorldPosition = pos
		s.Parent = v.emitter
	else
		s.Parent = mix
	end
	local base = o.pitch or (if string.sub(listName, 1, 4) == "Boss" then 0.78 else 1)
	s.PlaybackSpeed = base * rng:NextNumber(.95, 1.05)
	local gain = VoiceLevels[id]
	s.Volume = (o.volume or .85) * (if typeof(gain) == "number" then gain else 1)
	local startAt = VoiceStarts[id]
	local from = if typeof(startAt) == "number" and startAt > 0 then startAt else 0
	speakerRank[actor] = level
	speakerToken[actor] = (speakerToken[actor] or 0) + 1
	local token = speakerToken[actor]
	s.TimePosition = from
	s:Play()
	if from > 0 and not s.IsLoaded then
		-- Not loaded yet: TimePosition may not hold; set it again once it is.
		task.spawn(function()
			s.Loaded:Wait()
			if speakerToken[actor] == token and s.Playing and s.TimePosition < from then
				s.TimePosition = from
			end
		end)
	end
	return true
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
		or state=="Down" or ground==Enum.Material.Air or speed>28 or speed<.6 then return end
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
-- `extra` adds held frames past the usual cap (a precise deflect).
function Effects.hitStop(duration: number, extra: number?)
	local more = extra or 0
	Effects.stoppedUntil = math.max(Effects.stoppedUntil,os.clock()+math.min(.053+more,duration+more))
end

function Effects.isStopped(): boolean
	return os.clock() < Effects.stoppedUntil
end

-- Low-health breath: two soft pulses per cycle (in on AIR, out on RUSH),
-- slowed and low-passed so it sits under the fight. Audio API voices built
-- once on first use and played into the score's output device when it
-- exists. Effects.breathPulse (0..1) lets the HUD vignette move with it.
local BREATH_CYCLE = 1.1
local inhale: AudioPlayer? = nil
local exhale: AudioPlayer? = nil
local breathLevel, breathPhase, breathHalf = 0, 0, 0
Effects.breathPulse = 0
local function buildBreath()
	if inhale then return end
	local folder = Instance.new("Folder")
	folder.Name, folder.Parent = "GOR_Breath", SoundService
	local score = SoundService:FindFirstChild("IronAndAsh")
	local out: Instance? = if score then score:FindFirstChildOfClass("AudioDeviceOutput") else nil
	if not out then
		local own = Instance.new("AudioDeviceOutput")
		own.Parent = folder
		out = own
	end
	local function link(a: Instance, b: Instance)
		local w = Instance.new("Wire")
		w.SourceInstance, w.TargetInstance, w.Parent = a, b, folder
	end
	local function voice(name: string, id: number, cut: number): AudioPlayer
		local p = Instance.new("AudioPlayer")
		p.Name, p.Asset, p.Volume, p.Parent = name, "rbxassetid://"..id, 0, folder
		local f = Instance.new("AudioFilter")
		f.FilterType, f.Frequency, f.Parent = Enum.AudioFilterType.Lowpass12dB, cut, folder
		link(p, f)
		link(f, out :: Instance)
		return p
	end
	inhale = voice("In", AIR, 950)
	exhale = voice("Out", RUSH, 540)
end

local function breathCut()
	breathLevel, breathPhase, breathHalf = 0, 0, 0
	Effects.breathPulse = 0
	local a, b = inhale, exhale
	if a and b then
		a.Volume, b.Volume = 0, 0
		a:Stop()
		b:Stop()
	end
end
Effects.breathStop = breathCut

-- Every frame, real seconds. `want`: health is low and the fight is live.
function Effects.breathe(dt: number, want: boolean)
	if not want and breathLevel <= 0 then
		return
	end
	buildBreath()
	local pIn, pOut = inhale :: AudioPlayer, exhale :: AudioPlayer
	breathLevel = math.clamp(breathLevel + (if want then dt/.9 else -dt/.45), 0, 1)
	if breathLevel <= 0 then
		breathCut()
		return
	end
	breathPhase = (breathPhase + dt/BREATH_CYCLE) % 1
	local half = if breathPhase < .5 then 1 else 2
	if half ~= breathHalf then
		breathHalf = half
		local p = if half == 1 then pIn else pOut
		if p.IsReady then
			p.TimePosition, p.PlaybackSpeed = 0, if half == 1 then .62 else .47
			p:Play()
		end
	end
	local inEnv = if breathPhase < .46 then math.sin(math.pi*breathPhase/.46) else 0
	local outEnv = if breathPhase >= .5 and breathPhase < .98 then math.sin(math.pi*(breathPhase-.5)/.48) else 0
	pIn.Volume = .15*breathLevel*inEnv
	pOut.Volume = .19*breathLevel*outEnv
	Effects.breathPulse = breathLevel*math.max(inEnv, outEnv*.8)
end

-- Brief full-screen tint (white for deflect, red for danger).
local flashFrame: Frame? = nil
function Effects.reset()
	generation += 1
	previousRoot=nil
	breathCut()
	for _,pool in pools do
		for _,voice in pool.voices do
			if voice.sound.Playing then voice.sound:Stop() end
		end
	end
	for _,spoken in speakers do
		if spoken.sound.Playing then spoken.sound:Stop() end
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

-- Red outline pulse on a model for unblockable warnings. One outline per
-- model: calling again (the impact moved, e.g. a lesson's slow motion) holds
-- it and restarts the fade over the new duration instead of stacking.
type Warn = { h: Highlight, tween: Tween?, token: number }
local warns: {[Model]: Warn} = {}
function Effects.warnHighlight(model: Model, duration: number)
	local w = warns[model]
	if not w or not w.h.Parent then
		local h = Instance.new("Highlight")
		h.FillColor = Color3.fromRGB(255, 30, 20)
		h.OutlineColor = Color3.fromRGB(255, 60, 40)
		h.DepthMode = Enum.HighlightDepthMode.Occluded
		h.Parent = model
		w = { h = h, tween = nil, token = 0 }
		warns[model] = w
	end
	local warn = w :: Warn
	local h = warn.h
	if warn.tween then
		(warn.tween :: Tween):Cancel()
	end
	h.FillTransparency = 0.79
	h.OutlineTransparency = .16
	local tween = TweenService:Create(h, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		FillTransparency = 1,
		OutlineTransparency = 1,
	})
	warn.tween = tween
	warn.token += 1
	local token = warn.token
	tween:Play()
	task.delay(duration + 0.05, function()
		if warns[model] == warn and warn.token == token then
			warns[model] = nil
			h:Destroy()
		end
	end)
end

return Effects
