--!strict
-- One place for the fight UI's type and colour. Iron, rust, leather, mud and
-- firelight: titles in Garamond, labels in Merriweather, a palette of bone,
-- ash, rust, ember, blood and soot. Nothing here may look like stock Roblox.

local UIStyle = {}

-- Palette.
UIStyle.Bone = Color3.fromRGB(238, 226, 204) -- primary text
UIStyle.Ash = Color3.fromRGB(150, 141, 130) -- secondary text, quiet lines
UIStyle.Rust = Color3.fromRGB(196, 88, 40) -- meters, accents
UIStyle.Ember = Color3.fromRGB(255, 176, 96) -- highlights, ready states
UIStyle.Blood = Color3.fromRGB(160, 20, 16) -- wounds, broken states
UIStyle.Soot = Color3.fromRGB(16, 13, 12) -- panels, outlines
UIStyle.Brass = Color3.fromRGB(150, 120, 80) -- frames and strokes
UIStyle.Danger = Color3.fromRGB(255, 22, 12) -- the "cannot be guarded" red
UIStyle.DangerCore = Color3.fromRGB(255, 214, 190) -- its hot core

-- Smallest text size anything in the fight uses (read on a phone).
UIStyle.MinText = 14

-- One type scale (px at UI scale 1). Text is never TextScaled: every block
-- sits under a UIScale instead, so glyphs stay sharp at any screen size.
UIStyle.Type = {
	Caption = 14, -- tags, small print, key caps
	Label = 16, -- hint lines, card lines
	Body = 18, -- quiet prompts
	Prompt = 21, -- prompts, names
	Heading = 28, -- verbs, hard prompts
	Title = 40, -- popups
	Display = 60, -- end words, RISE
}

-- One spacing grid. Everything on the HUD sits on multiples of it.
UIStyle.Grid = 8
UIStyle.Margin = 32 -- screen edge to the nearest element

-- The reference screen the fight UI is laid out on, and the scale to use for
-- a screen of `size` (clamped so a phone stays readable).
UIStyle.BaseSize = Vector2.new(925, 525)
function UIStyle.scaleFor(size: Vector2, low: number, high: number): number
	return math.clamp(math.min(size.X / UIStyle.BaseSize.X, size.Y / UIStyle.BaseSize.Y), low, high)
end

-- A crisp one-pixel line. With a UIScale given, the stroke stays one screen
-- pixel thick whatever the scale (UIStroke thickness is scaled with it).
function UIStyle.line(parent: Instance, color: Color3?, transparency: number?, scale: UIScale?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.LineJoinMode = Enum.LineJoinMode.Miter
	stroke.Color = color or UIStyle.Brass
	stroke.Transparency = transparency or 0.25
	stroke.Thickness = 1
	if scale then
		local function fit()
			stroke.Thickness = 1 / math.max(0.25, scale.Scale)
		end
		fit()
		scale:GetPropertyChangedSignal("Scale"):Connect(fit)
	end
	stroke.Parent = parent
	return stroke
end

-- Key names for the current input: keyboard and mouse, gamepad, touch.
local UserInputService = game:GetService("UserInputService")
function UIStyle.key(pc: string, pad: string, touch: string): string
	local input = UserInputService.PreferredInput
	return if input == Enum.PreferredInput.Gamepad then pad elseif input == Enum.PreferredInput.Touch then touch else pc
end

local GARAMOND = Font.fromEnum(Enum.Font.Garamond).Family
local MERRIWEATHER = "rbxasset://fonts/families/Merriweather.json"

local cache: { [string]: Font } = {}
local function font(family: string, weight: Enum.FontWeight): Font
	local key = family .. weight.Name
	local known = cache[key]
	if known then
		return known
	end
	local made = Font.new(family, weight, Enum.FontStyle.Normal)
	cache[key] = made
	return made
end

-- Garamond, for titles, callouts and big words.
function UIStyle.title(weight: Enum.FontWeight?): Font
	return font(GARAMOND, weight or Enum.FontWeight.Regular)
end

-- Merriweather, for labels, hints and key caps.
function UIStyle.label(weight: Enum.FontWeight?): Font
	return font(MERRIWEATHER, weight or Enum.FontWeight.Regular)
end

-- A screen-edge vignette made of four gradient frames (no image assets).
-- `set(alpha)` fades it, 0 = gone, 1 = full. Built once and reused.
export type Vignette = { root: Frame, set: (alpha: number) -> () }
function UIStyle.vignette(parent: Instance, name: string, color: Color3, depth: number, zIndex: number): Vignette
	local root = Instance.new("Frame")
	root.Name = name
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.Visible = false
	root.ZIndex = zIndex
	local edges: { Frame } = {}
	-- side, size, position, anchor, gradient rotation (opaque edge at offset 0)
	local sides: { { any } } = {
		{ UDim2.fromScale(1, depth), UDim2.fromScale(0, 0), Vector2.zero, 90 },
		{ UDim2.fromScale(1, depth), UDim2.fromScale(0, 1), Vector2.new(0, 1), -90 },
		{ UDim2.fromScale(depth * 0.75, 1), UDim2.fromScale(0, 0), Vector2.zero, 0 },
		{ UDim2.fromScale(depth * 0.75, 1), UDim2.fromScale(1, 0), Vector2.new(1, 0), 180 },
	}
	for _, s in sides do
		local edge = Instance.new("Frame")
		edge.Size, edge.Position, edge.AnchorPoint = s[1], s[2], s[3]
		edge.BackgroundColor3 = color
		edge.BackgroundTransparency = 1
		edge.BorderSizePixel = 0
		edge.ZIndex = zIndex
		local gradient = Instance.new("UIGradient")
		gradient.Rotation = s[4]
		gradient.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.45, 0.62),
			NumberSequenceKeypoint.new(1, 1),
		})
		gradient.Parent = edge
		edge.Parent = root
		table.insert(edges, edge)
	end
	root.Parent = parent
	local shown = -1
	local function set(alpha: number)
		alpha = math.clamp(alpha, 0, 1)
		if math.abs(alpha - shown) < 0.004 then
			return
		end
		shown = alpha
		root.Visible = alpha > 0.004
		for _, edge in edges do
			edge.BackgroundTransparency = 1 - alpha
		end
	end
	set(0)
	return { root = root, set = set }
end

return UIStyle
