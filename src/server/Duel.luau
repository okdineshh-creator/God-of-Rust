--!strict
-- Server authority for the fight: player combat state, action validation,
-- boss hit resolution (deflect / block / dodge / damage), critical strikes,
-- healing, rage, hit stop, slow motion and retry. Single player per server.
-- The boss itself, its phases and the scripted events between them belong to
-- server/Encounter.
--
-- Deflect timing: the client stamps each guard press with
-- workspace:GetServerTimeNow() and its own verdict. The server clamps the
-- stamp to arrival time, then at impact (+ a short grace for late packets)
-- confirms it against the impact time with a small tolerance
-- (shared/Combat/Deflect).
--
-- Remote safety: one Action remote. Every call is rate limited per kind,
-- every field is type and range checked before use, and no number that
-- matters (damage, health, cooldowns, verdicts) ever comes from the client.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local Attacks = require(Shared:WaitForChild("EnemyAttacks"))
local Catalog = require(Shared:WaitForChild("Bosses"):WaitForChild("Catalog"))
local BossTypes = require(Shared:WaitForChild("Bosses"):WaitForChild("Types"))
local Combat = Shared:WaitForChild("Combat")
local Deflect = require(Combat:WaitForChild("Deflect"))
local Payload = require(Combat:WaitForChild("Payload"))
local Rage = require(Combat:WaitForChild("Rage"))
local RateLimiter = require(Combat:WaitForChild("RateLimiter"))
local TimeScale = require(Combat:WaitForChild("TimeScale"))
local Arena = require(script.Parent:WaitForChild("Arena"))
local Encounter = require(script.Parent:WaitForChild("Encounter"))
local Enemy = require(script.Parent:WaitForChild("Enemy"))
local Mannequin = require(script.Parent:WaitForChild("Mannequin"))

local P = Config.Player
local D = Config.Deflect
local PA = Config.PlayerAttacks

local Action, Combat_ = Net.get()

local Duel = {}
Duel.debug = false -- set true to print deflect confirmations

export type PlayerStateName = "Idle" | "Attack" | "Stunned" | "Heal" | "Dodge" | "Dead" | "Brawl" | "Cutscene"

type PlayerState = {
	started: boolean,
	player: Player,
	character: Model?,
	root: BasePart?,
	health: number,
	posture: number,
	heals: number,
	lastPostureHit: number,
	state: PlayerStateName,
	token: number,
	guarding: boolean, -- the guard is up right now
	guardHeld: boolean, -- the raw button, kept through stuns so the guard comes back
	guardPress: Deflect.Tap?,
	guardCommit: number, -- impact count at the last press that could deflect (one press per hit)
	whiffStacks: number,
	whiffUntil: number,
	dodgeStamp: number,
	dodgeReadyAt: number,
	attackToken: number,
	attackHitAt: number, -- os.clock when the current swing lands; a cancel after it is too late
	chain: number, -- light combo step of the last swing
	chainUntil: number, -- os.clock until which the next light continues the chain
	weapon: Encounter.Weapon,
	rage: Rage.Rage,
	rageShown: number,
	limiter: RateLimiter.RateLimiter,
	spawned: boolean,
}

type AttackSpec = { Windup: number, Duration: number, Damage: number, Posture: number, Range: number, Arc: number }

local ps: PlayerState? = nil
local encounter: Encounter.Encounter? = nil
local timeScale = TimeScale.new()
local hitStopUntil = 0
local wasStopped = false
local slowTelegraph = 0
local pendingImpact = -math.huge -- next blockable boss impact (server time)
local impactCount = 0 -- boss impacts so far; names "the hit that is coming"

local CHAIN_SLACK = 0.2 -- seconds of latency allowed on the light combo window
local POSTURE_STEP = 0.5 -- posture is replicated in steps this size while it drains
local ACTIONS = { Attack = true, Guard = true, Dodge = true }
local ATTACK_KINDS = { Light = true, Heavy = true }

local function now(): number
	return workspace:GetServerTimeNow()
end

local function boss(): Enemy.Enemy?
	local e = encounter
	return if e then e.enemy else nil
end

local function send(event: string, data: { [string]: any }?)
	if ps then
		Combat_:FireClient(ps.player, event, data or {})
	end
end

local function hitStop(duration: number)
	hitStopUntil = math.max(hitStopUntil, os.clock() + duration)
end

-- Slow motion on both sides: the server scales the boss, the client runs its
-- own copy from this event. A nil scale clears the request.
local function slow(id: string, scale: number?, duration: number?)
	if scale then
		timeScale:Set(id, scale, duration)
	else
		timeScale:Clear(id)
	end
	send("TimeScale", { id = id, scale = scale, duration = duration })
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
	c:SetAttribute("Weapon", s.weapon)
end

local function syncRage(s: PlayerState, force: boolean?)
	local c = s.character
	if not c then
		return
	end
	-- rounded down, so the meter never reads full before the rage can be let go
	local fraction = math.floor(s.rage:Fraction() * 100) / 100
	if force or fraction ~= s.rageShown then
		s.rageShown = fraction
		c:SetAttribute("Rage", fraction)
	end
	if force or c:GetAttribute("RageActive") ~= s.rage:IsActive() then
		c:SetAttribute("RageActive", s.rage:IsActive())
	end
	if force then
		c:SetAttribute("RageEnabled", s.rage.enabled)
	end
end

local function setState(s: PlayerState, state: PlayerStateName, duration: number?)
	s.state = state
	s.token += 1
	if s.character then
		s.character:SetAttribute("State", state)
	end
	if state == "Idle" and s.guardHeld and not s.guarding and s.weapon ~= "None" then
		-- The button was held through a stun, a swing or a dodge: guard again.
		s.guarding = true
		if not s.guardPress then
			s.guardPress = Deflect.heldTap()
		end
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

-- Held by a cutscene or a brawl: no free actions, no damage from the duel.
local function scripted(s: PlayerState): boolean
	return s.state == "Brawl" or s.state == "Cutscene"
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
	s.guarding = false
	s.guardHeld = false
	s.attackToken += 1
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

-- The player's attack table depends on what is in their hand.
local function attackSpec(s: PlayerState, heavy: boolean, step: number): AttackSpec?
	local book = if s.weapon == "Broken" then Config.BrokenSword elseif s.weapon == "Rusty" then PA else nil
	if not book then
		return nil -- disarmed
	end
	if heavy then
		return book.Heavy
	end
	return book.Light[math.clamp(step, 1, #book.Light)]
end

----------------------------------------------------------------------------
-- What the encounter may do to the player
----------------------------------------------------------------------------

local function setScripted(mode: Encounter.ScriptedMode?)
	local s = ps
	if not s then
		return
	end
	local root = s.root
	local character = s.character
	if mode then
		if s.state == "Dead" then
			return
		end
		s.guarding = false
		s.guardHeld = false
		s.guardPress = nil
		s.attackToken += 1
		setState(s, mode)
		if character then
			character:SetAttribute("Scripted", true)
		end
		if root then
			root.AssemblyLinearVelocity = Vector3.zero
			root.Anchored = true
		end
	else
		if character then
			character:SetAttribute("Scripted", false)
		end
		if root then
			root.Anchored = false
		end
		if scripted(s) then
			setState(s, "Idle")
		end
	end
end

local function setWeapon(kind: Encounter.Weapon)
	local s = ps
	if not s then
		return
	end
	local changed = s.weapon ~= kind
	s.weapon = kind
	local character = s.character
	if not character then
		return
	end
	character:SetAttribute("Weapon", kind)
	if changed then
		send("Weapon", { kind = kind })
	end
end

local function setRage(enabled: boolean)
	local s = ps
	if not s then
		return
	end
	s.rage:Enable(enabled)
	syncRage(s, true)
end

-- Damage from a scripted beat (brawl). True when it killed the player.
local function damagePlayer(amount: number): boolean
	local s = ps
	if not s or s.state == "Dead" or amount <= 0 then
		return false
	end
	s.health = math.max(0, s.health - amount)
	s.rage:Add("Hurt")
	sync(s)
	if s.health <= 0 then
		die(s)
		return true
	end
	return false
end

----------------------------------------------------------------------------
-- Boss hit resolution
----------------------------------------------------------------------------

local function resolveEnemyHit(attack: Attacks.Attack, hitIndex: number, impact: number, origin: CFrame, playerPos: Vector3)
	local s = ps
	local enemy = boss()
	if not s or not enemy or not alive(s) or scripted(s) or not enemy:IsAlive() or enemy:IsScripted() then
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
	local verdict = Deflect.judge(D, tap, s.guarding, impact, attack.Unblockable)
	if verdict == "Perfect" and tap then
		-- One press deflects one hit. Still held, it goes on blocking.
		tap.used = true
		tap.stamp = -math.huge
		if Duel.debug then
			print(("[Duel] perfect deflect %.3fs before impact (window %.2f)"):format(impact - tap.stamp, tap.window))
		end
		s.posture = math.min(P.MaxPosture - 1, s.posture + 4)
		s.rage:Add("Deflect")
		sync(s)
		enemy:AddPosture(hit.DeflectPosture * s.rage:PostureMult())
		local last = hitIndex == #attack.Hits
		if last and enemy:IsAlive() and not enemy:IsBroken() then
			enemy:Recoil()
		end
		hitStop(Config.Feel.HitStopDeflect)
		send("Deflect", { pos = contact, counter = last and enemy:IsCounterOpen() })
		return
	elseif verdict == "Block" and tap then
		tap.used = true
		s.rage:Add("Block")
		if addPlayerPosture(s, hit.BlockPosture) then
			send("GuardBreak", { pos = contact })
		else
			send("Block", { pos = contact })
		end
		return
	end

	-- Clean hit.
	local damage = hit.Damage * enemy:DamageScale()
	s.health = math.max(0, s.health - damage)
	s.guarding = false
	s.rage:Add("Hurt")
	sync(s)
	send("PlayerHit", { damage = damage, grab = attack.Unblockable, pos = contact })
	if s.health <= 0 then
		die(s)
	else
		setState(s, "Stunned", if attack.Unblockable then 0.9 else P.HitStun)
	end
end

----------------------------------------------------------------------------
-- Player actions
----------------------------------------------------------------------------

local function playerAttack(s: PlayerState, heavy: boolean, step: number)
	local spec = attackSpec(s, heavy, step)
	if not spec then
		return
	end
	s.guarding = false
	setState(s, "Attack", spec.Duration)
	s.attackToken += 1
	s.attackHitAt = os.clock() + spec.Windup
	local token = s.attackToken
	task.delay(spec.Windup, function()
		local enemy = boss()
		if s.attackToken ~= token or s.state ~= "Attack" or not alive(s) or not enemy or not enemy:IsAlive() then
			return
		end
		local root = s.root
		if not root then
			return
		end
		if enemy:IsScripted() or not inArc(root.CFrame, enemy.root.Position, spec.Range + 2.5, spec.Arc) then
			send("Whoosh", { heavy = heavy })
			return
		end
		local counter = enemy:IsCounterOpen()
		local mult = if counter then enemy.stats.CounterDamageMultiplier else 1
		local raging = s.rage:IsActive()
		local wasBroken = enemy:IsBroken()
		local pos = enemy.root.Position:Lerp(root.Position, 0.35) + Vector3.new(0, 1.5, 0)
		s.rage:Add("Hit")
		enemy:TakeHit(spec.Damage * mult * s.rage:DamageMult(), spec.Posture * mult * s.rage:PostureMult())
		if heavy or counter then
			hitStop(Config.Feel.HitStopHeavy)
		end
		if raging and (heavy or counter) then
			slow("RageHit", Config.Rage.HitSlowScale, Config.Rage.HitSlowTime)
		end
		send("EnemyHit", { heavy = heavy, counter = counter, rage = raging, pos = pos })
		if not wasBroken and enemy:IsBroken() then
			send("PostureBreak", {})
		end
	end)
end

type Fields = { [string]: unknown }

local loadEncounter: (bossId: string) -> ()

local Road = require(Shared:WaitForChild("Road"))
local Pass = require(script.Parent:WaitForChild("Pass"))
local road: string? = nil
local roadAt = 0
local loading = false
local approaching=false
local introduction: Encounter.Encounter? = nil
local arenaKind: string? = nil
local handlers: { [string]: (PlayerState, Fields) -> () } = {}

handlers.Attack = function(s, data)
	local kind = Payload.enum(data.kind, ATTACK_KINDS)
	if not kind or not canAct(s) then
		return
	end
	if kind == "Heavy" then
		s.chain = 0
		playerAttack(s, true, 1)
		return
	end
	-- The combo step is the server's: the client may only ask for the next
	-- one, and only inside the chain window.
	local asked = Payload.integer(data.step, 1, #PA.Light) or 1
	local allowed = if os.clock() <= s.chainUntil then s.chain + 1 else 1
	local step = math.min(asked, allowed)
	local spec = attackSpec(s, false, step)
	if not spec then
		return
	end
	s.chain = if step >= #PA.Light then 0 else step
	s.chainUntil = os.clock() + spec.Duration + PA.ChainWindow + CHAIN_SLACK
	playerAttack(s, false, step)
end

handlers.Guard = function(s, data)
	local down = Payload.boolean(data.down)
	if down == nil then
		return
	end
	if down then
		if scripted(s) or s.weapon == "None" then
			return
		end
		s.guardHeld = true
		if s.state == "Stunned" or s.state == "Heal" or s.state == "Dodge" then
			return -- the guard comes up when the state ends, if still held
		end
		if s.state == "Attack" and os.clock() < s.attackHitAt then
			s.attackToken += 1 -- a deflect cancels a swing that has not landed yet
			setState(s, "Idle")
		end
		local stamp = Deflect.clampStamp(data.t, now(), D.MaxClockSkew)
		local stacks = if os.clock() < s.whiffUntil then s.whiffStacks else 0
		local whiff = Deflect.isWhiff(D, stamp, pendingImpact)
		-- One press per incoming hit can be a perfect deflect, and none while
		-- the button is being hammered; the rest only block.
		local perfectable = Deflect.canPerfect(D, stacks, not whiff and s.guardCommit == impactCount)
		local tap: Deflect.Tap = { stamp = stamp, window = Deflect.window(D, stacks), used = not perfectable }
		s.guardPress = tap
		s.guarding = true
		if whiff then
			-- A tap with no blockable hit coming soon hits nothing: it shrinks
			-- the next window for a moment.
			s.whiffStacks = stacks + 1
			s.whiffUntil = os.clock() + D.WhiffDuration
		else
			s.guardCommit = impactCount
		end
	else
		s.guardHeld = false
		s.guarding = false
	end
end

handlers.Dodge = function(s, data)
	if (s.state == "Idle" or s.state == "Attack") and os.clock() >= s.dodgeReadyAt then
		s.dodgeStamp = Deflect.clampStamp(data.t, now(), D.MaxClockSkew)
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
	local enemy = boss()
	local root = s.root
	if not enemy or not root or not canAct(s) or s.weapon == "None" or not enemy:IsBroken() then
		return
	end
	if (root.Position - enemy.root.Position).Magnitude > PA.Crit.Range + 3 then
		return
	end
	setState(s, "Attack", PA.Crit.Duration)
	if enemy:Crit() then
		hitStop(Config.Feel.HitStopCrit)
		send("Crit", { pos = enemy.root.Position + Vector3.new(0, 2, 0) })
	end
end

-- Let the rage go (comeback phase, full meter).
handlers.Rage = function(s, _data)
	if not canAct(s) or not s.rage:Activate() then
		return
	end
	syncRage(s, true)
	slow("RageOn", 0.4, 0.35)
	send("RageOn", { duration = Config.Rage.ActiveTime })
end

-- A button press inside a brawl prompt.
handlers.Brawl = function(s, data)
	local e = encounter
	local action = Payload.enum(data.a, ACTIONS)
	if not e or not action or s.state ~= "Brawl" then
		return
	end
	local arrival = now()
	local stamp = Deflect.clampStamp(data.t, arrival, D.MaxClockSkew)
	e:Press(action, arrival - stamp)
end

handlers.Retry = function(s, _data)
	if road=="End" then
		loadEncounter(Config.Encounter.First)
		return
	end
	local enemy = boss()
	if scripted(s) or (s.state ~= "Dead" and enemy and enemy:IsAlive()) then
		return -- nothing to retry, or the finisher is still playing
	end
	-- Dead: back to the phase reached. Won: the whole fight again.
	Duel.resetFighters(s.state == "Dead")
end

-- The gate leads into a quiet stretch of road. No enemy exists while
-- resting, and a delayed combat input cannot start the next encounter.
local function arrive(s:PlayerState, stage:string, entry:boolean?)
	local root = s.root
	if not root then return end
	road,roadAt = stage,os.clock()
	local spot = Road.beats[stage].point
	if entry then
		setScripted(nil)
		s.guarding,s.guardHeld,s.guardPress = false,false,nil
		s.attackToken += 1
		setWeapon("None")
		setRage(false)
		setState(s,"Idle")
		local at = if stage=="Camp" then Road.spawn elseif stage=="Find" then Road.camp elseif stage=="Return" then Road.shrine else Road.boatman
		local pos = if stage=="Roam" then Vector3.new(at.x-4,3.7,at.z+5) else Vector3.new(at.x,3.7,at.z+2)
		root.AssemblyAngularVelocity,root.AssemblyLinearVelocity=Vector3.zero,Vector3.zero
		root.CFrame = CFrame.lookAt(pos,Vector3.new(spot.x,pos.Y,spot.z))
	elseif stage=="Rest" or stage=="Toll" or stage=="HandOver" then
		setScripted("Cutscene")
		local h = s.character and s.character:FindFirstChildOfClass("Humanoid")
		local y = if h then h.HipHeight+root.Size.Y*.5 else 3.5
		local seat = Vector3.new(spot.x,y,spot.z-.28)
		local goal = if stage=="Rest" then CFrame.new(seat) else
			CFrame.lookAt(Vector3.new(spot.x-2.46,y,spot.z+3.35),Vector3.new(spot.x,y,spot.z))
		game:GetService("TweenService"):Create(root,TweenInfo.new(.5,Enum.EasingStyle.Sine,Enum.EasingDirection.InOut),{CFrame=goal}):Play()
		if stage=="Rest" then
			s.health,s.posture,s.heals = P.MaxHealth,0,P.HealUses
			sync(s)
		end
	elseif stage=="Find" or stage=="Gate" then
		setScripted(nil)
	end
	send("Travel",{stage=stage,entry=entry==true})
end

local function enterPass(s:PlayerState,returning:boolean?)
	if loading or road or not s.root then return end
	loading=true
	local ok,scene=pcall(Pass)
	loading=false
	if not ok then
		warn("[Duel] Could not prepare the crossing",scene)
		return
	end
	if ps~=s or not s.root then
		scene:Destroy()
		return
	end
	local old=encounter
	encounter=nil
	if old then old:Destroy() end
	timeScale:ClearAll()
	hitStopUntil,pendingImpact = 0,-math.huge
	local current=workspace:FindFirstChild("Arena")
	if current then current:Destroy() end
	arenaKind="Road"
	Arena.setupLighting("Clearing")
	local lighting=game:GetService("Lighting")
	lighting.ClockTime,lighting.Brightness,lighting.ExposureCompensation=16.55,2.75,-.18
	if returning then
		lighting.ClockTime,lighting.Brightness,lighting.ExposureCompensation=17.81,2.45,-.09
		lighting.OutdoorAmbient=Color3.fromRGB(110,112,134)
	end
	scene.Parent=workspace
	arrive(s,if returning then "Return" else "Camp",true)
end

handlers.Travel=function(s,data)
	local stage,root=road,s.root
	if not stage or not root or not alive(s) or loading then return end
    if stage=="End" and data.stage=="Roam" then
        arrive(s,"Roam",true)
        return
    end
	local pos=root.Position
	if pos.Y < -2 or pos.Y > 10 then return end
	local destination=Road.advance(stage,data.stage,pos.X,pos.Z,os.clock()-roadAt)
	if destination=="Vane" then
		loadEncounter(destination)
		local arriving=encounter
		if arriving and arriving.def.Id=="Vane" and data.film~=false and ps==s then
			introduction=arriving
			setScripted("Cutscene")
			send("Arrival",{start=now()})
			task.delay(7.25,function()
				if introduction==arriving and encounter==arriving and ps==s then
					introduction=nil
					setScripted(nil)
					send("ArrivalEnd",{})
				end
			end)
		end
	elseif destination=="End" then
        setScripted("Cutscene")
        road="End"
		send("ChapterEnd",{})
	elseif destination then
		arrive(s,destination)
	end
end

local function resumePass(s:PlayerState)
	if road=="End" then
		setScripted("Cutscene")
		send("ChapterEnd",{})
		return
	end
	if road=="HandOver" or road=="Close" or road=="Home" or road=="Return" then
		arrive(s,"Return",true)
		return
	end
	local checkpoint=if road=="Roam" then "Roam" elseif road=="Camp" then "Camp" elseif road=="Gate" then "Gate" else "Find"
	arrive(s,checkpoint,true)
end

handlers.Continue = function(s, _data)
	local e = encounter
	if not e or s.state == "Dead" or scripted(s) or e.enemy:IsAlive() then
		return
	end
	local nextId = e.def.Next
	if e.def.Id=="Grell" and nextId=="Vane" then
		enterPass(s)
	elseif e.def.Id=="Vane" then
		enterPass(s,true)
	elseif nextId then
		loadEncounter(nextId)
	end
end

----------------------------------------------------------------------------
-- Setup
----------------------------------------------------------------------------

local function newState(player: Player): PlayerState
	return {
		started = false,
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
		guardHeld = false,
		guardPress = nil,
		guardCommit = -1,
		whiffStacks = 0,
		whiffUntil = 0,
		dodgeStamp = -math.huge,
		dodgeReadyAt = 0,
		attackToken = 0,
		attackHitAt = 0,
		chain = 0,
		chainUntil = 0,
		weapon = "Rusty",
		rage = Rage.new(Config.Rage),
		rageShown = -1,
		limiter = RateLimiter.new(Config.Remote.Limits, Config.Remote.Default),
		spawned = false,
	}
end

local function describeEncounter(): { [string]: any }
	local e = encounter
	if not e then
		return {}
	end
	return { boss = e.def.Id, phase = e.enemy:Phase().Id, name = e.def.Name, title = e.def.Title, next = e.def.Next, arena = e.def.Arena }
end

-- The menu and prologue are local. The server owns the start of combat.
handlers.Begin = function(s, _data)
	local root = s.root
	if s.started or not root or not root.Parent or not encounter then return end
	s.started = true
    approaching=encounter.def.Id=="Grell"
	root.Anchored = false
	s.player:SetAttribute("GOR_Started", true)
	sync(s)
	syncRage(s, true)
	if approaching then send("Approach",{}) else send("Encounter", describeEncounter()) end
end

-- Grell waits indefinitely. Only proximity on the server can start his challenge.
local function approach(s:PlayerState,e:Encounter.Encounter)
    local root=s.root
    if not root or not root.Parent then return end
    local p,b=root.Position,e.enemy.root.Position
    if not Road.guardNear(p.X,p.Y,p.Z,b.X,b.Z) then return end
    approaching=false
    introduction=e
    setScripted("Cutscene")
    local target=Vector3.new(b.X,p.Y,b.Z)
    if (target-p).Magnitude>.1 then
        game:GetService("TweenService"):Create(root,TweenInfo.new(.44,Enum.EasingStyle.Sine),{CFrame=CFrame.lookAt(p,target)}):Play()
    end
    send("Arrival",{start=now(),gate=true,player=p,boss=b})
    task.delay(7.25,function()
        if introduction==e and encounter==e and ps==s then
            introduction=nil
            setScripted(nil)
            send("ArrivalEnd",{gate=true})
            send("Encounter",describeEncounter())
        end
    end)
end

local function onCharacter(s: PlayerState, character: Model)
	s.character = character
	s.root = nil -- not in the fight until the body is dressed (the boss waits)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	local hum = character:WaitForChild("Humanoid", 10)
	if not root or not root:IsA("BasePart") or not hum or not hum:IsA("Humanoid") then
		return
	end
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.WalkSpeed = P.WalkSpeed
	local regen = character:FindFirstChild("Health")
	if regen then
		regen:Destroy() -- the duel owns health
	end
	-- Avatar loading swaps body parts (and their welds), so attach after it.
	local t0 = os.clock()
	-- CharacterAdded can fire before the rig enters Workspace, including in
	-- places with appearance loading disabled. Wait for the actual model.
	while not character:IsDescendantOf(workspace) and os.clock()-t0 < 10 do
		if s.character ~= character or ps ~= s then return end
		task.wait()
	end
	while game:GetService("StarterPlayer").LoadCharacterAppearance and not s.player:HasAppearanceLoaded() and os.clock() - t0 < 16 do
		task.wait(0.1)
	end
	if s.character ~= character or ps ~= s then
		return
	end
	-- The client binds the complete render rig after this collision rig is scaled.
	if not character.Parent then
		return
	end
	local dressed, problem = pcall(Mannequin.fit, character, Mannequin.Crone.height)
	if not dressed then
		warn("[Duel] could not dress the character: " .. tostring(problem))
		return
	end
	if not s.started then
		root.Anchored = true
		character:PivotTo(Arena.PlayerSpawn)
	end
	character:SetAttribute("Dressed", true)
	character:SetAttribute("Scripted", false)
	s.root = root
	s.health, s.posture, s.heals = P.MaxHealth, 0, P.HealUses
	setState(s, "Idle")
	sync(s)
	syncRage(s, true)
	if road then
		resumePass(s)
		return
	end
	if s.started and not approaching then send("Encounter", describeEncounter()) end
	if s.spawned then
		-- A new body in the middle of a fight (fell out of the world, reset):
		-- whatever was running held the old one, so restart the phase.
		Duel.resetFighters(true)
	end
	s.spawned = true
end

-- Both fighters back to their marks. `fromCheckpoint` restarts at the phase
-- the player reached (a death); otherwise the fight starts over.
function Duel.resetFighters(fromCheckpoint: boolean?)
    approaching=false
	introduction=nil
	timeScale:ClearAll()
	send("TimeScale", { clear = true })
	hitStopUntil = 0
	pendingImpact = -math.huge
	local e = encounter
	if e then
		e:Reset(fromCheckpoint == true)
	end
	local s = ps
	if s then
		s.health, s.posture, s.heals = P.MaxHealth, 0, P.HealUses
		s.guarding, s.guardHeld, s.guardPress = false, false, nil
		s.whiffStacks, s.whiffUntil = 0, 0
		s.chain, s.chainUntil = 0, 0
		s.dodgeReadyAt,s.dodgeStamp=0,-math.huge
		s.attackToken += 1
		setState(s, "Idle")
		sync(s)
		syncRage(s, true)
		if s.character then
			s.character:PivotTo(Arena.PlayerSpawn)
			if s.root then
				s.root.AssemblyLinearVelocity=Vector3.zero
				s.root.AssemblyAngularVelocity=Vector3.zero
			end
		end
	end
	send("Reset", describeEncounter())
	if e and s then
		e:ResumePhase()
	end
end

local newEncounter: (def: BossTypes.Definition) -> Encounter.Encounter

-- Build the arena for a fight, unless that one is already standing.
local function setArena(kind: "Cave" | "Clearing")
	if arenaKind ~= kind then
		arenaKind = kind
		Arena.setupLighting(kind)
		Arena.build(kind)
	end
end

-- Tear down the current fight and stand up another boss.
loadEncounter = function(bossId: string)
	local def = Catalog.get(bossId)
	if not def then
		warn("[Duel] unknown boss " .. bossId)
		return
	end
	if loading then
		return
	end
	loading = true
	-- Building the boss yields and can fail (it asks the engine for a rig),
	-- so the new fight is stood up before the old one is torn down.
	local made: Encounter.Encounter? = nil
	for attempt = 1, 3 do
		local ok, result = pcall(newEncounter, def)
		if ok then
			made = result
			break
		end
		warn(("[Duel] could not build %s (try %d): %s"):format(bossId, attempt, tostring(result)))
		task.wait(1)
	end
	if not made then
		loading=false
		return -- the old fight stays; Continue can be pressed again
	end
	local old = encounter
	road=nil
	encounter = made
	if old then
		old:Destroy()
	end
	setArena(def.Arena)
	loading=false
	Duel.resetFighters(false)
	send("Encounter", describeEncounter())
end

function Duel.loadEncounter(bossId: string)
	loadEncounter(bossId)
end

newEncounter = function(def: BossTypes.Definition): Encounter.Encounter
	return Encounter.new(def, {
		send = send,
		slow = slow,
		damagePlayer = damagePlayer,
		playerRoot = function(): BasePart?
			local s = ps
			if s and alive(s) then
				return s.root
			end
			return nil
		end,
		playerCharacter = function(): Model?
			return if ps then ps.character else nil
		end,
		setScripted = setScripted,
		setWeapon = setWeapon,
		setRage = setRage,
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
			impactCount += 1
			local s = ps
			local root = s and s.root
			if not root then
				return
			end
			task.delay(D.ResolveGrace, resolveEnemyHit, attack, hitIndex, impact, origin, root.Position)
		end,
		onBroken = function()
			send("EnemyBroken", {})
		end,
		onDied = function()
			hitStop(Config.Feel.HitStopCrit)
			send("Victory", describeEncounter())
		end,
	})
end

local function adopt(player: Player)
	if ps then
		return -- single player per server; anyone else only watches
	end
	local s = newState(player)
	ps = s
	player:SetAttribute("GOR_Started", false)
	player.CharacterAdded:Connect(function(c)
		onCharacter(s, c)
	end)
	if player.Character then
		task.spawn(onCharacter, s, player.Character)
	end
end

function Duel.start()
	-- Ground to stand on first; the boss arrives a moment later (building
	-- him yields), with every connection already live.
	local first = Catalog.get(Config.Encounter.First)
	if first then
		setArena(first.Arena)
	end

	Players.PlayerAdded:Connect(adopt)
	for _, player in Players:GetPlayers() do
		adopt(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		local s = ps
		if s and s.player == player then
			ps = nil
			if road then loadEncounter(Config.Encounter.First) else Duel.resetFighters(false) end
			-- anyone who was watching takes the fight over
			for _, other in Players:GetPlayers() do
				if other ~= player then
					adopt(other)
					break
				end
			end
		end
	end)

	Action.OnServerEvent:Connect(function(player: Player, kind: unknown, data: unknown)
		local s = ps
		if not s or s.player ~= player or typeof(kind) ~= "string" then
			return
		end
		local name = kind :: string
		if loading or introduction then return end
		local handler = handlers[name]
		local fields = Payload.fields(data)
		if not handler or not fields then
			return
		end
		if not s.limiter:Allow(name, os.clock()) then
			return
		end
		if road then
			if name=="Travel" or (name=="Retry" and road=="End") then handler(s,fields) end
		elseif not s.started then
			if name == "Begin" then handler(s, fields) end
		elseif not approaching and (s.state ~= "Dead" or name == "Retry") then
			handler(s, fields)
		end
	end)

	RunService.Heartbeat:Connect(function(dt)
		local owner=ps
		if not owner or not owner.started or introduction or loading then return end
		if approaching and encounter then
            approach(owner,encounter)
            return
        end
        if road then
            local r=owner.root
			if r and r.Parent and not Road.inBounds(r.Position.X,r.Position.Y,r.Position.Z) then resumePass(owner) end
			return
		end
		local scale = timeScale:Step(dt)
		local stopped = os.clock() < hitStopUntil
		local e = encounter
		if e then
			local enemy = e.enemy
			enemy:Step(if stopped then 0 else dt * scale, scale)
			-- Keep the client's deflect clock true through hit stop and slow motion.
			if wasStopped and not stopped then
				enemy:Retelegraph(scale)
			elseif scale < 0.999 then
				slowTelegraph -= dt
				if slowTelegraph <= 0 then
					slowTelegraph = 0.1
					enemy:Retelegraph(scale)
				end
			elseif slowTelegraph ~= 0 then
				slowTelegraph = 0
				enemy:Retelegraph(1)
			end
			e:Step(dt)
		end
		wasStopped = stopped

		local s = ps
		if s and s.state ~= "Dead" then
			if s.posture > 0 and os.clock() - s.lastPostureHit > P.PostureRegenDelay then
				local rate = P.PostureRegen * (if s.guarding then 1.5 else 1)
				s.posture = math.max(0, s.posture - rate * dt)
				local c = s.character
				if c then
					-- replicate in steps, not every frame
					local shown = math.ceil(s.posture / POSTURE_STEP) * POSTURE_STEP
					if c:GetAttribute("Posture") ~= shown then
						c:SetAttribute("Posture", shown)
					end
				end
			end
			if not scripted(s) then
				s.rage:Step(dt)
			end
			syncRage(s)
		end
	end)

	Duel.loadEncounter(Config.Encounter.First)
end

-- Test hooks for Studio playtests (server context only).
function Duel.getState(): PlayerState?
	return ps
end

function Duel.getEncounter(): Encounter.Encounter?
	return encounter
end

-- Studio-only debug hook so playtests can reach the running fight:
-- ServerStorage.DuelDebug:Invoke(op, arg)
--   "snapshot"            just return the state table
--   "kill"                kill the player
--   "hurtEnemy"           hit the boss for 250 damage / 120 posture
--   "force", attackId     the boss's next attack
--   "forceGrab"           the boss's next attack is the grab
--   "gate"                drop the boss to the current phase floor (starts its scripted exit)
--   "encounter", bossId   load "Grell" or "Vane"
--   "rage"                turn the rage meter on and fill it
--   "weapon", kind        "Rusty" | "Broken" | "None"
if RunService:IsStudio() then
	local debugHook = Instance.new("BindableFunction")
	debugHook.Name = "DuelDebug"
	debugHook.OnInvoke = function(op: unknown, arg: unknown)
		local s = ps
		local e = encounter
		local enemy = boss()
		if op == "kill" and s then
			die(s)
		elseif op == "hurtEnemy" and enemy then
			enemy:TakeHit(250, 120)
		elseif op == "forceGrab" and enemy then
			enemy.forceNext = "Grab"
		elseif op == "force" and enemy and typeof(arg) == "string" then
			enemy.forceNext = arg
		elseif op == "gate" and e then
			e:ForceGate()
		elseif op == "road" and s and s.started then
			enterPass(s,arg=="Return")
		elseif op == "encounter" and typeof(arg) == "string" then
			Duel.loadEncounter(arg)
		elseif op == "rage" and s then
			s.rage:Enable(true)
			for _ = 1, 20 do
				s.rage:Add("Deflect")
			end
			syncRage(s, true)
		elseif op == "weapon" and (arg == "Rusty" or arg == "Broken" or arg == "None") then
			setWeapon(arg)
		end
		s, e, enemy = ps, encounter, boss()
		return {
			started = s and s.started,
            approaching=approaching,
            introducing=introduction~=nil,
			road = road,
			boss = e and e.def.Id,
			phase = enemy and enemy:Phase().Id,
			scripted = e and e:IsScripted(),
			playerHealth = s and s.health,
			playerPosture = s and s.posture,
			heals = s and s.heals,
			playerState = s and s.state,
			weapon = s and s.weapon,
			rage = s and s.rage:Fraction(),
			rageActive = s and s.rage:IsActive(),
			enemyHealth = enemy and enemy.health,
			enemyPosture = enemy and enemy.posture,
			enemyState = enemy and enemy.state,
			timeScale = timeScale:Get(),
			whiffStacks = s and (if os.clock() < s.whiffUntil then s.whiffStacks else 0),
			dropped = s and s.limiter:Dropped(),
		}
	end
	debugHook.Parent = ServerStorage
end

return Duel
