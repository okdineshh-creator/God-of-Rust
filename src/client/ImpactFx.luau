--!strict
-- Impact frames on screen. shared/Combat/ImpactFrames holds the presets and
-- the frame timeline; this module turns the current frame into a colour
-- grade (one ColorCorrectionEffect of our own in Lighting), and plays the
-- rest of the hit: hit stop, camera kick, sound and ground dust.
--
-- The grade also carries a quiet warm tint while Crone's rage is burning.
-- Slow motion after an impact is sent by the server (TimeScale events).

local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ImpactFrames = require(Shared:WaitForChild("Combat"):WaitForChild("ImpactFrames"))
local Effects = require(script.Parent:WaitForChild("Effects"))

local ImpactFx = {}

type Grade = { Brightness: number, Contrast: number, Saturation: number, Tint: Color3 }

local NEUTRAL: Grade = { Brightness = 0, Contrast = 0, Saturation = 0, Tint = Color3.new(1, 1, 1) }
local RAGE: Grade = { Brightness = -0.02, Contrast = 0.18, Saturation = -0.22, Tint = Color3.fromRGB(255, 214, 190) }
-- Down on one knee (the second wind): the colour drains out of the world.
local DRAIN: Grade = { Brightness = -0.1, Contrast = 0.12, Saturation = -0.92, Tint = Color3.fromRGB(196, 202, 212) }
local GRADES: { [ImpactFrames.Mode]: Grade } = {
	Flash = { Brightness = 0.2, Contrast = 0.85, Saturation = -0.9, Tint = Color3.fromRGB(255, 247, 232) },
	Crush = { Brightness = -0.32, Contrast = 1, Saturation = -1, Tint = Color3.fromRGB(214, 204, 198) },
	Rust = { Brightness = -0.06, Contrast = 0.55, Saturation = -0.45, Tint = Color3.fromRGB(255, 168, 118) },
}
-- A perfect evade: the colour dips out and straight back, nothing brighter.
local DESAT: Grade = { Brightness = 0, Contrast = 0.06, Saturation = -0.7, Tint = Color3.new(1, 1, 1) }
local PULSE_TIME = 0.15
local RETURN_TIME = 0.14 -- seconds for the grade to settle after the last frame

local effect: ColorCorrectionEffect? = nil
local preset: ImpactFrames.Preset? = nil
local elapsed = 0
local settle = 1 -- 0 right after the last frame, 1 = settled
local last: Grade = NEUTRAL
local rage = 0 -- 0..1, eased
local rageOn = false
local drain = 0 -- 0..1, eased
local drainOn = false
local pulse = PULSE_TIME -- seconds into the desaturation pulse (PULSE_TIME = none)

local function grade(): ColorCorrectionEffect
	local e = effect
	if e and e.Parent then
		return e
	end
	local created = Instance.new("ColorCorrectionEffect")
	created.Name = "GOR_ImpactGrade"
	created.Enabled = false
	created.Parent = Lighting
	effect = created
	return created
end

local function mix(a: Grade, b: Grade, t: number): Grade
	return {
		Brightness = a.Brightness + (b.Brightness - a.Brightness) * t,
		Contrast = a.Contrast + (b.Contrast - a.Contrast) * t,
		Saturation = a.Saturation + (b.Saturation - a.Saturation) * t,
		Tint = a.Tint:Lerp(b.Tint, t),
	}
end

local function dust(pos: Vector3)
	local holder = Instance.new("Attachment")
	holder.WorldPosition = pos
	holder.Parent = workspace.Terrain
	local p = Instance.new("ParticleEmitter")
	p.Texture = "rbxasset://textures/particles/smoke_main.dds"
	p.Color = ColorSequence.new(Color3.fromRGB(120, 104, 88), Color3.fromRGB(70, 62, 55))
	p.LightEmission = 0
	p.LightInfluence = 1
	p.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(0.4, 0.7),
		NumberSequenceKeypoint.new(1, 1),
	})
	p.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 7) })
	p.Lifetime = NumberRange.new(0.9, 1.7)
	p.Speed = NumberRange.new(10, 22)
	p.Drag = 4
	p.EmissionDirection = Enum.NormalId.Top
	p.SpreadAngle = Vector2.new(82, 82)
	p.Rotation = NumberRange.new(0, 360)
	p.RotSpeed = NumberRange.new(-30, 30)
	p.Acceleration = Vector3.new(0, 2, 0)
	p.Rate = 0
	p.Parent = holder
	p:Emit(26)
	Debris:AddItem(holder, 2.2)
end

-- Play a preset by name at a world position (the position is optional).
function ImpactFx.play(name: string?, pos: Vector3?)
	local found = if name then ImpactFrames.get(name) else nil
	if not found then
		return
	end
	preset = found
	elapsed = 0
	settle = 0
	Effects.hitStop(found.HitStop)
	Effects.shake(found.Shake)
	if found.Sound then
		Effects.play(found.Sound, pos)
	end
	if found.Dust and pos then
		dust(pos)
	end
end

-- The drained world while the player is Down (a slow fade out; the colour
-- comes back fast on the rise).
function ImpactFx.setDrain(on: boolean)
	drainOn = on
end

-- A brief dip of the picture's colour (a perfect evade), about 0.15 s.
function ImpactFx.pulse()
	pulse = 0
end

-- The rage tint under everything else.
function ImpactFx.setRage(active: boolean)
	rageOn = active
end

function ImpactFx.step(realDt: number)
	rage += ((if rageOn then 1 else 0) - rage) * (1 - math.exp(-5 * realDt))
	if rage < 0.004 and not rageOn then
		rage = 0
	end
	if drainOn then
		drain = math.min(1, drain + realDt / 0.9)
	elseif drain > 0 then
		drain = math.max(0, drain - realDt / 0.3)
	end
	local base = if rage > 0 then mix(NEUTRAL, RAGE, rage) else NEUTRAL
	if drain > 0 then
		base = mix(base, DRAIN, drain * drain * (3 - 2 * drain))
	end
	if pulse < PULSE_TIME then
		base = mix(base, DESAT, math.sin(math.pi * pulse / PULSE_TIME))
		pulse = math.min(PULSE_TIME, pulse + realDt)
	end
	local shown = base
	local current = preset
	if current then
		local frame = ImpactFrames.at(current, elapsed)
		elapsed += realDt
		if frame then
			last = GRADES[frame.Mode]
			shown = last
		else
			preset = nil
		end
	end
	if not preset and settle < 1 then
		settle = math.min(1, settle + realDt / RETURN_TIME)
		shown = mix(last, base, settle)
	end

	if shown == NEUTRAL then
		local e = effect
		if e and e.Enabled then
			e.Enabled = false
		end
		return
	end
	local e = grade()
	e.Brightness = shown.Brightness
	e.Contrast = shown.Contrast
	e.Saturation = shown.Saturation
	e.TintColor = shown.Tint
	e.Enabled = true
end

function ImpactFx.reset()
	preset = nil
	settle = 1
	rageOn = false
	rage = 0
	drainOn = false
	drain = 0
	pulse = PULSE_TIME
	local e = effect
	if e then
		e.Enabled = false
	end
end

return ImpactFx
