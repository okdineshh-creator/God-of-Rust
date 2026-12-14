-- Studio Play, client command while in a duel, in a dedicated test copy.
-- Pause between runs, then reset both actors in Studio's server test hook.
local p=game.Players.LocalPlayer local r=p.Character.HumanoidRootPart local camera=workspace.CurrentCamera local run=game:GetService("RunService") local d=p.PlayerGui.DuelHUD.DuelMotionDebug
local times={} local peak,cross,hovers,jolt,anchored=0,0,0,0,0 local lastCam=camera.CFrame local last=r.Position local t=0
if not d:Invoke("sample").lock then d:Invoke("Lock") end
local began=false local turns=0 local lastMove=0
while t<5.8 do
local dt=run.RenderStepped:Wait()
local x=if t<1.25 then 0 elseif t<2.5 then 1 elseif t<3.55 then -1 else 0
local y=if t<1.25 then 1 elseif t>=3.55 then -1 else 0
d:Invoke("Move",x,y)
if t>1.4 and not began then began=true d:Invoke("Guard") end
if t>3.35 and turns==0 then turns=1 d:Invoke("Release") d:Invoke("Evade") end
local cameraTurn=math.deg(math.acos(math.clamp(lastCam.LookVector:Dot(camera.CFrame.LookVector),-1,1)))
peak=math.max(peak,cameraTurn)
if cameraTurn>6 then jolt+=1 end
local movement=(r.Position-last)*Vector3.new(1,0,1)
if r.Anchored then anchored+=1 end
if t>.4 and t<1.2 and movement.Magnitude<.005 then hovers+=1 end
if t>.4 and t<1.2 and movement:Dot(r.CFrame.LookVector)<-.01 then cross+=1 end
last=r.Position lastCam=camera.CFrame
table.insert(times,dt*1000) t+=dt end
d:Invoke("Move",0,0) table.sort(times)
return {fps=#times/t,frames=#times,p50=times[math.ceil(#times*.5)],p95=times[math.ceil(#times*.95)],p99=times[math.ceil(#times*.99)],peakTurn=peak,over6=jolt,anchor=anchored,paused=hovers,wrongway=cross}
