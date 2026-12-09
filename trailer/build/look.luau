-- GOR trailer look pass. Run in Studio Edit after scene.luau.
-- Generated from the tuned place on 2026-12-09: lighting, fire light, material workarounds (bark SurfaceAppearance renders white, so bark uses TextureID), rut cleanup, character tints.
local L = game:GetService("Lighting")
local RS = game:GetService("ReplicatedStorage")
local log = {}
L.Brightness = 3
L.ExposureCompensation = 0.9
L.EnvironmentDiffuseScale = 1
L.EnvironmentSpecularScale = 1
L.ClockTime = 8.3
L.GeographicLatitude = 8
L.ShadowSoftness = 0.2
L.Ambient = Color3.fromRGB(52, 62, 64)
L.OutdoorAmbient = Color3.fromRGB(104, 122, 128)
L.ColorShift_Top = Color3.fromRGB(214, 232, 255)
L.ColorShift_Bottom = Color3.fromRGB(40, 52, 50)
do local o = L:FindFirstChild("GOR_Atmosphere"); if o then
	o.Density = 0.44
	o.Offset = 0.12
	o.Color = Color3.fromRGB(158, 176, 178)
	o.Decay = Color3.fromRGB(78, 98, 100)
	o.Glare = 0.35
	o.Haze = 2.4
end end
do local o = L:FindFirstChild("GOR_ColorCorrection"); if o then
	o.Brightness = 0
	o.Contrast = 0.14
	o.Saturation = -0.16
	o.TintColor = Color3.fromRGB(236, 246, 250)
	o.Enabled = true
end end
do local o = L:FindFirstChild("GOR_Bloom"); if o then
	o.Intensity = 0.55
	o.Size = 28
	o.Threshold = 1.5
	o.Enabled = true
end end
do local o = L:FindFirstChild("GOR_SunRays"); if o then
	o.Intensity = 0.11
	o.Spread = 0.7
	o.Enabled = true
end end
do local o = workspace.GOR_Scene:FindFirstChild("FireLight", true); if o then
	o.Brightness = 1.7
	o.Range = 24
	o.Color = Color3.fromRGB(255, 158, 88)
	o.Shadows = true
end end
do local o = workspace.GOR_Scene:FindFirstChild("FireFillLight", true); if o then
	o.Brightness = 0.35
	o.Range = 40
	o.Color = Color3.fromRGB(255, 130, 60)
	o.Shadows = false
end end
local SCENE = {
	["Fire_Logs"] = { mat = Enum.Material.Wood, col = Color3.fromRGB(205, 200, 190), tex = "rbxassetid://120494865550008", sa = nil, keepSA = false },
	["Pot_Stew"] = { mat = Enum.Material.Mud, col = Color3.fromRGB(46, 26, 14), tex = "", sa = nil, keepSA = false },
	["Shrine_Beam"] = { mat = Enum.Material.Plastic, col = Color3.fromRGB(163, 162, 165), tex = "", sa = Color3.fromRGB(150, 142, 132), keepSA = true },
	["Shrine_Tokens"] = { mat = Enum.Material.Plastic, col = Color3.fromRGB(163, 162, 165), tex = "", sa = Color3.fromRGB(150, 142, 132), keepSA = true },
	["Trunk_Buttress_1"] = { mat = Enum.Material.Wood, col = Color3.fromRGB(205, 200, 190), tex = "rbxassetid://120494865550008", sa = nil, keepSA = false },
	["Trunk_Buttress_2"] = { mat = Enum.Material.Slate, col = Color3.fromRGB(205, 200, 190), tex = "rbxassetid://120494865550008", sa = nil, keepSA = false },
	["Vine_1"] = { mat = Enum.Material.Wood, col = Color3.fromRGB(205, 200, 190), tex = "rbxassetid://120494865550008", sa = nil, keepSA = false },
	["Vine_2"] = { mat = Enum.Material.Wood, col = Color3.fromRGB(205, 200, 190), tex = "rbxassetid://120494865550008", sa = nil, keepSA = false },
	["rock_moss_set_01_rock01"] = { mat = Enum.Material.Plastic, col = Color3.fromRGB(163, 162, 165), tex = "", sa = Color3.fromRGB(125, 130, 122), keepSA = true },
	["rock_moss_set_01_rock03"] = { mat = Enum.Material.Plastic, col = Color3.fromRGB(163, 162, 165), tex = "", sa = Color3.fromRGB(125, 130, 122), keepSA = true },
	["rock_moss_set_01_rock04"] = { mat = Enum.Material.Plastic, col = Color3.fromRGB(163, 162, 165), tex = "", sa = Color3.fromRGB(125, 130, 122), keepSA = true },
	["rock_moss_set_01_rock06"] = { mat = Enum.Material.Plastic, col = Color3.fromRGB(163, 162, 165), tex = "", sa = Color3.fromRGB(125, 130, 122), keepSA = true },
}
local stash = RS:FindFirstChild("GOR_Unused") or Instance.new("Folder"); stash.Name = "GOR_Unused"; stash.Parent = RS
local n = 0
for _, d in ipairs(workspace.GOR_Scene:GetDescendants()) do
	local g = d:IsA("MeshPart") and SCENE[d.Name]
	if g then
		d.Material = g.mat; d.Color = g.col; d.TextureID = g.tex
		local sa = d:FindFirstChildOfClass("SurfaceAppearance")
		if sa and not g.keepSA then
			if not stash:FindFirstChild("BarkSA") then sa.Name = "BarkSA"; sa.Parent = stash else sa:Destroy() end
		elseif sa and g.sa then sa.Color = g.sa end
		n += 1
	end
end
table.insert(log, "scene parts " .. n)
local ruts = workspace.GOR_Scene:FindFirstChild("Ruts")
if ruts then for _, r in ipairs(ruts:GetChildren()) do
	if r.Name == "Puddle" or (r:IsA("BasePart") and r.Position.Z < 12) then r:Destroy() elseif r:IsA("BasePart") then r.Color = Color3.fromRGB(38, 31, 26) end
end end
do local m = workspace:FindFirstChild("Vane"); if m then
	do local p = m:FindFirstChild("Vane_Body", true); if p then p.Color = Color3.fromRGB(163, 162, 165)
		local sa = p:FindFirstChildOfClass("SurfaceAppearance"); if sa then sa.Color = Color3.fromRGB(255, 255, 255); sa.ColorMap = "rbxassetid://83828644332898"; sa.MetalnessMap = ""; sa.RoughnessMap = "rbxassetid://108372173095887"; sa.NormalMap = "rbxassetid://114803775586381" end
	end end
	do local p = m:FindFirstChild("Vane_Brows", true); if p then p.Color = Color3.fromRGB(163, 162, 165)
		local sa = p:FindFirstChildOfClass("SurfaceAppearance"); if sa then sa.Color = Color3.fromRGB(70, 60, 54); sa.ColorMap = "rbxassetid://115604400086116"; sa.MetalnessMap = ""; sa.RoughnessMap = ""; sa.NormalMap = "" end
	end end
	do local p = m:FindFirstChild("Vane_Eyes", true); if p then p.Color = Color3.fromRGB(163, 162, 165)
		local sa = p:FindFirstChildOfClass("SurfaceAppearance"); if sa then sa.Color = Color3.fromRGB(255, 255, 255); sa.ColorMap = "rbxassetid://100300173910470"; sa.MetalnessMap = ""; sa.RoughnessMap = ""; sa.NormalMap = "" end
	end end
	do local p = m:FindFirstChild("Vane_Hair", true); if p then p.Color = Color3.fromRGB(163, 162, 165)
		local sa = p:FindFirstChildOfClass("SurfaceAppearance"); if sa then sa.Color = Color3.fromRGB(62, 52, 46); sa.ColorMap = "rbxassetid://119386620567889"; sa.MetalnessMap = ""; sa.RoughnessMap = ""; sa.NormalMap = "" end
	end end
	do local p = m:FindFirstChild("Vane_Lashes", true); if p then p.Color = Color3.fromRGB(163, 162, 165)
		local sa = p:FindFirstChildOfClass("SurfaceAppearance"); if sa then sa.Color = Color3.fromRGB(255, 255, 255); sa.ColorMap = "rbxassetid://121752140499347"; sa.MetalnessMap = ""; sa.RoughnessMap = ""; sa.NormalMap = "" end
	end end
	do local p = m:FindFirstChild("Vane_Beard", true); if p then p.Color = Color3.fromRGB(38, 30, 26)
	end end
	do local p = m:FindFirstChild("Vane_Gambeson", true); if p then p.Color = Color3.fromRGB(163, 162, 165)
		local sa = p:FindFirstChildOfClass("SurfaceAppearance"); if sa then sa.Color = Color3.fromRGB(190, 190, 195); sa.ColorMap = "rbxassetid://97221248548867"; sa.MetalnessMap = ""; sa.RoughnessMap = "rbxassetid://75944496833265"; sa.NormalMap = "rbxassetid://116869734323542" end
	end end
	do local p = m:FindFirstChild("Vane_Iron", true); if p then p.Color = Color3.fromRGB(163, 162, 165)
		local sa = p:FindFirstChildOfClass("SurfaceAppearance"); if sa then sa.Color = Color3.fromRGB(150, 156, 170); sa.ColorMap = "rbxassetid://135202054438769"; sa.MetalnessMap = "rbxassetid://131456822292672"; sa.RoughnessMap = "rbxassetid://118868614317795"; sa.NormalMap = "rbxassetid://94035140804786" end
	end end
	do local p = m:FindFirstChild("Vane_Leather", true); if p then p.Color = Color3.fromRGB(163, 162, 165)
		local sa = p:FindFirstChildOfClass("SurfaceAppearance"); if sa then sa.Color = Color3.fromRGB(255, 255, 255); sa.ColorMap = "rbxassetid://131993633798863"; sa.MetalnessMap = ""; sa.RoughnessMap = "rbxassetid://76274588151725"; sa.NormalMap = "rbxassetid://100484137967321" end
	end end
	do local p = m:FindFirstChild("Vane_Tabard", true); if p then p.Color = Color3.fromRGB(163, 162, 165)
		local sa = p:FindFirstChildOfClass("SurfaceAppearance"); if sa then sa.Color = Color3.fromRGB(170, 150, 150); sa.ColorMap = "rbxassetid://138998174176144"; sa.MetalnessMap = ""; sa.RoughnessMap = "rbxassetid://75944496833265"; sa.NormalMap = "rbxassetid://116869734323542" end
	end end
	do local p = m:FindFirstChild("Vane_Keys", true); if p then p.Color = Color3.fromRGB(163, 162, 165)
		local sa = p:FindFirstChildOfClass("SurfaceAppearance"); if sa then sa.Color = Color3.fromRGB(150, 150, 150); sa.ColorMap = "rbxassetid://126485385605849"; sa.MetalnessMap = "rbxassetid://131456822292672"; sa.RoughnessMap = "rbxassetid://118868614317795"; sa.NormalMap = "rbxassetid://94035140804786" end
	end end
	do local p = m:FindFirstChild("Vane_LongToll", true); if p then p.Color = Color3.fromRGB(163, 162, 165)
		local sa = p:FindFirstChildOfClass("SurfaceAppearance"); if sa then sa.Color = Color3.fromRGB(118, 124, 136); sa.ColorMap = "rbxassetid://126485385605849"; sa.MetalnessMap = "rbxassetid://131456822292672"; sa.RoughnessMap = "rbxassetid://118868614317795"; sa.NormalMap = "rbxassetid://94035140804786" end
	end end
end end
do local m = workspace:FindFirstChild("Crone_v02"); if m then
end end
return table.concat(log, "\n")
