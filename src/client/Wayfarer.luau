--!nonstrict
-- Local presentation of the server's crossing. Keep the walking stick,
-- replace the combat controls with one contextual action and a trail map.
local Road=require(game:GetService("ReplicatedStorage").Shared.Road)
local Input=game:GetService("UserInputService")
local Cast=require(script.Parent.Cast)
local Camera=require(script.Parent.CameraRig)
local Movement=require(script.Parent.Movement)
local Style=require(script.Parent.UIStyle)
local Way={active=false,stage=nil,complete=false}
local V,U,P,R=Vector2.new,UDim2.new,UDim2.fromOffset,Color3.fromRGB
local gold,ink,ivory=R(219,168,91),R(17,20,19),R(252,239,207)
local panel,title,objective,map,marker,you,caption,voice,button,veil,touch,action
local regionAt=0
local began,opened,lastPress=0,0,-math.huge
local function frame(parent,w,h,x,y,col,alpha)
	local f=Instance.new("Frame")
	f.Size,f.Position,f.AnchorPoint=P(w,h),P(x,y),V(.5,.5)
	f.BorderSizePixel,f.BackgroundColor3,f.BackgroundTransparency=0,col,alpha or 0
	f.Parent=parent
	return f
end
local function label(parent,size,anchor,textColor,font)
	local t=Instance.new("TextLabel")
	t.AnchorPoint,t.BackgroundTransparency,t.TextColor3=V(.5,.5),1,textColor
	t.Position,t.Size,t.TextSize=anchor,U(.94,0,0,size+8),size
	t.TextStrokeTransparency,t.Text,t.FontFace,t.Parent=.38,"",font or Style.title(),parent
	return t
end
local function dot(parent,d,x,y,col)
	local f=frame(parent,d,d,x,y,col,0)
	f.Rotation=45
	return f
end
local function point(x,z) return V(74+x*.609,74+z*.609) end
local function routeMap()
	map=frame(panel,148,148,0,0,ink,.26)
	map.Position=U(1,-102,0,105)
	local edge=Instance.new("UIStroke")
	edge.Color,edge.Transparency,edge.Thickness,edge.Parent=gold,.5,1,map
	local corner=Instance.new("UICorner")
	corner.CornerRadius,corner.Parent=UDim.new(1,0),map
	frame(map,144,7,74,74,R(84,140,148),.47)
    for _,x in Road.bridges do
        frame(map,5,12,point(x,0).X,74,R(164,131,92),.12)
    end
    for _,p in Road.regions do
        local at=point(p.x,p.z)
        dot(map,5,at.X,at.Y,R(157,172,144))
    end
    for _,p in Road.seals do
        local at=point(p.x,p.z)
        local c=R(224,99,62)
        frame(map,7,2,at.X,at.Y,c).Rotation=45
        frame(map,7,2,at.X,at.Y,c).Rotation=-45
    end
    local n=label(map,12,P(74,10),gold)
	n.Text="N"
	local prev
	for _,p in {Road.spawn,Road.camp,{x=Road.bridgeX,z=7},{x=Road.bridgeX,z=-7},Road.boatman,Road.shrine} do
		local at=point(p.x,p.z)
		if prev then
			local mid=(prev+at)*.5
			local delta=at-prev
			local line=frame(map,delta.Magnitude,1.5,mid.X,mid.Y,ivory,.34)
			line.Rotation=math.deg(math.atan2(delta.Y,delta.X))
		end
		dot(map,4,at.X,at.Y,gold)
		prev=at
	end
	marker=dot(map,10,0,0,gold)
	dot(marker,5,5,5,ink)
	you=frame(map,1,1,0,0,ink,1)
	dot(you,7,0,0,ivory)
	frame(you,2,5,0,-7,ivory)
end

function Way.init(gui,remote)
	action=remote
	panel=frame(gui,0,0,0,0,ink,1)
	panel.Name,panel.Size,panel.Position,panel.Visible,panel.ZIndex="RivenFord",UDim2.fromScale(1,1),UDim2.fromScale(.5,.5),false,18
	local uiScale=Instance.new("UIScale")
	uiScale.Parent=panel
	local function fit()
		local scale=math.clamp(gui.AbsoluteSize.Y/730,.65,1.08)
		uiScale.Scale=scale
		panel.Size=UDim2.fromScale(1/scale,1/scale)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
	local top=frame(panel,0,104,0,0,ink,.34)
	top.Size,top.Position=U(1,0,0,104),U(.5,0,0,52)
	local gradient=Instance.new("UIGradient")
	gradient.Transparency=NumberSequence.new(0,1)
	gradient.Rotation,gradient.Parent=90,top
	title=label(panel,15,U(.5,0,0,27),gold,Style.label(Enum.FontWeight.Medium))
	title.Text="T H E   R I V E N   F O R D"
	objective=label(panel,23,U(.5,0,0,58),ivory)
	routeMap()
	voice=label(panel,15,U(.5,0,1,-137),gold,Style.label(Enum.FontWeight.Medium))
	caption=label(panel,27,U(.5,0,1,-103),ivory)
	caption.TextWrapped,caption.Size=true,U(.91,0,0,68)
	button=Instance.new("TextButton")
	button.Name,button.Size,button.AnchorPoint,button.Position="Interact",P(273,if Input.TouchEnabled then 68 else 43),V(.5,1),U(.5,0,1,if Input.TouchEnabled then -9 else -25)
	button.FontFace,button.TextSize,button.TextColor3=Style.title(),24,ivory
	button.BackgroundColor3,button.BackgroundTransparency,button.BorderSizePixel,button.Parent=ink,.24,0,panel
	local line=Instance.new("UIStroke")
	line.ApplyStrokeMode,line.Color,line.Transparency,line.Parent=Enum.ApplyStrokeMode.Border,gold,.48,button
	button.Activated:Connect(function() Way.interact() end)
	veil=frame(panel,0,0,0,0,ink,1)
	veil.Size,veil.Position,veil.ZIndex=UDim2.fromScale(1,1),UDim2.fromScale(.5,.5),21
end

function Way.interact()
	if not Way.active or not button.Visible or os.clock()-lastPress<.32 then return end
	lastPress=os.clock()
	action:FireServer("Travel",{stage=Way.stage,film=game.Players.LocalPlayer:GetAttribute("GOR_Story")~=false})
end

function Way.finish()
	-- Hold the two-shot and the key under the closing title.
	Way.active,Way.complete,panel.Visible=false,true,false
	if touch then touch.Visible=false end
end

function Way.set(stage,entry)
	Way.complete=false
	if touch then touch.Visible=true end
	local b=Road.beats[stage]
	Cast.roaming=b~=nil
	Cast.hasKey=stage=="Home" or stage=="Close" or stage=="Roam"
	if b and (entry or not Way.active) then
		touch=panel.Parent:FindFirstChild("Touch")
		if touch then
			for _,btn in touch:GetChildren() do
				if btn:IsA("TextButton") then btn.Visible=btn.Name=="GoR_Run" end
			end
		end
		opened=os.clock()
		Cast.ferryman(Road.boatman)
		veil.BackgroundTransparency=0
	end
	began=os.clock()
	Way.stage,Way.active,panel.Visible=stage,b~=nil,b~=nil
	button.Visible=false
	if not b then
		Cast.ferryman(nil)
		Movement.running=false
		Camera.rest,Camera.talk,Cast.rest,Cast.weary,Cast.speaking=0,0,0,0,false
		Cast.offer,Cast.take=0,0
		if touch then
			for _,btn in touch:GetChildren() do if btn:IsA("TextButton") then btn.Visible=true end end
		end
		return
	end
	Cast.speaking=b.speaker=="ORREN"
	voice.Text,caption.Text=b.speaker or "",b.line or ""
	local at=point(b.point.x,b.point.z)
	marker.Position=P(at.X,at.Y)
	map.Visible=not b.line
    regionAt=0
	title.Visible=not b.line
	objective.Visible=stage=="Rest" or not b.line
end

function Way.step(dt,root)
	if not Way.active or not root then return end
	local b=Road.beats[Way.stage]
	local t=os.clock()-began
	local pos=root.Position
	local near=Road.canReach(b,pos.X,pos.Z)
	local sitting=Way.stage=="Rest"
	local k=1-math.exp(-dt*5.1)
	local offer=Way.stage=="HandOver"
	Cast.offer+=((if offer and t>.23 then 1 else 0)-Cast.offer)*k
	Cast.take+=((if offer and t>.35 then 1 else 0)-Cast.take)*k
	Cast.rest+=((if sitting and t>.18 then 1 else 0)-Cast.rest)*k
	Cast.weary+=((if Way.stage=="Camp" then 1 else 0)-Cast.weary)*k
	Camera.rest+=((if sitting then 1 else 0)-Camera.rest)*k
	Camera.talk+=((if b.line and not sitting then 1 else 0)-Camera.talk)*k
	if os.clock()>regionAt and not b.line then
        regionAt=os.clock()+.2
        local name="T H E   R I V E N   F O R D"
        for _,p in Road.regions do
            if (pos.X-p.x)^2+(pos.Z-p.z)^2<23^2 then name=string.upper(p.name) end
        end
        for _,p in Road.seals do
            if (pos.X-p.x)^2+(pos.Z-p.z)^2<15^2 then name=string.upper(p.name).."    /    SEALED" end
        end
        title.Text=name
    end
    local compact=panel.AbsoluteSize.X<820 or panel.AbsoluteSize.Y<475
	map.Position=if compact then U(1,-65,0,124) else U(1,-101,0,105)
	map.Size=P(148,148)
	local scale=map:FindFirstChildOfClass("UIScale")
	if not scale then
		scale=Instance.new("UIScale")
		scale.Parent=map
	end
	scale.Scale=if compact then .68 else 1
	local at=point(pos.X,pos.Z)
	you.Position=P(at.X,at.Y)
	you.Rotation=-math.deg(Camera.yaw())
	marker.BackgroundTransparency=.17+.16*math.sin(t*3.7)
	objective.Text=b.label
	objective.TextSize=if compact then 19 else 23
	caption.TextSize=if compact then 21 else 27
	if sitting and t>6 then
		voice.Text,caption.Text="",""
	elseif Way.stage=="Camp" and t<5 and not near then
		voice.Text,caption.Text="CRONE","Just a moment. Let me sit."
	elseif not b.line then
		voice.Text,caption.Text="",""
	end
	button.Visible=near and t>=(b.delay or .15)
	local prefix=if Input.PreferredInput==Enum.PreferredInput.Touch then "" elseif Input.PreferredInput==Enum.PreferredInput.Gamepad then "[A]   " else "[E]   "
	button.Text=prefix..b.action
	veil.BackgroundTransparency=math.clamp((os.clock()-opened-.09)*1.77,0,1)
end
return Way
