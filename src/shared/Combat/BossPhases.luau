--!strict
-- Boss phase controller. Pure logic.
--
-- A boss has an ordered list of phases. Each phase ends at a health floor (a
-- fraction of max health). Damage can never push the boss below the floor of
-- the current phase: the hit that reaches it "gates" the phase, the server
-- plays that phase's scripted exit (Grell's hand cut, Vane breaking the
-- sword, a finisher), and only then moves on. This is what stops a big hit
-- from skipping a story beat.

local BossPhases = {}
BossPhases.__index = BossPhases

export type Phase = {
	Id: string,
	Floor: number, -- health fraction where this phase ends (0..1)
	Attacks: { string }, -- attack ids the boss may pick
	Speed: number, -- wind-up and recovery time multiplier (below 1 is faster)
	Idle: number, -- idle time multiplier
	Damage: number, -- outgoing damage multiplier
	PostureRegen: number, -- posture recovery multiplier
	Exit: string?, -- scripted event when the floor is reached (key of the boss's Exit table)
	FloorHealth: number?, -- absolute floor override (keep the boss at 1 HP for a finisher)
	Poise: number?, -- multiplier on Stats.Poise (shared/Combat/Stagger)
	Weapon: ("Great" | "Falchion" | "Pike")?, -- the weapon in his hands this phase (default: the definition's)
	GuardAfter: number?, -- blows of a string he lets land before he turns the next (shared/Combat/BossGuard); nil: never
	Unbreakable: boolean?, -- his posture never fills: posture damage is dropped, no Broken state, no critical strike
	Maim: number?, -- every Unblockable attack that lands does exactly Maim * the player's MaxHealth
	Tolls: number?, -- health is this many segments; only a toll punch breaks one (shared/Combat/Toll)
}

export type BossPhases = typeof(setmetatable(
	{} :: { maxHealth: number, phases: { Phase }, index: number, gated: boolean },
	BossPhases
))

-- Returns a list of problems with a phase table (empty = ok).
function BossPhases.validate(phases: { Phase }): { string }
	local problems: { string } = {}
	if #phases == 0 then
		table.insert(problems, "no phases")
	end
	local last = 1
	for i, phase in phases do
		if phase.Floor < 0 or phase.Floor >= 1 then
			table.insert(problems, phase.Id .. ": Floor must be in [0, 1)")
		end
		if phase.Floor >= last and i > 1 then
			table.insert(problems, phase.Id .. ": Floor must be below the previous phase's floor")
		end
		last = phase.Floor
		if phase.Speed <= 0 or phase.Idle <= 0 or phase.Damage < 0 or phase.PostureRegen < 0 then
			table.insert(problems, phase.Id .. ": multipliers out of range")
		end
		if phase.Poise and phase.Poise <= 0 then
			table.insert(problems, phase.Id .. ": Poise must be positive")
		end
		local maim = phase.Maim
		if maim and (maim ~= maim or maim <= 0 or maim > 1) then
			table.insert(problems, phase.Id .. ": Maim must be in (0, 1]")
		end
		local tolls = phase.Tolls
		if tolls then
			if tolls < 1 or tolls ~= math.floor(tolls) then
				table.insert(problems, phase.Id .. ": Tolls must be a whole number of at least 1")
			end
			if not phase.Exit then
				table.insert(problems, phase.Id .. ": Tolls needs an Exit for the last punch to open")
			end
		end
		if phase.Unbreakable and phase.GuardAfter then
			table.insert(problems, phase.Id .. ": an Unbreakable phase has no boss guard")
		end
	end
	return problems
end

function BossPhases.new(maxHealth: number, phases: { Phase }): BossPhases
	assert(maxHealth > 0, "BossPhases: maxHealth must be positive")
	assert(#phases > 0, "BossPhases: at least one phase")
	return setmetatable({ maxHealth = maxHealth, phases = phases, index = 1, gated = false }, BossPhases)
end

function BossPhases.Current(self: BossPhases): Phase
	return self.phases[self.index]
end

function BossPhases.Index(self: BossPhases): number
	return self.index
end

function BossPhases.IsLast(self: BossPhases): boolean
	return self.index >= #self.phases
end

-- True from the hit that reached the floor until Advance().
function BossPhases.IsGated(self: BossPhases): boolean
	return self.gated
end

-- Lowest health the boss can have in the current phase.
function BossPhases.FloorHealth(self: BossPhases): number
	local phase = self.phases[self.index]
	if phase.FloorHealth then
		return phase.FloorHealth
	end
	return self.maxHealth * phase.Floor
end

-- Highest health of a phase (where a retry from that phase restarts).
function BossPhases.CeilingHealth(self: BossPhases, index: number?): number
	local i = index or self.index
	if i <= 1 then
		return self.maxHealth
	end
	local previous = self.phases[i - 1]
	return math.max(previous.FloorHealth or 0, self.maxHealth * previous.Floor)
end

-- Apply damage. Returns the new health and whether this hit gated the phase
-- (true exactly once per phase). A phase with no Exit and a floor of 0 lets
-- the boss die normally.
function BossPhases.Damage(self: BossPhases, health: number, amount: number): (number, boolean)
	if amount ~= amount or amount <= 0 then
		return health, false
	end
	local phase = self.phases[self.index]
	local floor = self:FloorHealth()
	local after = health - amount
	if phase.Exit == nil and floor <= 0 then
		return math.max(0, after), false
	end
	if after > floor then
		return after, false
	end
	if self.gated then
		return floor, false
	end
	self.gated = true
	return floor, true
end

-- Let the fight carry on in the same phase after a failed exit (the player
-- was shaken off a finisher). The next hit to reach the floor gates again.
function BossPhases.Release(self: BossPhases)
	self.gated = false
end

-- Move to the next phase (after the scripted exit has played).
function BossPhases.Advance(self: BossPhases): Phase?
	if self.index >= #self.phases then
		self.gated = false
		return nil
	end
	self.index += 1
	self.gated = false
	return self.phases[self.index]
end

-- Jump straight to a phase (retry from a checkpoint).
function BossPhases.Reset(self: BossPhases, index: number?)
	self.index = math.clamp(index or 1, 1, #self.phases)
	self.gated = false
end

return BossPhases
