--!strict
-- Our own touch layout (Roblox's thumbstick and jump button are disabled):
-- a floating stick anywhere on the left half, and round action buttons on
-- the right. Buttons call the same handler as keyboard and mouse.

local UserInputService = game:GetService("UserInputService")

local Movement = require(script.Parent:WaitForChild("Movement"))
local UIStyle = require(script.Parent:WaitForChild("UIStyle"))

local TouchControls = {}

local CameraRig = require(script.Parent:WaitForChild("CameraRig"))
local BUTTONS = {
    {name="GoR_Attack",label="ATK",x=63,y=69,size=76},
    {name="GoR_Guard",label="GUARD",x=142,y=56,size=66},
    {name="GoR_Dodge",label="DODGE",x=61,y=147,size=64},
    {name="GoR_Run",label="RUN",x=132,y=126,size=52},
    {name="GoR_Lock",label="LOCK",x=207,y=46,size=50},
    {name="GoR_Heal",label="FLASK",x=197,y=108,size=50},
    {name="GoR_Crit",label="CRIT",x=107,y=198,size=52},
}

function TouchControls.build(gui: ScreenGui, handler: (string, Enum.UserInputState) -> ()): Frame?
	if not UserInputService.TouchEnabled then
		return nil
	end
	local layer = Instance.new("Frame")
	layer.Name = "Touch"
	layer.Size = UDim2.fromScale(1, 1)
	layer.BackgroundTransparency = 1
	layer.Parent = gui

	local held: {[InputObject]: TextButton} = {}
    local owners: {[TextButton]: InputObject} = {}
    local buttons: {TextButton} = {}
    local stickTouch: InputObject? = nil
    local lookTouch: InputObject? = nil
    local radius=50
    for _, b in BUTTONS do
		local btn = Instance.new("TextButton")
		btn.Name = b.name
		btn.Size = UDim2.fromOffset(b.size, b.size)
		table.insert(buttons,btn)
		btn.AnchorPoint = Vector2.new(0.5, 0.5)
		btn.BackgroundColor3 = Color3.fromRGB(20, 17, 15)
		btn.BackgroundTransparency = 0.35
		btn.Text = b.label
		btn.FontFace = UIStyle.label(Enum.FontWeight.Bold)
		btn.TextSize = 14
		btn.TextColor3 = Color3.fromRGB(225, 210, 185)
		btn.AutoButtonColor = false
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(1, 0)
		c.Parent = btn
		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.fromRGB(150, 120, 80)
		stroke.Transparency = 0.28
		stroke.Thickness = 1
        stroke.ApplyStrokeMode=Enum.ApplyStrokeMode.Border
		stroke.Parent = btn
		btn.InputBegan:Connect(function(input)
            if input.UserInputType~=Enum.UserInputType.Touch or input.UserInputState~=Enum.UserInputState.Begin then return end
            if owners[btn] or held[input] or input==stickTouch or input==lookTouch then return end
            owners[btn],held[input]=input,btn
            btn.BackgroundTransparency=.08
            btn.TextColor3=Color3.fromRGB(255,183,96)
            handler(b.name,Enum.UserInputState.Begin)
        end)
        btn.Parent = layer
	end

	-- Floating stick on the left half of the screen.
	local base = Instance.new("Frame")
	base.Size = UDim2.fromOffset(130, 130)
	base.AnchorPoint = Vector2.new(0.5, 0.5)
	base.BackgroundColor3 = Color3.fromRGB(20, 17, 15)
	base.BackgroundTransparency = 0.6
	base.Visible = false
	base.Parent = layer
	local bc = Instance.new("UICorner")
	bc.CornerRadius = UDim.new(1, 0)
	bc.Parent = base
	local knob = Instance.new("Frame")
	knob.Size = UDim2.fromOffset(52, 52)
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.Position = UDim2.fromScale(0.5, 0.5)
	knob.BackgroundColor3 = Color3.fromRGB(225, 210, 185)
	knob.BackgroundTransparency = 0.3
	knob.Parent = base
	local kc = Instance.new("UICorner")
	kc.CornerRadius = UDim.new(1, 0)
	kc.Parent = knob

	local origin = Vector2.zero
    local function release(input: InputObject, state: Enum.UserInputState)
        if input==stickTouch then
            stickTouch=nil
            base.Visible=false
            knob.Position=UDim2.fromScale(.5,.5)
            Movement.touchVector=Vector2.zero
        elseif input==lookTouch then
            lookTouch=nil
        elseif held[input] then
            local btn=held[input]
            held[input],owners[btn]=nil,nil
            btn.BackgroundTransparency=.35
            btn.TextColor3=Color3.fromRGB(225,210,185)
            handler(btn.Name,state)
        end
    end
    local function clear()
        if stickTouch then release(stickTouch,Enum.UserInputState.Cancel) end
        lookTouch=nil
        for input in held do release(input,Enum.UserInputState.Cancel) end
    end
    local function layout()
        clear()
        local size=layer.AbsoluteSize
        local scale=math.clamp(math.min(size.X/725,size.Y/410),.88,1.28)
        radius=50*scale
        base.Size=UDim2.fromOffset(radius*2.4,radius*2.4)
        knob.Size=UDim2.fromOffset(radius,radius)
        for i,b in BUTTONS do
            local btn=buttons[i]
            btn.Size=UDim2.fromOffset(math.round(b.size*scale),math.round(b.size*scale))
            btn.Position=UDim2.new(1,-math.round(b.x*scale),1,-math.round(b.y*scale))
            btn.TextSize=math.round((if b.size>=70 then 16 elseif b.size>=60 then 14 else 13)*scale)
        end
    end
    layout()
    layer:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
    layer:GetPropertyChangedSignal("Visible"):Connect(clear)
    UserInputService.WindowFocusReleased:Connect(clear)
    -- Assign fingers once. Dragging off a button must never rotate the view.
    UserInputService.TouchStarted:Connect(function(input,processed)
        if processed or held[input] or not layer.Visible then return end
        local p=Vector2.new(input.Position.X,input.Position.Y)-layer.AbsolutePosition
        local size=layer.AbsoluteSize
        if p.X<size.X*.45 and p.Y>size.Y*.35 then
            if stickTouch then return end
            stickTouch=input
            origin=p
            base.Position=UDim2.fromOffset(p.X,p.Y)
            base.Visible=true
        elseif not lookTouch then
            lookTouch=input
        end
    end)
    UserInputService.TouchMoved:Connect(function(input: InputObject)
        if input==lookTouch then
            CameraRig.drag(Vector2.new(input.Delta.X,input.Delta.Y))
        elseif input==stickTouch then
            local d=Vector2.new(input.Position.X,input.Position.Y)-layer.AbsolutePosition-origin
            local r=math.min(d.Magnitude,radius)
            local dir=if r>1 then d.Unit else Vector2.zero
            knob.Position=UDim2.new(.5,dir.X*r,.5,dir.Y*r)
            Movement.touchVector=Vector2.new(dir.X,-dir.Y)*math.clamp((r/radius-.08)/.92,0,1)
        end
    end)
    UserInputService.TouchEnded:Connect(function(input) release(input,input.UserInputState) end)
    return layer
end

-- Relabel a button (the contextual CRIT button reads TAKE by the thrown
-- sword). Only writes when the text changes.
function TouchControls.setLabel(layer: Frame?, name: string, text: string)
	if not layer then
		return
	end
	local btn = layer:FindFirstChild(name)
	if btn and btn:IsA("TextButton") and btn.Text ~= text then
		btn.Text = text
	end
end

return TouchControls
