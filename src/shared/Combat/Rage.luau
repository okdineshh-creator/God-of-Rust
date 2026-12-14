--!strict
-- Rage meter for the comeback phase. Pure logic.
--
-- Rage builds from fighting well and from being hurt, and bleeds away when
-- the fight goes quiet. When full the player can let it go: for a few seconds
-- every blow lands harder and breaks posture faster. Using it empties it.

local Rage = {}
Rage.__index = Rage

export type Spec = {
	Max: number,
	OnDeflect: number, -- perfect deflect
	OnHit: number, -- landed a blow
	OnHurt: number, -- took a clean hit
	OnBlock: number, -- blocked a hit
	DecayDelay: number, -- seconds of quiet before it starts to bleed
	Decay: number, -- per second after the delay
	ActiveTime: number, -- seconds a release lasts
	DamageMult: number,
	PostureMult: number,
	Start: number?, -- rage at the start of the phase (the sword just broke)
}

export type Source = "Deflect" | "Hit" | "Hurt" | "Block"

export type Rage = typeof(setmetatable(
	{} :: { spec: Spec, value: number, quiet: number, activeLeft: number, enabled: boolean },
	Rage
))

function Rage.new(spec: Spec): Rage
	return setmetatable({ spec = spec, value = 0, quiet = 0, activeLeft = 0, enabled = false }, Rage)
end

-- Rage only exists in phases that turn it on.
function Rage.Enable(self: Rage, enabled: boolean)
	self.enabled = enabled
	self.activeLeft = 0
	self.quiet = 0
	self.value = if enabled then math.clamp(self.spec.Start or 0, 0, self.spec.Max) else 0
end

function Rage.Add(self: Rage, source: Source)
	if not self.enabled or self.activeLeft > 0 then
		return
	end
	local spec = self.spec
	local amount = if source == "Deflect"
		then spec.OnDeflect
		elseif source == "Hit" then spec.OnHit
		elseif source == "Hurt" then spec.OnHurt
		else spec.OnBlock
	self.value = math.clamp(self.value + amount, 0, spec.Max)
	self.quiet = 0
end

-- A fixed amount (v09: a perfect evade). Like Add: only while the meter is
-- enabled and not burning.
function Rage.Gain(self: Rage, amount: number)
	if not self.enabled or self.activeLeft > 0 or amount ~= amount or amount <= 0 then
		return
	end
	self.value = math.clamp(self.value + amount, 0, self.spec.Max)
	self.quiet = 0
end

function Rage.Step(self: Rage, dt: number)
	if not self.enabled or dt <= 0 then
		return
	end
	local spec = self.spec
	if self.activeLeft > 0 then
		self.activeLeft = math.max(0, self.activeLeft - dt)
		self.value = spec.Max * (self.activeLeft / spec.ActiveTime)
		return
	end
	self.quiet += dt
	if self.quiet > spec.DecayDelay and self.value > 0 and self.value < spec.Max then
		self.value = math.max(0, self.value - spec.Decay * dt)
	end
end

function Rage.Fraction(self: Rage): number
	return math.clamp(self.value / self.spec.Max, 0, 1)
end

function Rage.CanActivate(self: Rage): boolean
	return self.enabled and self.activeLeft <= 0 and self.value >= self.spec.Max
end

function Rage.Activate(self: Rage): boolean
	if not self:CanActivate() then
		return false
	end
	self.activeLeft = self.spec.ActiveTime
	return true
end

-- Spent on a second wind (v08): the meter is emptied, any release ends.
function Rage.Empty(self: Rage)
	self.value = 0
	self.activeLeft = 0
	self.quiet = 0
end

function Rage.IsActive(self: Rage): boolean
	return self.activeLeft > 0
end

function Rage.DamageMult(self: Rage): number
	return if self.activeLeft > 0 then self.spec.DamageMult else 1
end

function Rage.PostureMult(self: Rage): number
	return if self.activeLeft > 0 then self.spec.PostureMult else 1
end

return Rage
