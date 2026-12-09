
-- GOR trailer scene builder. Run in Studio Edit mode. Rebuilds workspace.GOR_Scene + terrain + lighting.
local RS = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local Kit = RS.GOR_Kit
local T = workspace.Terrain
local rng = Random.new(11)
local TAU = math.pi * 2
local log = {}

local old = workspace:FindFirstChild("GOR_Scene"); if old then old:Destroy() end
local scene = Instance.new("Folder"); scene.Name = "GOR_Scene"
local bp = workspace:FindFirstChild("Baseplate"); if bp then bp:Destroy() end
T:Clear()
task.wait()

---------------------------------------------------------------- terrain
local CLEAR_X, CLEAR_Z = 0, -10
local WATER_Y = -3
local function pathX(z) return 5 * math.sin(z / 38) end
local function smooth(a, b, x) local t = math.clamp((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t) end
local function riverX(z) return 60 + 6 * math.sin(z / 50) end
local function height(x, z)
	local n = math.noise(x / 37, z / 37, 3.1) * 3.2 + math.noise(x / 13, z / 13, 9.7) * 1.0
	local base = 1.4 + n
	local dPath = (z >= -12 and z < 190) and math.abs(x - pathX(z)) or 1e9
	local dClear = math.sqrt((x - CLEAR_X) ^ 2 + (z - CLEAR_Z) ^ 2)
	local flat = math.max(1 - smooth(4.5, 11, dPath), 1 - smooth(21, 31, dClear))
	local h = base * (1 - flat)
	local rx = x - riverX(z)
	if rx > -16 then
		local down = smooth(-16, 4, rx) * (1 - smooth(30, 46, rx))
		h = h * (1 - down) + (-9) * down
	end
	return h, flat, rx
end

local X0, X1, Z0, Z1, Y0, Y1 = -208, 248, -220, 228, -20, 12
local nx, ny, nz = (X1 - X0) / 4, (Y1 - Y0) / 4, (Z1 - Z0) / 4
local M = Enum.Material
local STRIP = 16
for sx = 0, nx - 1, STRIP do
	local w = math.min(STRIP, nx - sx)
	local mats, occs = table.create(w), table.create(w)
	for ix = 1, w do
		local x = X0 + (sx + ix - 1) * 4 + 2
		local mcol, ocol = table.create(ny), table.create(ny)
		for iy = 1, ny do mcol[iy] = table.create(nz); ocol[iy] = table.create(nz) end
		for iz = 1, nz do
			local z = Z0 + (iz - 1) * 4 + 2
			local h, flat, rx = height(x, z)
			local mat
			local n2 = math.noise(x / 21, z / 21, 5.5)
			if rx > -6 and rx < 36 and h < WATER_Y + 1.5 then
				mat = (n2 > 0.1) and M.Rock or M.Sand
			elseif rx > -16 and rx < 46 and h < 0.5 then
				mat = M.Mud
			elseif flat > 0.45 then
				mat = (n2 > 0.28) and M.Ground or M.Mud
			else
				if n2 > 0.3 then mat = M.Ground elseif n2 < -0.38 then mat = M.Mud else mat = M.LeafyGrass end
			end
			for iy = 1, ny do
				local y0 = Y0 + (iy - 1) * 4
				local occ = math.clamp((h - y0) / 4, 0, 1)
				if occ > 0.02 then
					mcol[iy][iz] = mat; ocol[iy][iz] = occ
					if occ < 0.5 and y0 < WATER_Y then
						local wocc = math.clamp((WATER_Y - y0) / 4, 0, 1)
						if wocc > occ then mcol[iy][iz] = M.Water; ocol[iy][iz] = wocc end
					end
				elseif y0 < WATER_Y and rx > -20 and rx < 50 then
					mcol[iy][iz] = M.Water; ocol[iy][iz] = math.clamp((WATER_Y - y0) / 4, 0, 1)
				else
					mcol[iy][iz] = M.Air; ocol[iy][iz] = 0
				end
			end
		end
		mats[ix] = mcol; occs[ix] = ocol
	end
	local xa = X0 + sx * 4
	T:WriteVoxels(Region3.new(Vector3.new(xa, Y0, Z0), Vector3.new(xa + w * 4, Y1, Z1)), 4, mats, occs)
	task.wait()
end
T:SetMaterialColor(M.LeafyGrass, Color3.fromRGB(46, 58, 30))
T:SetMaterialColor(M.Grass, Color3.fromRGB(52, 66, 34))
T:SetMaterialColor(M.Mud, Color3.fromRGB(48, 38, 30))
T:SetMaterialColor(M.Ground, Color3.fromRGB(62, 50, 36))
T:SetMaterialColor(M.Rock, Color3.fromRGB(70, 72, 68))
T:SetMaterialColor(M.Sand, Color3.fromRGB(96, 86, 68))
T.WaterColor = Color3.fromRGB(26, 44, 40); T.WaterTransparency = 0.55; T.WaterReflectance = 0.35
T.WaterWaveSize = 0.06; T.WaterWaveSpeed = 7
pcall(function() T.Decoration = false end)

local rp = RaycastParams.new(); rp.FilterType = Enum.RaycastFilterType.Include; rp.FilterDescendantsInstances = { T }; rp.IgnoreWater = true
local function groundY(x, z)
	local r = workspace:Raycast(Vector3.new(x, 60, z), Vector3.new(0, -120, 0), rp)
	return r and r.Position.Y or (height(x, z))
end
table.insert(log, string.format("ground at path %.2f clearing %.2f forest %.2f", groundY(pathX(40), 40), groundY(0, -10), groundY(-60, 40)))

---------------------------------------------------------------- placement helpers
local function folder(name) local f = Instance.new("Folder"); f.Name = name; f.Parent = scene; return f end
local function place(parent, name, x, z, o)
	o = o or {}
	local src = Kit[name]; local p = src:Clone()
	local s = o.s or 1
	if s ~= 1 then p.Size = src.Size * s; p.PivotOffset = CFrame.new(src.PivotOffset.Position * s) end
	local y = (o.y or groundY(x, z)) + (o.dy or 0)
	p:PivotTo(CFrame.new(x, y, z) * CFrame.Angles(0, o.yaw or rng:NextNumber(0, TAU), 0) * CFrame.Angles(o.tx or 0, 0, o.tz or 0))
	if o.shadow ~= nil then p.CastShadow = o.shadow end
	p.Parent = parent
	return p
end
local function freeSpot(x, z, pathClear)
	local h, flat, rx = height(x, z)
	if flat > (pathClear or 0.05) then return false end
	if rx > -15 and rx < 45 then return false end
	return true
end

---------------------------------------------------------------- big trees + canopy
local fTrees, fCanopy = folder("Trees"), folder("Canopy")
local trees = {}
local function addTree(x, z, s, yaw)
	for _, t in ipairs(trees) do if (t.x - x) ^ 2 + (t.z - z) ^ 2 < 24 ^ 2 then return false end end
	local name = (rng:NextNumber() < 0.55) and "Trunk_Buttress_1" or "Trunk_Buttress_2"
	place(fTrees, name, x, z, { s = s, yaw = yaw, dy = -0.8 })
	table.insert(trees, { x = x, z = z, s = s })
	return true
end
for _, h in ipairs({ { -21, 36, 1.0 }, { 19, 58, 1.15 }, { -33, -22, 1.2 }, { 29, -34, 1.05 }, { -10, -52, 1.3 }, { 16, -58, 0.95 }, { -24, 84, 1.1 }, { 22, 104, 1.0 }, { -44, 12, 0.9 }, { 38, 14, 0.85 } }) do
	addTree(h[1], h[2], h[3])
end
local tries = 0
while #trees < 58 and tries < 4000 do
	tries += 1
	local a, r = rng:NextNumber(0, TAU), rng:NextNumber(38, 190)
	local x, z = CLEAR_X + math.cos(a) * r, CLEAR_Z + math.sin(a) * r * 1.05
	if x > X0 + 16 and x < X1 - 16 and z > Z0 + 16 and z < Z1 - 16 and freeSpot(x, z) and math.abs(x - pathX(z)) > 15 then
		addTree(x, z, rng:NextNumber(0.75, 1.35))
	end
end
task.wait()
local nCanopy = 0
for i, t in ipairs(trees) do
	local top = 58 * t.s
	for k = 1, rng:NextInteger(3, 5) do
		local a, r = rng:NextNumber(0, TAU), rng:NextNumber(3, 17)
		local nm = (rng:NextNumber() < 0.5) and "pachira_aquatica_01_leaves_c" or "pachira_aquatica_01_leaves_d"
		local s = rng:NextNumber(6.5, 10)
		place(fCanopy, nm, t.x + math.cos(a) * r, t.z + math.sin(a) * r, { s = s, y = top - rng:NextNumber(16, 34), tx = rng:NextNumber(-0.25, 0.25), tz = rng:NextNumber(-0.25, 0.25), shadow = true })
		nCanopy += 1
	end
	if i % 8 == 0 then task.wait() end
end
-- canopy fill between trees and over the clearing edge
for i = 1, 70 do
	local a, r = rng:NextNumber(0, TAU), rng:NextNumber(20, 170)
	local x, z = CLEAR_X + math.cos(a) * r, CLEAR_Z + math.sin(a) * r
	local _, _, rx = height(x, z)
	if not (rx > -4 and rx < 34) then
		local nm = (rng:NextNumber() < 0.5) and "pachira_aquatica_01_leaves_c" or "pachira_aquatica_01_leaves_d"
		place(fCanopy, nm, x, z, { s = rng:NextNumber(7, 11), y = rng:NextNumber(34, 52), tx = rng:NextNumber(-0.3, 0.3), tz = rng:NextNumber(-0.3, 0.3), shadow = true })
		nCanopy += 1
	end
	if i % 20 == 0 then task.wait() end
end

---------------------------------------------------------------- vines
local fVines = folder("Vines")
for i = 1, 34 do
	local t = trees[rng:NextInteger(1, #trees)]
	local a, r = rng:NextNumber(0, TAU), rng:NextNumber(7, 15)
	local nm = (rng:NextNumber() < 0.5) and "Vine_1" or "Vine_2"
	local s = rng:NextNumber(0.9, 1.5)
	place(fVines, nm, t.x + math.cos(a) * r, t.z + math.sin(a) * r, { s = s, y = rng:NextNumber(5, 16), tx = rng:NextNumber(-0.05, 0.05) })
end
task.wait()

---------------------------------------------------------------- mid storey: small trees in groups
local fMid = folder("SmallTrees")
local nMid = 0
local function smallTree(x, z, s)
	local yaw = rng:NextNumber(0, TAU)
	local gy = groundY(x, z) - 0.3
	place(fMid, "pachira_aquatica_01_bark_d", x, z, { s = s, yaw = yaw, y = gy })
	place(fMid, "pachira_aquatica_01_leaves_d", x, z, { s = s * 1.15, yaw = yaw, y = gy + 2.4 * s, shadow = true })
	place(fMid, "pachira_aquatica_01_leaves_c", x + rng:NextNumber(-1, 1) * s, z + rng:NextNumber(-1, 1) * s, { s = s * 1.2, y = gy + 4.6 * s, shadow = true })
	nMid += 1
end
for g = 1, 30 do
	local a, r = rng:NextNumber(0, TAU), rng:NextNumber(30, 130)
	local cx, cz = CLEAR_X + math.cos(a) * r, CLEAR_Z + math.sin(a) * r
	for k = 1, rng:NextInteger(2, 4) do
		local x, z = cx + rng:NextNumber(-9, 9), cz + rng:NextNumber(-9, 9)
		if freeSpot(x, z) and math.abs(x - pathX(z)) > 9 then smallTree(x, z, rng:NextNumber(1.8, 3.6)) end
	end
	if g % 6 == 0 then task.wait() end
end

---------------------------------------------------------------- understory
local fUnder = folder("Understory")
local ferns = { "fern_02_a", "fern_02_b", "fern_02_c" }
local broad = { "calathea_orbifolia_01_a", "calathea_orbifolia_01_b", "anthurium_botany_01_a", "anthurium_botany_01_c" }
local nUnder = 0
local function cluster(cx, cz, n, spread, pathClear)
	for k = 1, n do
		local x, z = cx + rng:NextNumber(-spread, spread), cz + rng:NextNumber(-spread, spread)
		if freeSpot(x, z, pathClear or 0.3) then
			local r = rng:NextNumber()
			if r < 0.55 then place(fUnder, ferns[rng:NextInteger(1, 3)], x, z, { s = rng:NextNumber(1.0, 2.1), dy = -0.15 })
			elseif r < 0.9 then place(fUnder, broad[rng:NextInteger(1, 4)], x, z, { s = rng:NextNumber(1.1, 2.2), dy = -0.12 })
			else place(fUnder, "shrub_03_a", x, z, { s = rng:NextNumber(2, 4), dy = -0.2 }) end
			nUnder += 1
		end
	end
end
-- along both path edges
for z = -8, 150, 5 do
	for side = -1, 1, 2 do
		cluster(pathX(z) + side * rng:NextNumber(9.5, 15), z + rng:NextNumber(-2, 2), rng:NextInteger(2, 4), 3, 0.5)
	end
	if z % 30 == 2 then task.wait() end
end
-- ring around clearing
for i = 1, 44 do
	local a = i / 44 * TAU
	local r = rng:NextNumber(28, 36)
	cluster(CLEAR_X + math.cos(a) * r, CLEAR_Z + math.sin(a) * r, rng:NextInteger(2, 5), 3.5, 0.5)
end
task.wait()
-- tree bases
for i, t in ipairs(trees) do
	if (t.x ^ 2 + (t.z + 10) ^ 2) < 120 ^ 2 then
		for k = 1, 2 do
			local a = rng:NextNumber(0, TAU)
			cluster(t.x + math.cos(a) * 11 * t.s, t.z + math.sin(a) * 11 * t.s, rng:NextInteger(2, 4), 3, 0.4)
		end
	end
	if i % 10 == 0 then task.wait() end
end
-- random forest floor
for i = 1, 90 do
	local a, r = rng:NextNumber(0, TAU), rng:NextNumber(30, 120)
	cluster(CLEAR_X + math.cos(a) * r, CLEAR_Z + math.sin(a) * r, rng:NextInteger(2, 5), 4, 0.3)
	if i % 30 == 0 then task.wait() end
end

---------------------------------------------------------------- rocks, fallen tree, stumps
local fRocks = folder("Rocks")
local rocks = { "rock_moss_set_01_rock01", "rock_moss_set_01_rock03", "rock_moss_set_01_rock04", "rock_moss_set_01_rock06" }
for _, r in ipairs({ { -27, 4, 1.0 }, { 24, -2, 0.8 }, { 40, 30, 1.3 }, { 44, -12, 1.1 }, { -15, 62, 0.9 }, { 13, 28, 0.6 }, { -38, -44, 1.4 }, { 46, 60, 1.2 }, { 42, -50, 1.0 }, { -52, 70, 1.3 }, { 34, 92, 0.9 }, { -20, -30, 0.7 } }) do
	place(fRocks, rocks[rng:NextInteger(1, 4)], r[1], r[2], { s = r[3], dy = -1.1 * r[3] })
end
local fProps = folder("Props")
place(fProps, "root_cluster_01", -19, 16, { s = 1.25, yaw = math.rad(20), dy = -0.6 })
place(fProps, "dead_tree_trunk", -31, 21, { s = 3.0, yaw = math.rad(20), dy = -0.4 })
place(fProps, "tree_stump_01", -1, -15.5, { s = 1.3, yaw = 0.4, dy = -0.25 }).Name = "VaneSeat"
place(fProps, "tree_stump_01", 27, 44, { s = 1.6, dy = -0.3 })
place(fProps, "dead_tree_trunk", 14, 70, { s = 2.2, yaw = math.rad(-65), dy = -0.3 })

---------------------------------------------------------------- shrine, pot, fire
place(fProps, "Shrine_Beam", 0, -27, { yaw = 0, dy = -0.5 })
place(fProps, "Shrine_Tokens", 0, -27, { yaw = 0, y = 10.6 })
local POT = Vector3.new(5.5, 0, -8)
place(fProps, "Fire_Logs", POT.X, POT.Z, { yaw = 0.6, dy = -0.1 })
place(fProps, "Pot_Riveted", POT.X, POT.Z, { yaw = 0.3, dy = 0.75 })
place(fProps, "Pot_Stew", POT.X, POT.Z, { yaw = 0, y = groundY(POT.X, POT.Z) + 2.75, s = 0.9 })

local gy = groundY(POT.X, POT.Z)
local firePart = Instance.new("Part"); firePart.Name = "FireEmitter"; firePart.Anchored = true; firePart.CanCollide = false; firePart.Transparency = 1
firePart.Size = Vector3.new(2.2, 0.4, 2.2); firePart.CFrame = CFrame.new(POT.X, gy + 0.7, POT.Z); firePart.Parent = fProps
local function emitter(name, props) local e = Instance.new("ParticleEmitter"); e.Name = name; for k, v in pairs(props) do e[k] = v end; e.Parent = firePart; return e end
emitter("Flame", { Texture = "rbxasset://textures/particles/fire_main.dds", Rate = 46, Lifetime = NumberRange.new(0.45, 0.9), Speed = NumberRange.new(2.2, 4.2), SpreadAngle = Vector2.new(14, 14),
	Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.3), NumberSequenceKeypoint.new(0.5, 0.9), NumberSequenceKeypoint.new(1, 0.15) }),
	Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(0.6, 0.6), NumberSequenceKeypoint.new(1, 1) }),
	Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 196, 110)), ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 120, 40)), ColorSequenceKeypoint.new(1, Color3.fromRGB(160, 40, 10)) }),
	LightEmission = 0.85, LightInfluence = 0, Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-70, 70), Acceleration = Vector3.new(0, 2.5, 0), EmissionDirection = Enum.NormalId.Top, Brightness = 2.2 })
emitter("Embers", { Texture = "rbxasset://textures/particles/sparkles_main.dds", Rate = 9, Lifetime = NumberRange.new(1.4, 3.2), Speed = NumberRange.new(3, 7), SpreadAngle = Vector2.new(22, 22),
	Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.11), NumberSequenceKeypoint.new(1, 0.03) }),
	Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(0.7, 0.3), NumberSequenceKeypoint.new(1, 1) }),
	Color = ColorSequence.new(Color3.fromRGB(255, 150, 60)), LightEmission = 1, LightInfluence = 0, Acceleration = Vector3.new(0.6, 1.5, 0.2), Drag = 0.6, Brightness = 4 })
emitter("Smoke", { Texture = "rbxasset://textures/particles/smoke_main.dds", Rate = 7, Lifetime = NumberRange.new(4, 7), Speed = NumberRange.new(2, 3.4), SpreadAngle = Vector2.new(8, 8),
	Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 6.5) }),
	Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.15, 0.86), NumberSequenceKeypoint.new(1, 1) }),
	Color = ColorSequence.new(Color3.fromRGB(88, 86, 82)), LightEmission = 0, LightInfluence = 1, Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-20, 20), Acceleration = Vector3.new(0.5, 0.6, 0.1), Drag = 0.2 })
local fl = Instance.new("PointLight"); fl.Name = "FireLight"; fl.Color = Color3.fromRGB(255, 150, 72); fl.Brightness = 5; fl.Range = 34; fl.Shadows = true; fl.Parent = firePart
local glow = Instance.new("Part"); glow.Name = "FireFill"; glow.Anchored = true; glow.CanCollide = false; glow.Transparency = 1; glow.Size = Vector3.new(0.5, 0.5, 0.5)
glow.CFrame = CFrame.new(POT.X - 1.5, gy + 3.2, POT.Z + 2); glow.Parent = fProps
local fl2 = Instance.new("PointLight"); fl2.Name = "FireFillLight"; fl2.Color = Color3.fromRGB(255, 130, 60); fl2.Brightness = 1.2; fl2.Range = 46; fl2.Shadows = false; fl2.Parent = glow

---------------------------------------------------------------- cart ruts + puddles
local fRuts = folder("Ruts")
for z = -4, 150, 3 do
	for side = -1, 1, 2 do
		local x0, x1 = pathX(z) + side * 2.3, pathX(z + 3) + side * 2.3
		local a, b = Vector3.new(x0, groundY(x0, z) - 0.02, z), Vector3.new(x1, groundY(x1, z + 3) - 0.02, z + 3)
		local p = Instance.new("Part"); p.Anchored = true; p.CanCollide = false; p.Material = Enum.Material.Mud; p.Color = Color3.fromRGB(30, 24, 20)
		p.Size = Vector3.new(rng:NextNumber(0.8, 1.15), 0.16, (b - a).Magnitude + 0.5); p.CFrame = CFrame.lookAt((a + b) / 2, b); p.CastShadow = false; p.Parent = fRuts
	end
end
for _, pd in ipairs({ { 1.8, 22, 3.4, 5.2 }, { -2.6, 47, 2.6, 4.4 }, { 6.5, 71, 3.0, 6.0 }, { -3, 4, 4.2, 3.2 }, { 8, -14, 3.6, 2.8 } }) do
	local x, z = pd[1] + (pd[2] > -4 and pathX(pd[2]) or 0), pd[2]
	local p = Instance.new("Part"); p.Shape = Enum.PartType.Cylinder; p.Anchored = true; p.CanCollide = false; p.Material = Enum.Material.SmoothPlastic
	p.Color = Color3.fromRGB(16, 20, 20); p.Reflectance = 0.42; p.Transparency = 0.15; p.CastShadow = false
	p.Size = Vector3.new(0.12, pd[3] * 2, pd[4] * 2); p.CFrame = CFrame.new(x, groundY(x, z) + 0.03, z) * CFrame.Angles(0, rng:NextNumber(0, 3), math.rad(90)); p.Name = "Puddle"; p.Parent = fRuts
end

---------------------------------------------------------------- mist + motes
local fx = Instance.new("Part"); fx.Name = "MistVolume"; fx.Anchored = true; fx.CanCollide = false; fx.Transparency = 1; fx.Size = Vector3.new(150, 1, 190); fx.CFrame = CFrame.new(0, 2.5, 30); fx.Parent = fProps
local mist = Instance.new("ParticleEmitter"); mist.Name = "Mist"; mist.Texture = "rbxasset://textures/particles/smoke_main.dds"; mist.Rate = 16; mist.Lifetime = NumberRange.new(14, 22)
mist.Speed = NumberRange.new(0.2, 0.7); mist.SpreadAngle = Vector2.new(180, 180); mist.Rotation = NumberRange.new(0, 360); mist.RotSpeed = NumberRange.new(-4, 4)
mist.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 12), NumberSequenceKeypoint.new(1, 22) })
mist.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.25, 0.94), NumberSequenceKeypoint.new(0.75, 0.94), NumberSequenceKeypoint.new(1, 1) })
mist.Color = ColorSequence.new(Color3.fromRGB(170, 186, 184)); mist.LightEmission = 0.05; mist.LightInfluence = 1; mist.Acceleration = Vector3.new(0.05, 0, 0.03); mist.Parent = fx
local fx2 = Instance.new("Part"); fx2.Name = "MoteVolume"; fx2.Anchored = true; fx2.CanCollide = false; fx2.Transparency = 1; fx2.Size = Vector3.new(70, 16, 110); fx2.CFrame = CFrame.new(4, 9, 22); fx2.Parent = fProps
local motes = Instance.new("ParticleEmitter"); motes.Name = "Motes"; motes.Texture = "rbxasset://textures/particles/sparkles_main.dds"; motes.Rate = 26; motes.Lifetime = NumberRange.new(6, 10)
motes.Speed = NumberRange.new(0.1, 0.5); motes.SpreadAngle = Vector2.new(180, 180); motes.Size = NumberSequence.new(0.05)
motes.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.45), NumberSequenceKeypoint.new(0.7, 0.45), NumberSequenceKeypoint.new(1, 1) })
motes.Color = ColorSequence.new(Color3.fromRGB(230, 226, 200)); motes.LightEmission = 0.4; motes.LightInfluence = 1; motes.Acceleration = Vector3.new(0.03, -0.04, 0); motes.Parent = fx2

scene.Parent = workspace
task.wait()

---------------------------------------------------------------- characters
local function prep(m)
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then d.CanCollide = false; d.CanTouch = false; d.CanQuery = false; d.Anchored = (d.Name == "RootPart"); d.Massless = true end
	end
end
local crone, vane = workspace.Crone_v02, workspace.Vane
prep(crone); prep(vane)
crone:PivotTo(CFrame.new(pathX(40), groundY(pathX(40), 40), 40))
vane:PivotTo(CFrame.new(-1, groundY(-1, -12), -12) * CFrame.Angles(0, math.pi, 0))

---------------------------------------------------------------- lighting
local stash = RS:FindFirstChild("GOR_Unused") or Instance.new("Folder"); stash.Name = "GOR_Unused"; stash.Parent = RS
for _, c in ipairs(Lighting:GetChildren()) do if c.Name == "GOR_NightSky" then c.Parent = stash end end
for _, n in ipairs({ "GOR_DuskSky" }) do local o = Lighting:FindFirstChild(n); if o then o:Destroy() end end
local sky = Instance.new("Sky"); sky.Name = "GOR_DuskSky"; sky.StarCount = 0; sky.MoonAngularSize = 0; sky.SunAngularSize = 9; sky.CelestialBodiesShown = true; sky.Parent = Lighting
local clouds = T:FindFirstChildOfClass("Clouds") or Instance.new("Clouds"); clouds.Cover = 0.78; clouds.Density = 0.62; clouds.Color = Color3.fromRGB(168, 172, 176); clouds.Parent = T
pcall(function() Lighting.LightingStyle = Enum.LightingStyle.Realistic end)
pcall(function() Lighting.PrioritizeLightingQuality = true end)
Lighting.GeographicLatitude = 8
Lighting.ClockTime = 7.25
local sd = Lighting:GetSunDirection()
if sd.X < 0 then Lighting.ClockTime = 16.75; sd = Lighting:GetSunDirection() end
table.insert(log, string.format("sun dir %.2f %.2f %.2f clock %.2f", sd.X, sd.Y, sd.Z, Lighting.ClockTime))
Lighting.Brightness = 2.6; Lighting.ExposureCompensation = 0.25
Lighting.Ambient = Color3.fromRGB(34, 42, 44); Lighting.OutdoorAmbient = Color3.fromRGB(70, 84, 90)
Lighting.ColorShift_Top = Color3.fromRGB(255, 220, 178); Lighting.ColorShift_Bottom = Color3.fromRGB(40, 52, 50)
Lighting.EnvironmentDiffuseScale = 0.7; Lighting.EnvironmentSpecularScale = 0.8; Lighting.ShadowSoftness = 0.2; Lighting.GlobalShadows = true
local at = Lighting:FindFirstChild("GOR_Atmosphere"); if at then at.Density = 0.44; at.Offset = 0.12; at.Color = Color3.fromRGB(158, 176, 178); at.Decay = Color3.fromRGB(78, 98, 100); at.Glare = 0.35; at.Haze = 2.4 end
local cc = Lighting:FindFirstChild("GOR_ColorCorrection"); if cc then cc.Brightness = 0; cc.Contrast = 0.14; cc.Saturation = -0.16; cc.TintColor = Color3.fromRGB(236, 246, 250) end
local bl = Lighting:FindFirstChild("GOR_Bloom"); if bl then bl.Intensity = 0.55; bl.Size = 28; bl.Threshold = 1.5 end
local sr = Lighting:FindFirstChild("GOR_SunRays"); if sr then sr.Intensity = 0.11; sr.Spread = 0.7 end
local dof = Lighting:FindFirstChild("GOR_DepthOfField"); if dof then dof.Enabled = false end
pcall(function() settings().Rendering.QualityLevel = Enum.QualityLevel.Level21 end)
pcall(function() settings().Rendering.EditQualityLevel = Enum.QualityLevel.Level21 end)

table.insert(log, string.format("trees %d canopy %d smalltrees %d understory %d", #trees, nCanopy, nMid, nUnder))
return table.concat(log, "\n")
