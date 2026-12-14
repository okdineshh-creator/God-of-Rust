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
