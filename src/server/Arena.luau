--!strict
-- Grey-box arenas built at runtime: floor, a ring that closes the space,
-- pillars, spawn, moody lighting. "Cave" is Grell's hollow (rock ring and
-- roof); "Clearing" is Vane's jungle clearing (a ring of trunks under haze,
-- no roof). Both are stand-ins until the authored level art replaces them.

local Lighting = game:GetService("Lighting")

local Arena = {}

Arena.PlayerSpawn = CFrame.lookAt(Vector3.new(0, 3.5, 24), Vector3.new(0, 3.5, 0))
Arena.EnemySpawn = CFrame.lookAt(Vector3.new(0, 0, -12), Vector3.new(0, 0, 10))
local RADIUS = 58

local function part(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		(p :: any)[k] = v
	end
	return p
end

export type Kind = "Cave" | "Clearing"

function Arena.build(kind: Kind?): Folder
	local old = workspace:FindFirstChild("Arena")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "Arena"
	local clearing = kind == "Clearing"

	part({
		Name = "Floor",
		Size = Vector3.new(RADIUS * 2 + 20, 1, RADIUS * 2 + 20),
		CFrame = CFrame.new(0, -0.4, 0),
		Material = if clearing then Enum.Material.Mud else Enum.Material.Slate,
		Color = if clearing then Color3.fromRGB(62, 58, 46) else Color3.fromRGB(70, 66, 62),
		Parent = folder,
	})

	-- Rock ring: tall leaning slabs so the arena reads as a cave hollow.
	local rng = Random.new(if clearing then 11 else 7)
	local count = 28
	for i = 1, count do
		local a = (i / count) * math.pi * 2
		local h = rng:NextNumber(28, 46)
		local pos = Vector3.new(math.cos(a) * RADIUS, h / 2 - 2, math.sin(a) * RADIUS)
		part({
			Name = if clearing then "Thicket" else "Rock",
			Size = Vector3.new(rng:NextNumber(12, 18), h, rng:NextNumber(8, 12)),
			CFrame = CFrame.lookAt(pos, Vector3.new(0, pos.Y, 0))
				* CFrame.Angles(math.rad(rng:NextNumber(-8, 4)), 0, math.rad(rng:NextNumber(-6, 6))),
			Material = if clearing then Enum.Material.LeafyGrass else Enum.Material.Rock,
			Color = if clearing then Color3.fromRGB(34, 44, 30) else Color3.fromRGB(58, 55, 52),
			Parent = folder,
		})
	end
	if clearing then
		-- Trunks inside the thicket wall for depth; the duel line stays open.
		for i = 1, 16 do
			local a = (i / 16) * math.pi * 2 + rng:NextNumber(-0.12, 0.12)
			local r = rng:NextNumber(RADIUS - 16, RADIUS - 7)
			local h = rng:NextNumber(44, 64)
			local w = rng:NextNumber(3.5, 6.5)
			part({
				Name = "Trunk",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(h, w, w),
				CFrame = CFrame.new(math.cos(a) * r, h / 2 - 1, math.sin(a) * r)
					* CFrame.Angles(math.rad(rng:NextNumber(-4, 4)), 0, math.rad(90 + rng:NextNumber(-4, 4))),
				Material = Enum.Material.Wood,
				Color = Color3.fromRGB(52, 42, 34),
				Parent = folder,
			})
		end
	end

	-- A few broken pillars for depth and camera parallax, kept off the duel line.
	for _, p in { Vector3.new(-30, 0, -20), Vector3.new(32, 0, -8), Vector3.new(-26, 0, 30), Vector3.new(28, 0, 34) } do
		local h = rng:NextNumber(9, 20)
		part({
			Name = "Pillar",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(h, 5, 5),
			CFrame = CFrame.new(p + Vector3.new(0, h / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			Material = Enum.Material.Cobblestone,
			Color = Color3.fromRGB(88, 84, 78),
			Parent = folder,
		})
	end

	-- Torches give the fight warm key light against the cold ambient.
	for _, p in { Vector3.new(-14, 7, -26), Vector3.new(14, 7, -26), Vector3.new(-20, 7, 18), Vector3.new(20, 7, 18) } do
		local post = part({
			Name = "Torch",
			Size = Vector3.new(0.6, 7, 0.6),
			CFrame = CFrame.new(p - Vector3.new(0, 3.5, 0)),
			Material = Enum.Material.Wood,
			Color = Color3.fromRGB(60, 40, 25),
			Parent = folder,
		})
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 150, 70)
		light.Range = 30
		light.Brightness = 1.6
		light.Shadows = true
		light.Parent = post
		local fire = Instance.new("Fire")
		fire.Size = 3
		fire.Heat = 6
		fire.Parent = post
	end

	if clearing then
		-- Vane's cook fire: the one warm light in the clearing.
		local pot = part({
			Name = "CookFire",
			Size = Vector3.new(2.4, 1.2, 2.4),
			CFrame = CFrame.new(-18, 0.6, -24),
			Material = Enum.Material.CorrodedMetal,
			Color = Color3.fromRGB(60, 52, 46),
			Parent = folder,
		})
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromRGB(255, 158, 88)
		glow.Range = 36
		glow.Brightness = 2.2
		glow.Shadows = true
		glow.Parent = pot
		local flame = Instance.new("Fire")
		flame.Size = 4
		flame.Heat = 7
		flame.Parent = pot
		Arena.finish(folder)
		return folder
	end

	-- Cave roof: the fight happens in the guard's hollow, so no Roblox sky shows.
	part({
		Name = "Roof",
		Size = Vector3.new(RADIUS * 2 + 40, 6, RADIUS * 2 + 40),
		CFrame = CFrame.new(0, 46, 0),
		Material = Enum.Material.Rock,
		Color = Color3.fromRGB(46, 44, 42),
		Parent = folder,
	})
	for _ = 1, 14 do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = rng:NextNumber(12, RADIUS - 6)
		local h = rng:NextNumber(5, 14)
		part({
			Name = "Stalactite",
			Size = Vector3.new(rng:NextNumber(2, 4), h, rng:NextNumber(2, 4)),
			CFrame = CFrame.new(math.cos(a) * r, 43 - h / 2, math.sin(a) * r) * CFrame.Angles(rng:NextNumber(-0.2, 0.2), rng:NextNumber(0, 6), rng:NextNumber(-0.2, 0.2)),
			Material = Enum.Material.Rock,
			Color = Color3.fromRGB(52, 50, 47),
			Parent = folder,
		})
	end
	-- A shaft of cool light through a crack in the roof as the key light.
	local shaft = part({
		Name = "SkyCrack",
		Size = Vector3.new(4, 1, 4),
		CFrame = CFrame.new(-6, 42.5, -4),
		Transparency = 1,
		CanCollide = false,
		Parent = folder,
	})
	local spot = Instance.new("SpotLight")
	spot.Face = Enum.NormalId.Bottom
	spot.Angle = 50
	spot.Range = 60
	spot.Brightness = 4
	spot.Color = Color3.fromRGB(190, 205, 230)
	spot.Shadows = true
	spot.Parent = shaft
	Arena.finish(folder)
	return folder
end

-- Shared tail of every arena: hide the baseplate, add the spawn, parent it.
function Arena.finish(folder: Folder)
	local baseplate = workspace:FindFirstChild("Baseplate")
	if baseplate and baseplate:IsA("BasePart") then
		baseplate.Transparency = 1
		baseplate.CanCollide = false
	end

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "DuelSpawn"
	spawn.Anchored = true
	spawn.CanCollide = false
	spawn.Transparency = 1
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Size = Vector3.new(4, 1, 4)
	spawn.CFrame = Arena.PlayerSpawn - Vector3.new(0, 2.9, 0)
	spawn.Parent = folder

	folder.Parent = workspace
end

function Arena.setupLighting(kind: Kind?)
	local clearing = kind == "Clearing"
	Lighting.ClockTime = if clearing then 8.3 else 16.8
	Lighting.Brightness = if clearing then 2.6 else 2
	Lighting.Ambient = if clearing then Color3.fromRGB(52, 62, 64) else Color3.fromRGB(78, 80, 88)
	Lighting.OutdoorAmbient = if clearing then Color3.fromRGB(104, 122, 128) else Color3.fromRGB(110, 112, 120)
	Lighting.EnvironmentDiffuseScale = 0.4
	Lighting.EnvironmentSpecularScale = 0.6
	-- LightingStyle = Realistic and PrioritizeLightingQuality are set in default.project.json.
	local function ensure(className: string, name: string): Instance
		local inst = Lighting:FindFirstChild(name)
		if not inst then
			inst = Instance.new(className)
			inst.Name = name
			inst.Parent = Lighting
		end
		return inst :: Instance
	end
	local sky = ensure("Sky", "DuelSky") :: Sky
	sky.CelestialBodiesShown = false
	sky.StarCount = 0
	local atmo = ensure("Atmosphere", "DuelAtmosphere") :: Atmosphere
	atmo.Density = if clearing then 0.42 else 0.3 -- thick morning haze hides the sky over the clearing
	atmo.Haze = if clearing then 2.6 else 2
	atmo.Color = if clearing then Color3.fromRGB(168, 178, 170) else Color3.fromRGB(150, 150, 160)
	atmo.Decay = Color3.fromRGB(90, 80, 70)
	local cc = ensure("ColorCorrectionEffect", "DuelGrade") :: ColorCorrectionEffect
	cc.Contrast = 0.12
	cc.Saturation = -0.25
	cc.TintColor = Color3.fromRGB(255, 244, 232)
	local bloom = ensure("BloomEffect", "DuelBloom") :: BloomEffect
	bloom.Intensity = 0.6
	bloom.Threshold = 1.4
end

export type SwordKind = "Rusty" | "Broken" | "Great" | "Falchion"

-- Stand-in weapons. Rusty: Crone's longsword. Broken: what is left of it
-- after Vane (a hand of jagged blade). Great: Vane's Long Toll. Falchion:
-- Grell's broad guard blade. Any earlier "Sword" under the same character is
-- replaced.
function Arena.attachSword(hand: BasePart, kind: SwordKind): Model
	local owner = hand.Parent
	local previous = owner and owner:FindFirstChild("Sword")
	if previous then
		previous:Destroy()
	end
	local scaled = kind == "Great" or kind == "Falchion" -- boss weapons follow the boss's size
	local scale = hand.Size.Y / 0.3 -- R15 hand is ~0.3 studs tall at scale 1
	local s = if scaled then scale else 1
	local bladeLen = if kind == "Great"
		then 5.2 * scale
		elseif kind == "Falchion" then 3.3 * scale
		elseif kind == "Broken" then 1.3
		else 3.8
	local bladeWidth = if kind == "Great" then 0.7 * s elseif kind == "Falchion" then 0.62 * s else 0.32
	local rusty = kind == "Rusty" or kind == "Broken"
	local model = Instance.new("Model")
	model.Name = "Sword"
	model:SetAttribute("Kind", kind)

	local function piece(name: string, size: Vector3, offset: CFrame, color: Color3, mat: Enum.Material): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Color = color
		p.Material = mat
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.CFrame = hand.CFrame * offset
		local w = Instance.new("Weld")
		w.Part0 = hand
		w.Part1 = p
		w.C0 = offset
		w.Parent = p
		p.Parent = model
		return p
	end

	local grip = 0.9 * s
	piece("Grip", Vector3.new(0.22, 0.22, grip) * s, CFrame.new(0, -0.1 * s, 0), Color3.fromRGB(45, 30, 20), Enum.Material.Fabric)
	piece(
		"Guard",
		Vector3.new(1.1, 0.18, 0.22) * s,
		CFrame.new(0, -0.1 * s, -grip / 2),
		Color3.fromRGB(70, 60, 50),
		Enum.Material.Metal
	)
	local blade = piece(
		"Blade",
		Vector3.new(bladeWidth, 0.08 * s, bladeLen),
		CFrame.new(0, -0.1 * s, -grip / 2 - bladeLen / 2),
		if rusty then Color3.fromRGB(120, 72, 45) else Color3.fromRGB(95, 92, 90),
		if rusty then Enum.Material.CorrodedMetal else Enum.Material.Metal
	)
	if kind == "Broken" then
		-- The snapped edge: a skewed shard so the break reads at a glance.
		piece(
			"Shard",
			Vector3.new(0.2, 0.07, 0.5),
			CFrame.new(-0.06, -0.1, -grip / 2 - bladeLen - 0.16) * CFrame.Angles(0, math.rad(24), 0),
			Color3.fromRGB(132, 84, 54),
			Enum.Material.CorrodedMetal
		)
	end
	local tip = Instance.new("Attachment")
	tip.Name = "Tip"
	tip.Position = Vector3.new(0, 0, -bladeLen / 2)
	tip.Parent = blade
	local base = Instance.new("Attachment")
	base.Name = "Base"
	base.Position = Vector3.new(0, 0, bladeLen / 2)
	base.Parent = blade
	model.Parent = owner
	return model
end

-- Take the weapon out of a character's hand (Grell's cut).
function Arena.removeSword(character: Model)
	local sword = character:FindFirstChild("Sword")
	if sword then
		sword:Destroy()
	end
end

return Arena
