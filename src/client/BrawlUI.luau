--!strict
-- Our own UI for the scripted beats of a fight: the mash meter and the timed
-- ring of a brawl prompt, letterbox bars, the rage meter, the boss title card,
-- phase callouts and the phase pips beside the boss name. Everything is built
-- here from plain frames (no Roblox default UI, no image assets).

local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local UIStyle = require(script.Parent:WaitForChild("UIStyle"))

local BrawlUI = {}
BrawlUI.__index = BrawlUI

export type Action = "Attack" | "Guard" | "Dodge"

local BONE = UIStyle.Bone
local RUST = Color3.fromRGB(205, 95, 45)
local EMBER = UIStyle.Ember
local INK = UIStyle.Soot
local EDGE = UIStyle.Brass

local KEYS: { [Action]: string } = { Attack = "LMB", Guard = "RMB", Dodge = "SHIFT" }
local PAD: { [Action]: string } = { Attack="R1", Guard="L1", Dodge="B" }
local TOUCH: { [Action]: string } = { Attack = "ATK", Guard = "GUARD", Dodge = "DODGE" }

local RING_START = 146 -- px, the closing ring's size when a timed prompt opens
local RING_END = 68 -- px, its size at the moment to press
local LETTERBOX = 0.105 -- of the screen height, per bar

type Timed = { at: number, moment: number, perfect: number, pressed: boolean }

type Fields = {
	root: Frame,
	label: TextLabel,
	verdict: TextLabel,
	glyph: TextLabel,
	glyphScale: UIScale,
	glyphStroke: UIStroke,
	barBack: Frame,
	barFill: Frame,
	ring: Frame,
	ringStroke: UIStroke,
	top: Frame,
	bottom: Frame,
	rageBack: Frame,
	rageFill: Frame,
	rageStroke: UIStroke,
	rageLabel: TextLabel,
	ember: Frame,
	pips: Frame,
	card: CanvasGroup,
	cardName: TextLabel,
	cardTitle: TextLabel,
	calloutLabel: TextLabel,
	meter: number,
	shown: number,
	pulse: number,
	timed: Timed?,
	clock: number,
	pipCount: number,
	pipIndex: number,
	cardToken: number,
	calloutToken: number,
	letterboxed: boolean,
}

export type BrawlUI = typeof(setmetatable({} :: Fields, BrawlUI))

local function make(className: string, props: { [string]: any }, parent: Instance?): any
	local inst = Instance.new(className)
	for key, value in props do
		(inst :: any)[key] = value
	end
	inst.Parent = parent
	return inst
end

local function text(props: { [string]: any }, parent: Instance): TextLabel
	local label: TextLabel = make("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = UIStyle.label(Enum.FontWeight.Bold),
		TextColor3 = BONE,
		TextStrokeColor3 = Color3.new(0, 0, 0),
		TextStrokeTransparency = 0.5,
		Text = "",
	}, nil)
	for key, value in props do
		(label :: any)[key] = value
	end
	label.Parent = parent
	return label
end

function BrawlUI.new(gui: ScreenGui): BrawlUI
	-- Letterbox bars.
	local top: Frame = make("Frame", {
		Name = "LetterboxTop",
		Size = UDim2.fromScale(1, 0),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BorderSizePixel = 0,
		ZIndex = 5,
	}, gui)
	local bottom: Frame = make("Frame", {
		Name = "LetterboxBottom",
		Size = UDim2.fromScale(1, 0),
		Position = UDim2.fromScale(0, 1),
		AnchorPoint = Vector2.new(0, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BorderSizePixel = 0,
		ZIndex = 5,
	}, gui)

	-- Prompt: label, key glyph with the closing ring, mash bar.
	local root: Frame = make("Frame", {
		Name = "BrawlPrompt",
		Size = UDim2.fromOffset(440, 220),
		Position = UDim2.fromScale(0.5, 0.73),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 6,
	}, gui)
	local label = text({
		Size = UDim2.new(1, 0, 0, 36),
		FontFace = UIStyle.title(Enum.FontWeight.Bold),
		TextSize = 28,
		ZIndex = 6,
	}, root)
	local verdict = text({
		Size = UDim2.new(1, 0, 0, 20),
		Position = UDim2.fromOffset(0, 184),
		TextSize = 16,
		TextTransparency = 1,
		TextStrokeTransparency = 1,
		ZIndex = 6,
	}, root)
	local glyph = text({
		Size = UDim2.fromOffset(60, 60),
		Position = UDim2.new(0.5, 0, 0, 114),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 0.2,
		BackgroundColor3 = INK,
		TextSize = 16,
		ZIndex = 7,
	}, root)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, glyph)
	local glyphStroke: UIStroke = UIStyle.line(glyph, EDGE, 0)
	local glyphScale: UIScale = make("UIScale", { Scale = 1 }, glyph)
	local ring: Frame = make("Frame", {
		Name = "Ring",
		Size = UDim2.fromOffset(RING_START, RING_START),
		Position = UDim2.new(0.5, 0, 0, 114),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 6,
	}, root)
	make("UICorner", { CornerRadius = UDim.new(1, 0) }, ring)
	local ringStroke: UIStroke = make("UIStroke", { Color = BONE, Thickness = 2.5, Transparency = 0.15 }, ring)
	local barBack: Frame = make("Frame", {
		Name = "Mash",
		Size = UDim2.fromOffset(320, 10),
		Position = UDim2.new(0.5, 0, 0, 161),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = INK,
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 6,
	}, root)
	make("UICorner", { CornerRadius = UDim.new(0, 2) }, barBack)
	make("UIStroke", { Color = EDGE, Thickness = 1, Transparency = 0.3 }, barBack)
	local barFill: Frame = make("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = RUST,
		BorderSizePixel = 0,
		ZIndex = 6,
	}, barBack)

	-- Rage meter, above the player's health (HUD grid: margin 32, 8 px gaps).
	local stats = gui:WaitForChild("FighterStats")
	local statScale = stats:FindFirstChildOfClass("UIScale")
	local rageBack: Frame = make("Frame", {
		Name = "Rage",
		Size = UDim2.fromOffset(300, 6),
		Position = UDim2.new(0, UIStyle.Margin, 1, -88),
		BackgroundColor3 = INK,
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
		Visible = false,
	}, stats)
	make("UICorner", { CornerRadius = UDim.new(0, 2) }, rageBack)
	local rageStroke: UIStroke = UIStyle.line(rageBack, EDGE, 0.3, statScale)
	local rageFill: Frame = make("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = RUST,
		BorderSizePixel = 0,
	}, rageBack)
	-- The second wind: a small ember diamond at the end of a full meter.
	local ember: Frame = make("Frame", {
		Name = "SecondWind",
		Size = UDim2.fromOffset(8, 8),
		Position = UDim2.new(1, 12, 0.5, 0),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Rotation = 45,
		BackgroundColor3 = EMBER,
		BorderSizePixel = 0,
		Visible = false,
	}, rageBack)
	UIStyle.line(ember, Color3.fromRGB(255, 226, 170), 0.1, statScale)
	local rageLabel = text({
		Size = UDim2.fromOffset(160, 16),
		Position = UDim2.new(1, 8, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		TextSize = UIStyle.MinText,
		TextColor3 = EMBER,
		TextXAlignment = Enum.TextXAlignment.Left,
		Visible = false,
	}, rageBack)

	-- Phase pips, at the right end of the boss name row.
	local pips: Frame = make("Frame", {
		Name = "Phases",
		Size = UDim2.fromOffset(120, 12),
		Position = UDim2.new(0.5, 250, 0, 38),
		AnchorPoint = Vector2.new(1, 0.5),
		BackgroundTransparency = 1,
	}, stats)
	make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 8),
	}, pips)

	-- Boss title card.
	local card: CanvasGroup = make("CanvasGroup", {
		Name = "TitleCard",
		Size = UDim2.fromOffset(900, 130),
		Position = UDim2.fromScale(0.5, 0.26),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Visible = false,
		ZIndex = 6,
	}, gui)
	local cardName = text({
		Size = UDim2.new(1, 0, 0, 70),
		FontFace = UIStyle.title(Enum.FontWeight.Bold),
		TextSize = 60,
		TextStrokeTransparency = 0.35,
	}, card)
	make("Frame", {
		Size = UDim2.fromOffset(260, 1),
		Position = UDim2.new(0.5, 0, 0, 78),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = EDGE,
		BorderSizePixel = 0,
	}, card)
	local cardTitle = text({
		Size = UDim2.new(1, 0, 0, 24),
		Position = UDim2.fromOffset(0, 90),
		FontFace = UIStyle.label(),
		TextSize = 16,
		TextColor3 = Color3.fromRGB(200, 188, 170),
	}, card)

	-- Phase callout.
	local calloutLabel = text({
		Name = "Callout",
		Size = UDim2.fromOffset(1000, 80),
		Position = UDim2.fromScale(0.5, 0.3),
		AnchorPoint = Vector2.new(0.5, 0.5),
		FontFace = UIStyle.title(Enum.FontWeight.Bold),
		TextSize = 64,
		TextColor3 = RUST,
		TextTransparency = 1,
		TextStrokeTransparency = 1,
		ZIndex = 6,
	}, gui)

	local scales: {UIScale} = {}
	local scaled: {GuiObject} = {root,card,calloutLabel}
	for _,element in scaled do
		local scale=Instance.new("UIScale")
		scale.Parent=element
		table.insert(scales,scale)
	end
	local function fit()
		local sz=gui.AbsoluteSize
		root.Position = if UserInputService.TouchEnabled then UDim2.fromScale(.32,.58) elseif sz.X>sz.Y*1.42 then UDim2.fromScale(.74,.63) else UDim2.fromScale(.5,.72)
		local value=math.clamp(math.min(sz.X/880,sz.Y/680),.46,1)
		for _,scale in scales do scale.Scale=value end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
	local fields: Fields = {
		root = root,
		label = label,
		verdict = verdict,
		glyph = glyph,
		glyphScale = glyphScale,
		glyphStroke = glyphStroke,
		barBack = barBack,
		barFill = barFill,
		ring = ring,
		ringStroke = ringStroke,
		top = top,
		bottom = bottom,
		rageBack = rageBack,
		rageFill = rageFill,
		rageStroke = rageStroke,
		rageLabel = rageLabel,
		ember = ember,
		pips = pips,
		card = card,
		cardName = cardName,
		cardTitle = cardTitle,
		calloutLabel = calloutLabel,
		meter = 0,
		shown = 0,
		pulse = 0,
		timed = nil,
		clock = 0,
		pipCount = 0,
		pipIndex = 0,
		cardToken = 0,
		calloutToken = 0,
		letterboxed = false,
	}
	return setmetatable(fields, BrawlUI)
end

local function glyphText(action: Action): string
	if UserInputService.PreferredInput==Enum.PreferredInput.Gamepad then return PAD[action] end
	return if UserInputService.PreferredInput==Enum.PreferredInput.Touch then TOUCH[action] else KEYS[action]
end

local function open(self: BrawlUI, label: string, action: Action)
	self.label.Text = label
	self.glyph.Text = glyphText(action)
	self.glyphStroke.Color = EDGE
	self.verdict.TextTransparency = 1
	self.verdict.TextStrokeTransparency = 1
	self.pulse = 0
	self.root.Visible = true
end

-- Cinematic bars for cutscenes and brawls.
function BrawlUI.letterbox(self: BrawlUI, on: boolean)
	if self.letterboxed == on then
		return
	end
	self.letterboxed = on
	local info = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local size = UDim2.fromScale(1, if on then LETTERBOX else 0)
	TweenService:Create(self.top, info, { Size = size }):Play()
	TweenService:Create(self.bottom, info, { Size = size }):Play()
end

-- The beat's name during its lead-in, before the prompt opens.
function BrawlUI.showLead(self: BrawlUI, label: string)
	self.timed = nil
	self.ring.Visible = false
	self.barBack.Visible = false
	self.glyph.Visible = false
	self.label.Text = label
	self.label.TextTransparency = 0.45
	self.verdict.TextTransparency = 1
	self.verdict.TextStrokeTransparency = 1
	self.root.Visible = label ~= ""
end

-- A mash prompt: hammer the button to fill the bar.
function BrawlUI.showMash(self: BrawlUI, label: string, action: Action, start: number)
	self.timed = nil
	self.ring.Visible = false
	self.barBack.Visible = true
	self.glyph.Visible = true
	self.label.TextTransparency = 0
	self.meter = start
	self.shown = start
	self.barFill.Size = UDim2.fromScale(start, 1)
	open(self, label .. "   ·   TAP REPEATEDLY", action)
end

-- A timed prompt: one press as the ring closes on the key. `at` is the server
-- time the prompt opened, `moment` the seconds after it to press.
function BrawlUI.showTimed(self: BrawlUI, label: string, action: Action, at: number, moment: number, perfect: number)
	self.timed = { at = at, moment = moment, perfect = perfect, pressed = false }
	self.barBack.Visible = false
	self.glyph.Visible = true
	self.label.TextTransparency = 0
	self.ring.Size = UDim2.fromOffset(RING_START, RING_START)
	self.ringStroke.Color = BONE
	self.ringStroke.Transparency = 0.15
	self.ring.Visible = true
	open(self, label .. "   ·   PRESS ONCE", action)
end

function BrawlUI.setMeter(self: BrawlUI, fraction: number)
	self.meter = math.clamp(fraction, 0, 1)
end

-- A press landed: kick the key glyph.
function BrawlUI.press(self: BrawlUI)
	self.pulse = 1
	local timed = self.timed
	if timed then
		timed.pressed = true
	end
end

-- The beat is decided: show the verdict and put the prompt away.
function BrawlUI.resolve(self: BrawlUI, verdict: string?)
	self.timed = nil
	self.ring.Visible = false
	self.barBack.Visible = false
	self.glyph.Visible = false
	self.label.Text = ""
	local shown: string? = nil
	local color = BONE
	if verdict == "Perfect" then
		shown, color = "PERFECT", EMBER
	elseif verdict == "Fail" then
		shown, color = "MISSED", Color3.fromRGB(200, 60, 45)
	end
	if shown then
		local label = self.verdict
		label.Text = shown
		label.TextColor3 = color
		label.TextTransparency = 0
		label.TextStrokeTransparency = 0.5
		TweenService:Create(label, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			TextTransparency = 1,
			TextStrokeTransparency = 1,
		}):Play()
	end
end

function BrawlUI.hidePrompt(self: BrawlUI)
	self.timed = nil
	self.root.Visible = false
end

-- Rage meter. Hidden until the fight turns it on. `secondWind`: the free
-- rise is still unused, so a full meter carries an ember mark.
function BrawlUI.setRage(self: BrawlUI, enabled: boolean, fraction: number, active: boolean, secondWind: boolean?)
	self.rageBack.Visible = enabled
	if not enabled then
		return
	end
	local full = fraction >= 1 or active
	local mark = secondWind == true and fraction >= 1 and not active
	if self.ember.Visible ~= mark then
		self.ember.Visible = mark
		self.rageLabel.Position = UDim2.new(1, if mark then 26 else 8, 0.5, 0)
	end
	if mark then
		local beat = 0.5 + 0.5 * math.sin(self.clock * 3.2)
		self.ember.BackgroundColor3 = EMBER:Lerp(Color3.fromRGB(255, 236, 200), beat)
	end
	self.rageFill.Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1)
	local glow = if full then 0.5 + 0.5 * math.sin(self.clock * (if active then 14 else 7)) else 0
	self.rageFill.BackgroundColor3 = RUST:Lerp(EMBER, if full then 0.35 + 0.65 * glow else 0)
	self.rageStroke.Color = EDGE:Lerp(EMBER, if full then 0.4 + 0.6 * glow else 0)
	self.rageLabel.Visible = full
	if full then
		local key = if UserInputService.PreferredInput==Enum.PreferredInput.Touch then "CRIT" elseif UserInputService.PreferredInput==Enum.PreferredInput.Gamepad then "Y" else "F"
		self.rageLabel.Text = if active then "RAGE" else ("RAGE  [" .. key .. "]")
	end
end

-- Phase pips: one per phase, hollow once the phase is behind you.
function BrawlUI.setPhases(self: BrawlUI, count: number, index: number)
	if count == self.pipCount and index == self.pipIndex then
		return
	end
	self.pipCount, self.pipIndex = count, index
	for _, child in self.pips:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	if count < 2 then
		return
	end
	for i = 1, count do
		local spent = i < index
		local pip: Frame = make("Frame", {
			Size = UDim2.fromOffset(8, 8),
			Rotation = 45,
			BackgroundColor3 = Color3.fromRGB(190, 60, 50),
			BackgroundTransparency = if spent then 1 else 0.1,
			BorderSizePixel = 0,
			LayoutOrder = i,
		}, self.pips)
		UIStyle.line(pip, Color3.fromRGB(120, 105, 90), 0.2)
	end
end

-- The boss's name and title, held for a moment at the start of a fight.
function BrawlUI.titleCard(self: BrawlUI, name: string, title: string)
	self.cardToken += 1
	local token = self.cardToken
	local card = self.card
	self.cardName.Text = string.upper(name)
	self.cardTitle.Text = string.upper(title)
	card.GroupTransparency = 1
	card.Visible = true
	TweenService:Create(card, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { GroupTransparency = 0 }):Play()
	task.delay(1.4, function()
		if self.cardToken ~= token then
			return
		end
		local out = TweenService:Create(card, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { GroupTransparency = 1 })
		out:Play()
		task.delay(0.95, function()
			if self.cardToken == token then
				card.Visible = false
			end
		end)
	end)
end

function BrawlUI.hideCard(self: BrawlUI)
	self.cardToken += 1
	self.card.Visible = false
end

-- A phase callout: large, slow, then gone.
function BrawlUI.callout(self: BrawlUI, message: string, color: Color3?)
	self.calloutToken += 1
	local token = self.calloutToken
	local label = self.calloutLabel
	label.Visible = true
	label.Text = message
	label.TextColor3 = color or RUST
	label.TextTransparency = 1
	label.TextStrokeTransparency = 1
	TweenService:Create(label, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		TextTransparency = 0,
		TextStrokeTransparency = 0.3,
	}):Play()
	task.delay(1.9, function()
		if self.calloutToken == token then
			TweenService:Create(label, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				TextTransparency = 1,
				TextStrokeTransparency = 1,
			}):Play()
		end
	end)
end

function BrawlUI.clearCallout(self: BrawlUI)
	self.calloutToken += 1
	self.calloutLabel.Visible = false
end

-- Every frame, real seconds.
function BrawlUI.step(self: BrawlUI, realDt: number)
	self.clock += realDt
	if not self.root.Visible then
		return
	end
	-- key glyph kick
	self.pulse = math.max(0, self.pulse - realDt * 7)
	self.glyphScale.Scale = 1 + 0.16 * self.pulse
	self.glyph.BackgroundColor3 = INK:Lerp(RUST, 0.6 * self.pulse)

	if self.barBack.Visible then
		self.shown += (self.meter - self.shown) * (1 - math.exp(-22 * realDt))
		self.barFill.Size = UDim2.fromScale(self.shown, 1)
		self.barFill.BackgroundColor3 = RUST:Lerp(EMBER, math.clamp((self.shown - 0.6) / 0.4, 0, 1))
	end

	local timed = self.timed
	if timed then
		local t = workspace:GetServerTimeNow() - timed.at
		local closing = math.clamp(t / timed.moment, 0, 1.25)
		local size = RING_START + (RING_END - RING_START) * closing
		self.ring.Size = UDim2.fromOffset(size, size)
		local hot = math.abs(t - timed.moment) <= timed.perfect
		self.ringStroke.Color = if hot then EMBER else BONE
		self.glyphStroke.Color = if hot then EMBER else EDGE
		self.ringStroke.Transparency = if closing > 1 then math.clamp((closing - 1) * 4, 0.15, 1) else 0.15
	end
end

return BrawlUI
