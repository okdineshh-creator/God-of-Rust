--!strict
-- Server authority for the duel: player combat state, action validation,
-- enemy hit resolution (deflect / block / dodge / damage), critical strikes,
-- healing, hit stop and retry. Single player per server.
--
-- Deflect timing: the client stamps each guard press with
-- workspace:GetServerTimeNow() and its own verdict. The server clamps the
-- stamp to arrival time, then at impact (+ a short grace for late packets)
-- confirms it against the impact time with a small tolerance.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local Attacks = require(Shared:WaitForChild("EnemyAttacks"))
local Arena = require(script.Parent:WaitForChild("Arena"))
local Enemy = require(script.Parent:WaitForChild("Enemy"))
local Mannequin = require(script.Parent:WaitForChild("Mannequin"))

local P = Config.Player
local D = Config.Deflect
local PA = Config.PlayerAttacks

local Action, Combat = Net.get()

local Duel = {}
Duel.debug = false -- set true to print deflect confirmations

type Tap = { stamp: number, window: number, used: boolean }
type PlayerState = {
	player: Player,
	character: Model?,
	root: BasePart?,
	health: number,
	posture: number,
	heals: number,
	lastPostureHit: number,
	state: string,
	token: number,
	guarding: boolean,
	guardPress: Tap?,
	guardRelease: number,
	whiffStacks: number,
	whiffUntil: number,
	dodgeStamp: number,
	dodgeReadyAt: number,
	attackToken: number,
}

local ps: PlayerState? = nil
local enemy: any = nil
local hitStopUntil = 0
local wasStopped = false
local pendingImpact = -math.huge -- next blockable enemy impact (server time)

local function now(): number
	return workspace:GetServerTimeNow()
end

local function send(event: string, data: { [string]: any }?)
	if ps then
		Combat:FireClient(ps.player, event, data or {})
	end
end

local function hitStop(duration: number)
	hitStopUntil = math.max(hitStopUntil, os.clock() + duration)
end

local function sync(s: PlayerState)
	local c = s.character
	if not c then
		return
	end
	c:SetAttribute("Health", s.health)
	c:SetAttribute("MaxHealth", P.MaxHealth)
	c:SetAttribute("Posture", s.posture)
	c:SetAttribute("MaxPosture", P.MaxPosture)
	c:SetAttribute("Heals", s.heals)
	c:SetAttribute("State", s.state)
end

local function setState(s: PlayerState, state: string, duration: number?)
	s.state = state
	s.token += 1
	if s.character then
		s.character:SetAttribute("State", state)
	end
	if duration then
		local token = s.token
		task.delay(duration, function()
			if s.token == token and s.state == state then
				setState(s, "Idle")
			end
		end)
	end
end

local function alive(s: PlayerState): boolean
	return s.state ~= "Dead" and s.root ~= nil and s.root.Parent ~= nil
end

local function canAct(s: PlayerState): boolean
	return s.state == "Idle"
end

-- Clamp a client timestamp so it can only move a press slightly into the past.
local function stampFrom(t: any): number
	local arrival = now()
	if typeof(t) ~= "number" or t ~= t then
		return arrival
	end
	return math.clamp(t, arrival - D.MaxClockSkew, arrival)
end

local function inArc(origin: CFrame, pos: Vector3, range: number, arcDeg: number): boolean
	local d = pos - origin.Position
	d = Vector3.new(d.X, 0, d.Z)
	if d.Magnitude > range then
		return false
	end
	if d.Magnitude < 2.5 then
		return true
	end
	local look = Vector3.new(origin.LookVector.X, 0, origin.LookVector.Z).Unit
	return math.deg(math.acos(math.clamp(look:Dot(d.Unit), -1, 1))) <= arcDeg / 2
end

local function die(s: PlayerState)
	s.health = 0
	setState(s, "Dead")
	sync(s)
	send("Dead")
end

local function addPlayerPosture(s: PlayerState, amount: number): boolean
	s.lastPostureHit = os.clock()
	s.posture = math.min(P.MaxPosture, s.posture + amount)
	if s.posture >= P.MaxPosture then
		s.posture = P.MaxPosture * 0.4
		s.guarding = false
		setState(s, "Stunned", P.GuardBreakStun)
		sync(s)
		return true
	end
	sync(s)
	return false
end

----------------------------------------------------------------------------
-- Enemy hit resolution
----------------------------------------------------------------------------

local function resolveEnemyHit(attack: Attacks.Attack, hitIndex: number, impact: number, origin: CFrame, playerPos: Vector3)
	local s = ps
	if not s or not alive(s) or not enemy:IsAlive() then
		return
	end
	local hit = attack.Hits[hitIndex]
	local contact = playerPos + Vector3.new(0, 1, 0) + (origin.Position - playerPos) * Vector3.new(1, 0, 1) * 0.15

	if not inArc(origin, playerPos, hit.Range + 1.5, hit.Arc) then
		send("Miss", { id = attack.Id })
		return
	end
	if impact >= s.dodgeStamp and impact <= s.dodgeStamp + P.DodgeIFrames + D.ServerTolerance then
		send("Dodged", { id = attack.Id })
		return
	end

	local tap = s.guardPress
	if not attack.Unblockable and tap then
		local perfect = tap.stamp >= impact - tap.window - D.ServerTolerance and tap.stamp <= impact + D.ServerTolerance
		local held = s.guarding and tap.stamp <= impact + D.ServerTolerance
		local early = tap.stamp >= impact - D.EarlyBlockWindow and tap.stamp < impact
		if perfect then
			tap.used = true
			s.guardPress = nil -- one press deflects one hit
			if Duel.debug then
				print(("[Duel] perfect deflect %.3fs before impact (window %.2f)"):format(impact - tap.stamp, tap.window))
			end
			s.posture = math.min(P.MaxPosture - 1, s.posture + 4)
			sync(s)
			enemy:AddPosture(hit.DeflectPosture)
			local last = hitIndex == #attack.Hits
			if last and enemy:IsAlive() and not enemy:IsBroken() then
				enemy:Recoil()
			end
			hitStop(Config.Feel.HitStopDeflect)
			send("Deflect", { pos = contact, counter = last and enemy:IsCounterOpen() })
			return
		elseif held or early then
			tap.used = true
			if addPlayerPosture(s, hit.BlockPosture) then
				send("GuardBreak", { pos = contact })
			else
				send("Block", { pos = contact })
			end
			return
		end
	end

	-- Clean hit.
	s.health = math.max(0, s.health - hit.Damage)
	s.guarding = false
	sync(s)
	send("PlayerHit", { damage = hit.Damage, grab = attack.Unblockable, pos = contact })
	if s.health <= 0 then
		die(s)
	else
		setState(s, "Stunned", if attack.Unblockable then 0.9 else P.HitStun)
	end
end

----------------------------------------------------------------------------
-- Player actions
----------------------------------------------------------------------------

local function playerAttack(s: PlayerState, data: any)
	local spec
	local heavy = data.kind == "Heavy"
	if heavy then
		spec = PA.Heavy
	else
		local step = math.clamp(math.floor(tonumber(data.step) or 1), 1, #PA.Light)
		spec = PA.Light[step]
	end
	s.guarding = false
	setState(s, "Attack", spec.Duration)
	s.attackToken += 1
	local token = s.attackToken
	task.delay(spec.Windup, function()
		if s.attackToken ~= token or s.state ~= "Attack" or not alive(s) or not enemy:IsAlive() then
			return
		end
		local root = s.root :: BasePart
		if not inArc(root.CFrame, enemy.root.Position, spec.Range + 2.5, spec.Arc) then
			send("Whoosh", { heavy = heavy })
			return
		end
		local counter = enemy:IsCounterOpen()
		local mult = if counter then Config.Enemy.CounterDamageMultiplier else 1
		local wasBroken = enemy:IsBroken()
		enemy:TakeHit(spec.Damage * mult, spec.Posture * mult)
		if heavy or counter then
			hitStop(Config.Feel.HitStopHeavy)
		end
		local pos = enemy.root.Position:Lerp(root.Position, 0.35) + Vector3.new(0, 1.5, 0)
		send("EnemyHit", { heavy = heavy, counter = counter, pos = pos })
		if not wasBroken and enemy:IsBroken() then
			send("PostureBreak", {})
		end
	end)
end

local handlers: { [string]: (PlayerState, any) -> () } = {}

handlers.Attack = function(s, data)
	if canAct(s) then
		playerAttack(s, data)
	end
end

handlers.Guard = function(s, data)
	if data.down then
		if s.state == "Stunned" or s.state == "Heal" or s.state == "Dodge" then
			return
		end
		if s.state == "Attack" then
			s.attackToken += 1 -- deflect cancels the swing
			setState(s, "Idle")
		end
		local stamp = stampFrom(data.t)
		local stacks = if os.clock() < s.whiffUntil then s.whiffStacks else 0
		local tap: Tap = { stamp = stamp, window = Net.deflectWindow(Config, stacks), used = false }
		s.guardPress = tap
		s.guarding = true
		if Duel.debug and data.claim then
			print("[Duel] client claims", data.claim)
		end
		-- A tap with no blockable hit coming soon hits nothing: it shrinks
		-- the next window for a moment (stops deflect spamming).
		local lead = pendingImpact - stamp
		if lead < -D.ServerTolerance or lead > D.EarlyBlockWindow then
			s.whiffStacks = stacks + 1
			s.whiffUntil = os.clock() + D.WhiffDuration
		end
	else
		s.guarding = false
		s.guardRelease = now()
	end
end

handlers.Dodge = function(s, data)
	if (s.state == "Idle" or s.state == "Attack") and os.clock() >= s.dodgeReadyAt then
		s.dodgeStamp = stampFrom(data.t)
		s.dodgeReadyAt = os.clock() + P.DodgeCooldown
		s.guarding = false
		s.attackToken += 1 -- dodge cancels a pending swing
		setState(s, "Dodge", P.DodgeTime)
	end
end

handlers.Heal = function(s, _data)
	if canAct(s) and s.heals > 0 and s.health < P.MaxHealth then
		s.heals -= 1
		s.guarding = false
		sync(s)
		setState(s, "Heal")
		local token = s.token
		task.delay(P.HealTime, function()
			if s.token == token and s.state == "Heal" then
				s.health = math.min(P.MaxHealth, s.health + P.HealAmount)
				setState(s, "Idle")
				sync(s)
				send("Healed", {})
			end
		end)
	end
end

handlers.Crit = function(s, _data)
	if not canAct(s) or not enemy:IsBroken() then
		return
	end
	local root = s.root :: BasePart
	if (root.Position - enemy.root.Position).Magnitude > PA.Crit.Range + 3 then
		return
	end
	setState(s, "Attack", PA.Crit.Duration)
	if enemy:Crit() then
		hitStop(Config.Feel.HitStopCrit)
		send("Crit", { pos = enemy.root.Position + Vector3.new(0, 2, 0) })
	end
end

handlers.Retry = function(s, _data)
	if s.state ~= "Dead" and enemy:IsAlive() then
		return
	end
	Duel.resetFighters()
end

----------------------------------------------------------------------------
-- Setup
----------------------------------------------------------------------------

local function newState(player: Player): PlayerState
	return {
		player = player,
		character = nil,
		root = nil,
		health = P.MaxHealth,
		posture = 0,
		heals = P.HealUses,
		lastPostureHit = 0,
		state = "Idle",
		token = 0,
		guarding = false,
		guardPress = nil,
		guardRelease = 0,
		whiffStacks = 0,
		whiffUntil = 0,
		dodgeStamp = -math.huge,
		dodgeReadyAt = 0,
		attackToken = 0,
	}
end

local function onCharacter(s: PlayerState, character: Model)
	s.character = character
	s.root = character:WaitForChild("HumanoidRootPart") :: BasePart
	local hum = character:WaitForChild("Humanoid") :: Humanoid
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.WalkSpeed = P.WalkSpeed
	local regen = character:FindFirstChild("Health")
	if regen then
		regen:Destroy() -- the duel owns health
	end
	-- Avatar loading swaps body parts (and their welds), so attach after it.
	local t0 = os.clock()
	while not s.player:HasAppearanceLoaded() and os.clock() - t0 < 6 do
		task.wait(0.1)
	end
	if s.character ~= character then
		return
	end
	-- Crone's body: realistic-proportion mannequin, no Roblox avatar.
	Mannequin.dress(character, Mannequin.Crone)
	local hand = character:WaitForChild("RightHand", 5) :: BasePart?
	if hand then
		Arena.attachSword(hand, "Rusty")
	end
	character:SetAttribute("Dressed", true)
	s.health, s.posture, s.heals = P.MaxHealth, 0, P.HealUses
	setState(s, "Idle")
	sync(s)
end

function Duel.resetFighters()
	local s = ps
	if s then
		s.health, s.posture, s.heals = P.MaxHealth, 0, P.HealUses
		s.guarding, s.guardPress = false, nil
		s.whiffStacks, s.whiffUntil = 0, 0
		s.attackToken += 1
		setState(s, "Idle")
		sync(s)
		if s.character then
			s.character:PivotTo(Arena.PlayerSpawn)
		end
	end
	enemy:Reset()
	send("Reset", {})
end

function Duel.start()
	Arena.setupLighting()
	Arena.build()

	enemy = Enemy.new({
		getTarget = function()
			local s = ps
			if s and alive(s) then
				return s.root
			end
			return nil
		end,
		onTelegraph = function(attack, hitIndex, impact)
			pendingImpact = if attack.Unblockable then -math.huge else impact
			send("Telegraph", {
				id = attack.Id,
				label = attack.Label,
				hit = hitIndex,
				impact = impact,
				unblockable = attack.Unblockable,
			})
		end,
		onImpact = function(attack, hitIndex, impact, origin)
			local s = ps
			if not s or not s.root then
				return
			end
			local playerPos = s.root.Position
			task.delay(D.ResolveGrace, resolveEnemyHit, attack, hitIndex, impact, origin, playerPos)
		end,
		onBroken = function()
			send("EnemyBroken", {})
		end,
		onDied = function()
			hitStop(Config.Feel.HitStopCrit)
			send("Victory", {})
		end,
	})
	Duel.enemy = enemy

	Players.PlayerAdded:Connect(function(player)
		if ps then
			return -- single player per server
		end
		local s = newState(player)
		ps = s
		player.CharacterAdded:Connect(function(c)
			onCharacter(s, c)
		end)
		if player.Character then
			task.spawn(onCharacter, s, player.Character)
		end
	end)
	for _, player in Players:GetPlayers() do
		if not ps then
			local s = newState(player)
			ps = s
			player.CharacterAdded:Connect(function(c)
				onCharacter(s, c)
			end)
			if player.Character then
				task.spawn(onCharacter, s, player.Character)
			end
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		if ps and ps.player == player then
			ps = nil
		end
	end)

	Action.OnServerEvent:Connect(function(player, kind, data)
		local s = ps
		if not s or s.player ~= player or typeof(kind) ~= "string" or typeof(data) ~= "table" then
			return
		end
		local handler = handlers[kind]
		if handler and (s.state ~= "Dead" or kind == "Retry") then
			handler(s, data)
		end
	end)

	RunService.Heartbeat:Connect(function(dt)
		local stopped = os.clock() < hitStopUntil
		enemy:Step(if stopped then 0 else dt)
		if wasStopped and not stopped then
			enemy:Retelegraph()
		end
		wasStopped = stopped

		local s = ps
		if s and s.state ~= "Dead" and s.posture > 0 and os.clock() - s.lastPostureHit > P.PostureRegenDelay then
			local rate = P.PostureRegen * (if s.guarding then 1.5 else 1)
			s.posture = math.max(0, s.posture - rate * dt)
			if s.character then
				s.character:SetAttribute("Posture", s.posture)
			end
		end
	end)
end

-- Test hooks for Studio playtests (server context only).
function Duel.getState(): PlayerState?
	return ps
end

-- Studio-only debug hook so MCP playtests can reach the running duel:
-- ServerStorage.DuelDebug:Invoke("snapshot" | "kill" | "hurtEnemy").
if RunService:IsStudio() then
	local hook = Instance.new("BindableFunction")
	hook.Name = "DuelDebug"
	hook.OnInvoke = function(op: string)
		local s = ps
		if op == "kill" and s then
			die(s)
		elseif op == "hurtEnemy" and enemy then
			enemy:TakeHit(250, 120)
		elseif op == "forceGrab" and enemy then
			enemy.forceNext = "Grab"
		end
		return {
			playerHealth = s and s.health,
			playerPosture = s and s.posture,
			heals = s and s.heals,
			playerState = s and s.state,
			enemyHealth = enemy and enemy.health,
			enemyPosture = enemy and enemy.posture,
			enemyState = enemy and enemy.state,
			whiffStacks = s and (if os.clock() < s.whiffUntil then s.whiffStacks else 0),
		}
	end
	hook.Parent = game:GetService("ServerStorage")
end

return Duel
