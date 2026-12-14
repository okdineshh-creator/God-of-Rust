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
local function animate(s,dt)
    local d=s.driver
    local target=s.target
    d.inReach=target and (target.Position-s.root.Position).Magnitude<17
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
    local rim=Instance.new("Attachment")
    rim.Position,rim.Parent=v(-2.4,if s.id=="Crone" then 7 else 9,1.7),s.model.RootPart
    local light=Instance.new("PointLight")
    light.Range,light.Brightness,light.Color,light.Parent=9,1.02,rgb(151,189,222),rim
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
local function arm(s)
    if s.pikeOut and not s.pike then forgePike(s) end
    s.model.LongToll.Transparency=if s.hidden or s.pikeOut then 1 else 0
    if s.pike then
        local shown=if s.pikeOut and not s.hidden then 0 else 1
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
    end
    s.watch=Condition.watch(s,actor,if id=="Crone" then shatter else nil)
    glimmer(s)
    if id~="Crone" then regalia(s) end
    local asked=pendingDraw[actor]
    pendingDraw[actor]=nil
    if asked and os.clock()-asked<2 then s.drawT=0 end
    animate(s,0)
    s.model.Parent=workspace
    active[actor]=s
    for _,p in actor:GetDescendants() do conceal(p) end
    s.connection=actor.DescendantAdded:Connect(conceal)
    s.event=actor:GetAttributeChangedSignal("GOR_AnimEvent"):Connect(function()
        local name,params=Driver.decode(actor:GetAttribute("GOR_AnimEvent"))
        if name then Driver.handle(s.driver,name,params) end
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
    local current=s.driver.action
    if name=="Crone_Stagger" and current and current.short=="Stagger" and not current.ending and current.t<.2 then
        -- Already reeling from the posture lock: re-time it instead of restarting.
        if params and params.duration and params.duration>.05 then
            current.rate=math.clamp(current.track.length/params.duration,.6,1.6)
        end
        return
    end
    if not Driver.handle(s.driver,name,params) then return end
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
function Cast.contact(actor,strength)
    DuelPose.hit(active[actor],strength)
end
function Cast.reset()
    for actor,s in active do
        s.driver.action,s.driver.out,s.motion,s.weight=nil,nil,nil,0
        s.driver.speed=0
        s.trail:Clear()
        s.drawT=nil
        if s.cond then
            s.cond.reel=nil
            -- Re-read the weapon; the step re-arms the boss on its next frame.
            s.cond.weaponKind=actor:GetAttribute("WeaponKind")
        end
        if s.id~="Crone" then s.pikeOut=nil end
    end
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
    if s.id=="Crone" and (s.cond.weapon=="None" or s.cond.weapon=="Broken") then return end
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
    if not Cast.roaming then
    for _,a in tags:GetTagged("GOR_Boss") do
        if a:IsDescendantOf(workspace) then opponent=a:FindFirstChild("HumanoidRootPart") end
        if a:IsDescendantOf(workspace) and a:FindFirstChild("HumanoidRootPart") and not active[a] and skins.Vane and a:GetAttribute("BossId") then
            bind(a,a:GetAttribute("BossId"))
        end
    end
    end
    for actor,s in active do
        if not s.root:IsDescendantOf(workspace) or (s.id=="Crone" and actor~=c) then
            s.connection:Disconnect()
            s.event:Disconnect()
            s.watch:Disconnect()
            s.model:Destroy()
            active[actor]=nil
            continue
        end
        s.target=if s.id=="Crone" then opponent else c and c:FindFirstChild("HumanoidRootPart")
        local state=s.cond.state
        local r=s.root
        local pose=r.CFrame*cf(0,-s.hum.HipHeight-r.Size.Y*.5,0)
        if (pose.Position-s.model.RootPart.Position).Magnitude>8 then
            s.trail:Clear()
            s.motion=nil
            s.driver.speed,s.driver.lastPos=0,pose.Position
            s.model:PivotTo(pose)
        else
            if s.id~="Crone" and state~="Scripted" and s.weight<.01 then
                pose=s.model.RootPart.CFrame:Lerp(pose,1-math.exp(-dt*28))
            end
            s.model.RootPart.CFrame=pose
        end
        if s.id=="Crone" then
            local kind=s.cond.weapon
            if s.weapon~=kind then
                s.weapon=kind
                s.model.Sword.Transparency=if kind=="None" or kind=="Broken" then 1 else 0
                s.model.Broken.Transparency=if kind=="Broken" then 0 else 1
                s.tip.Position=v(-.98,.53,-3.04)*(if kind=="Broken" then .4 else 1)
                s.trail.Attachment0.Position=s.tip.Position*.55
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
        animate(s,dt*Cast.scale)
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
