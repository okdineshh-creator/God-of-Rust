-- GOR: install the v02 clip animation into the trailer place. Run in Edit mode (execute_luau or the command bar):
--   loadstring(game:GetService("HttpService"):GetAsync("http://127.0.0.1:8765/trailer/build/anim_v2_install.luau"))()
-- Needs `python3 -m http.server 8765` running in the repo folder. Uploads nothing: scripts only.
-- The v01 module is kept as GOR_Trailer.Anim_v01; rename it back to Anim to return to the old coded animation.
local HttpService = game:GetService("HttpService")
local RS = game:GetService("ReplicatedStorage")
local BASE = "http://127.0.0.1:8765/"
local function get(path) return HttpService:GetAsync(BASE .. path, true) end
local function module(parent, name, path)
	local m = parent:FindFirstChild(name)
	if m and not m:IsA("ModuleScript") then m:Destroy(); m = nil end
	if not m then m = Instance.new("ModuleScript"); m.Name = name end
	m.Source = get(path); m.Parent = parent
	return m
end
local folder = RS:FindFirstChild("GOR_Trailer")
if not folder then folder = Instance.new("Folder"); folder.Name = "GOR_Trailer"; folder.Parent = RS end
local old = folder:FindFirstChild("Anim")
if old and not old:GetAttribute("GOR_V2") then
	local prev = folder:FindFirstChild("Anim_v01"); if prev then prev:Destroy() end
	old.Name = "Anim_v01"
end
module(folder, "Anim", "trailer/src/AnimV2.luau"):SetAttribute("GOR_V2", true)
module(folder, "AnimPlayer", "src/shared/AnimPlayer.luau")
local data = folder:FindFirstChild("AnimData")
if not data then data = Instance.new("Folder"); data.Name = "AnimData"; data.Parent = folder end
local clips = { "Cine_Crone_A", "Cine_Crone_B", "Cine_Crone_C", "Cine_Vane_A", "Cine_Vane_B" }
for _, n in clips do module(data, n, "src/shared/AnimData/" .. n .. ".luau") end
-- the director script, wherever it lives in this place
local director
for _, svc in { game:GetService("StarterPlayer"), game:GetService("ReplicatedFirst"), game:GetService("StarterGui") } do
	for _, d in svc:GetDescendants() do
		if d:IsA("LocalScript") and string.find(d.Source, "GOR trailer director", 1, true) then director = d end
	end
end
local report = {}
if director then director.Source = get("trailer/src/Director.client.luau"); table.insert(report, "director updated: " .. director:GetFullName())
else table.insert(report, "director NOT found: paste trailer/src/Director.client.luau into the trailer LocalScript") end
-- what the player will measure on each character (expected: Crone about 3.53, Vane about 5.49 studs per metre)
for _, name in { "Crone", "Vane" } do
	local m = workspace:FindFirstChild(name)
	local root = m and m:FindFirstChild("RootPart")
	local pelvis = root and root:FindFirstChild("pelvis", true)
	if pelvis then
		local n = 0
		for _, b in root:GetDescendants() do if b:IsA("Bone") then n += 1 end end
		table.insert(report, string.format("%s: %d bones, %.3f studs per metre, faces %s", name, n, (root.CFrame:Inverse() * pelvis.WorldCFrame).Position.Y / 0.965, tostring(root.CFrame.LookVector)))
	else
		table.insert(report, name .. ": no skinned model with RootPart.pelvis in workspace yet (run the character setup script first)")
	end
end
return "installed " .. #clips .. " clips + AnimPlayer + Anim (v02)\n" .. table.concat(report, "\n")
