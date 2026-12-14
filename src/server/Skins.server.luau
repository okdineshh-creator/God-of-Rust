--!nonstrict
-- Build once per server. Session content must be regenerated even in saved places.
local storage=game:GetService("ReplicatedStorage")
local wardrobe=Instance.new("Folder")
wardrobe.Name="Wardrobe"
wardrobe:SetAttribute("Status","Building")
wardrobe.Parent=storage
local staged={}
local ok,problem=pcall(function()
    local make=require(script.Parent.LocalSkin)
    for _,id in {"Crone","Vane"} do
        local model=make(if id=="Crone" then "crone3" else "vane2")
        model.Name=id
        table.insert(staged,model)
    end
end)
if not ok then
    for _,model in staged do model:Destroy() end
    wardrobe:SetAttribute("Status","Failed")
    warn("[Cast] Could not build both rigs. Check Mesh / Image APIs and server budget.",problem)
    return
end
for _,model in staged do model.Parent=wardrobe end
wardrobe:SetAttribute("Status","Ready")
