--!nonstrict
-- The body remembers the fight. Health and posture come from the server's
-- replicated attributes, read when they change and never per frame. The
-- layer is additive and sits under the action poses: it gives way while an
-- attack, deflect, dodge or stagger drives the arms and returns as the
-- fighter settles. Healthy and steady, every offset here is zero.
-- Nothing in update, upper or lower makes an instance or a table.
local Motion=require(game.ReplicatedStorage.Shared.Combat.DuelMotion)
local ang=CFrame.Angles
local tau=2*math.pi

-- Tuning. Angles in radians; lengths in rig units (scaled by motion.unit).
local SMOOTH=.25         -- seconds: time constant of every condition change
local HURT_START=.35     -- health fraction where the hurt body begins
local HURT_FULL=.15      -- health fraction at full effect
local STRAIN_START=.70   -- posture fraction where the guard begins to sag
local STRAIN_PEAK=.75    -- sag at a full bar before the lock; the lock is 1
local BOSS_SCALE=.55     -- bosses show a lighter version from their own bars
local FREE_IN=5          -- rate the layer returns after an action pose
local FREE_OUT=22        -- rate it gives way when an action pose starts
local HUNCH=.17          -- forward flex over spine_01 and spine_02 at full hurt
local HEAD_DROP=.2       -- head pitched down at full hurt
local BREATH_HURT=1.1    -- seconds per breath at full hurt (calm rate comes from DuelPose)
local BREATH_CHEST=.05   -- chest rise per breath at full hurt
local BREATH_HEAVE=.08   -- shoulders (clavicles) lifted per breath at full hurt
local BREATH_HEAD=.035   -- head bob per breath at full hurt
local SWAY=.06           -- pelvis side sway at full hurt
local SWAY_RATE=.8       -- rad/s of that sway
local HURT_SINK=.05      -- pelvis drop at full hurt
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

local WATCHED={Health=true,MaxHealth=true,Posture=true,MaxPosture=true,PostureLocked=true,State=true}

local Condition={}

local function fraction(a,b,default)
	if typeof(a)=="number" and typeof(b)=="number" and b>0 then return math.clamp(a/b,0,1) end
	return default
end
local function refresh(c,actor)
	c.state=actor:GetAttribute("State")
	c.dead=c.state=="Dead"
	c.locked=actor:GetAttribute("PostureLocked")==true
	local life=fraction(actor:GetAttribute("Health"),actor:GetAttribute("MaxHealth"),1)
	local load=fraction(actor:GetAttribute("Posture"),actor:GetAttribute("MaxPosture"),0)
	c.hurtGoal=if c.dead then 0 else Motion.smooth((HURT_START-life)/(HURT_START-HURT_FULL))
	c.strainGoal=if c.dead then 0 elseif c.locked then 1
		else STRAIN_PEAK*Motion.smooth((load-STRAIN_START)/(1-STRAIN_START))
end

-- Read every attribute the body uses once, then keep them current from the
-- change signal. `onLock(s)` runs when PostureLocked turns true (the hero).
-- Returns the connection; the caller disconnects it with the visual double.
function Condition.watch(s,actor,onLock)
	local c={hurt=0,strain=0,free=0,phase=nil,clock=0,reel=nil,
		scale=if s.id=="Crone" then 1 else BOSS_SCALE,
		weapon=actor:GetAttribute("Weapon"),weaponKind=actor:GetAttribute("WeaponKind"),move=actor:GetAttribute("GOR_Move")}
	s.cond=c
	refresh(c,actor)
	c.hurt,c.strain=c.hurtGoal,c.strainGoal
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
	local k=1-math.exp(-dt/SMOOTH)
	c.hurt+=(c.hurtGoal-c.hurt)*k
	c.strain+=(c.strainGoal-c.strain)*k
	local goal=if busy or not engaged or c.dead then 0 else 1
	c.free+=(goal-c.free)*(1-math.exp(-dt*(if goal<c.free then FREE_OUT else FREE_IN)))
	local rate=calm+(tau/BREATH_HURT-calm)*c.hurt*c.scale
	c.phase=((c.phase or 0)+dt*rate)%tau
	c.clock+=dt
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
	if hurt>.001 then
		local wave=math.sin(c.phase or 0)
		local inhale=.5+.5*wave
		b.spine_01.Transform*=ang(-HUNCH*.4*hurt,0,0)
		b.spine_02.Transform*=ang(-HUNCH*.6*hurt+BREATH_CHEST*hurt*wave,0,0)
		b.head.Transform*=ang(-HEAD_DROP*hurt+BREATH_HEAD*hurt*wave,0,0)
		b.clavicle_r.Transform*=ang(BREATH_HEAVE*hurt*inhale,0,0)
		b.clavicle_l.Transform*=ang(-BREATH_HEAVE*hurt*inhale,0,0)
	end
	if strain>.001 then
		local t=c.clock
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
	if hurt<.001 and strain<.001 then return 0,0 end
	local t=c.clock
	local x=SWAY*hurt*math.sin(t*SWAY_RATE)+WOBBLE_HIP*strain*math.sin(t*WOBBLE_RATE*1.3+.7)
	return x,-(HURT_SINK*hurt+SAG_SINK*strain)
end

return Condition
