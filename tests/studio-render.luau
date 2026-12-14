-- Read-only frame sample in a Studio Play client. Does not alter controls or graphics settings.
local run=game:GetService("RunService")
local stats=game:GetService("Stats")
local ws=workspace
local camera=ws.CurrentCamera
local pg=game.Players.LocalPlayer.PlayerGui
local name=if ws:FindFirstChild("VaneSkin") then "Vane" elseif ws:FindFirstChild("GrellSkin") then "Grell" else "Ford"
local n,elapsed,over20,over33=0,0,0,0
local samples={}
local gpu,cpu,tris,draw=0,0,0,0
while elapsed<8 do
    local dt=run.RenderStepped:Wait()
    elapsed+=dt
    n+=1
    if dt>.020 then over20+=1 end
    if dt>1/30 then over33+=1 end
    samples[n]=dt*1000
    pcall(function()
        gpu+=stats.RenderGPUFrameTime
        cpu+=stats.RenderCPUFrameTime
        tris+=stats.SceneTriangleCount
        draw+=stats.SceneDrawcallCount
    end)
end
table.sort(samples)
return {scene=name,view=tostring(camera.ViewportSize),frames=n,fps=n/elapsed,p50=samples[math.ceil(.5*n)],p95=samples[math.ceil(.95*n)],p99=samples[math.ceil(.99*n)],worst=samples[n],over20=over20,over33=over33,tri=tris/n,draw=draw/n,cpu=cpu*1000/n,gpu=gpu*1000/n}
