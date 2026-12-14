--!strict
-- One clock for the move from the keys to the toll keeper's face.
local Run = game:GetService("RunService")
local Cast = require(script.Parent.Cast)
local Score = require(script.Parent.Score)
local Arrival = { active=false }
local started = 0
local lower: TextLabel? = nil
local seat: Part? = nil
local depth: DepthOfFieldEffect? = nil
local cue=0
local gatePlayer: Vector3?=nil
local gateBoss: Vector3?=nil
local function smooth(x:number): number
	x=math.clamp(x,0,1)
	return x*x*(3-2*x)
end
local V=Vector3.new
local function shot()
	local t=workspace:GetServerTimeNow()-started
	local eye,focus,fov
	if gatePlayer and gateBoss then
        -- The reverse angle follows the actual approach, including either flank.
        local a,b=gatePlayer,gateBoss
        local dir=(b-a)*V(1,0,1)
        dir=if dir.Magnitude>.01 then dir.Unit else V(0,0,-1)
        local side=dir:Cross(V(0,1,0))
        local low=V(b.X,0,b.Z)
        local high=V(a.X,0,a.Z)
        if t<3.94 then
            local k=smooth(t/3.94)
            eye=low-dir*(10-3*k)+side*(3.45-k)+V(0,3.36+1.8*k,0)
            focus,fov=low+V(0,5.8+1.1*k,0),40-6*k
        elseif t<5.94 then
            local k=smooth((t-3.94)/2)
            eye=high+dir*(6.8-k)-side*2.65+V(0,5.25,0)
            focus,fov=high+V(0,5.1,0),37-4*k
        else
            local k=smooth((t-5.94)/1.31)
            eye=high-dir*(7.3+2.1*k)+side*(4.6-2.5*k)+V(0,6.7,0)
            focus,fov=high+dir*10+V(0,4.7,0),47+16*k
        end
    elseif t<2.45 then
		local k=smooth(t/2.45)
		eye,focus,fov=V(-5.2+k,3.71+k*.86,-5.6),V(.1,4.77+.62*k,-12),37-4*k
	elseif t<5.4 then
		local k=smooth((t-2.45)/2.95)
		eye,focus,fov=V(4.1-k,5.43+k,-4.7),V(.2,6.6+2.24*k,-12),34+3*k
	else
		local k=smooth((t-5.4)/1.85)
		eye,focus,fov=V(2.6,5.95+2*k,26+7*k),V(-.4,6.6-2.7*k,-12+21*k),38+25*k
	end
	local camera=workspace.CurrentCamera
	camera.CFrame,camera.Focus,camera.FieldOfView=CFrame.lookAt(eye,focus),CFrame.new(focus),fov
	if depth then depth.FocusDistance=(eye-focus).Magnitude end
end
function Arrival.update()
	if not Arrival.active then return end
	local t=workspace:GetServerTimeNow()-started
	if gatePlayer then
        if cue==0 then Score.cue("Gate")
            cue=1 end
        if lower then
            lower.Text=if t<.25 then "" elseif t<3.94 then "One good arm and a rusty blade? Go home, old man."
                elseif t<6.46 then "Open the gate, Grell." else ""
        end
        return
    end
    Cast.rise=1-smooth((t-2.73)/1.88)
	if t>.45 and cue==0 then
		Score.cue("Keys")
		cue=1
	elseif t>4.43 and cue==1 then
		Score.cue("Gate")
		cue=2
	end
	if lower then
		lower.Text=if t<.28 then "" elseif t<2.51 then "I came for the ferryman’s key." elseif t<5.34 then "Then pay his toll." elseif t<6.96 then "He already has." else ""
	end
end
function Arrival.finish()
	if not Arrival.active then return end
	Arrival.active=false
    gatePlayer,gateBoss=nil,nil
	Run:UnbindFromRenderStep("GOR_Arrival")
	Cast.rise=0
	if lower then lower:Destroy()
		lower=nil end
	if seat then seat:Destroy()
		seat=nil end
	if depth then depth:Destroy()
		depth=nil end
end
function Arrival.begin(gui:ScreenGui,stamp:number,playerPos:Vector3?,bossPos:Vector3?)
	Arrival.finish()
	started,cue,Arrival.active=stamp,0,true
    gatePlayer,gateBoss=playerPos,bossPos
	local label=Instance.new("TextLabel")
	label.Size,label.Position=UDim2.fromScale(.92,.088),UDim2.fromScale(.04,.806)
	label.BackgroundTransparency,label.TextStrokeTransparency,label.TextColor3=1,.2,Color3.fromRGB(255,235,204)
	label.Text,label.TextScaled,label.Font,label.ZIndex=" ",true,Enum.Font.Garamond,15
	local cap=Instance.new("UITextSizeConstraint")
	cap.MaxTextSize,cap.Parent=34,label
	label.Parent=gui
	lower=label
	if not gatePlayer then
    local stool=Instance.new("Part")
	stool.Name="Tollstone"
	stool.Anchored,stool.CanCollide,stool.CanQuery,stool.CanTouch=true,false,false,false
	stool.Material,stool.Color=Enum.Material.Slate,Color3.fromRGB(79,76,65)
	stool.Size,stool.Position,stool.Parent=V(5.2,2.85,3.3),V(0,1.39,-13.59),workspace
	seat=stool
    end
	local lens=Instance.new("DepthOfFieldEffect")
	lens.Enabled=game.Players.LocalPlayer:GetAttribute("GOR_Film")~=false
	lens.InFocusRadius,lens.FarIntensity,lens.NearIntensity=3.4,.31,.04
	lens.Parent=game:GetService("Lighting")
	depth=lens
	Run:BindToRenderStep("GOR_Arrival",Enum.RenderPriority.Camera.Value+3,shot)
end
return Arrival
