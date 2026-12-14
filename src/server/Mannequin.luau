--!strict
-- Invisible, server-owned collision rigs. Render meshes live in the client cast.
local Mannequin = {}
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
    return model
end

Mannequin.Crone = {height=6.5}
Mannequin.Grell = {height=8.2}
Mannequin.Vane = {height=10.3}
Mannequin.Specs = {Crone=Mannequin.Crone,Grell=Mannequin.Grell,Vane=Mannequin.Vane} :: {[string]: {height:number}}
return Mannequin
