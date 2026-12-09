-- GOR: swap the imported GOR_Vane_v02 model in for the v01 Vane (run in Edit mode after File > Import).
local old = workspace:FindFirstChild("Vane")
local new = workspace:FindFirstChild("GOR_Vane_v02")
assert(new, "import GOR_Vane_v02.fbx first")
local out = {}
if new:GetScale() > 0.5 then new:ScaleTo(old and old:GetScale() or 0.054914120584726334) end
for _, d in new:GetDescendants() do
	if d:IsA("MeshPart") then
		d.Name = d.Name:gsub("^V2_", "Vane_")
		d.CanCollide = false; d.CanTouch = false; d.CanQuery = false; d.Anchored = false; d.CastShadow = true
		local sa = d:FindFirstChildOfClass("SurfaceAppearance")
		if sa and (d.Name == "Vane_Hair" or d.Name == "Vane_Brows" or d.Name == "Vane_Lashes") then sa.AlphaMode = Enum.AlphaMode.Transparency end
		table.insert(out, d.Name .. (sa and (" SA " .. sa.ColorMap) or (" tex " .. d.TextureID)))
	end
end
local root = new:FindFirstChild("RootPart")
if root then root.Anchored = true; new.PrimaryPart = root end
if old then
	new:PivotTo(old:GetPivot())
	old.Name = "Vane_v01"; old.Parent = game:GetService("ServerStorage")
end
new.Name = "Vane"
local n = 0
for _, b in new:GetDescendants() do if b:IsA("Bone") then n += 1 end end
return "bones " .. n .. " | scale " .. new:GetScale() .. "\n" .. table.concat(out, "\n")
