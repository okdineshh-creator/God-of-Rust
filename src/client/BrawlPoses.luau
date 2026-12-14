--!strict
-- Paired R15 fallback. The server moves the roots. One simulation clock
-- samples both bodies, with separate opt-outs for authored animation hooks.
local RunService = game:GetService("RunService")
local Motion = require(game:GetService("ReplicatedStorage").Shared.Combat.BrawlMotion)

type Joint = AnimationConstraint | Motor6D
type Actor = {
	model: Model, root: BasePart, joints: {[string]: Joint}, offsets: {[string]: CFrame},
	last: Vector3, stride: number, weight: number, enabled: boolean,
}
local Poses = {}
local hero: Actor? = nil
local rival: Actor? = nil
local stage,phase,anim = "","",""
local elapsed, duration, meter, target, contact = 0,0,0,0,0
local clock = 0
local rad = math.rad
local roles = {"Waist","Neck","RightShoulder","LeftShoulder","RightElbow","LeftElbow",
	"RightHip","LeftHip","RightKnee","LeftKnee","RightAnkle","LeftAnkle","Root"}

local function write(j: Joint, offset: CFrame)
	if j:IsA("Motor6D") then
		j.Transform = offset
	else
		(j :: AnimationConstraint).Transform = offset
	end
end

local function restore(a: Actor?)
	if not a or not a.enabled then return end
	for _,j in a.joints do
		if j.Parent then write(j,CFrame.identity) end
	end
end

local function bind(a: Actor?, model: Model?, enabled: boolean): Actor?
	if a and model==a.model then
		if a.enabled and not enabled then restore(a) end
		if not enabled then table.clear(a.offsets) end
		a.enabled = enabled
		return a
	end
	restore(a)
	local root = model and model:FindFirstChild("HumanoidRootPart")
	if not model or not root or not root:IsA("BasePart") then return nil end
	local joints: {[string]: Joint} = {}
	for _,name in roles do
		local j = model:FindFirstChild(name,true)
		if j and (j:IsA("AnimationConstraint") or j:IsA("Motor6D")) then joints[name]=j :: Joint end
	end
	return { model=model, root=root, joints=joints, offsets={}, last=root.Position, stride=0, weight=0, enabled=enabled }
end

function Poses.play(player: Model?, boss: Model?, playerFallback: boolean, bossFallback: boolean,
	beat: string, part: string, seconds: number, result: string?, travel: number?)
	hero = bind(hero,player,playerFallback)
	rival = bind(rival,boss,bossFallback)
	stage,phase,anim = beat,part,result or ""
	elapsed,duration,contact = 0,math.max(.01,seconds),travel or 0
	if part=="Intro" then meter,target = 0,0 end
end

function Poses.progress(f: number)
	target = f
end

function Poses.reset()
	restore(hero)
	restore(rival)
	hero,rival = nil,nil
end

function Poses.release()
	phase,elapsed = "Release",0
end

-- Waist pitch, twist, shoulders, elbow flexion, knee flexion, lateral lean.
-- The hips initiate each shift, with the head and forearms trailing.
local function pose(boss: boolean): (number,number,number,number,number,number,number,number)
	local t = elapsed
	local result = phase=="Result"
	local effort = math.sin(clock*9)*3 + math.sin(clock*4)*2
	local swing = Motion.ease(t/math.max(.07,contact))
	local recoil = Motion.ease((t-contact)/.085)*(1-Motion.ease((t-contact-.1)/.23))
	if stage=="HandCut" then
		local u = t/duration
		local wind = Motion.ease((u-.21)/.22)
		local cut = Motion.ease((u-.46)/.09)
		local flinch = Motion.ease((u-.54)/.07)
		local settle = Motion.ease((u-.61)/.28)
		if boss then
			return -7-14*cut+15*settle, -42*wind+88*cut-36*settle, 48+100*wind-110*cut, 34+32*wind-40*settle, 36-28*cut, 38, 21+16*cut-22*settle, -8*cut
		end
		return -14+41*flinch-48*settle, 25*wind-58*flinch+47*settle, 57+28*wind-75*flinch, 36+46*flinch, 44-22*wind+28*settle, 44+39*flinch, 30+24*settle, 16*flinch-8*settle
	elseif stage=="Thrown" then
		local rise = if result then Motion.ease(t/.58) else 0
		if boss then return -18+16*rise,25-20*rise,78-54*rise,43-29*rise,12,32,25-16*rise,0 end
		local fall = Motion.ease((t/duration-.55)/.45)
		local land = if result then 1-rise else fall
		return (if result then 0 else 24*(1-fall))-41*land,-25*land,52-39*rise,74-57*rise,20,35,15+66*land,-13*land
	elseif anim=="ThrownOff" or anim=="Headbutt" or anim=="ShakenOff" or anim=="TwistsFree" or anim=="Dropped" then
		if anim=="ShakenOff" and t>.32 then
			local recover = Motion.ease((t-.32)/.55)
			if boss then return -5,24*(1-recover),30-13*recover,16,12,15,19-6*recover,0 end
			return -22+18*recover,15-14*recover,53-34*recover,57-39*recover,32,24+53*recover,54-42*recover,14-14*recover
		end
		if boss then return -19+14*swing,24,84-54*swing,78-62*swing,8,15,29-10*swing,0 end
		return 32-54*swing,-29+44*swing,24+29*swing,85-28*swing,32,24,22+32*swing,14
	elseif stage=="Lift" or stage=="Slam" then
		local high = if stage=="Slam" then 1 elseif result then .72+.28*swing else meter*.72
		local down = if anim=="Slam" then swing else 0
		local stand = if anim=="Slam" then Motion.ease((t-contact-.22)/.76) else 0
		if boss then return -22*(1-high)+7*high,10*(1-down),72-55*high,88-67*high,34-25*down,30-20*down,32-25*down,7*(1-down) end
		return -28+42*high-52*down+33*stand,14-21*down,55+106*high-95*down-48*stand,58+102*high-91*down-54*stand,
			58-48*high+20*down,54-44*high+19*down,66-46*high+48*down-54*stand,effort*(1-high)
	elseif stage=="Bind" or stage=="Struggle" then
		local press = if stage=="Struggle" then 1-meter else 0
		local caught = if stage=="Struggle" then 1 elseif result then swing else 0
		local snap = if anim=="Snap" then Motion.ease(t/.22) else 0
		local shove = if anim=="Snap" then Motion.ease((t-.52)/.76) else 0
		if boss then
			return -6-11*caught+effort-12*shove,-25+33*caught+21*shove,142-53*caught-54*snap+38*shove,
				110-38*caught-46*snap+33*shove,30-22*caught,26,27+11*press,-6
		end
		return -13+27*press+24*snap,28-51*snap,82+effort-63*snap,71-34*snap,59+13*press-47*snap,40,33+26*press,8+8*press
	elseif stage=="Counter" then
		local slip = if result then Motion.ease(t/.14) else 0
		if boss then return 4-28*slip,-10+15*slip,43,54,50,44,20+24*slip,7 end
		return -7-24*slip,8-41*slip,58+24*slip,64,54-39*slip,42,37+32*slip,-38*slip
	elseif stage=="Drag" or stage=="Opening" then
		local pull = if anim=="Kneels" then 1 else meter
		if boss then return -8-8*pull,14,56-26*pull,39,36,25,24+57*pull,12*pull end
		return -22+30*pull,-23+36*pull,44,111-50*pull,66,10+46*pull,30+24*pull,-9
	elseif stage=="Strike" or string.sub(stage,1,6)=="Pummel" then
		local final = stage=="Strike"
		local sign = if stage=="Pummel2" then -1 else 1
		local hit = if result then Motion.ease(t/(if final then .16 else .085)) else 0
		local loosen = if final and result then Motion.ease((t-.36)/.58) else 0
		if boss then
			local rock = if final then hit else recoil
			return -8+28*rock,sign*32*rock,42-28*rock,56-39*rock,55-38*rock,42,if final then 78-68*hit else 29,12*sign*rock
		end
		local arm = if final then 150-93*hit else 39+52*hit
		local elbow = 82-73*hit
		return -4-21*hit+22*loosen,sign*(-37+70*hit-31*loosen),if sign>0 then arm-40*loosen else 73,
			if sign<0 then arm else 79-65*loosen,if sign>0 then elbow else 30,if sign<0 then elbow else 28,31+14*hit-32*loosen,sign*8
	end
	-- Shoulder charge, then opposing pressure in the clinch.
	local force = if stage=="Charge" then Motion.ease(t/duration) else meter
	if result then force=1 end
	if boss then return -14+21*force+effort,-14,63,62,36,39,25+17*force,7 end
	return -27+11*force-effort,18,72+effort,76-effort,29,27,39-12*force,-9
end

local function sample(a: Actor?, boss: boolean, dt: number)
	if not a or not a.enabled or not a.root.Parent then return end
	local pitch,yaw,right,left,re,le,knee,roll = pose(boss)
	-- Crone's idle rig already has an 85 degree bend in the injured elbow.
	if not boss then le -= 85 end
	local travel = (a.root.Position-a.last):Dot(a.root.CFrame.LookVector)
	a.last = a.root.Position
	local walking = stage=="HandCut" or stage=="Charge" or stage=="Opening" or stage=="Bind" or stage=="Clinch"
	a.stride += math.clamp(travel,-1,1)*(if boss then .86 else 1.12)
	local retreat = not boss and phase=="Result" and (anim=="Slam" or anim=="Falls") and elapsed>contact
	local weight = if (walking and phase=="Intro") or retreat then math.min(1,math.abs(travel)/math.max(.001,dt*6)) else 0
	a.weight += (weight-a.weight)*(1-math.exp(-dt*15))
	local stride = 29*a.weight*math.sin(a.stride)
	local function joint(name: string, offset: CFrame, rate: number)
		local j = a.joints[name]
		if not j or not j.Parent then return end
		local from = a.offsets[name] or CFrame.identity
		local to = if phase=="Release" then CFrame.identity else offset
		local cf = from:Lerp(to,1-math.exp(-rate*dt))
		a.offsets[name] = cf
		write(j,cf)
	end
	local function angle(name: string, x: number, y: number, z: number, rate: number)
		joint(name,CFrame.fromEulerAnglesYXZ(rad(x),rad(y),rad(z)),rate)
	end
	local pace = if phase=="Result" then 34 else 16
	local drop = (1-math.cos(rad(knee/2)))*a.root.Size.Y*1.15
	joint("Root",CFrame.new(0,-drop,0)*CFrame.Angles(0,rad(yaw*.22),rad(roll*.2)),pace+5)
	angle("Waist",pitch,yaw*.78,roll,pace)
	angle("Neck",-pitch*.58,-yaw*.63,-roll*.44,pace*.64)
	angle("RightShoulder",right,19,8,pace)
	angle("LeftShoulder",left,-19,-8,pace)
	angle("RightElbow",re,0,0,pace*.88)
	angle("LeftElbow",le,0,0,pace*.88)
	for _,side in {"Left","Right"} do
		local s = if side=="Left" then -1 else 1
		local step = (stride+9)*s
		angle(side.."Hip",knee/2+step,-s*6,s*6,pace)
		angle(side.."Knee",-knee,0,0,pace)
		angle(side.."Ankle",knee/2-step,0,-s*6,pace)
	end
end

RunService.PreSimulation:Connect(function(dt)
	if not hero and not rival then return end
	elapsed += dt
	clock += dt
	if phase=="Release" and elapsed>.36 then
		Poses.reset()
		return
	end
	meter += (target-meter)*(1-math.exp(-dt*10))
	sample(hero,false,dt)
	sample(rival,true,dt)
end)

function Poses.unarmed(actor: Model): boolean
	return rival~=nil and rival.model==actor and stage~="Bind" and stage~="Struggle" and stage~="HandCut"
end
function Poses.offsets(model: Model): {[string]: CFrame}?
	for _,a in {hero,rival} do
		if a and a.model==model and a.enabled then return a.offsets end
	end
	return nil
end
return Poses
