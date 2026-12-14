--!strict
-- Drone-style combat camera: spring-follow over the right shoulder, slow
-- idle drift, trauma-based impact shake (scaled by a player setting) and a
-- lock-on that frames both fighters.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Effects = require(script.Parent:WaitForChild("Effects"))

local CameraRig = {}
CameraRig.lockTarget = nil :: BasePart?
CameraRig.shakeStrength = 1.0
CameraRig.mouseFree = false -- true on menus (death screen)
CameraRig.boss = nil :: Model? -- faded locally when it surrounds the camera
CameraRig.duo = nil :: BasePart? -- set: frame the player and this part from the side (brawls, cutscenes)
CameraRig.slow = 1 -- the fight's time scale; slow motion narrows the lens a little

local SENSITIVITY = 0.0032
local SHOULDER = Vector3.new(2.1, 0.7, 9.5)
local FOLLOW_STIFFNESS = 14 -- higher = tighter spring
local LOOK_STIFFNESS = 16
local MAX_SHAKE_ANGLE = math.rad(3)
local MAX_SHAKE_OFFSET = 0.35
local BASE_FOV = 63
local pressure=0
local lens=Instance.new("DepthOfFieldEffect")
lens.Name,lens.NearIntensity,lens.FarIntensity="DuelLens",.04,.135
CameraRig.stick = Vector2.zero
local lateral,pace,impulse,bank = 0,0,0,0
function CameraRig.beat(amount: number,side: number)
	impulse=math.clamp(impulse+amount,-1.2,1.2)
	bank=math.clamp(bank+side,-1,1)
end
-- A single push, short lateral arc and slower settle. This is entirely
-- optical. Neither input axes nor the physics heading use the lens offset.
local accent,accentSide,age=0,1,10
function CameraRig.strike(power: number,side: number)
	accent,accentSide,age=math.clamp(power,0,1),side,0
end
local SLOW_FOV = 12 -- degrees taken off at the deepest slow motion
local DUO_FOV = 8 -- degrees taken off while framing a brawl

local yaw, pitch = 0, -0.2
local camPos: Vector3? = nil
local lookPos: Vector3? = nil
local clock = 0
local touchDelta = Vector2.zero
local captureGrace=0
local duoSide = 0 -- which side of the fighters the brawl camera sits on (0 = not chosen)
local fov = BASE_FOV
local tracked: Vector3? = nil
CameraRig.rest = 0
CameraRig.talk = 0
local returnFrom: Vector3? = nil
local returnFocus = Vector3.zero
local recovery = 0

function CameraRig.drag(delta: Vector2)
    if not CameraRig.mouseFree then touchDelta+=delta end
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
local filtered: Instance? = nil -- what rayParams filters on now

local function lerpAngle(a: number, b: number, t: number): number
	local d = (b - a + math.pi) % (2 * math.pi) - math.pi
	return a + d * t
end

local function damp(stiffness: number, dt: number): number
	return 1 - math.exp(-stiffness * dt)
end

function CameraRig.yaw(): number
	return yaw
end

-- When the boss stands between (or around) the camera, fade him locally
-- instead of letting his armor fill the screen.
local fadedModel: Model? = nil
local function setFade(model: Model, on: boolean)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = if on then 0.75 else 0
		end
	end
end

local fadeTimer = 0
local function fadeOccluder(camPos: Vector3, dt: number)
	fadeTimer -= dt
	if fadeTimer > 0 then
		return -- visibility only needs a few checks per second
	end
	fadeTimer = 0.1
	local enemy = CameraRig.boss
	if enemy and not enemy.Parent then
		enemy = nil
	end
	local inside = false
	if enemy then
		local r=enemy.PrimaryPart
		if r then
			local p=camPos-r.Position
			inside=p.X*p.X+p.Z*p.Z<10 and math.abs(p.Y)<5.5
		end
	end
	local visible=enemy and workspace:FindFirstChild(tostring(enemy:GetAttribute("BossId")).."Skin")
	local want = if inside then (if visible and visible:IsA("Model") then visible else enemy) else nil
	if want ~= fadedModel then
		if fadedModel and fadedModel.Parent then
			setFade(fadedModel, false)
		end
		if want then
			setFade(want, true)
		end
		fadedModel = want
	end
end

local function step(dt: number)
	local camera = workspace.CurrentCamera
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	camera.CameraType = Enum.CameraType.Scriptable
	local mode = if CameraRig.mouseFree then Enum.MouseBehavior.Default else Enum.MouseBehavior.LockCenter
	if UserInputService.MouseBehavior~=mode then
		UserInputService.MouseBehavior=mode
	end
	UserInputService.MouseIconEnabled = CameraRig.mouseFree
	clock += dt

	dt = math.min(dt,.08)
	local target = CameraRig.lockTarget
	if target and not target.Parent then
		CameraRig.lockTarget = nil
		target = nil
	end

	local duo = CameraRig.duo
	if duo and not duo.Parent then
		CameraRig.duo = nil
		duo = nil
	end

	if not CameraRig.mouseFree then
		local mouse=UserInputService:GetMouseDelta()
		captureGrace=math.max(0,captureGrace-dt)
		if captureGrace>0 or mouse.Magnitude>450 then mouse=Vector2.zero end
		local delta = mouse + touchDelta * 2 + Vector2.new(CameraRig.stick.X,-CameraRig.stick.Y*.72)*dt*850
		touchDelta = Vector2.zero
		if not duo and not target then
			yaw -= delta.X * SENSITIVITY
			pitch = math.clamp(pitch - delta.Y * SENSITIVITY, -.84, 0.49)
		end
	end

	local rootPos = root.Position
	if not duo and duoSide~=0 then
		local forward = root.CFrame.LookVector
		yaw,pitch = math.atan2(-forward.X,-forward.Z),-.2
		returnFrom = if camPos then camPos-rootPos else nil
		returnFocus = (lookPos or rootPos)-rootPos
		recovery = 1
		duoSide = 0
	end
	local pivot = rootPos + Vector3.new(0, 1.64, 0)
	local distance,shoulder = SHOULDER.Z,SHOULDER.X
	local focus: Vector3
	if target then
		local previous = tracked
		local tPos = if previous and (previous-target.Position).Magnitude<9 then previous:Lerp(target.Position,damp(20,dt)) else target.Position
		tracked = tPos
		local flat = Vector3.new(tPos.X - rootPos.X, 0, tPos.Z - rootPos.Z)
		if flat.Magnitude > 1.65 then
			local wantYaw = math.atan2(-flat.X, -flat.Z)
			local drift = (wantYaw-yaw+math.pi)%(2*math.pi)-math.pi
			local limit = math.min(3.85*dt,.112)
			yaw += math.clamp(drift*damp(10,dt),-limit,limit)
		end
		pitch += (-.265-pitch)*damp(8,dt)
		local near = math.clamp((10-flat.Magnitude)/7,0,1)
		shoulder = 3.95+near*2.85
		distance = 11.25+math.clamp(flat.Magnitude*.095,0,3.5)-near*.85
		focus = rootPos:Lerp(tPos,.52)+Vector3.new(0,1.12,0)
	else
		tracked=nil
		focus = pivot + CFrame.fromEulerAnglesYXZ(pitch, yaw, 0).LookVector * 16
	end

	local actionMode=Players.LocalPlayer:GetAttribute("GOR_ActionCamera")~=false
	age+=dt
	local phase=math.clamp(age/(.43+.31*accent),0,1)
	local push=if actionMode then accent*math.sin(math.pi*phase^.62)^2 else 0
	local boss=CameraRig.boss
	local enemy=boss and boss:FindFirstChild("HumanoidRootPart") :: BasePart?
	local close=0
	if enemy and not duo and not CameraRig.mouseFree then
		local range=(enemy.Position-rootPos).Magnitude
		close=math.clamp((17-range)/10,0,1)
	end
	pressure+=((if actionMode then close else 0)-pressure)*damp(5,dt)
	local rot = CFrame.fromEulerAnglesYXZ(pitch, yaw, 0)
	local speed=root.AssemblyLinearVelocity*Vector3.new(1,0,1)
	local motion=if actionMode and not duo then 1 else 0
	pace+=(motion*math.clamp(speed.Magnitude/20,0,1)-pace)*damp(6,dt)
	lateral+=(motion*math.clamp(speed:Dot(rot.RightVector)/15,-1,1)-lateral)*damp(7,dt)
	impulse*=math.exp(-dt*5.4)*motion
	bank*=math.exp(-dt*6.2)*motion
	shoulder+=lateral*.65+bank*.53
	distance+=pace*.75-impulse*.92
	if target then
		distance-=pressure*.82
		shoulder+=pressure*.74
		focus+=Vector3.yAxis*pressure*.17
	end
	focus+=rot.RightVector*lateral*.49+Vector3.yAxis*(pace*.18-impulse*.16)
	local desired = pivot + rot * Vector3.new(shoulder, SHOULDER.Y, distance)
	if CameraRig.rest>.001 then
		local k=CameraRig.rest
		desired=desired:Lerp(rootPos+Vector3.new(9.7,1.55,-4.9),k)
		focus=focus:Lerp(rootPos+Vector3.new(-.2,-1.22,-2.8),k)
	elseif CameraRig.talk>.001 then
		local k=CameraRig.talk
		desired=desired:Lerp(rootPos+Vector3.new(6.32,1.54,5.88),k)
		focus=focus:Lerp(rootPos+Vector3.new(1.42,.59,-2.03),k)
	end

	if duo then
		-- Brawl and cutscene framing: both bodies in profile, from the side the
		-- camera was already on, a little behind the player's shoulder.
		local other = duo.Position
		local between = Vector3.new(other.X - rootPos.X, 0, other.Z - rootPos.Z)
		local gap = between.Magnitude
		local dir = if gap > 0.2 then between.Unit else root.CFrame.LookVector
		local side = Vector3.new(-dir.Z, 0, dir.X)
		local mid = Vector3.new((rootPos.X + other.X) / 2, rootPos.Y, (rootPos.Z + other.Z) / 2)
		if duoSide == 0 then
			duoSide = if camPos and (camPos - mid):Dot(side) < 0 then -1 else 1
		end
		local lift = math.max(0, other.Y-rootPos.Y)
		local high = math.clamp((lift-1.5)/3.5,0,1)
		pivot = mid + Vector3.new(0,1.1,0)
		local distanceOut = 11.8 + gap*.52 + high*3.4 - (if actionMode then math.clamp((8-gap)*.26,0,1.32) else 0)
		-- Follow the lift from a low three-quarter angle, widen on the throw.
		local arc = if actionMode then math.sin(clock*.95) else 0
		desired = mid + side*duoSide*(distanceOut-.62*arc) - dir*(3.6+arc*2.5) + Vector3.new(0,2.17+lift*.25+arc*.54,0)
		focus = mid + Vector3.new(0,1.1+lift*.43,0)
		-- Keep the player's forward heading independent of the profile shot.
		yaw = math.atan2(-dir.X,-dir.Z)
		pitch = -.2
		recovery = 0
	elseif recovery>0 and returnFrom then
		-- Orbit back at a safe radius instead of cutting through the pair.
		recovery = math.max(0,recovery-dt/.62)
		local a = 1-recovery*recovery*(3-2*recovery)
		local from,to = returnFrom,desired-rootPos
		local angle = lerpAngle(math.atan2(from.X,from.Z),math.atan2(to.X,to.Z),a)
		local radius = Vector2.new(from.X,from.Z).Magnitude*(1-a)+Vector2.new(to.X,to.Z).Magnitude*a
		desired = rootPos + Vector3.new(math.sin(angle)*radius,from.Y+(to.Y-from.Y)*a,math.cos(angle)*radius)
		local look = (focus-desired).Unit
		local turn = CFrame.lookAt(Vector3.zero,returnFocus-from):Lerp(CFrame.lookAt(Vector3.zero,look),a)
		focus = desired + turn.LookVector*((returnFocus-from).Magnitude*(1-a)+(focus-desired).Magnitude*a)
	end

	if push>0 then
		local toward=focus-desired
		if toward.Magnitude>4 then
			local side=toward.Unit:Cross(Vector3.yAxis)
			desired+=toward.Unit*(1.42*push)+side*(1.7*push*accentSide)-Vector3.yAxis*(.62*push)
			focus+=Vector3.yAxis*(.36*push)
		end
	end
	-- Keep the drone out of walls (world only: fighters never push the camera).
	local arena = workspace:FindFirstChild("Arena")
	local filter: Instance? = arena or character
	if filter ~= filtered then
		filtered = filter
		rayParams.FilterDescendantsInstances = { filter :: Instance }
		rayParams.FilterType = if arena then Enum.RaycastFilterType.Include else Enum.RaycastFilterType.Exclude
	end
	local arm = desired-pivot
	if arm.Magnitude>.01 then
		local hit = workspace:Spherecast(pivot,.36,arm,rayParams)
		if hit then desired = pivot + arm.Unit*math.max(.45,hit.Distance-.1) end
	end
	camPos = if camPos then camPos:Lerp(desired, damp(FOLLOW_STIFFNESS, dt)) else desired
	lookPos = if lookPos then lookPos:Lerp(focus, damp(LOOK_STIFFNESS, dt)) else focus
	local pos = camPos :: Vector3
	-- A pillar can slip between the pivot and the trailing spring during a dodge.
	local view = pos-pivot
	if view.Magnitude>.2 then
		local blocker = workspace:Raycast(pivot,view,rayParams)
		if blocker then
			pos=pivot+view.Unit*math.max(.35,blocker.Distance-.38)
			camPos=pos
		end
	end
	local look = lookPos :: Vector3

	-- Idle drift: a slow hand-held float so a static frame never feels dead.
	local drift = Vector3.new(math.noise(clock * 0.35, 1.3), math.noise(clock * 0.3, 7.1), 0) * (if actionMode then .082 else 0)
	local cf = CFrame.lookAt(pos, look) * CFrame.new(drift) * CFrame.Angles(0, 0, if actionMode then math.rad(.4*math.noise(clock*.25,3.3)-lateral*.84+bank*.96+push*accentSide*2.4) else 0)

	-- Impact shake.
	local t = Effects.trauma
	if t > 0 then
		local s = t * t * CameraRig.shakeStrength * (if actionMode then .75 else .12)
		local n = clock * 28
		cf *= CFrame.new(math.noise(n, 11) * MAX_SHAKE_OFFSET * s, math.noise(n, 23) * MAX_SHAKE_OFFSET * s, 0)
			* CFrame.Angles(
				math.noise(n, 31) * MAX_SHAKE_ANGLE * s,
				math.noise(n, 41) * MAX_SHAKE_ANGLE * s,
				math.noise(n, 53) * MAX_SHAKE_ANGLE * s
			)
		Effects.trauma = math.max(0, t - dt * 2.45)
	end

	local wantFov = BASE_FOV - push*7.8 - (if target and not duo then pressure*1.7 else 0) + pace*4.2 - impulse*5.8 - (if actionMode then SLOW_FOV else 0) * math.clamp(1 - CameraRig.slow, 0, 1) - (if duo then DUO_FOV else 0)
	fov += (wantFov - fov) * damp(7, dt)
	camera.FieldOfView = fov-10*CameraRig.rest-13*CameraRig.talk
	camera.CFrame = cf
	camera.Focus = CFrame.new(look)
	if lens.Enabled then
		local front=(rootPos-pos).Magnitude
		local rear=if enemy then (enemy.Position-pos).Magnitude else front+8
		lens.FocusDistance=(front+rear)*.5
		lens.InFocusRadius=math.abs(rear-front)*.5+6
		lens.FarIntensity=if duo then .22 else .088+pressure*.052
	end
	fadeOccluder(cf.Position, dt)
end

function CameraRig.start()
	lens.Enabled=Players.LocalPlayer:GetAttribute("GOR_Film")~=false
	lens.Parent=game:GetService("Lighting")
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		local look = root.CFrame.LookVector
		yaw = math.atan2(-look.X, -look.Z)
	end
	RunService:BindToRenderStep("GoRCamera", Enum.RenderPriority.Camera.Value + 1, step)
end

function CameraRig.snapBehind(root: BasePart)
	duoSide,recovery,returnFrom = 0,0,nil
	lateral,pace,pressure,impulse,bank=0,0,0,0,0
	age=10
	captureGrace=.14
	touchDelta=Vector2.zero
	local look = root.CFrame.LookVector
	yaw = math.atan2(-look.X, -look.Z)
	pitch = -0.2
	camPos, lookPos, tracked = nil, nil, nil
end

return CameraRig
