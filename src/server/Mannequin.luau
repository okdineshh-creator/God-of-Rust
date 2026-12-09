--!strict
-- Dresses an R15 rig as a realistic-proportion mannequin so nothing reads as
-- a Roblox avatar: the blocky body parts are hidden (they stay as the
-- skeleton and collision) and rounded clay-like forms are welded on top.
-- This is a placeholder until the owner's modelled characters are imported.
--
-- Pieces live in a "Body" sub-model; parts parented straight to a character
-- get rescaled by the Humanoid after ScaleTo.

local Mannequin = {}

export type Spec = {
	height: number, -- studs (1.83 m ~ 6.5 studs at Roblox's 0.28 m per stud)
	skin: Color3,
	shirt: Color3,
	pants: Color3,
	boots: Color3,
	hair: Color3,
	build: number?, -- shoulder/chest width multiplier
	beard: ("full" | "french")?,
	ponytail: ("high" | "long")?,
	sash: Color3?,
	bracer: boolean?,
	helmet: Color3?, -- an iron cap and nasal bar instead of hair
}

local function blob(group: Model, host: BasePart, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?, box: boolean?): Part
	local p = Instance.new("Part")
	p.Name = "Body_" .. host.Name
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if not box then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
	end
	p.CFrame = host.CFrame * offset
	local w = Instance.new("Weld")
	w.Part0 = host
	w.Part1 = p
	w.C0 = offset
	w.Parent = p
	p.Parent = group
	return p
end

-- Scale the rig to a target height, then hide the Roblox body.
function Mannequin.fit(model: Model, height: number)
	local _, size = model:GetBoundingBox()
	if size.Y > 0.1 then
		model:ScaleTo(model:GetScale() * height / size.Y)
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" and not d:FindFirstAncestor("Body") then
			d.Transparency = 1
		elseif d:IsA("Decal") then
			d.Transparency = 1 -- default face
		elseif d:IsA("Accessory") or d:IsA("Shirt") or d:IsA("Pants") or d:IsA("ShirtGraphic") then
			d:Destroy()
		end
	end
end

function Mannequin.dress(model: Model, spec: Spec): Model
	local old = model:FindFirstChild("Body")
	if old then
		old:Destroy()
	end
	Mannequin.fit(model, spec.height)
	local group = Instance.new("Model")
	group.Name = "Body"
	group.Parent = model

	local function part(name: string): BasePart
		local found = model:FindFirstChild(name)
		assert(found and found:IsA("BasePart"), "Mannequin: " .. model.Name .. " has no " .. name)
		return found
	end
	local build = spec.build or 1
	local cloth = Enum.Material.Fabric

	-- Head: smaller and oval, like a person rather than a Roblox head.
	local head = part("Head")
	local hs = head.Size
	local H = Vector3.new(hs.X * 0.6, hs.Y * 0.8, hs.Z * 0.7)
	local headOffset = CFrame.new(0, -hs.Y * 0.05, 0)
	blob(group, head, H, headOffset, spec.skin)
	blob(group, head, Vector3.new(H.X * 0.16, H.Y * 0.22, H.Z * 0.2), headOffset * CFrame.new(0, -H.Y * 0.02, -H.Z * 0.48), spec.skin) -- nose
	blob(group, head, Vector3.new(H.X * 0.55, H.Y * 0.5, H.Z * 0.55), headOffset * CFrame.new(0, -H.Y * 0.55, H.Z * 0.05), spec.skin) -- neck

	-- Hair cap and ponytail, or a helmet.
	if spec.helmet then
		blob(group, head, H * Vector3.new(1.16, 0.78, 1.16), headOffset * CFrame.new(0, H.Y * 0.2, H.Z * 0.02), spec.helmet, Enum.Material.CorrodedMetal)
		blob(group, head, Vector3.new(H.X * 0.14, H.Y * 0.5, H.Z * 0.1), headOffset * CFrame.new(0, H.Y * 0.02, -H.Z * 0.55), spec.helmet, Enum.Material.CorrodedMetal, true) -- nasal
		blob(group, head, Vector3.new(H.X * 1.2, H.Y * 0.5, H.Z * 0.9), headOffset * CFrame.new(0, -H.Y * 0.25, H.Z * 0.22), Color3.fromRGB(36, 32, 30), cloth) -- padded coif
	else
		blob(group, head, H * Vector3.new(1.06, 0.6, 1.06), headOffset * CFrame.new(0, H.Y * 0.24, H.Z * 0.04), spec.hair, cloth)
	end
	if spec.ponytail then
		local high = spec.ponytail == "high"
		local tieY = if high then H.Y * 0.42 else H.Y * 0.12
		local tie = headOffset * CFrame.new(0, tieY, H.Z * 0.45)
		blob(group, head, Vector3.new(H.X * 0.26, H.Y * 0.2, H.Z * 0.26), tie, spec.hair, cloth)
		local segments = if high then 3 else 5
		local cf = tie
		for i = 1, segments do
			local len = H.Y * (if high then 0.45 else 0.55)
			local w = H.X * (0.24 - i * 0.03)
			cf = cf * CFrame.Angles(math.rad(if i == 1 and high then -35 else -6), 0, 0) * CFrame.new(0, -len * 0.45, 0)
			blob(group, head, Vector3.new(math.max(w, H.X * 0.07), len, math.max(w * 0.8, H.X * 0.06)), cf * CFrame.new(0, 0, H.Z * 0.04), spec.hair, cloth)
			cf = cf * CFrame.new(0, -len * 0.45, 0)
		end
	end
	if spec.beard == "full" then
		blob(group, head, Vector3.new(H.X * 0.9, H.Y * 0.5, H.Z * 0.6), headOffset * CFrame.new(0, -H.Y * 0.3, -H.Z * 0.22), spec.hair, cloth)
		blob(group, head, Vector3.new(H.X * 0.5, H.Y * 0.08, H.Z * 0.12), headOffset * CFrame.new(0, -H.Y * 0.1, -H.Z * 0.47), spec.hair, cloth)
	elseif spec.beard == "french" then
		-- Moustache and a pointed chin beard; cheeks and jaw stay bare.
		blob(group, head, Vector3.new(H.X * 0.55, H.Y * 0.07, H.Z * 0.12), headOffset * CFrame.new(0, -H.Y * 0.12, -H.Z * 0.47), spec.hair, cloth)
		blob(group, head, Vector3.new(H.X * 0.3, H.Y * 0.32, H.Z * 0.22), headOffset * CFrame.new(0, -H.Y * 0.48, -H.Z * 0.36), spec.hair, cloth)
		blob(group, head, Vector3.new(H.X * 0.14, H.Y * 0.26, H.Z * 0.14), headOffset * CFrame.new(0, -H.Y * 0.68, -H.Z * 0.34), spec.hair, cloth)
	end

	-- Torso: chest, broad upper back, waist and pelvis.
	local ut = part("UpperTorso")
	local us = ut.Size
	blob(group, ut, Vector3.new(us.X * 0.95 * build, us.Y * 1.05, us.Z * 0.95), CFrame.new(0, us.Y * 0.05, 0), spec.shirt, cloth)
	blob(group, ut, Vector3.new(us.X * 0.85 * build, us.Y * 0.7, us.Z * 0.6), CFrame.new(0, us.Y * 0.18, us.Z * 0.22), spec.shirt, cloth) -- upper back
	local lt = part("LowerTorso")
	local ls = lt.Size
	blob(group, lt, Vector3.new(ls.X * 0.92, ls.Y * 1.5, ls.Z * 0.9), CFrame.new(0, ls.Y * 0.1, 0), spec.pants, cloth)
	if spec.sash then
		blob(group, lt, Vector3.new(ls.X * 1.0, ls.Y * 0.55, ls.Z * 0.98), CFrame.new(0, ls.Y * 0.45, 0), spec.sash, cloth)
	end

	-- Limbs: tapered forms that overlap at the joints.
	for _, side in { "Right", "Left" } do
		local ua = part(side .. "UpperArm")
		local la = part(side .. "LowerArm")
		local hand = part(side .. "Hand")
		blob(group, ua, ua.Size * Vector3.new(0.72 * build, 1.15, 0.72 * build), CFrame.new(0, ua.Size.Y * 0.05, 0), spec.shirt, cloth)
		blob(group, ua, ua.Size * Vector3.new(0.8 * build, 0.45, 0.8 * build), CFrame.new(0, ua.Size.Y * 0.38, 0), spec.shirt, cloth) -- deltoid
		blob(group, la, la.Size * Vector3.new(0.6, 1.12, 0.6), CFrame.new(), spec.skin)
		if spec.bracer and side == "Right" then
			blob(group, la, la.Size * Vector3.new(0.72, 0.6, 0.72), CFrame.new(0, -la.Size.Y * 0.1, 0), Color3.fromRGB(62, 48, 36), Enum.Material.Leather)
		end
		blob(group, hand, hand.Size * Vector3.new(0.6, 1.0, 0.75), CFrame.new(), spec.skin)

		local ul = part(side .. "UpperLeg")
		local ll = part(side .. "LowerLeg")
		local foot = part(side .. "Foot")
		blob(group, ul, ul.Size * Vector3.new(0.85, 1.15, 0.85), CFrame.new(0, ul.Size.Y * 0.05, 0), spec.pants, cloth)
		blob(group, ll, ll.Size * Vector3.new(0.7, 1.1, 0.72), CFrame.new(), spec.pants, cloth)
		blob(group, ll, ll.Size * Vector3.new(0.76, 0.6, 0.78), CFrame.new(0, -ll.Size.Y * 0.25, 0), spec.boots, Enum.Material.Leather)
		blob(group, foot, foot.Size * Vector3.new(0.75, 1.0, 1.25), CFrame.new(0, 0, -foot.Size.Z * 0.12), spec.boots, Enum.Material.Leather)
	end
	return group
end

-- Crone: the player. 1.83 m former steelworker, broad back, heavy right
-- forearm with a bracer, full beard, high dark ponytail, wide sash.
Mannequin.Crone = {
	height = 6.5,
	skin = Color3.fromRGB(176, 128, 98),
	shirt = Color3.fromRGB(92, 82, 68),
	pants = Color3.fromRGB(58, 52, 46),
	boots = Color3.fromRGB(40, 32, 26),
	hair = Color3.fromRGB(28, 22, 18),
	build = 1.12,
	beard = "full",
	ponytail = "high",
	sash = Color3.fromRGB(110, 40, 30),
	bracer = true,
} :: Spec

-- Vane: 2.9 m. Bare head, long ponytail, moustache and pointed French beard.
Mannequin.Vane = {
	height = 10.3,
	skin = Color3.fromRGB(150, 108, 82),
	shirt = Color3.fromRGB(48, 44, 42),
	pants = Color3.fromRGB(38, 34, 32),
	boots = Color3.fromRGB(30, 26, 22),
	hair = Color3.fromRGB(26, 20, 17),
	build = 1.2,
	beard = "french",
	ponytail = "long",
} :: Spec

-- Grell: the cave guard, about 2.3 m. Helmeted, padded and plated, no hair
-- showing, a short grey beard under the nasal bar.
Mannequin.Grell = {
	height = 8.2,
	skin = Color3.fromRGB(158, 118, 94),
	shirt = Color3.fromRGB(54, 48, 42),
	pants = Color3.fromRGB(44, 40, 36),
	boots = Color3.fromRGB(32, 28, 24),
	hair = Color3.fromRGB(120, 116, 110),
	build = 1.28,
	beard = "full",
	helmet = Color3.fromRGB(70, 66, 62),
} :: Spec

Mannequin.Specs = {
	Crone = Mannequin.Crone,
	Vane = Mannequin.Vane,
	Grell = Mannequin.Grell,
} :: { [string]: Spec }

return Mannequin
