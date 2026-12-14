-- Studio Play client. Run after the Begin Game option becomes available.
local storage = game:GetService("ReplicatedStorage")
assert(not storage:FindFirstChild("Cast"),"Compressed packages must remain server-side")
local wardrobe = storage:WaitForChild("Wardrobe",10)
assert(wardrobe and wardrobe:GetAttribute("Status")=="Ready")
local report={}
for _,name in {"Crone","Vane"} do
    local model=wardrobe:FindFirstChild(name)
    assert(model and model.PrimaryPart==model.RootPart)
    local count,maps,bones=0,0,0
    for _,item in model:GetDescendants() do
        if item:IsA("MeshPart") then
            assert(item.MeshContent~=Content.none)
            assert(not item.CanCollide and not item.CanQuery and not item.CanTouch)
            local motor=item:FindFirstChildOfClass("Motor6D")
            assert(motor and motor.Part0==model.PrimaryPart and motor.Part1==item)
            if item.TextureContent~=Content.none then maps+=1 end
            count+=1
        elseif item:IsA("Bone") then bones+=1 end
    end
    assert(count==19 and maps==8 and bones==58)
    report[name]={parts=count, textures=maps, bones=bones}
end
local player=game.Players.LocalPlayer
assert(player.Character and not player.Character:FindFirstChild("Body"))
assert(workspace:FindFirstChild("CroneSkin"))
report.visible=workspace:FindFirstChild("GrellSkin")~=nil or workspace:FindFirstChild("VaneSkin")~=nil
assert(report.visible)
return report
