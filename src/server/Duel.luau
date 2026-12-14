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
-- (shared/Combat/Deflect). A perfect press close to impact is precise; how
-- long the boss is rocked comes from his poise (shared/Combat/Stagger).
--
-- Posture: a Shatter attack that connects locks the player's posture full
-- (the shattered state); the guard does nothing until it drains.
--
-- Lessons (shared/Combat/Lessons): the server forces a lesson's attack, slows
-- the fight before it lands and judges the press; the client only shows them.
--
-- Second wind (v08, shared/Combat/SecondWind): a duel hit that would kill the
-- player while the rage meter is full puts them Down; Rise within the window
-- brings them back once per attempt.
--
-- The thrown sword (v08, shared/Combat/Toll): in a phase with Tolls the server
-- owns workspace.TollRelic (State Flying / Ground / Held / Lodged). Take picks
-- it up; with it in hand every attack press is the great slash; a slash that
-- connects makes him reel, and an attack press in reach while he reels is the
-- punch that breaks a health segment.
--
-- v09: a retry after a death starts the fight over (Config.Retry); Vane's
-- arrival film plays again and any arrival film can be skipped (SkipIntro).
-- The rise belongs to the boss's last phase. A dodge stamped just before the
-- impact is a perfect evade (shared/Combat/Evade). The two bodies never
-- collide (server/Bodies). Every blow the player starts is announced with the
-- server time it is judged at (Swing).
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
local Evade = require(Combat:WaitForChild("Evade"))
local Lessons = require(Combat:WaitForChild("Lessons"))
local Payload = require(Combat:WaitForChild("Payload"))
local Rage = require(Combat:WaitForChild("Rage"))
local RateLimiter = require(Combat:WaitForChild("RateLimiter"))
local SecondWind = require(Combat:WaitForChild("SecondWind"))
local Toll = require(Combat:WaitForChild("Toll"))
local Stagger = require(Combat:WaitForChild("Stagger"))
local BossGuard = require(Combat:WaitForChild("BossGuard"))
local TimeScale = require(Combat:WaitForChild("TimeScale"))
local Tactics = require(Shared:WaitForChild("Bosses"):WaitForChild("Tactics"))
local Arena = require(script.Parent:WaitForChild("Arena"))
local Bodies = require(script.Parent:WaitForChild("Bodies"))
local Encounter = require(script.Parent:WaitForChild("Encounter"))
local Enemy = require(script.Parent:WaitForChild("Enemy"))
local Mannequin = require(script.Parent:WaitForChild("Mannequin"))

local P = Config.Player
local D = Config.Deflect
local PA = Config.PlayerAttacks
local PO = Config.Posture
local L = Config.Lessons
local SW = Config.SecondWind
local TC = Config.Toll
local EV = Config.Evade

local Action, Combat_ = Net.get()

local Duel = {}
Duel.debug = false -- set true to print deflect confirmations

export type PlayerStateName = "Idle" | "Attack" | "Stunned" | "Heal" | "Dodge" | "Dead" | "Down" | "Brawl" | "Cutscene"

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
	postureLocked: boolean, -- shattered: posture held full, the guard does nothing
	lockDelay: number, -- fight seconds before the locked posture starts to drain
	guardUptime: number, -- 0..1, decayed share of the last few seconds the guard was up
	lessons: Lessons.Book, -- per play session; survives retries
	secondWindUsed: boolean, -- risen once this attempt (a retry, a rest or a new encounter gives it back)
	invulnerableUntil: number, -- os.clock until which no boss hit lands (just risen)
}

-- The lesson whose attack is coming (one at a time).
type ActiveLesson = {
	def: Lessons.Lesson,
	attack: Attacks.Attack,
	slowing: boolean, -- the lesson slow is running
	assisted: boolean, -- the asked-for press came during the slow
	impacted: boolean, -- the hit has landed; waiting for resolution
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
local tactics: Tactics.Context = { guard = 0, healing = false, respite = false } -- what the boss can see
local postureBackAt = -math.huge -- when the shattered posture last recovered
local bossGuard = BossGuard.new() -- the string of blows the boss is counting
local lesson: ActiveLesson? = nil
local armedLesson: Lessons.Lesson? = nil -- forced on the attack being chosen

-- The thrown sword (workspace.TollRelic) and the reel it causes.
type RelicState = "Flying" | "Ground" | "Held" | "Lodged"
local relic: Part? = nil
local relicState: RelicState? = nil
local relicToken = 0 -- bumped on every throw and clear; a landing only counts for its own throw
local relicLast: Vector3? = nil -- where it last came down (the next throw lands clear of it)
local reelPunch: "None" | "Pressed" | "Landed" = "None" -- the one punch of the current reel
local tollDirty = false -- a phase began; the relic is refreshed once the fighters are placed
local takingToken: number? = nil -- the player's state token while pulling the sword out
local RELIC_Y = 0.6 -- the relic marker rests on the arena floor

local CHAIN_SLACK = 0.2 -- seconds of latency allowed on the light combo window
local POSTURE_STEP = 0.5 -- posture is replicated in steps this size while it drains
local GUARD_MEMORY = 1.5 -- seconds; time constant of the guard uptime the boss reads (about the last 4 s)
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

-- The player's blow was accepted (v09): it is judged `windup` seconds from
-- now. The client drives the strike frame from `impact` (the Telegraph clock).
-- `kind`: "Light" | "Heavy" | "TollSlash" | "Punch" | "Crit".
local function swing(kind: string, windup: number)
	send("Swing", { kind = kind, impact = now() + windup })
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
	c:SetAttribute("PostureLocked", s.postureLocked)
	-- The rise belongs to the boss's last phase (v09): the HUD mark follows this.
	local enemy = boss()
	c:SetAttribute("SecondWind", not s.secondWindUsed and enemy ~= nil and enemy.phases:IsLast())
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
	if state == "Idle" and s.guardHeld and not s.guarding and s.weapon ~= "None" and not s.postureLocked then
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

-- Up and in the fight: not dead and not down (the boss has no target while Down).
local function alive(s: PlayerState): boolean
	return s.state ~= "Dead" and s.state ~= "Down" and s.root ~= nil and s.root.Parent ~= nil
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

----------------------------------------------------------------------------
-- The shattered posture
----------------------------------------------------------------------------

local function showPosture(s: PlayerState)
	local c = s.character
	if c then
		-- replicate in steps, not every frame
		local shown = math.ceil(s.posture / POSTURE_STEP) * POSTURE_STEP
		if c:GetAttribute("Posture") ~= shown then
			c:SetAttribute("Posture", shown)
		end
	end
end

-- A Shatter attack connected: posture full and locked.
local function shatter(s: PlayerState, from: Vector3, push: number, pos: Vector3)
	s.postureLocked = true
	s.lockDelay = PO.ShatterDelay
	s.posture = P.MaxPosture
	s.lastPostureHit = os.clock()
	s.guarding = false
	s.guardPress = nil
	sync(s)
	send("Shatter", { pos = pos, from = from, push = push })
end

-- The lock ends. `quiet` for a reset, a death or a new body: no event.
local function unlockPosture(s: PlayerState, quiet: boolean?)
	if not s.postureLocked then
		return
	end
	s.postureLocked = false
	s.lockDelay = 0
	s.posture = 0
	postureBackAt = os.clock()
	if s.state == "Idle" and s.guardHeld and not s.guarding and s.weapon ~= "None" then
		-- held through the lock: the guard comes back up
		s.guarding = true
		s.guardPress = Deflect.heldTap()
	end
	sync(s)
	if not quiet then
		send("PostureRecovered", {})
	end
end

-- A blow the player landed shortens the lock.
local function relievePosture(s: PlayerState, amount: number)
	if not s.postureLocked then
		return
	end
	s.posture = math.max(0, s.posture - amount)
	if s.posture <= 0 then
		unlockPosture(s)
	else
		showPosture(s)
	end
end

local function die(s: PlayerState)
	unlockPosture(s, true)
	s.health = 0
	s.guarding = false
	s.guardHeld = false
	s.attackToken += 1
	setState(s, "Dead")
	sync(s)
	send("Dead")
end

-- A killing hit with the second wind ready: Down, not dead. Rise within the
-- window, or it is a normal death.
local function goDown(s: PlayerState)
	unlockPosture(s, true)
	s.health = 0
	s.guarding = false
	s.guardHeld = false
	s.guardPress = nil
	s.attackToken += 1
	s.secondWindUsed = true
	pendingImpact = -math.huge
	setState(s, "Down")
	sync(s)
	send("Downed", { window = SW.Window })
	local token = s.token
	task.delay(SW.Window, function()
		if ps == s and s.token == token and s.state == "Down" then
			die(s)
		end
	end)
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
	if s.weapon == "Toll" then
		-- Vane's own sword: every press is the great slash.
		local slash = TC.Slash
		return { Windup = slash.Windup, Duration = slash.Duration, Damage = slash.Damage, Posture = 0, Range = slash.Range, Arc = slash.Arc }
	end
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
		if s.state == "Dead" or s.state == "Down" then
			return
		end
		unlockPosture(s) -- a cutscene or brawl ends the shattered state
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

----------------------------------------------------------------------------
-- The thrown sword (workspace.TollRelic)
----------------------------------------------------------------------------

local function relicAttr(state: RelicState)
	relicState = state
	local part = relic
	if part then
		part:SetAttribute("State", state)
	end
end

-- The relic is gone: the phase or the encounter ended, or a reset.
local function clearToll()
	relicToken += 1
	local part = relic
	relic, relicState, relicLast = nil, nil, nil
	reelPunch = "None"
	takingToken = nil
	if part then
		part:Destroy()
	end
end

local function makeRelic(at: Vector3): Part
	local part = Instance.new("Part")
	part.Name = "TollRelic"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(1, 1, 1)
	part.Position = Vector3.new(at.X, RELIC_Y, at.Z)
	part:SetAttribute("State", "Held")
	part:SetAttribute("From", part.Position)
	part:SetAttribute("FlightTime", TC.FlightTime)
	part.Parent = workspace
	relic = part
	relicState = "Held"
	return part
end

-- The sword flies from `from` and comes down at (x, z) after FlightTime.
local function throwRelic(from: Vector3, x: number, z: number)
	local part = relic
	if not part then
		return
	end
	relicToken += 1
	local token = relicToken
	local spot = Vector3.new(x, RELIC_Y, z)
	relicLast = spot
	part.Position = spot
	part:SetAttribute("From", from)
	part:SetAttribute("FlightTime", TC.FlightTime)
	relicAttr("Flying")
	task.delay(TC.FlightTime, function()
		if relic == part and relicToken == token and relicState == "Flying" then
			relicAttr("Ground")
		end
	end)
end

-- He hurls the sword away: ThrowDistance from him, inside the arena, clear
-- of the player and of where it lay last.
local function hurlRelic()
	local enemy = boss()
	if not enemy or not relic then
		return
	end
	local from = enemy.root.Position
	local s = ps
	local player = if s and s.root then s.root.Position else Arena.PlayerSpawn.Position
	local last = relicLast
	local x, z = Toll.landing(
		from.X, from.Z, player.X, player.Z,
		if last then last.X else nil, if last then last.Z else nil,
		TC.ThrowDistance, TC.ArenaRadius, TC.PlayerClear, TC.SpotClear, math.random()
	)
	throwRelic(from + Vector3.new(0, 4, 0), x, z)
end

-- A toll phase begins (first time, retry or debug jump): a fresh relic, hurled.
local function beginToll()
	clearToll()
	local enemy = boss()
	if not enemy then
		return
	end
	makeRelic(enemy.root.Position)
	hurlRelic()
end

local function refreshToll()
	tollDirty = false
	local enemy = boss()
	if enemy and enemy:IsAlive() and enemy:Phase().Tolls and not enemy.phases:IsGated() then
		beginToll()
	else
		clearToll()
	end
end

-- A phase began. Deferred, so a reset has placed both fighters first.
local function markToll()
	if tollDirty then
		return
	end
	tollDirty = true
	task.defer(function()
		if tollDirty then
			refreshToll()
		end
	end)
end

-- A clean hit knocked the sword out of the player's hands.
local function dropToll(s: PlayerState)
	setWeapon("Broken")
	local root = s.root
	if relic and root then
		local p = root.Position
		local x, z = Toll.landing(p.X, p.Z, p.X, p.Z, nil, nil, TC.DropDistance, TC.ArenaRadius, 0, 0, math.random())
		throwRelic(p + Vector3.new(0, 3, 0), x, z)
	end
	send("TollLost", { why = "Hit" })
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
	if not s or s.state == "Dead" or s.state == "Down" or amount <= 0 then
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
-- Lessons
----------------------------------------------------------------------------

local function lessonEvent(def: Lessons.Lesson, state: "Show" | "Done" | "Missed")
	send("Lesson", { id = def.Id, state = state, action = def.Action, slow = def.Slow })
end

local function endLessonSlow(active: ActiveLesson)
	if active.slowing then
		active.slowing = false
		slow("Lesson", nil)
	end
end

-- The lesson hit was resolved (or never will be: "Void").
local function settleLesson(active: ActiveLesson, result: Lessons.Result)
	if lesson == active then
		lesson = nil
	end
	endLessonSlow(active)
	local s = ps
	if not s then
		return
	end
	local enemy = boss()
	local state = Lessons.settle(s.lessons, active.def, result, L.Tries, if enemy then enemy:PhaseAttacks() else 0)
	lessonEvent(active.def, state)
end

-- Drop whatever lesson is armed or running without counting a try.
local function cancelLesson()
	armedLesson = nil
	local active = lesson
	if active then
		settleLesson(active, "Void")
	end
end

-- The boss is about to pick an attack: force the lesson that is due. Never
-- inside a cutscene, a brawl or any scripted state.
local function beforeChoose()
	armedLesson = nil
	local s, e = ps, encounter
	local enemy = boss()
	if not L.Enabled or not s or not e or not enemy or lesson then
		return
	end
	if scripted(s) or s.state == "Dead" or e:IsScripted() or enemy:IsScripted() or enemy.forceNext then
		return -- a debug or scripted force wins
	end
	local due = Lessons.due(s.lessons, e.def.Id, enemy:Phase().Id, enemy:PhaseAttacks())
	if due and Attacks.ById[due.Attack] then
		enemy.forceNext = due.Attack
		armedLesson = due
	end
end

----------------------------------------------------------------------------
-- Boss hit resolution
----------------------------------------------------------------------------

local function resolveHit(
	attack: Attacks.Attack,
	hitIndex: number,
	impact: number,
	origin: CFrame,
	playerPos: Vector3,
	active: ActiveLesson?
): Lessons.Result
	local s = ps
	local enemy = boss()
	-- Not alive covers Down: a downed player cannot be hit again.
	if not s or not enemy or not alive(s) or scripted(s) or not enemy:IsAlive() or enemy:IsScripted() then
		return "Void"
	end
	if os.clock() < s.invulnerableUntil then
		-- Just risen, or pulling his sword out of the ground: the blow goes by.
		send("Miss", { id = attack.Id })
		return "Void"
	end
	local hit = attack.Hits[hitIndex]
	local contact = playerPos + Vector3.new(0, 1, 0) + (origin.Position - playerPos) * Vector3.new(1, 0, 1) * 0.15
	-- The press a lesson asked for, made during its slow.
	local assist = if active and active.assisted then active.def.Action else nil

	if assist == "Dodge" then
		send("Dodged", { id = attack.Id })
		return "Dodged"
	end
	if not inArc(origin, playerPos, hit.Range + Config.Hit.BodyRadius, hit.Arc) then
		send("Miss", { id = attack.Id })
		return "Away"
	end
	local dodged, perfect = Evade.judge(s.dodgeStamp, impact, P.DodgeIFrames, D.ServerTolerance, EV.PerfectWindow)
	if dodged then
		if perfect then
			-- A perfect evade (v09): a short slow and a little rage, nothing else.
			-- No slow on a lesson hit: the lesson owns the time scale.
			local running = lesson
			if not active and not (running and running.slowing) then
				slow("Perfect", EV.Slow.Scale, EV.Slow.Duration)
			end
			s.rage:Gain(EV.Rage)
			syncRage(s)
			send("Dodged", { id = attack.Id, perfect = true })
		else
			send("Dodged", { id = attack.Id })
		end
		return "Dodged"
	end

	-- Shattered, the guard does nothing; a Shatter attack goes through any guard.
	local locked = s.postureLocked
	local tap = if locked then nil else s.guardPress
	local verdict, precise = Deflect.judge(D, tap, s.guarding and not locked, impact, attack.Unblockable or attack.Shatter == true)
	if assist == "Guard" and not locked and not attack.Unblockable and not attack.Shatter then
		verdict, precise = "Perfect", false
	end
	if verdict == "Perfect" then
		if tap then
			if Duel.debug then
				print(("[Duel] %s deflect %.3fs before impact (window %.2f)"):format(
					if precise then "precise" else "perfect", impact - tap.stamp, tap.window))
			end
			-- One press deflects one hit. Still held, it goes on blocking.
			tap.used = true
			tap.stamp = -math.huge
		end
		if not precise then
			s.posture = math.min(P.MaxPosture - 1, s.posture + 4)
		end
		s.rage:Add("Deflect")
		sync(s)
		enemy:AddPosture(hit.DeflectPosture * (if precise then D.PreciseMult else 1) * s.rage:PostureMult())
		local last = hitIndex == #attack.Hits
		local stagger = 0
		if enemy:IsAlive() and not enemy:IsBroken() and not enemy:IsScripted() then
			local poise = enemy:Poise()
			if Stagger.interrupts(poise, precise, last) then
				stagger = enemy:Recoil(precise)
				if stagger > 0 and not last then
					pendingImpact = -math.huge -- the rest of the chain is not coming
				end
			else
				enemy:Flinch(Stagger.flinch(poise))
			end
		end
		hitStop(Config.Feel.HitStopDeflect)
		send("Deflect", { pos = contact, counter = stagger > 0 and enemy:IsCounterOpen(), precise = precise, stagger = stagger })
		return "Perfect"
	elseif verdict == "Block" and tap then
		tap.used = true
		s.rage:Add("Block")
		-- A hit with GuardPush drives the guarding player back (the client moves the body).
		local push = hit.GuardPush
		local from = if push then origin.Position else nil
		if addPlayerPosture(s, hit.BlockPosture) then
			send("GuardBreak", { pos = contact, push = push, from = from })
		else
			send("Block", { pos = contact, push = push, from = from })
		end
		return "Block"
	end

	-- Clean hit.
	local maim = enemy:Phase().Maim
	local damage: number
	if maim and attack.Unblockable then
		damage = maim * P.MaxHealth -- exactly this: no phase scale, no lesson
	else
		damage = hit.Damage * enemy:DamageScale()
		if active then
			damage *= L.DamageScale -- a lesson hit that still lands is gentler
		end
	end
	-- Judged before this hit feeds the meter: it must already be full.
	local e = encounter
	local rises = SecondWind.ready({
		rageEnabled = s.rage.enabled,
		rageFraction = s.rage:Fraction(),
		rageActive = s.rage:IsActive(),
		used = s.secondWindUsed,
		scripted = scripted(s) or (e ~= nil and e:IsScripted()),
		lastPhase = enemy.phases:IsLast(),
	})
	s.health = math.max(0, s.health - damage)
	s.guarding = false
	s.rage:Add("Hurt")
	if s.weapon == "Toll" then
		dropToll(s)
	end
	sync(s)
	send("PlayerHit", { damage = damage, grab = attack.Unblockable, pos = contact })
	if s.health <= 0 then
		if rises then
			goDown(s)
		else
			die(s)
		end
	elseif attack.Shatter then
		shatter(s, origin.Position, attack.Push or PO.ShatterPush, contact)
		setState(s, "Stunned", PO.ShatterStun)
	else
		setState(s, "Stunned", if attack.Unblockable then 0.9 else P.HitStun)
	end
	return "Hit"
end

local function resolveEnemyHit(attack: Attacks.Attack, hitIndex: number, impact: number, origin: CFrame, playerPos: Vector3)
	local active = lesson
	if active and not (active.impacted and active.attack == attack and hitIndex == 1) then
		active = nil
	end
	local result = resolveHit(attack, hitIndex, impact, origin, playerPos, active)
	if active and lesson == active then
		settleLesson(active, result)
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
	swing(if heavy then "Heavy" else "Light", spec.Windup)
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
		-- A long string against a boss who is free to guard is turned, and he answers.
		local free = enemy:IsNeutral() and not counter and not wasBroken
		if BossGuard.turns(bossGuard, Config.BossGuard, if enemy:IsUnbreakable() then nil else enemy:Phase().GuardAfter, os.clock(), free, raging) then
			local BG = Config.BossGuard
			enemy:Guard(spec.Posture * BG.PostureShare * s.rage:PostureMult(), BG.Riposte)
			if not s.postureLocked then
				s.posture = math.min(P.MaxPosture - 1, s.posture + BG.PlayerPosture)
				s.lastPostureHit = os.clock()
				showPosture(s)
			end
			send("EnemyDeflect", { pos = pos, heavy = heavy })
			if enemy:IsBroken() then
				send("PostureBreak", {})
			end
			return
		end
		s.rage:Add("Hit")
		enemy:TakeHit(spec.Damage * mult * s.rage:DamageMult(), spec.Posture * mult * s.rage:PostureMult())
		relievePosture(s, if heavy then PO.HeavyRelief else PO.HitRelief)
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

-- The great slash with Vane's own sword. A connect lodges it in him and he
-- reels; a miss is only a long recovery (he keeps the sword).
local function tollSlash(s: PlayerState)
	local spec = TC.Slash
	s.guarding = false
	s.chain = 0
	setState(s, "Attack", spec.Duration)
	s.attackToken += 1
	s.attackHitAt = os.clock() + spec.Windup
	swing("TollSlash", spec.Windup)
	local token = s.attackToken
	task.delay(spec.Windup, function()
		local enemy = boss()
		if s.attackToken ~= token or s.state ~= "Attack" or not alive(s) or not enemy or not enemy:IsAlive() or s.weapon ~= "Toll" then
			return
		end
		local root = s.root
		if not root then
			return
		end
		if enemy:IsScripted() or not inArc(root.CFrame, enemy.root.Position, spec.Range + 2.5, spec.Arc) then
			send("Whoosh", { heavy = true })
			return
		end
		local pos = enemy.root.Position:Lerp(root.Position, 0.35) + Vector3.new(0, 1.5, 0)
		enemy:TakeHit(spec.Damage, 0) -- held inside the segment (shared/Combat/Toll)
		setWeapon("Broken")
		if not enemy:IsAlive() or enemy:IsScripted() then
			return
		end
		local part = relic
		if part then
			part.Position = Vector3.new(enemy.root.Position.X, RELIC_Y, enemy.root.Position.Z)
		end
		relicAttr("Lodged")
		reelPunch = "None"
		pendingImpact = -math.huge -- whatever he was swinging is not coming
		cancelLesson() -- a lesson on the cut attack comes again (not a try)
		enemy:Reel(TC.Reel)
		-- The cut landed: he is free to close in and strike almost at once.
		setState(s, "Attack", TC.SlashFollow)
		hitStop(Config.Feel.HitStopHeavy)
		send("TollSlash", { pos = pos, stagger = TC.Reel })
	end)
end

-- He reels and the player is in reach: the next attack press is the punch.
local function canPunch(s: PlayerState): boolean
	local enemy = boss()
	local root = s.root
	if not enemy or not root or not enemy:IsReeling() or reelPunch ~= "None" then
		return false
	end
	local d = (enemy.root.Position - root.Position) * Vector3.new(1, 0, 1)
	return d.Magnitude <= TC.PunchRange
end

-- One punch per reel: lands PunchWindup later, breaks a health segment.
local function tollPunch(s: PlayerState)
	reelPunch = "Pressed"
	s.guarding = false
	s.chain = 0
	setState(s, "Attack", TC.PunchDuration)
	s.attackToken += 1
	s.attackHitAt = os.clock() + TC.PunchWindup
	swing("Punch", TC.PunchWindup)
	local token = s.attackToken
	task.delay(TC.PunchWindup, function()
		local enemy = boss()
		if s.attackToken ~= token or s.state ~= "Attack" or not alive(s) or not enemy or not enemy:IsAlive() or enemy:IsScripted() then
			return
		end
		local root = s.root
		local pos = if root
			then enemy.root.Position:Lerp(root.Position, 0.35) + Vector3.new(0, 1.5, 0)
			else enemy.root.Position + Vector3.new(0, 2, 0)
		local before, of = enemy:Tolls()
		if of <= 0 then
			return -- not a toll phase (a debug reel): nothing to break
		end
		reelPunch = "Landed"
		hitStop(Config.Feel.HitStopCrit)
		-- Sent before the punch lands: the last one opens the finisher at once.
		send("TollPunch", { count = math.min(before + 1, of), of = of, pos = pos })
		local _, _, ended = enemy:TollPunch()
		if ended then
			clearToll()
		end
	end)
end

-- A reel ran its course: he tears the sword out and hurls it away again.
local function onReelEnd()
	if relicState ~= "Lodged" then
		reelPunch = "None"
		return
	end
	local landed = reelPunch == "Landed"
	reelPunch = "None"
	hurlRelic()
	if not landed then
		send("TollLost", { why = "Late" })
	end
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

local function describeEncounter(): { [string]: any }
	local e = encounter
	if not e then
		return {}
	end
	return { boss = e.def.Id, phase = e.enemy:Phase().Id, name = e.def.Name, title = e.def.Title, next = e.def.Next, arena = e.def.Arena }
end

----------------------------------------------------------------------------
-- The arrival films (Vane's arrival, Grell's gate)
----------------------------------------------------------------------------

local introToken = 0 -- bumped when a film starts or ends; a timer only ends its own film
local introAt = 0 -- os.clock when the running film started
local introGate = false -- the running film is Grell's gate (the fight is announced after it)

-- The film ends: its timer ran out or the player skipped it. One path for
-- both, and the token makes sure only one of them gets through.
local function endIntro(skipped: boolean)
	if not introduction then
		return
	end
	introduction = nil
	introToken += 1
	setScripted(nil)
	local flag: boolean? = if skipped then true else nil
	if introGate then
		send("ArrivalEnd", { gate = true, skipped = flag })
		send("Encounter", describeEncounter())
	else
		send("ArrivalEnd", { skipped = flag })
	end
end

-- Start a film for encounter `e`: the player is held, `arrival` goes out, and
-- the fight is handed over after Config.Intro.Film unless it is skipped.
local function startIntro(s: PlayerState, e: Encounter.Encounter, gate: boolean, arrival: { [string]: any })
	introduction = e
	introToken += 1
	local token = introToken
	introAt = os.clock()
	introGate = gate
	setScripted("Cutscene")
	send("Arrival", arrival)
	task.delay(Config.Intro.Film, function()
		if introToken == token and introduction == e and encounter == e and ps == s then
			endIntro(false)
		end
	end)
end

-- Vane's arrival film: on the road in, and again after a retry from the start.
local function arrivalFilm(s: PlayerState, e: Encounter.Encounter, replay: boolean)
	startIntro(s, e, false, { start = now(), replay = if replay then true else nil })
end

-- Skip the film that is playing (once it is SkipAfter old).
handlers.SkipIntro = function(_s, _data)
	if introduction and os.clock() - introAt >= Config.Intro.SkipAfter then
		endIntro(true)
	end
end

handlers.Attack = function(s, data)
	local kind = Payload.enum(data.kind, ATTACK_KINDS)
	if not kind or not canAct(s) then
		return
	end
	-- The thrown sword: a punch while he reels, the great slash while holding it.
	if canPunch(s) then
		tollPunch(s)
		return
	end
	if s.weapon == "Toll" then
		tollSlash(s)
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
		if scripted(s) or s.weapon == "None" or s.state == "Down" then
			return
		end
		s.guardHeld = true
		if s.state == "Attack" and takingToken == s.token then
			return -- pulling the sword out: busy and open
		end
		if s.postureLocked then
			return -- shattered: the guard does nothing (the client plays the thud)
		end
		if s.state == "Stunned" or s.state == "Heal" or s.state == "Dodge" then
			return -- the guard comes up when the state ends, if still held
		end
		if s.state == "Attack" and os.clock() < s.attackHitAt then
			s.attackToken += 1 -- a deflect cancels a swing that has not landed yet
			setState(s, "Idle")
		end
		local stamp = Deflect.clampStamp(data.t, now(), D.MaxClockSkew)
		local stacks = if os.clock() < s.whiffUntil then s.whiffStacks else 0
		-- The deflect lesson: any press during its slow deflects that hit
		-- (the slow stretches the lead past the whiff test, so it is not one).
		local active = lesson
		local assisting = active ~= nil and active.slowing and active.def.Action == "Guard" and not active.assisted
		local whiff = not assisting and Deflect.isWhiff(D, stamp, pendingImpact)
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
		if active and assisting then
			active.assisted = true
			endLessonSlow(active)
		end
	else
		s.guardHeld = false
		s.guarding = false
	end
end

handlers.Dodge = function(s, data)
	if s.state == "Down" then
		return
	end
	-- The evade lessons: a press during the slow avoids that hit.
	local active = lesson
	if active and active.slowing and active.def.Action == "Dodge" and not active.assisted and not scripted(s) then
		active.assisted = true
		endLessonSlow(active)
	end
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
	swing("Crit", 0) -- judged on the spot
	if enemy:Crit() then
		relievePosture(s, PO.HeavyRelief)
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

-- Second wind: up off the knee within the window.
handlers.Rise = function(s, _data)
	if s.state ~= "Down" or not s.root then
		return
	end
	s.rage:Empty()
	unlockPosture(s, true)
	s.health = SW.Health
	s.posture = 0
	s.lastPostureHit = os.clock()
	s.invulnerableUntil = os.clock() + SW.Invulnerable
	s.guarding, s.guardPress = false, nil
	setState(s, "Idle")
	sync(s)
	syncRage(s, true)
	local enemy = boss()
	if enemy then
		enemy:Hold(SW.BossIdle)
	end
	send("Risen", { health = s.health })
end

-- Take up the thrown sword: on the ground, the player idle and in reach
-- (measured here). Busy and open for TakeTime, then it is in their hands.
handlers.Take = function(s, _data)
	local enemy = boss()
	local root = s.root
	local part = relic
	if not canAct(s) or not root or not part or relicState ~= "Ground" or s.weapon == "Toll" then
		return
	end
	if not enemy or not enemy:IsAlive() or enemy:IsScripted() or not enemy:Phase().Tolls then
		return
	end
	local d = (part.Position - root.Position) * Vector3.new(1, 0, 1)
	if d.Magnitude > TC.TakeRange then
		return
	end
	s.guarding = false
	s.chain = 0
	s.attackToken += 1
	setState(s, "Attack")
	-- The reach for the sword is a committed dive: nothing lands until just
	-- after it is in the hands. Keeping it is the hard part.
	s.invulnerableUntil = math.max(s.invulnerableUntil, os.clock() + TC.TakeTime + TC.TakeGrace)
	local token = s.token
	local thrown = relicToken
	takingToken = token
	task.delay(TC.TakeTime, function()
		if takingToken == token then
			takingToken = nil
		end
		if s.token ~= token or s.state ~= "Attack" then
			return -- hit, evaded or reset meanwhile: it stays where it lies
		end
		if relic == part and relicToken == thrown and relicState == "Ground" and alive(s) then
			relicAttr("Held")
			setWeapon("Toll")
			send("TollTaken", {})
		end
		setState(s, "Idle")
	end)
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
	-- Dead: the whole fight again (v09, Config.Retry), or the phase reached
	-- when FromStart is off. Won: the whole fight again.
	local died = s.state == "Dead"
	local fromStart = not died or Config.Retry.FromStart
	Duel.resetFighters(not fromStart, nil, fromStart)
	-- Vane's arrival film plays again after a death sends the fight back to the start.
	local e = encounter
	if died and fromStart and e and e.def.Id == "Vane" and ps == s and s.root then
		arrivalFilm(s, e, true)
	end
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
		unlockPosture(s, true)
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
			unlockPosture(s, true)
			s.health,s.posture,s.heals = P.MaxHealth,0,P.HealUses
			s.secondWindUsed = false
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
	cancelLesson()
	clearToll()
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
			arrivalFilm(s, arriving, false)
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
		postureLocked = false,
		lockDelay = 0,
		guardUptime = 0,
		lessons = Lessons.newBook(),
		secondWindUsed = false,
		invulnerableUntil = 0,
	}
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
    startIntro(s, e, true, {start=now(),gate=true,player=p,boss=b})
    local target=Vector3.new(b.X,p.Y,b.Z)
    if (target-p).Magnitude>.1 then
        game:GetService("TweenService"):Create(root,TweenInfo.new(.44,Enum.EasingStyle.Sine),{CFrame=CFrame.lookAt(p,target)}):Play()
    end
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
	-- The two bodies never push each other (v09); limbs swapped in by avatar
	-- loading join the group as they arrive.
	Bodies.assign(character, Bodies.Hero)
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
	s.postureLocked, s.lockDelay = false, 0
	s.health, s.posture, s.heals = P.MaxHealth, 0, P.HealUses
	s.secondWindUsed, s.invulnerableUntil = false, 0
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
-- the player reached; otherwise the fight starts over. A `phaseIndex` (debug)
-- starts over at that phase instead. `fromStart` marks a retry that sent the
-- fight back to its start (the Reset event says so, v09).
function Duel.resetFighters(fromCheckpoint: boolean?, phaseIndex: number?, fromStart: boolean?)
    approaching=false
	introduction=nil
	introToken += 1 -- a film's timer from before the reset ends nothing
	cancelLesson() -- not a try; it comes again (lessons survive retries)
	timeScale:ClearAll()
	send("TimeScale", { clear = true })
	hitStopUntil = 0
	pendingImpact = -math.huge
	local e = encounter
	if e then
		if phaseIndex then
			e:JumpToPhase(phaseIndex)
		else
			e:Reset(fromCheckpoint == true)
		end
	end
	tactics.guard, tactics.healing, tactics.respite = 0, false, false
	postureBackAt = -math.huge
	BossGuard.reset(bossGuard)
	reelPunch, takingToken = "None", nil
	if not e then
		clearToll()
	end
	local s = ps
	if s then
		s.postureLocked, s.lockDelay, s.guardUptime = false, 0, 0
		s.secondWindUsed, s.invulnerableUntil = false, 0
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
	local info = describeEncounter()
	if fromStart then
		info.fromStart = true
	end
	send("Reset", info)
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
	clearToll()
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
			-- The forced attack of a due lesson begins: show it.
			local armed = armedLesson
			if armed and hitIndex == 1 and not lesson then
				armedLesson = nil
				if armed.Attack == attack.Id then
					lesson = { def = armed, attack = attack, slowing = false, assisted = false, impacted = false }
					lessonEvent(armed, "Show")
				end
			end
			send("Telegraph", {
				id = attack.Id,
				label = attack.Label,
				hit = hitIndex,
				impact = impact,
				unblockable = attack.Unblockable,
				shatter = attack.Shatter == true,
				reach = attack.Hits[hitIndex].Range,
			})
		end,
		onImpact = function(attack, hitIndex, impact, origin)
			impactCount += 1
			local active = lesson
			if active and active.attack == attack and hitIndex == 1 and not active.impacted then
				active.impacted = true
				endLessonSlow(active) -- the hit is here; it is judged at resolution
			end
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
		beforeChoose = beforeChoose,
		context = function(): Tactics.Context
			return tactics
		end,
		onReelEnd = onReelEnd,
		onPhaseBegin = function(_phase)
			markToll() -- a toll phase hurls a fresh relic; any other clears it
			local s = ps
			if s then
				sync(s) -- the second wind mark follows the last phase
			end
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
		if loading then return end
		local handler = handlers[name]
		local fields = Payload.fields(data)
		if not handler or not fields then
			return
		end
		-- While an arrival film plays only a skip counts.
		if introduction and name ~= "SkipIntro" then
			return
		end
		if not s.limiter:Allow(name, os.clock()) then
			return
		end
		if introduction then
			handler(s, fields)
		elseif road then
			if name=="Travel" or (name=="Retry" and road=="End") then handler(s,fields) end
		elseif not s.started then
			if name == "Begin" then handler(s, fields) end
		elseif not approaching and (s.state ~= "Dead" or name == "Retry")
			and (s.state ~= "Down" or name == "Rise" or name == "Guard") then
			-- Down: only Rise (and letting go of the guard) counts.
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
			-- The lesson hit closing in: slow the fight SlowLead fight seconds
			-- before impact. A lesson whose attack was cut short (a gate, a
			-- posture break, a death) is dropped without counting a try.
			local active = lesson
			if active and not active.impacted then
				if e:IsScripted() or enemy.state ~= "Windup" or enemy.attack ~= active.attack or enemy.hitIndex ~= 1 then
					settleLesson(active, "Void")
				elseif active.def.Slow and not active.slowing and not active.assisted and enemy.timer <= L.SlowLead then
					active.slowing = true
					slow("Lesson", L.SlowScale, L.SlowMax)
				end
			end
			e:Step(dt)
		end
		wasStopped = stopped
		-- The relic lives only while a toll phase runs.
		if relic and not tollDirty then
			local enemy = if e then e.enemy else nil
			if not enemy or not enemy:IsAlive() or not enemy:Phase().Tolls or enemy.phases:IsGated() then
				clearToll()
			end
		end

		local s = ps
		if s and s.state ~= "Dead" and s.state ~= "Down" then
			-- What the boss can see: guard uptime (decayed) and a flask at the lips.
			local up = if s.guarding then 1 else 0
			s.guardUptime += (up - s.guardUptime) * (1 - math.exp(-dt / GUARD_MEMORY))
			tactics.guard = s.guardUptime
			tactics.healing = s.state == "Heal"
			tactics.respite = s.postureLocked or os.clock() - postureBackAt < PO.HeelRespite
			if s.postureLocked then
				-- Shattered: held full, then drains on fight time (slow motion and
				-- hit stop hold it too). Paused while a cutscene or brawl runs.
				local fightDt = if stopped then 0 else dt * scale
				if not scripted(s) then
					if s.lockDelay > 0 then
						s.lockDelay -= fightDt
					else
						s.posture = math.max(0, s.posture - PO.ShatterRegen * fightDt)
						if s.posture <= 0 then
							unlockPosture(s)
						else
							showPosture(s)
						end
					end
				end
			elseif s.posture > 0 and os.clock() - s.lastPostureHit > P.PostureRegenDelay then
				-- Slower when hurt, faster with the guard up.
				local health = math.clamp(s.health / P.MaxHealth, 0, 1)
				local rate = P.PostureRegen * (P.PostureRegenMinFactor + (1 - P.PostureRegenMinFactor) * health)
					* (if s.guarding then 1.5 else 1)
				s.posture = math.max(0, s.posture - rate * dt)
				showPosture(s)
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
--   "die"                 kill the player now, no rise (the second wind is spent)
--   "hurtEnemy"           hit the boss for 250 damage / 120 posture
--   "force", attackId     the boss's next attack
--   "forceGrab"           the boss's next attack is the grab
--   "gate"                drop the boss to the current phase floor (starts its scripted exit)
--   "encounter", bossId   load "Grell" or "Vane"
--   "rage"                turn the rage meter on and fill it
--   "weapon", kind        "Rusty" | "Broken" | "None"
--   "shatter"             shatter the player's posture now
--   "lessons", "reset"    every lesson back to the start ("done": all marked Done)
--   "phase", index or id  start the current boss over at that phase (entry
--                         setup runs, exit events before it are skipped)
--   "toll"                put Vane's sword in the player's hands now
--   "reel"                the boss reels now, as if slashed (the sword lodged)
--   "down"                put the player Down as if killed with the second wind ready
if RunService:IsStudio() then
	local debugHook = Instance.new("BindableFunction")
	debugHook.Name = "DuelDebug"
	debugHook.OnInvoke = function(op: unknown, arg: unknown)
		local s = ps
		local e = encounter
		local enemy = boss()
		if op == "kill" and s then
			die(s)
		elseif op == "die" and s and s.state ~= "Dead" then
			s.secondWindUsed = true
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
		elseif op == "shatter" and s and alive(s) and not scripted(s) then
			local root = s.root
			local from = if enemy then enemy.root.Position elseif root then root.Position else Vector3.zero
			local pos = if root then root.Position + Vector3.new(0, 1, 0) else from
			shatter(s, from, PO.ShatterPush, pos)
			setState(s, "Stunned", PO.ShatterStun)
		elseif op == "lessons" and s and (arg == "reset" or arg == "done") then
			cancelLesson()
			Lessons.setAll(s.lessons, arg == "done")
		elseif op == "phase" and e then
			local index: number? = nil
			if typeof(arg) == "number" then
				index = arg
			elseif typeof(arg) == "string" then
				for i, phase in e.def.Phases do
					if phase.Id == arg then
						index = i
					end
				end
			end
			if index and index == index then
				Duel.resetFighters(true, index)
				send("Phase", { index = e.enemy:PhaseIndex(), id = e.enemy:Phase().Id })
			end
		elseif op == "toll" and s and alive(s) and not scripted(s) then
			if not relic then
				local root = s.root
				makeRelic(if root then root.Position else Vector3.zero)
			end
			relicToken += 1 -- any flight in progress is over
			relicAttr("Held")
			setWeapon("Toll")
			send("TollTaken", {})
		elseif op == "reel" and enemy and enemy:IsAlive() and not enemy:IsScripted() then
			if s and s.weapon == "Toll" then
				setWeapon("Broken")
			end
			if relic then
				relicToken += 1
				relicAttr("Lodged")
			end
			reelPunch = "None"
			pendingImpact = -math.huge
			cancelLesson()
			if enemy:Reel(TC.Reel) then
				send("TollSlash", { pos = enemy.root.Position + Vector3.new(0, 2, 0), stagger = TC.Reel })
			end
		elseif op == "down" and s and alive(s) and not scripted(s) then
			goDown(s)
		end
		s, e, enemy = ps, encounter, boss()
		local lessonStates: { [string]: string }? = nil
		if s then
			local states = Lessons.describe(s.lessons)
			local active = lesson
			if active then
				states[active.def.Id] = "Active"
			end
			lessonStates = states
		end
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
			postureLocked = s and s.postureLocked,
			guardUptime = s and s.guardUptime,
			poise = enemy and enemy:Poise(),
			weaponKind = enemy and enemy.model:GetAttribute("WeaponKind"),
			lessons = lessonStates,
			tolls = enemy and (enemy:Tolls()),
			tollsMax = enemy and select(2, enemy:Tolls()),
			unbreakable = enemy and enemy:IsUnbreakable(),
			relicState = relicState,
			relicPos = relic and relic.Position,
			reelPunch = reelPunch,
			secondWind = s and not s.secondWindUsed,
			invulnerable = s and os.clock() < s.invulnerableUntil,
			playerWeapon = s and s.weapon,
		}
	end
	debugHook.Parent = ServerStorage
end

return Duel
