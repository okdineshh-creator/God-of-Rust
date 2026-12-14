--!strict
-- One boss fight from first blow to last: owns the boss, walks it through its
-- phases and runs the scripted events between them (Grell's hand cut, Vane
-- breaking the sword, the finishers). The duel (server/Duel) owns the player
-- and passes in a host table for everything the encounter needs done to them.
--
-- Flow when the boss's health reaches a phase floor (Enemy calls onPhaseGate):
--   1. the phase's Exit event runs: cutscene, then brawl, then its changes
--      (weapon, rage),
--   2. a brawl that ends "Break" heals the boss a little and the phase goes on,
--   3. otherwise the boss advances; the new phase's Enter event runs the same
--      way (Grell's rage brawl), then the duel resumes.
-- A brawl whose finisher kills the boss ends the fight through onDied.
--
-- Events sent to the client (Combat remote):
--   Cutscene     { id, duration, boss }   both fighters held; play the cutscene
--   CutsceneBeat { impact, pos }          stand-in impact while no cutscene exists
--   CutsceneEnd  { id }
--   Phase        { index, id, callout }   a new phase began

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnimHooks = require(Shared:WaitForChild("AnimHooks"))
local Attacks = require(Shared:WaitForChild("EnemyAttacks"))
local Tactics = require(Shared:WaitForChild("Bosses"):WaitForChild("Tactics"))
local Config = require(Shared:WaitForChild("Config"))
local BossTypes = require(Shared:WaitForChild("Bosses"):WaitForChild("Types"))
local Combat = Shared:WaitForChild("Combat")
local BossPhases = require(Combat:WaitForChild("BossPhases"))
local Brawl = require(Combat:WaitForChild("Brawl"))
local Motion = require(Combat.BrawlMotion)
local Puppet = require(script.Parent.BrawlPuppet)
local BrawlRunner = require(script.Parent:WaitForChild("BrawlRunner"))
local Enemy = require(script.Parent:WaitForChild("Enemy"))

local Encounter = {}
Encounter.__index = Encounter

export type Weapon = "Rusty" | "Broken" | "None" | "Toll" -- Toll: Vane's own sword, taken up in LastToll (v08)
export type ScriptedMode = "Brawl" | "Cutscene"

export type Host = {
	send: (event: string, data: { [string]: any }?) -> (),
	slow: (id: string, scale: number?, duration: number?) -> (),
	damagePlayer: (amount: number) -> boolean, -- true when the player died
	playerRoot: () -> BasePart?, -- nil when dead or missing
	playerCharacter: () -> Model?,
	setScripted: (mode: ScriptedMode?) -> (), -- hold or release the player
	setWeapon: (kind: Weapon) -> (),
	setRage: (enabled: boolean) -> (),
	-- the duel's own reactions to the boss
	onTelegraph: (attack: Attacks.Attack, hitIndex: number, impact: number) -> (),
	onImpact: (attack: Attacks.Attack, hitIndex: number, impact: number, origin: CFrame) -> (),
	onBroken: () -> (),
	onDied: () -> (),
	beforeChoose: (() -> ())?, -- the boss is about to pick an attack (lessons force one here)
	context: (() -> Tactics.Context)?, -- what the boss can see of the player
	onReelEnd: (() -> ())?, -- a toll reel ran its course (v08)
	onPhaseBegin: ((phase: BossPhases.Phase) -> ())?, -- a phase began: advanced to, or reset to (v08)
}

type Run = {
	event: BossTypes.Event,
	kind: "Exit" | "Enter",
	step: "Cutscene" | "Brawl",
	timer: number,
	duration: number,
	beatDone: boolean,
	runner: BrawlRunner.Runner?,
	cut: Puppet.Puppet?,
}

type Fields = {
	def: BossTypes.Definition,
	host: Host,
	enemy: Enemy.Enemy,
	run: Run?,
	checkpoint: number, -- phase index a retry restarts from
}

export type Encounter = typeof(setmetatable({} :: Fields, Encounter))

local E = Config.Encounter
local function releaseCut(self: Encounter, run: Run)
	if run.cut then
		run.cut:End(self.enemy:IsAlive())
		self.enemy:Claim()
		run.cut = nil
	end
end

local finish: (self: Encounter, result: Brawl.EndResult?) -> ()

local function startBrawl(self: Encounter, run: Run): boolean
	local id = run.event.Brawl
	local brawlScript = if id then self.def.Brawls[id] else nil
	local root = self.host.playerRoot()
	if not brawlScript or not root then
		return false
	end
	run.step = "Brawl"
	self.host.setScripted("Brawl")
	local runnerHost: BrawlRunner.Host = {
		send = self.host.send,
		slow = self.host.slow,
		damagePlayer = self.host.damagePlayer,
		setWeapon = self.host.setWeapon,
	}
	run.runner = BrawlRunner.new(self.enemy, brawlScript, root, runnerHost)
	return true
end

-- Start an event. The boss is already Scripted.
local function begin(self: Encounter, event: BossTypes.Event, kind: "Exit" | "Enter")
	local run: Run = {
		event = event,
		kind = kind,
		step = "Cutscene",
		timer = 0,
		duration = 0,
		beatDone = false,
		runner = nil,
		cut = nil,
	}
	self.run = run
	local cutscene = event.Cutscene
	if cutscene then
		local duration = event.CutsceneTime or 3
		run.timer = duration
		run.duration = duration
		self.host.setScripted("Cutscene")
		local character = self.host.playerCharacter()
		local played = AnimHooks.fire(self.enemy.model, cutscene, { phase = "Cutscene", duration = duration, other = character })
		local root = self.host.playerRoot()
		if not played and root and Config.Brawl.Puppet then
			local cut = Puppet.new(root,self.enemy.root,self.enemy.hum)
			cut:Begin()
			run.cut = cut
		end
		run.beatDone = played
		self.host.send("Cutscene", { id = cutscene, duration = duration, boss = self.def.Id, fallback = not played })
		return
	end
	if not startBrawl(self, run) then
		finish(self, nil)
	end
end

local function release(self: Encounter, idle: number)
	self.host.setScripted(nil)
	self.enemy:ExitScripted(idle)
end

-- An event ended. `result` is the brawl's result, nil when it had no brawl.
finish = function(self: Encounter, result: Brawl.EndResult?)
	local run = self.run
	if not run then
		return
	end
	self.run = nil
	releaseCut(self,run)
	local event = run.event
	local host = self.host
	local enemy = self.enemy

	if result == "Lose" then
		host.setScripted(nil)
		return -- the boss waits in Scripted for retry
	end
	if result == "Break" then
		enemy:Recover(event.BreakHeal or 0.1)
		release(self, Config.Brawl.ResumeIdle)
		return
	end

	if event.SetWeapon then
		host.setWeapon(event.SetWeapon)
	end
	if event.Rage ~= nil then
		host.setRage(event.Rage)
	end
	if not enemy:IsAlive() then
		host.setScripted(nil)
		return
	end

	if run.kind == "Exit" then
		local nextPhase = enemy:AdvancePhase()
		if nextPhase then
			self.checkpoint = enemy:PhaseIndex()
			host.send("Phase", { index = enemy:PhaseIndex(), id = nextPhase.Id, callout = event.Callout })
			local enter = self.def.Enter[nextPhase.Id]
			if enter then
				begin(self, enter, "Enter")
				return
			end
		end
	end
	release(self, E.PhaseIdle)
end

function Encounter.new(def: BossTypes.Definition, host: Host): Encounter
	local self: Encounter
	local enemy = Enemy.new(def, {
		getTarget = host.playerRoot,
		onTelegraph = host.onTelegraph,
		onImpact = host.onImpact,
		onBroken = host.onBroken,
		onDied = host.onDied,
		beforeChoose = host.beforeChoose,
		context = host.context,
		onReelEnd = host.onReelEnd,
		onPhaseBegin = host.onPhaseBegin,
		onPhaseGate = function(phase: BossPhases.Phase)
			local exit = if phase.Exit then def.Exit[phase.Exit] else nil
			if exit then
				begin(self, exit, "Exit")
			else
				-- a floor with nothing scripted behind it: carry on
				self.enemy.phases:Release()
				self.enemy:ExitScripted(0.5)
			end
		end,
	})
	local fields: Fields = { def = def, host = host, enemy = enemy, run = nil, checkpoint = 1 }
	self = setmetatable(fields, Encounter)
	return self
end

-- Advance by real seconds (scripted events ignore hit stop and slow motion).
function Encounter.Step(self: Encounter, realDt: number)
	local run = self.run
	if not run then
		return
	end
	if not self.host.playerRoot() or not self.enemy.root.Parent then
		if run.runner then run.runner:Abort("Lose") end
		if run.step == "Cutscene" then self.host.send("CutsceneEnd", {}) end
		finish(self,"Lose")
		return
	end
	if run.step == "Cutscene" then
		run.timer -= realDt
		if run.cut then run.cut:Cut(1-run.timer/run.duration) end
		if not run.beatDone and run.timer <= run.duration * (1 - Motion.cutAt) then
			-- Disarm at the crossing of the two arms.
			run.beatDone = true
			local root = self.host.playerRoot()
			self.host.send("CutsceneBeat", { impact = "Hurt", pos = if root then root.Position + Vector3.new(0, 1, 0) else nil })
			if run.event.SetWeapon then
				self.host.setWeapon(run.event.SetWeapon)
			end
		end
		if run.timer <= 0 then
			self.host.send("CutsceneEnd", { id = run.event.Cutscene, chain = self.def.Id == "Grell" })
			if not startBrawl(self, run) then
				finish(self, nil)
			end
		end
	else
		local runner = run.runner
		local result: Brawl.EndResult? = if runner then runner:Step(realDt) else "Break"
		if result then
			finish(self, result)
		end
	end
end

-- A validated brawl button press from the player.
function Encounter.Press(self: Encounter, action: string, ago: number)
	local run = self.run
	local runner = run and run.runner
	if runner then
		runner:Press(action, ago)
	end
end

-- True while a cutscene or brawl is running.
function Encounter.IsScripted(self: Encounter): boolean
	return self.run ~= nil
end

-- What the player carries into a phase: the changes of every event before it.
function Encounter.LoadoutAt(self: Encounter, phaseIndex: number): (Weapon, boolean)
	local weapon: Weapon = "Rusty"
	local rage = false
	local events: { BossTypes.Event } = {}
	for i = 1, math.min(phaseIndex, #self.def.Phases) - 1 do
		local phase = self.def.Phases[i]
		local exit = if phase.Exit then self.def.Exit[phase.Exit] else nil
		if exit then
			table.insert(events, exit)
		end
		local enter = self.def.Enter[self.def.Phases[i + 1].Id]
		if enter then
			table.insert(events, enter)
		end
	end
	for _, event in events do
		local set: ("Rusty" | "Broken" | "None")? = event.SetWeapon
		if set then
			weapon = set
		end
		if event.Rage ~= nil then
			rage = event.Rage
		end
	end
	return weapon, rage
end

-- Put the fight back at the start of phase `index` with the loadout the
-- player would carry into it. No exit event runs.
local function resetTo(self: Encounter, index: number)
	local run = self.run
	if run then
		self.run = nil
		releaseCut(self,run)
		if run.runner then
			run.runner:Abort("Break")
		end
	end
	self.checkpoint = index
	self.enemy:Reset(index)
	local weapon: Weapon, rage: boolean = self:LoadoutAt(index)
	self.host.setScripted(nil)
	self.host.setWeapon(weapon)
	self.host.setRage(rage)
end

-- Put the fight back at the start of a phase: the checkpoint when
-- `fromCheckpoint`, otherwise the very beginning.
function Encounter.Reset(self: Encounter, fromCheckpoint: boolean)
	resetTo(self, if fromCheckpoint and E.RetryFromPhase then self.checkpoint else 1)
end

-- Debug: start over at phase `index` (its entry setup runs, no exit event
-- before it does). ResumePhase afterwards plays its Enter event, if any.
-- Returns the phase index used.
function Encounter.JumpToPhase(self: Encounter, index: number): number
	local i = math.clamp(math.floor(index), 1, #self.def.Phases)
	resetTo(self, i)
	return i
end

-- After Reset and after the player is back at the spawn: replay the current
-- phase's Enter event, if it has one (Grell's rage brawl restarts).
function Encounter.ResumePhase(self: Encounter)
	if self.run or not self.enemy:IsAlive() then
		return
	end
	local enter = self.def.Enter[self.enemy:Phase().Id]
	if enter and self.host.playerRoot() then
		self.enemy:EnterScripted()
		-- An Enter event never replays its cutscene on a retry.
		local replay: BossTypes.Event = table.clone(enter)
		replay.Cutscene = nil
		begin(self, replay, "Enter")
	end
end

-- Debug: knock the boss down to the current phase floor (past any toll segments).
function Encounter.ForceGate(self: Encounter)
	self.enemy:ForceGate()
end

function Encounter.Destroy(self: Encounter)
	local run = self.run
	self.run = nil
	if run then releaseCut(self,run) end
	if run and run.runner then
		run.runner:Abort("Break")
	end
	self.host.setScripted(nil)
	self.enemy:Destroy()
end

return Encounter
