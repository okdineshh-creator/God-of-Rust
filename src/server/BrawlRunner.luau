--!strict
-- Runs one brawl on the server: steps the pure sequencer (shared/Combat/Brawl),
-- applies each beat's damage, stages the two bodies, fires animation hooks
-- for the boss and tells the client what to show. The client only sends
-- button presses; every verdict is decided here.
--
-- Events sent to the client (Combat remote):
--   BrawlBegin    { boss, script }
--   BrawlStage    { boss, script, stage }           lead-in of a beat
--   BrawlPrompt   { stage, at }                     prompt opened at server time `at`
--   BrawlProgress { f }                             mash meter fill, a few times a second
--   BrawlResult   { stage, verdict, impact, popup, anim, pos, damage, kill }
--   BrawlEnd      { result }

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnimHooks = require(Shared:WaitForChild("AnimHooks"))
local Config = require(Shared:WaitForChild("Config"))
local Combat = Shared:WaitForChild("Combat")
local Brawl = require(Combat:WaitForChild("Brawl"))
local ImpactFrames = require(Combat:WaitForChild("ImpactFrames"))
local BrawlPuppet = require(script.Parent:WaitForChild("BrawlPuppet"))
local Enemy = require(script.Parent:WaitForChild("Enemy"))

local Runner = {}
Runner.__index = Runner

export type Host = {
	send: (event: string, data: { [string]: any }?) -> (),
	slow: (id: string, scale: number?, duration: number?) -> (),
	damagePlayer: (amount: number) -> boolean, -- true when the player died
	setWeapon: (kind: "Rusty" | "Broken" | "None") -> (),
}

type Fields = {
	host: Host,
	enemy: Enemy.Enemy,
	script: Brawl.Script,
	session: Brawl.Session,
	puppet: BrawlPuppet.Puppet?,
	progressTimer: number,
	lastFraction: number,
	result: Brawl.EndResult?,
}

export type Runner = typeof(setmetatable({} :: Fields, Runner))

local B = Config.Brawl

local function bossHook(self: Runner, stage: Brawl.Stage, params: AnimHooks.Params)
	local enemy = self.enemy
	AnimHooks.fire(enemy.model, AnimHooks.brawl(enemy.def.Id, self.script.Id, stage.Id), params)
end

local function handle(self: Runner, events: { Brawl.Event })
	local host = self.host
	local puppet = self.puppet
	for _, event in events do
		local stage = event.stage
		if event.type == "Stage" and stage then
			if puppet then
				puppet:To(stage.Puppet)
			end
			bossHook(self, stage, { phase = "Intro", duration = stage.Intro })
			host.send("BrawlStage", { boss = self.enemy.def.Id, script = self.script.Id, stage = stage.Id })
		elseif event.type == "Prompt" and stage then
			if stage.TimeScale then
				host.slow("Brawl", stage.TimeScale, nil)
			end
			bossHook(self, stage, { phase = "Prompt", speed = stage.TimeScale or 1 })
			self.progressTimer = 0
			self.lastFraction = -1
			host.send("BrawlPrompt", { stage = stage.Id, at = workspace:GetServerTimeNow() })
		elseif event.type == "Result" and stage then
			local outcome = event.outcome
			if not outcome then
				continue
			end
			host.slow("Brawl", nil, nil)
			if outcome.BossDamage then
				self.enemy:ScriptDamage(outcome.BossDamage)
			end
			if puppet then
				puppet:To(outcome.Puppet)
			end
			if outcome.Weapon then
				host.setWeapon(outcome.Weapon)
			end
			bossHook(self, stage, { phase = "Result", verdict = event.verdict, anim = outcome.Anim })
			local preset = if outcome.Impact then ImpactFrames.get(outcome.Impact) else nil
			if preset and preset.SlowScale and preset.SlowTime then
				host.slow("Impact", preset.SlowScale, preset.SlowTime)
			end
			local pos: Vector3? = nil
			if puppet then
				pos = if preset and preset.Dust then puppet:GroundPoint() else puppet:ContactPoint()
			end
			host.send("BrawlResult", {
				stage = stage.Id,
				verdict = event.verdict,
				impact = outcome.Impact,
				popup = outcome.Popup,
				anim = outcome.Anim,
				pos = pos,
				damage = event.playerDamage,
				kill = outcome.Kill == true,
			})
			if outcome.Kill then
				self.enemy:Kill(puppet ~= nil)
			end
			local damage = event.playerDamage or 0
			if damage > 0 and host.damagePlayer(damage) then
				-- The player died inside the brawl: stop here. If the sequence
				-- had already ended in this same batch, its End event is still
				-- ahead in the list and is handled as usual.
				local aborted = Brawl.abort(self.session, "Lose")
				if #aborted > 0 then
					handle(self, aborted)
					return
				end
			end
		elseif event.type == "End" then
			self.result = event.result
			host.slow("Brawl", nil, nil)
			if puppet then
				puppet:End(self.enemy:IsAlive(), B.EndGap)
				self.enemy:Claim()
			end
			host.send("BrawlEnd", { result = event.result })
		end
	end
end

function Runner.new(enemy: Enemy.Enemy, brawlScript: Brawl.Script, playerRoot: BasePart, host: Host): Runner
	local puppet: BrawlPuppet.Puppet? = nil
	if B.Puppet then
		puppet = BrawlPuppet.new(playerRoot, enemy.root, enemy.hum)
	end
	local fields: Fields = {
		host = host,
		enemy = enemy,
		script = brawlScript,
		session = Brawl.new(brawlScript, B.PressGrace),
		puppet = puppet,
		progressTimer = 0,
		lastFraction = -1,
		result = nil,
	}
	local self = setmetatable(fields, Runner)
	if puppet then
		puppet:Begin()
	end
	host.send("BrawlBegin", { boss = enemy.def.Id, script = brawlScript.Id })
	handle(self, Brawl.start(self.session))
	return self
end

-- Advance by real seconds. Returns the result once the brawl has ended.
function Runner.Step(self: Runner, realDt: number): Brawl.EndResult?
	if self.result then
		return self.result
	end
	handle(self, Brawl.step(self.session, realDt))
	local session = self.session
	local fraction = Brawl.fraction(session)
	local puppet = self.puppet
	if puppet then
		puppet:Step(realDt, if session.meter then fraction else 0)
	end
	if session.phase == "Prompt" and session.meter then
		self.progressTimer -= realDt
		if self.progressTimer <= 0 and math.abs(fraction - self.lastFraction) > 0.005 then
			self.progressTimer = 1 / B.ProgressRate
			self.lastFraction = fraction
			self.host.send("BrawlProgress", { f = fraction })
		end
	end
	return self.result
end

-- A validated button press from the player. `ago` = seconds since it was made.
function Runner.Press(self: Runner, action: string, ago: number)
	if self.result then
		return
	end
	handle(self, Brawl.press(self.session, action, ago, B.PressTolerance))
end

-- Stop without a verdict from the script (the fight was reset, the player left).
function Runner.Abort(self: Runner, result: Brawl.EndResult)
	if self.result then
		return
	end
	handle(self, Brawl.abort(self.session, result))
end

function Runner.IsDone(self: Runner): boolean
	return self.result ~= nil
end

return Runner
