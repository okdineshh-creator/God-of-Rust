-- GOR: swap the imported GOR_Crone_v03 model in for the Crone in the scene (run in Edit mode after File > Import 3D).
-- The owner's Crone_v02 is not changed: it moves to ServerStorage. Same steps as vane2_setup.luau.
local SS = game:GetService("ServerStorage")
local new = workspace:FindFirstChild("GOR_Crone_v03")
assert(new, "import art/characters/GOR_Crone_v03.fbx first")
local old = workspace:FindFirstChild("Crone") or workspace:FindFirstChild("Crone_v02")
local out = {}
-- the FBX arrives 100x too big: 1 Blender metre must be 3.52832 studs
if new:GetScale() > 0.5 then new:ScaleTo(0.0352832) end
for _, d in new:GetDescendants() do
	if d:IsA("MeshPart") then
		d.Name = d.Name:gsub("^C3_", "Crone_")
		d.CanCollide = false; d.CanTouch = false; d.CanQuery = false; d.Anchored = false; d.CastShadow = true
		local sa = d:FindFirstChildOfClass("SurfaceAppearance")
		if sa and (d.Name == "Crone_Hair" or d.Name == "Crone_Brows" or d.Name == "Crone_Lashes" or d.Name == "Crone_Beard") then sa.AlphaMode = Enum.AlphaMode.Transparency end
		table.insert(out, d.Name .. (sa and (" SA " .. sa.ColorMap) or (" tex " .. d.TextureID)))
	end
end
local root = new:FindFirstChild("RootPart")
if root then root.Anchored = true; new.PrimaryPart = root end
if old then
	new:PivotTo(old:GetPivot())
	if old.Name == "Crone" then old.Name = "Crone_prev" end
	old.Parent = SS
end
new.Name = "Crone"
new:SetAttribute("GOR_StudsPerMetre", 3.52832)
local n = 0
for _, b in new:GetDescendants() do if b:IsA("Bone") then n += 1 end end
return "bones " .. n .. " (expect 58) | scale " .. new:GetScale() .. "\n" .. table.concat(out, "\n")
