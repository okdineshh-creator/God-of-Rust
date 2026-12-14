-- Use Studio Play client after walking up to Grell and finishing his introduction.
-- The script uses local debug actions in a dedicated QA place, never live input.
local p=game.Players.LocalPlayer local r=p.Character.HumanoidRootPart local d=p.PlayerGui.DuelHUD.DuelMotionDebug
if r.Parent:GetAttribute("State")=="Dead" then d:Invoke("Retry") task.wait(.5) end
if not d:Invoke("sample").lock then d:Invoke("Lock") end
local commands={{0,"Move",0,1},{1.45,"Guard"},{1.8,"Move",1,0},{2.25,"Release"},{2.26,"Light"},{2.64,"Light"},{3.04,"Light"},{3.45,"Move",-1,0},{3.8,"Heavy"},{4.85,"Guard"},{5.1,"Release"},{5.14,"Evade"},{5.42,"Move",0,-1},{6.05,"Move",0,0}}
local times={} local slow=0 local t=0 local index=1 local frames=0 local states={} local prev=r.Position local dist=0 local peak=0 local last=workspace.CurrentCamera.CFrame
while index<=#commands do
local dt=game:GetService("RunService").RenderStepped:Wait()
local cmd=commands[index] if t>=cmd[1] then d:Invoke(cmd[2],cmd[3],cmd[4]) index+=1 end
local state=r.Parent:GetAttribute("State")
states[state]=(states[state] or 0)+1
dist+=(r.Position-prev).Magnitude prev=r.Position
peak=math.max(peak,math.deg(math.acos(math.clamp(last.LookVector:Dot(workspace.CurrentCamera.CFrame.LookVector),-1,1)))) last=workspace.CurrentCamera.CFrame
table.insert(times,dt*1000) if dt>.020 then slow+=1 end frames+=1 t+=dt end
table.sort(times) return {p95=times[math.ceil(frames*.95)],p99=times[math.ceil(frames*.99)],worst=times[frames],over20=slow,states=states,dist=dist,frames=frames,fps=frames/t,peak=peak,pos=tostring(r.Position)}
