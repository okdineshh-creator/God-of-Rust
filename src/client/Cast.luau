--!nonstrict
-- Render doubles never participate in collisions, targeting or damage.
local RS=game:GetService("ReplicatedStorage")
local Run=game:GetService("RunService")
local player=game.Players.LocalPlayer
local tags=game:GetService("CollectionService")
local Support=require(RS.Shared:WaitForChild("SupportConfig"))
local Driver=require(RS.Shared.AnimDriver)
local DuelPose=require(script.Parent.DuelPose)
local Condition=require(script.Parent.Condition)
local Pair=require(script.Parent.BrawlPoses)
local FootPlant=require(script.Parent.FootPlant)
local Cast={loading=false,error=nil :: string?,ready=false,scale=1,stand=0,rise=0,rest=0,weary=0,speaking=false,offer=0,take=0,roaming=false,hasKey=false}
local skins: {[string]: any}={}
local active={}
local pendingDraw=setmetatable({},{__mode="k"}) -- actor -> os.clock() of a draw asked before it was bound
local rgb,v,cf,ang=Color3.fromRGB,Vector3.new,CFrame.new,CFrame.Angles
local SIDES={"_l","_r"}

-- Tuning. Arm directions are in the shoulder's frame (see placeArm): +X
-- right, -Y down, -Z forward. Times in seconds.
local SHATTER_HOLD=.55   -- the stagger clip is fitted to this when the posture shatters
local DRAW_TIME=.6       -- the whole draw
local DRAW_IN=.12        -- hand reaches the hip (hero) or the weapon drops to rest (boss)
local DRAW_SWEEP=.2      -- the blade leaves the hip / the weapon starts up
local DRAW_GUARD=.42     -- the blade arrives in guard; the idle takes over by DRAW_TIME
local DRAW_HIP_REACH,DRAW_HIP_BEND=v(.12,-.92,-.38),v(-.78,-.22,-.58)     -- sword hand across at the left hip
local DRAW_OUT_REACH,DRAW_OUT_BEND=v(.42,-.42,-.8),v(.18,.42,-.89)        -- blade swept out and up
local DRAW_SHEATH_REACH,DRAW_SHEATH_BEND=v(-.2,-.95,-.22),v(.32,-.42,-.85) -- left hand steadies the hip
local DRAW_TWIST=.14     -- chest turns toward the hip, then back through the sweep
local DRAW_REST_REACH,DRAW_REST_BEND=v(.2,-.97,.06),v(-.04,-.9,-.36)      -- boss: weapon hand low at the side
local DRAW_REST_REACH_L,DRAW_REST_BEND_L=v(-.2,-.97,.06),v(.04,-.9,-.36)  -- boss: free hand low at the side
-- The pike (Vane's last phase). Parts only, flagged for a Blender pass.
local PIKE_LENGTH=15     -- shaft, butt to socket, studs at model scale 1
local PIKE_GRIP=3.4      -- from the butt to the sword hand
local PIKE_LEAD=2.5      -- along the shaft from the sword hand to the leading hand
local PIKE_SHAFT=.3      -- shaft thickness
local PIKE_TRAIL=2.6     -- length of the trail behind the pike's point
local CRONE_EDGE=v(-.98,.53,-3.04) -- the hero's blade tip in his sword hand's frame
-- The Long Toll thrown (workspace.TollRelic): copies of Vane's sword mesh
-- for the relic and for the hero's hands. A sword frame has +Y along the
-- blade, origin at the grip.
local TOLL_TILT=math.rad(17)  -- stuck: the blade's angle to the ground (the hilt stays in reach)
local TOLL_DEPTH=2.2     -- studs of the blade in the soil
local TOLL_SPINS=2       -- turns in a thrown flight (one when knocked from the hero's hands)
local TOLL_ARC=.3        -- flight height per stud of distance (2 to 7 studs)
local TOLL_TAKE=.3       -- seconds from the ground to the hero's hands
local TOLL_GLINT_EVERY=3.7 -- seconds between cold glints along the stuck blade
local TOLL_GLINT_TIME=.55
local LODGE_ENTRY=v(-.3,.5,-.55)  -- lodged: the wound, from his pelvis, rig units
local LODGE_DIR=v(.12,.42,.9).Unit -- the blade runs back and up into him; the hilt rests low in front
local LODGE_DEPTH=2.6    -- rig units of the blade inside him
-- Actor lights: a soft fill on the camera's side of the body and a rim on
-- the far side, close in, shadowless and too short to reach the ground.
local LIGHT_FILL,LIGHT_RIM=1.1,1.5 -- brightness at the dusk clearing
local LIGHT_CAVE,LIGHT_ROAD,LIGHT_LAST=.45,.7,1.25 -- scale in the cave, on the road, in the Last Toll
local Toll={kit=nil,part=nil,conn=nil,state=nil,dirty=false,flight=nil,land=nil,lodged=false,
    heroFrame=nil,takeFrom=nil,handT=nil,clock=0,shown={},ray=RaycastParams.new(),glow=LIGHT_ROAD}
Toll.ray.FilterType=Enum.RaycastFilterType.Exclude
-- v09 body state, in one table (the file is near the local limit).
--   impact: server time (workspace:GetServerTimeNow()) each fighter's next
--     blow lands, from Cast.setImpact; strike frames are fitted to it.
--   frozenUntil/freezeStart: os.clock() of the hit-stop hold (Cast.freeze).
--   ignoreDirty: the feet's ray filter needs rebuilding (actors came or went).
local Body={impact={},frozenUntil=0,freezeStart=0,ignoreDirty=true}
local FREEZE_MAX=.2      -- real seconds a hold may last, however often it is extended
local FIT_MIN,FIT_MAX=.6,1.6 -- a wind-up may play this much slower or faster to land on time
local CATCH_RATE=30      -- after a hold, the body eases onto the moved root (rad/s)
local SLIDE_OUT=.1       -- a landed blow: seconds of the slide away
local SLIDE_BACK=.25     -- and back to the root
local SLIDE_LIGHT,SLIDE_HEAVY,SLIDE_TOLL=.4,.65,.9 -- studs
local function smooth(t)
    t=math.clamp(t,0,1)
    return t*t*(3-2*t)
end
local function helm(model)
    local steel,brass,coal=rgb(58,66,77),rgb(177,117,62),rgb(25,28,31)
    local pieces={}
    local function add(size,offset,color,shape)
        local p=Instance.new("Part")
        p.Name,p.Anchored,p.CanQuery,p.CanTouch,p.CanCollide="Visor",true,false,false,false
        p.Material,p.Color,p.Size=Enum.Material.Metal,color,size
        p.Shape=shape or Enum.PartType.Block
        p.Parent=model
        pieces[p]=offset
    end
    local ball=Enum.PartType.Ball
    add(v(1.33,1.38,1.49),cf(0,.42,.02),steel,ball)
    add(v(1.29,.87,1.42),cf(0,.05,-.08),coal,ball)
    for i=-8,8 do
        local angle=i*math.pi/8.5
        local turn=ang(0,angle,0)
        add(v(.27,.086,.07),turn*cf(0,.58,-.711),brass)
        if i%2==0 then add(v(.056,.056,.06),turn*cf(0,.58,-.76),coal,ball) end
        local side=math.abs(i)
        local h=if side<=2 then .48 else .88
        add(v(.267,h,.092),turn*cf(0,if side<=2 then .013 else .08,-.688)*ang(-.14,0,0),steel)
        add(v(.275,.048,.094),turn*cf(0,if side<=2 then -.23 else -.36,-.65),brass)
        if side<=2 then add(v(.042,.21,.045),turn*cf(0,.035,-.75),coal) end
    end
    add(v(.1,.74,.11),cf(0,.47,-.739)*ang(-.08,0,0),brass)
    for i=0,10 do
        local a=i*.213-.64
        add(v(.12,.17,.19),cf(0,.42,0)*ang(a,0,0)*cf(0,.71,0),brass)
        local crest=cf(0,.42,0)*ang(a,0,0)*cf(0,.85,0)*ang(.35,0,0)
        add(v(.16,.43,.24),crest,rgb(105+3*i,26,19),ball)
    end
    return pieces
end
local function costume(id)
    local model=skins[if id=="Grell" then "Vane" else id]:Clone()
    model.Name=id.."Skin"
    local pieces={}
    if id=="Grell" then
        model:ScaleTo(8.2/10.3)
        for _,name in {"Hair","Beard","Keys","Brows","Lashes"} do model[name]:Destroy() end
        model.Tabard.Color=rgb(139,42,30)
        model.Gambeson.Color=rgb(61,40,36)
        for _,part in model:GetChildren() do
            if part.Name:match("^Iron") then
                part.Color=if part.Name=="Iron0" then rgb(128,85,50) else rgb(65,71,79)
            end
        end
        pieces=helm(model)
    end
    local driver=Driver.attach(model,if id=="Crone" then "Crone" else "Vane")
    return {model=model,driver=driver,id=id,pieces=pieces,weight=0}
end
local joints={Root="pelvis",Waist="spine_02",Neck="head",RightShoulder="upperarm_r",LeftShoulder="upperarm_l",
    RightElbow="lowerarm_r",LeftElbow="lowerarm_l",LeftHip="thigh_l",RightHip="thigh_r",
    LeftKnee="calf_l",RightKnee="calf_r",LeftAnkle="foot_l",RightAnkle="foot_r"}
-- Pose a forearm in the shoulder's frame using the original segment
-- lengths. Each rotation is absolute, so idling at the fire never drifts.
local function redirect(axis,goal)
    local cross=axis:Cross(goal)
    if cross.Magnitude<.0001 then return CFrame.identity end
    return CFrame.fromAxisAngle(cross.Unit,math.atan2(cross.Magnitude,axis:Dot(goal)))
end
local function placeArm(b,side,reach,bend,w)
    if w<.001 then return end
    local arm,elbow,hand=b["upperarm"..side],b["lowerarm"..side],b["hand"..side]
    local first=redirect(elbow.CFrame.Position,reach)
    local second=redirect(hand.CFrame.Position,bend)
    arm.Transform=arm.Transform:Lerp(first,w)
    elbow.Transform=elbow.Transform:Lerp(first:Inverse()*second,w)
    hand.Transform=hand.Transform:Lerp(second:Inverse()*ang(-.17,0,0),w)
end
-- The hero's moves with no clip (DuelPose draws them): name -> default
-- seconds and wind-up. Down is held while his State is "Down".
local PROCS={Crone_Take={"Take",.5,0},Crone_TollSlash={"TollSlash",1.15,.5},Crone_Punch={"Punch",.6,.16},
    Crone_Rise={"Rise",.8,0},Crone_Down={"Down",math.huge,0}}
local function startProc(s,name,duration,windup)
    local p=PROCS[name]
    if not p then return end
    s.driver:stop()
    local d=if duration and duration>.05 and p[1]~="Down" then duration else p[2]
    s.proc={name=p[1],t=0,duration=d,windup=math.clamp(if windup and windup>.01 then windup else p[3],0,d)}
end
-- Clocks for the body poses: the proc, the throw, the down state.
local function tick(s,dt)
    s.bodyT=(s.bodyT or 0)+dt
    if s.throwT then
        s.throwT+=dt
        if s.throwT>DuelPose.THROW_TIME+.1 then s.throwT=nil end
    end
    local state=s.cond and s.cond.state
    local p=s.proc
    if s.id=="Crone" then
        if state=="Down" and (s.lastState~="Down" or not p) and not (p and p.name=="Rise") then
            startProc(s,"Crone_Down")
        elseif state~="Down" and s.lastState=="Down" and p and p.name=="Down" then
            if state=="Dead" then s.proc=nil else startProc(s,"Crone_Rise") end
        end
        s.lastState=state
    end
    p=s.proc
    if p then
        p.t+=dt
        if p.t>=p.duration or (s.cond and s.cond.dead) then s.proc=nil end
    end
end
-- 1 while the feet should stand on the ground; 0 while a pose owns the
-- legs (a brawl pair, a fall, a kneel, the dodge, a seated or rising scene).
local UNPLANTED={Dodge=true,Death=true,Broken=true,BrokenLoop=true,BrokenEnd=true,PhaseChange=true}
local function plantGoal(s)
    if s.weight>.01 then return 0 end
    local state=s.cond and s.cond.state
    if state=="Dead" or state=="Down" then return 0 end
    local p=s.proc
    if p and (p.name=="Down" or p.name=="Rise") then return 0 end
    local a=s.driver.action
    if a and UNPLANTED[a.short] then return 0 end
    if s.model.RootPart.CFrame.UpVector.Y<.87 then return 0 end
    if s.id=="Crone" then
        if Cast.stand>0 or Cast.rest>.001 or Cast.weary>.001 then return 0 end
    elseif Cast.rise>.001 then
        return 0
    end
    return 1
end
local function animate(s,dt)
    local d=s.driver
    local target=s.target
    d.inReach=target and (target.Position-s.root.Position).Magnitude<17
    tick(s,dt)
    -- The walk cycle runs on the ground covered, not on the clock.
    if s.source then FootPlant.gait(s,dt) end
    d:update(dt)
    local bones=d.player.bones
    -- The draw gives way to any action pose that starts under it.
    if s.drawT then
        if d.action then s.drawT=nil
        else
            s.drawT+=dt
            if s.drawT>=DRAW_TIME then s.drawT=nil end
        end
    end
    local t=s.drawT
    s.drawEnv=if not t then 0
        elseif s.id=="Crone" then smooth(t/DRAW_IN)*(1-smooth((t-DRAW_GUARD)/(DRAW_TIME-DRAW_GUARD)))
        else smooth(t/DRAW_IN)*(1-smooth((t-DRAW_SWEEP)/(DRAW_TIME-DRAW_SWEEP)))
    local offsets=s.source and Pair.offsets(s.source)
    if offsets then s.offsets=offsets end
    if s.source and not offsets and Cast.stand<=0 then
        DuelPose.step(s,dt,target)
    elseif s.motion then s.motion=nil end
    s.weight+=((if offsets then 1 else 0)-s.weight)*(1-math.exp(-dt*22))
    if s.weight>.001 and s.offsets then
        for joint,name in joints do
            local b=bones[name]
            local offset=s.offsets[joint] or CFrame.identity
            if joint=="LeftShoulder" then offset*=ang(0,0,.77)
            elseif joint=="RightShoulder" then offset*=ang(0,0,-.77)
            elseif joint:find("Elbow") then
                -- The R15 proxy includes an injured-left-elbow bend in its rest pose.
                -- The skinned cast starts with two symmetrical arms.
                local restore=if s.id=="Crone" and joint=="LeftElbow" then math.rad(85) else 0
                offset*=ang(restore-.53,0,0)
            end
            if b then b.Transform=b.Transform:Lerp(offset,s.weight) end
        end
    end
    if s.id=="Vane" and Cast.rise>.001 then
        local k=Cast.rise
        local lean=math.sin(k*math.pi)
        bones.pelvis.Transform=cf(0,-1.73*k,-.62*lean)*bones.pelvis.Transform
        bones.spine_01.Transform*=ang(-.2*k-.46*lean,.14*k,0)
        bones.head.Transform*=ang(-.22*k+.36*lean,-.13*k,0)
        bones.upperarm_l.Transform*=ang(.16*k+.28*lean,0,.16*k)
        for _,side in SIDES do
            bones["thigh"..side].Transform*=ang(1.18*k,0,if side=="_l" then -.18*k else .18*k)
            bones["calf"..side].Transform*=ang(-1.43*k,0,0)
        end
    end
    if s.id=="Crone" and s.source and Cast.stand>0 then
        DuelPose.rise(s,Cast.stand)
    end
    if s.id=="Crone" and s.source and (Cast.rest>0 or Cast.weary>0) then
        local seated,ache=Cast.rest,Cast.weary
        local breath=math.sin(d.idleT*3.15)
        local curl=math.max(seated,ache)
        bones.pelvis.Transform=cf(0,-1.47*seated,.16*seated)*bones.pelvis.Transform
        bones.spine_02.Transform*=ang(-.21*ache-.36*seated+.048*breath*curl,.11*curl,0)
        bones.head.Transform*=ang(-.19*curl+.08*breath*seated,.27*seated,-.07*curl)
        -- Cradle the injured sleeve, then check the wrist with the other hand.
        local lift=seated*(.12+.09*breath)
        placeArm(bones,"_l",v(-.28,-.91,-.38),v(.65,.06+lift,-.71),curl)
        placeArm(bones,"_r",v(.24,-.88,-.41),v(-.69,.13+lift,-.66),seated)
        for _,side in SIDES do
            bones["thigh"..side].Transform=bones["thigh"..side].Transform:Lerp(ang(if side=="_l" then 1.48 else 1.36,0,if side=="_l" then -.14 else .14),seated)
            bones["calf"..side].Transform=bones["calf"..side].Transform:Lerp(ang(-1.49,0,0),seated)
        end
    end
    if s.id=="Crone" and s.source and Cast.roaming and Cast.rest<.001 then
        local quiet=math.clamp(1-d.speed/5,0,1)
        placeArm(bones,"_r",v(.14,-.95,.09),v(-.08,-.79,-.32),quiet)
        for _,side in SIDES do
            local leg=bones["thigh"..side]
            leg.Transform=leg.Transform:Lerp(ang(if side=="_l" then .14 else .03,0,if side=="_l" then -.10 else .1),quiet)
            local shin=bones["calf"..side]
            shin.Transform=shin.Transform:Lerp(ang(-.16,0,0),quiet)
        end
    end
    if s.id=="Crone" and s.source and Cast.offer>.001 then
        placeArm(bones,"_r",v(.03,-.5,-.87),v(-.32,.16,-.94),Cast.offer)
        bones.head.Transform*=ang(-.21*Cast.offer,0,0)
    end
    if s.drawEnv>.001 then
        local e,t=s.drawEnv,s.drawT
        if s.id=="Crone" then
            -- Hand to the hip, blade swept out and up; the guard takes it from there.
            local sweep=smooth((t-DRAW_SWEEP)/(DRAW_GUARD-DRAW_SWEEP))
            placeArm(bones,"_r",DRAW_HIP_REACH:Lerp(DRAW_OUT_REACH,sweep),DRAW_HIP_BEND:Lerp(DRAW_OUT_BEND,sweep),e)
            placeArm(bones,"_l",DRAW_SHEATH_REACH,DRAW_SHEATH_BEND,e*(1-sweep))
            bones.spine_01.Transform*=ang(0,DRAW_TWIST*(1-1.8*sweep)*e,0)
        else
            -- Held low at rest, then raised: fading out of rest lands in the guard.
            placeArm(bones,"_r",DRAW_REST_REACH,DRAW_REST_BEND,e)
            placeArm(bones,"_l",DRAW_REST_REACH_L,DRAW_REST_BEND_L,e)
        end
    end
    -- Last over the body: feet on the ground, planted feet held, hips to suit.
    if s.source then FootPlant.step(s,dt,plantGoal(s)) end
    if s.pike and s.pikeOut and not s.hidden then
        local hand=bones.hand_r.TransformedWorldCFrame
        local p=s.pike
        for j,offset in p.rest do p.frames[j]=hand*offset end
        workspace:BulkMoveTo(p.parts,p.frames,Enum.BulkMoveMode.FireCFrameChanged)
    end
    if not s.parts then
        s.parts,s.localFrames,s.frames={},{},{}
        for part,offset in s.pieces do
            table.insert(s.parts,part)
            table.insert(s.localFrames,offset)
        end
        s.headCount=#s.parts
        for part,offset in s.insignia or {} do
            table.insert(s.parts,part)
            table.insert(s.localFrames,offset)
        end
    end
    if #s.parts>0 then
        local chest=bones.spine_03.TransformedWorldCFrame
        local head=bones.head.TransformedWorldCFrame
        for j,offset in s.localFrames do
            s.frames[j]=(if j<=s.headCount then head else chest)*offset
        end
        workspace:BulkMoveTo(s.parts,s.frames,Enum.BulkMoveMode.FireCFrameChanged)
    end
end
local function conceal(p)
    if p:IsA("BasePart") then p.LocalTransparencyModifier=1
    elseif p:IsA("Trail") then p.Enabled=false end
end
-- A folded gorget and the gate seal, fitted over the animated cuirass.
local function regalia(s)
    local scale=s.model:GetScale()
    local cloth=if s.id=="Grell" then rgb(122,37,26) else rgb(36,70,70)
    local gold=if s.id=="Grell" then rgb(177,109,56) else rgb(184,146,84)
    s.insignia={}
    local function detail(size,at,tint,mat,shape)
        local p=Instance.new("Part")
        p.Name,p.Anchored,p.CanQuery,p.CanCollide,p.CanTouch="Livery",true,false,false,false
        p.Color,p.Material,p.Size,p.Shape=tint,mat,size*scale,shape or Enum.PartType.Block
        p.Parent=s.model
        s.insignia[p]=cf(at.Position*scale)*at.Rotation
    end
    for i=-7,7 do
        local x=i*.155
        local at=cf(x,.73+math.abs(x)*.57,-1.24+.44*x*x)*ang(0,-.72*x,if i<0 then -.54 else .54)
        detail(v(.25,.38,.12),at,cloth,Enum.Material.Fabric)
        detail(v(.24,.043,.046),at*cf(0,-.148,-.067),gold,Enum.Material.Metal)
        if i%2==0 then detail(v(.074,.074,.058),at*cf(0,.04,-.077),gold,Enum.Material.Metal,Enum.PartType.Ball) end
    end
    local pin=cf(0,.53,-1.34)*ang(0,0,.7854)
    detail(v(.53,.53,.09),pin,gold,Enum.Material.Metal)
    detail(v(.38,.38,.08),pin*cf(0,0,-.054),rgb(34,38,42),Enum.Material.Metal)
    detail(v(.16,.16,.08),pin*cf(0,0,-.091),gold,Enum.Material.Metal)
end
local function glimmer(s)
    local hand=s.driver.player.bones.hand_r
    local hilt=Instance.new("Attachment")
    local edge=Instance.new("Attachment")
    local scale=s.model:GetScale()
    hilt.Position,hilt.Parent=v(0,0,0),hand
    edge.Position=if s.id=="Crone" then v(-.98,.53,-3.04) else v(.12,7.52,-.46)*scale
    hilt.Position=edge.Position*.55
    edge.Parent=hand
    local trail=Instance.new("Trail")
    trail.Attachment0,trail.Attachment1=hilt,edge
    trail.Lifetime,trail.MinLength,trail.LightEmission=.078,.04,.77
    trail.Color=ColorSequence.new(rgb(249,211,150),rgb(170,75,43))
    trail.Transparency=NumberSequence.new(.76,1)
    trail.WidthScale=NumberSequence.new(.82,.02)
    trail.Enabled,trail.Parent=false,s.model
    s.trail,s.tip,s.edgeRest=trail,edge,edge.Position
    s.blade=if s.id=="Crone" then CRONE_EDGE.Unit else edge.Position.Unit
    -- Fill behind the hero (before a boss: the camera's side), rim on the
    -- other side at the shoulders. Both stop short of the floor.
    local u=s.driver.player.scale/3.52832
    local side=if s.id=="Crone" then 1 else -1
    local function lamp(at,range,tint)
        local a=Instance.new("Attachment")
        a.Name="ActorLight"
        a.Position,a.Parent=at,s.model.RootPart
        local light=Instance.new("PointLight")
        light.Range,light.Color,light.Shadows,light.Brightness=range,tint,false,0
        light.Parent=a
        return light
    end
    s.fill=lamp(v(-.55*u,3.6*u,1.55*u*side),4.4*u,rgb(150,176,206))
    s.rim=lamp(v(1.05*u,5*u,-1.25*u*side),3.3*u,rgb(166,198,228))
end
-- A long iron pike with a corroded leaf head, built once from parts the
-- first time a boss takes it up. A bone cannot hold a weld, so like the
-- helm and the livery the pieces are anchored and moved with the sword hand
-- in one BulkMoveTo. The shaft lies along the sword's own axis.
local function forgePike(s)
    local scale=s.model:GetScale()
    local half=PIKE_LENGTH*.5
    local turn=redirect(v(0,1,0),s.edgeRest.Unit)
    -- Hand space -> shaft centre, with the part's X axis along the shaft.
    local base=turn*cf(0,(half-PIKE_GRIP)*scale,0)*ang(0,0,math.pi/2)
    local iron,rust,crust,dark=rgb(57,54,51),rgb(110,68,44),rgb(92,58,40),rgb(72,49,37)
    local folder=Instance.new("Model")
    folder.Name="Pike"
    local parts,rest,frames={},{},{}
    local cylinder,block=Enum.PartType.Cylinder,Enum.PartType.Block
    local function piece(size,x,tint,mat,shape,turnZ)
        local p=Instance.new("Part")
        p.Name,p.Anchored,p.CanCollide,p.CanQuery,p.CanTouch="Pike",true,false,false,false
        p.Color,p.Material,p.Shape,p.Size=tint,mat,shape,size*scale
        p.Transparency,p.Parent=1,folder
        table.insert(parts,p)
        table.insert(rest,base*cf(x*scale,0,0)*ang(0,0,turnZ or 0))
        table.insert(frames,CFrame.identity)
    end
    local metal,corroded=Enum.Material.Metal,Enum.Material.CorrodedMetal
    piece(v(PIKE_LENGTH,PIKE_SHAFT,PIKE_SHAFT),0,iron,metal,cylinder)
    for _,x in {-half+PIKE_GRIP-.55,-half+PIKE_GRIP+PIKE_LEAD+.55,half-1.2} do
        piece(v(.16,PIKE_SHAFT*1.3,PIKE_SHAFT*1.3),x,rust,corroded,cylinder)
    end
    piece(v(.4,.42,.42),-half-.12,dark,corroded,cylinder)  -- butt cap
    piece(v(.18,.52,.52),half-.1,rust,corroded,cylinder)   -- collar
    piece(v(.9,.4,.4),half+.45,crust,corroded,cylinder)    -- socket
    -- Leaf blade, flat in the shaft's X-Y plane: a diamond widening out of
    -- the socket, a straight body, then two diamonds drawing it to a point.
    local foot=half+.85
    local quarter=math.pi/4
    piece(v(.467,.467,.1),foot+.33,rust,corroded,block,quarter)
    piece(v(1.3,.66,.09),foot+.98,rust,corroded,block)
    piece(v(.467,.467,.1),foot+1.63,rust,corroded,block,quarter)
    piece(v(.3,.3,.11),foot+2,rust,corroded,block,quarter)
    piece(v(2,.08,.15),foot+1.05,iron,metal,block)          -- midrib
    local point=foot+2.21
    folder.Parent=s.model
    s.pike={parts=parts,rest=rest,frames=frames}
    s.pikeTip=(base*cf(point*scale,0,0)).Position
    s.pikeHilt=(base*cf((point-PIKE_TRAIL)*scale,0,0)).Position
    s.pikeLead=turn*v(0,PIKE_LEAD*scale,0)
end
-- Sword or pike, from the boss's WeaponKind; both hidden while unarmed.
-- While he winds up a throw the sword is back in his hand (holdToll);
-- once thrown (tollGone) it is the relic's to show.
local function arm(s)
    if s.pikeOut and not s.pike then forgePike(s) end
    s.model.LongToll.Transparency=if s.holdToll then 0 elseif s.hidden or s.pikeOut or s.tollGone then 1 else 0
    if s.pike then
        local shown=if s.pikeOut and not s.hidden and not s.holdToll then 0 else 1
        for _,p in s.pike.parts do p.Transparency=shown end
    end
    -- Sparks and the trail follow whichever point is out.
    local hilt=s.trail.Attachment0
    if s.pikeOut then
        s.tip.Position,hilt.Position=s.pikeTip,s.pikeHilt
    else
        s.tip.Position,hilt.Position=s.edgeRest,s.edgeRest*.55
    end
    s.trail:Clear()
end
local HERO_TURN=redirect(v(0,1,0),CRONE_EDGE.Unit) -- hero's hand -> a sword frame along his blade
-- Built once from the Vane template: where the LongToll mesh sits in a
-- sword frame, how long the blade is, and the anchored copies.
local function tollKit()
    if Toll.kit~=nil then return Toll.kit end
    Toll.kit=false
    local template=skins.Vane
    local blade=template and template:FindFirstChild("LongToll")
    local root=template and template:FindFirstChild("RootPart")
    local hand=root and root:FindFirstChild("hand_r",true)
    if not (blade and blade:IsA("BasePart") and hand and hand:IsA("Bone")) then return false end
    -- The hand's rest frame, from the bone chain (the template is not animated).
    local rest=hand.CFrame
    local parent=hand.Parent
    while parent and parent:IsA("Bone") do
        rest=parent.CFrame*rest
        parent=parent.Parent
    end
    if not (parent and parent:IsA("BasePart")) then return false end
    local rel=(parent.CFrame*rest):Inverse()*blade.CFrame
    -- The blade runs along the mesh's longest side, away from the hand.
    local size=blade.Size
    local long=math.max(size.X,size.Y,size.Z)
    local axis=if size.X==long then v(1,0,0) elseif size.Y==long then v(0,1,0) else v(0,0,1)
    local thin=if size.X<=size.Y and size.X<=size.Z then v(1,0,0) elseif size.Y<=size.Z then v(0,1,0) else v(0,0,1)
    local dir=rel:VectorToWorldSpace(axis)
    if dir:Dot(rel.Position)<0 then dir=-dir end
    local edge=v(.12,7.52,-.46).Unit
    if dir:Dot(edge)<.7 then dir=edge end
    local turn=redirect(v(0,1,0),dir)
    local folder=Instance.new("Folder")
    folder.Name="LongTollProps"
    local function copy(name)
        local c=blade:Clone()
        for _,x in c:GetChildren() do
            if not x:IsA("SurfaceAppearance") then x:Destroy() end
        end
        c.Name=name
        c.Anchored,c.CanCollide,c.CanQuery,c.CanTouch=true,false,false,false
        c.Transparency,c.LocalTransparencyModifier=1,0
        c.Parent=folder
        return c
    end
    -- A cold glint: a thin pale sliver that runs up the flat now and then.
    local glint=Instance.new("Part")
    glint.Name="Glint"
    glint.Anchored,glint.CanCollide,glint.CanQuery,glint.CanTouch,glint.CastShadow=true,false,false,false,false
    glint.Material,glint.Color,glint.Size=Enum.Material.SmoothPlastic,rgb(214,226,238),v(.05,1.1,.05)
    glint.Transparency,glint.Parent=1,folder
    folder.Parent=workspace
    local flat=turn:Inverse()*rel
    local kit={rel=flat,turn=turn,tipLen=math.max(rel.Position:Dot(dir)+long*.5,4),folder=folder,
        relic=copy("TollRelicSword"),hero=copy("TollHeld"),glint=glint,
        flat=flat:VectorToWorldSpace(thin)*(math.min(size.X,size.Y,size.Z)*.5+.02),
        parts={},frames={}}
    Toll.kit=kit
    Body.ignoreDirty=true
    return kit
end
-- Stuck in the soil: hilt over the marker, blade running on along the
-- flight and down into the ground at a shallow angle.
local function stuckFrame(kit,part,from)
    local spot=part.Position
    local d=(spot-from)*v(1,0,1)
    d=if d.Magnitude>.1 then d.Unit else v(1,0,0)
    local list={kit.folder}
    for actor,s in active do
        table.insert(list,actor)
        table.insert(list,s.model)
    end
    Toll.ray.FilterDescendantsInstances=list
    local ground=spot.Y-.6 -- the marker rests .6 above the floor
    local hit=workspace:Raycast(spot+v(0,6,0),v(0,-20,0),Toll.ray)
    if hit then ground=hit.Position.Y end
    local blade=d*math.cos(TOLL_TILT)-v(0,math.sin(TOLL_TILT),0)
    local x=d:Cross(v(0,1,0)).Unit
    return CFrame.fromMatrix(v(spot.X,ground+(kit.tipLen-TOLL_DEPTH)*math.sin(TOLL_TILT),spot.Z),x,blade,x:Cross(blade))
end
local function relicAttach(part)
    if Toll.conn then Toll.conn:Disconnect() end
    Toll.part,Toll.conn,Toll.state,Toll.flight,Toll.land=part,nil,nil,nil,nil
    Toll.heroFrame,Toll.takeFrom=nil,nil
    Body.ignoreDirty=true
    if part then
        Toll.lodged=false
        Toll.dirty=true
        Toll.conn=part:GetAttributeChangedSignal("State"):Connect(function() Toll.dirty=true end)
    end
end
-- A State change: start a flight (from the boss's hand after his throw,
-- or from the hero's hands), or settle it in the ground.
local function relicState(kit,part,boss,hero)
    local state=part:GetAttribute("State")
    Toll.state=state
    Toll.lodged=state=="Lodged"
    local from=part:GetAttribute("From")
    if typeof(from)~="Vector3" then from=part.Position-v(1,0,0) end
    if state=="Flying" then
        local flight=tonumber(part:GetAttribute("FlightTime")) or .9
        local f={t=0,dur=math.max(.2,flight),land=stuckFrame(kit,part,from),spins=TOLL_SPINS}
        local near=function(s) return ((s.root.Position-from)*v(1,0,1)).Magnitude end
        if boss and (not hero or near(boss)<=near(hero)) then
            local dir=boss.model.RootPart.CFrame:VectorToObjectSpace((part.Position-boss.root.Position)*v(1,0,1))
            boss.throwT,boss.throwDir=0,if dir.Magnitude>.1 then dir.Unit else v(1,0,0)
            f.boss=boss
            f.dur=math.max(.3,flight-DuelPose.THROW_RELEASE)
        else
            f.start=Toll.heroFrame or cf(from)*ang(0,0,math.pi/2)
            f.spins=1
        end
        Toll.flight,Toll.land=f,f.land
    elseif state=="Ground" then
        if not Toll.flight then Toll.land=stuckFrame(kit,part,from) end
        Toll.heroFrame=nil
    else
        Toll.flight=nil
        if state=="Lodged" then Toll.heroFrame=nil end
    end
end
-- Once a frame after the actors are posed: the relic, the sword in the
-- hero's hands, the sword lodged in Vane, the glint.
local function tollStep(dt,boss,hero)
    local part=Toll.part
    if not part and not boss then Toll.lodged=false end
    local holding=hero~=nil and hero.cond.weapon=="Toll"
    if not part and not Toll.lodged and not holding and not Toll.kit then return end
    local kit=tollKit()
    if not kit then return end
    if part and Toll.dirty then
        Toll.dirty=false
        relicState(kit,part,boss,hero)
    end
    if not part and not Toll.lodged and boss then boss.tollGone=nil end
    Toll.clock+=dt
    local relicCF,lodgedCF,heroCF=nil,nil,nil
    local f=Toll.flight
    if f and f.boss and not f.start then
        local b=f.boss
        if not b.model.Parent or not b.throwT or b.throwT>=DuelPose.THROW_RELEASE then
            f.start=b.driver.player.bones.hand_r.TransformedWorldCFrame*kit.turn
            b.tollGone=true
        end
    end
    if f and f.start then
        f.t+=dt
        local u=math.clamp(f.t/f.dur,0,1)
        local half=kit.tipLen*.45
        local c0=(f.start*cf(0,half,0)).Position
        local c1=(f.land*cf(0,half,0)).Position
        local h=math.clamp((c1-c0).Magnitude*TOLL_ARC,2,7)
        local rot=f.start.Rotation:Lerp(f.land.Rotation,smooth(u))*ang(2*math.pi*f.spins*u,0,0)
        relicCF=cf(c0:Lerp(c1,u)+v(0,4*h*u*(1-u),0))*rot*cf(0,-half,0)
        if u>=1 then Toll.flight=nil end
    elseif part and Toll.land and (Toll.state=="Ground" or Toll.state=="Flying") then
        relicCF=Toll.land
    end
    if hero then hero.reachPoint=if Toll.state=="Ground" and Toll.land then Toll.land.Position else nil end
    -- In him: kept after the marker goes (the finisher), until a new throw or a reset.
    if Toll.lodged and boss and boss.model.Parent then
        local unit=boss.driver.player.scale/3.52832
        local turn=boss.model.RootPart.CFrame.Rotation
        local pelvis=boss.driver.player.bones.pelvis.TransformedWorldCFrame.Position
        local entry=pelvis+turn*(LODGE_ENTRY*unit)
        local blade=turn*LODGE_DIR
        local x=blade:Cross(v(0,1,0)).Unit
        lodgedCF=CFrame.fromMatrix(entry-blade*(kit.tipLen-LODGE_DEPTH*unit),x,blade,x:Cross(blade))
    end
    if holding then
        local hand=hero.driver.player.bones.hand_r.TransformedWorldCFrame*HERO_TURN
        Toll.handT=(Toll.handT or 0)+dt
        if Toll.takeFrom and Toll.handT<TOLL_TAKE then
            hand=Toll.takeFrom:Lerp(hand,smooth(Toll.handT/TOLL_TAKE))
        end
        heroCF,Toll.heroFrame=hand,hand
    else
        Toll.handT=nil
        if relicCF then Toll.takeFrom=relicCF end
    end
    local parts,frames=kit.parts,kit.frames
    table.clear(parts)
    table.clear(frames)
    local function show(p,key,frame)
        local on=frame~=nil
        if Toll.shown[key]~=on then
            Toll.shown[key]=on
            p.Transparency=if on then 0 else 1
        end
        if on then
            table.insert(parts,p)
            table.insert(frames,frame*kit.rel)
        end
    end
    show(kit.relic,"relic",relicCF or lodgedCF)
    show(kit.hero,"hero",heroCF)
    -- The glint, only on the blade at rest in the ground.
    local g=(Toll.clock%TOLL_GLINT_EVERY)/TOLL_GLINT_TIME
    local glinting=relicCF~=nil and not f and Toll.state=="Ground" and g<1
    if glinting then
        kit.glint.Transparency=1-.45*math.sin(math.pi*g)
        Toll.shown.glint=true
        table.insert(parts,kit.glint)
        table.insert(frames,relicCF*cf(kit.flat)*cf(0,(.1+.65*g)*(kit.tipLen-TOLL_DEPTH),0))
    elseif Toll.shown.glint then
        Toll.shown.glint=false
        kit.glint.Transparency=1
    end
    if #parts>0 then workspace:BulkMoveTo(parts,frames,Enum.BulkMoveMode.FireCFrameChanged) end
end
-- The posture shattered: reel back on the stagger clip, held SHATTER_HOLD.
-- The UI also plays the stagger on the Shatter event; whichever comes
-- second only re-times the one already playing.
local function shatter(s)
    local a=s.driver.action
    if a and a.short=="Stagger" and not a.ending and a.t<.2 then
        a.rate=a.track.length/SHATTER_HOLD
    else
        Driver.handle(s.driver,"Crone_Stagger",{duration=SHATTER_HOLD})
    end
end
function Cast.visible(actor)
    local s=active[actor]
    return s and s.model
end
function Cast.tip(actor)
    local s=active[actor]
    if s then return (s.driver.player.bones.hand_r.TransformedWorldCFrame*s.tip.CFrame).Position end
    return nil
end
local function dress(s)
    local function update()
        Support.applySkin(s.model,player:GetAttribute("GOR_Skin"))
    end
    update()
    local connection=player:GetAttributeChangedSignal("GOR_Skin"):Connect(update)
    s.model.Destroying:Once(function() connection:Disconnect() end)
end
local function bind(actor,id)
    local s=costume(id)
    s.source=actor
    s.root=actor.HumanoidRootPart
    s.hum=actor:FindFirstChildOfClass("Humanoid")
    if not s.hum then
        s.model:Destroy()
        return
    end
    local spawn=s.root.CFrame*cf(0,-s.hum.HipHeight-s.root.Size.Y*.5,0)
    s.model:PivotTo(spawn)
    s.driver.lastPos=spawn.Position
    if id=="Crone" then
        dress(s)
        s.model.Broken.Transparency=1
        -- The Toll's long grip: the left hand further down the hilt.
        s.tollLead=v(.21,-.16,.5)*(s.driver.player.scale/3.52832)
    end
    s.watch=Condition.watch(s,actor,if id=="Crone" then shatter else nil)
    s.lastState=s.cond.state
    glimmer(s)
    if id~="Crone" then regalia(s) end
    local asked=pendingDraw[actor]
    pendingDraw[actor]=nil
    if asked and os.clock()-asked<2 then s.drawT=0 end
    animate(s,0)
    s.model.Parent=workspace
    active[actor]=s
    Body.ignoreDirty=true
    for _,p in actor:GetDescendants() do conceal(p) end
    s.connection=actor.DescendantAdded:Connect(conceal)
    s.event=actor:GetAttributeChangedSignal("GOR_AnimEvent"):Connect(function()
        local raw=actor:GetAttribute("GOR_AnimEvent")
        if typeof(raw)~="string" then return end
        local name,params=Driver.decode(raw)
        if not name then return end
        -- The reel has no clip: the pose keys off State "Reel"; the hooks only
        -- start and stop it a frame sooner.
        if name:match("_ReelEnd$") then s.reelHook=nil return end
        if name:match("_Reel$") then s.reelHook=true return end
        local clip,index=name:match("_Atk_(%a+)"),params.hit or 1
        if clip and (params.phase=="Windup" or params.phase==nil) and params.duration then
            local now=s.bodyT or 0
            s.strike={from=now,at=now+params.duration,n=if clip=="Sweep" and s.cond.move=="PikeTriple" then 3 else index}
        elseif clip and params.phase=="Strike" and s.strike and s.strike.at>(s.bodyT or 0) then
            s.strike.at=s.bodyT or 0
        end
        Driver.handle(s.driver,name,params)
    end)
end
function Cast.act(name,params,windup)
    local s=active[player.Character]
    if not s then return end
    if name=="Crone_GuardEnd" then s.driver:stop("GuardUp") end
    if name=="Crone_Guard" and s.driver.action and s.driver.action.short=="Guard" then
        s.driver.action.ending=nil
        return
    end
    if PROCS[name] then
        startProc(s,name,params and params.duration,windup)
        return
    end
    local current=s.driver.action
    if name=="Crone_Stagger" and current and current.short=="Stagger" and not current.ending and current.t<.2 then
        -- Already reeling from the posture lock: re-time it instead of restarting.
        if params and params.duration and params.duration>.05 then
            current.rate=math.clamp(current.track.length/params.duration,.6,1.6)
        end
        return
    end
    if not Driver.handle(s.driver,name,params) then return end
    if name~="Crone_GuardEnd" then s.proc=nil end
    local a=s.driver.action
    if a and name=="Crone_Dodge" then a.rate=a.track.length/.36 end
    if a and windup and windup>.01 and a.hits[1] and params.duration and (name:find("Light") or name=="Crone_Heavy") then
        a.rate=a.hits[1]/windup
        a.recoverRate=(a.track.length-a.hits[1])/math.max(.05,params.duration-windup)
    end
end
function Cast.portrait(parent)
    if not skins.Crone then return nil end
    local s=costume("Crone")
    dress(s)
    s.model.Sword.Transparency,s.model.Broken.Transparency=1,1
    s.model:PivotTo(cf(1,-1.35,-231.5)*ang(0,2.56,0))
    s.model.Parent=parent
    return s
end
function Cast.frame(s,dt,t)
    animate(s,dt*.77)
    local head=s.driver.player.bones.head
    head.Transform*=ang(-.13-.08*math.cos(t*.49),.13*math.sin(t*.27),-.035)
end
function Cast.evade(side)
    local s=active[player.Character]
    if s then s.evadeSide=side end
end
-- A blow landed on `actor`: the side is read from where the other
-- fighter's weapon point is (+1 his right, -1 his left).
-- `slide` (optional, studs): how far the blow carries the body. Left out,
-- it follows `strength`: 1.4 and up (toll slash, punch, critical) SLIDE_TOLL,
-- .9 and up (heavy, counter) SLIDE_HEAVY, a boss's light hit (.54 and up)
-- SLIDE_LIGHT; the hero's guarded and deflected blows do not slide. 0: none.
function Cast.contact(actor,strength,slide)
    local s=active[actor]
    if not s or typeof(strength)~="number" then return end
    local side,attacker=nil,nil
    for other,o in active do
        if o~=s then
            attacker=o
            local tip=Cast.tip(other)
            if tip then
                local across=s.root.CFrame.RightVector:Dot(tip-s.root.Position)
                side=if across>=0 then 1 else -1
            end
        end
    end
    DuelPose.hit(s,strength,side)
    local dist=if typeof(slide)=="number" then slide
        elseif strength>=1.4 then SLIDE_TOLL
        elseif strength>=.9 then SLIDE_HEAVY
        elseif s.id~="Crone" and strength>=.54 then SLIDE_LIGHT
        else 0
    dist=math.clamp(dist,0,1.2)
    if dist<.01 then return end
    -- Along the blade's travel, away from the striker, and off the struck side.
    local flat=v(1,0,1)
    local dir=Vector3.zero
    if attacker then
        local travel=(attacker.tipVel or Vector3.zero)*flat
        if travel.Magnitude>4 then dir+=travel.Unit end
        local away=(s.root.Position-attacker.root.Position)*flat
        if away.Magnitude>.1 then dir+=away.Unit*.6 end
    end
    if side then dir-=s.root.CFrame.RightVector*flat*(.4*side) end
    if dir.Magnitude<.05 then dir=-s.root.CFrame.LookVector*flat end
    if dir.Magnitude<.05 then return end
    s.slide={t=0,dist=dist,dir=dir.Unit,from=s.root.Position}
end
-- The world point on a fighter's weapon ("Hero" or "Boss") nearest the other
-- fighter's chest right now: on the segment from the grip (the pike: from
-- behind its head) to the point. Unarmed, his sword hand. nil when that
-- fighter has no body on screen.
function Cast.bladePoint(who)
    if who~="Hero" and who~="Boss" then return nil end
    local s,o=nil,nil
    for _,x in active do
        if (x.id=="Crone")==(who=="Hero") then
            if not s then s=x end
        elseif not o then
            o=x
        end
    end
    if not s then return nil end
    local hand=s.driver.player.bones.hand_r.TransformedWorldCFrame
    local armed
    if s.id=="Crone" then
        local kind=s.cond and s.cond.weapon
        armed=kind~="None"
    else
        armed=not s.hidden and (s.pikeOut==true or s.holdToll==true or not s.tollGone)
    end
    if not armed then return hand.Position end
    local tip=(hand*s.tip.CFrame).Position
    local from=if s.pikeOut and s.id~="Crone" then (hand*s.trail.Attachment0.CFrame).Position else hand.Position
    if not o then return tip end
    local chest=o.driver.player.bones.spine_03
    local at=if chest then chest.TransformedWorldCFrame.Position else o.root.Position
    local span=tip-from
    local len2=span:Dot(span)
    if len2<1e-6 then return tip end
    return from+span*math.clamp((at-from):Dot(span)/len2,0,1)
end
-- Hold both bodies (pose, feet and place) for `seconds` of real time: the
-- hit stop. Repeated calls extend it; one hold never passes FREEZE_MAX.
-- Afterwards each body eases onto where its root went, with no jump.
function Cast.freeze(seconds)
    if typeof(seconds)~="number" or seconds~=seconds or seconds<=0 then return end
    local now=os.clock()
    if now>=Body.frozenUntil then Body.freezeStart=now end
    Body.frozenUntil=math.min(math.max(Body.frozenUntil,now+seconds),Body.freezeStart+FREEZE_MAX)
end
-- When `who`'s next blow lands ("Hero": Swing.impact; "Boss": Telegraph.impact).
-- `serverTime` is in workspace:GetServerTimeNow() time, as the events carry
-- it, not os.clock(). The wind-up still to play stretches or squeezes
-- (FIT_MIN to FIT_MAX of its planned speed) so the strike frame comes then;
-- the strike keeps its own speed. A newer call (a re-timed Telegraph) wins.
function Cast.setImpact(who,serverTime)
    if (who~="Hero" and who~="Boss") or typeof(serverTime)~="number" or serverTime~=serverTime then return end
    Body.impact[who]=serverTime
end
function Cast.reset()
    Toll.lodged,Toll.flight,Toll.heroFrame=false,nil,nil
    for actor,s in active do
        s.driver.action,s.driver.out,s.motion,s.weight=nil,nil,nil,0
        s.driver.speed=0
        s.trail:Clear()
        s.drawT=nil
        s.proc,s.throwT,s.strike,s.reelHook=nil,nil,nil,nil
        if s.cond then
            s.cond.reel=nil
            -- Re-read the weapon; the step re-arms the boss on its next frame.
            s.cond.weaponKind=actor:GetAttribute("WeaponKind")
        end
        if s.id~="Crone" then s.pikeOut=nil end
        s.slide,s.catch=nil,nil
        FootPlant.reset(s)
    end
    table.clear(Body.impact)
    Body.frozenUntil=0
end
-- The sword-draw gesture (about DRAW_TIME) when a fight opens. Safe on any
-- actor, twice in a row or mid-fight: it does nothing while an action pose
-- plays or a draw is already running. An actor whose double is not bound
-- yet draws as soon as it is, if that is within two seconds.
function Cast.draw(actor)
    if typeof(actor)~="Instance" then return end
    local s=active[actor]
    if not s then
        pendingDraw[actor]=os.clock()
        return
    end
    if s.drawT or s.driver.action or not s.cond or s.cond.dead then return end
    if s.id=="Crone" and (s.cond.weapon=="None" or s.cond.weapon=="Broken" or s.cond.weapon=="Toll") then return end
    s.drawT=0
end
-- The hero's breath, for anything that should pulse with it (-1..1), and
-- how hurt he looks (0..1, smoothed).
function Cast.breath()
    local s=active[player.Character]
    local c=s and s.cond
    if not c or not c.phase then return 0,0 end
    return math.sin(c.phase),c.hurt
end
function Cast.holdGuard(held)
    local s=active[player.Character]
    if s and held and not s.driver.action and s.source:GetAttribute("State")=="Idle" then
        s.driver:play("Guard",{fadeIn=.11})
    end
end
-- The key stays attached to the handing and receiving palms through the
-- gesture. Collect the few small pieces for one batched transform.
local function keyModel(parent)
    local parts,rest,frames={},{},{}
    local function fit(dim,localFrame)
        local p=Instance.new("Part")
        p.Name,p.Color,p.Material="Brass key",rgb(243,175,62),Enum.Material.Metal
        p.Anchored,p.CanCollide,p.CanTouch,p.CanQuery,p.CastShadow=true,false,false,false,false
        p.Size,p.Parent=dim,parent
        table.insert(parts,p)
        table.insert(rest,localFrame)
    end
    for j=1,8 do fit(v(.123,.045,.052),ang(0,0,j*math.pi/4)*cf(0,.132,0)) end
    fit(v(.062,.48,.067),cf(0,-.36,0))
    fit(v(.18,.059,.06),cf(.06,-.57,0))
    fit(v(.12,.049,.06),cf(.032,-.47,0))
    return function(point)
        local at=cf(point)*ang(0,.7,.16)
        for j,p in parts do frames[j]=at*rest[j] end
        workspace:BulkMoveTo(parts,frames,Enum.BulkMoveMode.FireCFrameChanged)
    end
end

local ferryman
function Cast.ferryman(point)
    if ferryman then
        ferryman.model:Destroy()
        ferryman=nil
    end
    if not point or not skins.Crone then return end
    local s=costume("Crone")
    local m=s.model
    m.Name="Orren"
    m.Sword.Transparency,m.Broken.Transparency=1,1
    for name,tint in {Shawl=rgb(184,124,44),TunicSkirt=rgb(41,67,61),Shirt=rgb(46,73,65),
        ChestWrap=rgb(69,70,54),ArmWraps=rgb(166,135,81),Trousers=rgb(69,56,45)} do
        local cloth=m:FindFirstChild(name)
        if cloth then cloth.Color=tint end
    end
    for _,name in {"Beard","Hair","Brows"} do
        local hair=m:FindFirstChild(name)
        if hair then
            hair.TextureContent=Content.none
            hair.Color=rgb(163,157,139)
        end
    end
    -- Give the boatman a salt-faded linen coat and a different silhouette.
    for _,name in {"Shawl","Shirt","ChestWrap","TunicSkirt"} do
        local cloth=m:FindFirstChild(name)
        if cloth and cloth:IsA("MeshPart") then
            cloth.TextureContent=Content.none
            cloth.Material=Enum.Material.Fabric
        end
    end
    m:ScaleTo(m:GetScale()*.92)
    m:PivotTo(cf(point.x,.05,point.z)*ang(0,2.52,0))
    s.driver.lastPos=m.RootPart.Position
    m.Parent=workspace
    s.key=keyModel(m)
    s.key(v(0,-100,0))
    ferryman=s
    Body.ignoreDirty=true
end

-- The feet's ray filter: every fighter, every double, the Toll's copies
-- and its marker. Rebuilt only when one of them comes or goes.
local function plantIgnore()
    Body.ignoreDirty=false
    local list={}
    for actor,s in active do
        table.insert(list,actor)
        table.insert(list,s.model)
    end
    if ferryman then table.insert(list,ferryman.model) end
    if Toll.kit then table.insert(list,Toll.kit.folder) end
    local relic=workspace:FindFirstChild("TollRelic")
    if relic then table.insert(list,relic) end
    FootPlant.ignore(list)
end
-- Fit the wind-up still to play to the impact time Cast.setImpact gave
-- (server time). Clip moves: the rate up to the next hit, kept within
-- FIT_MIN..FIT_MAX of the rate the move was started with; at the impact a
-- boss's clip is let through its hit at the authored speed instead of
-- waiting for the Strike hook. The hero's clip-less moves (s.proc): the
-- wind-up length, the strike and recovery shifted with it.
local function retime(s)
    local who=if s.id=="Crone" then "Hero" else "Boss"
    local at=Body.impact[who]
    if not at then return end
    local left=at-workspace:GetServerTimeNow()
    if left<-.25 then
        Body.impact[who]=nil
        return
    end
    local scale=Cast.scale
    local a=s.driver.action
    local short=a and a.short or ""
    local swing=if s.id=="Crone" then (short:find("^Light")~=nil or short=="Heavy" or short=="Crit") else short:find("^Atk_")~=nil
    if a and swing and not a.ending then
        if left<=0 then
            if a.stopAt and a.t>=a.stopAt-.0001 then
                a.stopAt=nil
                a.rate=1
            end
        elseif scale>.01 then
            local index=nil
            for i,h in a.hits do
                if h>a.t+.0001 then
                    index=i
                    break
                end
            end
            if index then
                -- A rate someone else set (a hook, Cast.act) is the plan to fit around.
                if a.fitHit~=index or a.rate~=a.fitRate then a.fitHit,a.fitBase=index,a.rate end
                local base=math.max(a.fitBase,.05)
                a.rate=math.clamp((a.hits[index]-a.t)/(left*scale),base*FIT_MIN,base*FIT_MAX)
                a.fitRate=a.rate
            end
        end
    end
    -- The pike thrusts' own clock (DuelPose strikeTimes) lands with it.
    local st=s.strike
    local now=s.bodyT or 0
    if st and left>0 and st.at>now then st.at=now+left*scale end
    local p=s.proc
    if p and (p.name=="TollSlash" or p.name=="Punch") and p.t<p.windup and left>0 and scale>.01 then
        p.w0=p.w0 or p.windup
        local w=math.clamp(p.t+left*scale,p.w0*FIT_MIN,p.w0*FIT_MAX)
        if w>p.t then
            p.duration+=w-p.windup
            p.windup=w
        end
    end
end
-- Where the body stands off its root: the slide of a landed blow, and the
-- ease back onto the root after a hold. Visual only; the root is the server's.
local function bodyOffset(s,dt,pose)
    local extra=Vector3.zero
    if s.held then
        local gap=s.held.Position-pose.Position
        s.catch=if gap.Magnitude<4 then gap else nil
        s.held=nil
    end
    if s.catch then
        s.catch*=math.exp(-dt*CATCH_RATE)
        if s.catch.Magnitude<.01 then s.catch=nil else extra+=s.catch end
    end
    local sl=s.slide
    if sl then
        sl.t+=dt*Cast.scale
        if sl.t>=SLIDE_OUT+SLIDE_BACK then
            s.slide=nil
        else
            local k=smooth(sl.t/SLIDE_OUT)*(1-smooth((sl.t-SLIDE_OUT)/SLIDE_BACK))
            -- Where the server carried him the same way, that takes the slide's place.
            local carried=math.max(0,(s.root.Position-sl.from):Dot(sl.dir))
            extra+=sl.dir*math.max(0,sl.dist*k-carried)
        end
    end
    return extra
end

local function step(dt)
    if ferryman then
        local d=ferryman.driver
        d:update(dt*.88)
        local b,t=d.player.bones,d.idleT
        for _,side in SIDES do
            b["thigh"..side].Transform=ang(.11,0,if side=="_l" then -.086 else .086)
            b["calf"..side].Transform=ang(-.16,0,0)
            b["foot"..side].Transform=ang(.05,0,0)
        end
        b.spine_02.Transform*=ang(-.13,0,.05)
        b.head.Transform*=ang(-.09+.066*math.sin(t*(if Cast.speaking then 4.7 else .86)),.12*math.sin(t*.79),-.07)
        ferryman.gesture=(ferryman.gesture or 0)+((if Cast.speaking then 1 else 0)-(ferryman.gesture or 0))*(1-math.exp(-dt*6))
        local talk=ferryman.gesture*(.22+.12*math.sin(t*3)+.07*math.sin(.93*t+d.phase))
        placeArm(b,"_r",v(.28,-.89,-.21),v(-.27,-.74+talk,-.47-talk),1)
        placeArm(b,"_l",v(-.04,-.49,-.88),v(.32,.15,-.94),Cast.take)
        b.head.Transform*=ang(-.18*Cast.take,0,0)
    end
    local c=player.Character
    if c and c:FindFirstChild("HumanoidRootPart") and c:GetAttribute("Dressed") and skins.Crone and not active[c] then bind(c,"Crone") end
    local opponent=nil
    local glow=LIGHT_ROAD
    if not Cast.roaming then
    for _,a in tags:GetTagged("GOR_Boss") do
        if a:IsDescendantOf(workspace) then
            opponent=a:FindFirstChild("HumanoidRootPart")
            local id=a:GetAttribute("BossId")
            glow=if id=="Grell" then LIGHT_CAVE elseif a:GetAttribute("Phase")=="LastToll" then LIGHT_LAST elseif id=="Vane" then 1 else LIGHT_ROAD
        end
        if a:IsDescendantOf(workspace) and a:FindFirstChild("HumanoidRootPart") and not active[a] and skins.Vane and a:GetAttribute("BossId") then
            bind(a,a:GetAttribute("BossId"))
        end
    end
    end
    Toll.glow+=(glow-Toll.glow)*(1-math.exp(-dt*2.5))
    if Body.ignoreDirty then plantIgnore() end
    -- A hit-stop hold: no pose, foot or place changes until it ends.
    local frozen=os.clock()<Body.frozenUntil
    local hero,boss=nil,nil
    for actor,s in active do
        if not s.root:IsDescendantOf(workspace) or (s.id=="Crone" and actor~=c) then
            s.connection:Disconnect()
            s.event:Disconnect()
            s.watch:Disconnect()
            s.model:Destroy()
            active[actor]=nil
            Body.ignoreDirty=true
            continue
        end
        s.target=if s.id=="Crone" then opponent else c and c:FindFirstChild("HumanoidRootPart")
        local state=s.cond.state
        local r=s.root
        local pose=r.CFrame*cf(0,-s.hum.HipHeight-r.Size.Y*.5,0)
        -- The body is drawn at its base pose (the root, eased for a boss)
        -- plus s.extra (bodyOffset); the driver and the duel pose are told
        -- only about the base, so an offset never reads as a step.
        local base=s.lastBase or s.model.RootPart.CFrame
        if frozen then
            -- Held where it is; the offset to the moving root is kept for the ease back.
            s.held=s.held or s.model.RootPart.CFrame
            s.lastBase=pose
            s.extra=s.held.Position-pose.Position
        elseif (pose.Position-base.Position).Magnitude>8 then
            s.trail:Clear()
            s.motion=nil
            s.driver.speed,s.driver.lastPos=0,pose.Position
            s.model:PivotTo(pose)
            s.lastBase,s.extra,s.slide,s.catch,s.held=pose,nil,nil,nil,nil
            FootPlant.reset(s)
        else
            if s.id~="Crone" and state~="Scripted" and s.weight<.01 then
                pose=base:Lerp(pose,1-math.exp(-dt*28))
            end
            s.lastBase=pose
            local extra=bodyOffset(s,dt,pose)
            s.model.RootPart.CFrame=pose+extra
            local moved=extra-(s.extra or Vector3.zero)
            s.extra=extra
            if moved.Magnitude>1e-5 then
                s.driver.lastPos+=moved
                if s.motion and s.motion.last then s.motion.last=s.motion.last+moved end
            end
        end
        if math.abs(Toll.glow-(s.glowSet or -1))>.01 then
            s.glowSet=Toll.glow
            s.fill.Brightness,s.rim.Brightness=LIGHT_FILL*Toll.glow,LIGHT_RIM*Toll.glow
        end
        if s.id=="Crone" then
            hero=s
            local kind=s.cond.weapon
            if s.weapon~=kind then
                s.weapon=kind
                -- Holding the Toll: his own blade is put away; the copy in his hands is the Toll's.
                s.model.Sword.Transparency=if kind=="None" or kind=="Broken" or kind=="Toll" then 1 else 0
                s.model.Broken.Transparency=if kind=="Broken" then 0 else 1
                local kit=if kind=="Toll" then tollKit() else nil
                s.tip.Position=if kit then CRONE_EDGE.Unit*kit.tipLen
                    else CRONE_EDGE*(if kind=="Broken" then .4 else 1)
                s.trail.Attachment0.Position=s.tip.Position*.55
            end
        elseif s.id=="Vane" then
            boss=s
            local hold=s.throwT~=nil and s.throwT<DuelPose.THROW_RELEASE
            if hold~=s.holdToll or s.tollGone~=s.armedGone then
                s.holdToll,s.armedGone=hold,s.tollGone
                arm(s)
            end
        end
        local a=s.driver.action
        if s.id~="Crone" then
            -- A staged fall already rotates the whole body. Avoid adding a second death rotation.
            if state=="Dead" and r.CFrame.UpVector.Y<.5 and a and a.short=="Death" then
                s.driver.action=nil
                a=nil
            elseif state=="Scripted" and a and a.short:find("^Atk_") then
                s.driver:stop()
            end
        end
        local activeTrace=false
        if a and not a.ending then
            for i,hit in a.hits do
                if a.t>=hit-.085 and a.t<=hit+.09 then activeTrace=true end
                if i==1 and a.t>=hit and a.recoverRate then
                    a.rate=a.recoverRate
                    a.recoverRate=nil
                end
            end
        end
        if s.id=="Crone" and s.cond.weapon=="None" then activeTrace=false end
        s.trail.Enabled=activeTrace and s.weight<.05 and state~="Dead"
        if s.id~="Crone" then
            local hide=s.weight>.42 and Pair.unarmed(actor)
            local pike=s.cond.weaponKind=="Pike"
            if hide~=s.hidden or pike~=s.pikeOut then
                s.hidden,s.pikeOut=hide,pike
                arm(s)
            end
            if s.id=="Vane" then
                local phase=actor:GetAttribute("PhaseIndex") or 1
                if phase~=s.phase then
                    s.phase=phase
                    s.model.Tabard.Color=if phase==3 then rgb(85,26,19) elseif phase==2 then rgb(48,58,59) else rgb(42,73,74)
                    for part in s.insignia do
                        if part.Material==Enum.Material.Fabric then
                            part.Color=s.model.Tabard.Color
                        end
                    end
                end
            end
        end
        if not frozen then
            retime(s)
            animate(s,dt*Cast.scale)
            -- The blade point's travel, for which way a landed blow carries the body.
            local tip=(s.driver.player.bones.hand_r.TransformedWorldCFrame*s.tip.CFrame).Position
            if s.tipAt and dt>0 then s.tipVel=(tip-s.tipAt)/dt end
            s.tipAt=tip
        end
        if ferryman and s.id=="Crone" then
            if Cast.offer>.04 or Cast.hasKey then
                local from=s.driver.player.bones.hand_r.TransformedWorldCFrame.Position
                local to=ferryman.driver.player.bones.hand_l.TransformedWorldCFrame.Position
                local reach=if Cast.hasKey then 1 else math.clamp((Cast.take-.53)/.4,0,1)
                ferryman.key(from:Lerp(to,reach)-v(0,.14,0))
                ferryman.handed=true
            elseif ferryman.handed then
                ferryman.key(v(0,-100,0))
                ferryman.handed=false
            end
        end
    end
    tollStep(if frozen then 0 else dt*Cast.scale,boss,hero)
end
-- The thrown sword's marker comes and goes with the phase and the retry.
local function watchRelic(child)
    if child.Name=="TollRelic" and child:IsA("BasePart") then relicAttach(child) end
end
workspace.ChildAdded:Connect(watchRelic)
workspace.ChildRemoved:Connect(function(child)
    if child==Toll.part then relicAttach(nil) end
end)
do
    local found=workspace:FindFirstChild("TollRelic")
    if found then watchRelic(found) end
end
-- Attributes, children and references can arrive on different network frames.
local function complete(model)
    if not model then return false end
    local root=model:FindFirstChild("RootPart")
    if not root or model.PrimaryPart~=root then return false end
    local bones,parts,maps=0,0,0
    for _,bone in root:GetDescendants() do
        if bone:IsA("Bone") then bones+=1 end
    end
    for _,part in model:GetChildren() do
        if part:IsA("MeshPart") then
            local joint=part:FindFirstChildOfClass("Motor6D")
            if not joint or joint.Part0~=root or joint.Part1~=part or part.MeshContent==Content.none then return false end
            parts+=1
            if part.TextureContent~=Content.none then maps+=1 end
        end
    end
    return bones==model:GetAttribute("Bones") and parts==model:GetAttribute("Parts") and maps==model:GetAttribute("Maps")
end
function Cast.load()
    if Cast.ready or Cast.loading then return end
    Cast.loading,Cast.error=true,nil
    task.spawn(Driver.warm)
    local deadline=os.clock()+60
    local folder=RS:WaitForChild("Wardrobe",20)
    while folder and os.clock()<deadline do
        local status=folder:GetAttribute("Status")
        if status=="Failed" then
            Cast.error,Cast.loading="unavailable",false
            return
        end
        if status=="Ready" and complete(folder:FindFirstChild("Crone")) and complete(folder:FindFirstChild("Vane")) then
            local ok,err=pcall(function()
                game:GetService("ContentProvider"):PreloadAsync({folder.Crone,folder.Vane},function(_,state)
                    if state~=Enum.AssetFetchStatus.Success then Cast.error="download" end
                end)
            end)
            if not ok or Cast.error then
                warn("[Cast] Content preload failed",err)
                break
            end
            skins.Crone,skins.Vane=folder.Crone,folder.Vane
            Run:BindToRenderStep("GOR_Cast",Enum.RenderPriority.Character.Value+1,step)
            Cast.ready,Cast.loading=true,false
            return
        end
        task.wait(.1)
    end
    Cast.error,Cast.loading="download",false
end
return Cast
