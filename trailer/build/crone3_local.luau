-- GOR: build Crone v03 in this Studio session from local data (no upload) and put it in the scene as "Crone".
-- The owner's Crone_v02 is not changed: it moves to ServerStorage and stays the skeleton and material donor.
-- Run in Edit mode with the repo served on 127.0.0.1:8765. Re-run after reopening the place: the local meshes are not saved.
local H = game:GetService("HttpService")
local SS = game:GetService("ServerStorage")
local E = loadstring(H:GetAsync("http://127.0.0.1:8765/trailer/build/emesh.luau", true))()
local v02 = SS:FindFirstChild("Crone_v02") or workspace:FindFirstChild("Crone_v02")
assert(v02, "need the imported Crone_v02 as skeleton and material donor")
local cur = workspace:FindFirstChild("Crone")
local model, info = E.build({
	base = "http://127.0.0.1:8765/trailer/emesh/crone3/", name = "Crone", skeleton = v02, prefix = "Crone_",
	reuse = { GOR_Crone_Body = "GOR_Crone_Body" },
	alpha = { Hair = true, Brows = true, Lashes = true },
})
local pivot = (cur or v02):GetPivot()
if cur then cur:Destroy() end
v02.Parent = SS
model:PivotTo(pivot); model.Parent = workspace
return H:JSONEncode(info)
