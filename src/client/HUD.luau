--!strict
-- Grey-box HUD: health with a trailing damage chunk, centred posture bars
-- (fill from the middle out), flask count, pop-up callouts, prompts, the
-- end-of-fight retry panel, lock-on marker and the shake setting readout.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local HUD = {}
HUD.__index = HUD

local FONT = Enum.Font.GothamBold
local HEALTH = Color3.fromRGB(170, 30, 30)
local POSTURE = Color3.fromRGB(235, 175, 60)
local POSTURE_HOT = Color3.fromRGB(255, 90, 40)

local function new(className: string, props: { [string]: any }, children: { any }?): any
	local inst = Instance.new(className)
	for k, v in props do
		(inst :: any)[k] = v
	end
	if children then
		for _, child in children do
			child.Parent = inst
		end
	end
	return inst
end

-- A numeric attribute, or the fallback while it has not replicated yet.
local function attr(inst: Instance, name: string, fallback: number): number
	local value = inst:GetAttribute(name)
	return if typeof(value) == "number" then value else fallback
end

local function corner(r: number): UICorner
	return new("UICorner", { CornerRadius = UDim.new(0, r) })
end

type Bar = { fill: Frame, trail: Frame?, shown: number, trailValue: number, centred: boolean }

local function bar(parent: Instance, size: UDim2, pos: UDim2, anchor: Vector2, color: Color3, centred: boolean, trail: boolean): Bar
	local bg = new("Frame", {
		Size = size,
		Position = pos,
		AnchorPoint = anchor,
		BackgroundColor3 = Color3.fromRGB(15, 13, 12),
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
		Parent = parent,
	}, { corner(2), new("UIStroke", { Color = Color3.fromRGB(90, 80, 70), Thickness = 1, Transparency = 0.3 }) })
	local trailFrame = if trail
		then new("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.fromRGB(230, 220, 200),
			BorderSizePixel = 0,
			Parent = bg,
		})
		else nil
	local fill = new("Frame", {
		Size = UDim2.fromScale(if centred then 0 else 1, 1),
		Position = UDim2.fromScale(if centred then 0.5 else 0, 0),
		AnchorPoint = Vector2.new(if centred then 0.5 else 0, 0),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		Parent = bg,
	})
	local metal=Instance.new("UIGradient")
	metal.Rotation=90
	metal.Color=ColorSequence.new({ColorSequenceKeypoint.new(0,Color3.new(1,1,.88)),
		ColorSequenceKeypoint.new(.48,Color3.new(.91,.82,.79)),ColorSequenceKeypoint.new(1,Color3.new(.51,.43,.39))})
	metal.Parent=fill
	for _,endX in {0,1} do
		new("Frame",{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(endX,.5),Rotation=45,Size=UDim2.fromOffset(5,5),
			BackgroundColor3=Color3.fromRGB(196,150,96),BorderSizePixel=0,Parent=bg})
	end
	return { fill = fill, trail = trailFrame, shown = if centred then 0 else 1, trailValue = 1, centred = centred }
end

local function setBar(b: Bar, frac: number, dt: number)
	frac = math.clamp(frac, 0, 1)
	b.shown += (frac - b.shown) * (1 - math.exp(-18 * dt))
	b.fill.Size = UDim2.fromScale(b.shown, 1)
	if b.trail then
		if frac < b.trailValue then
			b.trailValue = math.max(frac, b.trailValue - dt * 0.35)
		else
			b.trailValue = frac
		end
		b.trail.Size = UDim2.fromScale(b.trailValue, 1)
	end
end

function HUD.new()
	local gui = new("ScreenGui", {
		Name = "DuelHUD",
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	})
	local flash = new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 0,
		Parent = gui,
	})

	local stats = new("Frame",{
		Name="FighterStats",BackgroundTransparency=1,Size=UDim2.fromScale(1,1),Parent=gui,
	})
	local scaler = new("UIScale",{Scale=1,Parent=stats})
	local function layout()
		local sz=gui.AbsoluteSize
		local scale=math.clamp(math.min(sz.X/925,sz.Y/525),.5,1.15)
		scaler.Scale=scale
		stats.Size=UDim2.fromScale(1/scale,1/scale)
	end
	layout()
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	-- Enemy (top centre)
	local enemyName = new("TextLabel", {
		Size = UDim2.fromOffset(500, 22),
		Position = UDim2.new(0.5, 0, 0, 28),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundTransparency = 1,
		Font = FONT,
		TextSize = 18,
		TextColor3 = Color3.fromRGB(225, 215, 200),
		TextStrokeTransparency = 0.6,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
		Parent = stats,
	})
	local enemyHealth = bar(stats, UDim2.fromOffset(500, 9), UDim2.new(0.5, 0, 0, 52), Vector2.new(0.5, 0), HEALTH, false, true)
	local enemyPosture =
		bar(stats, UDim2.fromOffset(360, 7), UDim2.new(0.5, 0, 0, 68), Vector2.new(0.5, 0), POSTURE, true, false)

	-- Player (bottom left health, bottom centre posture)
	local playerHealth = bar(stats, UDim2.fromOffset(300, 12), UDim2.new(0, 36, 1, -70), Vector2.new(0, 0), HEALTH, false, true)
	local playerPosture =
		bar(stats, UDim2.fromOffset(300, 8), UDim2.new(0.5, 0, 1, -45), Vector2.new(0.5, 0), POSTURE, true, false)
	local heals = new("TextLabel", {
		Size = UDim2.fromOffset(300, 20),
		Position = UDim2.new(0, 36, 1, -50),
		BackgroundTransparency = 1,
		Font = FONT,
		TextSize = 15,
		TextColor3 = Color3.fromRGB(210, 200, 185),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextStrokeTransparency = 0.6,
		Text = "",
		Parent = stats,
	})

	local popup = new("TextLabel", {
		Size = UDim2.fromOffset(600, 50),
		Position = UDim2.fromScale(0.5, 0.215),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		Font = Enum.Font.Antique,
		TextSize = 40,
		TextColor3 = Color3.new(1, 1, 1),
		TextStrokeTransparency = 0.4,
		TextTransparency = 1,
		TextStrokeColor3 = Color3.new(0, 0, 0),
		Text = "",
		Parent = gui,
	})
	local prompt = new("TextLabel", {
		Size = UDim2.fromOffset(600, 30),
		Position = UDim2.new(0.5, 0, 1, -160),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		Font = FONT,
		TextSize = 22,
		TextColor3 = Color3.fromRGB(255, 220, 150),
		TextStrokeTransparency = 0.3,
		Text = "",
		Parent = stats,
	})
	local hint = new("TextLabel", {
		Size = UDim2.fromOffset(360, 110),
		Position = UDim2.new(1, -24, 1, -24),
		AnchorPoint = Vector2.new(1, 1),
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		TextSize = 13,
		TextColor3 = Color3.fromRGB(231, 219, 201),
		TextStrokeTransparency=.38,
		TextTransparency = 0.12,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextYAlignment = Enum.TextYAlignment.Bottom,
		Text = "LMB light (x3) · hold LMB heavy · RMB tap deflect · hold RMB block\nShift dodge · Middle click / Q lock · F critical · R heal (flask)\nT camera shake",
		Parent = stats,
	})

	local endPanel = new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.45,
		Visible = false,
		ZIndex = 10,
		Parent = gui,
	})
	local endText = new("TextLabel", {
		Size = UDim2.fromOffset(800, 90),
		Position = UDim2.fromScale(0.5, 0.42),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		Font = Enum.Font.Garamond,
		TextSize = 60,
		TextColor3 = Color3.fromRGB(180, 30, 25),
		ZIndex = 11,
		Text = "",
		Parent = endPanel,
	})
	local retry = new("TextButton", {
		Size = UDim2.fromOffset(296, 46),
		Position = UDim2.fromScale(0.5, 0.64),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Color3.fromRGB(35, 30, 28),
		Font = Enum.Font.Garamond,
		TextSize = 25,
		TextColor3 = Color3.fromRGB(235, 225, 210),
		Text = "Retry  [Enter]",
		ZIndex = 11,
		Parent = endPanel,
	}, { corner(4), new("UIStroke", { ApplyStrokeMode=Enum.ApplyStrokeMode.Border, Color = Color3.fromRGB(150, 120, 80), Thickness = 1 }) })

	local finale=new("Frame",{
        Name="Epilogue", Size=UDim2.fromScale(1,1), BackgroundTransparency=1, Visible=false, ZIndex=11, Parent=endPanel,
    })
    local function caption(text: string,y: number,height: number,limit: number,color:Color3)
        local label=new("TextLabel",{Size=UDim2.fromScale(.92,height), Position=UDim2.fromScale(.5,y), AnchorPoint=Vector2.new(.5,.5),
            BackgroundTransparency=1,TextScaled=true,Font=Enum.Font.Garamond,TextColor3=color,Text=text,Parent=finale})
        new("UITextSizeConstraint",{MaxTextSize=limit,Parent=label})
    end
    caption("P A R T   I      /      C O M P L E T E",.17,.045,21,Color3.fromRGB(217,174,108))
    caption("Part II is in development.",.44,.072,33,Color3.fromRGB(253,237,202))
    caption("Until then, the ford is yours to explore.",.515,.055,24,Color3.fromRGB(219,204,180))
    local function option(name:string,x:number)
        local b=new("TextButton",{Name=name,Size=UDim2.fromScale(.36,.123),Position=UDim2.fromScale(x,.825),AnchorPoint=Vector2.new(.5,.5),
            TextScaled=true,Font=Enum.Font.Garamond,BackgroundTransparency=1,TextColor3=Color3.fromRGB(239,204,158),Text=name,Parent=finale})
        new("UITextSizeConstraint",{MaxTextSize=26,Parent=b})
        return b
    end
    local members=option("Support the game",.695)
    local roam=option("Explore the ford",.305)
    local marker = new("BillboardGui", {
		Name = "LockMarker",
		Size = UDim2.fromOffset(10, 10),
		AlwaysOnTop = true,
		StudsOffsetWorldSpace=Vector3.new(0,1.65,0),
		Enabled = false,
		Parent = gui,
	}, {
		new("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.fromRGB(255,229,174),
			BackgroundTransparency = 0.1,
		}, { corner(7), new("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 1.5 }) }),
	})

	local labels: {GuiObject} = {popup,endText,retry}
	for _,label in labels do
		local scale=Instance.new("UIScale")
		local function resize()
            scale.Scale=if label==retry and game:GetService("UserInputService").TouchEnabled then math.max(.98,scaler.Scale) else scaler.Scale
        end
        resize()
        scale.Parent=label
		scaler:GetPropertyChangedSignal("Scale"):Connect(resize)
	end
	local self = setmetatable({
		gui = gui,
		stats = stats,
		flash = flash,
		enemyName = enemyName,
		enemyHealth = enemyHealth,
		enemyPosture = enemyPosture,
		playerHealth = playerHealth,
		playerPosture = playerPosture,
		heals = heals,
		popupLabel = popup,
		promptLabel = prompt,
		hint = hint,
		endPanel = endPanel,
        members=members,roam=roam,finale=finale,
		endText = endText,
		retry = retry,
		marker = marker,
		shakeText = "100%",
		hintShown = nil :: string?,
		healsShown = -1,
		enemyShown = nil :: Model?,
	}, HUD)
	return self
end

function HUD.update(self: any, dt: number, character: Model?, enemy: Model?)
	if character then
		setBar(self.playerHealth, attr(character, "Health", 100) / attr(character, "MaxHealth", 100), dt)
		local p = attr(character, "Posture", 0) / attr(character, "MaxPosture", 100)
		setBar(self.playerPosture, p, dt)
		self.playerPosture.fill.Parent.Visible = self.playerPosture.shown>.003
		self.playerPosture.fill.BackgroundColor3 = if p > 0.75 then POSTURE_HOT else POSTURE
		local flasks = attr(character, "Heals", 0)
		if flasks ~= self.healsShown then
			self.healsShown = flasks
			self.heals.Text = ("Flask  %s"):format(string.rep("● ", flasks))
		end
	end
	if enemy then
		if enemy ~= self.enemyShown then
			self.enemyShown = enemy
			local name = enemy:GetAttribute("DisplayName")
			self.enemyName.Text = if typeof(name) == "string" then name else ""
		end
		setBar(self.enemyHealth, attr(enemy, "Health", 1) / attr(enemy, "MaxHealth", 1), dt)
		local p = attr(enemy, "Posture", 0) / attr(enemy, "MaxPosture", 1)
		setBar(self.enemyPosture, p, dt)
		self.enemyPosture.fill.BackgroundColor3 = if p > 0.75 then POSTURE_HOT else POSTURE
	elseif self.enemyShown then
		self.enemyShown = nil
		self.enemyName.Text = ""
	end
	-- Text is rebuilt only when what it shows changes.
	local input=UserInputService.PreferredInput
	if self.shakeText ~= self.hintShown or input~=self.lastInput then
		self.lastInput,self.hintShown=input,self.shakeText
		self.hint.Visible=input~=Enum.PreferredInput.Touch
		self.hint.Text=if input==Enum.PreferredInput.Gamepad then
			"LS move   ·   L3 run   ·   B evade   ·   R3 focus\nRB strike   ·   RT heavy   ·   LB deflect / guard\nY critical / rage   ·   X flask   ·   A retry"
			else ("WASD move   ·   Shift run   ·   Space evade   ·   Q / MMB focus\nLMB strike   ·   E / hold LMB heavy   ·   RMB deflect / guard\nF critical / rage   ·   R flask   ·   T shake %s"):format(self.shakeText)
	end
end

function HUD.popup(self: any, text: string, color: Color3, size: number?)
	local label = self.popupLabel :: TextLabel
	label.Text = text
	label.TextColor3 = color
	label.TextSize = size or 40
	label.TextTransparency = 0
	label.TextStrokeTransparency = 0.4
	label.Size = UDim2.fromOffset(700, 60)
	TweenService:Create(label, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()
end

function HUD.prompt(self: any, text: string?)
	self.promptLabel.Text = text or ""
end

function HUD.showEnd(self: any, text: string?, color: Color3?, chapter:boolean?)
    self.finale.Visible=chapter==true
    self.endText.Position=UDim2.fromScale(.5,if chapter then .293 else .42)
    self.retry.Position=UDim2.fromScale(.5,if chapter then .66 else .64)
    self.endPanel.BackgroundTransparency=if chapter then .23 else .45
	self.endPanel.Visible = text ~= nil
	if text then
		self.endText.Text = text
		self.endText.TextColor3 = color or Color3.fromRGB(180, 30, 25)
	end
end

function HUD.setLock(self: any, part: BasePart?)
	self.marker.Adornee = part
	self.marker.Enabled = part ~= nil
end

return HUD
