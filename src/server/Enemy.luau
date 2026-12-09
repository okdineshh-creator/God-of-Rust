--!strict
-- A boss fighter: a scaled R15 stand-in driven by a data-driven state machine
-- (Idle -> Approach -> Windup -> Strike -> ... -> Recovery), plus Recoil
-- (counter window after a perfect deflect), Broken (posture broken, critical
-- strike open), Waiting (player dead), Scripted (a cutscene or brawl owns the
-- body) and Dead.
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
local AnimHooks = require(Shared:WaitForChild("AnimHooks"))
local Attacks = require(Shared:WaitForChild("EnemyAttacks"))
local BossPhases = require(Shared:WaitForChild("Combat"):WaitForChild("BossPhases"))
local BossTypes = require(Shared:WaitForChild("Bosses"):WaitForChild("Types"))
local Rig = require(Shared:WaitForChild("Rig"))
local Arena = require(script.Parent:WaitForChild("Arena"))
local Mannequin = require(script.Parent:WaitForChild("Mannequin"))

export type Callbacks = {
	getTarget: () -> BasePart?, -- player's root, nil when dead or missing
	onTelegraph: (attack: Attacks.Attack, hitIndex: number, impact: number) -> (),
	onImpact: (attack: Attacks.Attack, hitIndex: number, impact: number, origin: CFrame) -> (),
	onBroken: () -> (),
	onDied: () -> (),
	onPhaseGate: (phase: BossPhases.Phase) -> (), -- health reached the phase floor
}

export type State =
	"Idle"
	| "Approach"
	| "Windup"
	| "Strike"
	| "Recovery"
	| "Recoil"
	| "Broken"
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
	lunged: boolean,
	moveTick: number,
	walkPhase: number,
	walkAmount: number,
	forceNext: string?, -- debug / scripted override for the next attack
	speed: number, -- phase multipliers
	idleScale: number,
	damageScale: number,
	regenScale: number,
}

export type Enemy = typeof(setmetatable({} :: Fields, Enemy))

-- The tag the client uses to find the boss model.
Enemy.Tag = "GOR_Boss"

local RECOIL_POSE = { RightShoulder = { 120, -40, 0 }, LeftShoulder = { 60, 30, 0 }, Waist = { 25, 0, 0 } }
local BROKEN_POSE = { RightShoulder = { -8, 0, 0 }, LeftShoulder = { -8, 0, 0 }, Waist = { -38, 0, 0 } }

-- Iron over the mannequin. Vane: chest plate, low shoulder plates (the line
-- from ear to collar stays visible), cloth tabard and a belt with a cluster
-- of mismatched household keys at one hip. Grell: a guard's full harness,
-- heavier shoulders and greaves, no cloth, no keys.
local function armor(model: Model, style: string)
	local group = model:FindFirstChild("Body")
	if not group then
		return
	end
	local iron = if style == "Grell" then Color3.fromRGB(66, 62, 58) else Color3.fromRGB(58, 56, 54)
	local function add(hostName: string, size: Vector3, offset: CFrame, color: Color3, mat: Enum.Material, round: boolean?)
		local host = model:FindFirstChild(hostName)
		if not host or not host:IsA("BasePart") then
			return
		end
		local p = Instance.new("Part")
		p.Name = "Armor_" .. hostName
		p.Size = size
		p.Color = color
		p.Material = mat
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		if round then
			local m = Instance.new("SpecialMesh")
			m.MeshType = Enum.MeshType.Sphere
			m.Parent = p
		end
		p.CFrame = host.CFrame * offset
		local w = Instance.new("Weld")
		w.Part0 = host
		w.Part1 = p
		w.C0 = offset
		w.Parent = p
		p.Parent = group
	end
	local function sizeOf(name: string): Vector3
		local part = model:FindFirstChild(name)
		return if part and part:IsA("BasePart") then part.Size else Vector3.one
	end
	local ut = sizeOf("UpperTorso")
	local lt = sizeOf("LowerTorso")
	add("UpperTorso", Vector3.new(ut.X * 1.0, ut.Y * 0.8, ut.Z * 1.02), CFrame.new(0, 0, -ut.Z * 0.02), iron, Enum.Material.CorrodedMetal, true)
	local shoulder = if style == "Grell" then 0.6 else 0.42
	for _, side in { "Right", "Left" } do
		local arm = sizeOf(side .. "UpperArm")
		add(side .. "UpperArm", arm * Vector3.new(1.05, shoulder, 1.05), CFrame.new(0, arm.Y * 0.18, 0), iron, Enum.Material.CorrodedMetal, true)
	end
	add("LowerTorso", Vector3.new(lt.X * 1.02, lt.Y * 0.32, lt.Z * 0.96), CFrame.new(0, lt.Y * 0.35, 0), Color3.fromRGB(40, 30, 22), Enum.Material.Leather, true)
	if style == "Grell" then
		for _, side in { "Right", "Left" } do
			local shin = sizeOf(side .. "LowerLeg")
			add(side .. "LowerLeg", shin * Vector3.new(0.86, 0.8, 0.86), CFrame.new(0, 0, -shin.Z * 0.06), iron, Enum.Material.CorrodedMetal, true)
			local fore = sizeOf(side .. "LowerArm")
			add(side .. "LowerArm", fore * Vector3.new(0.78, 0.7, 0.78), CFrame.new(), iron, Enum.Material.CorrodedMetal, true)
		end
		add("LowerTorso", Vector3.new(lt.X * 0.98, lt.Y * 1.3, lt.Z * 0.94), CFrame.new(0, -lt.Y * 0.35, 0), iron, Enum.Material.CorrodedMetal, true) -- fauld
		return
	end
	for _, z in { -1, 1 } do
		add("LowerTorso", Vector3.new(lt.X * 0.7, lt.Y * 2.4, 0.12), CFrame.new(0, -lt.Y * 1.0, z * lt.Z * 0.48), Color3.fromRGB(70, 22, 18), Enum.Material.Fabric)
	end
	local keyColors = { Color3.fromRGB(150, 120, 60), Color3.fromRGB(110, 105, 100), Color3.fromRGB(130, 80, 50), Color3.fromRGB(90, 88, 84) }
	add("LowerTorso", Vector3.new(0.45, 0.45, 0.08), CFrame.new(lt.X * 0.5, lt.Y * 0.1, -lt.Z * 0.1), Color3.fromRGB(80, 78, 74), Enum.Material.Metal, true) -- key ring
	for i, c in keyColors do
		add(
			"LowerTorso",
			Vector3.new(0.12, 0.55 + i * 0.05, 0.05),
			CFrame.new(lt.X * 0.52, lt.Y * (-0.1 - i * 0.04), -lt.Z * (0.2 - i * 0.08)) * CFrame.Angles(0, 0, math.rad(-20 + i * 12)),
			c,
			Enum.Material.Metal
		)
	end
end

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
	Mannequin.dress(model, Mannequin.Specs[def.Mannequin] or Mannequin.Vane)
	armor(model, def.Mannequin)
	local hand = model:FindFirstChild("RightHand")
	if hand and hand:IsA("BasePart") then
		Arena.attachSword(hand, def.Weapon)
	end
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

local function sync(self: Enemy)
	local m = self.model
	m:SetAttribute("Health", self.health)
	m:SetAttribute("MaxHealth", self.stats.MaxHealth)
	m:SetAttribute("Posture", self.posture)
	m:SetAttribute("MaxPosture", self.stats.MaxPosture)
	m:SetAttribute("State", self.state)
end

local function setState(self: Enemy, state: State, timer: number?)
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
	self.model:SetAttribute("Phase", phase.Id)
	self.model:SetAttribute("PhaseIndex", self.phases:Index())
end

local function idleTime(self: Enemy): number
	local s = self.stats
	return (s.IdleMin + math.random() * (s.IdleMax - s.IdleMin)) * self.idleScale
end

function Enemy.new(def: BossTypes.Definition, callbacks: Callbacks): Enemy
	local model, root, hum = buildModel(def)

	-- Planar velocity for lunges, off unless striking.
	local att = Instance.new("Attachment")
	att.Name = "LungeAttachment"
	att.Parent = root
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
		lunged = false,
		moveTick = 0,
		walkPhase = 0,
		walkAmount = 0,
		forceNext = nil,
		speed = 1,
		idleScale = 1,
		damageScale = 1,
		regenScale = 1,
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

local function face(self: Enemy, target: BasePart, maxTurn: number?)
	local pos = self.root.Position
	local to = target.Position - pos
	to = Vector3.new(to.X, 0, to.Z)
	if to.Magnitude < 0.1 then
		return
	end
	local want = CFrame.lookAt(pos, pos + to)
	if maxTurn then
		local look = self.root.CFrame.LookVector
		local angle = math.acos(math.clamp(look:Dot(to.Unit), -1, 1))
		if angle > maxTurn then
			want = self.root.CFrame:Lerp(want, maxTurn / angle)
			want = CFrame.lookAt(pos, pos + Vector3.new(want.LookVector.X, 0, want.LookVector.Z))
		end
	end
	self.root.CFrame = want
end

local function chooseAttack(self: Enemy, dist: number): Attacks.Attack?
	local list = self.attackList
	if #list == 0 then
		return nil
	end
	local forcedId = self.forceNext
	if forcedId then -- debug / scripted override
		self.forceNext = nil
		local forced = Attacks.ById[forcedId]
		if forced then
			return forced
		end
	end
	local s = self.stats
	local total = 0
	local weights: { number } = {}
	for i, attack in list do
		local w: number
		if dist <= s.CloseRange then
			w = attack.Weights.Close
		elseif dist <= s.MidRange then
			w = attack.Weights.Mid
		else
			-- far: prefer attacks built to cross the gap, else pick as if mid and approach
			w = if attack.Weights.Far > 0 then attack.Weights.Far else attack.Weights.Mid * 0.6
		end
		if attack.Id == self.lastAttackId then
			w *= 0.4 -- avoid repeating the same move back to back
		end
		weights[i] = w
		total += w
	end
	local roll = math.random() * total
	for i, attack in list do
		roll -= weights[i]
		if roll <= 0 then
			return attack
		end
	end
	return list[1]
end

local function beginHit(self: Enemy)
	local attack = self.attack
	if not attack then
		return
	end
	local hit = attack.Hits[self.hitIndex]
	local windup = hit.Windup * self.speed
	self.hum.AutoRotate = false
	self.hum:Move(Vector3.zero)
	self.lunged = false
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
	local v = self.root.AssemblyLinearVelocity
	local speed = Vector3.new(v.X, 0, v.Z).Magnitude
	local want = math.clamp(speed / self.stats.WalkSpeed, 0, 1)
	self.walkAmount += (want - self.walkAmount) * (1 - math.exp(-10 * dt))
	self.walkPhase += dt * speed * 0.55
	local a = self.walkAmount
	local swing = math.sin(self.walkPhase) * math.rad(32) * a
	local knee = math.rad(28) * a
	local rig = self.rig
	rig:SetLeg("RightHip", CFrame.Angles(swing, 0, 0))
	rig:SetLeg("LeftHip", CFrame.Angles(-swing, 0, 0))
	rig:SetLeg("RightKnee", CFrame.Angles(-knee * math.max(0, math.sin(self.walkPhase + 1.2)), 0, 0))
	rig:SetLeg("LeftKnee", CFrame.Angles(-knee * math.max(0, -math.sin(self.walkPhase + 1.2)), 0, 0))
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
	local walk = self.stats.WalkSpeed * scale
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
		face(self, target, s.TurnRate * dt)
		if dist > s.MidRange then
			self.hum:MoveTo(target.Position)
		else
			self.hum:Move(Vector3.zero)
		end
		if self.timer <= 0 then
			local attack = chooseAttack(self, dist)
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
			self.lastAttackId = attack.Id
			beginHit(self)
		elseif self.timer <= 0 then
			setState(self, "Idle", 0.2)
		else
			self.hum.AutoRotate = true
			self.moveTick -= dt
			if self.moveTick <= 0 then
				self.moveTick = 0.15
				self.hum:MoveTo(target.Position)
			end
		end
	elseif state == "Windup" then
		local attack = self.attack
		if not attack then
			setState(self, "Idle", 0.2)
			return
		end
		local hit = attack.Hits[self.hitIndex]
		if self.timer > 0.25 then
			face(self, target, s.TurnRate * dt) -- track until the last 0.25 s, then commit
		end
		if self.timer <= 0.2 and not self.lunged and hit.Lunge > 0 then
			self.lunged = true
			-- Stop short of the player so the lunge closes distance without shoving them away.
			local step = math.clamp(dist - 3.5, 0, hit.Lunge)
			local dir = self.root.CFrame.LookVector * (step / 0.2)
			self.lungeVelocity = Vector2.new(dir.X, dir.Z)
		end
		if self.lunged and self.timer > 0 then
			-- (re)applied every step: hit stop switches it off, slow motion scales it
			self.lunge.PlaneVelocity = self.lungeVelocity * scale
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

-- Perfect deflect on the attack's last hit staggers the boss: counter window.
function Enemy.Recoil(self: Enemy)
	if self.state == "Strike" or self.state == "Windup" or self.state == "Recovery" then
		if not hook(self, "Recoil", { duration = self.stats.CounterTime }) then
			self.rig:To(RECOIL_POSE, 0.12)
		end
		setState(self, "Recoil", self.stats.CounterTime)
	end
end

function Enemy.Crit(self: Enemy): boolean
	if self.state ~= "Broken" then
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
	self.hum.AutoRotate = false
	self.hum:Move(Vector3.zero)
	self.posture = 0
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
	self.lastAttackId = ""
	self.forceNext = nil
	self.model:PivotTo(spawnPivot(self.hum, self.root))
	self.root.AssemblyLinearVelocity = Vector3.zero
	self.root.AssemblyAngularVelocity = Vector3.zero
	claim(self.root)
	setState(self, "Idle", 2.0)
	sync(self)
end

function Enemy.Destroy(self: Enemy)
	setState(self, "Dead")
	self.model:Destroy()
end

return Enemy
