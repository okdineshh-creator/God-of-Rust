-- GOR: build Vane v02 in this Studio session from local data (no upload) and swap it in for the v01 Vane.
-- Run in Edit mode with the repo served on 127.0.0.1:8765. Re-run after reopening the place: the local meshes are not saved.
local H = game:GetService("HttpService")
local SS = game:GetService("ServerStorage")
local E = loadstring(H:GetAsync("http://127.0.0.1:8765/trailer/build/emesh.luau", true))()
local cur = workspace:FindFirstChild("Vane")
local v01 = SS:FindFirstChild("Vane_v01") or cur
assert(v01 and not v01:GetAttribute("GOR_EMesh"), "need the imported v01 Vane as skeleton and material donor")
local model, info = E.build({
	base = "http://127.0.0.1:8765/trailer/emesh/vane2/", name = "Vane", skeleton = v01, prefix = "Vane_",
	reuse = { VN_Iron = "Vane_Iron", VN_Leather = "Vane_Leather", VN_Tabard = "Vane_Tabard", VN_Gambeson = "Vane_Gambeson", VN_Blade = "Vane_LongToll", VN_Keys = "Vane_Keys" },
	alpha = { Hair = true, Brows = true, Lashes = true },
})
local pivot = (cur or v01):GetPivot()
if cur and cur ~= v01 then cur:Destroy() end
v01.Name = "Vane_v01"; v01.Parent = SS
model:PivotTo(pivot); model.Parent = workspace
return H:JSONEncode(info)
