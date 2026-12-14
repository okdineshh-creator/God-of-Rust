--!nonstrict
-- Solve in the visual rig's own coordinates. Its root stays over the server
-- capsule. A planted ankle holds its world position until the next step.
local Motion=require(game.ReplicatedStorage.Shared.Combat.DuelMotion)
local Condition=require(script.Parent.Condition)
local v,cf,ang=Vector3.new,CFrame.new,CFrame.Angles
local up,flat=Vector3.yAxis,v(1,0,1)
local spring=Condition.spring

-- Tuning. Angles in radians; points and lengths in rig units (x unit), in
-- the visual root's space: +X right, +Y up, -Z forward, ground at 0.
-- Spring rates are natural frequencies (rad/s; about 3.9/rate s to 90%).
-- Fighting stance: weight settles over the rear foot, blade across the body.
local STANCE_BACK_X=.07  -- pelvis toward the rear foot's side
local STANCE_BACK_Z=.1   -- pelvis back over the rear foot
local STANCE_SINK=.03    -- a little more bend in both knees
local STANCE_BLADE=.07   -- sword wrist turned across the body while on guard
-- Carrying the body while moving (all actors; the hero also out of a fight).
local CARRY_LEAN=.06     -- chest forward at a full run
local CARRY_BANK=.1      -- lean into a turn when no fight holds the stance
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
-- PikeTriple: three driving thrusts, timed from each wind-up hook.
local TRIPLE_DRIVE=.16   -- seconds of each forward drive before its hit
local TRIPLE_HOLD=.1     -- seconds the arm stays out
local TRIPLE_BACK=.28    -- seconds to draw back for the next
local TRIPLE_LAST=1.3    -- the third thrust lunges further
-- PikeSkewer: he levels the pike at the waist and runs behind it.
local SKEWER_LEVEL=.35   -- seconds to bring the pike level
local SKEWER_HAND=v(.65,3.5,-.45)      -- hand low at the hip, shaft level
local SKEWER_OUT=v(.45,3.75,-1.95)     -- hand driven out at the hit
local SKEWER_PITCH=-1.53 -- shaft level, a touch down
local SKEWER_CROUCH=.3   -- pelvis drop behind the pike
local SKEWER_LEAN=.34    -- torso pitched forward over it
local RUN_STRIDE=4.6     -- rig units of ground per running cycle
local RUN_SWING=.62      -- thigh swing
local RUN_FOLD=1.05      -- knee fold in the swing
-- Reel (boss State "Reel"): bent over the blade, staggering.
local REEL_RATE=8        -- spring rate in and out
local REEL_BOW=.52       -- forward bend over spine_01..03
local REEL_SINK=.36      -- pelvis drop: the knees go
local REEL_SWAY=.24      -- side stagger
local REEL_BACKSTEP=.2   -- back stagger
local REEL_CLUTCH=v(-.15,4.05,-.8)     -- free hand pressed to the wound
local REEL_CLUTCH_TURN=ang(0,2.5,0)
local REEL_PIKE_HAND=v(.85,2.9,-.45)   -- pike hand low, the shaft leaning on the ground
local REEL_PIKE_TURN=ang(-2.25,0,0)
-- The throw (Last Toll opens; again after every reel).
local THROW_RELEASE=.2   -- seconds from the start to the sword leaving the hand
local THROW_TIME=.65     -- the whole throw
-- Heavy blows on a boss: flinch toward the struck side, then snarl back.
local FLINCH_CURL=.18    -- spine roll toward the side
local FLINCH_TURN=.1     -- torso turned toward it
local FLINCH_FOLD=.16    -- doubled over
local SNARL_LIFT=.12     -- chest and chin up, shoulders squared
-- The hero (moves with no clip, started by Cast.act).
local STUMBLE_TIME=.5    -- the first step after a hit, badly hurt
local STUMBLE_WAIT=2.5   -- how long after the hit that first step counts
local KNEEL_DROP=1.45    -- pelvis drop on one knee
local KNEEL_FRONT=v(-.72,.4,-1.25)     -- left ankle, foot planted, knee up
local KNEEL_BACK=v(.5,.32,1.45)        -- right ankle behind, the knee on the ground
local KNEEL_TOES=-1.2    -- back foot: toes tucked under
local KNEEL_BOW=.42      -- torso bent over the knee
local KNEEL_HEAD=.36     -- head down
local KNEEL_HAND=v(.85,.5,-1.15)       -- sword hand on the ground
local KNEEL_BLADE=v(.3,-.2,-.93)       -- the broken blade along the ground
local KNEEL_RATE=7       -- down to the knee
local RISE_PUSH=.3       -- drive forward off the knee
local TOLL_CARRY=v(.62,3.95,-.55)      -- the Toll: both hands at the right hip
local TOLL_UP=v(.35,.78,.52)           -- blade up over the right shoulder
local SLASH_FROM,SLASH_TO=-2.1,1.4     -- cut angle: coiled right-back, through the front, round to the left
local SLASH_ACROSS=v(-1,-.15,0).Unit   -- the cut runs right to left, nearly level
local SLASH_RAISE=.9     -- blade raised in the coil
local SLASH_LEAD=.11     -- the cut is past centre this long before the hit
local SLASH_CUT=.2       -- seconds of the cut itself
local SLASH_RADIUS=1.1   -- hands from the chest's axis
local SLASH_HEIGHT=4.3   -- hand height at the hit
local SLASH_HIGH=1.1     -- hands lifted in the coil
local SLASH_TURN=.5      -- share of the cut angle the body turns with (root, spine)
local SLASH_LUNGE=.4     -- pelvis forward through the hit
local PUNCH_BACK=v(.55,4.75,.35)       -- fist chambered at the chest
local PUNCH_OUT=v(.2,4.9,-1.85)        -- arm driven straight
local PUNCH_BLADE=v(0,.95,-.3)         -- the broken hilt held upright in the fist
local PUNCH_TURN=.38     -- chest turned to put the shoulder in
local PUNCH_LUNGE=.35    -- weight forward
local TAKE_LOW=v(.4,2.4,-1.3)          -- reach for the hilt when it is not near
local TAKE_SINK=.55      -- knees bend to reach it
local TAKE_BOW=.4        -- torso down to it
local LEFT_FINGERS={"index_01_l","middle_01_l","ring_01_l","pinky_01_l"}
local function damp(rate,dt) return 1-math.exp(-rate*dt) end
local function align(a,b)
	local axis=a:Cross(b)
	if axis.Magnitude<.00001 then return CFrame.identity end
	return CFrame.fromAxisAngle(axis.Unit,math.atan2(axis.Magnitude,a:Dot(b)))
end
local function localPose(b) return b.CFrame*b.Transform end
-- A weight on a critically damped spring, kept in 0..1.
local function ease(d,key,goal,rate,dt)
	local vel=key.."V"
	local x,speed=spring(d[key] or 0,d[vel] or 0,goal,rate,dt)
	if x<0 or x>1 then x,speed=math.clamp(x,0,1),0 end
	d[key],d[vel]=x,speed
	return x
end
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
	local c=s.cond
	-- Anger shortens the steps; madness widens the stance and never lets the feet rest.
	local anger=if c and not c.hero then c.anger else 0
	local mad=if c and not c.hero then c.mad else 0
	width*=1+.28*mad
	local maxError,leader=0,0
	local kick=d.kick or 0
	for side=-1,1,2 do
		local f=d.feet[side]
		local ankleY=if side==-1 then .40 else .35
		local sideStep=math.clamp(root.RightVector:Dot(d.velocity)/10,-1,1)
		local offset=v(side*(width+.09*math.abs(sideStep)),ankleY,side*facing*(.78-.31*drive)+sideStep*.08)*unit
		if mad>.01 and c then
			offset+=v(math.noise(c.clock*.55,side*3.1),0,math.noise(c.clock*.47,side*3.1+7.3))*(.45*mad*unit)
		end
		if d.homeShift then offset+=d.homeShift end
		local home=root*offset
		f.home=home
		if not f.pos or weight<.1 or (home-f.pos).Magnitude>4*unit then
			f.pos,f.start,f.t=home,nil,1
		end
		local error=((home-f.pos)*flat).Magnitude
		if error>maxError then maxError,leader=error,side end
	end
	if d.step and not d.feet[d.step].start then d.step=nil end
	if not d.step and maxError>(.34-.18*drive)*(1-.3*anger-.25*mad)*unit then
		local side=if d.lastFoot and drive>.16 and (d.feet[-d.lastFoot].home-d.feet[-d.lastFoot].pos).Magnitude>.17*unit then -d.lastFoot else leader
		local f=d.feet[side]
		d.step,d.lastFoot=side,side
		f.t,f.start=0,f.pos
		f.duration=math.clamp(1.34*unit/math.max(1,speed),.111,.208)*(1-.22*anger)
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
	if amount<.001 then return end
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
-- The hand turn that points a held blade along `dir` (root space). `blade`
-- is the blade's direction in the hand bone's frame.
local function bladeTo(blade,dir)
	return align(blade or up,dir.Unit)
end
-- Seconds since the wind-up hook of the current blow, the seconds to its
-- hit, and the hit's number, from the hook times Cast records (s.strike);
-- the clip's own time when no hook is fresh.
local function strikeTimes(s,a,hit)
	local st=s.strike
	local now=s.bodyT or 0
	if st and st.from<=now and st.at>now-1.6 then
		return now-st.from,st.at-st.from,st.n or 1
	end
	return a.t,hit,1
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
	elseif id=="PikeTriple" then
		-- Three thrusts on the Combo clip (contacts 1 and 2) and the Sweep
		-- clip (the third). Each one is timed from its own wind-up hook.
		local since,windup,n=strikeTimes(s,a,hit)
		if a.short=="Atk_Sweep" then n=3 end
		local push=Motion.smooth((since-windup+TRIPLE_DRIVE)/TRIPLE_DRIVE)
		local back=Motion.smooth((since-windup-TRIPLE_HOLD)/TRIPLE_BACK)
		local coil=Motion.smooth(since/math.max(.08,windup-TRIPLE_DRIVE))*(1-push)
		local out=push*(1-back)*fade
		local power=if n>=3 then TRIPLE_LAST else 1
		b.pelvis.Transform=cf(v(0,-THRUST_SINK*out,-THRUST_LUNGE*power*out)*unit)*b.pelvis.Transform
		b.spine_01.Transform*=ang(-THRUST_LEAN*power*out,(.08*out-THRUST_COIL*coil*fade),0)
		b.head.Transform*=ang(.4*THRUST_LEAN*out,0,0)
		reachArm(b,"_r",chestOf(b),THRUST_BACK:Lerp(THRUST_OUT,push*(1-back))*unit,ang(THRUST_PITCH,0,0),fade)
	elseif id=="PikeSkewer" then
		-- Levelled at the waist through the wind-up; he runs behind it
		-- (the legs come from the run below) and drives it out at the hit.
		local since,windup=strikeTimes(s,a,hit)
		local level=Motion.smooth(since/SKEWER_LEVEL)
		local push=Motion.smooth((since-windup+.14)/.14)
		local back=Motion.smooth((since-windup-PIKE_HOLD)/PIKE_RELEASE)
		local hold=level*(1-back)*fade
		local out=push*(1-back)
		s.motion.run=hold
		b.pelvis.Transform=cf(v(0,-SKEWER_CROUCH*hold,-.35*out*fade)*unit)*b.pelvis.Transform
		b.spine_01.Transform*=ang(-SKEWER_LEAN*hold,.1*hold,0)
		b.head.Transform*=ang(.6*SKEWER_LEAN*hold,0,0) -- eyes up along the shaft
		reachArm(b,"_r",chestOf(b),SKEWER_HAND:Lerp(SKEWER_OUT,out)*unit,ang(SKEWER_PITCH,0,0),hold)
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
-- used for the pike's forward hand and the Toll's long grip.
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

-- The body carried while moving: it leans into a start and back against a
-- stop, and into a turn. `full`: no fight holds the stance (roaming).
local function carry(b,d,dt,move,drive,full)
	local accel=math.clamp((move.Z-(d.lastDrive or move.Z))/math.max(dt,.002)/92,-1,1)
	d.lastDrive=move.Z
	d.load,d.loadV=spring(d.load or 0,d.loadV or 0,accel,19,dt)
	b.spine_02.Transform*=ang(.145*d.load-.055*(d.brace or 0),-.11*d.bank,.07*d.bank)
	b.neck_01.Transform*=ang(-.08*d.load,.06*d.bank,-.05*d.bank)
	if full>.001 then
		b.spine_01.Transform*=ang(-CARRY_LEAN*drive*full,0,-CARRY_BANK*d.bank*full)
		b.neck_01.Transform*=ang(.5*CARRY_LEAN*drive*full,0,.5*CARRY_BANK*d.bank*full)
	end
end

-- A procedural run under the boss's charge (d.run, set by the skewer).
local function runLegs(b,d,dt,speed)
	local w=(d.run or 0)*Motion.smooth((speed/d.unit-5)/5)
	if w<.001 then return end
	d.runPhase=(d.runPhase+dt*speed/(RUN_STRIDE*d.unit)*2*math.pi)%(2*math.pi)
	for side=-1,1,2 do
		local suffix=if side<0 then "_l" else "_r"
		local ph=d.runPhase+(if side<0 then math.pi else 0)
		local swing=math.sin(ph)
		local fold=.25+RUN_FOLD*math.max(0,math.cos(ph))^2
		local thigh,calf=b["thigh"..suffix],b["calf"..suffix]
		thigh.Transform=thigh.Transform:Lerp(ang(.12+RUN_SWING*swing,0,0),w)
		calf.Transform=calf.Transform:Lerp(ang(-fold,0,0),w)
	end
end

-- Boss poses that are not attacks: the reel, the throw, a heavy flinch.
-- Before the grip and the feet, so the free hand and the stance follow.
local function bossMoves(s,b,d,dt)
	local unit=d.unit
	local c=s.cond
	local reeling=(c and c.state=="Reel") or s.reelHook==true
	local r=ease(d,"reel",if reeling then 1 else 0,REEL_RATE,dt)
	d.homeShift=nil
	if r>.001 then
		local t=s.bodyT or 0
		local sx=(math.sin(t*2.3)+.45*math.sin(t*5.1+1))*REEL_SWAY*r
		local sz=(.5+.5*math.sin(t*1.6+.4))*REEL_BACKSTEP*r
		-- The feet chase the sway: he staggers.
		d.homeShift=v(.8*sx,0,sz)*unit
		b.pelvis.Transform=cf(v(sx,-REEL_SINK*r,sz)*unit)*b.pelvis.Transform
		b.spine_01.Transform*=ang(-REEL_BOW*.5*r,.1*r*math.sin(t*1.3),-.5*sx)
		b.spine_02.Transform*=ang(-REEL_BOW*.32*r+.05*r*math.sin(t*7),0,0)
		b.spine_03.Transform*=ang(-REEL_BOW*.18*r,0,0)
		b.head.Transform*=ang(-.18*r+.1*r*math.sin(t*3.3),.12*r*math.sin(t*2.1),0)
		local chest=chestOf(b)
		reachArm(b,"_l",chest,REEL_CLUTCH*unit,REEL_CLUTCH_TURN,r)
		reachArm(b,"_r",chest,REEL_PIKE_HAND*unit,REEL_PIKE_TURN,r)
	end
	local u=s.throwT
	if u and u<THROW_TIME then
		local dir=s.throwDir or v(1,0,0)
		local env=Motion.smooth(u/.07)*(1-Motion.smooth((u-THROW_TIME+.22)/.22))
		local fling=Motion.smooth((u-THROW_RELEASE+.08)/.18)
		local wind=v(-dir.X*.55,5.7,.35)
		local out=v(dir.X*1.9,5,math.clamp(dir.Z,-1,.4)*1.9)
		local windDir=(v(0,.6,0)-dir*.8).Unit
		local outDir=(dir+v(0,.15,0)).Unit
		local aim=windDir:Lerp(outDir,fling)
		if aim.Magnitude<.05 then aim=outDir end
		b.spine_01.Transform*=ang((.08*(1-fling)-.12*fling)*env,(dir.X*.4*(1-fling)-dir.X*.45*fling)*env,0)
		b.spine_03.Transform*=ang(0,(dir.X*.15*(1-fling)-dir.X*.2*fling)*env,0)
		reachArm(b,"_r",chestOf(b),wind:Lerp(out,fling)*unit,bladeTo(s.blade,aim),env)
	end
	if d.snarlT then
		d.snarlT+=dt
		local st=d.snarlT
		local p=math.min(d.power,1.6)
		local flinch=Motion.smooth(st/.07)*(1-Motion.smooth((st-.12)/.3))*p
		local snarl=Motion.smooth((st-.28)/.16)*(1-Motion.smooth((st-.62)/.45))
		b.spine_02.Transform*=ang(-FLINCH_FOLD*flinch+SNARL_LIFT*.8*snarl,-FLINCH_TURN*flinch*d.sign,-FLINCH_CURL*flinch*d.sign)
		b.spine_03.Transform*=ang(.6*SNARL_LIFT*snarl,0,0)
		b.head.Transform*=ang(-.7*FLINCH_FOLD*flinch+SNARL_LIFT*snarl,0,0)
		b.clavicle_r.Transform*=ang(SNARL_LIFT*snarl,0,0)
		b.clavicle_l.Transform*=ang(-SNARL_LIFT*snarl,0,0)
		if st>1.1 then d.snarlT=nil end
	end
end

-- The hero's moves with no clip (s.proc, from Cast.act), the Toll in his
-- hands and the stumble. Before the grip and the feet.
local function heroMoves(s,b,d,dt,root,speed,short,special)
	local unit=d.unit
	local p=s.proc
	local name=if p then p.name else ""
	local blade=s.blade
	local holding=s.cond and s.cond.weapon=="Toll"
	-- Down on one knee; Rise drives him up off it.
	local push=0
	if name=="Rise" then
		p.from=p.from or d.kneel
		local u=p.t/p.duration
		d.kneel,d.kneelV=p.from*(1-Motion.smooth(u/.72)),0
		push=p.from*math.sin(math.pi*math.clamp(u/.75,0,1))
	else
		ease(d,"kneel",if name=="Down" then 1 else 0,KNEEL_RATE,dt)
	end
	local k=d.kneel
	if k>.001 or push>.001 then
		local hand,head=k,k
		if name=="Rise" then
			local u=p.t/p.duration
			hand=p.from*(1-Motion.smooth(u/.38))
			head=p.from*(1-Motion.smooth((u-.05)/.45))
		end
		b.pelvis.Transform=cf(v(0,-KNEEL_DROP*k+.12*push,-RISE_PUSH*push)*unit)*b.pelvis.Transform
		b.spine_01.Transform*=ang(-KNEEL_BOW*.45*k-.22*push,0,0)
		b.spine_02.Transform*=ang(-KNEEL_BOW*.35*k,0,0)
		b.spine_03.Transform*=ang(-KNEEL_BOW*.2*k,0,.06*k)
		b.head.Transform*=ang(-KNEEL_HEAD*head,0,0)
		reachArm(b,"_r",chestOf(b),KNEEL_HAND*unit,bladeTo(blade,KNEEL_BLADE),hand)
	end
	-- The Toll carried: both hands at the right hip, the blade up over his shoulder.
	local carried=holding and not special and name~="Punch" and name~="Down"
	local hold=ease(d,"toll",if carried then 1 else 0,16,dt)
	if hold>.001 then
		reachArm(b,"_r",chestOf(b),TOLL_CARRY*unit,bladeTo(blade,TOLL_UP),hold*(1-.35*(d.brace or 0)))
	end
	if name=="TollSlash" then
		local t,W,D=p.t,p.windup,p.duration
		local env=Motion.smooth(t/.12)*(1-Motion.smooth((t-D+.28)/.28))
		local cut=Motion.smooth((t-W+SLASH_LEAD)/SLASH_CUT)
		local back=Motion.smooth((t-W-.3)/math.max(.1,D-W-.45))
		local lift=1-Motion.smooth(cut/.45)
		local phi=SLASH_FROM+(SLASH_TO-SLASH_FROM)*cut
		local sweep=v(0,0,-1)*math.cos(phi)+SLASH_ACROSS*math.sin(phi)
		local dir=(sweep+up*SLASH_RAISE*lift).Unit
		local aim=dir:Lerp(TOLL_UP.Unit,back)
		if aim.Magnitude<.05 then aim=TOLL_UP end
		local hand=v(.15+sweep.X*SLASH_RADIUS,SLASH_HEIGHT+SLASH_HIGH*lift,sweep.Z*SLASH_RADIUS):Lerp(TOLL_CARRY,back)
		-- The whole body goes round with the blade; the feet stay planted.
		local turn=phi*SLASH_TURN*(1-back)*env
		local lunge=math.sin(math.pi*math.clamp((t-W+.15)/.5,0,1))*env
		b.Root.Transform*=ang(0,.4*turn,0)
		b.pelvis.Transform=cf(v(0,-.22*lunge,-SLASH_LUNGE*lunge)*unit)*b.pelvis.Transform
		b.spine_01.Transform*=ang(-.14*lunge,.3*turn,0)
		b.spine_02.Transform*=ang(.06*lift*env,.2*turn,0)
		b.spine_03.Transform*=ang(0,.1*turn,0)
		b.head.Transform*=ang(0,-.45*turn,0) -- eyes stay on him
		reachArm(b,"_r",chestOf(b),hand*unit,bladeTo(blade,aim),env)
	elseif name=="Punch" then
		local t,W,D=p.t,p.windup,p.duration
		local env=Motion.smooth(t/.06)*(1-Motion.smooth((t-D+.22)/.22))
		local chamber=Motion.smooth(t/(W*.6))
		local drive=Motion.smooth((t-W*.45)/(W*.55))
		local back=Motion.smooth((t-W-.1)/.25)
		local out=drive*(1-back)*env
		b.pelvis.Transform=cf(v(0,-.08*out,-PUNCH_LUNGE*out)*unit)*b.pelvis.Transform
		b.spine_01.Transform*=ang(-.1*out,(-.2*chamber*(1-drive)*env+PUNCH_TURN*out),0)
		b.spine_03.Transform*=ang(-.06*out,.3*PUNCH_TURN*out,0)
		b.head.Transform*=ang(-.08*out,-.5*PUNCH_TURN*out,0)
		reachArm(b,"_r",chestOf(b),PUNCH_BACK:Lerp(PUNCH_OUT,drive*(1-back))*unit,bladeTo(blade,PUNCH_BLADE),env)
	elseif name=="Take" then
		local t,D=p.t,p.duration
		local env=Motion.smooth(t/(.2*D))*(1-Motion.smooth((t-D-.25)/.2))
		local reach=Motion.smooth(t/(.45*D))
		local pull=Motion.smooth((t-.55*D)/(.45*D))
		local stoop=reach*(1-pull)*env
		-- The hilt where it stands, when it is within reach; else low in front.
		local target=TAKE_LOW*unit
		if s.reachPoint then
			local at=root:PointToObjectSpace(s.reachPoint)
			local across=v(at.X,0,at.Z)
			if across.Magnitude<4.5*unit then
				if across.Magnitude>2.1*unit then across=across.Unit*2.1*unit end
				target=v(across.X,math.clamp(at.Y,1.3*unit,4.2*unit),across.Z)
			end
		end
		local depth=math.clamp((3.4*unit-target.Y)/(2*unit),0,1)
		b.pelvis.Transform=cf(v(0,-TAKE_SINK*depth*stoop,.15*pull*env)*unit)*b.pelvis.Transform
		b.spine_01.Transform*=ang(-TAKE_BOW*(.4+.6*depth)*stoop+.12*pull*env,0,0)
		b.head.Transform*=ang(-.15*stoop,0,0)
		local hand=target:Lerp(TOLL_CARRY*unit,pull)
		local aim=v(.2,.3,-1):Lerp(TOLL_UP,pull)
		local chest=chestOf(b)
		reachArm(b,"_r",chest,hand,bladeTo(blade,aim),env)
		reachArm(b,"_l",chest,hand+v(-.28,-.12,.22)*unit,ang(0,-.6,0),env*(1-pull))
	end
	-- Badly hurt, the first step after a hit stumbles.
	if d.stumbleArm then
		d.stumbleWait+=dt
		if d.stumbleWait>STUMBLE_WAIT then
			d.stumbleArm=false
		elseif speed>3*unit and s.cond and s.cond.hurt>.25 and name=="" then
			d.stumbleArm,d.stumbleT=false,0
		end
	end
	if d.stumbleT then
		d.stumbleT+=dt
		local e=math.sin(math.pi*math.clamp(d.stumbleT/STUMBLE_TIME,0,1))*s.cond.hurt
		b.pelvis.Transform=cf(v(.06*d.sign*e,-.2*e,-.08*e)*unit)*b.pelvis.Transform
		b.spine_01.Transform*=ang(-.22*e,0,-.08*e*d.sign)
		b.head.Transform*=ang(-.12*e,0,0)
		b.upperarm_l.Transform*=ang(.35*e,0,0) -- the free arm out for balance
		if d.stumbleT>=STUMBLE_TIME then d.stumbleT=nil end
	end
end
-- One knee down: the legs, after the planted feet have been solved.
local function kneelLegs(b,d)
	local k=d.kneel
	if not k or k<.001 then return end
	local hip=localPose(b.Root)*localPose(b.pelvis)
	leg(b,hip,-1,KNEEL_FRONT*d.unit,k,.3,0)
	leg(b,hip,1,KNEEL_BACK*d.unit,k,.1,KNEEL_TOES*k)
end

local DuelPose={}
DuelPose.THROW_RELEASE=THROW_RELEASE
DuelPose.THROW_TIME=THROW_TIME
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
-- A blow landed on this actor. `side`: +1 from his right, -1 from his
-- left, nil when unknown (it alternates). A heavy one (scale .9 or more)
-- makes a boss flinch toward that side and snarl back to stance; on the
-- badly hurt hero it makes the first step after it stumble.
function DuelPose.hit(s,scale,side)
	if not s or not s.motion then return end
	local d=s.motion
	d.hitTime,d.power=0,scale
	d.sign=if side and side~=0 then side else -d.sign
	if s.id=="Crone" then
		d.stumbleArm,d.stumbleWait=true,0
	elseif scale>=.9 then
		d.snarlT=0
	end
end
local special={Death=true,GuardBreak=true,Broken=true,BrokenLoop=true,BrokenEnd=true,PhaseChange=true,Crit=true,Heal=true,Dodge=true,Stagger=true,Recoil=true}
function DuelPose.step(s,dt,target)
	local driver=s.driver
	local b=driver.player.bones
	local root=s.model.RootPart.CFrame
	if not s.motion then
		s.motion={unit=driver.player.scale/3.52832,feet={[-1]={},[1]={}},last=root,
			velocity=Vector3.zero,clock=driver.phase,weight=0,look=0,bank=0,hitTime=1,power=0,sign=1,ready=0,pressure=0,kick=0,
			kneel=0,kneelV=0,runPhase=0,stumbleWait=0}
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
	local reeling=not player and ((cond and cond.state=="Reel") or s.reelHook==true)
	local relax=(special[short] and not reeling) or not target or dead or root.UpVector.Y<.87
	local localTarget=if target then root:PointToObjectSpace(target.Position) else v(0,0,-80)
	local facing=math.clamp(-localTarget.Z/math.max(localTarget.Magnitude,.1)*2,0,1)
	local close=1-Motion.smooth((localTarget.Magnitude-10)/16)
	local pressure=close*facing
	d.pressure,d.pressureV=spring(d.pressure,d.pressureV or 0,pressure,9,dt)
	local proc=if player then s.proc else nil
	local kneeling=proc~=nil and (proc.name=="Down" or proc.name=="Rise")
	local busy=(short~="" and short~="Guard" and short~="GuardUp") or proc~=nil or reeling
	local planted=(1-Motion.smooth((speed/d.unit-8.3)/5.8))*(if player then .55+.45*d.pressure else 1)
	ease(d,"weight",if relax then 0 else planted,if relax then 42 else 19,dt)
	ease(d,"ready",if busy or relax then 0 else 1,if busy then 50 else 14,dt)
	local calm=if guard then 3.6 elseif player then 2.44 else 1.92
	d.clock+=dt*calm
	d.hitTime+=dt
	d.look,d.lookV=spring(d.look,d.lookV or 0,math.clamp(math.atan2(-localTarget.X,-localTarget.Z),-.78,.78)*facing,15,dt)
	d.bank,d.bankV=spring(d.bank,d.bankV or 0,math.clamp(move.X/14+turn*.12,-1,1),15,dt)
	d.kick=0
	d.run=0
	Condition.update(s,dt,busy and not kneeling,target~=nil,calm)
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
	if relax and d.weight<.015 and not both and not proc then
		-- The stagger reel and the fading condition still need their frame.
		if not special[short] and not dead then
			carry(b,d,dt,move,drive,if player then 1 else 0)
		end
		Condition.upper(s,b)
		if player then
			heroMoves(s,b,d,dt,root,speed,short,special[short]==true)
			kneelLegs(b,d)
		else
			bossMoves(s,b,d,dt)
		end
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
	ease(d,"brace",braced,26,dt)
	local settle=w*(.044*breath-.086*d.pressure-(if guard then .19 else .083)-.12*wind-.075*d.brace)
	if player and not relax then
		carry(b,d,dt,move,drive,0)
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
	if short=="" and not proc then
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
	if player then
		heroMoves(s,b,d,dt,root,speed,short,special[short]==true)
	else
		bossMoves(s,b,d,dt)
	end
	local grip=0
	local lead=if pike then s.pikeLead else nil
	if both then
		grip=Motion.smooth((action.t-.08)/.16)*Motion.smooth((1.14-action.t)/.19)
	elseif pike and not special[short] then
		grip=1
	elseif not player and (short=="" or short=="Atk_Overhead" or short=="Atk_Combo" or short=="Atk_Sweep") then
		grip=1
	end
	if player and cond and cond.weapon=="Toll" and not special[short] then
		grip,lead=1,s.tollLead
	end
	if player and proc and (proc.name=="Punch" or proc.name=="Down" or proc.name=="Rise" or proc.name=="Take") then grip=0 end
	if not player and (reeling or (s.throwT and s.throwT<THROW_TIME)) then grip=0 end
	grip*=1-(s.drawEnv or 0)
	ease(d,"grip",grip,if grip>(d.grip or 0) then 40 else 46,dt)
	supportHand(b,s,d.grip,lead)
	plant(s,dt,root,w,drive,speed)
	if player then kneelLegs(b,d) else runLegs(b,d,dt,speed) end
end
return DuelPose
