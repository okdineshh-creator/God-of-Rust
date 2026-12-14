--!strict
-- Title → lesson → fire → stand → gate. Gameplay binds only on exit.
local RunService = game:GetService("RunService")
local Input = game:GetService("UserInputService")
local Gui = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Storage = game:GetService("ReplicatedStorage")
local Rig = require(Storage:WaitForChild("Shared"):WaitForChild("Rig"))
local makeForge = require(script.Parent:WaitForChild("Forge"))
local Score = require(script.Parent:WaitForChild("Score"))
local Cast = require(script.Parent:WaitForChild("Cast"))
local stamp=require(script.Parent:WaitForChild("FoundryMark"))
local Support=require(script.Parent:WaitForChild("Support"))
local UIStyle = require(script.Parent:WaitForChild("UIStyle"))
local Opening = {}
local v, rgb, ud = Vector3.new, Color3.fromRGB, UDim2.new
local ivory, amber, dark = rgb(241,231,208), rgb(234,164,96), rgb(9,10,12)

local function box(parent: Instance, name: string, pos: UDim2, size: UDim2, color: Color3): Frame
	local f = Instance.new("Frame")
	f.Name, f.BackgroundColor3, f.BorderSizePixel = name, color, 0
	f.Position, f.Size, f.Parent = pos, size, parent
	return f
end
local function lettering(parent: Instance, str: string, size: number, y: number, color: Color3): TextLabel
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency, t.Text, t.TextColor3 = 1, str, color
	t.Font, t.TextSize, t.TextXAlignment = Enum.Font.Garamond, size, Enum.TextXAlignment.Left
	t.Size, t.Position, t.Parent = ud(1,0,0,size+8), ud(0,0,0,y), parent
	return t
end
local function button(parent: Instance, str: string, y: number): TextButton
	local b = Instance.new("TextButton")
	b.Name, b.Text, b.Font, b.TextSize = str, str, Enum.Font.Garamond, 30
	b.BackgroundColor3, b.TextColor3, b.BackgroundTransparency = dark, ivory, 1
	b.BorderSizePixel, b.TextXAlignment = 0, Enum.TextXAlignment.Left
	b.Position, b.Size, b.Parent = ud(0,0,0,y), ud(1,0,0,56), parent
	b.MouseEnter:Connect(function() b.TextColor3 = amber end)
	b.MouseLeave:Connect(function() b.TextColor3 = ivory end)
	return b
end
local function ease(t: number): number
	t = math.clamp(t,0,1)
	return t*t*(3-2*t)
end
function Opening.run(player: Player)
	local pg = player:WaitForChild("PlayerGui")
	local scene = makeForge()
	local beyond = v(0,0,-200)
	scene:PivotTo(scene:GetPivot()+beyond)
	local portrait: any = nil
	local baseExposure=Lighting.ExposureCompensation
	Lighting.ExposureCompensation=-.96
	local sparks=Instance.new("Part")
	sparks.Size,sparks.CFrame=v(6,.12,2.5),CFrame.new(.7,2.6,-232.3)
	sparks.Anchored,sparks.Transparency,sparks.CanCollide,sparks.CanQuery=true,1,false,false
	sparks.Parent=scene
	local ember=Instance.new("ParticleEmitter")
	ember.Texture="rbxasset://textures/particles/sparkles_main.dds"
	ember.Color=ColorSequence.new(rgb(255,199,102),rgb(235,61,8))
	ember.LightEmission,ember.LightInfluence,ember.Rate=1,0,61
	ember.Size=NumberSequence.new(.048,.008)
	ember.Lifetime,ember.Speed,ember.SpreadAngle=NumberRange.new(1.3,3.5),NumberRange.new(.66,1.8),Vector2.new(24,24)
	ember.Acceleration,ember.Drag,ember.Parent=v(.39,.9,0),.5,sparks
	local function portraitKey(pos: Vector3, tint: Color3, power: number)
		local a=Instance.new("Attachment")
		a.Position,a.Parent=pos,sparks
		local l=Instance.new("PointLight")
		l.Color,l.Range,l.Brightness,l.Parent=tint,4,power,a
	end
	portraitKey(v(-1.15,1.98,1.28),rgb(255,128,54),2.45)
	portraitKey(v(1.37,2.44,.04),rgb(130,191,228),2.08)
	player:SetAttribute("GOR_ActionCamera",true)
	player:SetAttribute("GOR_Film",true)
	Score.set("Forge")
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.DisplayOrder, gui.ResetOnSpawn = "GodOfRust", 20, false
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	gui.Parent = pg
	local shade = box(gui,"Shade",ud(),ud(1,0,1,0),dark)
	local grad = Instance.new("UIGradient")
	grad.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0,.02),NumberSequenceKeypoint.new(.28,.17),NumberSequenceKeypoint.new(.69,1),NumberSequenceKeypoint.new(1,.6)})
	grad.Parent = shade
	local menu = box(shade,"Menu",ud(.266,0,.5,0),ud(0,500,0,575),dark)
	menu.BackgroundTransparency, menu.AnchorPoint = 1, Vector2.new(.5,.5)
	local scale = Instance.new("UIScale")
	scale.Parent = menu
	local god=lettering(menu,"G  O  D     O  F",47,0,ivory)
    god.TextXAlignment=Enum.TextXAlignment.Center
    for _,x in {30,402} do
        local rule=box(menu,"Hairline",ud(0,x,0,29),ud(0,68,0,1),rgb(174,133,89))
        rule.BackgroundTransparency=.2
    end
    stamp(menu)
    local chapter=lettering(menu,"I     ·     T H E    L O W    G A T E",17,231,rgb(211,158,107))
    chapter.FontFace,chapter.TextXAlignment=UIStyle.label(),Enum.TextXAlignment.Center
    local main = box(menu,"Home",ud(0,0,0,301),ud(1,0,0,280),dark)
    local prefs = box(menu,"Settings",main.Position,main.Size,dark)
	main.BackgroundTransparency, prefs.BackgroundTransparency, prefs.Visible = 1,1,false
	local start = button(main,"Begin Game",0)
	start.TextColor3,start.TextSize = amber,36
	local mark=box(start,"HotIron",ud(.5,-159,1,-4),ud(0,318,0,1),amber)
    local glint=Instance.new("UIGradient")
    glint.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(.5,0),NumberSequenceKeypoint.new(1,1)})
    glint.Parent=mark
    local settings = button(main,"Settings",60)
	local skills = button(main,"Combat guide",120)
	local members = button(main,"Support the game",180)
    for _,b in {start,settings,skills,members} do b.TextXAlignment=Enum.TextXAlignment.Center end
    members.TextSize=24
    members.TextColor3=rgb(192,173,147)
	local book=box(menu,"Guide",main.Position,main.Size,dark)
	book.BackgroundTransparency,book.Visible=1,false
	local heading=lettering(book,"",27,0,amber)
	local page=lettering(book,"",18,39,ivory)
	page.Size,page.TextWrapped,page.TextYAlignment=ud(1,0,0,155),true,Enum.TextYAlignment.Top
	page.LineHeight=1.13
	local close=button(book,"Return",197)
	local graphics = button(prefs,"Graphics     ·     High",0)
	local cut = button(prefs,"Cutscenes     ·     On",60)
	local cameraMode = button(prefs,"Camera     ·     Action",120)
	local back = button(prefs,"Back",180)
	local note = lettering(prefs,"Hold to skip the forge memory.",18,240,amber)
	note.FontFace = UIStyle.label()
	local loading = lettering(main,"Preparing the fighters…",18,248,amber)
	loading.FontFace,loading.TextXAlignment = UIStyle.label(),Enum.TextXAlignment.Center
	local film = box(gui,"Film",ud(),ud(1,0,1,0),dark)
	film.Visible, film.BackgroundTransparency = false,1
	box(film,"Top",ud(),ud(1,0,.082,0),dark)
	box(film,"Bottom",ud(0,0,.918,0),ud(1,0,.082,0),dark)
	local captions = box(film,"Captions",ud(.5,0,.835,0),ud(0,920,0,94),dark)
	captions.BackgroundTransparency, captions.AnchorPoint = 1,Vector2.new(.5,.5)
	local subscale = Instance.new("UIScale")
	subscale.Parent = captions
	local who = lettering(captions,"",17,0,amber)
	who.FontFace = UIStyle.label(Enum.FontWeight.Medium)
	local line = lettering(captions,"",34,27,ivory)
	for _,label in {who,line} do
		label.TextXAlignment, label.TextStrokeTransparency = Enum.TextXAlignment.Center,.3
	end
	local hold = button(film,"Hold to skip",0)
	hold.Size, hold.TextSize, hold.TextXAlignment = ud(0,188,0,46),21,Enum.TextXAlignment.Center
	hold.BackgroundTransparency = .23
	local bar = box(hold,"Progress",ud(0,0,1,-3),ud(0,0,0,3),amber)
	local fade = box(gui,"Fade",ud(),ud(1,0,1,0),dark)
	fade.ZIndex = 10
	local depth = Instance.new("DepthOfFieldEffect")
	depth.Name, depth.InFocusRadius, depth.FarIntensity, depth.NearIntensity = "Memory", 3,.38,.12
	depth.Parent = Lighting
	local function resize()
		local sz = shade.AbsoluteSize
		scale.Scale = math.clamp(math.min(sz.X/1120,sz.Y/705),.42,1.8)
		subscale.Scale = math.clamp(math.min(sz.X/960,sz.Y/620),.34,1.35)
	end
	resize()
	shade:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
	local state, time, elapsed, held = "Title",0,0,0
	local high, story, pressing, ready = true,true,false,false
	local pose: Rig.Rig? = nil
	local ctx = Instance.new("InputContext")
	ctx.Name, ctx.Priority, ctx.Sink, ctx.Enabled = "OpeningHold",10000,true,false
	local action = Instance.new("InputAction")
	action.Name, action.Type, action.Parent = "Hold", Enum.InputActionType.Bool, ctx
	for _,key in {Enum.KeyCode.E, Enum.KeyCode.ButtonX} do
		local bind = Instance.new("InputBinding")
		bind.KeyCode, bind.Parent = key, action
	end
	local touch = Instance.new("InputBinding")
	touch.UIButton, touch.Parent = hold, action
	ctx.Parent = Storage
	action.Pressed:Connect(function() pressing = true end)
	action.Released:Connect(function() pressing = false end)
	local blur = Input.WindowFocusReleased:Connect(function() pressing = false end)
	local function prompt()
		local key = if Input.PreferredInput == Enum.PreferredInput.Gamepad then " X" elseif Input.PreferredInput == Enum.PreferredInput.Touch then "" else " E"
		hold.Text = "Hold"..key..(if state == "Stand" then " to stand" else " to skip")
	end
	local changed = Input:GetPropertyChangedSignal("PreferredInput"):Connect(prompt)
	local function shot(nextState: string)
		state, elapsed = nextState, 0
		if portrait then
			portrait.model:Destroy()
			portrait=nil
		end
		if sparks.Parent then sparks:Destroy() end
		Lighting.ExposureCompensation=baseExposure
		Cast.stand=if state=="Stand" then 1 else 0
		Score.cue(state)
		if state == "Stand" or state == "Exit" then
			held, pressing = 0,false
		end
		shade.Visible, film.Visible = false,true
		Gui.SelectedObject = nil
		ctx.Enabled = state ~= "Exit"
		hold.Visible = ctx.Enabled
		hold.AnchorPoint = if state == "Stand" then Vector2.new(.5,.5) else Vector2.new(1,0)
		hold.Position = if state == "Stand" then ud(.5,0,.76,0) else ud(.98,0,.1,0)
		prompt()
		if state == "Lesson" then
			who.Text, line.Text = "OLD TEODOR", "Tell me, boy. What brings an iron gate down?"
		elseif state == "Fire" then
			who.Text, line.Text = "CRONE", "By dawn, the forge was gone."
		elseif state == "Stand" then
			who.Text, line.Text = "",""
			local c = player.Character
			if c then
				local r = Rig.new(c)
				r:To({Waist={-30,0,0},LeftElbow={88,-18,0},RightShoulder={23,0,12}},.01)
				r:Step(1)
				pose = r
			end
		elseif state == "Exit" then
			who.Text, line.Text = "",""
		end
	end
	local function choose(b: TextButton)
		if Support.isOpen() or state ~= "Title" or not b.Parent or not (b.Parent :: Frame).Visible then return end
		if b == start and Cast.error=="download" then
            task.spawn(Cast.load)
        elseif b == start and ready then
			player:SetAttribute("GOR_Story",story)
			shot(if story then "Lesson" else "Stand")
		elseif b==members then
            Support.open(function()
                if Input.PreferredInput==Enum.PreferredInput.Gamepad then Gui.SelectedObject=members end
            end)
        elseif b == settings or b == back then
			main.Visible, prefs.Visible = b == back, b == settings
			if Input.PreferredInput == Enum.PreferredInput.Gamepad then Gui.SelectedObject = if main.Visible then start else graphics end
		elseif b == graphics then
			high = not high
			player:SetAttribute("GOR_Film",high)
			graphics.Text = if high then "Graphics     ·     High" else "Graphics     ·     Balanced"
			local bloom = Lighting:FindFirstChild("DuelBloom")
			if bloom and bloom:IsA("BloomEffect") then bloom.Enabled = high end
		elseif b == cameraMode then
			local actionMode=player:GetAttribute("GOR_ActionCamera")~=true
			player:SetAttribute("GOR_ActionCamera",actionMode)
			cameraMode.Text=if actionMode then "Camera     ·     Action" else "Camera     ·     Steady"
		elseif b == cut then
			story = not story
			cut.Text = if story then "Cutscenes     ·     On" else "Cutscenes     ·     Off"
			note.Text = if story then "Hold to skip the forge memory." else "Begin in the cave. Approach Grell to meet him."
		elseif b == skills then
			main.Visible,book.Visible=false,true
			heading.Text=b.Text
			if Input.PreferredInput==Enum.PreferredInput.Gamepad then
				page.Text="R3    Focus on your opponent\nRB    Strike      RT    Heavy strike\nLB    Tap at contact to deflect, hold to guard\nB      Evade red attacks      X    Heal\nY      Critical strike on a broken stance"
			elseif Input.PreferredInput==Enum.PreferredInput.Touch then
				page.Text="Lock to face your opponent. Tap ATK to strike or hold for a heavy blow.\nTap Guard just before contact to deflect. Dodge red attacks. Use Crit when their stance breaks."
			else
				page.Text="Q    Focus      WASD    Move      Shift    Run\nLMB    Strike      E    Heavy / Talk      R    Heal\nRMB    Tap at contact to deflect or hold to guard\nSpace    Evade red attacks\nF    Critical strike on a broken stance"
			end
			if Input.PreferredInput==Enum.PreferredInput.Gamepad then Gui.SelectedObject=close end
		elseif b==close then
			main.Visible,book.Visible=true,false
			if Input.PreferredInput==Enum.PreferredInput.Gamepad then Gui.SelectedObject=start end
		end
	end
	local buttons = {start,settings,skills,members,close,graphics,cut,cameraMode,back}
	for _,b in buttons do b.Activated:Connect(function() choose(b) end) end
	if Input.PreferredInput == Enum.PreferredInput.Gamepad then Gui.SelectedObject = start end
	local keyNav=Input.InputBegan:Connect(function(input,processed)
        if processed or Support.isOpen() or state~="Title" then return end
        if input.KeyCode==Enum.KeyCode.Return and main.Visible and not Gui.SelectedObject then choose(start)
        elseif input.KeyCode==Enum.KeyCode.Backspace then
            if prefs.Visible then choose(back) elseif book.Visible then choose(close) end
        end
    end)
    if RunService:IsStudio() then
		local hook = Instance.new("BindableFunction")
		hook.Name = "OpeningDebug"
		hook.OnInvoke = function(op: string)
			for _,b in buttons do if b.Name == op then choose(b) end end
			if op == "Hold" then pressing = true elseif op == "Release" then pressing = false end
			return {state=state,ready=ready,high=high,story=story,held=held,skills=skills.Text,elapsed=elapsed}
		end
		hook.Parent = gui
	end
	local function frame(eye: Vector3, target: Vector3, fov: number)
		if state=="Title" or state=="Lesson" or state=="Fire" then
			eye+=beyond
			target+=beyond
		end
		local camera = workspace.CurrentCamera
		camera.CameraType, camera.FieldOfView = Enum.CameraType.Scriptable, fov
		camera.CFrame, camera.Focus = CFrame.lookAt(eye,target),CFrame.new(target)
		depth.FocusDistance = (eye-target).Magnitude
	end
	local tags = game:GetService("CollectionService")
	local pollAt = 0
	local finished = Instance.new("BindableEvent")
	RunService:BindToRenderStep("GOR_Opening",Enum.RenderPriority.Camera.Value+2,function(dt)
		time += dt
		elapsed += dt
		local t = elapsed
		local aspect = shade.AbsoluteSize.X / math.max(1,shade.AbsoluteSize.Y)
		depth.Enabled = high and (state == "Title" or state == "Lesson" or state == "Fire")
		if state == "Title" then
			if not ready and time >= pollAt then
				pollAt = time + .2
				local c = player.Character
				local boss=tags:GetTagged("GOR_Boss")[1]
                ready = Cast.ready and c~=nil and c:GetAttribute("Dressed")==true and Cast.visible(c)~=nil and boss~=nil and Cast.visible(boss)~=nil
				loading.Visible = not ready
				start.Text=if Cast.error=="download" then "Retry download" else "Begin Game"
                start.TextTransparency=if ready or Cast.error=="download" then 0 else .45
                loading.Text=if Cast.error=="unavailable" then "Fighters unavailable. Please rejoin later."
                    elseif Cast.error then "Couldn’t load the fighters. Try again."
                    elseif time>12 then "Waiting for the fighters…" else "Preparing the fighters…"
			end
			local pan = math.sin(time*.17)
			mark.BackgroundTransparency=.23+.16*math.sin(time*2.2)
			if Cast.ready and not portrait then portrait=Cast.portrait(scene) end
			if portrait then
				Cast.frame(portrait,dt,time)
				local offset=math.clamp(aspect*.494,.5,1.78)
				frame(v(1.37+pan*.23,4.27+.06*pan,-27.72-.14*pan),v(.92-offset,4.11,-31.5),if aspect<1 then 45 else 28)
				depth.InFocusRadius,depth.FarIntensity=.64,.94
			else
				frame(v(3.5+pan*.55,5.4+pan*.16,-27),v(.7-math.clamp(aspect*1.6,1,4.7),3.52,-36),39)
			end
			fade.BackgroundTransparency = ease(time/.85)
		elseif state == "Lesson" then
			depth.InFocusRadius,depth.FarIntensity=3,.38
			local a = ease(t/10.8)
			if t<3.9 then
				frame(v(-3+a*4.1,5.1-.66*a,-31-a),v(.72,3.93,-36),35)
			else
				local rack=ease((t-3.9)/6.9)
				frame(v(3.05-rack*.64,4.68+.33*rack,-32-.69*rack),v(.98,4.06-.25*rack,-36.12),29-4*rack)
				depth.InFocusRadius=1.25
			end
			if t>=10.8 then shot("Fire")
			elseif t>=6.5 then
				who.Text,line.Text="OLD TEODOR","A drop of rain. And time."
			elseif t>=3.9 then
				who.Text,line.Text="CRONE","A bigger hammer?"
			end
		elseif state == "Fire" then
			local a = ease(t/7.7)
			frame(v(-.9+1.65*a,3.9-.58*a,-37.35-.47*a),v(.1,2.4,-40.2),53)
			if t>=7.7 then shot("Stand")
			elseif t>=3.55 then who.Text,line.Text="CRONE","My left arm never healed. His words stayed with me." end
		elseif state == "Stand" then
			local a = ease(held)
			Cast.stand=1-a
			frame(v(-5.8,1.92+2*a,18.5),v(-.38,1.81+2.18*a,24),44)
			local r = pose
			if r then
				local k = 1-a
				r:SetLeg("Root",CFrame.new(0,-1.35*k,0))
				for _,side in {"Left","Right"} do
					r:SetLeg(side.."Hip",CFrame.Angles(1.18*k,0,0))
					r:SetLeg(side.."Knee",CFrame.Angles(-1.55*k,0,0))
				end
				r:Step(dt)
			end
		elseif state == "Exit" then
			fade.BackgroundTransparency = 1-ease(t/.32)
			if t>=.33 then
				RunService:UnbindFromRenderStep("GOR_Opening")
				finished:Fire()
			end
			return
		end
		if film.Visible then
			fade.BackgroundTransparency = ease(elapsed/.34)
			held = if pressing then math.min(1,held+dt/1.1) else math.max(0,held-dt*3)
			bar.Size = ud(held,0,0,3)
			if held >= 1 then
				if pose then
					pose:Reset()
					pose = nil
				end
				shot(if state=="Stand" then "Exit" else "Stand")
			end
		end
	end)
	finished.Event:Wait()
	finished:Destroy()
	blur:Disconnect()
    keyNav:Disconnect()
	changed:Disconnect()
	ctx:Destroy()
	depth:Destroy()
	scene:Destroy()
	film.Visible = false
	task.defer(function()
		local tween = game:GetService("TweenService"):Create(fade,TweenInfo.new(.52),{BackgroundTransparency=1})
		tween:Play()
		tween.Completed:Wait()
		gui:Destroy()
	end)
end
return Opening
