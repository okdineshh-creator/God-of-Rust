--!strict
-- God of Rust: duel client. Input, local prediction and pose animation for
-- the player, telegraph tracking for the client-side deflect check, and
-- reactions to server combat events (hits, phases, cutscenes, brawls, rage).
--
-- Every move of Crone's fires an animation hook first (shared/AnimHooks);
-- the procedural pose below it is only the stand-in for when no animation
-- player has taken that hook.

local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local Rig = require(Shared:WaitForChild("Rig"))
local AnimHooks = require(Shared:WaitForChild("AnimHooks"))
local Effects = require(script:WaitForChild("Effects"))
local CameraRig = require(script:WaitForChild("CameraRig"))
local HUDModule = require(script:WaitForChild("HUD"))
local Movement = require(script:WaitForChild("Movement"))
local TouchControls = require(script:WaitForChild("TouchControls"))
local BrawlClient = require(script:WaitForChild("BrawlClient"))
local BrawlUI = require(script:WaitForChild("BrawlUI"))
local ImpactFx = require(script:WaitForChild("ImpactFx"))
local TimeFlow = require(script:WaitForChild("TimeFlow"))

local P = Config.Player
local PA = Config.PlayerAttacks
local D = Config.Deflect
local H = AnimHooks.Crone
local BOSS_TAG = "GOR_Boss" -- CollectionService tag on the boss model (server/Enemy)

type Swing = { Windup: number, Duration: number }
type AttackBook = { Light: { Swing }, Heavy: Swing }
type Pose = { [string]: { number } }
type PoseStep = { pose: Pose?, at: number, blend: number }

local player = Players.LocalPlayer
local Action, Combat = Net.get()
local hud = HUDModule.new()
local ui = BrawlUI.new(hud.gui)
Effects.bindFlash(hud.flash)

task.spawn(function()
	for _ = 1, 10 do
		if pcall(StarterGui.SetCore, StarterGui, "ResetButtonCallback", false) then
			break
		end
		task.wait(0.5)
	end
end)
-- No Roblox UI at all: player list, chat, backpack, health, emotes, reset.
StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, false)
pcall(function()
	local TextChatService = game:GetService("TextChatService")
	local window = TextChatService:FindFirstChildOfClass("ChatWindowConfiguration")
	local bar = TextChatService:FindFirstChildOfClass("ChatInputBarConfiguration")
	if window then
		window.Enabled = false
	end
	if bar then
		bar.Enabled = false
	end
end)
Movement.init()

-- Player poses (degrees; see shared/EnemyAttacks for the convention).
local POSES = {
	Light = {
		{ windup = { RightShoulder = { 120, -55, 0 }, Waist = { 0, -25, 0 } }, strike = { RightShoulder = { 60, 65, 0 }, Waist = { 0, 30, 0 } } },
		{ windup = { RightShoulder = { 95, 60, 0 }, Waist = { 0, 30, 0 } }, strike = { RightShoulder = { 85, -60, 0 }, Waist = { 0, -30, 0 } } },
		{ windup = { RightShoulder = { 170, 0, 0 }, Waist = { 15, 0, 0 } }, strike = { RightShoulder = { 30, 0, 0 }, Waist = { -20, 0, 0 } } },
	},
	Heavy = {
		windup = { RightShoulder = { 175, -20, 0 }, Waist = { 20, -20, 0 } },
		strike = { RightShoulder = { 10, 0, 0 }, Waist = { -25, 0, 0 } },
	},
	Guard = { RightShoulder = { 70, 45, 0 }, RightElbow = { 20, 0, 0 }, Waist = { 0, 12, 0 } },
	Deflect = { RightShoulder = { 100, -15, 0 }, Waist = { 0, -15, 0 } },
	Heal = { RightShoulder = { 135, -40, 0 }, RightElbow = { 60, 0, 0 }, Waist = { -6, 0, 0 } },
	-- Crone's injured left arm: elbow pressed to the ribs, forearm across the belly.
	Injury = { LeftShoulder = { 12, 0, -6 }, LeftElbow = { 85, -20, 0 } },
	Crit = {
		windup = { RightShoulder = { 100, 0, 0 }, RightElbow = { 80, 0, 0 }, Waist = { 0, -20, 0 } },
		strike = { RightShoulder = { 95, 0, 0 }, Waist = { -15, 20, 0 } },
	},
	Stagger = { RightShoulder = { 40, 0, 30 }, LeftShoulder = { 30, 0, -30 }, Waist = { 22, 0, 0 } },
	Rage = { RightShoulder = { 25, 0, 40 }, LeftShoulder = { 20, 0, -35 }, Waist = { -14, 0, 0 } },
}

-- Stand-ins for the brawl beats (see BrawlClient.Pose).
local BRAWL_POSES: { [string]: Pose } = {
	Grapple = { RightShoulder = { 85, 20, 0 }, RightElbow = { 30, 0, 0 }, LeftShoulder = { 55, 0, 0 }, Waist = { 12, 0, 0 } },
	Windup = { RightShoulder = { 45, -60, 0 }, RightElbow = { 95, 0, 0 }, Waist = { 0, -35, 0 } },
	Strike = { RightShoulder = { 82, 35, 0 }, RightElbow = { 5, 0, 0 }, Waist = { 6, 32, 0 } },
	Brace = { RightShoulder = { 50, 30, 0 }, RightElbow = { 60, 0, 0 }, Waist = { 14, 0, 0 } },
	Lift = { RightShoulder = { 165, 0, 0 }, LeftShoulder = { 150, 0, 0 }, LeftElbow = { -70, 0, 0 }, Waist = { -10, 0, 0 } },
	Hurt = POSES.Stagger,
}

-- Local state ---------------------------------------------------------------
local character: Model? = nil
local root: BasePart? = nil
local humanoid: Humanoid? = nil
local rig: Rig.Rig? = nil
local dodgeVelocity: LinearVelocity? = nil

local enemyModel: Model? = nil
local localBusyUntil = 0
local chainStep = 0
local lastLightEnd = -math.huge
local lmbDownAt: number? = nil
local heavyFired = false
local guardHeld = false
local buffered: { kind: string, at: number }? = nil
local animToken = 0
local whiffStacks, whiffUntil = 0, 0
local shakeIndex = table.find(Config.Feel.ShakeSteps, Config.Feel.DefaultShake) or 3
local ended = false
local victory = false
local nextBoss: string? = nil
local shownBoss: string? = nil
local inCutscene = false
local shownLock: BasePart? = nil
local swingHitAt = 0 -- os.clock when the current swing lands (a guard tap cancels it only before)
local dodgeReadyAt = 0 -- mirrors the server's dodge cooldown
local shiftDownAt: number? = nil
local RUN_HOLD = 0.22 -- hold Shift longer than this to run; a tap dodges

-- Pending enemy impacts from Telegraph events, keyed "id:hit". The server
-- sends a telegraph again whenever hit stop or slow motion moves the impact.
type Telegraph = { impact: number, unblockable: boolean }
local telegraphs: { [string]: Telegraph } = {}
local GLINT_LEAD = 0.32 -- seconds before impact the blade glints (the deflect cue)

local function serverState(): string
	if not character then
		return "Dead"
	end
	local state = character:GetAttribute("State")
	return if typeof(state) == "string" then state else "Idle"
end

-- Held by a cutscene or a brawl (the server anchors the body).
local function held(): boolean
	return character ~= nil and character:GetAttribute("Scripted") == true
end

-- What is in Crone's hand: "Rusty", "Broken" or "None".
local function weapon(): string
	local kind = if character then character:GetAttribute("Weapon") else nil
	return if typeof(kind) == "string" then kind else "Rusty"
end

local function attackBook(): AttackBook?
	local kind = weapon()
	if kind == "None" then
		return nil
	end
	return (if kind == "Broken" then Config.BrokenSword else PA) :: any
end

local function rageReady(): boolean
	local c = character
	if not c or c:GetAttribute("RageEnabled") ~= true or c:GetAttribute("RageActive") == true then
		return false
	end
	local fraction = c:GetAttribute("Rage")
	return typeof(fraction) == "number" and fraction >= 1
end

local function canAct(): boolean
	return not ended and serverState() == "Idle" and os.clock() >= localBusyUntil
end

local function getEnemy(): Model?
	local known = enemyModel
	if known and known.Parent then
		return known
	end
	local found: Model? = nil
	for _, tagged in CollectionService:GetTagged(BOSS_TAG) do
		if tagged:IsA("Model") and tagged:IsDescendantOf(workspace) then
			found = tagged
			break
		end
	end
	enemyModel = found
	CameraRig.boss = found
	return found
end

local function enemyRoot(): BasePart?
	local e = getEnemy()
	return e and e:FindFirstChild("UpperTorso") :: BasePart?
end

local function playPose(steps: { PoseStep })
	animToken += 1
	local token = animToken
	for _, s in steps do
		task.delay(s.at, function()
			local r = rig
			if token == animToken and r then
				r:To(s.pose, s.blend)
			end
		end)
	end
end

local function restPose(): Pose?
	return if guardHeld then POSES.Guard else nil
end

-- One of Crone's moves: the animation hook first, the stand-in poses when
-- nothing took it.
local function act(hookName: string, params: AnimHooks.Params, steps: { PoseStep })
	if AnimHooks.fire(character, hookName, params) then
		animToken += 1 -- drop stand-in poses still queued
		local r = rig
		if r then
			r:To(nil, 0.1)
		end
	else
		playPose(steps)
	end
end

-- Face the lock target, or the camera direction when standing still.
local function faceForAction()
	if not root then
		return
	end
	local target = CameraRig.lockTarget
	local pos = root.Position
	if target then
		local to = target.Position - pos
		if Vector3.new(to.X, 0, to.Z).Magnitude > 0.5 then
			root.CFrame = CFrame.lookAt(pos, pos + Vector3.new(to.X, 0, to.Z))
		end
	elseif humanoid and humanoid.MoveDirection.Magnitude < 0.1 then
		root.CFrame = CFrame.new(pos) * CFrame.Angles(0, CameraRig.yaw(), 0)
	end
end

-- Actions -------------------------------------------------------------------

local LIGHT_HOOKS = { H.Light1, H.Light2, H.Light3 }

local function doLight()
	local book = attackBook()
	if not book then
		return -- disarmed
	end
	local now = os.clock()
	chainStep = if now - lastLightEnd <= PA.ChainWindow and chainStep < #book.Light then chainStep + 1 else 1
	local spec = book.Light[chainStep]
	local pose = POSES.Light[math.min(chainStep, #POSES.Light)]
	localBusyUntil = now + spec.Duration
	lastLightEnd = now + spec.Duration
	swingHitAt = now + spec.Windup
	faceForAction()
	Action:FireServer("Attack", { kind = "Light", step = chainStep })
	act(LIGHT_HOOKS[math.min(chainStep, #LIGHT_HOOKS)], { duration = spec.Duration }, {
		{ pose = pose.windup, at = 0, blend = spec.Windup * 0.9 },
		{ pose = pose.strike, at = spec.Windup, blend = 0.06 },
		{ pose = restPose(), at = spec.Duration * 0.8, blend = 0.18 },
	})
	task.delay(spec.Windup * 0.6, Effects.play, "Swing")
end

local function doHeavy()
	local book = attackBook()
	if not book then
		return
	end
	local spec = book.Heavy
	chainStep = 0
	localBusyUntil = os.clock() + spec.Duration
	swingHitAt = os.clock() + spec.Windup
	faceForAction()
	Action:FireServer("Attack", { kind = "Heavy" })
	act(H.Heavy, { duration = spec.Duration }, {
		{ pose = POSES.Heavy.windup, at = 0, blend = spec.Windup * 0.9 },
		{ pose = POSES.Heavy.strike, at = spec.Windup, blend = 0.06 },
		{ pose = restPose(), at = spec.Duration * 0.85, blend = 0.25 },
	})
	task.delay(spec.Windup * 0.7, Effects.play, "SwingHeavy")
end

local function doDodge()
	if not root or not humanoid or ended then
		return
	end
	local st = serverState()
	if (st ~= "Idle" and st ~= "Attack") or os.clock() < dodgeReadyAt then
		return
	end
	dodgeReadyAt = os.clock() + P.DodgeCooldown
	local dir = humanoid.MoveDirection
	if dir.Magnitude < 0.1 then
		dir = -root.CFrame.LookVector -- backstep
	end
	dir = Vector3.new(dir.X, 0, dir.Z).Unit
	Action:FireServer("Dodge", { t = workspace:GetServerTimeNow() })
	localBusyUntil = os.clock() + P.DodgeTime
	act(H.Dodge, { duration = P.DodgeTime }, { { pose = restPose(), at = 0, blend = 0.1 } })
	local lv = dodgeVelocity
	if lv then
		lv.PlaneVelocity = Vector2.new(dir.X, dir.Z) * P.DodgeSpeed
		lv.Enabled = true
		task.delay(P.DodgeTime, function()
			lv.Enabled = false
		end)
	end
end

local function guardDown()
	if held() or weapon() == "None" then
		return
	end
	guardHeld = true
	local t = workspace:GetServerTimeNow()
	-- Client-side timing check against the nearest telegraphed impact;
	-- the server confirms with its own clock and a small tolerance.
	local stacks = if os.clock() < whiffUntil then whiffStacks else 0
	local window = Net.deflectWindow(Config, stacks)
	local claim = "whiff"
	for _, tele in telegraphs do
		local lead = tele.impact - t
		if not tele.unblockable and lead >= 0 and lead <= window then
			claim = "perfect"
			break
		elseif not tele.unblockable and lead > window and lead <= D.EarlyBlockWindow then
			claim = "early"
		end
	end
	if claim == "whiff" then
		whiffStacks = if os.clock() < whiffUntil then whiffStacks + 1 else 1
		whiffUntil = os.clock() + D.WhiffDuration
	end
	Action:FireServer("Guard", { down = true, t = t, claim = claim })
	if serverState() == "Attack" and os.clock() < swingHitAt then
		localBusyUntil = 0 -- a deflect cancels a swing that has not landed yet
	end
	act(H.Guard, {}, { { pose = POSES.Guard, at = 0, blend = 0.06 } })
end

local function guardUp()
	if not guardHeld then
		return
	end
	guardHeld = false
	Action:FireServer("Guard", { down = false })
	if canAct() then
		act(H.GuardEnd, {}, { { pose = nil, at = 0, blend = 0.15 } })
	end
end

local function doHeal()
	local heals = if character then character:GetAttribute("Heals") else nil
	if not canAct() or typeof(heals) ~= "number" or heals <= 0 then
		return
	end
	local health = if character then character:GetAttribute("Health") else nil
	if typeof(health) == "number" and health >= P.MaxHealth then
		return -- nothing to heal (the server would refuse it too)
	end
	localBusyUntil = os.clock() + P.HealTime
	Action:FireServer("Heal", {})
	act(H.Heal, { duration = P.HealTime }, {
		{ pose = POSES.Heal, at = 0, blend = 0.2 },
		{ pose = restPose(), at = P.HealTime, blend = 0.25 },
	})
end

-- F: the critical strike on a broken boss, otherwise let a full rage go.
local function doCrit()
	local e = getEnemy()
	if not canAct() then
		return
	end
	if not e or e:GetAttribute("State") ~= "Broken" or weapon() == "None" then
		if rageReady() then
			Action:FireServer("Rage", {})
		end
		return
	end
	local r, target = root, e:FindFirstChild("HumanoidRootPart")
	if not r or not target or not target:IsA("BasePart") or (r.Position - target.Position).Magnitude > PA.Crit.Range + 3 then
		return -- out of reach (the server would refuse it too)
	end
	localBusyUntil = os.clock() + PA.Crit.Duration
	faceForAction()
	Action:FireServer("Crit", {})
	act(H.Crit, { duration = PA.Crit.Duration, other = e }, {
		{ pose = POSES.Crit.windup, at = 0, blend = 0.12 },
		{ pose = POSES.Crit.strike, at = 0.16, blend = 0.05 },
		{ pose = restPose(), at = PA.Crit.Duration * 0.85, blend = 0.3 },
	})
end

local function toggleLock()
	if CameraRig.lockTarget then
		CameraRig.lockTarget = nil
	else
		local t = enemyRoot()
		local e = getEnemy()
		if t and root and e and e:GetAttribute("State") ~= "Dead" and (t.Position - root.Position).Magnitude < 80 then
			CameraRig.lockTarget = t
		end
	end
end

-- Enter / the end panel button: retry after a death; after a victory go on
-- to the next boss, or fight the last one again.
local function retry()
	if not ended then
		return
	end
	if victory and nextBoss then
		Action:FireServer("Continue", {})
	else
		Action:FireServer("Retry", {})
	end
end

local function queue(kind: string)
	if weapon() == "None" then
		return
	end
	if canAct() then
		if kind == "Light" then
			doLight()
		else
			doHeavy()
		end
	else
		buffered = { kind = kind, at = os.clock() }
	end
end

local function tryBuffered()
	local b = buffered
	if not b then
		return
	end
	if os.clock() - b.at > 0.4 then
		buffered = nil
	elseif canAct() then
		buffered = nil
		queue(b.kind)
	end
end

-- Input ---------------------------------------------------------------------

local function onInput(name: string, state: Enum.UserInputState, _input: InputObject?): Enum.ContextActionResult
	local began = state == Enum.UserInputState.Begin
	local released = state == Enum.UserInputState.End
	if BrawlClient.active then
		-- Inside a brawl the three combat buttons answer its prompts.
		if began then
			if name == "GoR_Attack" then
				BrawlClient.press("Attack")
			elseif name == "GoR_Guard" then
				BrawlClient.press("Guard")
			elseif name == "GoR_Dodge" then
				BrawlClient.press("Dodge")
			end
		end
		lmbDownAt, shiftDownAt = nil, nil
		Movement.running = false
		if name ~= "GoR_Shake" then
			return Enum.ContextActionResult.Sink
		end
	end
	if name == "GoR_Attack" then
		if began then
			lmbDownAt = os.clock()
			heavyFired = false
		elseif released and lmbDownAt then
			if not heavyFired then
				queue("Light")
			end
			lmbDownAt = nil
		end
	elseif name == "GoR_Guard" then
		if began then
			guardDown()
		elseif released then
			guardUp()
		end
	elseif name == "GoR_Dodge" then
		-- Tap to dodge, hold to run (keyboard). The touch DODGE button dodges at once.
		if began then
			shiftDownAt = os.clock()
			if _input == nil then
				doDodge()
				shiftDownAt = nil
			end
		elseif released then
			if shiftDownAt and os.clock() - shiftDownAt < RUN_HOLD then
				doDodge()
			end
			shiftDownAt = nil
			Movement.running = false
		end
	elseif name == "GoR_Run" then
		if began then
			Movement.running = not Movement.running
		end
	elseif began then
		if name == "GoR_Lock" then
			toggleLock()
		elseif name == "GoR_Crit" then
			doCrit()
		elseif name == "GoR_Heal" then
			doHeal()
		elseif name == "GoR_Shake" then
			shakeIndex = shakeIndex % #Config.Feel.ShakeSteps + 1
			CameraRig.shakeStrength = Config.Feel.ShakeSteps[shakeIndex]
			hud.shakeText = ("%d%%"):format(CameraRig.shakeStrength * 100)
			Effects.shake(0.5)
		elseif name == "GoR_Retry" then
			retry()
		end
	end
	return Enum.ContextActionResult.Sink
end

-- Keyboard and mouse; touch uses our own layout (TouchControls).
local BINDINGS: { { any } } = {
	{ "GoR_Attack", Enum.UserInputType.MouseButton1 },
	{ "GoR_Guard", Enum.UserInputType.MouseButton2 },
	{ "GoR_Dodge", Enum.KeyCode.LeftShift },
	{ "GoR_Lock", Enum.KeyCode.Q },
	{ "GoR_Crit", Enum.KeyCode.F },
	{ "GoR_Heal", Enum.KeyCode.R },
	{ "GoR_Shake", Enum.KeyCode.T },
	{ "GoR_Retry", Enum.KeyCode.Return },
	{ "GoR_NoJump", Enum.KeyCode.Space }, -- swallowed: there is no jump
}
for _, b in BINDINGS do
	ContextActionService:BindActionAtPriority(b[1], onInput, false, Enum.ContextActionPriority.High.Value, b[2])
end
TouchControls.build(hud.gui, function(name, state)
	onInput(name, state, nil)
end)
hud.retry.Activated:Connect(retry)
CameraRig.shakeStrength = Config.Feel.ShakeSteps[shakeIndex]
hud.shakeText = ("%d%%"):format(CameraRig.shakeStrength * 100)

-- Server events -------------------------------------------------------------

local reactions: { [string]: (any) -> () } = {}

-- The blade glints just before impact. Re-checked when it fires, because
-- hit stop and slow motion push the impact back after it was scheduled.
local function glint(key: string, entry: Telegraph)
	local lead = entry.impact - workspace:GetServerTimeNow() - GLINT_LEAD
	task.delay(math.max(0, lead), function()
		if telegraphs[key] ~= entry then
			return -- resolved, reset or replaced
		end
		if entry.impact - workspace:GetServerTimeNow() - GLINT_LEAD > 0.05 then
			glint(key, entry) -- the impact moved: wait again
			return
		end
		local e = getEnemy()
		local sword = e and e:FindFirstChild("Sword")
		local blade = sword and sword:FindFirstChild("Blade")
		local tip = blade and blade:FindFirstChild("Tip")
		if tip and tip:IsA("Attachment") then
			Effects.spark(tip.WorldPosition, Color3.fromRGB(255, 230, 160), 6, 0.6)
		end
	end)
end

reactions.Telegraph = function(d)
	if typeof(d.id) ~= "string" or typeof(d.impact) ~= "number" then
		return
	end
	local key = d.id .. ":" .. tostring(d.hit)
	local known = telegraphs[key]
	if known and workspace:GetServerTimeNow() < known.impact + 0.2 then
		known.impact = d.impact -- the same hit, re-timed: no second warning
		return
	end
	local entry: Telegraph = { impact = d.impact, unblockable = d.unblockable == true }
	telegraphs[key] = entry
	local e = getEnemy()
	if not e then
		return
	end
	if entry.unblockable then
		-- Cannot be deflected: red flash and a warning, must dodge.
		Effects.warnHighlight(e, math.max(0.3, d.impact - workspace:GetServerTimeNow()))
		Effects.flash(Color3.fromRGB(200, 20, 10), 0.35, 0.5)
		Effects.play("Warn")
		hud:popup("DODGE", Color3.fromRGB(255, 50, 40), 46)
	else
		glint(key, entry)
	end
end

reactions.Deflect = function(d)
	Effects.spark(d.pos, Color3.fromRGB(255, 200, 80), 40, 1.4)
	Effects.play("Deflect", d.pos)
	Effects.play("DeflectRing", d.pos)
	Effects.hitStop(Config.Feel.HitStopDeflect)
	Effects.shake(0.35)
	Effects.flash(Color3.new(1, 0.95, 0.8), 0.18, 0.15)
	act(H.Deflect, {}, { { pose = POSES.Deflect, at = 0, blend = 0.04 }, { pose = restPose(), at = 0.14, blend = 0.12 } })
	if d.counter then
		hud:popup("COUNTER", Color3.fromRGB(255, 215, 120), 44)
	end
end

reactions.Block = function(d)
	Effects.spark(d.pos, Color3.fromRGB(255, 150, 60), 12, 0.8)
	Effects.play("Block", d.pos)
	Effects.shake(0.2)
end

reactions.GuardBreak = function(d)
	Effects.spark(d.pos, Color3.fromRGB(255, 120, 40), 24, 1.1)
	Effects.play("GuardBreak", d.pos)
	Effects.shake(0.55)
	hud:popup("GUARD BROKEN", Color3.fromRGB(255, 140, 60), 38)
	guardHeld = false
	act(H.GuardBreak, { duration = P.GuardBreakStun }, {
		{ pose = POSES.Stagger, at = 0, blend = 0.08 },
		{ pose = nil, at = P.GuardBreakStun, blend = 0.3 },
	})
end

reactions.PlayerHit = function(d)
	Effects.spark(d.pos, Color3.fromRGB(200, 20, 20), 18, 1)
	Effects.play("Hurt")
	Effects.play("Hit", d.pos)
	Effects.shake(if d.grab then 0.75 else 0.5)
	Effects.flash(Color3.fromRGB(150, 0, 0), 0.3, 0.3)
	localBusyUntil = 0
	act(H.Stagger, {}, { { pose = POSES.Stagger, at = 0, blend = 0.06 }, { pose = restPose(), at = 0.35, blend = 0.25 } })
end

reactions.Dodged = function(_d)
	hud:popup("evaded", Color3.fromRGB(190, 210, 230), 26)
end

reactions.EnemyHit = function(d)
	Effects.spark(d.pos, Color3.fromRGB(230, 60, 40), if d.heavy then 26 else 12, if d.heavy then 1.2 else 0.8)
	if d.rage and (d.heavy or d.counter) then
		ImpactFx.play("Rage", d.pos) -- a raging heavy blow gets its own impact frames
		return
	end
	Effects.play(if d.heavy then "Heavy" else "Hit", d.pos)
	if d.heavy or d.counter then
		Effects.hitStop(Config.Feel.HitStopHeavy)
		Effects.shake(0.4)
	else
		Effects.shake(0.12)
	end
end

reactions.EnemyBroken = function(_d)
	hud:popup("POSTURE BROKEN", Color3.fromRGB(255, 120, 50), 42)
	Effects.play("GuardBreak")
	Effects.shake(0.4)
end

reactions.Crit = function(d)
	Effects.spark(d.pos, Color3.fromRGB(255, 40, 30), 60, 2)
	Effects.play("Crit", d.pos)
	Effects.hitStop(Config.Feel.HitStopCrit)
	Effects.shake(0.85)
	Effects.flash(Color3.fromRGB(120, 0, 0), 0.35, 0.4)
end

reactions.Healed = function(_d)
	Effects.play("Heal")
end

reactions.Dead = function(_d)
	ended = true
	victory = false
	guardHeld = false
	hud.retry.Text = "Retry  [Enter]"
	hud:showEnd("FALLEN", Color3.fromRGB(170, 25, 20))
	CameraRig.mouseFree = true
	act(H.Death, {}, { { pose = POSES.Stagger, at = 0, blend = 0.2 } })
end

reactions.Victory = function(d)
	ended = true
	victory = true
	nextBoss = if typeof(d.next) == "string" then d.next else nil
	local name = if typeof(d.name) == "string" then string.upper(d.name) else "THE WARDEN"
	CameraRig.lockTarget = nil
	task.delay(2.4, function()
		if ended and victory then
			hud.retry.Text = if nextBoss then "Continue  [Enter]" else "Fight again  [Enter]"
			hud:showEnd(name .. " FELLED", Color3.fromRGB(225, 190, 120))
			CameraRig.mouseFree = true
		end
	end)
end

-- A new boss stands in the arena (also sent when the character loads).
reactions.Encounter = function(d)
	enemyModel = nil
	if typeof(d.boss) == "string" and d.boss ~= shownBoss and typeof(d.name) == "string" then
		shownBoss = d.boss
		ui:titleCard(d.name, if typeof(d.title) == "string" then d.title else "")
	end
end

reactions.Reset = function(_d)
	ended = false
	victory = false
	inCutscene = false
	guardHeld = false
	hud:showEnd(nil)
	CameraRig.mouseFree = false
	CameraRig.duo = nil
	localBusyUntil, chainStep, buffered = 0, 0, nil
	telegraphs = {}
	BrawlClient.reset()
	TimeFlow.reset()
	ImpactFx.reset()
	ui:letterbox(false)
	animToken += 1
	if rig then
		rig:Reset()
	end
	if root then
		CameraRig.snapBehind(root)
	end
end

-- The boss entered a new phase.
reactions.Phase = function(d)
	if typeof(d.callout) == "string" then
		ui:callout(d.callout)
	end
end

-- A cutscene between phases: both fighters are held by the server. A real
-- cutscene takes the hook; until then the camera frames the two of them and
-- the server sends one stand-in impact (CutsceneBeat).
reactions.Cutscene = function(d)
	inCutscene = true
	guardHeld = false
	ui:letterbox(true)
	CameraRig.duo = enemyRoot()
	local id = if typeof(d.id) == "string" then d.id else ""
	local duration = if typeof(d.duration) == "number" then d.duration else 3
	act(id, { phase = "Cutscene", duration = duration, other = getEnemy() }, {
		{ pose = BRAWL_POSES.Brace, at = 0, blend = 0.3 },
	})
end

reactions.CutsceneBeat = function(d)
	ImpactFx.play(if typeof(d.impact) == "string" then d.impact else "Hurt", d.pos)
	Effects.flash(Color3.fromRGB(150, 0, 0), 0.3, 0.3)
	playPose({ { pose = POSES.Stagger, at = 0, blend = 0.06 } })
end

reactions.CutsceneEnd = function(_d)
	inCutscene = false
	if not BrawlClient.active then
		ui:letterbox(false)
		CameraRig.duo = nil
		playPose({ { pose = nil, at = 0, blend = 0.3 } })
	end
end

reactions.TimeScale = function(d)
	TimeFlow.apply(d)
end

-- Crone's weapon changed: the blade broke, or it was knocked away.
reactions.Weapon = function(d)
	chainStep = 0
	local c = character
	local hand = if c then c:FindFirstChild("RightHand") else nil
	local pos = if hand and hand:IsA("BasePart") then hand.Position else nil
	if d.kind == "Broken" then
		Effects.play("SwordBreak", pos)
		if pos then
			Effects.spark(pos, Color3.fromRGB(255, 210, 150), 46, 1.5)
		end
		AnimHooks.fire(c, H.SwordBreak, { other = getEnemy() })
	elseif d.kind == "None" then
		guardHeld = false
		AnimHooks.fire(c, H.Disarm, { other = getEnemy() })
	end
end

reactions.RageOn = function(d)
	local r = root
	ImpactFx.play("Rage", if r then r.Position + Vector3.new(0, 1.5, 0) else nil)
	Effects.play("RageOn")
	hud:popup("RAGE", Color3.fromRGB(255, 120, 50), 52)
	local duration = if typeof(d.duration) == "number" then d.duration else Config.Rage.ActiveTime
	act(H.RageOn, { duration = duration }, {
		{ pose = POSES.Rage, at = 0, blend = 0.1 },
		{ pose = restPose(), at = 0.45, blend = 0.3 },
	})
end

BrawlClient.init({
	ui = ui,
	action = Action,
	character = function()
		return character
	end,
	boss = getEnemy,
	pose = function(pose, blend)
		playPose({ { pose = if pose == "Rest" then nil else BRAWL_POSES[pose], at = 0, blend = blend } })
	end,
	popup = function(text, color, size)
		hud:popup(text, color, size)
	end,
	onBegin = function()
		guardHeld = false
		localBusyUntil, chainStep, buffered = 0, 0, nil
		telegraphs = {}
		CameraRig.duo = enemyRoot()
	end,
	onEnd = function(_result)
		if not inCutscene then
			CameraRig.duo = nil
		end
	end,
})

Combat.OnClientEvent:Connect(function(event: unknown, data: unknown)
	if typeof(event) ~= "string" then
		return
	end
	local fields: { [string]: any } = if typeof(data) == "table" then data :: any else {}
	if BrawlClient.handle(event, fields) then
		return
	end
	local fn = reactions[event]
	if fn then
		fn(fields)
	end
end)

-- Character -----------------------------------------------------------------

local function onCharacter(c: Model)
	character = c
	local r = c:WaitForChild("HumanoidRootPart") :: BasePart
	root = r
	humanoid = c:WaitForChild("Humanoid") :: Humanoid
	c:WaitForChild("RightUpperArm")
	c:WaitForChild("UpperTorso")
	-- The server scales the rig and dresses the mannequin; build the pose rig after.
	local t0 = os.clock()
	while not c:GetAttribute("Dressed") and os.clock() - t0 < 8 do
		task.wait(0.1)
	end
	if character ~= c then
		return
	end
	local hum = humanoid :: Humanoid
	hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
	hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
	hum.AutoRotate = false
	Movement.reset()
	local built = Rig.new(c)
	built:SetBase(POSES.Injury)
	rig = built
	local att = Instance.new("Attachment")
	att.Name = "DodgeAttachment"
	att.Parent = r
	local lv = Instance.new("LinearVelocity")
	lv.Attachment0 = att
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	lv.PrimaryTangentAxis = Vector3.xAxis
	lv.SecondaryTangentAxis = Vector3.zAxis
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.MaxForce = 1e6
	lv.Enabled = false
	lv.Parent = r
	dodgeVelocity = lv
	ended = false
	victory = false
	hud:showEnd(nil)
	CameraRig.mouseFree = false
	CameraRig.snapBehind(r)
end

player.CharacterAdded:Connect(onCharacter)
if player.Character then
	task.spawn(onCharacter, player.Character)
end
CameraRig.start()

-- Frame loop ----------------------------------------------------------------

local moveContext: Movement.Context? = nil -- reused every frame

RunService.RenderStepped:Connect(function(dt)
	local now = os.clock()
	local stopped = Effects.isStopped()
	local scale = TimeFlow.step(dt) -- the fight's slow motion
	CameraRig.slow = scale
	ImpactFx.step(dt)
	BrawlClient.step(dt)
	ui:step(dt)
	local r = rig
	if r then
		r:Step(if stopped then 0 else dt * scale)
	end

	-- Heavy fires once the hold threshold passes.
	if lmbDownAt and not heavyFired and now - lmbDownAt >= PA.HoldThreshold then
		heavyFired = true
		queue("Heavy")
	end
	tryBuffered()

	local serverNow = workspace:GetServerTimeNow()
	for key, tele in telegraphs do
		if serverNow - tele.impact > 0.5 then
			telegraphs[key] = nil
		end
	end

	-- Hold Shift past the tap window to run.
	if shiftDownAt and now - shiftDownAt >= RUN_HOLD then
		Movement.running = true
	end

	local st = serverState()
	local c = character
	local scripted = held()
	if humanoid and root then
		local cap = P.WalkSpeed * 2
		if st == "Stunned" or st == "Dead" or ended or scripted then
			cap = 0
		elseif st == "Attack" or st == "Heal" or now < localBusyUntil then
			cap = P.AttackWalkSpeed
		elseif guardHeld then
			cap = P.WalkSpeed * 0.45
		end
		local known = moveContext
		local m: Movement.Context = if known and known.humanoid == humanoid and known.root == root
			then known
			else { humanoid = humanoid, root = root, rig = rig, yaw = 0, lockTarget = nil, speedCap = 0, frozen = false }
		moveContext = m
		m.rig = rig
		m.yaw = CameraRig.yaw()
		m.lockTarget = if st ~= "Dead" then CameraRig.lockTarget else nil
		m.speedCap = cap * scale
		m.frozen = stopped or scripted
		Movement.step(dt, m)
	end

	local e = getEnemy()
	if e and CameraRig.lockTarget and e:GetAttribute("State") == "Dead" then
		CameraRig.lockTarget = nil
	end
	if CameraRig.lockTarget ~= shownLock then
		shownLock = CameraRig.lockTarget
		hud:setLock(shownLock)
	end

	-- Rage meter and its screen tint.
	local raging = c ~= nil and c:GetAttribute("RageActive") == true
	local rage = if c then c:GetAttribute("Rage") else nil
	ui:setRage(c ~= nil and c:GetAttribute("RageEnabled") == true, if typeof(rage) == "number" then rage else 0, raging)
	ImpactFx.setRage(raging)

	local phases = if e then e:GetAttribute("PhaseCount") else nil
	local phase = if e then e:GetAttribute("PhaseIndex") else nil
	ui:setPhases(if typeof(phases) == "number" then phases else 0, if typeof(phase) == "number" then phase else 1)

	local prompt: string? = nil
	if not ended and not scripted then
		if e and e:GetAttribute("State") == "Broken" and weapon() ~= "None" then
			prompt = "CRITICAL STRIKE  [F]"
		elseif rageReady() then
			prompt = "LET THE RAGE GO  [F]"
		end
	end
	hud:prompt(prompt)
	hud:update(dt, c, e)
end)

-- The Blender-made clips answer the animation hooks for skinned characters
-- (shared/AnimDriver, owned by the animation work). It registers the one
-- AnimHooks handler; the R15 stand-ins keep the procedural poses above.
local animDriver = Shared:FindFirstChild("AnimDriver")
if animDriver and animDriver:IsA("ModuleScript") then
	local ok, problem = pcall(function()
		(require(animDriver) :: any).startClient()
	end)
	if not ok then
		warn("[GoR] AnimDriver did not start: " .. tostring(problem))
	end
end
