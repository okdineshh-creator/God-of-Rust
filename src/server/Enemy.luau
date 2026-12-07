--!strict
-- The Cave Warden: a scaled R15 placeholder driven by a data-driven state
-- machine (Idle -> Approach -> Windup -> Strike -> ... -> Recovery), plus
-- Recoil (counter window after a perfect deflect), Broken (posture broken,
-- critical strike open), Waiting (player dead) and Dead.
-- All timers run on a scaled clock so hit stop can freeze the fighter.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Attacks = require(Shared:WaitForChild("EnemyAttacks"))
local Rig = require(Shared:WaitForChild("Rig"))
local Arena = require(script.Parent:WaitForChild("Arena"))

local E = Config.Enemy

export type Callbacks = {
	getTarget: () -> BasePart?, -- player's root, nil when dead or missing
	onTelegraph: (attack: Attacks.Attack, hitIndex: number, impact: number) -> (),
	onImpact: (attack: Attacks.Attack, hitIndex: number, impact: number, origin: CFrame) -> (),
	onBroken: () -> (),
	onDied: () -> (),
}

local Enemy = {}
Enemy.__index = Enemy

local RECOIL_POSE = { RightShoulder = { 120, -40, 0 }, LeftShoulder = { 60, 30, 0 }, Waist = { 25, 0, 0 } }
local BROKEN_POSE = { RightShoulder = { -8, 0, 0 }, LeftShoulder = { -8, 0, 0 }, Waist = { -38, 0, 0 } }

local function armor(model: Model)
	-- Pieces live in a sub-model: parts parented straight to the character get
	-- rescaled by the Humanoid after ScaleTo (they came out 1.65x too big).
	local group = Instance.new("Model")
	group.Name = "Armor"
	group.Parent = model
	local plate = Color3.fromRGB(78, 76, 74)
	local function add(partName: string, size: Vector3, offset: CFrame, color: Color3?, mat: Enum.Material?)
		local host = model:FindFirstChild(partName) :: BasePart?
		if not host then
			return
		end
		local p = Instance.new("Part")
		p.Name = "Armor_" .. partName
		p.Size = size
		p.Color = color or plate
		p.Material = mat or Enum.Material.CorrodedMetal
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.CFrame = host.CFrame * offset
		local w = Instance.new("Weld")
		w.Part0 = host
		w.Part1 = p
		w.C0 = offset
		w.Parent = p
		p.Parent = group
	end
	local head = model:FindFirstChild("Head") :: BasePart
	local torso = model:FindFirstChild("UpperTorso") :: BasePart
	local s = head.Size.Y / 1.2
	-- Bare head (owner note): long ponytail down the back, moustache and a
	-- pointed French beard that leaves the cheeks and jaw line visible.
	local hair = Color3.fromRGB(26, 20, 17)
	local hx, hy, hz = head.Size.X, head.Size.Y, head.Size.Z
	add("Head", Vector3.new(hx * 1.04, hy * 0.3, hz * 1.06), CFrame.new(0, hy * 0.38, 0.02 * s), hair, Enum.Material.Fabric)
	add("Head", Vector3.new(hx * 1.04, hy * 0.55, 0.12 * s), CFrame.new(0, hy * 0.12, hz * 0.5), hair, Enum.Material.Fabric) -- back of the scalp
	add("Head", Vector3.new(0.3, 0.26, 0.3) * s, CFrame.new(0, hy * 0.52, hz * 0.32), hair, Enum.Material.Fabric) -- tie
	local tail = {
		{ Vector3.new(0.26, 0.62, 0.2), CFrame.new(0, hy * 0.25, hz * 0.62) * CFrame.Angles(math.rad(-12), 0, 0) },
		{ Vector3.new(0.22, 0.7, 0.17), CFrame.new(0, -hy * 0.3, hz * 0.72) * CFrame.Angles(math.rad(-6), 0, 0) },
		{ Vector3.new(0.17, 0.7, 0.14), CFrame.new(0, -hy * 0.85, hz * 0.76) },
		{ Vector3.new(0.11, 0.5, 0.1), CFrame.new(0, -hy * 1.32, hz * 0.76) },
	}
	for _, seg in tail do
		add("Head", seg[1] * s, seg[2], hair, Enum.Material.Fabric)
	end
	add("Head", Vector3.new(0.62, 0.08, 0.06) * s, CFrame.new(0, -hy * 0.1, -hz * 0.52) * CFrame.Angles(0, 0, 0), hair, Enum.Material.Fabric) -- moustache
	add("Head", Vector3.new(0.34, 0.26, 0.1) * s, CFrame.new(0, -hy * 0.42, -hz * 0.5), hair, Enum.Material.Fabric) -- chin beard
	add("Head", Vector3.new(0.18, 0.22, 0.09) * s, CFrame.new(0, -hy * 0.62, -hz * 0.48), hair, Enum.Material.Fabric) -- point
	add("Head", Vector3.new(0.08, 0.14, 0.08) * s, CFrame.new(0, -hy * 0.78, -hz * 0.46), hair, Enum.Material.Fabric) -- tip
	add("UpperTorso", torso.Size * Vector3.new(1.06, 0.9, 1.12), CFrame.new(0, torso.Size.Y * 0.04, 0))
	local lower = model:FindFirstChild("LowerTorso") :: BasePart
	-- Cloth tabard hanging to the knees, front and back.
	for _, z in { -1, 1 } do
		add(
			"LowerTorso",
			Vector3.new(lower.Size.X * 0.7, lower.Size.Y * 2.2, 0.08 * s),
			CFrame.new(0, -lower.Size.Y * 0.9, z * lower.Size.Z * 0.55),
			Color3.fromRGB(70, 22, 18),
			Enum.Material.Fabric
		)
	end
	add("LowerTorso", lower.Size * Vector3.new(1.08, 0.35, 1.1), CFrame.new(0, lower.Size.Y * 0.2, 0), Color3.fromRGB(40, 30, 22), Enum.Material.Leather)
	for _, side in { "Right", "Left" } do
		local arm = model:FindFirstChild(side .. "UpperArm") :: BasePart
		add(side .. "UpperArm", arm.Size * Vector3.new(1.6, 0.6, 1.5), CFrame.new(0, arm.Size.Y * 0.3, 0))
	end
end

local function buildModel(): Model
	local desc = Instance.new("HumanoidDescription")
	local skin = Color3.fromRGB(150, 108, 82)
	desc.HeadColor = skin
	desc.LeftArmColor = skin
	desc.RightArmColor = skin
	desc.TorsoColor = Color3.fromRGB(40, 38, 36)
	desc.LeftLegColor = Color3.fromRGB(34, 32, 30)
	desc.RightLegColor = Color3.fromRGB(34, 32, 30)
	local model = Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	model.Name = "CaveWarden"
	local animate = model:FindFirstChild("Animate")
	if animate then
		animate:Destroy()
	end
	model:ScaleTo(E.Scale)
	local hum = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.BreakJointsOnDeath = false
	hum.WalkSpeed = E.WalkSpeed
	hum:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
	armor(model)
	Arena.attachSword(model:FindFirstChild("RightHand") :: BasePart, "Great")
	return model
end

function Enemy.new(callbacks: Callbacks)
	local model = buildModel()
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	local hum = model:FindFirstChildOfClass("Humanoid") :: Humanoid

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

	local self = setmetatable({
		model = model,
		root = root,
		hum = hum,
		lunge = lunge,
		cb = callbacks,
		rig = nil :: any,
		health = E.MaxHealth,
		posture = 0,
		lastPostureHit = 0,
		state = "Idle",
		timer = 1.5,
		attack = nil :: Attacks.Attack?,
		hitIndex = 1,
		lastAttackId = "",
		lunged = false,
		stopUntil = 0,
		moveTick = 0,
	}, Enemy)

	model:PivotTo(Arena.EnemySpawn + Vector3.new(0, hum.HipHeight + root.Size.Y / 2, 0))
	model.Parent = workspace
	root:SetNetworkOwner(nil)
	self.rig = Rig.new(model)
	self.walkPhase = 0
	self.walkAmount = 0
	self:_sync()
	return self
end

function Enemy._sync(self: any)
	local m = self.model
	m:SetAttribute("Health", self.health)
	m:SetAttribute("MaxHealth", E.MaxHealth)
	m:SetAttribute("Posture", self.posture)
	m:SetAttribute("MaxPosture", E.MaxPosture)
	m:SetAttribute("State", self.state)
	m:SetAttribute("DisplayName", E.Name)
end

function Enemy._setState(self: any, state: string, timer: number?)
	self.state = state
	self.timer = timer or 0
	self.lunge.Enabled = false
	self.model:SetAttribute("State", state)
end

function Enemy._distance(self: any, target: BasePart): number
	local d = target.Position - self.root.Position
	return Vector3.new(d.X, 0, d.Z).Magnitude
end

function Enemy._face(self: any, target: BasePart, maxTurn: number?)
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

function Enemy._chooseAttack(self: any, dist: number): Attacks.Attack
	if self.forceNext then -- debug / scripted override
		local forced = Attacks.ById[self.forceNext]
		self.forceNext = nil
		if forced then
			return forced
		end
	end
	local band = if dist <= E.CloseRange then "Close" elseif dist <= E.MidRange then "Mid" else "Far"
	local total, weights = 0, {}
	for i, attack in Attacks.List do
		local w = (attack.Weights :: any)[band]
		if band == "Far" then
			w = (attack.Weights :: any).Mid -- far: pick as if mid, then approach
		end
		if attack.Id == self.lastAttackId then
			w *= 0.4 -- avoid repeating the same move back to back
		end
		weights[i] = w
		total += w
	end
	local roll = math.random() * total
	for i, attack in Attacks.List do
		roll -= weights[i]
		if roll <= 0 then
			return attack
		end
	end
	return Attacks.List[1]
end

function Enemy._beginHit(self: any)
	local attack = self.attack :: Attacks.Attack
	local hit = attack.Hits[self.hitIndex]
	self.hum.AutoRotate = false
	self.hum:Move(Vector3.zero)
	self.lunged = false
	self:_setState("Windup", hit.Windup)
	self.rig:To(hit.WindupPose, hit.Windup * 0.85)
	self.cb.onTelegraph(attack, self.hitIndex, workspace:GetServerTimeNow() + hit.Windup)
end

function Enemy.Step(self: any, dt: number)
	if self.state == "Dead" then
		return
	end
	self.rig:Step(dt)
	if dt <= 0 then
		return -- hit stop: everything frozen
	end
	self:_walkCycle(dt)
	local now = os.clock()

	-- Posture recovery, slower when hurt; none while broken.
	if self.state ~= "Broken" and now - self.lastPostureHit > E.PostureRegenDelay and self.posture > 0 then
		local hp = self.health / E.MaxHealth
		local rate = E.PostureRegenBase * (E.PostureRegenMinFactor + (1 - E.PostureRegenMinFactor) * hp)
		self.posture = math.max(0, self.posture - rate * dt)
		self.model:SetAttribute("Posture", self.posture)
	end

	local target = self.cb.getTarget()
	if not target then
		if self.state ~= "Waiting" then
			self:_setState("Waiting")
			self.hum:Move(Vector3.zero)
			self.rig:To(nil, 0.6)
		end
		return
	end
	if self.state == "Waiting" then
		self:_setState("Idle", 1.2)
	end

	self.timer -= dt
	local dist = self:_distance(target)
	local state = self.state

	if state == "Idle" then
		self.hum.AutoRotate = false
		self:_face(target, E.TurnRate * dt)
		if dist > E.MidRange then
			self.hum:MoveTo(target.Position)
		else
			self.hum:Move(Vector3.zero)
		end
		if self.timer <= 0 then
			self.attack = self:_chooseAttack(dist)
			self.hitIndex = 1
			self:_setState("Approach", E.ApproachTimeout)
		end
	elseif state == "Approach" then
		local attack = self.attack :: Attacks.Attack
		local reach = attack.Hits[1].Range + attack.Hits[1].Lunge * 0.8
		if dist <= reach * 0.8 then
			self.lastAttackId = attack.Id
			self:_beginHit()
		elseif self.timer <= 0 then
			self:_setState("Idle", 0.2)
		else
			self.hum.AutoRotate = true
			self.moveTick -= dt
			if self.moveTick <= 0 then
				self.moveTick = 0.15
				self.hum:MoveTo(target.Position)
			end
		end
	elseif state == "Windup" then
		local attack = self.attack :: Attacks.Attack
		local hit = attack.Hits[self.hitIndex]
		if self.timer > 0.25 then
			self:_face(target, E.TurnRate * dt) -- track until the last 0.25 s, then commit
		end
		if self.timer <= 0.2 and not self.lunged and hit.Lunge > 0 then
			self.lunged = true
			-- Stop short of the player so the lunge closes distance without shoving them away.
			local step = math.clamp(dist - 3.5, 0, hit.Lunge)
			local dir = self.root.CFrame.LookVector * (step / 0.2)
			self.lunge.PlaneVelocity = Vector2.new(dir.X, dir.Z)
			self.lunge.Enabled = true
		end
		if self.timer <= 0 then
			self.lunge.Enabled = false
			self.rig:To(hit.StrikePose, 0.07)
			self:_setState("Strike", 0.14)
			self.cb.onImpact(attack, self.hitIndex, workspace:GetServerTimeNow(), self.root.CFrame)
		end
	elseif state == "Strike" then
		if self.timer <= 0 then
			local attack = self.attack :: Attacks.Attack
			if self.hitIndex < #attack.Hits then
				self.hitIndex += 1
				self:_beginHit()
			else
				self:_setState("Recovery", attack.Recovery)
				self.rig:To(nil, attack.Recovery * 0.9)
			end
		end
	elseif state == "Recovery" or state == "Recoil" then
		if self.timer <= 0 then
			self.rig:To(nil, 0.3)
			self:_setState("Idle", E.IdleMin + math.random() * (E.IdleMax - E.IdleMin))
		end
	elseif state == "Broken" then
		self.hum:Move(Vector3.zero)
		if self.timer <= 0 then
			self.posture = 0
			self.model:SetAttribute("Posture", 0)
			self.rig:To(nil, 0.5)
			self:_setState("Idle", 0.6)
		end
	end
end

-- Procedural stride so the grey-box Warden doesn't slide (no animation assets yet).
function Enemy._walkCycle(self: any, dt: number)
	local v = self.root.AssemblyLinearVelocity
	local speed = Vector3.new(v.X, 0, v.Z).Magnitude
	local want = math.clamp(speed / E.WalkSpeed, 0, 1)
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

-- After hit stop, resend the telegraph so the client's deflect clock stays true.
function Enemy.Retelegraph(self: any)
	if self.state == "Windup" and self.attack then
		self.cb.onTelegraph(self.attack, self.hitIndex, workspace:GetServerTimeNow() + math.max(0, self.timer))
	end
end

function Enemy._break(self: any)
	self.posture = E.MaxPosture
	self.model:SetAttribute("Posture", self.posture)
	self.hum:Move(Vector3.zero)
	self.rig:To(BROKEN_POSE, 0.25)
	self:_setState("Broken", E.BrokenTime)
	self.cb.onBroken()
end

function Enemy._die(self: any)
	self.health = 0
	self:_sync()
	self:_setState("Dead")
	self.hum:Move(Vector3.zero)
	self.root.Anchored = true
	local cf = self.root.CFrame
	self.model:PivotTo(cf * CFrame.new(0, -self.hum.HipHeight - self.root.Size.Y * 0.2, 0) * CFrame.Angles(math.rad(80), 0, 0))
	self.model:SetAttribute("State", "Dead")
	self.cb.onDied()
end

function Enemy.IsAlive(self: any): boolean
	return self.state ~= "Dead"
end

function Enemy.IsBroken(self: any): boolean
	return self.state == "Broken"
end

function Enemy.IsCounterOpen(self: any): boolean
	return self.state == "Recoil"
end

function Enemy.TakeHit(self: any, damage: number, posture: number)
	if self.state == "Dead" then
		return
	end
	self.health = math.max(0, self.health - damage)
	self.model:SetAttribute("Health", self.health)
	if self.health <= 0 then
		self:_die()
		return
	end
	self:AddPosture(posture)
end

function Enemy.AddPosture(self: any, amount: number)
	if self.state == "Dead" or self.state == "Broken" or amount <= 0 then
		return
	end
	self.lastPostureHit = os.clock()
	self.posture = math.min(E.MaxPosture, self.posture + amount)
	self.model:SetAttribute("Posture", self.posture)
	if self.posture >= E.MaxPosture then
		self:_break()
	end
end

-- Perfect deflect on the attack's last hit staggers the Warden: counter window.
function Enemy.Recoil(self: any)
	if self.state == "Strike" or self.state == "Windup" or self.state == "Recovery" then
		self.rig:To(RECOIL_POSE, 0.12)
		self:_setState("Recoil", E.CounterTime)
	end
end

function Enemy.Crit(self: any): boolean
	if self.state ~= "Broken" then
		return false
	end
	self.health = math.max(0, self.health - E.MaxHealth * E.CritFraction)
	self.posture = 0
	self:_sync()
	if self.health <= 0 then
		self:_die()
	else
		self.rig:To(nil, 0.6)
		self:_setState("Recovery", 1.3)
	end
	return true
end

function Enemy.Reset(self: any)
	self.root.Anchored = false
	self.lunge.Enabled = false
	self.rig:Reset()
	self.health = E.MaxHealth
	self.posture = 0
	self.attack = nil
	self.lastAttackId = ""
	self.model:PivotTo(Arena.EnemySpawn + Vector3.new(0, self.hum.HipHeight + self.root.Size.Y / 2, 0))
	self.root.AssemblyLinearVelocity = Vector3.zero
	self:_setState("Idle", 2.0)
	self:_sync()
end

return Enemy
