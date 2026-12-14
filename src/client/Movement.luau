--!strict
-- Custom character controller, replacing Roblox's default movement feel:
-- weighted acceleration and deceleration, turning with momentum (a heavy
-- body leans into a turn instead of snapping), hold-to-run, no jump, and a
-- procedural stride and breathing driven by actual ground speed.
-- The default PlayerModule controls (keyboard and thumbstick) are disabled.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local CollectionService = game:GetService("CollectionService")
local Footwork = require(game:GetService("ReplicatedStorage").Shared.Footwork)
local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Movement = {}

-- Keep out: the hero never walks inside Spacing.Min (centre to centre,
-- horizontal) of a boss. Only the inward part of his motion is taken away,
-- faded over KEEP_SOFT studs, so he slides round the boss with no bounce.
-- Config.Spacing comes from the server side; read it once, nil-checked.
local spacing = (Config :: any).Spacing
local KEEP_MIN: number = if typeof(spacing) == "table" and typeof(spacing.Min) == "number" then spacing.Min else 3.2
local KEEP_SOFT = 0.4
local bosses: { [Instance]: boolean } = {}
for _, b in CollectionService:GetTagged("GOR_Boss") do
	bosses[b] = true
end
CollectionService:GetInstanceAddedSignal("GOR_Boss"):Connect(function(b)
	bosses[b] = true
end)
CollectionService:GetInstanceRemovedSignal("GOR_Boss"):Connect(function(b)
	bosses[b] = nil
end)
Movement.running = false
Movement.stick = Vector2.zero
Movement.touchVector = Vector2.zero -- set by TouchControls, x right, y forward

local WALK = 11
local RUN = 19
-- Speed changes ride a critically damped spring: a start eases out of rest
-- with no jolt and settles onto the pace without overshoot; a stop is a
-- touch slower, so the feet plant. Rates in rad/s (about 3.9/rate seconds
-- to 90% of the change).
local ACCEL_RATE = 24 -- speeding up: walk pace in about .16 s
local BRAKE_RATE = 19 -- slowing to a stop: planted, about .2 s
local REVERSE_RATE = 30 -- turning back on yourself
local TURN_RATE = 12 -- radians/s at walking speed
local RUN_TURN_RATE = 8 -- wider arcs when running

local velocity = Vector3.zero
local accel = Vector3.zero -- the spring's rate of change of velocity
local turnMotor: AlignOrientation? = nil
local intentUntil = 0
local aim = Vector3.zero

function Movement.aim(direction: Vector3)
	aim = direction
	intentUntil = os.clock()+.14
end

function Movement.attach(attachment: Attachment)
	if turnMotor then turnMotor:Destroy() end
	local motor = Instance.new("AlignOrientation")
	motor.Name = "BodyTurn"
	motor.Mode = Enum.OrientationAlignmentMode.OneAttachment
	motor.Attachment0 = attachment
	motor.Responsiveness = 42
	motor.MaxTorque = 1e7
	motor.Enabled = false
	motor.Parent = attachment.Parent
	turnMotor = motor
end
local stridePhase, amount, stance, action = 0,0,0,0
local stanceV, actionV = 0,0
local function spring(x: number, v: number, goal: number, rate: number, dt: number): (number, number)
	local e = math.exp(-rate*dt)
	local delta = x-goal
	local tmp = (v+rate*delta)*dt
	return goal+(delta+tmp)*e, (v-rate*tmp)*e
end
local breath = 0

function Movement.init()
	local player = Players.LocalPlayer
	task.spawn(function()
		local ok, module = pcall(function()
			return require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule") :: ModuleScript) :: any
		end)
		if ok and module then
			module:GetControls():Disable()
		end
	end)
end

local function inputVector(): Vector2
	local v = Vector2.zero
	if UserInputService:GetFocusedTextBox() == nil then
		if UserInputService:IsKeyDown(Enum.KeyCode.W) or UserInputService:IsKeyDown(Enum.KeyCode.Up) then
			v += Vector2.new(0, 1)
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.S) or UserInputService:IsKeyDown(Enum.KeyCode.Down) then
			v -= Vector2.new(0, 1)
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.D) or UserInputService:IsKeyDown(Enum.KeyCode.Right) then
			v += Vector2.new(1, 0)
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.A) or UserInputService:IsKeyDown(Enum.KeyCode.Left) then
			v -= Vector2.new(1, 0)
		end
	end
	v += Movement.touchVector+Movement.stick
	if v.Magnitude > 1 then
		v = v.Unit
	end
	return v
end

Movement.input = inputVector

-- The nearest living boss's centre within reach of the keep-out ring, or nil.
-- Not while the Long Toll is in play (his sword in the hero's hands, or the
-- boss reeling on it): the slash and the punch close in on purpose.
local function keepOutFrom(root: BasePart): Vector3?
	local hero = root.Parent
	if hero and hero:GetAttribute("Weapon") == "Toll" then
		return nil
	end
	local best: Vector3? = nil
	local bestGap = KEEP_MIN + 6
	for b in bosses do
		if b:IsA("Model") and b:IsDescendantOf(workspace) then
			local state = b:GetAttribute("State")
			local r = b:FindFirstChild("HumanoidRootPart")
			if r and r:IsA("BasePart") and state ~= "Dead" and state ~= "Reel" then
				local gap = (root.Position - r.Position) * Vector3.new(1, 0, 1)
				if gap.Magnitude < bestGap then
					bestGap, best = gap.Magnitude, r.Position
				end
			end
		end
	end
	return best
end

-- Take away the part of `move` that goes into the ring around `centre`:
-- all of it at KEEP_MIN, none of it KEEP_SOFT further out, eased between.
local function keepOut(move: Vector3, from: Vector3, centre: Vector3): Vector3
	local gap = (from - centre) * Vector3.new(1, 0, 1)
	local dist = gap.Magnitude
	if dist < 0.01 then
		return move
	end
	local out = gap / dist
	local inward = -move:Dot(out)
	if inward <= 0 then
		return move
	end
	local t = math.clamp((dist - KEEP_MIN) / KEEP_SOFT, 0, 1)
	local allow = t * t * (3 - 2 * t)
	return move + out * inward * (1 - allow)
end

export type Context = {
	humanoid: Humanoid,
	root: BasePart,
	rig: any,
	yaw: number, -- camera yaw
	lockTarget: BasePart?,
	speedCap: number, -- 0 when stunned, small while attacking, etc.
	frozen: boolean, -- a server-directed sequence
}

function Movement.step(dt: number, ctx: Context)
	local hum, root = ctx.humanoid, ctx.root
	hum.AutoRotate = false
	local motor = turnMotor
	if ctx.frozen or root.Anchored then
		if motor then motor.Enabled=false end
		velocity, accel = Vector3.zero, Vector3.zero
		hum:Move(Vector3.zero)
		return
	end

	-- Desired velocity, relative to the camera's heading.
	local input = inputVector()
	local forward = Vector3.new(-math.sin(ctx.yaw), 0, -math.cos(ctx.yaw))
	local locked = ctx.lockTarget
	local right = Vector3.new(-forward.Z, 0, forward.X)
	local wish = forward * input.Y + right * input.X
	local running = Movement.running and input.Magnitude > 0.5 and ctx.lockTarget == nil
	local pace = if locked then WALK*(if input.Y < -.1 then .74 else .9) else (if running then RUN else WALK)
	local top = math.min(pace, ctx.speedCap)
	local target = if wish.Magnitude > 0.05 then wish * top else Vector3.zero

	-- Feather only the inward component near contact. Keep the tangent
	-- and the camera basis even if the opponent lunges past the player.
	if locked then
		local gap = (locked.Position-root.Position)*Vector3.new(1,0,1)
		if gap.Magnitude>.05 and gap.Magnitude<7 then
			local approach = math.max(0,target:Dot(gap.Unit))
			target -= gap.Unit*approach*math.clamp((7-gap.Magnitude)/2.45,0,1)
		end
	end
	local keepCentre = keepOutFrom(root)
	if keepCentre then
		target = keepOut(target, root.Position, keepCentre)
	end
	if top==0 then velocity, accel = Vector3.zero, Vector3.zero end
	-- Eased toward it on the spring; never past the pace.
	local rate = if velocity:Dot(target)<0 then REVERSE_RATE
		elseif target.Magnitude > velocity.Magnitude then ACCEL_RATE else BRAKE_RATE
	local e = math.exp(-rate*dt)
	local delta = velocity-target
	local tmp = (accel+delta*rate)*dt
	velocity = target+(delta+tmp)*e
	accel = (accel-tmp*rate)*e
	if velocity.Magnitude > pace then
		velocity = velocity.Unit*pace
	end
	-- The spring would carry an inward drift past the ring: clip what it
	-- carries too (and the spring's own rate, so it does not wind up).
	if keepCentre then
		local kept = keepOut(velocity, root.Position, keepCentre)
		if kept ~= velocity then
			velocity = kept
			accel = keepOut(accel, root.Position, keepCentre)
		end
	end
	if target.Magnitude < .05 and velocity.Magnitude < .05 then
		velocity, accel = Vector3.zero, Vector3.zero
	end
	local speed = velocity.Magnitude

	if speed > 0.05 then
		hum.WalkSpeed = speed
		hum:Move(velocity.Unit)
	else
		hum:Move(Vector3.zero)
	end

	-- Facing: the lock target, else the travel direction, turned with momentum.
	local face = velocity
	if locked then
		face = (locked.Position-root.Position)*Vector3.new(1,0,1)
		if face.Magnitude<1.4 then face = Vector3.zero end
	elseif os.clock()<intentUntil then
		face = aim
	end
	if motor then
		motor.Enabled=face.Magnitude>.15 and (ctx.speedCap>0 or locked~=nil)
		if motor.Enabled then
			motor.MaxAngularVelocity=if locked then 14 elseif running then RUN_TURN_RATE else TURN_RATE
			motor.CFrame=CFrame.lookAt(Vector3.zero,face)
		end
	end

	-- Procedural stride and breathing.
	local rig = ctx.rig
	if rig then
		stance, stanceV = spring(stance, stanceV, if locked then 1 else 0, 19, dt)
		local busy = root.Parent and root.Parent:GetAttribute("State")
		action, actionV = spring(action, actionV, if busy=="Attack" or busy=="Dodge" then 1 else 0, 19, dt)
		stance, action = math.clamp(stance,0,1), math.clamp(action,0,1)
		breath += dt*1.85
		stridePhase, amount = Footwork.step(rig,root,dt,stridePhase,amount,RUN,stance,breath,action)
	end
end

function Movement.reset()
	intentUntil = 0
	if turnMotor then turnMotor.Enabled=false end
	velocity, accel = Vector3.zero, Vector3.zero
	stridePhase, amount, stance, action = 0,0,0,0
	stanceV, actionV = 0,0
	Movement.running = false
end

return Movement
