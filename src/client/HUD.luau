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
		IgnoreGuiInset = true,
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
		Parent = gui,
	})
	local enemyHealth = bar(gui, UDim2.fromOffset(500, 9), UDim2.new(0.5, 0, 0, 52), Vector2.new(0.5, 0), HEALTH, false, true)
	local enemyPosture =
		bar(gui, UDim2.fromOffset(360, 7), UDim2.new(0.5, 0, 0, 68), Vector2.new(0.5, 0), POSTURE, true, false)

	-- Player (bottom left health, bottom centre posture)
	local playerHealth = bar(gui, UDim2.fromOffset(300, 12), UDim2.new(0, 36, 1, -70), Vector2.new(0, 0), HEALTH, false, true)
	local playerPosture =
		bar(gui, UDim2.fromOffset(300, 8), UDim2.new(0.5, 0, 1, -120), Vector2.new(0.5, 0), POSTURE, true, false)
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
		Parent = gui,
	})

	local popup = new("TextLabel", {
		Size = UDim2.fromOffset(600, 50),
		Position = UDim2.fromScale(0.5, 0.36),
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
		Parent = gui,
	})
	local hint = new("TextLabel", {
		Size = UDim2.fromOffset(360, 110),
		Position = UDim2.new(1, -24, 1, -24),
		AnchorPoint = Vector2.new(1, 1),
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		TextSize = 13,
		TextColor3 = Color3.fromRGB(190, 180, 170),
		TextTransparency = 0.2,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextYAlignment = Enum.TextYAlignment.Bottom,
		Text = "LMB light (x3) · hold LMB heavy · RMB tap deflect · hold RMB block\nShift dodge · Q lock-on · F critical · R heal (flask)\nT camera shake",
		Parent = gui,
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
		Font = Enum.Font.Antique,
		TextSize = 72,
		TextColor3 = Color3.fromRGB(180, 30, 25),
		ZIndex = 11,
		Text = "",
		Parent = endPanel,
	})
	local retry = new("TextButton", {
		Size = UDim2.fromOffset(220, 46),
		Position = UDim2.fromScale(0.5, 0.56),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Color3.fromRGB(35, 30, 28),
		Font = FONT,
		TextSize = 20,
		TextColor3 = Color3.fromRGB(235, 225, 210),
		Text = "Retry  [Enter]",
		ZIndex = 11,
		Parent = endPanel,
	}, { corner(4), new("UIStroke", { Color = Color3.fromRGB(150, 120, 80), Thickness = 1 }) })

	local marker = new("BillboardGui", {
		Name = "LockMarker",
		Size = UDim2.fromOffset(14, 14),
		AlwaysOnTop = true,
		Enabled = false,
		Parent = gui,
	}, {
		new("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0.1,
		}, { corner(7), new("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 1.5 }) }),
	})

	local self = setmetatable({
		gui = gui,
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
	if self.shakeText ~= self.hintShown then
		self.hintShown = self.shakeText
		self.hint.Visible = not UserInputService.TouchEnabled
		self.hint.Text = ("WASD move · hold Shift run · tap Shift dodge\nLMB light (x3) · hold LMB heavy · RMB tap deflect · hold RMB block\nQ lock-on · F critical / rage · R flask · T camera shake: %s"):format(
			self.shakeText
		)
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

function HUD.showEnd(self: any, text: string?, color: Color3?)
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
