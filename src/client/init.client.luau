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
local Input = game:GetService("UserInputService")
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
local Poses = require(script.BrawlPoses)
local BrawlUI = require(script:WaitForChild("BrawlUI"))
local ImpactFx = require(script:WaitForChild("ImpactFx"))
local TimeFlow = require(script:WaitForChild("TimeFlow"))
local UIStyle = require(script:WaitForChild("UIStyle"))
local Tutor = require(script:WaitForChild("Tutor"))
local Danger = require(script:WaitForChild("Danger"))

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
local pg = player:WaitForChild("PlayerGui")
local function hideLegacyChat(child: Instance)
	if child:IsA("ScreenGui") and (child.Name=="Chat" or child.Name=="BubbleChat") then child.Enabled=false end
end
pg.ChildAdded:Connect(hideLegacyChat)
for _,child in pg:GetChildren() do hideLegacyChat(child) end
local Score = require(script:WaitForChild("Score"))
local Cast=require(script:WaitForChild("Cast"))
task.spawn(Cast.load)
require(script:WaitForChild("Opening")).run(player)
local hud = HUDModule.new()
local Way=require(script:WaitForChild("Wayfarer"))
Way.init(hud.gui,Action)
local ui = BrawlUI.new(hud.gui)
Tutor.init(hud.gui)
local Support=require(script:WaitForChild("Support"))
local Arrival=require(script:WaitForChild("Arrival"))
Effects.bindFlash(hud.flash)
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
local endToken = 0
local ended = false
local approaching=false
local approachLabel=Instance.new("TextLabel")
approachLabel.Name="Approach"
approachLabel.AnchorPoint=Vector2.new(.5,0)
approachLabel.Position=UDim2.fromScale(.5,.084)
approachLabel.Size=UDim2.fromScale(.85,.058)
approachLabel.BackgroundTransparency=1
approachLabel.TextScaled=true
approachLabel.TextColor3=Color3.fromRGB(249,227,190)
approachLabel.TextStrokeTransparency=.32
approachLabel.FontFace=UIStyle.title()
approachLabel.Visible=false
local textLimit=Instance.new("UITextSizeConstraint")
textLimit.MaxTextSize,textLimit.Parent=30,approachLabel
approachLabel.Parent=hud.gui
local function setApproach(active:boolean)
    approaching=active
    approachLabel.Visible=active
    local touch=hud.gui:FindFirstChild("Touch")
    if touch then
        for _,b in touch:GetChildren() do
            if b:IsA("TextButton") then b.Visible=not active or b.Name=="GoR_Run" end
        end
    end
    if active then
        approachLabel.Text=if Input.PreferredInput==Enum.PreferredInput.Touch then "Approach the guard   ·   Drag left to move"
            elseif Input.PreferredInput==Enum.PreferredInput.Gamepad then "Approach the guard   ·   Left stick to move"
            else "Approach the guard   ·   WASD to move"
        Score.set("Embers")
    end
end
local victory = false
local nextBoss: string? = nil
local shownBoss: string? = nil
local inCutscene = false
local shownLock: BasePart? = nil
local swingHitAt = 0 -- os.clock when the current swing lands (a guard tap cancels it only before)
local dodgeReadyAt = 0 -- mirrors the server's dodge cooldown
local shiftDownAt: number? = nil
local RUN_HOLD = 0.16 -- hold Shift longer than this to run; a tap dodges
local pushToken = 0 -- the dodge and a shatter push share one LinearVelocity
local lowLevel = 0 -- the low-health vignette, eased 0..1
local liveTime = 0 -- seconds the current fight has been live (for the Focus hint)
local LOW_HEALTH = 0.35

-- Pending enemy impacts from Telegraph events, keyed "id:hit". The server
-- sends a telegraph again whenever hit stop or slow motion moves the impact.
type Telegraph = { impact: number, unblockable: boolean, shatter: boolean }
local telegraphs: { [string]: Telegraph } = {}
local GLINT_LEAD = 0.32 -- seconds before impact the blade glints (the deflect cue)

local function serverState(): string
	if not character then
		return "Dead"
	end
	local state = character:GetAttribute("State")
	return if typeof(state) == "string" then state else "Idle"
end

-- Shattered posture: the guard does nothing until the server unlocks it.
local function postureLocked(): boolean
	return character ~= nil and character:GetAttribute("PostureLocked") == true
end

-- Held by a cutscene or a brawl (the server anchors the body).
local function held(): boolean
	return Arrival.active or character ~= nil and character:GetAttribute("Scripted") == true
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
	if Way.active or Way.complete then return nil end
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
	return e and e:FindFirstChild("HumanoidRootPart") :: BasePart?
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
	return if guardHeld and not postureLocked() then POSES.Guard else nil
end

-- One of Crone's moves: the animation hook first, the stand-in poses when
-- nothing took it.
local function act(hookName: string, params: AnimHooks.Params, steps: { PoseStep })
	Cast.act(hookName,params,math.max(0,swingHitAt-os.clock()))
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
	if not CameraRig.lockTarget and Movement.input().Magnitude < .1 then
		Movement.aim(CFrame.Angles(0,CameraRig.yaw(),0).LookVector)
	end
end

-- Actions -------------------------------------------------------------------

local LIGHT_HOOKS = { H.Light1, H.Light2, H.Light3 }

-- Carry the arm and trunk beyond contact instead of holding the contact
-- frame until the return. The server still judges the original windup.
local FOLLOW: {Pose} = {
	{RightShoulder={37,76,13},RightElbow={24,4,-6},Waist={-9,40,4}},
	{RightShoulder={64,-75,-15},RightElbow={29,0,0},Waist={-6,-38,-6}},
	{RightShoulder={17,12,3},RightElbow={18,0,0},Waist={-28,9,3}},
}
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
	CameraRig.beat(.43,if chainStep==2 then -.7 else .6)
	Action:FireServer("Attack", { kind = "Light", step = chainStep })
	act(LIGHT_HOOKS[math.min(chainStep, #LIGHT_HOOKS)], { duration = spec.Duration }, {
		{ pose = pose.windup, at = 0, blend = spec.Windup * 0.9 },
		{ pose = pose.strike, at = spec.Windup * .76, blend = .076 },
		{ pose = FOLLOW[math.min(chainStep,3)], at = spec.Windup+.075, blend = .13 },
		{ pose = restPose(), at = spec.Duration * .82, blend = .2 },
	})
	local token=animToken
	task.delay(spec.Windup*.6,function()
		if token==animToken and root and not ended then Effects.play("Swing",root.Position) end
	end)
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
	CameraRig.beat(-.52,-.42)
	Action:FireServer("Attack", { kind = "Heavy" })
	act(H.Heavy, { duration = spec.Duration }, {
		{ pose = POSES.Heavy.windup, at = 0, blend = spec.Windup * 0.9 },
		{ pose = POSES.Heavy.strike, at = spec.Windup-.066, blend = .117 },
		{ pose = {RightShoulder={-9,23,5},RightElbow={22,0,0},Waist={-32,16,7}}, at = spec.Windup+.1, blend = .19 },
		{ pose = restPose(), at = spec.Duration * .83, blend = .28 },
	})
	local token=animToken
	task.delay(spec.Windup*.7,function()
		if token==animToken and root and not ended then Effects.play("SwingHeavy",root.Position) end
	end)
end

local function doDodge()
	if not root or not humanoid or ended or held() then
		return
	end
	local st = serverState()
	if (st ~= "Idle" and st ~= "Attack") or os.clock() < dodgeReadyAt then
		return
	end
	dodgeReadyAt = os.clock() + P.DodgeCooldown
	buffered=nil
	lmbDownAt=nil
	local intent=Movement.input()
	local dir = humanoid.MoveDirection
	if intent.Magnitude>.15 then
		local frame=CFrame.Angles(0,CameraRig.yaw(),0)
		dir=frame.RightVector*intent.X+frame.LookVector*intent.Y
	end
	if dir.Magnitude < 0.1 then
		dir = -root.CFrame.LookVector -- backstep
	end
	dir = Vector3.new(dir.X, 0, dir.Z).Unit
	Action:FireServer("Dodge", { t = workspace:GetServerTimeNow() })
	localBusyUntil = os.clock() + P.DodgeTime
	local side = root.CFrame.RightVector:Dot(dir)
	Cast.evade(side)
	CameraRig.beat(-1.1,-side)
	act(H.Dodge, { duration = P.DodgeTime }, {
		{pose={Waist={-14,side*14,-side*18},RightShoulder={35,-27,22},RightElbow={28,0,0}},at=0,blend=.105},
		{pose=restPose(),at=P.DodgeTime*.72,blend=.17},
	})
	local lv = dodgeVelocity
	if lv then
		pushToken += 1
		local token = pushToken
		local velocity=Vector2.new(dir.X,dir.Z)*P.DodgeSpeed
		local start=os.clock()
		lv.PlaneVelocity=velocity*.52
		lv.Enabled=true
		task.spawn(function()
			while lv.Parent and lv.Enabled and token==pushToken do
				local t=(os.clock()-start)/P.DodgeTime
				if t>=1 then break end
				lv.PlaneVelocity=velocity*(1-.73*math.cos(2*math.pi*t)+.24*math.cos(math.pi*t))
				RunService.Heartbeat:Wait()
			end
			if lv.Parent and token==pushToken then lv.Enabled=false end
		end)
	end
end

-- Knock the body `distance` studs along `dir` over `duration` seconds, on the
-- dodge's LinearVelocity (a shatter push). Fast first, easing to a stop.
local function shove(dir: Vector3, distance: number, duration: number)
	local lv = dodgeVelocity
	local flat = Vector2.new(dir.X, dir.Z)
	if not lv or flat.Magnitude < 1e-3 then
		return
	end
	pushToken += 1
	local token = pushToken
	local velocity = flat.Unit * (distance / duration)
	local start = os.clock()
	lv.PlaneVelocity = velocity * 2
	lv.Enabled = true
	task.spawn(function()
		while lv.Parent and token == pushToken do
			local t = (os.clock() - start) / duration
			if t >= 1 then break end
			lv.PlaneVelocity = velocity * (2 * (1 - t)) -- integrates to `distance`
			RunService.Heartbeat:Wait()
		end
		if lv.Parent and token == pushToken then lv.Enabled = false end
	end)
end

local function guardDown()
	if ended or held() or weapon() == "None" then
		return
	end
	guardHeld = true
	buffered,lmbDownAt=nil,nil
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
	if postureLocked() then
		-- Shattered: the server ignores the guard. A dull knock, no guard pose.
		Effects.play("Thud", if root then root.Position else nil)
		hud:popup("POSTURE BROKEN", Color3.fromRGB(214, 54, 40), 24)
		return
	end
	if os.clock() < swingHitAt and os.clock()<localBusyUntil then
		localBusyUntil = 0 -- a deflect cancels a swing that has not landed yet
	end
	if serverState()=="Dodge" or serverState()=="Stunned" or serverState()=="Heal" or os.clock()<localBusyUntil then return end
	act(H.Guard, {}, { { pose = POSES.Guard, at = 0, blend = 0.06 } })
end

local function guardUp()
	if not guardHeld then
		return
	end
	guardHeld = false
	Action:FireServer("Guard", { down = false })
	if not canAct() then Cast.act(H.GuardEnd,{}) end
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
	Movement.aim((target.Position-r.Position)*Vector3.new(1,0,1))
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
	if not ended or Support.isOpen() then
		return
	end
	if victory and nextBoss then
		Action:FireServer("Continue", {})
	else
		Action:FireServer("Retry", {})
	end
end

local function queue(kind: string)
	if ended or held() or weapon() == "None" then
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
	if os.clock() - b.at > 0.31 then
		buffered = nil
	elseif canAct() then
		buffered = nil
		queue(b.kind)
	end
end

-- Input ---------------------------------------------------------------------

local function onInput(name: string, state: Enum.UserInputState, _input: InputObject?): Enum.ContextActionResult
	local began = state == Enum.UserInputState.Begin
	local released = state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel
	if state==Enum.UserInputState.Cancel then
        if name=="GoR_Attack" then lmbDownAt=nil
        elseif name=="GoR_Guard" then guardUp()
        elseif name=="GoR_Dodge" then
            shiftDownAt=nil
            Movement.running=false
        end
        return Enum.ContextActionResult.Sink
    end
    if Arrival.active or Support.isOpen() then return Enum.ContextActionResult.Sink end
	if ended then
		if began and name=="GoR_Retry" then retry() end
		return Enum.ContextActionResult.Sink
	end
	if Way.active or approaching then
		if not approaching and began and (name=="GoR_Heavy" or name=="GoR_Retry" or name=="GoR_Crit") then
			Way.interact()
		elseif name=="GoR_Dodge" then
			if began then Movement.running=true elseif released then Movement.running=false end
		elseif name=="GoR_Run" and began then
			Movement.running=not Movement.running
		end
		return Enum.ContextActionResult.Sink
	end
	if name=="GoR_Evade" and (began or BrawlClient.active) then
		if not BrawlClient.active then
			doDodge()
			return Enum.ContextActionResult.Sink
		end
		name="GoR_Dodge"
	end
	if BrawlClient.active then
		-- Inside a brawl the three combat buttons answer its prompts.
		if began then
			if name == "GoR_Attack" or name=="GoR_Heavy" or name=="GoR_Light" then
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
	if name=="GoR_Heavy" or name=="GoR_Light" then
		if began and not held() then queue(if name=="GoR_Heavy" then "Heavy" else "Light") end
	elseif name == "GoR_Attack" then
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
	{ "GoR_Guard", Enum.UserInputType.MouseButton2, Enum.KeyCode.ButtonL1 },
	{ "GoR_Dodge", Enum.KeyCode.LeftShift },
	{ "GoR_Crit", Enum.KeyCode.F, Enum.KeyCode.ButtonY },
	{ "GoR_Heal", Enum.KeyCode.R, Enum.KeyCode.ButtonX },
	{ "GoR_Shake", Enum.KeyCode.T },
	{ "GoR_Retry", Enum.KeyCode.Return, Enum.KeyCode.ButtonA },
	{ "GoR_Evade", Enum.KeyCode.Space, Enum.KeyCode.ButtonB },
	{ "GoR_Heavy", Enum.KeyCode.E, Enum.KeyCode.ButtonR2 },
	{ "GoR_Light", Enum.KeyCode.ButtonR1 },
	{ "GoR_Run", Enum.KeyCode.ButtonL3 },
}
for _, b in BINDINGS do
	ContextActionService:BindActionAtPriority(b[1], onInput, false, Enum.ContextActionPriority.High.Value, table.unpack(b,2))
end
local focusContext = Instance.new("InputContext")
focusContext.Name,focusContext.Priority,focusContext.Sink = "DuelFocus",4000,true
local focusAction = Instance.new("InputAction")
focusAction.Name,focusAction.Type,focusAction.Parent = "Lock",Enum.InputActionType.Bool,focusContext
for _,key in {Enum.KeyCode.MouseMiddleButton,Enum.KeyCode.Q,Enum.KeyCode.ButtonR3} do
	local bind = Instance.new("InputBinding")
	bind.KeyCode,bind.Parent = key,focusAction
end
focusAction.Pressed:Connect(function() onInput("GoR_Lock",Enum.UserInputState.Begin,nil) end)
local function stickAction(code: Enum.KeyCode): InputAction
	local action=Instance.new("InputAction")
	action.Name,action.Type,action.Parent=code.Name,Enum.InputActionType.Direction2D,focusContext
	local binding=Instance.new("InputBinding")
	binding.KeyCode,binding.Parent=code,action
	return action
end
local walkStick,lookStick=stickAction(Enum.KeyCode.Thumbstick1),stickAction(Enum.KeyCode.Thumbstick2)
local function readStick(stick: InputAction): Vector2
	local v=stick:GetState()
	if typeof(v)~="Vector2" or v.Magnitude<.16 then return Vector2.zero end
	return v.Unit*math.clamp((v.Magnitude-.16)/.84,0,1)
end
game:GetService("UserInputService").WindowFocusReleased:Connect(function()
	lmbDownAt,shiftDownAt,buffered=nil,nil,nil
	Movement.reset()
	Movement.touchVector=Vector2.zero
	guardUp()
end)
focusContext.Enabled,focusContext.Parent = true,ReplicatedStorage
local touchLayer=TouchControls.build(hud.gui, function(name, state)
	onInput(name, state, nil)
end)
hud.retry.Activated:Connect(retry)
hud.members.Activated:Connect(function()
    if Way.complete and not Support.isOpen() then Support.open(function() end) end
end)
hud.roam.Activated:Connect(function()
    if Way.complete and not Support.isOpen() then Action:FireServer("Travel",{stage="Roam"}) end
end)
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
		local point = e and Cast.tip(e)
		if e and e.PrimaryPart then Effects.play("EnemySwing",e.PrimaryPart.Position) end
		if point then
			Effects.spark(point,Color3.fromRGB(255,214,115),9,.66)
			return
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
		if known.unblockable then
			Danger.retime(d.impact)
		end
		return
	end
	local entry: Telegraph = { impact = d.impact, unblockable = d.unblockable == true, shatter = d.shatter == true }
	telegraphs[key] = entry
	local e = getEnemy()
	if not e then
		return
	end
	if entry.unblockable then
		-- Cannot be guarded: red outline, the red sign over his head until
		-- the impact, a two-layer sting. Must evade.
		local visual = Cast.visible(e) or e
		Effects.warnHighlight(visual, math.max(0.3, d.impact - workspace:GetServerTimeNow()))
		Effects.flash(Color3.fromRGB(200, 20, 10), .125, .31)
		Effects.play("Danger")
		Danger.show(e, d.impact, { shatter = entry.shatter, visual = visual })
	else
		glint(key, entry)
	end
end

reactions.Deflect = function(d)
	local precise = d.precise == true
	local stagger = if typeof(d.stagger) == "number" then d.stagger else 0
	local pos: Vector3? = if typeof(d.pos) == "Vector3" then d.pos else nil
	if precise then
		-- The last-moment parry: brighter, bigger, a higher bell, held longer.
		CameraRig.beat(.92,.68)
		CameraRig.strike(.62,-1)
		if stagger > 0.9 then
			local token = endToken
			task.delay(.11, function()
				if token == endToken then CameraRig.beat(.42,.34) end
			end)
		end
		if pos then Effects.spark(pos, Color3.fromRGB(255, 228, 150), 72, 2) end
		Effects.play("DeflectPrecise", pos)
		Effects.hitStop(Config.Feel.HitStopDeflect, 2/60)
		Effects.shake(0.45)
		Effects.flash(Color3.new(1, 0.97, 0.88), 0.32, 0.2)
	else
		CameraRig.beat(.68,.68)
		CameraRig.strike(.42,-1)
		if pos then Effects.spark(pos, Color3.fromRGB(255, 200, 80), 40, 1.4) end
		Effects.play("Deflect", pos)
		Effects.hitStop(Config.Feel.HitStopDeflect)
		Effects.shake(0.35)
		Effects.flash(Color3.new(1, 0.95, 0.8), 0.18, 0.15)
	end
	act(H.Deflect, {}, { { pose = POSES.Deflect, at = 0, blend = 0.04 }, { pose = restPose(), at = 0.14, blend = 0.12 } })
	if d.counter then
		hud:popup(if precise then "PRECISE   ·   COUNTER" else "C O U N T E R", Color3.fromRGB(255, 215, 120), 28)
	elseif precise then
		hud:popup("PRECISE", Color3.fromRGB(255, 226, 150), 34)
	end
end

reactions.Block = function(d)
	Cast.contact(character,.57)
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
	Effects.spark(d.pos, Color3.fromRGB(255, 115, 37), 18, 1)
	Effects.play("Wound",d.pos)
	Effects.shake(if d.grab then 0.75 else 0.5)
	Effects.flash(Color3.fromRGB(150, 0, 0), 0.3, 0.3)
	localBusyUntil = 0
	act(H.Stagger, {}, { { pose = POSES.Stagger, at = 0, blend = 0.06 }, { pose = restPose(), at = 0.35, blend = 0.25 } })
end

reactions.Dodged = function(_d)
	hud:popup("evaded", Color3.fromRGB(190, 210, 230), 26)
end

reactions.EnemyHit = function(d)
	if d.heavy or d.counter then CameraRig.strike(if d.counter then .82 else .58,if chainStep==2 then -1 else 1) end
	Cast.contact(getEnemy(),if d.counter then 1.35 elseif d.heavy then 1 else .54)
	Effects.spark(d.pos, Color3.fromRGB(255, 131, 37), if d.heavy then 34 else 19, if d.heavy then 1.2 else 0.8)
	if d.rage and (d.heavy or d.counter) then
		ImpactFx.play("Rage", d.pos) -- a raging heavy blow gets its own impact frames
		return
	end
	Effects.play(if d.heavy then "Heavy" else "Hit", d.pos)
	if d.heavy or d.counter then
		CameraRig.beat(1.1,.58)
		Effects.hitStop(Config.Feel.HitStopHeavy)
		Effects.shake(0.4)
	else
		Effects.hitStop(.032)
		Effects.shake(0.17)
	end
end

-- He turned the blow on his own blade: no wound, and his answer is coming.
reactions.EnemyDeflect = function(d)
	local pos: Vector3? = if typeof(d.pos) == "Vector3" then d.pos else nil
	Cast.contact(getEnemy(), .3)
	Cast.contact(character, .5)
	if pos then Effects.spark(pos, Color3.fromRGB(235, 225, 205), 26, 1.1) end
	Effects.play("Block", pos)
	CameraRig.strike(.36, 1)
	Effects.shake(0.22)
	Tutor.hint("Turned")
end

reactions.EnemyBroken = function(_d)
	hud:popup("POSTURE BROKEN", Color3.fromRGB(255, 120, 50), 42)
	Effects.play("BossBreak")
	Effects.shake(0.5)
	Tutor.hint("Critical")
end

-- A Shatter attack connected: posture locked at max, guard gone, pushed back.
reactions.Shatter = function(d)
	local r = root
	local pos: Vector3? = if typeof(d.pos) == "Vector3" then d.pos elseif r then r.Position else nil
	hud:popup("POSTURE BROKEN", Color3.fromRGB(232, 42, 30), 42)
	Effects.flash(Color3.fromRGB(170, 8, 4), 0.34, 0.42)
	Effects.play("Shatter", pos)
	if pos then Effects.spark(pos, Color3.fromRGB(255, 80, 40), 30, 1.3) end
	Effects.shake(0.6)
	CameraRig.strike(.95, -1)
	if guardHeld then
		guardUp() -- the guard is gone: tell the server and drop the pose
	end
	localBusyUntil, buffered, lmbDownAt = 0, nil, nil
	act(H.Stagger, { duration = 0.55 }, { { pose = POSES.Stagger, at = 0, blend = 0.06 }, { pose = restPose(), at = 0.55, blend = 0.25 } })
	local push = if typeof(d.push) == "number" then d.push else 9
	if r and typeof(d.from) == "Vector3" and push > 0 then
		local away = (r.Position - d.from) * Vector3.new(1, 0, 1)
		if away.Magnitude < 0.05 then
			away = -r.CFrame.LookVector
		end
		shove(away, push, 0.18)
	end
	Tutor.hint("Broken")
end

reactions.PostureRecovered = function(_d)
	Effects.play("Chime")
end

reactions.Lesson = function(d)
	Tutor.lesson(d)
end

reactions.Crit = function(d)
	-- The server accepts the critical on input. Match the film cue to the
	-- authored clip's 0.433 s contact, scaled to the move's actual duration.
	local token=endToken
	task.delay(.32,function()
	if token~=endToken or ended or Way.active then return end
	CameraRig.strike(1,1)
	Cast.contact(getEnemy(),1.55)
	Effects.spark(d.pos, Color3.fromRGB(255, 158, 38), 48, 2)
	Effects.play("Crit", d.pos)
	Effects.hitStop(Config.Feel.HitStopCrit)
	Effects.shake(0.53)
	Effects.flash(Color3.fromRGB(120, 0, 0), 0.19, 0.27)
	end)
end

reactions.Healed = function(_d)
	Effects.play("Heal")
end

local function promptKey(pc: string,pad: string,touch: string): string
    return if Input.PreferredInput==Enum.PreferredInput.Touch then touch
        elseif Input.PreferredInput==Enum.PreferredInput.Gamepad then pad else pc
end
local function endPrompt(label: string): string
    return label..promptKey("  [Enter]","  [A]","")
end
reactions.Dead = function(_d)
	endToken += 1
	Danger.clear()
	Tutor.clear()
	Effects.breathStop()
	ended = true
	victory = false
	guardHeld = false
	Score.set("Rest")
	hud.retry.Text = endPrompt("Retry")
	hud:showEnd("FALLEN", Color3.fromRGB(170, 25, 20))
	CameraRig.mouseFree = true
	act(H.Death, {}, { { pose = POSES.Stagger, at = 0, blend = 0.2 } })
end

reactions.Victory = function(d)
	Danger.clear()
	Tutor.clear()
	Effects.breathStop()
	ended = true
	victory = true
	nextBoss = if typeof(d.next) == "string" then d.next else "Return"
	local name = if typeof(d.name) == "string" then string.upper(d.name) else "THE WARDEN"
	CameraRig.lockTarget = nil
	local token = endToken
	task.delay(2.4, function()
		if token==endToken and ended and victory then
			Score.set("Rest")
			hud.retry.Text = if nextBoss=="Return" then endPrompt("Return to Orren") else endPrompt("Take the road")
			hud:showEnd(name .. " FELLED", Color3.fromRGB(225, 190, 120))
			CameraRig.mouseFree = true
		end
	end)
end

-- A new boss stands in the arena (also sent when the character loads).
reactions.Approach = function()
    ui:hideCard()
    setApproach(true)
end
-- A fight opens: both fighters draw (Cast.draw is the body side's; it may
-- not exist yet). The boss model can arrive a moment after the event.
local drawToken = 0
local function drawBlades()
	local draw = (Cast :: any).draw
	if not draw then
		return
	end
	drawToken += 1
	local token = drawToken
	if character then draw(character) end
	task.spawn(function()
		for _ = 1, 10 do
			if token ~= drawToken or ended then return end
			local boss = getEnemy()
			if boss then
				draw(boss)
				return
			end
			task.wait(0.1)
		end
	end)
end

reactions.Encounter = function(d)
    setApproach(false)
	if typeof(d.boss)=="string" then Score.set(d.boss) end
	enemyModel = nil
	Danger.clear()
	liveTime = 0
	if typeof(d.boss) == "string" and d.boss ~= shownBoss and typeof(d.name) == "string" then
		shownBoss = d.boss
		ui:titleCard(d.name, if typeof(d.title) == "string" then d.title else "")
		drawBlades()
	end
end

reactions.Reset = function(_d)
    setApproach(false)
	Arrival.finish()
	if Way.active or Way.complete then Way.set(nil,false) end
	Cast.reset()
	endToken += 1
	Effects.reset()
	Danger.clear()
	Tutor.clear()
	pushToken += 1
	lowLevel, liveTime = 0, 0
	hud:setLowHealth(0, 0)
	ui:clearCallout()
	hud.popupLabel.Text = ""
	CameraRig.lockTarget = nil
	lmbDownAt,shiftDownAt = nil,nil
	if dodgeVelocity then dodgeVelocity.Enabled=false end
	Movement.reset()
	if typeof(_d.boss)=="string" then
		local phase=if _d.phase=="LastToll" then "LastToll" else _d.boss
		Score.set(phase)
	end
	ended = false
	victory = false
	inCutscene = false
	guardHeld = false
	hud:showEnd(nil)
	CameraRig.mouseFree = false
	CameraRig.duo = nil
	localBusyUntil, chainStep, buffered = 0, 0, nil
	dodgeReadyAt,swingHitAt,lastLightEnd,whiffStacks,whiffUntil=0,0,-math.huge,0,0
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
	telegraphs = {}
	Danger.clear()
	if d.callout=="THE LAST TOLL" then
		Score.set("LastToll")
		CameraRig.strike(.58,-1)
		Effects.play("Warn")
	end
	if typeof(d.callout) == "string" then
		ui:callout(d.callout)
	end
end

-- A cutscene between phases: both fighters are held by the server. A real
-- cutscene takes the hook; until then the camera frames the two of them and
-- the server sends one stand-in impact (CutsceneBeat).
local function preparePair()
	animToken += 1
	lmbDownAt,shiftDownAt = nil,nil
	if dodgeVelocity then dodgeVelocity.Enabled=false end
	Movement.reset()
	guardHeld = false
	localBusyUntil, chainStep, buffered = 0, 0, nil
	dodgeReadyAt,swingHitAt,lastLightEnd,whiffStacks,whiffUntil=0,0,-math.huge,0,0
	telegraphs = {}
	if rig then
		rig:To(nil,.16)
		for name in rig.legs do rig:SetLeg(name,CFrame.identity) end
	end
	local boss = getEnemy()
	CameraRig.duo = if boss then boss:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
end

reactions.Cutscene = function(d)
	inCutscene = true
	Danger.clear()
	Tutor.setBlocked(true)
	Effects.breathStop()
	preparePair()
	ui:letterbox(true)
	local id = if typeof(d.id) == "string" then d.id else ""
	local duration = if typeof(d.duration) == "number" then d.duration else 3
	local played = AnimHooks.fire(character,id,{phase="Cutscene",duration=duration,other=getEnemy()})
	Poses.play(character,getEnemy(),not played,d.fallback==true,"HandCut","Intro",duration)
end

reactions.CutsceneBeat = function(d)
	CameraRig.strike(.9,-1)
	ImpactFx.play(if typeof(d.impact) == "string" then d.impact else "Hurt", d.pos)
	Effects.flash(Color3.fromRGB(150, 0, 0), 0.3, 0.3)
	local hand = character and character:FindFirstChild("RightHand")
	if hand and hand:IsA("BasePart") then
		Effects.play("Deflect",hand.Position)
		Effects.spark(hand.Position,Color3.fromRGB(250,175,77),35,1.35)
	end
end

reactions.CutsceneEnd = function(_d)
	inCutscene = false
	if not BrawlClient.active and not _d.chain then
		Poses.release()
		ui:letterbox(false)
		CameraRig.duo = nil
		playPose({ { pose = nil, at = 0, blend = 0.3 } })
	end
end

reactions.TimeScale = function(d)
	TimeFlow.apply(d)
	if d.clear then
		Tutor.setSlow(false)
	elseif d.id == "Lesson" then
		Tutor.setSlow(typeof(d.scale) == "number", if typeof(d.duration) == "number" then d.duration else nil)
	end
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
	popup = function(text, color, size)
		hud:popup(text, color, size)
	end,
	onBegin = preparePair,
	onEnd = function(_result)
		if not inCutscene then
			CameraRig.duo = nil
		end
	end,
})

reactions.Arrival = function(d)
    setApproach(false)
    Movement.reset()
    Movement.running=false
	inCutscene=true
	ui:hideCard()
	ui:letterbox(true)
	Score.set("Rest")
	Arrival.begin(hud.gui,d.start,d.player,d.boss)
end

reactions.ArrivalEnd = function(d)
	inCutscene=false
	Arrival.finish()
	ui:letterbox(false)
	if root then CameraRig.snapBehind(root) end
	if d.gate then return end
	Score.set("Vane")
	ui:titleCard("Haldor Vane","The Iron Toll")
	liveTime = 0
	drawBlades()
end

reactions.ChapterEnd = function()
	Way.finish()
	endToken+=1
	ended,victory,nextBoss=true,true,nil
	Movement.reset()
	Score.set("Embers")
	CameraRig.mouseFree=true
	hud.retry.Text=endPrompt("Play again")
	hud:showEnd("THE GATE OPENS",Color3.fromRGB(237,204,150),true)
end

reactions.Travel = function(d)
	if d.entry then
		reactions.Reset({})
		enemyModel,CameraRig.boss,nextBoss=nil,nil,nil
		Score.set("Ford")
		task.defer(function()
			if root and Way.active then CameraRig.snapBehind(root) end
		end)
	end
	Way.set(d.stage,d.entry)
end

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
	Poses.reset()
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
	Movement.attach(att)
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
	-- Retry the handshake if a slow rig build is still in flight.
	while player.Character == c and player:GetAttribute("GOR_Started") ~= true do
		if c:GetAttribute("Dressed") then Action:FireServer("Begin", {}) end
		task.wait(1.25)
	end
end

player.CharacterAdded:Connect(onCharacter)
if player.Character then
	task.spawn(onCharacter, player.Character)
end
CameraRig.start()
if RunService:IsStudio() then
	local test = Instance.new("BindableFunction")
	test.Name = "DuelMotionDebug"
	test.OnInvoke = function(name: string,x: any,y: any)
		if name == "Lock" then onInput("GoR_Lock",Enum.UserInputState.Begin,nil)
		elseif name == "Danger" then
			-- Show the red sign on the current boss for 1.5 s (x == 1: the shatter form).
			local e = getEnemy()
			if e then
				Effects.play("Danger")
				Danger.show(e, workspace:GetServerTimeNow() + 1.5, { shatter = x == 1, visual = Cast.visible(e) or e })
			end
			return {danger = e ~= nil}
		elseif name == "Lesson" then
			-- Show a card by id; y = "Show" / "Done" / "Missed" drives it like the server.
			if typeof(x) == "string" then
				if typeof(y) == "string" then Tutor.lesson({ id = x, state = y, slow = false })
				else Tutor.show(x) end
			end
			return {lesson = x}
		elseif name=="TouchBegin" or name=="TouchEnd" then
            local key=({"Attack","Guard","Dodge","Lock","Crit","Heal","Run"})[x or 0]
            if key then onInput("GoR_"..key,if name=="TouchBegin" then Enum.UserInputState.Begin else Enum.UserInputState.End,nil) end
        elseif name == "Move" then Movement.touchVector=Vector2.new(x or 0,y or 0)
		elseif name=="Heavy" or name=="Interact" then onInput("GoR_Heavy",Enum.UserInputState.Begin,nil)
		elseif name=="Evade" then onInput("GoR_Evade",Enum.UserInputState.Begin,nil)
		elseif name == "Light" then onInput("GoR_Light",Enum.UserInputState.Begin,nil)
		elseif name == "Guard" then guardDown()
		elseif name == "Release" then guardUp()
		elseif name == "BrawlAttack" then BrawlClient.press("Attack")
		elseif name == "BrawlGuard" then BrawlClient.press("Guard")
		elseif name == "BrawlDodge" then BrawlClient.press("Dodge")
		elseif name=="Direction" then return {yaw=CameraRig.yaw()}
        elseif name=="Roam" and Way.complete then Action:FireServer("Travel",{stage="Roam"})
        elseif name=="Members" and Way.complete then Support.open(function() end)
        elseif name == "Retry" then retry() end
		local r,t=root,CameraRig.lockTarget
		if not r or not t then return {lock=false} end
		local delta = (t.Position-r.Position)*Vector3.new(1,0,1)
		return {lock=true,facing=r.CFrame.LookVector:Dot(delta.Unit),distance=delta.Magnitude,
			behind=(workspace.CurrentCamera.CFrame.Position-r.Position).Unit:Dot(r.CFrame.LookVector)}
	end
	test.Parent=hud.gui
end

-- Frame loop ----------------------------------------------------------------

local moveContext: Movement.Context? = nil -- reused every frame

RunService.PreSimulation:Connect(function(dt)
	local now,st,scripted,scale=os.clock(),serverState(),held(),CameraRig.slow
	if humanoid and root then
		local cap = P.WalkSpeed * 2
		if st == "Stunned" or st == "Dead" or st == "Dodge" or ended or scripted then
			cap = 0
		elseif st=="Heal" then
			cap = P.AttackWalkSpeed
		elseif st=="Attack" or now < localBusyUntil then
			-- Carry the approach through windup. Open the exit as the arm recovers.
			local exit = math.clamp(1-(localBusyUntil-now)/.17,0,1)
			local striding = math.clamp((swingHitAt-now)/.12,0,1)
			cap = P.AttackWalkSpeed+math.max(3.4*striding,4.6*exit)
		elseif guardHeld and not postureLocked() then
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
		if Way.active then
			if Way.stage=="Camp" then cap=math.min(cap,7.8) end
			if Cast.rest>.28 then cap=0 end
		end
		m.speedCap = cap * scale
		m.frozen = scripted
		Movement.step(dt, m)
		Effects.travel(root,humanoid,dt)
	end

end)

RunService.RenderStepped:Connect(function(dt)
	local now = os.clock()
	local stopped = Effects.isStopped()
	Movement.stick,CameraRig.stick=readStick(walkStick),readStick(lookStick)
	local scale = TimeFlow.step(dt) -- the fight's slow motion
	CameraRig.slow = scale
	Arrival.update()
	Way.step(dt,root)
	Cast.scale = if stopped then scale*.34 else scale
	Cast.holdGuard(guardHeld and not held() and not ended and weapon()~="None" and not postureLocked())
	ImpactFx.step(dt)
	BrawlClient.step(dt)
	ui:step(dt)
	local r = rig
	if r then
		r:Step(dt * Cast.scale)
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

	local c = character
	local scripted = held()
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
			prompt = "CRITICAL STRIKE"..promptKey("  [F]","  [Y]","  [CRIT]")
		elseif rageReady() then
			prompt = "LET THE RAGE GO"..promptKey("  [F]","  [Y]","  [CRIT]")
		end
	end
	hud:prompt(prompt)
	if touchLayer then
        local show=not ended and not Arrival.active and not Way.complete and (not ui.letterboxed or BrawlClient.active)
        if touchLayer.Visible~=show then touchLayer.Visible=show end
    end
    hud.stats.Visible = not approaching and not Way.active and not ui.letterboxed and not ui.card.Visible and not ended
	hud:update(dt, c, e)

	-- Lessons, hints, the red sign and the low-health breath.
	local cardsBlocked = ended or inCutscene or scripted or BrawlClient.active or ui.letterboxed
		or Arrival.active or Way.active or Way.complete or approaching
	Tutor.setBlocked(cardsBlocked)
	Tutor.step(dt, scale)
	Danger.step(now)
	local live = not cardsBlocked and c ~= nil and e ~= nil and e:GetAttribute("State") ~= "Dead"
	local health, maxHealth = 1, 1
	if c then
		local h, m = c:GetAttribute("Health"), c:GetAttribute("MaxHealth")
		health = if typeof(h) == "number" then h else 1
		maxHealth = if typeof(m) == "number" and m > 0 then m else P.MaxHealth
	end
	local fraction = health / maxHealth
	local low = live and health > 0 and fraction < LOW_HEALTH
	Effects.breathe(dt, low)
	lowLevel = math.clamp(lowLevel + (if low then dt / .9 else -dt / .45), 0, 1)
	hud:setLowHealth(lowLevel, if lowLevel > .05 then math.clamp(Effects.breathPulse / lowLevel, 0, 1) else 0)
	if live and c then
		if not ui.card.Visible then
			liveTime += dt
		end
		if liveTime > 2 and not CameraRig.lockTarget and not Tutor.used("Focus") then
			Tutor.hint("Focus")
		end
		local posture, maxPosture = c:GetAttribute("Posture"), c:GetAttribute("MaxPosture")
		if typeof(posture) == "number" and typeof(maxPosture) == "number" and maxPosture > 0
			and posture / maxPosture > .6 and not postureLocked() and not Tutor.used("Guard") then
			Tutor.hint("Guard")
		end
		local flasks = c:GetAttribute("Heals")
		if fraction < .55 and health > 0 and typeof(flasks) == "number" and flasks > 0 and not Tutor.used("Flask") then
			Tutor.hint("Flask")
		end
	end
end)

