--!strict
-- Fight HUD: health with a trailing damage chunk, centred posture bars
-- (fill from the middle out; deep red and pulsing while shattered), three
-- flask pips, a low-health edge vignette that breathes, pop-up callouts, one
-- prompt row (key cap + verb), a quiet control hint that fades, the
-- end-of-fight retry panel, lock-on marker and the shake setting readout.
-- v08: the second wind's RISE panel with its emptying ring, the last
-- phase's toll marks and health notches, the sword prompt over the thrown
-- sword, and a posture flash for a guard driven back.
--
-- Layout: everything sits on UIStyle's 8 px grid inside `stats`, which a
-- UIScale fits to the screen (reference 925 x 525). Text sizes come from
-- UIStyle.Type and are never TextScaled; lines are one screen pixel.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local UIStyle = require(script.Parent:WaitForChild("UIStyle"))

local HUD = {}
HUD.__index = HUD

local T = UIStyle.Type
local M = UIStyle.Margin
local LABEL = UIStyle.label(Enum.FontWeight.Bold)
local TITLE = UIStyle.title(Enum.FontWeight.Bold)
local HEALTH = Color3.fromRGB(170, 30, 30)
local POSTURE = Color3.fromRGB(235, 175, 60)
local POSTURE_HOT = Color3.fromRGB(255, 90, 40)
local SHATTERED = Color3.fromRGB(150, 8, 6) -- the locked posture bar
local SHATTERED_GLOW = Color3.fromRGB(235, 34, 22)
local FLASKS = 3
local HINT_TIME = 12 -- seconds the control hint stays before it fades
local HINT_AGAIN = 5 -- seconds it returns for when the input device changes
local PANEL = Color3.fromRGB(15, 13, 12)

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

local function round(): UICorner
	return new("UICorner", { CornerRadius = UDim.new(1, 0) })
end

type Bar = { fill: Frame, trail: Frame?, shown: number, trailValue: number, centred: boolean }

local function bar(parent: Instance, size: UDim2, pos: UDim2, anchor: Vector2, color: Color3, centred: boolean, trail: boolean, scale: UIScale): Bar
	local bg = new("Frame", {
		Size = size,
		Position = pos,
		AnchorPoint = anchor,
		BackgroundColor3 = PANEL,
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
		Parent = parent,
	}, { corner(2) })
	UIStyle.line(bg, Color3.fromRGB(90, 80, 70), 0.3, scale)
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
	local metal = Instance.new("UIGradient")
	metal.Rotation = 90
	metal.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(1, 1, 0.88)),
		ColorSequenceKeypoint.new(0.48, Color3.new(0.91, 0.82, 0.79)),
		ColorSequenceKeypoint.new(1, Color3.new(0.51, 0.43, 0.39)),
	})
	metal.Parent = fill
	for _, endX in { 0, 1 } do
		new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(endX, 0.5),
			Rotation = 45,
			Size = UDim2.fromOffset(5, 5),
			BackgroundColor3 = Color3.fromRGB(196, 150, 96),
			BorderSizePixel = 0,
			Parent = bg,
		})
	end
	return { fill = fill, trail = trailFrame, shown = if centred then 0 else 1, trailValue = 1, centred = centred }
end

local function setBar(b: Bar, frac: number, dt: number)
	frac = math.clamp(frac, 0, 1)
	-- A blow shows on the frame it lands (health falls, posture fills); only
	-- recovery eases. The ghost behind the health bar drains after.
	local blow = if b.centred then frac > b.shown else frac < b.shown
	if blow then
		b.shown = frac
	else
		b.shown += (frac - b.shown) * (1 - math.exp(-18 * dt))
	end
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

-- A key cap and a verb side by side, centred in `parent`. Returns the parts.
type Row = { root: Frame, cap: Frame, key: TextLabel, capLine: UIStroke, verb: TextLabel }
local function promptRow(parent: Instance, props: { [string]: any }, scale: UIScale?): Row
	local root: Frame = new("Frame", { BackgroundTransparency = 1 })
	for k, v in props do
		(root :: any)[k] = v
	end
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 10),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = root,
	})
	local cap: Frame = new("Frame", {
		Name = "Key",
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(26, 24),
		BackgroundColor3 = UIStyle.Soot,
		BackgroundTransparency = 0.2,
		BorderSizePixel = 0,
		LayoutOrder = 1,
		Parent = root,
	}, {
		corner(3),
		new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }),
	})
	local capLine = UIStyle.line(cap, UIStyle.Bone, 0.25, scale)
	local key: TextLabel = new("TextLabel", {
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		BackgroundTransparency = 1,
		FontFace = LABEL,
		TextSize = T.Caption,
		TextColor3 = UIStyle.Bone,
		Text = "",
		Parent = cap,
	})
	local verb: TextLabel = new("TextLabel", {
		Name = "Verb",
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		BackgroundTransparency = 1,
		FontFace = TITLE,
		TextSize = T.Prompt,
		TextColor3 = UIStyle.Ember,
		TextStrokeColor3 = UIStyle.Soot,
		TextStrokeTransparency = 0.35,
		Text = "",
		LayoutOrder = 2,
		Parent = root,
	})
	root.Parent = parent
	return { root = root, cap = cap, key = key, capLine = capLine, verb = verb }
end

-- A ring that empties: two clipped halves of a disc, each cut by a hard
-- gradient, with a dark centre on top. `set(p)` shows p (0..1) of the ring,
-- filled clockwise from twelve o'clock. No image assets.
local function radial(parent: Instance, diameter: number, band: number, color: Color3): (number) -> ()
	local holder = new("Frame", {
		Name = "Ring",
		Size = UDim2.fromOffset(diameter, diameter),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		BackgroundTransparency = 1,
		Parent = parent,
	})
	new("Frame", {
		Name = "Track",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = UIStyle.Ash,
		BackgroundTransparency = 0.72,
		BorderSizePixel = 0,
		Parent = holder,
	}, { round() })
	local cut = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.5, 0),
		NumberSequenceKeypoint.new(0.501, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	local function half(x: number, discX: number): UIGradient
		local clip = new("Frame", {
			Size = UDim2.fromScale(0.5, 1),
			Position = UDim2.fromScale(x, 0),
			BackgroundTransparency = 1,
			ClipsDescendants = true,
			Parent = holder,
		})
		local disc = new("Frame", {
			Size = UDim2.fromScale(2, 1),
			Position = UDim2.fromScale(discX, 0),
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			Parent = clip,
		}, { round() })
		local g = new("UIGradient", { Transparency = cut, Rotation = 0 })
		g.Parent = disc
		return g
	end
	local right = half(0.5, -1)
	local left = half(0, 0)
	new("Frame", {
		Name = "Hole",
		Size = UDim2.fromOffset(diameter - band * 2, diameter - band * 2),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		BackgroundColor3 = UIStyle.Soot,
		BackgroundTransparency = 0.08,
		BorderSizePixel = 0,
		ZIndex = 2,
		Parent = holder,
	}, { round() })
	return function(p: number)
		local theta = math.clamp(p, 0, 1) * 360
		right.Rotation = math.clamp(theta, 0, 180)
		left.Rotation = math.clamp(theta, 180, 360)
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
	-- Down on one knee: the edges close in (under everything else).
	local downVeil = UIStyle.vignette(gui, "DownVeil", UIStyle.Soot, 0.4, 0)

	local stats = new("Frame", {
		Name = "FighterStats",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = gui,
	})
	local scaler: UIScale = new("UIScale", { Scale = 1, Parent = stats })
	local function layout()
		local scale = UIStyle.scaleFor(gui.AbsoluteSize, 0.5, 1.15)
		scaler.Scale = scale
		stats.Size = UDim2.fromScale(1 / scale, 1 / scale)
	end
	layout()
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)

	-- Enemy (top centre): name row (phase pips at its right end, BrawlUI),
	-- health, then posture or, in the last phase, the toll marks.
	local enemyName = new("TextLabel", {
		Size = UDim2.fromOffset(500, 24),
		Position = UDim2.new(0.5, 0, 0, 24),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundTransparency = 1,
		FontFace = TITLE,
		TextSize = T.Prompt,
		TextColor3 = UIStyle.Bone,
		TextStrokeColor3 = UIStyle.Soot,
		TextStrokeTransparency = 0.5,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Bottom,
		Text = "",
		Parent = stats,
	})
	local enemyHealth = bar(stats, UDim2.fromOffset(500, 8), UDim2.new(0.5, 0, 0, 56), Vector2.new(0.5, 0), HEALTH, false, true, scaler)
	local enemyPosture =
		bar(stats, UDim2.fromOffset(360, 6), UDim2.new(0.5, 0, 0, 72), Vector2.new(0.5, 0), POSTURE, true, false, scaler)
	-- Segment notches on his health bar (the last phase's thirds).
	local notches: { Frame } = {}
	for i = 1, 2 do
		notches[i] = new("Frame", {
			Name = "Notch" .. i,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.new(0, 2, 1, 8),
			Position = UDim2.fromScale(0, 0.5),
			BackgroundColor3 = UIStyle.Bone,
			BackgroundTransparency = 0.05,
			BorderSizePixel = 0,
			Visible = false,
			ZIndex = 3,
			Parent = enemyHealth.fill.Parent,
		})
	end
	-- Toll marks: one diamond per blow that must land, filled when struck.
	local tolls = new("Frame", {
		Name = "Tolls",
		Size = UDim2.fromOffset(360, 16),
		Position = UDim2.new(0.5, 0, 0, 72),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = stats,
	}, {
		new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 16),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})

	-- Player (bottom left: health over flasks; bottom centre: posture).
	local playerHealth = bar(stats, UDim2.fromOffset(300, 12), UDim2.new(0, M, 1, -72), Vector2.new(0, 0), HEALTH, false, true, scaler)
	local playerPosture =
		bar(stats, UDim2.fromOffset(300, 8), UDim2.new(0.5, 0, 1, -40), Vector2.new(0.5, 0), POSTURE, true, false, scaler)
	-- Three flask pips under the health bar: filled while full, hollow once drunk.
	local heals = new("Frame", {
		Name = "Flasks",
		Size = UDim2.fromOffset(300, 16),
		Position = UDim2.new(0, M, 1, -48),
		BackgroundTransparency = 1,
		Parent = stats,
	}, {
		new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, UIStyle.Grid),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	local pips: { Frame } = {}
	for i = 1, FLASKS do
		local pip = new("Frame", {
			Name = "Flask" .. i,
			Size = UDim2.fromOffset(10, 16),
			BackgroundColor3 = UIStyle.Ember,
			BackgroundTransparency = 0.05,
			BorderSizePixel = 0,
			LayoutOrder = i,
			Parent = heals,
		}, {
			corner(4),
			new("UIGradient", {
				Rotation = 90,
				Color = ColorSequence.new(Color3.new(1, 0.93, 0.8), Color3.new(0.72, 0.4, 0.22)),
			}),
		})
		UIStyle.line(pip, UIStyle.Brass, 0, scaler)
		table.insert(pips, pip)
	end
	-- Posture shattered: a small tag over the bar.
	local broken = new("TextLabel", {
		Name = "Broken",
		Size = UDim2.fromOffset(160, 16),
		Position = UDim2.new(0.5, 0, 1, -48),
		AnchorPoint = Vector2.new(0.5, 1),
		BackgroundTransparency = 1,
		FontFace = LABEL,
		TextSize = T.Caption,
		TextColor3 = SHATTERED_GLOW,
		TextStrokeColor3 = UIStyle.Soot,
		TextStrokeTransparency = 0.2,
		Text = "BROKEN",
		Visible = false,
		Parent = stats,
	})
	-- Low health: blood at the screen edges, breathing.
	local wound = UIStyle.vignette(gui, "LowHealth", UIStyle.Blood, 0.24, 0)

	local popup = new("TextLabel", {
		Size = UDim2.fromOffset(700, 60),
		Position = UDim2.fromScale(0.5, 0.215),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		FontFace = TITLE,
		TextSize = T.Title,
		TextColor3 = Color3.new(1, 1, 1),
		TextStrokeTransparency = 0.4,
		TextTransparency = 1,
		TextStrokeColor3 = Color3.new(0, 0, 0),
		Text = "",
		Parent = gui,
	})
	-- One prompt row, bottom centre, above the lesson card.
	local prompt = promptRow(stats, {
		Name = "Prompt",
		Size = UDim2.fromOffset(600, 28),
		Position = UDim2.new(0.5, 0, 1, -168),
		AnchorPoint = Vector2.new(0.5, 1),
		Visible = false,
	}, scaler)
	-- SKIP while an arrival film plays: quiet, bottom right, on the lower
	-- letterbox bar (the stats layer is hidden under the letterbox).
	local skip = promptRow(gui, {
		Name = "Skip",
		Size = UDim2.fromOffset(200, 28),
		Position = UDim2.new(1, -M, 1, -UIStyle.Grid * 2),
		AnchorPoint = Vector2.new(1, 1),
		Visible = false,
		ZIndex = 9,
	}, scaler)
	skip.verb.Text = "SKIP"
	skip.verb.FontFace = LABEL
	skip.verb.TextSize = T.Label
	skip.verb.TextColor3 = UIStyle.Bone
	skip.verb.TextTransparency = 0.15
	skip.capLine.Color = UIStyle.Ash
	local skipLayout = skip.root:FindFirstChildOfClass("UIListLayout")
	if skipLayout then
		skipLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	end
	local hint = new("TextLabel", {
		Size = UDim2.fromOffset(380, 72),
		Position = UDim2.new(1, -M, 1, -M),
		AnchorPoint = Vector2.new(1, 1),
		BackgroundTransparency = 1,
		FontFace = UIStyle.label(),
		TextSize = T.Caption,
		LineHeight = 1.25,
		TextColor3 = UIStyle.Bone,
		TextStrokeTransparency = 0.38,
		TextTransparency = 0.12,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextYAlignment = Enum.TextYAlignment.Bottom,
		Text = "",
		Parent = stats,
	})

	-- RISE: the second wind. Centre screen, over a drained world.
	local rise = new("Frame", {
		Name = "Rise",
		Size = UDim2.fromOffset(360, 230),
		Position = UDim2.fromScale(0.5, 0.52),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 8,
		Parent = gui,
	})
	local riseScale: UIScale = new("UIScale", { Scale = 1, Parent = rise })
	local ringHolder = new("Frame", {
		Size = UDim2.fromOffset(132, 132),
		Position = UDim2.new(0.5, 0, 0, 66),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		Parent = rise,
	})
	local riseRing = radial(ringHolder, 132, 7, UIStyle.Ember)
	local riseKey = new("TextLabel", {
		Size = UDim2.fromOffset(100, 30),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		FontFace = LABEL,
		TextSize = T.Prompt,
		TextColor3 = UIStyle.Bone,
		Text = "",
		ZIndex = 4,
		Parent = ringHolder,
	})
	local riseWord = new("TextLabel", {
		Size = UDim2.new(1, 0, 0, 64),
		Position = UDim2.fromOffset(0, 148),
		BackgroundTransparency = 1,
		FontFace = TITLE,
		TextSize = T.Display,
		TextColor3 = UIStyle.Bone,
		TextStrokeColor3 = UIStyle.Soot,
		TextStrokeTransparency = 0.3,
		Text = "RISE",
		Parent = rise,
	})

	-- The thrown sword: a prompt that hangs over it in the world.
	local relic: BillboardGui = new("BillboardGui", {
		Name = "TollRelicPrompt",
		Size = UDim2.fromOffset(260, 30),
		StudsOffsetWorldSpace = Vector3.new(0, 3.4, 0),
		AlwaysOnTop = true,
		LightInfluence = 0,
		MaxDistance = 80,
		ResetOnSpawn = false,
		Enabled = false,
		Parent = gui,
	})
	local relicRow = promptRow(relic, { Size = UDim2.fromScale(1, 1) }, nil)
	relicRow.verb.Text = "TAKE HIS SWORD"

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
		FontFace = TITLE,
		TextSize = T.Display,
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
		AutoButtonColor = false,
		FontFace = UIStyle.title(),
		TextSize = 25,
		TextColor3 = Color3.fromRGB(235, 225, 210),
		Text = "Retry  [Enter]",
		ZIndex = 11,
		Parent = endPanel,
	}, { corner(4) })
	UIStyle.line(retry, UIStyle.Brass, 0)

	local finale = new("Frame", {
		Name = "Epilogue",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 11,
		Parent = endPanel,
	})
	local scaledText: { GuiObject } = {}
	local function caption(text: string, y: number, size: number, color: Color3)
		local label = new("TextLabel", {
			Size = UDim2.fromOffset(820, size + 12),
			Position = UDim2.fromScale(0.5, y),
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundTransparency = 1,
			FontFace = UIStyle.title(),
			TextSize = size,
			TextWrapped = true,
			TextColor3 = color,
			Text = text,
			Parent = finale,
		})
		table.insert(scaledText, label)
	end
	caption("P A R T   O N E      /      C O M P L E T E", 0.17, 21, Color3.fromRGB(217, 174, 108))
	caption("Part Two is in development.", 0.44, 33, Color3.fromRGB(253, 237, 202))
	caption("Until then, the ford is yours to explore.", 0.515, 24, Color3.fromRGB(219, 204, 180))
	local function option(name: string, x: number)
		local b = new("TextButton", {
			Name = name,
			Size = UDim2.fromOffset(320, 48),
			Position = UDim2.fromScale(x, 0.825),
			AnchorPoint = Vector2.new(0.5, 0.5),
			FontFace = UIStyle.title(),
			TextSize = 26,
			BackgroundTransparency = 1,
			TextColor3 = Color3.fromRGB(239, 204, 158),
			Text = name,
			Parent = finale,
		})
		table.insert(scaledText, b)
		return b
	end
	local members = option("Support the game", 0.695)
	local roam = option("Explore the ford", 0.305)
	local markerDot = new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(255, 229, 174),
		BackgroundTransparency = 0.1,
	}, { round() })
	UIStyle.line(markerDot, Color3.new(0, 0, 0), 0)
	local marker = new("BillboardGui", {
		Name = "LockMarker",
		Size = UDim2.fromOffset(10, 10),
		AlwaysOnTop = true,
		StudsOffsetWorldSpace = Vector3.new(0, 1.65, 0),
		Enabled = false,
		Parent = gui,
	}, { markerDot })

	local labels: { GuiObject } = { popup, endText, retry, skip.root }
	for _, label in scaledText do
		table.insert(labels, label)
	end
	for _, label in labels do
		local scale = Instance.new("UIScale")
		local function resize()
			scale.Scale = if label == retry and UserInputService.TouchEnabled then math.max(0.98, scaler.Scale) else scaler.Scale
		end
		resize()
		scale.Parent = label
		scaler:GetPropertyChangedSignal("Scale"):Connect(resize)
	end
	local function riseFit()
		riseScale.Scale = math.max(0.7, scaler.Scale)
	end
	riseFit()
	scaler:GetPropertyChangedSignal("Scale"):Connect(riseFit)

	local self = setmetatable({
		gui = gui,
		stats = stats,
		scaler = scaler,
		flash = flash,
		enemyName = enemyName,
		enemyHealth = enemyHealth,
		enemyPosture = enemyPosture,
		notches = notches,
		tolls = tolls,
		tollMarks = {} :: { Frame },
		tollMax = -1,
		tollCount = -1,
		tollBase = 0,
		tollFlash = 0,
		tollMode = false,
		playerHealth = playerHealth,
		playerPosture = playerPosture,
		postureFlash = 0,
		heals = heals,
		pips = pips,
		broken = broken,
		wound = wound,
		downVeil = downVeil,
		downLevel = 0,
		locked = false,
		clock = 0,
		hintLeft = HINT_TIME,
		hintAlpha = -1,
		popupLabel = popup,
		promptRow = prompt,
		promptLabel = prompt.verb,
		promptShown = "",
		promptTone = "",
		skipRow = skip,
		skipKey = "",
		holdEnemyUntil = 0, -- os.clock: his health bar waits for the blade until then
		hint = hint,
		rise = rise,
		riseRing = riseRing,
		riseKey = riseKey,
		riseWord = riseWord,
		riseFrom = 0,
		riseWindow = 0,
		relic = relic,
		relicRow = relicRow,
		endPanel = endPanel,
		members = members,
		roam = roam,
		finale = finale,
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

-- Fit a GuiObject (built elsewhere on this gui) to the HUD's scale.
function HUD.follow(self: any, obj: GuiObject)
	local scale = Instance.new("UIScale")
	local scaler = self.scaler :: UIScale
	local function resize()
		scale.Scale = scaler.Scale
	end
	resize()
	scaler:GetPropertyChangedSignal("Scale"):Connect(resize)
	scale.Parent = obj
end

-- The toll marks: build `max` of them, `count` struck.
local function setTolls(self: any, count: number, max: number)
	if max ~= self.tollMax then
		self.tollMax = max
		self.tollCount = -1
		for _, m in self.tollMarks do
			m:Destroy()
		end
		table.clear(self.tollMarks)
		for i = 1, max do
			local mark = new("Frame", {
				Name = "Toll" .. i,
				Size = UDim2.fromOffset(11, 11),
				Rotation = 45,
				BackgroundColor3 = UIStyle.Rust,
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				LayoutOrder = i,
				Parent = self.tolls,
			}, { new("UIScale", { Scale = 1 }) })
			UIStyle.line(mark, UIStyle.Brass, 0.05, self.scaler)
			table.insert(self.tollMarks, mark)
		end
	end
	if count ~= self.tollCount then
		if count > self.tollCount and self.tollCount >= 0 then
			self.tollFlash = 1
		end
		self.tollCount = count
		for i, m in self.tollMarks do
			m.BackgroundTransparency = if i <= count then 0 else 1
		end
	end
end

function HUD.update(self: any, dt: number, character: Model?, enemy: Model?)
	self.clock += dt
	self.postureFlash = math.max(0, self.postureFlash - dt * 3.2)
	if character then
		setBar(self.playerHealth, attr(character, "Health", 100) / attr(character, "MaxHealth", 100), dt)
		local p = attr(character, "Posture", 0) / attr(character, "MaxPosture", 100)
		setBar(self.playerPosture, p, dt)
		local locked = character:GetAttribute("PostureLocked") == true
		self.playerPosture.fill.Parent.Visible = self.playerPosture.shown > 0.003 or locked or self.postureFlash > 0
		local color: Color3
		if locked then
			-- Shattered: deep red, a slow pulse, and the tag.
			local glow = 0.5 + 0.5 * math.sin(self.clock * 2.6)
			color = SHATTERED:Lerp(SHATTERED_GLOW, glow)
			self.broken.TextTransparency = 0.35 * (1 - glow)
		else
			color = if p > 0.75 then POSTURE_HOT else POSTURE
		end
		if self.postureFlash > 0 then
			color = color:Lerp(UIStyle.Bone, self.postureFlash)
		end
		self.playerPosture.fill.BackgroundColor3 = color
		if locked ~= self.locked then
			self.locked = locked
			self.broken.Visible = locked
		end
		local flasks = math.clamp(math.floor(attr(character, "Heals", 0)), 0, FLASKS)
		if flasks ~= self.healsShown then
			self.healsShown = flasks
			for i, pip in self.pips do
				pip.BackgroundTransparency = if i <= flasks then 0.05 else 1
			end
		end
	elseif self.locked then
		self.locked = false
		self.broken.Visible = false
	end
	if enemy then
		if enemy ~= self.enemyShown then
			self.enemyShown = enemy
			self.tollBase = 0
			local name = enemy:GetAttribute("DisplayName")
			self.enemyName.Text = if typeof(name) == "string" then name else ""
		end
		local health, maxHealth = attr(enemy, "Health", 1), math.max(1, attr(enemy, "MaxHealth", 1))
		if os.clock() >= self.holdEnemyUntil then
			setBar(self.enemyHealth, health / maxHealth, dt)
		end
		-- The last phase: no posture to break, three tolls to ring instead.
		local unbreakable = enemy:GetAttribute("Unbreakable") == true
		if unbreakable ~= self.tollMode then
			self.tollMode = unbreakable
			self.enemyPosture.fill.Parent.Visible = not unbreakable
			self.tolls.Visible = unbreakable
			self.tollBase = 0
		end
		if unbreakable then
			local max = math.clamp(math.floor(attr(enemy, "TollsMax", 3)), 0, 6)
			if max <= 0 then
				max = 3
			end
			setTolls(self, math.clamp(math.floor(attr(enemy, "Tolls", 0)), 0, max), max)
			-- His health only falls inside the phase: its highest value is
			-- where the phase began.
			self.tollBase = math.max(self.tollBase, health)
			for i, notch in self.notches do
				local at = self.tollBase * (i / 3) / maxHealth
				notch.Visible = at > 0.01 and at < 0.99
				notch.Position = UDim2.fromScale(at, 0.5)
			end
			self.tollFlash = math.max(0, self.tollFlash - dt * 1.6)
			local struck = self.tollMarks[self.tollCount]
			if struck then
				local f = self.tollFlash
				struck.BackgroundColor3 = UIStyle.Rust:Lerp(UIStyle.DangerCore, f)
				local pop = struck:FindFirstChildOfClass("UIScale")
				if pop then
					pop.Scale = 1 + 0.7 * f * f
				end
			end
		else
			local p = attr(enemy, "Posture", 0) / math.max(1, attr(enemy, "MaxPosture", 1))
			setBar(self.enemyPosture, p, dt)
			self.enemyPosture.fill.BackgroundColor3 = if p > 0.75 then POSTURE_HOT else POSTURE
			if self.notches[1].Visible then
				for _, notch in self.notches do
					notch.Visible = false
				end
			end
		end
	elseif self.enemyShown then
		self.enemyShown = nil
		self.enemyName.Text = ""
	end

	-- RISE: the ring empties over the window; the word breathes.
	if self.rise.Visible then
		local left = 1 - (self.clock - self.riseFrom) / math.max(0.1, self.riseWindow)
		self.riseRing(left)
		local beat = 0.5 + 0.5 * math.sin(self.clock * 5)
		self.riseWord.TextColor3 = UIStyle.Bone:Lerp(UIStyle.Ember, 0.25 + 0.5 * beat)
		self.riseWord.TextTransparency = 0.05 * (1 - beat)
	end
	self.downLevel = math.clamp(self.downLevel + (if self.rise.Visible then dt / 0.6 else -dt / 0.25), 0, 1)
	self.downVeil.set(self.downLevel * 0.9)

	-- A hard prompt pulses.
	if self.promptTone == "strong" then
		local beat = 0.5 + 0.5 * math.sin(self.clock * 9)
		self.promptLabel.TextColor3 = UIStyle.Ember:Lerp(UIStyle.Danger, beat)
	end

	-- Text is rebuilt only when what it shows changes. The hint stays for its
	-- first 12 s on screen, then fades; it comes back briefly when the input
	-- device or the shake setting changes.
	local input = UserInputService.PreferredInput
	if self.shakeText ~= self.hintShown or input ~= self.lastInput then
		if self.lastInput ~= nil then
			self.hintLeft = math.max(self.hintLeft, HINT_AGAIN)
		end
		self.lastInput, self.hintShown = input, self.shakeText
		self.hint.Visible = input ~= Enum.PreferredInput.Touch
		self.hint.Text = if input == Enum.PreferredInput.Gamepad
			then "LS move   ·   L3 run   ·   B evade   ·   R3 focus\nR1 strike   ·   R2 heavy   ·   L1 deflect / guard\nY critical / rage   ·   X flask   ·   A retry"
			else ("WASD move   ·   Shift run   ·   Space evade   ·   Q / MMB focus\nLMB strike   ·   E / hold LMB heavy   ·   RMB deflect / guard\nF critical / rage   ·   R flask   ·   T shake %s"):format(
				self.shakeText
			)
	end
	if self.stats.Visible then
		self.hintLeft = math.max(0, self.hintLeft - dt)
	end
	local alpha = math.clamp(self.hintLeft / 1.5, 0, 1)
	if alpha ~= self.hintAlpha then
		self.hintAlpha = alpha
		self.hint.TextTransparency = 1 - 0.88 * alpha
		self.hint.TextStrokeTransparency = 1 - 0.62 * alpha
	end
end

-- Low-health vignette: `level` 0..1 (fades it in and out), `pulse` 0..1 the
-- breath. Called every frame; only writes when the value moves.
function HUD.setLowHealth(self: any, level: number, pulse: number)
	self.wound.set(level * (0.42 + 0.58 * pulse))
end

function HUD.popup(self: any, text: string, color: Color3, size: number?)
	local label = self.popupLabel :: TextLabel
	label.Text = text
	label.TextColor3 = color
	label.TextSize = size or T.Title
	label.TextTransparency = 0
	label.TextStrokeTransparency = 0.4
	TweenService:Create(label, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()
end

-- The prompt row: a verb with its key cap. `tone`: nil (ember), "quiet"
-- (bone, smaller: the focus prompt) or "strong" (large, pulsing red: STRIKE
-- HIM). Call every frame; it only writes when something changes.
function HUD.prompt(self: any, verb: string?, key: string?, tone: string?)
	local row = self.promptRow
	local want = (verb or "") .. "|" .. (key or "") .. "|" .. (tone or "")
	if want == self.promptShown then
		return
	end
	self.promptShown = want
	self.promptTone = tone or ""
	if not verb or verb == "" then
		row.root.Visible = false
		return
	end
	row.root.Visible = true
	row.verb.Text = verb
	row.key.Text = key or ""
	row.cap.Visible = key ~= nil and key ~= ""
	if tone == "quiet" then
		row.verb.FontFace = UIStyle.label(Enum.FontWeight.Bold)
		row.verb.TextSize = T.Label
		row.verb.TextColor3 = UIStyle.Bone
		row.verb.TextTransparency = 0.1
		row.capLine.Color = UIStyle.Ash
	elseif tone == "strong" then
		row.verb.FontFace = TITLE
		row.verb.TextSize = T.Heading
		row.verb.TextColor3 = UIStyle.Danger
		row.verb.TextTransparency = 0
		row.capLine.Color = UIStyle.Ember
	else
		row.verb.FontFace = TITLE
		row.verb.TextSize = T.Prompt
		row.verb.TextColor3 = UIStyle.Ember
		row.verb.TextTransparency = 0
		row.capLine.Color = UIStyle.Bone
	end
end

-- The SKIP cap during an arrival film; nil hides it. Call every frame.
function HUD.skip(self: any, key: string?)
	local row = self.skipRow
	if not key then
		if row.root.Visible then
			row.root.Visible = false
		end
		return
	end
	if key ~= self.skipKey then
		self.skipKey = key
		row.key.Text = key
	end
	if not row.root.Visible then
		row.root.Visible = true
	end
end

-- His health bar holds its value until `untilClock` (os.clock): a result
-- that came in before the blow's judged moment shows on that moment.
function HUD.holdEnemy(self: any, untilClock: number)
	self.holdEnemyUntil = math.max(self.holdEnemyUntil, untilClock)
end

-- A fresh attempt from the start: nothing from the last one stays.
function HUD.clearAttempt(self: any)
	self.tollBase, self.tollFlash, self.tollCount = 0, 0, -1
	self.tollMode = false
	self.tolls.Visible = false
	self.enemyPosture.fill.Parent.Visible = true
	for _, m in self.tollMarks do
		m.BackgroundTransparency = 1
		m.BackgroundColor3 = UIStyle.Rust
		local pop = m:FindFirstChildOfClass("UIScale")
		if pop then
			pop.Scale = 1
		end
	end
	for _, notch in self.notches do
		notch.Visible = false
	end
	self.rise.Visible = false
	self.downLevel = 0
	self.downVeil.set(0)
	self.postureFlash = 0
	self.holdEnemyUntil = 0
	self:relicPrompt(nil, "", 0)
	self:prompt(nil, nil, nil)
	self:skip(nil)
end

-- RISE: shown on Downed for `window` seconds, `key` the press to rise.
function HUD.showRise(self: any, window: number, key: string)
	self.riseFrom = self.clock
	self.riseWindow = math.max(0.5, window)
	self.riseKey.Text = key
	self.riseRing(1)
	self.rise.Visible = true
end

function HUD.hideRise(self: any)
	self.rise.Visible = false
end

-- The posture bar flashes (a guard driven back).
function HUD.flashPosture(self: any)
	self.postureFlash = 1
end

-- Forget the phase's starting health (a new phase, a retry): the notches are
-- measured again from the next reading.
function HUD.resetTolls(self: any)
	self.tollBase = 0
	self.tollFlash = 0
end

-- The sword prompt over the thrown sword; nil part hides it. `bright` 0..1
-- (just after an evade it burns brighter).
function HUD.relicPrompt(self: any, part: BasePart?, key: string, bright: number)
	local b = self.relic :: BillboardGui
	if not part then
		if b.Enabled then
			b.Enabled = false
			b.Adornee = nil
		end
		return
	end
	if b.Adornee ~= part then
		b.Adornee = part
	end
	b.Enabled = true
	local row = self.relicRow
	if row.key.Text ~= key then
		row.key.Text = key
	end
	row.verb.TextColor3 = UIStyle.Ash:Lerp(UIStyle.Ember, 0.35 + 0.65 * bright)
	row.verb.TextStrokeTransparency = 0.5 - 0.3 * bright
	row.capLine.Color = UIStyle.Brass:Lerp(UIStyle.Ember, bright)
end

function HUD.showEnd(self: any, text: string?, color: Color3?, chapter: boolean?)
	self.finale.Visible = chapter == true
	self.endText.Position = UDim2.fromScale(0.5, if chapter then 0.293 else 0.42)
	self.retry.Position = UDim2.fromScale(0.5, if chapter then 0.66 else 0.64)
	self.endPanel.BackgroundTransparency = if chapter then 0.23 else 0.45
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
