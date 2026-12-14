--!strict
-- The red "cannot be guarded" sign, shown over the boss on an unblockable
-- telegraph. Our own mark: a broken ring with a vertical bar through it (two
-- bars when the blow also breaks the guard), vivid red with a hot core and a
-- soot outline, built once from frames. It punches in from 1.6 to 1, holds
-- until the impact (server time) and snaps out. "EVADE" sits under it.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local UIStyle = require(script.Parent:WaitForChild("UIStyle"))

local Danger = {}

local SIZE = 112 -- px, the sigil
local RING = 84 -- px, the ring's outer diameter
local BAND = 13 -- px, ring thickness
local PUNCH = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local gui: BillboardGui? = nil
local scale: UIScale? = nil
local core: { Frame } = {} -- hot inner lines, pulsed while held
local single: Frame? = nil
local double: Frame? = nil
local untilTime = 0
local shownModel: Model? = nil
local punch: Tween? = nil

local function frame(parent: Instance, size: UDim2, color: Color3, z: number, round: boolean?): Frame
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale(0.5, 0.5)
	f.Size = size
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	f.ZIndex = z
	if round then
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(1, 0)
		c.Parent = f
	end
	f.Parent = parent
	return f
end

-- One vertical bar: soot outline, red body, hot core.
local function bar(parent: Instance, x: number, width: number, length: number)
	local holder = Instance.new("Frame")
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.new(0.5, x, 0.5, 0)
	holder.Size = UDim2.fromOffset(width + 6, length + 6)
	holder.BackgroundTransparency = 1
	holder.ZIndex = 6
	holder.Parent = parent
	local outline = frame(holder, UDim2.fromScale(1, 1), UIStyle.Soot, 6)
	local oc = Instance.new("UICorner")
	oc.CornerRadius = UDim.new(0, 3)
	oc.Parent = outline
	frame(holder, UDim2.fromOffset(width, length), UIStyle.Danger, 7)
	table.insert(core, frame(holder, UDim2.fromOffset(math.max(2, width * 0.3), length - 10), UIStyle.DangerCore, 8))
end

local function build(): BillboardGui
	local known = gui
	if known then
		return known
	end
	local b = Instance.new("BillboardGui")
	b.Name = "GOR_Danger"
	b.Size = UDim2.fromOffset(SIZE + 20, SIZE + 44)
	b.AlwaysOnTop = true
	b.LightInfluence = 0
	b.MaxDistance = 1000
	b.ClipsDescendants = false
	b.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	b.ResetOnSpawn = false
	b.Enabled = false

	local sigil = Instance.new("Frame")
	sigil.Name = "Sigil"
	sigil.AnchorPoint = Vector2.new(0.5, 0)
	sigil.Position = UDim2.fromScale(0.5, 0)
	sigil.Size = UDim2.fromOffset(SIZE, SIZE)
	sigil.BackgroundTransparency = 1
	sigil.Parent = b
	local s = Instance.new("UIScale")
	s.Parent = sigil
	scale = s

	-- The ring: soot backing (the outline), red band, soot centre, hot core line.
	local backing = frame(sigil, UDim2.fromOffset(RING + 8, RING + 8), UIStyle.Soot, 1, true)
	backing.BackgroundTransparency = 0.12
	frame(sigil, UDim2.fromOffset(RING, RING), UIStyle.Danger, 2, true)
	frame(sigil, UDim2.fromOffset(RING - BAND * 2, RING - BAND * 2), UIStyle.Soot, 3, true).BackgroundTransparency = 0.18
	local line = frame(sigil, UDim2.fromOffset(RING - BAND - 2, RING - BAND - 2), UIStyle.DangerCore, 4, true)
	line.BackgroundTransparency = 1
	local stroke = Instance.new("UIStroke")
	stroke.Color = UIStyle.DangerCore
	stroke.Thickness = 2
	stroke.Parent = line
	-- Break the ring at two opposite diagonals: soot wedges across the band.
	local radius = (RING - BAND) / 2
	for _, angle in { -45, 135 } do
		local rad = math.rad(angle)
		local cut = frame(sigil, UDim2.fromOffset(11, BAND + 12), UIStyle.Soot, 5)
		cut.Position = UDim2.new(0.5, math.cos(rad) * radius, 0.5, math.sin(rad) * radius)
		cut.Rotation = angle + 90
	end

	-- The bar through it: one for "cannot be guarded", two for "breaks your guard".
	local one = Instance.new("Frame")
	one.Name, one.Size, one.BackgroundTransparency, one.ZIndex, one.Parent = "Single", UDim2.fromScale(1, 1), 1, 6, sigil
	bar(one, 0, 12, SIZE - 6)
	single = one
	local two = Instance.new("Frame")
	two.Name, two.Size, two.BackgroundTransparency, two.Visible, two.ZIndex, two.Parent = "Double", UDim2.fromScale(1, 1), 1, false, 6, sigil
	bar(two, -9, 9, SIZE - 6)
	bar(two, 9, 9, SIZE - 14)
	double = two

	local label = Instance.new("TextLabel")
	label.Name = "Evade"
	label.AnchorPoint = Vector2.new(0.5, 1)
	label.Position = UDim2.fromScale(0.5, 1)
	label.Size = UDim2.fromOffset(SIZE + 20, 34)
	label.BackgroundTransparency = 1
	label.FontFace = UIStyle.title(Enum.FontWeight.Bold)
	label.TextSize = 26
	label.TextColor3 = UIStyle.Danger
	label.TextStrokeColor3 = UIStyle.Soot
	label.TextStrokeTransparency = 0
	label.Text = "EVADE"
	label.ZIndex = 9
	label.Parent = b

	b.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui = b
	return b
end

-- Height above the root part to the top of the (visible) model.
local function headroom(model: Model, anchor: BasePart): number
	local ok, cf, size = pcall(model.GetBoundingBox, model)
	if not ok then
		return 6
	end
	local top = (cf :: CFrame).Position.Y + (size :: Vector3).Y / 2
	return math.clamp(top - anchor.Position.Y, 2, 14) + 2.2
end

export type Options = { shatter: boolean?, visual: Model? }

-- Show the sign over `model` until server time `until`. `opts.visual` is the
-- model actually drawn (its height places the sign); `opts.shatter` adds the
-- second bar.
function Danger.show(model: Model, untilAt: number, opts: Options?)
	local anchor = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
	if not anchor or not anchor:IsA("BasePart") then
		return
	end
	local b = build()
	local o: Options = opts or {}
	local shatter = o.shatter == true
	local one, two = single :: Frame, double :: Frame
	if b.Enabled and shownModel == model and untilAt > workspace:GetServerTimeNow() then
		untilTime = math.max(untilTime, untilAt) -- the same warning, re-timed
		two.Visible = shatter or two.Visible
		one.Visible = not two.Visible
		return
	end
	shownModel = model
	untilTime = untilAt
	one.Visible = not shatter
	two.Visible = shatter
	b.Adornee = anchor
	b.StudsOffsetWorldSpace = Vector3.new(0, headroom(o.visual or model, anchor), 0)
	local s = scale :: UIScale
	if punch then
		(punch :: Tween):Cancel()
	end
	s.Scale = 1.6
	b.Enabled = true
	local tween = TweenService:Create(s, PUNCH, { Scale = 1 })
	punch = tween
	tween:Play()
end

-- Move the end of a sign already shown (the server re-timed the impact).
function Danger.retime(untilAt: number)
	if gui and (gui :: BillboardGui).Enabled then
		untilTime = untilAt
	end
end

function Danger.clear()
	local b = gui
	if punch then
		(punch :: Tween):Cancel()
		punch = nil
	end
	if b then
		b.Enabled = false
		b.Adornee = nil
	end
	shownModel = nil
	untilTime = 0
end

function Danger.active(): boolean
	return gui ~= nil and (gui :: BillboardGui).Enabled
end

-- Every frame: snap out at the impact, and let the hot core flicker.
function Danger.step(clock: number)
	local b = gui
	if not b or not b.Enabled then
		return
	end
	if workspace:GetServerTimeNow() >= untilTime or not shownModel or not (shownModel :: Model).Parent then
		Danger.clear()
		return
	end
	local glow = 0.5 + 0.5 * math.sin(clock * 22)
	for _, f in core do
		f.BackgroundTransparency = 0.25 * glow
	end
end

return Danger
