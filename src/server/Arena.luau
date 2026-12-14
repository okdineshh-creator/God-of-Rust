--!strict
-- The Low Gate and the toll keeper's clearing share a flat fighting lane,
-- a solid perimeter and the same spawn points for retried encounters.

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
		local h = if clearing then rng:NextNumber(28,46) else rng:NextNumber(50,56)
		local pos = Vector3.new(math.cos(a) * RADIUS, h / 2 - 2, math.sin(a) * RADIUS)
		part({
			Name = if clearing then "Thicket" else "Rock",
			Size = Vector3.new(rng:NextNumber(16, 20), h, rng:NextNumber(8, 12)),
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

	-- Keep dodges on the fighting floor, clear of the decorative arches.
	-- These low curbs sit below the lens even at the arena edge.
	for i=1,36 do
		part({
			Name="OuterPlinth", Size=Vector3.new(7.6,3.45,1.35),
			CFrame=CFrame.Angles(0,math.rad(i*10),0)*CFrame.new(0,1.5,-39.6),
			Material=Enum.Material.Basalt, Color=Color3.fromRGB(47,47,45),
			Transparency=if clearing then 1 else .09, CastShadow=false, Parent=folder,
		})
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

		local fire = Instance.new("Fire")
		fire.Size = 3
		fire.Heat = 6
		local socket = Instance.new("Attachment")
		socket.Position = Vector3.new(0, 3.5, 0)
		socket.Parent = post
		light.Parent = socket
		fire.Parent = socket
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
	spot.Angle = 62
	spot.Range = 60
	spot.Brightness = 5.2
	spot.Color = Color3.fromRGB(190, 205, 230)
	spot.Shadows = true
	spot.Parent = shaft
	require(script.Parent.LowGate)(folder)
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

	require(script.Parent.Valley)(folder,folder:FindFirstChild("Thicket")~=nil)
	folder.Parent = workspace
end

function Arena.setupLighting(kind: Kind?)
	local clearing = kind == "Clearing"
	Lighting.ClockTime = if clearing then 8.3 else 16.8
	Lighting.Brightness = if clearing then 2.6 else 2
	Lighting.Ambient = if clearing then Color3.fromRGB(65, 73, 79) else Color3.fromRGB(81, 85, 98)
	Lighting.OutdoorAmbient = if clearing then Color3.fromRGB(104, 122, 128) else Color3.fromRGB(110, 112, 120)
	Lighting.EnvironmentDiffuseScale = if clearing then .76 else .52
	Lighting.ShadowSoftness = if clearing then .36 else .25
	Lighting.ExposureCompensation = if clearing then -.19 else -.035
	Lighting.EnvironmentSpecularScale = 1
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
	sky.CelestialBodiesShown = clearing
	local rays=ensure("SunRaysEffect","Dawn") :: SunRaysEffect
	rays.Enabled,rays.Intensity,rays.Spread=clearing,.085,.87
	local defaultBloom=Lighting:FindFirstChild("Bloom")
	if defaultBloom and defaultBloom:IsA("BloomEffect") then defaultBloom.Enabled=false end
	sky.StarCount = 0
	local atmo = ensure("Atmosphere", "DuelAtmosphere") :: Atmosphere
	atmo.Density = if clearing then .343 else .29
	atmo.Haze = if clearing then 2.1 else 1.8
	atmo.Glare=if clearing then .22 else 0
	atmo.Color = if clearing then Color3.fromRGB(210, 200, 169) else Color3.fromRGB(150, 150, 160)
	atmo.Decay = Color3.fromRGB(90, 80, 70)
	local cc = ensure("ColorCorrectionEffect", "DuelGrade") :: ColorCorrectionEffect
	cc.Contrast = if clearing then .075 else .089
	cc.Saturation = if clearing then -.018 else -.075
	cc.TintColor = Color3.fromRGB(248, 247, 242)
	local bloom = ensure("BloomEffect", "DuelBloom") :: BloomEffect
	bloom.Size=26
	bloom.Intensity = .27
	bloom.Threshold = 1.4
end

return Arena
