--!strict
-- A boss fighter: a scaled R15 stand-in driven by a data-driven state machine
-- (Idle -> Approach -> Windup -> Strike -> ... -> Recovery), plus Recoil
-- (counter window after a perfect deflect), Broken (posture broken, critical
-- strike open), Reel (a toll slash is lodged in him: no attacks, no turning),
-- Waiting (player dead or down), Scripted (a cutscene or brawl owns the body)
-- and Dead.
--
-- A phase may be Unbreakable (posture damage is dropped: no Broken state, no
-- critical strike) and may split its health into toll segments
-- (shared/Combat/Toll): ordinary damage never crosses the current segment's
-- lower edge; only TollPunch breaks one.
--
-- Who the boss is comes from a definition in shared/Bosses: stats, phases
-- and the attacks each phase may use. Health can never drop below the current
-- phase's floor; the hit that reaches it calls onPhaseGate and the boss waits
-- in Scripted until the encounter moves it on.
--
-- All timers run on the dt passed to Step, so hit stop (dt = 0) freezes the
-- fighter and slow motion (dt scaled) slows it.
--
-- Animation: every move fires an AnimHooks name first. If an animation
-- handler plays it, the procedural pose is skipped.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Motion = require(Shared.Combat.DuelMotion)
local Stagger = require(Shared.Combat.Stagger)
local Toll = require(Shared.Combat.Toll)
local Config = require(Shared:WaitForChild("Config"))
local Tactics = require(Shared.Bosses.Tactics)
local AnimHooks = require(Shared:WaitForChild("AnimHooks"))
local Attacks = require(Shared:WaitForChild("EnemyAttacks"))
local BossPhases = require(Shared:WaitForChild("Combat"):WaitForChild("BossPhases"))
local BossTypes = require(Shared:WaitForChild("Bosses"):WaitForChild("Types"))
local Footwork = require(Shared:WaitForChild("Footwork"))
local Rig = require(Shared:WaitForChild("Rig"))
local Arena = require(script.Parent:WaitForChild("Arena"))
local Bodies = require(script.Parent:WaitForChild("Bodies"))
local Mannequin = require(script.Parent:WaitForChild("Mannequin"))

export type Callbacks = {
	getTarget: () -> BasePart?, -- player's root, nil when dead or missing
	onTelegraph: (attack: Attacks.Attack, hitIndex: number, impact: number) -> (),
	onImpact: (attack: Attacks.Attack, hitIndex: number, impact: number, origin: CFrame) -> (),
	onBroken: () -> (),
	onDied: () -> (),
	onPhaseGate: (phase: BossPhases.Phase) -> (), -- health reached the phase floor
	beforeChoose: (() -> ())?, -- just before he picks his next attack (may set forceNext)
	context: (() -> Tactics.Context)?, -- what he can see of the player (guard uptime, drinking)
	onReelEnd: (() -> ())?, -- a reel ran its course (he tears the sword out)
	onPhaseBegin: ((phase: BossPhases.Phase) -> ())?, -- a phase began: advanced to, or reset to (retry, debug jump)
}

export type State =
	"Idle"
	| "Approach"
	| "Windup"
	| "Strike"
	| "Recovery"
	| "Recoil"
	| "Broken"
	| "Reel"
	| "Waiting"
	| "Scripted"
	| "Dead"

local Enemy = {}
Enemy.__index = Enemy

type Fields = {
	def: BossTypes.Definition,
	stats: BossTypes.Stats,
	phases: BossPhases.BossPhases,
	model: Model,
	root: BasePart,
	hum: Humanoid,
	turn: AlignOrientation,
	lunge: LinearVelocity,
	lungeVelocity: Vector2, -- the lunge at full speed; scaled by the time flow while it runs
	postureShown: number, -- last posture value replicated while it drains
	cb: Callbacks,
	rig: Rig.Rig,
	health: number,
	posture: number,
	lastPostureHit: number,
	state: State,
	timer: number,
	attack: Attacks.Attack?,
	attackList: { Attacks.Attack },
	hitIndex: number,
	lastAttackId: string,
	previousAttackId: string,
	lunged: boolean,
	moveTick: number,
	walkPhase: number,
	walkAmount: number,
	flank: number,
	decision: number,
	steer: Vector3,
	forceNext: string?, -- debug / scripted override for the next attack
	speed: number, -- phase multipliers
	idleScale: number,
	damageScale: number,
	regenScale: number,
	poise: number, -- effective: Stats.Poise * the phase's Poise
	flinch: number, -- seconds added to the next wind-up (a deflected chain hesitates)
	phaseAttacks: number, -- attacks started in the current phase
	flow: number, -- the fight's time scale at the last step
	unbreakable: boolean, -- the phase's posture never fills
	toll: Toll.State?, -- segmented health of a phase with Tolls
}

export type Enemy = typeof(setmetatable({} :: Fields, Enemy))

-- The tag the client uses to find the boss model.
Enemy.Tag = "GOR_Boss"

local RECOIL_POSE = { RightShoulder = { 120, -40, 0 }, LeftShoulder = { 60, 30, 0 }, Waist = { 25, 0, 0 } }
local BROKEN_POSE = { RightShoulder = { -8, 0, 0 }, LeftShoulder = { -8, 0, 0 }, Waist = { -38, 0, 0 } }

local function buildModel(def: BossTypes.Definition): (Model, BasePart, Humanoid)
	local desc = Instance.new("HumanoidDescription")
	local model = Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	desc:Destroy()
	model.Name = def.ModelName
	local animate = model:FindFirstChild("Animate")
	if animate then
		animate:Destroy()
	end
	local hum = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	assert(hum and root and root:IsA("BasePart"), "Enemy: the R15 rig is missing its Humanoid or root")
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.BreakJointsOnDeath = false
	hum.WalkSpeed = def.Stats.WalkSpeed
	hum:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
	hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
    -- Only the physics armature replicates. Cast renders the complete wardrobe.
    Mannequin.fit(model,(Mannequin.Specs[def.Mannequin] or Mannequin.Vane).height)
	return model, root, hum
end

local function spawnPivot(hum: Humanoid, root: BasePart): CFrame
	return Arena.EnemySpawn + Vector3.new(0, hum.HipHeight + root.Size.Y / 2, 0)
end

-- The server simulates the boss. Anchoring drops that claim, so it is made
-- again every time the body is let go.
local function claim(root: BasePart)
	if root.Anchored or not root:IsDescendantOf(workspace) then
		return
	end
	if root:CanSetNetworkOwnership() then
		root:SetNetworkOwner(nil)
	end
end

local POSTURE_STEP = 0.5 -- posture is replicated in steps this size while it drains
local SPACING = Config.Spacing.Min -- he never walks or lunges closer to the player than this (v09)
local LUNGE_STOP = 4.15 -- a lunge stops this far short of the player (never inside SPACING)

local function sync(self: Enemy)
	local m = self.model
	m:SetAttribute("Health", self.health)
	m:SetAttribute("MaxHealth", self.stats.MaxHealth)
	m:SetAttribute("Posture", self.posture)
	m:SetAttribute("MaxPosture", self.stats.MaxPosture)
	m:SetAttribute("State", self.state)
end

local function setState(self: Enemy, state: State, timer: number?)
	if state == "Dead" or state == "Scripted" or state == "Waiting" then
		self.turn.Enabled = false
	end
	self.state = state
	self.timer = timer or 0
	self.lunge.Enabled = false
	self.model:SetAttribute("State", state)
end

-- Fire <Boss>_<name>; true when an animation handler played it.
local function hook(self: Enemy, name: string, params: AnimHooks.Params?): boolean
	return AnimHooks.fire(self.model, AnimHooks.state(self.def.Id, name), params)
end

local function applyPhase(self: Enemy)
	local phase = self.phases:Current()
	local list: { Attacks.Attack } = {}
	for _, id in phase.Attacks do
		local attack = Attacks.ById[id]
		if attack then
			table.insert(list, attack)
		else
			warn(("[Enemy] %s phase %s lists unknown attack %s"):format(self.def.Id, phase.Id, id))
		end
	end
	self.attackList = list
	self.speed = phase.Speed
	self.idleScale = phase.Idle
	self.damageScale = phase.Damage
	self.regenScale = phase.PostureRegen
	self.poise = self.stats.Poise * (phase.Poise or 1)
	self.phaseAttacks = 0
	self.flinch = 0
	self.model:SetAttribute("Phase", phase.Id)
	self.model:SetAttribute("PhaseIndex", self.phases:Index())
	self.model:SetAttribute("Poise", self.poise)
	self.model:SetAttribute("WeaponKind", phase.Weapon or self.def.Weapon)
	self.unbreakable = phase.Unbreakable == true
	self.model:SetAttribute("Unbreakable", self.unbreakable)
	local tolls = phase.Tolls
	self.toll = if tolls and tolls >= 1 then Toll.new(tolls, self.phases:CeilingHealth(), self.phases:FloorHealth()) else nil
	local toll = self.toll
	self.model:SetAttribute("Tolls", if toll then toll.tolls else 0)
	self.model:SetAttribute("TollsMax", if toll then toll.count else 0)
end

local function idleTime(self: Enemy): number
	local s = self.stats
	return (s.IdleMin + math.random() * (s.IdleMax - s.IdleMin)) * self.idleScale
end

function Enemy.new(def: BossTypes.Definition, callbacks: Callbacks): Enemy
	local model, root, hum = buildModel(def)
	-- The two bodies never push each other (v09); both still meet the world.
	Bodies.assign(model, Bodies.Boss)

	-- Planar velocity for lunges, off unless striking.
	local att = Instance.new("Attachment")
	att.Name = "LungeAttachment"
	att.Parent = root
	-- Let physics rotate the body independently of the render rate. A
	-- CFrame assignment each heartbeat also corrects the root's position,
	-- which can fight player contact and the Humanoid controller.
	local turn = Instance.new("AlignOrientation")
	turn.Name = "BossTurn"
	turn.Mode = Enum.OrientationAlignmentMode.OneAttachment
	turn.Attachment0 = att
	turn.Responsiveness = 40
	turn.MaxAngularVelocity = def.Stats.TurnRate
	turn.MaxTorque = 1e7
	turn.Enabled = false
	turn.Parent = root
	hum.AutoRotate = false
	local lunge = Instance.new("LinearVelocity")
	lunge.Attachment0 = att
	lunge.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	lunge.PrimaryTangentAxis = Vector3.xAxis
	lunge.SecondaryTangentAxis = Vector3.zAxis
	lunge.RelativeTo = Enum.ActuatorRelativeTo.World
	lunge.MaxForce = 1e7
	lunge.Enabled = false
	lunge.Parent = root

	model:PivotTo(spawnPivot(hum, root))
	model:SetAttribute("BossId", def.Id)
	model:SetAttribute("DisplayName", def.Name)
	model:SetAttribute("Title", def.Title)
	model:SetAttribute("PhaseCount", #def.Phases)
	model.Parent = workspace
	root:SetNetworkOwner(nil)

	local fields: Fields = {
		def = def,
		stats = def.Stats,
		phases = BossPhases.new(def.Stats.MaxHealth, def.Phases),
		model = model,
		root = root,
		hum = hum,
		turn = turn,
		lunge = lunge,
		lungeVelocity = Vector2.zero,
		postureShown = 0,
		cb = callbacks,
		rig = Rig.new(model),
		health = def.Stats.MaxHealth,
		posture = 0,
		lastPostureHit = 0,
		state = "Idle",
		timer = 1.5,
		attack = nil,
		attackList = {},
		hitIndex = 1,
		lastAttackId = "",
		previousAttackId = "",
		lunged = false,
		moveTick = 0,
		walkPhase = 0,
		walkAmount = 0,
		flank = 1, decision = 0, steer = Vector3.zero,
		forceNext = nil,
		speed = 1,
		idleScale = 1,
		damageScale = 1,
		regenScale = 1,
		poise = def.Stats.Poise,
		flinch = 0,
		phaseAttacks = 0,
		flow = 1,
		unbreakable = false,
		toll = nil,
	}
	local self = setmetatable(fields, Enemy)
	applyPhase(self)
	sync(self)
	CollectionService:AddTag(model, Enemy.Tag)
	return self
end

local function distanceTo(self: Enemy, target: BasePart): number
	local d = target.Position - self.root.Position
	return Vector3.new(d.X, 0, d.Z).Magnitude
end

local function face(self: Enemy, target: BasePart)
	local flat = (target.Position - self.root.Position) * Vector3.new(1,0,1)
	if flat.Magnitude < 1 then return end
	self.turn.CFrame = CFrame.lookAt(Vector3.zero, flat)
	self.turn.Enabled = true
end

local function commit(self: Enemy)
	-- Hold the actual heading once tracking ends. A slow-turning boss
	-- must never continue homing through the dodge window.
	local heading = self.root.CFrame.LookVector * Vector3.new(1,0,1)
	if self.turn.Enabled and heading.Magnitude > .1 then
		self.turn.CFrame = CFrame.lookAt(Vector3.zero, heading)
	end
end

local function chooseAttack(self: Enemy, target: BasePart, dist: number): Attacks.Attack?
	local list = self.attackList
	if #list == 0 then return nil end
	local before = self.cb.beforeChoose
	if before then
		before()
	end
	local forcedId = self.forceNext
	if forcedId then
		self.forceNext = nil
		local forced = Attacks.ById[forcedId]
		if forced then return forced end
	end
	local side = self.root.CFrame.RightVector:Dot(target.AssemblyLinearVelocity)
	local context = self.cb.context
	return Tactics.choose(list, self.stats, self.phases:Current().Id,
		self.lastAttackId, self.previousAttackId, dist, side, self.posture/self.stats.MaxPosture,
		self.health/self.stats.MaxHealth, math.random(), if context then context() else nil)
end

local function beginHit(self: Enemy)
	local attack = self.attack
	if not attack then
		return
	end
	local hit = attack.Hits[self.hitIndex]
	-- A deflected chain that was not interrupted hesitates before the next blow.
	local windup = hit.Windup * self.speed + self.flinch
	self.flinch = 0
	self.hum.AutoRotate = false
	self.hum:Move(Vector3.zero)
	self.lunged = false
	self.steer=Vector3.zero
	setState(self, "Windup", windup)
	local handled = AnimHooks.fire(self.model, AnimHooks.attack(self.def.Id, attack.Id), {
		phase = "Windup",
		duration = windup,
		hit = self.hitIndex,
	})
	if not handled then
		self.rig:To(hit.WindupPose, windup * 0.85)
	end
	self.cb.onTelegraph(attack, self.hitIndex, workspace:GetServerTimeNow() + windup)
end

-- Procedural stride so the stand-in doesn't slide (until walk animations exist).
local function walkCycle(self: Enemy, dt: number)
	local attack = if self.state == "Windup" then .5 elseif self.state == "Strike" then 1 else 0
	self.walkPhase,self.walkAmount = Footwork.step(self.rig,self.root,dt,self.walkPhase,self.walkAmount,
		self.stats.WalkSpeed, .85, os.clock()*1.5, attack)
end

-- Small curved approaches. Break off the sidestep at the edge of the ring.
local function closeDistance(self: Enemy, target: BasePart, orbit: boolean, dt: number)
	local flat=(target.Position-self.root.Position)*Vector3.new(1,0,1)
	if flat.Magnitude<.1 then return end
	local front=flat.Unit
	local tangent=Vector3.new(-front.Z,0,front.X)
	local lateral=target.AssemblyLinearVelocity:Dot(tangent)
	local grell=self.def.Id=="Grell"
	local pressing=self.phases:Current().Id=="LastToll"
	self.decision-=dt
	if self.decision<=0 then
		self.decision=if grell or pressing then .54+math.random()*.61 else .9+math.random()*.64
		if math.abs(lateral)>4 then
			self.flank=math.sign(lateral)
		elseif math.random()<.65 then
			self.flank=-self.flank
		end
	end
	local wounded=self.posture>self.stats.MaxPosture*.62
	local spacing=self.stats.CloseRange+(if wounded then 1.2 elseif pressing then -1.55 elseif grell then -.85 else .25)
	local advance=if orbit then math.clamp((flat.Magnitude-spacing)*.26,-.64,.58) else 1
	local side=self.flank*(if orbit then (if grell then .52 elseif pressing then .6 else .32) else .14)
	local wish=front*advance+tangent*(side+math.clamp(lateral*.023,-.23,.23))
	local radial=self.root.Position*Vector3.new(1,0,1)
	if radial.Magnitude>36 then
		wish-=radial.Unit*math.max(0,wish:Dot(radial.Unit)+.27)
	end
	self.steer=self.steer:Lerp(wish,1-math.exp(-dt*(if grell then 11 else 7)))
	-- The spacing ring (v09): inside the last stud before it his step toward
	-- the player fades out; at the ring he only circles or backs off.
	local room=flat.Magnitude-SPACING
	local inward=self.steer:Dot(front)
	if room<1 and inward>0 then
		self.steer-=front*inward*(1-math.max(0,room))
	end
	self.hum:Move(self.steer,false)
end

local function breakPosture(self: Enemy)
	self.posture = self.stats.MaxPosture
	self.model:SetAttribute("Posture", self.posture)
	self.hum:Move(Vector3.zero)
	if not hook(self, "Broken", { duration = self.stats.BrokenTime }) then
		self.rig:To(BROKEN_POSE, 0.25)
	end
	setState(self, "Broken", self.stats.BrokenTime)
	self.cb.onBroken()
end

-- `placed` is true when a finisher has already laid the body down.
local function die(self: Enemy, placed: boolean)
	self.health = 0
	sync(self)
	setState(self, "Dead")
	self.hum:Move(Vector3.zero)
	self.root.AssemblyLinearVelocity = Vector3.zero
	self.root.Anchored = true
	if not hook(self, "Death", {}) and not placed then
		local cf = self.root.CFrame
		self.model:PivotTo(cf * CFrame.new(0, -self.hum.HipHeight - self.root.Size.Y * 0.2, 0) * CFrame.Angles(math.rad(80), 0, 0))
	end
	self.cb.onDied()
end

-- Health reached the phase floor: freeze and hand over to the encounter.
local function gate(self: Enemy)
	local phase = self.phases:Current()
	self:EnterScripted()
	self.cb.onPhaseGate(phase)
end

-- `flow` is the fight's time scale (1 = normal); `dt` is already scaled by it.
function Enemy.Step(self: Enemy, dt: number, flow: number?)
	if self.state == "Dead" then
		return
	end
	self.rig:Step(dt)
	if self.state == "Scripted" then
		return -- a cutscene or brawl owns the body
	end
	if dt <= 0 then
		-- hit stop: everything frozen, the body included
		self.lunge.Enabled = false
		self.hum:Move(Vector3.zero)
		return
	end
	local scale = math.clamp(flow or 1, 0.05, 1)
	self.flow = scale
	local walk = self.stats.WalkSpeed * scale * (if self.phases:Current().Id=="LastToll" then 1.12 else 1)
	if math.abs(self.hum.WalkSpeed - walk) > 0.05 then
		self.hum.WalkSpeed = walk -- slow motion slows his feet too
	end
	walkCycle(self, dt)
	local now = os.clock()
	local s = self.stats

	-- Posture recovery, slower when hurt; none while broken.
	if self.state ~= "Broken" and now - self.lastPostureHit > s.PostureRegenDelay and self.posture > 0 then
		local hp = self.health / s.MaxHealth
		local rate = s.PostureRegenBase * (s.PostureRegenMinFactor + (1 - s.PostureRegenMinFactor) * hp) * self.regenScale
		self.posture = math.max(0, self.posture - rate * dt)
		-- replicate in steps, not every frame
		local shown = math.ceil(self.posture / POSTURE_STEP) * POSTURE_STEP
		if shown ~= self.postureShown then
			self.postureShown = shown
			self.model:SetAttribute("Posture", shown)
		end
	end

	-- The reel runs its course even with nobody to fight: the sword must come out.
	if self.state == "Reel" then
		self.hum:Move(Vector3.zero)
		self.timer -= dt
		if self.timer <= 0 then
			if not hook(self, "ReelEnd", { duration = 0.4 }) then
				self.rig:To(nil, 0.4)
			end
			setState(self, "Idle", idleTime(self))
			local onReelEnd = self.cb.onReelEnd
			if onReelEnd then
				onReelEnd()
			end
		end
		return
	end

	local target = self.cb.getTarget()
	if not target then
		if self.state ~= "Waiting" then
			setState(self, "Waiting")
			self.hum:Move(Vector3.zero)
			self.rig:To(nil, 0.6)
		end
		return
	end
	if self.state == "Waiting" then
		setState(self, "Idle", 1.2)
	end

	self.timer -= dt
	local dist = distanceTo(self, target)
	local state: State = self.state

	if state == "Idle" then
		self.hum.AutoRotate = false
		face(self, target)
		closeDistance(self,target,dist <= s.MidRange,dt)
		local context = self.cb.context
		local cap = Tactics.idleCap(self.phases:Current().Id, if context then context() else nil)
		if cap and self.timer > cap then
			self.timer = cap -- he does not wait while the player drinks
		end
		if self.timer <= 0 then
			local attack = chooseAttack(self, target, dist)
			if attack then
				self.attack = attack
				self.hitIndex = 1
				setState(self, "Approach", s.ApproachTimeout)
			else
				self.timer = 0.5 -- a phase with no attacks just watches
			end
		end
	elseif state == "Approach" then
		local attack = self.attack
		if not attack then
			setState(self, "Idle", 0.2)
			return
		end
		local reach = attack.Hits[1].Range + attack.Hits[1].Lunge * 0.8
		if dist <= reach * 0.8 then
			self.previousAttackId, self.lastAttackId = self.lastAttackId, attack.Id
			self.phaseAttacks += 1
			self.flinch = 0
			beginHit(self)
		elseif self.timer <= 0 then
			setState(self, "Idle", 0.2)
		else
			self.hum.AutoRotate = false
			face(self, target)
			closeDistance(self,target,false,dt)
		end
	elseif state == "Windup" then
		local attack = self.attack
		if not attack then
			setState(self, "Idle", 0.2)
			return
		end
		local hit = attack.Hits[self.hitIndex]
		if self.timer > 0.25 then
			face(self, target)
		elseif self.timer + dt > .25 then
			commit(self)
		end
		if self.timer <= 0.2 and not self.lunged and hit.Lunge > 0 then
			self.lunged = true
			-- Stop short of the player so the lunge closes distance without shoving them away.
			local step = math.clamp(dist - math.max(LUNGE_STOP, SPACING), 0, hit.Lunge)
			local dir = self.root.CFrame.LookVector * (step / 0.2)
			self.lungeVelocity = Vector2.new(dir.X, dir.Z)
		end
		if self.lunged and self.timer > 0 and dist <= SPACING then
			-- The player stepped in close: the lunge stops short (v09).
			self.lungeVelocity = Vector2.zero
		end
		if self.lunged and self.timer > 0 then
			-- (re)applied every step: hit stop switches it off, slow motion scales it
			self.lunge.PlaneVelocity = self.lungeVelocity * scale * Motion.lunge(1-self.timer/.2)
			self.lunge.Enabled = true
		end
		if self.timer <= 0 then
			self.lunge.Enabled = false
			local handled = AnimHooks.fire(self.model, AnimHooks.attack(self.def.Id, attack.Id), {
				phase = "Strike",
				duration = 0.14,
				hit = self.hitIndex,
			})
			if not handled then
				self.rig:To(hit.StrikePose, 0.07)
			end
			setState(self, "Strike", 0.14)
			self.cb.onImpact(attack, self.hitIndex, workspace:GetServerTimeNow(), self.root.CFrame)
		end
	elseif state == "Strike" then
		if self.timer <= 0 then
			local attack = self.attack
			if attack and self.hitIndex < #attack.Hits then
				self.hitIndex += 1
				beginHit(self)
			else
				local recovery = (if attack then attack.Recovery else 0.8) * self.speed
				setState(self, "Recovery", recovery)
				local handled = attack ~= nil
					and AnimHooks.fire(self.model, AnimHooks.attack(self.def.Id, attack.Id), { phase = "Recover", duration = recovery })
				if not handled then
					self.rig:To(nil, recovery * 0.9)
				end
			end
		end
	elseif state == "Recovery" or state == "Recoil" then
		if self.timer <= 0 then
			if not hook(self, "Idle", { duration = 0.3 }) then
				self.rig:To(nil, 0.3)
			end
			setState(self, "Idle", idleTime(self))
		end
	elseif state == "Broken" then
		self.hum:Move(Vector3.zero)
		if self.timer <= 0 then
			self.posture = 0
			self.model:SetAttribute("Posture", 0)
			if not hook(self, "BrokenEnd", { duration = 0.5 }) then
				self.rig:To(nil, 0.5)
			end
			setState(self, "Idle", 0.6)
		end
	end
end

-- After hit stop or slow motion, resend the telegraph so the client's
-- deflect clock stays true. `scale` is the current time scale.
function Enemy.Retelegraph(self: Enemy, scale: number?)
	local attack = self.attack
	if self.state == "Windup" and attack then
		local left = math.max(0, self.timer) / math.clamp(scale or 1, 0.05, 1)
		self.cb.onTelegraph(attack, self.hitIndex, workspace:GetServerTimeNow() + left)
	end
end

function Enemy.IsAlive(self: Enemy): boolean
	return self.state ~= "Dead"
end

function Enemy.IsBroken(self: Enemy): boolean
	return self.state == "Broken"
end

function Enemy.IsCounterOpen(self: Enemy): boolean
	return self.state == "Recoil"
end

function Enemy.IsScripted(self: Enemy): boolean
	return self.state == "Scripted"
end

-- Damage multiplier of the current phase for the boss's own hits.
function Enemy.DamageScale(self: Enemy): number
	return self.damageScale
end

function Enemy.AddPosture(self: Enemy, amount: number)
	if self.state == "Dead" or self.state == "Broken" or self.state == "Scripted" or amount <= 0 then
		return
	end
	if self.unbreakable then
		return -- his posture never fills in this phase
	end
	self.lastPostureHit = os.clock()
	self.posture = math.min(self.stats.MaxPosture, self.posture + amount)
	self.model:SetAttribute("Posture", self.posture)
	if self.posture >= self.stats.MaxPosture then
		breakPosture(self)
	end
end

function Enemy.TakeHit(self: Enemy, damage: number, posture: number)
	if self.state == "Dead" or self.state == "Scripted" then
		return
	end
	local toll = self.toll
	if toll then
		damage = Toll.limit(toll, self.health, damage) -- only a punch breaks a segment
	end
	local health, gated = self.phases:Damage(self.health, damage)
	self.health = health
	self.model:SetAttribute("Health", health)
	if gated then
		gate(self)
		return
	end
	if health <= 0 then
		die(self, false)
		return
	end
	self:AddPosture(posture)
end

-- A perfect deflect that interrupts the attack (its last hit, or mid-chain
-- for a precise deflect on a light boss) staggers him: counter window. The
-- length comes from his poise (shared/Combat/Stagger). Returns the seconds he
-- is open, 0 when he could not be staggered.
function Enemy.Recoil(self: Enemy, precise: boolean?): number
	if self.state == "Strike" or self.state == "Windup" or self.state == "Recovery" then
		local duration = Stagger.recoil(self.stats.CounterTime, self.poise, precise == true)
		if not hook(self, "Recoil", { duration = duration }) then
			self.rig:To(RECOIL_POSE, 0.12)
		end
		self.flinch = 0
		setState(self, "Recoil", duration)
		return duration
	end
	return 0
end

-- A deflect that did not interrupt the chain: the next wind-up is `seconds`
-- longer. If that wind-up has already begun, its telegraph is sent again so
-- the client's deflect clock stays true.
function Enemy.Flinch(self: Enemy, seconds: number)
	if seconds <= 0 or self.state == "Dead" or self.state == "Scripted" or self.state == "Broken" then
		return
	end
	if self.state == "Windup" then
		self.timer += seconds
		self:Retelegraph(self.flow)
	elseif self.state == "Strike" then
		self.flinch += seconds
	end
end

-- He could bring his blade up: not attacking, recovering, staggered or broken.
function Enemy.IsNeutral(self: Enemy): boolean
	return self.state == "Idle" or self.state == "Approach"
end

-- He turned a blow (shared/Combat/BossGuard): it costs him `posture` only,
-- and his answer comes within `riposte` seconds.
function Enemy.Guard(self: Enemy, posture: number, riposte: number)
	if not self:IsNeutral() then
		return
	end
	self:AddPosture(posture)
	if self.state == "Idle" then
		self.timer = math.min(self.timer, riposte)
	end
end

-- Effective poise: Stats.Poise times the phase's multiplier.
function Enemy.Poise(self: Enemy): number
	return self.poise
end

-- Attacks started in the current phase (resets with the phase and on retry).
function Enemy.PhaseAttacks(self: Enemy): number
	return self.phaseAttacks
end

function Enemy.IsReeling(self: Enemy): boolean
	return self.state == "Reel"
end

function Enemy.IsUnbreakable(self: Enemy): boolean
	return self.unbreakable
end

-- Toll punches landed and needed in this phase (0, 0 outside a toll phase).
function Enemy.Tolls(self: Enemy): (number, number)
	local toll = self.toll
	if toll then
		return toll.tolls, toll.count
	end
	return 0, 0
end

-- A toll slash is lodged in him: he reels for `seconds` (fight time). Any
-- attack in progress is cut; no attacks and no turning until it ends, then
-- onReelEnd. False when he cannot reel (dead or scripted).
function Enemy.Reel(self: Enemy, seconds: number): boolean
	if self.state == "Dead" or self.state == "Scripted" then
		return false
	end
	self.attack = nil
	self.lunged = false
	self.lunge.Enabled = false
	self.turn.Enabled = false
	self.hum.AutoRotate = false
	self.hum:Move(Vector3.zero)
	self.flinch = 0
	self.steer = Vector3.zero
	if not hook(self, "Reel", { duration = seconds }) then
		self.rig:To(RECOIL_POSE, 0.15)
	end
	setState(self, "Reel", math.max(0, seconds))
	return true
end

-- A toll punch: the count rises by one and his health drops to the next
-- segment edge; the last punch takes him to the phase floor, which gates the
-- phase (its exit runs). Returns the count, the count needed and whether this
-- punch ended the phase.
function Enemy.TollPunch(self: Enemy): (number, number, boolean)
	local toll = self.toll
	if not toll or self.state == "Dead" or self.state == "Scripted" or Toll.done(toll) then
		local count, of = self:Tolls()
		return count, of, false
	end
	local target = Toll.punch(toll)
	self.model:SetAttribute("Tolls", toll.tolls)
	local amount = math.max(self.health - target, 1e-3)
	local health, gated = self.phases:Damage(self.health, amount)
	self.health = health
	self.model:SetAttribute("Health", health)
	if gated then
		gate(self)
	elseif health <= 0 then
		die(self, false)
	else
		-- Each wound makes him more desperate: quicker blows, shorter rests.
		self.speed *= Config.Toll.RushSpeed
		self.idleScale *= Config.Toll.RushIdle
	end
	return toll.tolls, toll.count, gated
end

-- Debug: straight to the current phase floor, past any toll segments.
function Enemy.ForceGate(self: Enemy)
	if self.state == "Dead" or self.state == "Scripted" then
		return
	end
	local health, gated = self.phases:Damage(self.health, self.stats.MaxHealth * 2)
	self.health = health
	self.model:SetAttribute("Health", health)
	if gated then
		gate(self)
	elseif health <= 0 then
		die(self, false)
	end
end

-- Hold him idle for at least `seconds` (the player just rose).
function Enemy.Hold(self: Enemy, seconds: number)
	if self.state == "Waiting" or self.state == "Idle" or self.state == "Approach" then
		self.attack = nil
		self.hum:Move(Vector3.zero)
		setState(self, "Idle", math.max(if self.state == "Idle" then self.timer else 0, seconds))
	end
end

function Enemy.Crit(self: Enemy): boolean
	if self.state ~= "Broken" or self.unbreakable then
		return false
	end
	local health, gated = self.phases:Damage(self.health, self.stats.MaxHealth * self.stats.CritFraction)
	self.health = health
	self.posture = 0
	sync(self)
	if gated then
		gate(self)
	elseif health <= 0 then
		die(self, false)
	else
		self.rig:To(nil, 0.6)
		setState(self, "Recovery", 1.3)
	end
	return true
end

-- Scripted sequences ---------------------------------------------------------

-- Freeze the AI; a cutscene or brawl now owns the body.
function Enemy.EnterScripted(self: Enemy)
	if self.state == "Dead" then
		return
	end
	self.attack = nil
	self.lunge.Enabled=false
	self.hum.AutoRotate = false
	self.hum:Move(Vector3.zero)
	self.posture = 0
	self.flinch = 0
	self.walkAmount = 0
	for name in self.rig.legs do self.rig:SetLeg(name,CFrame.identity) end
	setState(self, "Scripted")
	self.model:SetAttribute("Posture", 0)
	self.rig:To(nil, 0.3)
end

-- Hand the body back to the AI after `idle` seconds of standing.
function Enemy.ExitScripted(self: Enemy, idle: number)
	if self.state ~= "Scripted" then
		return
	end
	self.root.Anchored = false
	self.root.AssemblyLinearVelocity = Vector3.zero
	self.root.AssemblyAngularVelocity = Vector3.zero
	claim(self.root)
	self.lastPostureHit = os.clock()
	self.rig:To(nil, 0.3)
	setState(self, "Idle", idle)
end

-- Take simulation of the body back after something else anchored it.
function Enemy.Claim(self: Enemy)
	claim(self.root)
end

-- Damage dealt by a brawl beat. Held at the phase floor; never kills.
function Enemy.ScriptDamage(self: Enemy, amount: number)
	if self.state == "Dead" or amount <= 0 then
		return
	end
	self.health = math.max(math.max(1, self.phases:FloorHealth()), self.health - amount)
	self.model:SetAttribute("Health", self.health)
end

-- A failed finisher: the boss gets some health back and the phase resumes.
function Enemy.Recover(self: Enemy, fraction: number)
	if self.state == "Dead" then
		return
	end
	self.health = math.min(self.phases:CeilingHealth(), self.health + self.stats.MaxHealth * math.clamp(fraction, 0, 1))
	self.model:SetAttribute("Health", self.health)
	self.phases:Release()
end

-- The finishing blow. `placed` = the body is already lying where it fell.
function Enemy.Kill(self: Enemy, placed: boolean)
	if self.state ~= "Dead" then
		die(self, placed)
	end
end

-- Move to the next phase (after the scripted exit). nil when there is none.
function Enemy.AdvancePhase(self: Enemy): BossPhases.Phase?
	local nextPhase = self.phases:Advance()
	if nextPhase then
		applyPhase(self)
		hook(self, "PhaseChange", {})
		local onPhaseBegin = self.cb.onPhaseBegin
		if onPhaseBegin then
			onPhaseBegin(nextPhase)
		end
	end
	return nextPhase
end

function Enemy.Phase(self: Enemy): BossPhases.Phase
	return self.phases:Current()
end

function Enemy.PhaseIndex(self: Enemy): number
	return self.phases:Index()
end

-- Back to the spawn at the start of `phaseIndex` (1 = the whole fight again).
function Enemy.Reset(self: Enemy, phaseIndex: number?)
	self.root.Anchored = false
	self.lunge.Enabled = false
	self.rig:Reset()
	self.phases:Reset(phaseIndex)
	applyPhase(self)
	self.health = self.phases:CeilingHealth()
	self.posture = 0
	self.attack = nil
	self.lastAttackId, self.previousAttackId = "", ""
	self.turn.Enabled = false
	self.steer,self.decision=Vector3.zero,0
	hook(self,"Idle",{})
	self.forceNext = nil
	self.model:PivotTo(spawnPivot(self.hum, self.root))
	self.root.AssemblyLinearVelocity = Vector3.zero
	self.root.AssemblyAngularVelocity = Vector3.zero
	claim(self.root)
	setState(self, "Idle", 2.0)
	sync(self)
	local onPhaseBegin = self.cb.onPhaseBegin
	if onPhaseBegin then
		onPhaseBegin(self.phases:Current())
	end
end

function Enemy.Destroy(self: Enemy)
	setState(self, "Dead")
	self.model:Destroy()
end

return Enemy
