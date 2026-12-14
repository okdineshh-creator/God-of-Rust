--!nonstrict
-- The body remembers the fight. Health and posture come from the server's
-- replicated attributes, read when they change and never per frame. The
-- layer is additive and sits under the action poses: it gives way while an
-- attack, deflect, dodge or stagger drives the arms and returns as the
-- fighter settles. Every change moves on a critically damped spring, so no
-- weight starts or stops on a ramp.
-- The hero reads in three bands of health: proud above 70%, lower and
-- tighter from 35% to 70%, fighting for his life under 35%.
-- A boss carries his mood (the Phase attribute and his health) in the whole
-- body: composed in the Duel, angered in the Comeback, out of his mind in
-- the Last Toll.
-- Nothing in update, upper or lower makes an instance or a table.
local Motion=require(game.ReplicatedStorage.Shared.Combat.DuelMotion)
local ang=CFrame.Angles
local tau=2*math.pi

-- Tuning. Angles in radians; lengths in rig units (scaled by motion.unit).
-- Spring rates are natural frequencies (rad/s): about 3.9/rate seconds to
-- reach 90% of a change.
local SETTLE=6.5         -- rate of every condition change (health, posture)
local LIFE_RATE=4.5      -- rate the health bands follow the bar
local HURT_START=.38     -- health fraction where the hurt body begins
local HURT_FULL=.17      -- health fraction at full effect
local STRAIN_START=.70   -- posture fraction where the guard begins to sag
local STRAIN_PEAK=.75    -- sag at a full bar before the lock; the lock is 1
local BOSS_SCALE=.55     -- bosses show a lighter version from their own bars
local FREE_IN=8          -- rate the layer returns after an action pose
local FREE_SLOW=.5       -- fully hurt, the return to stance takes this much longer
local FREE_OUT=34        -- rate it gives way when an action pose starts
local HUNCH=.17          -- forward flex over spine_01 and spine_02 at full hurt
local HEAD_DROP=.2       -- head pitched down at full hurt
local BREATH_HURT=1.1    -- seconds per breath at full hurt (calm rate comes from DuelPose)
local BREATH_CHEST=.05   -- chest rise per breath at full hurt
local BREATH_HEAVE=.08   -- shoulders (clavicles) lifted per breath at full hurt
local BREATH_HEAD=.035   -- head bob per breath at full hurt
local RAGGED=.42         -- breath rate wobble at full hurt: the rhythm catches
local SWAY=.06           -- pelvis side sway at full hurt
local SWAY_RATE=.8       -- rad/s of that sway
local HURT_SINK=.05      -- pelvis drop at full hurt
local TREMBLE=.026       -- guard arm tremble at full hurt
local SAG_ARM=.3         -- sword upper arm dropped at full strain
local SAG_FOREARM=.2     -- sword forearm dropped at full strain
local SAG_WRIST=.12      -- blade tip droop at full strain
local SAG_SINK=.14       -- pelvis drop at full strain: the knees soften (feet stay planted)
local WOBBLE=.03         -- chest roll wobble at full strain
local WOBBLE_HIP=.035    -- pelvis wobble at full strain
local WOBBLE_RATE=1.9    -- rad/s of the wobble
local TREMOR=.016        -- blade hand tremor at full strain
local REEL_HOLD=.55      -- seconds the shatter reel is held
local REEL_OUT=.25       -- seconds it takes to settle into the sag
local REEL_BACK=.09      -- extra backward lean of the chest while reeling
-- Hero bands.
local PROUD_FROM,PROUD_TO=.62,.78 -- health fraction over which the proud guard fades in
local PROUD_LIFT=.05     -- chest up, back straight
local PROUD_CHIN=.045    -- chin up
local PROUD_BLADE=.09    -- sword arm carried forward, blade at the opponent
local PROUD_WRIST=.05    -- blade tip levelled
local PROUD_BREATH=.78   -- breath rate factor at full pride: slow
local PROUD_SHIFT=.07    -- deliberate weight shift (pelvis x) at full pride
local PROUD_SHIFT_RATE=.4 -- rad/s of it: one side, a pause, the other side
local GUARD_SINK=.07     -- 35-70% and below: pelvis lower
local GUARD_CURL=.06     -- forward flex: tighter
local GUARD_TUCK=.07     -- both arms raised in close
-- Boss mood.
local MOOD_RATE=2.6      -- rate a mood comes over him
local MOOD_KEEP=.45      -- share of the mood that stays under an attack pose
local CALM_BREATH=.82    -- Duel: breath rate factor
local ANGER_BREATH=.6    -- Comeback: added to the factor
local MAD_BREATH=.65     -- Last Toll: added again
local CALM_UPRIGHT=.045  -- Duel: chest up
local CALM_BLADE=.13     -- Duel: sword arm lowered, blade low
local ANGER_HUNCH=.11    -- Comeback: shoulders forward
local ANGER_HEAD=.1      -- Comeback: head down, eyes up
local ANGER_TWITCH=.07   -- Comeback: the blade twitches
local MAD_HUNCH=.15      -- Last Toll: hunched over the pike
local MAD_HEAVE=.07      -- Last Toll: chest heave per breath
local MAD_SHRUG=.1       -- Last Toll: shoulders lifted per breath
local MAD_JERK=.26       -- Last Toll: head jerk (yaw, rad)
local MAD_SINK=.12       -- Last Toll: pelvis drop, a wide restless stance
local MAD_SWAY=.09       -- Last Toll: never still
local LOW_LIFE=.5        -- extra mood at no health

local WATCHED={Health=true,MaxHealth=true,Posture=true,MaxPosture=true,PostureLocked=true,State=true,Phase=true}

local Condition={}

-- Critically damped spring, exact for any step: the value eases out of
-- rest and into the goal without overshooting from rest. Returns the new
-- value and velocity.
function Condition.spring(x,vel,goal,rate,dt)
	local e=math.exp(-rate*dt)
	local delta=x-goal
	local tmp=(vel+rate*delta)*dt
	return goal+(delta+tmp)*e,(vel-rate*tmp)*e
end
local spring=Condition.spring

local function fraction(a,b,default)
	if typeof(a)=="number" and typeof(b)=="number" and b>0 then return math.clamp(a/b,0,1) end
	return default
end
local function refresh(c,actor)
	c.state=actor:GetAttribute("State")
	c.dead=c.state=="Dead"
	c.locked=actor:GetAttribute("PostureLocked")==true
	c.phaseName=actor:GetAttribute("Phase")
	local life=fraction(actor:GetAttribute("Health"),actor:GetAttribute("MaxHealth"),1)
	local load=fraction(actor:GetAttribute("Posture"),actor:GetAttribute("MaxPosture"),0)
	c.lifeGoal=life
	c.hurtGoal=if c.dead then 0 else Motion.smooth((HURT_START-life)/(HURT_START-HURT_FULL))
	c.strainGoal=if c.dead then 0 elseif c.locked then 1
		else STRAIN_PEAK*Motion.smooth((load-STRAIN_START)/(1-STRAIN_START))
	c.angerGoal=if c.phaseName=="Comeback" or c.phaseName=="LastToll" then 1 else 0
	c.madGoal=if c.phaseName=="LastToll" then 1 else 0
end

-- Read every attribute the body uses once, then keep them current from the
-- change signal. `onLock(s)` runs when PostureLocked turns true (the hero).
-- Returns the connection; the caller disconnects it with the visual double.
function Condition.watch(s,actor,onLock)
	local c={hurt=0,strain=0,free=0,phase=nil,clock=0,reel=nil,
		hurtV=0,strainV=0,freeV=0,life=1,lifeV=0,pride=0,
		anger=0,angerV=0,mad=0,madV=0,jerk=0,jerkX=0,jerkY=0,jx=0,jxV=0,jy=0,jyV=0,
		rng=Random.new(),hero=s.id=="Crone",
		scale=if s.id=="Crone" then 1 else BOSS_SCALE,
		weapon=actor:GetAttribute("Weapon"),weaponKind=actor:GetAttribute("WeaponKind"),move=actor:GetAttribute("GOR_Move")}
	s.cond=c
	refresh(c,actor)
	c.hurt,c.strain,c.life,c.anger,c.mad=c.hurtGoal,c.strainGoal,c.lifeGoal,c.angerGoal,c.madGoal
	c.pride=if c.hero then Motion.smooth((c.life-PROUD_FROM)/(PROUD_TO-PROUD_FROM)) else 0
	return actor.AttributeChanged:Connect(function(name)
		if name=="GOR_Move" then c.move=actor:GetAttribute(name) return end
		if name=="Weapon" then c.weapon=actor:GetAttribute(name) return end
		if name=="WeaponKind" then c.weaponKind=actor:GetAttribute(name) return end
		if not WATCHED[name] then return end
		local was=c.locked
		refresh(c,actor)
		if c.locked and not was and not c.dead and onLock then
			c.reel=0
			onLock(s)
		end
	end)
end

-- Once per frame before the pose. `busy`: an action pose drives the arms.
-- `engaged`: there is an opponent. `calm`: the breath rate (rad/s) of the
-- healthy idle, so the healthy breath is exactly the one it replaces.
function Condition.update(s,dt,busy,engaged,calm)
	local c=s.cond
	if not c then return end
	c.hurt,c.hurtV=spring(c.hurt,c.hurtV,c.hurtGoal,SETTLE,dt)
	c.strain,c.strainV=spring(c.strain,c.strainV,c.strainGoal,SETTLE,dt)
	c.life,c.lifeV=spring(c.life,c.lifeV,c.lifeGoal,LIFE_RATE,dt)
	local hurt=c.hurt*c.scale
	local goal=if busy or not engaged or c.dead then 0 else 1
	local rate=if goal<c.free then FREE_OUT else FREE_IN/(1+FREE_SLOW*hurt)
	c.free,c.freeV=spring(c.free,c.freeV,goal,rate,dt)
	if c.free<0 or c.free>1 then
		c.free,c.freeV=math.clamp(c.free,0,1),0
	end
	c.clock+=dt
	local breath=calm
	if c.hero then
		c.pride=Motion.smooth((c.life-PROUD_FROM)/(PROUD_TO-PROUD_FROM))
		breath*=1-(1-PROUD_BREATH)*c.pride
	else
		c.anger,c.angerV=spring(c.anger,c.angerV,c.angerGoal,MOOD_RATE,dt)
		c.mad,c.madV=spring(c.mad,c.madV,c.madGoal,MOOD_RATE,dt)
		breath*=CALM_BREATH+ANGER_BREATH*c.anger+MAD_BREATH*c.mad
		-- Twitches and jerks: a new small aim now and then, snapped to.
		c.jerk-=dt
		if c.jerk<=0 then
			c.jerk=c.rng:NextNumber(.22,.85)*(1-.45*c.mad)
			c.jerkX,c.jerkY=c.rng:NextNumber(-1,1),c.rng:NextNumber(-1,1)
		end
		c.jx,c.jxV=spring(c.jx,c.jxV,c.jerkX,24,dt)
		c.jy,c.jyV=spring(c.jy,c.jyV,c.jerkY,24,dt)
	end
	breath+=(tau/BREATH_HURT-breath)*hurt
	if hurt>.01 then
		local t=c.clock
		breath*=1+RAGGED*hurt*math.sin(t*1.7)*math.sin(t*.63+1)
	end
	c.phase=((c.phase or 0)+dt*breath)%tau
	if c.reel then
		c.reel+=dt
		if c.reel>REEL_HOLD+REEL_OUT then c.reel=nil end
	end
end

-- The breath angle; the healthy idle reads its breath from here.
function Condition.phase(s,fallback)
	local c=s.cond
	return if c and c.phase then c.phase else fallback
end

-- Boss mood weights: calm (Duel), anger (Comeback) and madness (Last Toll),
-- each 0..1, with the share that survives an action pose; and how much
-- harder low health makes it.
function Condition.mood(s)
	local c=s.cond
	if not c or c.hero then return 0,0,0,1 end
	local keep=MOOD_KEEP+(1-MOOD_KEEP)*c.free
	local edge=1+LOW_LIFE*(1-c.life)
	return (1-c.anger)*keep,c.anger*(1-c.mad)*keep,c.mad*keep,edge
end

-- Spine, head, shoulders and sword arm. Call after the idle offsets and
-- before the second hand is solved to the grip, so the off hand follows.
function Condition.upper(s,b)
	local c=s.cond
	if not c then return end
	if c.reel then
		local e=Motion.smooth(c.reel/.06)*(1-Motion.smooth((c.reel-REEL_HOLD)/REEL_OUT))
		b.spine_02.Transform*=ang(REEL_BACK*e,0,0)
		b.head.Transform*=ang(REEL_BACK*.5*e,0,0)
	end
	local hurt=c.hurt*c.scale*c.free
	local strain=c.strain*c.scale*c.free
	local t=c.clock
	local wave=math.sin(c.phase or 0)
	local inhale=.5+.5*wave
	if c.hero then
		local proud=c.pride*c.free
		local tight=(1-c.pride)*c.free
		if proud>.001 then
			b.spine_02.Transform*=ang(PROUD_LIFT*proud,0,0)
			b.head.Transform*=ang(PROUD_CHIN*proud,0,0)
			b.upperarm_r.Transform*=ang(PROUD_BLADE*proud,0,0)
			b.hand_r.Transform*=ang(PROUD_WRIST*proud,0,0)
		end
		if tight>.001 then
			b.spine_01.Transform*=ang(-GUARD_CURL*tight,0,0)
			b.head.Transform*=ang(.4*GUARD_CURL*tight,0,0) -- eyes stay on him
			b.upperarm_r.Transform*=ang(GUARD_TUCK*tight,0,0)
			b.upperarm_l.Transform*=ang(GUARD_TUCK*.8*tight,0,0)
		end
	else
		local calm,anger,mad,edge=Condition.mood(s)
		if calm>.001 then
			b.spine_02.Transform*=ang(CALM_UPRIGHT*calm,0,0)
			b.upperarm_r.Transform*=ang(-CALM_BLADE*calm*c.free,0,0)
			b.hand_r.Transform*=ang(.5*CALM_BLADE*calm*c.free,0,0)
		end
		if anger>.001 then
			b.spine_03.Transform*=ang(-ANGER_HUNCH*anger*edge+.03*anger*wave,0,0)
			b.neck_01.Transform*=ang(-.5*ANGER_HEAD*anger,0,0)
			b.head.Transform*=ang(-ANGER_HEAD*anger*edge,.04*anger*c.jx,0)
			b.lowerarm_r.Transform*=ang(.5*ANGER_TWITCH*anger*c.jy,0,0)
			b.hand_r.Transform*=ang(ANGER_TWITCH*anger*c.jx,.7*ANGER_TWITCH*anger*c.jy,0)
		end
		if mad>.001 then
			b.spine_01.Transform*=ang(-MAD_HUNCH*.6*mad*edge,0,.03*mad*c.jx)
			b.spine_02.Transform*=ang(-MAD_HUNCH*.4*mad*edge+MAD_HEAVE*mad*wave,0,0)
			b.clavicle_r.Transform*=ang(MAD_SHRUG*mad*inhale,0,0)
			b.clavicle_l.Transform*=ang(-MAD_SHRUG*mad*inhale,0,0)
			b.neck_01.Transform*=ang(-.08*mad,0,0)
			b.head.Transform*=ang(.06*mad+.5*MAD_JERK*mad*c.jy,MAD_JERK*mad*c.jx,.3*MAD_JERK*mad*c.jx*c.jy)
		end
	end
	if hurt>.001 then
		b.spine_01.Transform*=ang(-HUNCH*.4*hurt,0,0)
		b.spine_02.Transform*=ang(-HUNCH*.6*hurt+BREATH_CHEST*hurt*wave,0,0)
		b.head.Transform*=ang(-HEAD_DROP*hurt+BREATH_HEAD*hurt*wave,0,0)
		b.clavicle_r.Transform*=ang(BREATH_HEAVE*hurt*inhale,0,0)
		b.clavicle_l.Transform*=ang(-BREATH_HEAVE*hurt*inhale,0,0)
		if c.hero then
			-- The guard arm can barely hold the blade up.
			local shake=TREMBLE*hurt*(math.sin(t*19)+.7*math.sin(t*31.3+.8)+.5*math.sin(t*7.1+2))
			b.upperarm_r.Transform*=ang(.6*shake,0,.4*shake)
			b.hand_r.Transform*=ang(shake,.5*shake,0)
		end
	end
	if strain>.001 then
		local shake=TREMOR*strain*(math.sin(t*23)+.6*math.sin(t*37.7+1.3))
		b.upperarm_r.Transform*=ang(-SAG_ARM*strain,0,0)
		b.lowerarm_r.Transform*=ang(-SAG_FOREARM*strain,0,0)
		b.hand_r.Transform*=ang(SAG_WRIST*strain+shake,.5*shake,0)
		b.spine_03.Transform*=ang(0,0,WOBBLE*strain*math.sin(t*WOBBLE_RATE))
	end
end

-- Pelvis offsets (x, y) in rig units, for the planted pose only: the foot
-- solver keeps the ankles where they are and the knees take the drop.
function Condition.lower(s)
	local c=s.cond
	if not c then return 0,0 end
	local hurt=c.hurt*c.scale*c.free
	local strain=c.strain*c.scale*c.free
	local t=c.clock
	local x=SWAY*hurt*math.sin(t*SWAY_RATE)+WOBBLE_HIP*strain*math.sin(t*WOBBLE_RATE*1.3+.7)
	local y=-(HURT_SINK*hurt+SAG_SINK*strain)
	if c.hero then
		-- Proud: the weight goes over to one foot, stays, then crosses back.
		local w=math.sin(t*PROUD_SHIFT_RATE)
		x+=PROUD_SHIFT*c.pride*c.free*w*(1.5-.5*w*w)
		y-=GUARD_SINK*(1-c.pride)*c.free
	else
		local _,anger,mad,edge=Condition.mood(s)
		x+=MAD_SWAY*mad*(math.sin(t*1.7)+.5*math.sin(t*4.1+1))+.02*anger*c.jx
		y-=MAD_SINK*mad*edge+.04*anger
	end
	return x,y
end

return Condition
