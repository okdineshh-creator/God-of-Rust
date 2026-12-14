--!nonstrict
-- Solve in the visual rig's own coordinates. Its root stays over the server
-- capsule. A planted ankle holds its world position until the next step.
local Motion=require(game.ReplicatedStorage.Shared.Combat.DuelMotion)
local Condition=require(script.Parent.Condition)
local v,cf,ang=Vector3.new,CFrame.new,CFrame.Angles
local up,flat=Vector3.yAxis,v(1,0,1)

-- Tuning. Angles in radians; points and lengths in rig units (x unit), in
-- the visual root's space: +X right, +Y up, -Z forward, ground at 0.
-- Fighting stance: weight settles over the rear foot, blade across the body.
local STANCE_BACK_X=.07  -- pelvis toward the rear foot's side
local STANCE_BACK_Z=.1   -- pelvis back over the rear foot
local STANCE_SINK=.03    -- a little more bend in both knees
local STANCE_BLADE=.07   -- sword wrist turned across the body while on guard
-- IronHeel: a front kick with the right leg through the foot solver.
local KICK_CHAMBER=.42   -- clip seconds before the hit the knee starts to lift
local KICK_SNAP=.09      -- clip seconds before the hit the leg snaps out
local KICK_HOLD=.35      -- clip seconds the leg stays out after the hit
local KICK_RELEASE=.3    -- clip seconds to put the foot back down
local KICK_CHAMBER_AT=v(.55,2.3,-1.25) -- foot at the chamber: knee high
local KICK_SNAP_AT=v(.4,2.9,-3.1)      -- foot at full extension, waist high
local KICK_LEAN=.16      -- upper body leans back against the kick
-- Pike attacks: the right hand drives, the left hand rides the shaft.
local PIKE_HOLD=.3       -- clip seconds the strike pose is held into recovery
local PIKE_RELEASE=.5    -- clip seconds to hand back to the clip
local PIKE_IDLE_HAND=v(.78,3.2,.25)    -- guard: sword hand at the hip
local PIKE_IDLE_TURN=ang(-1.38,0,0)    -- shaft levelled at the opponent, tip a little high
local THRUST_DRIVE=.2    -- clip seconds of the forward drive before the hit
local THRUST_BACK=v(.8,3.3,.5)         -- hand drawn back at the hip
local THRUST_OUT=v(.5,3.8,-2.2)        -- hand driven out in front
local THRUST_PITCH=-1.5  -- shaft level
local THRUST_LUNGE=.9    -- pelvis forward at the hit
local THRUST_SINK=.25    -- pelvis drop at the hit
local THRUST_LEAN=.3     -- torso pitched into the thrust
local THRUST_COIL=.22    -- torso turned back (right) during the wind-up
local REAP_FROM,REAP_TO=1.2,-1.1 -- shaft direction (rad about vertical, + is right) across the sweep
local REAP_SWEEP=.42     -- clip seconds of the sweep, ending .14 s after the hit
local REAP_RADIUS=1.35   -- hand distance from the body's axis
local REAP_HEIGHT=2.9    -- hand height: low, the tip near the ground
local REAP_PITCH=-1.75   -- shaft tilted slightly down
local REAP_SINK=.35      -- pelvis drop
local REAP_LEAN=.18      -- torso bent forward
local REAP_TWIST=.4      -- torso follows the shaft
local VAULT_HIGH=v(.45,6.4,-.2)        -- hand raised over the head
local VAULT_LOW=v(.35,3.9,-1.5)        -- hand at the end of the plunge
local VAULT_PITCH_HIGH,VAULT_PITCH_LOW=-2.2,-2.45 -- shaft pointed forward and down
local VAULT_RAISE=.4     -- clip seconds of the raise, from .65 s before the hit
local VAULT_DRIVE=.12    -- clip seconds of the plunge before the hit
local VAULT_ARCH=.12     -- back arched while raised
local VAULT_FOLD=.26     -- torso folded over the plunge
local VAULT_SINK=.3      -- pelvis drop on the plunge
local LEFT_FINGERS={"index_01_l","middle_01_l","ring_01_l","pinky_01_l"}
local function damp(rate,dt) return 1-math.exp(-rate*dt) end
local function align(a,b)
	local axis=a:Cross(b)
	if axis.Magnitude<.00001 then return CFrame.identity end
	return CFrame.fromAxisAngle(axis.Unit,math.atan2(axis.Magnitude,a:Dot(b)))
end
local function localPose(b) return b.CFrame*b.Transform end
local function leg(bones,hipFrame,side,point,weight,toe,roll)
	local suffix=if side<0 then "_l" else "_r"
	local thigh,calf,foot=bones["thigh"..suffix],bones["calf"..suffix],bones["foot"..suffix]
	local origin=hipFrame*thigh.CFrame
	local delta=point-origin.Position
	if delta.Magnitude<.01 then return end
	local upper,lower=calf.CFrame.Position,foot.CFrame.Position
	local span,x,h=Motion.reach(upper.Magnitude,lower.Magnitude,delta.Magnitude)
	local axis=delta.Unit
	local pole=v(.31*side,0,-1)
	local bend=pole-axis*pole:Dot(axis)
	if bend.Magnitude<.01 then return end
	local knee=axis*x+bend.Unit*h
	local r1=align(upper,knee)
	local r2=align(lower,axis*span-knee)
	local ankle=ang(0,-side*toe,0)*ang(roll,0,0)
	thigh.Transform=thigh.Transform:Lerp(origin.Rotation:Inverse()*r1,weight)
	calf.Transform=calf.Transform:Lerp(r1:Inverse()*r2,weight)
	foot.Transform=foot.Transform:Lerp(r2:Inverse()*ankle,weight)
end

local function plant(s,dt,root,weight,drive,speed)
	local b=s.driver.player.bones
	local d=s.motion
	local unit=d.unit
	local hip=localPose(b.Root)*localPose(b.pelvis)
	local facing=if s.id=="Crone" then 1 else -1
	local width=if s.id=="Grell" then .97 elseif s.id=="Crone" then .89 else .83
	local maxError,leader=0,0
	local kick=d.kick or 0
	for side=-1,1,2 do
		local f=d.feet[side]
		local ankleY=if side==-1 then .40 else .35
		local sideStep=math.clamp(root.RightVector:Dot(d.velocity)/10,-1,1)
		local offset=v(side*(width+.09*math.abs(sideStep)),ankleY,side*facing*(.78-.31*drive)+sideStep*.08)*unit
		local home=root*offset
		f.home=home
		if not f.pos or weight<.1 or (home-f.pos).Magnitude>4*unit then
			f.pos,f.start,f.t=home,nil,1
		end
		local error=((home-f.pos)*flat).Magnitude
		if error>maxError then maxError,leader=error,side end
	end
	if d.step and not d.feet[d.step].start then d.step=nil end
	if not d.step and maxError>(.34-.18*drive)*unit then
		local side=if d.lastFoot and drive>.16 and (d.feet[-d.lastFoot].home-d.feet[-d.lastFoot].pos).Magnitude>.17*unit then -d.lastFoot else leader
		local f=d.feet[side]
		d.step,d.lastFoot=side,side
		f.t,f.start=0,f.pos
		f.duration=math.clamp(1.34*unit/math.max(1,speed),.111,.208)
	end
	for side=-1,1,2 do
		local f=d.feet[side]
		local roll=0
		if f.start then
			f.t=math.min(1,f.t+dt/f.duration)
			local a,lift=Motion.stride(f.t)
			local lead=d.velocity*math.min(f.duration*.54,unit/math.max(speed,1))
			f.pos=f.start:Lerp(f.home+lead,a)+up*(lift*(.18+drive*.21)*unit)
			roll=-lift*.18*drive
			if f.t>=1 then f.start=nil end
		end
		local point,legWeight=root:PointToObjectSpace(f.pos),weight
		if side==1 and kick>.001 then
			-- The kicking foot leaves its plant; the planted record stays put
			-- so the foot comes back down where it left.
			point=point:Lerp(d.kickPoint,kick)
			legWeight=math.max(weight,kick)
			roll*=1-kick
		end
		leg(b,hip,side,point,legWeight,if side*facing>0 then .38 else .095,roll)
	end
end
-- Preserve elbow bend and solve a new hand arc in chest space for the
-- narrow attack. It needs a different silhouette from the wide sweep.
local function reachArm(b,side,chest,point,orientation,amount)
	local upper,lower,hand=b["upperarm"..side],b["lowerarm"..side],b["hand"..side]
	local shoulder=chest*localPose(b["clavicle"..side])*upper.CFrame
	local dir=point-shoulder.Position
	if dir.Magnitude<.01 then return end
	local first,second=lower.CFrame.Position,hand.CFrame.Position
	local span,x,h=Motion.reach(first.Magnitude,second.Magnitude,dir.Magnitude)
	local pole=v(if side=="_r" then .72 else -.72,-1,.1)
	local axis=dir.Unit
	local bend=pole-axis*pole:Dot(axis)
	if bend.Magnitude<.01 then return end
	local elbow=axis*x+bend.Unit*h
	local r1,r2=align(first,elbow),align(second,axis*span-elbow)
	upper.Transform=upper.Transform:Lerp(shoulder.Rotation:Inverse()*r1,amount)
	lower.Transform=lower.Transform:Lerp(r1:Inverse()*r2,amount)
	hand.Transform=hand.Transform:Lerp(r2:Inverse()*orientation,amount)
end
local function chestOf(b)
	return localPose(b.Root)*localPose(b.pelvis)*localPose(b.spine_01)*localPose(b.spine_02)*localPose(b.spine_03)
end
-- The attack id arrives as the boss's GOR_Move attribute (set by the server
-- with each attack hook) and is cached by Condition.watch.
local function signature(s,b,a,unit)
	local id=if s.cond then s.cond.move else s.source:GetAttribute("GOR_Move")
	local t=a.t
	local hit=a.hits[1] or .6
	local fade=Motion.smooth(t/.17)*Motion.smooth((a.track.length-t)/.32)
	if a.ending then fade*=1-Motion.smooth(a.ending/.16) end
	local keep=fade*(1-Motion.smooth((t-hit-PIKE_HOLD)/PIKE_RELEASE))
	if id=="IronHeel" then
		-- Chamber on the wind-up, snap on the strike, hold into recovery.
		local chamber=Motion.smooth((t-hit+KICK_CHAMBER)/(KICK_CHAMBER-KICK_SNAP))
		local snap=Motion.smooth((t-hit+KICK_SNAP)/KICK_SNAP)
		local release=Motion.smooth((t-hit-KICK_HOLD)/KICK_RELEASE)
		local kick=chamber*(1-release)*fade
		s.motion.kick=kick
		s.motion.kickPoint=KICK_CHAMBER_AT:Lerp(KICK_SNAP_AT,snap*(1-release))*unit
		b.spine_01.Transform*=ang(KICK_LEAN*kick,0,0)
		b.spine_03.Transform*=ang(KICK_LEAN*.4*kick,0,0)
	elseif id=="PikeThrust" then
		local push=Motion.smooth((t-hit+THRUST_DRIVE)/THRUST_DRIVE)
		local coil=Motion.smooth(t/.3)*(1-push)
		b.pelvis.Transform=cf(v(0,-THRUST_SINK*push*keep,-THRUST_LUNGE*push*keep)*unit)*b.pelvis.Transform
		b.spine_01.Transform*=ang(-THRUST_LEAN*push*keep,(.08*push-THRUST_COIL*coil)*keep,0)
		reachArm(b,"_r",chestOf(b),THRUST_BACK:Lerp(THRUST_OUT,push)*unit,ang(THRUST_PITCH,0,0),keep)
	elseif id=="PikeReap" then
		local sweep=Motion.smooth((t-hit+REAP_SWEEP-.14)/REAP_SWEEP)
		local dir=REAP_FROM+(REAP_TO-REAP_FROM)*sweep
		b.pelvis.Transform=cf(0,-REAP_SINK*keep*unit,0)*b.pelvis.Transform
		b.spine_01.Transform*=ang(-REAP_LEAN*keep,-dir*REAP_TWIST*keep,0)
		local hand=v(math.sin(dir)*REAP_RADIUS+.2,REAP_HEIGHT,-math.cos(dir)*REAP_RADIUS)*unit
		reachArm(b,"_r",chestOf(b),hand,ang(0,-dir,0)*ang(REAP_PITCH,0,0),keep)
	elseif id=="PikeVault" then
		local raise=Motion.smooth((t-hit+.65)/VAULT_RAISE)
		local drive=Motion.smooth((t-hit+VAULT_DRIVE)/VAULT_DRIVE)
		b.pelvis.Transform=cf(0,-VAULT_SINK*drive*keep*unit,0)*b.pelvis.Transform
		b.spine_01.Transform*=ang((VAULT_ARCH*raise*(1-drive)-VAULT_FOLD*drive)*keep,0,0)
		local pitch=VAULT_PITCH_HIGH+(VAULT_PITCH_LOW-VAULT_PITCH_HIGH)*drive
		reachArm(b,"_r",chestOf(b),VAULT_HIGH:Lerp(VAULT_LOW,drive)*unit,ang(pitch,0,0),keep*raise)
	elseif id=="Thrust" and a.short=="Atk_Sweep" then
		local push=Motion.smooth((t-hit+.23)/.23)*(1-Motion.smooth((t-hit-.07)/.32))
		b.spine_01.Transform=b.spine_01.Transform:Lerp(ang(-.07-.18*push,-.29+.5*push,0),fade)
		b.spine_02.Transform=b.spine_02.Transform:Lerp(CFrame.identity,fade)
		b.spine_03.Transform=b.spine_03.Transform:Lerp(ang(.05,.055,0),fade)
		local chest=chestOf(b)
		local hand=v(.79-.47*push,3.79-.34*push,-.97-1.47*push)*unit
		local orientation=ang(-1.62-.09*push,-.065,.04)
		reachArm(b,"_r",chest,hand,orientation,fade)
		reachArm(b,"_l",chest,hand+v(-.28,.08,.44)*unit,ang(-.58,-.4,.29),fade)
	elseif id=="GuardChop" then
		b.spine_02.Transform*=ang(-.13*fade,.19*fade,-.24*fade)
		b.head.Transform*=ang(.04*fade,-.14*fade,.21*fade)
	elseif id=="Backhand" then
		b.spine_03.Transform*=ang(-.19*fade,-.06*fade,.19*fade)
		b.upperarm_r.Transform*=ang(-.26*fade,0,.12*fade)
	elseif id=="Uproot" then
		local gather=fade*(1-Motion.smooth((t-hit+.22)/.25))
		b.pelvis.Transform=cf(0,-.38*gather*unit,0)*b.pelvis.Transform
		b.spine_02.Transform*=ang(-.32*gather,.37*gather,-.19*gather)
	elseif id=="Shove" then
		b.spine_03.Transform*=ang(-.1*fade,.34*fade,.08*fade)
		b.upperarm_l.Transform*=ang(.22*fade,0,.1*fade)
	end
end
-- Resolve a second grip using the current elbow plane. An interpolated
-- rotation alone can make the two palms overlap midway through a swing.
-- The target comes from the original rest distance in the gripping hand.
-- `lead` (optional): the second grip in the sword hand's frame, in studs,
-- used for the pike's forward hand.
local function supportHand(b,s,amount,lead)
	if amount<.001 then return end
	local grip=localPose(b.clavicle_r)*localPose(b.upperarm_r)*localPose(b.lowerarm_r)*localPose(b.hand_r)
	local offset=if lead then lead elseif s.id=="Crone" then v(.155,-.13,.33)*s.motion.unit else v(0,-.456,0)*s.motion.unit
	local point=grip*offset
	local upper,lower,hand=b.upperarm_l,b.lowerarm_l,b.hand_l
	local shoulder=localPose(b.clavicle_l)*localPose(upper)
	local elbow=shoulder*localPose(lower)
	local wrist=elbow*localPose(hand)
	local delta=point-shoulder.Position
	if delta.Magnitude<.05 then return end
	local axis=delta.Unit
	local first,second=elbow.Position-shoulder.Position,wrist.Position-elbow.Position
	local span,x,h=Motion.reach(first.Magnitude,second.Magnitude,delta.Magnitude)
	local pole=first+v(-.19,-.29,.05)*s.motion.unit
	local bend=pole-axis*pole:Dot(axis)
	if bend.Magnitude<.01 then return end
	local joint=axis*x+bend.Unit*h
	local a=align(first,joint)
	local c=align(second,axis*span-joint)
	local function correct(bone,correction)
		local desired=correction*bone.Transform.Rotation
		bone.Transform=bone.Transform:Lerp(cf(bone.Transform.Position)*desired,amount)
	end
	local parent=localPose(b.clavicle_l).Rotation
	correct(upper,parent:Inverse()*a*parent)
	correct(lower,shoulder.Rotation:Inverse()*a:Inverse()*c*shoulder.Rotation)
	correct(hand,elbow.Rotation:Inverse()*c:Inverse()*elbow.Rotation)
end

-- All variation comes from the action or the actor. No new random offset
-- is sampled between adjacent frames. Fade deviations to zero at contact.
local function gesture(b,d,a)
	if not a then return end
	local f=Motion.smooth(a.fade)
	local t=a.t
	if a.ending then f*=1-Motion.smooth(a.ending/.16) end
	if a.loop then
		f*=.55+.45*math.sin(d.clock*1.55)
	else
		f*=Motion.smooth((a.track.length-t)/.18)
	end
	for _,hit in a.hits do
		f*=Motion.smooth((math.abs(t-hit)-.013)/.115)
	end
	local lift,turn,effort=a.lift*f,a.turn*f,a.effort*f
	b.spine_03.Transform*=ang(.038*effort,.064*turn,-.042*lift)
	b.neck_01.Transform*=ang(-.022*effort,-.05*turn,.036*lift)
	b.clavicle_r.Transform*=ang(.085*lift,-.082*turn,0)
	b.upperarm_r.Transform*=ang(.098*lift,.086*turn,.062*effort)
	b.lowerarm_r.Transform*=ang(.062*effort-.067*lift,0,.021*turn)
	b.hand_r.Transform*=ang(-.045*lift,.029*turn,-.046*effort)
	b.clavicle_l.Transform*=ang(-.061*lift,.062*turn,0)
	b.upperarm_l.Transform*=ang(-.088*lift,-.061*turn,-.085*effort)
end

local DuelPose={}
-- The left palm braces, the feet draw in, then the pelvis rises over them.
-- Solve ankles against the ground instead of folding both legs in mid-air.
function DuelPose.rise(s,amount)
	local b=s.driver.player.bones
	local u=s.driver.player.scale/3.52832
	local k=Motion.smooth(amount/.8)
	local down=Motion.smooth((amount-.42)/.56)
	local brace=Motion.smooth((amount-.25)/.45)
	local push=math.sin(k*math.pi)
	local breath=.018*math.sin(s.driver.idleT*3.2)
	b.Root.Transform=b.Root.Transform:Lerp(CFrame.identity,k)
	b.pelvis.Transform=b.pelvis.Transform:Lerp(cf(v(0,-2.74,.25)*u),k)
	b.spine_01.Transform=b.spine_01.Transform:Lerp(ang(.36*down-.38*(1-down),-.15,-.11),k)
	b.spine_02.Transform=b.spine_02.Transform:Lerp(ang(.46*down-.31*(1-down)+breath,.12,-.07),k)
	b.spine_03.Transform=b.spine_03.Transform:Lerp(ang(.39*down-.14*(1-down),.06,0),k)
	b.neck_01.Transform=b.neck_01.Transform:Lerp(ang(-.14-.22*down,0,.12),k)
	b.head.Transform=b.head.Transform:Lerp(ang(-.22+.25*push,.27,.08),k)
	local grounded=Motion.smooth(amount/.16)
	local hip=localPose(b.Root)*localPose(b.pelvis)
	local chest=hip*localPose(b.spine_01)*localPose(b.spine_02)*localPose(b.spine_03)
	leg(b,hip,-1,v(-.72-.29*down,.4,-.65-1.1*down)*u,grounded,.36,.22*down)
	leg(b,hip,1,v(.8,.36,.44-2.9*down)*u,grounded,.2,.47*down)
	reachArm(b,"_l",chest,v(-1.18,.29,.46+1.31*down)*u,ang(-.33,.25,-.42),brace)
	reachArm(b,"_r",chest,v(1.12,.92+.42*push,.11-.64*down)*u,ang(-.16,-.52,.12),k)
end
function DuelPose.hit(s,scale)
	if not s or not s.motion then return end
	local d=s.motion
	d.hitTime,d.power,d.sign=0,scale,-d.sign
end
local special={Death=true,GuardBreak=true,Broken=true,BrokenLoop=true,BrokenEnd=true,PhaseChange=true,Crit=true,Heal=true,Dodge=true,Stagger=true,Recoil=true}
function DuelPose.step(s,dt,target)
	local driver=s.driver
	local b=driver.player.bones
	local root=s.model.RootPart.CFrame
	if not s.motion then
		s.motion={unit=driver.player.scale/3.52832,feet={[-1]={},[1]={}},last=root,
			velocity=Vector3.zero,clock=driver.phase,weight=0,look=0,bank=0,hitTime=1,power=0,sign=1,ready=0,pressure=0,kick=0}
		-- One breath clock: the healthy idle breathes exactly as before.
		if s.cond then s.cond.phase=driver.phase end
	end
	local d=s.motion
	local player=s.id=="Crone"
	local guard=s.id=="Grell"
	local cond=s.cond
	local velocity=(root.Position-d.last.Position)*flat/math.max(.001,dt)
	if velocity.Magnitude>65 or dt<=0 then velocity=Vector3.zero end
	local delta=d.last:ToObjectSpace(root)
	local turn=math.clamp(-delta.LookVector.X/math.max(dt,.001),-4,4)
	d.last=root
	d.velocity=d.velocity:Lerp(velocity,damp(17,dt))
	local speed=d.velocity.Magnitude
	local drive=math.clamp(speed/11,0,1)
	local move=root:VectorToObjectSpace(d.velocity)
	local action=driver.action
	local short=if action then action.short else ""
	local dead=if cond then cond.dead else s.source:GetAttribute("State")=="Dead"
	local relax=special[short] or not target or dead or root.UpVector.Y<.87
	local localTarget=if target then root:PointToObjectSpace(target.Position) else v(0,0,-80)
	local facing=math.clamp(-localTarget.Z/math.max(localTarget.Magnitude,.1)*2,0,1)
	local close=1-Motion.smooth((localTarget.Magnitude-10)/16)
	local pressure=close*facing
	d.pressure+=(pressure-d.pressure)*damp(6,dt)
	local busy=short~="" and short~="Guard" and short~="GuardUp"
	local planted=(1-Motion.smooth((speed/d.unit-8.3)/5.8))*(if player then .55+.45*d.pressure else 1)
	d.weight+=((if relax then 0 else planted)-d.weight)*damp(if relax then 28 else 12,dt)
	d.ready+=((if busy or relax then 0 else 1)-d.ready)*damp(if busy then 33 else 9,dt)
	local calm=if guard then 3.6 elseif player then 2.44 else 1.92
	d.clock+=dt*calm
	d.hitTime+=dt
	d.look+=(math.clamp(math.atan2(-localTarget.X,-localTarget.Z),-.78,.78)*facing-d.look)*damp(10,dt)
	d.bank+=(math.clamp(move.X/14+turn*.12,-1,1)-d.bank)*damp(10,dt)
	d.kick=0
	Condition.update(s,dt,busy,target~=nil,calm)
	gesture(b,d,action)
	if short=="Dodge" then
		local k=math.sin(math.pi*math.clamp(action.t/action.track.length,0,1))
		local side=s.evadeSide or 0
		b.spine_01.Transform*=ang(-.09*k,side*.21*k,-side*.31*k)
		b.neck_01.Transform*=ang(.06*k,-side*.19*k,side*.23*k)
		b.thigh_l.Transform*=ang(0,0,-side*.29*k)
		b.thigh_r.Transform*=ang(0,0,-side*.29*k)
		Condition.upper(s,b)
		return
	end
	local both=player and (short=="Heavy" or short=="Crit")
	if relax and d.weight<.015 and not both then
		-- The stagger reel and the fading condition still need their frame.
		Condition.upper(s,b)
		return
	end
	local ready=d.ready
	local w=d.weight
	local breath=math.sin(Condition.phase(s,d.clock))*ready
	local shift=math.sin(.56*d.clock+.5)*ready
	local relaxGrip=ready*(1-drive)*(.5+.5*math.sin(.89*d.clock+.67*math.sin(.51*d.clock)))
	local drift=ready*(1-drive)*math.sin(.69*d.clock+.8*math.sin(.42*d.clock))
	b.clavicle_r.Transform*=ang(.04*drift,.046*shift,.043*relaxGrip)
	b.lowerarm_r.Transform*=ang(.059*drift,-.049*shift,0)
	b.hand_r.Transform*=ang(-.036*drift,.023*breath,.04*d.bank*ready)
	b.upperarm_l.Transform*=ang(-.061*shift,0,-.053*drift)
	b.hand_l.Transform*=ang(.066*breath,-.07*drift,.065*shift)
	if player and relaxGrip>.001 then
		for _,joint in LEFT_FINGERS do
			local finger=b[joint]
			finger.Transform=finger.Transform:Lerp(CFrame.identity,.36*relaxGrip)
		end
	end
	local shock=Motion.flinch(d.hitTime)*d.power
	local attack=short:find("Atk_") or short:find("Light") or short=="Heavy"
	local wind=0
	if attack and action and action.hits[1] then
		for _,hit in action.hits do
			local diff=action.t-hit
			if math.abs(diff)<.32 then wind+=math.cos(diff*math.pi/.64)^2 end
		end
	end
	local braced=if short=="Guard" or short=="GuardUp" then 1 else 0
	d.brace=(d.brace or 0)+(braced-(d.brace or 0))*damp(17,dt)
	local settle=w*(.044*breath-.086*d.pressure-(if guard then .19 else .083)-.12*wind-.075*d.brace)
	if player and not relax then
		local accel=math.clamp((move.Z-(d.lastDrive or move.Z))/math.max(dt,.002)/92,-1,1)
		d.lastDrive=move.Z
		d.load=(d.load or 0)+(accel-(d.load or 0))*damp(12,dt)
		b.spine_02.Transform*=ang(.145*d.load-.055*d.brace,-.11*d.bank,.07*d.bank)
		b.neck_01.Transform*=ang(-.08*d.load,.06*d.bank,-.05*d.bank)
	end
	-- Weight over the rear foot (Crone's right, the bosses' left) while set.
	local stance=w*ready*(1-drive)
	local rear=if player then 1 else -1
	local sway,sag=Condition.lower(s)
	settle+=sag*w-STANCE_SINK*stance
	local shiftX=(shift*.084-d.bank*.14+shock*d.sign*.064+sway)*w+STANCE_BACK_X*rear*stance
	b.pelvis.Transform=cf(v(shiftX,settle,-w*(wind*.23+.077*d.pressure)+STANCE_BACK_Z*stance)*d.unit)*b.pelvis.Transform
	local twist=if player then .115 elseif guard then -.21 else .095
	local lean=ready*(if guard then -.135 else -.102)*(.35+.65*d.pressure)
	b.spine_01.Transform*=ang(lean+.025*breath+.12*shock,twist*ready+.18*shock*d.sign,-.105*d.bank*w)
	b.spine_03.Transform*=ang(.015*breath-.052*wind,d.look*.22*ready,.06*shock*d.sign)
	b.neck_01.Transform*=ang(-lean*.6,-twist*.68*ready+d.look*.2*ready,.038*d.bank)
	b.head.Transform*=ang((if player then .08 else -.088)*d.pressure*ready-.11*shock,d.look*.49*ready-.09*d.sign*shock,-.04*shift)
	if short=="" then
		local raised=ready*d.pressure
		local tension=raised*(.17+.021*breath)
		b.upperarm_r.Transform*=ang(if guard then tension*1.5 else tension*.43,0,-.065*raised)
		b.lowerarm_r.Transform*=ang(tension*.51,.074*raised,0)
		b.hand_r.Transform*=ang(-.11*raised,.041*shift,(.076+STANCE_BLADE)*raised)
		b.upperarm_l.Transform*=ang(if player then .23*raised else .064*raised,.06*raised,.067*raised)
	end
	local pike=not player and s.pikeOut==true
	if pike then
		-- A pike is carried low and levelled, not held up like a sword.
		local hold=d.ready*(1-(s.drawEnv or 0))
		if hold>.001 then reachArm(b,"_r",chestOf(b),PIKE_IDLE_HAND*d.unit,PIKE_IDLE_TURN,hold) end
	end
	Condition.upper(s,b)
	if not player and short:find("^Atk_") then signature(s,b,action,d.unit) end
	local grip=0
	if both then
		grip=Motion.smooth((action.t-.08)/.16)*Motion.smooth((1.14-action.t)/.19)
	elseif pike and not special[short] then
		grip=1
	elseif not player and (short=="" or short=="Atk_Overhead" or short=="Atk_Combo" or short=="Atk_Sweep") then
		grip=1
	end
	grip*=1-(s.drawEnv or 0)
	d.grip=(d.grip or 0)+(grip-(d.grip or 0))*damp(if grip>0 then 28 else 33,dt)
	supportHand(b,s,d.grip,if pike then s.pikeLead else nil)
	plant(s,dt,root,w,drive,speed)
end
return DuelPose
