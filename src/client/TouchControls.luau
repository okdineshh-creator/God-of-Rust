--!strict
-- Our own touch layout (Roblox's thumbstick and jump button are disabled):
-- a floating stick anywhere on the left half, and round action buttons on
-- the right. Buttons call the same handler as keyboard and mouse.

local UserInputService = game:GetService("UserInputService")

local Movement = require(script.Parent:WaitForChild("Movement"))

local TouchControls = {}

local BUTTONS = {
	{ name = "GoR_Attack", label = "ATK", pos = UDim2.new(1, -110, 1, -120), size = 92 },
	{ name = "GoR_Guard", label = "GUARD", pos = UDim2.new(1, -215, 1, -90), size = 76 },
	{ name = "GoR_Dodge", label = "DODGE", pos = UDim2.new(1, -110, 1, -225), size = 76 },
	{ name = "GoR_Run", label = "RUN", pos = UDim2.new(1, -205, 1, -195), size = 60 },
	{ name = "GoR_Lock", label = "LOCK", pos = UDim2.new(1, -300, 1, -80), size = 58 },
	{ name = "GoR_Heal", label = "FLASK", pos = UDim2.new(1, -290, 1, -165), size = 58 },
	{ name = "GoR_Crit", label = "CRIT", pos = UDim2.new(1, -195, 1, -285), size = 58 },
}

function TouchControls.build(gui: ScreenGui, handler: (string, Enum.UserInputState) -> ())
	if not UserInputService.TouchEnabled then
		return
	end
	local layer = Instance.new("Frame")
	layer.Name = "Touch"
	layer.Size = UDim2.fromScale(1, 1)
	layer.BackgroundTransparency = 1
	layer.Parent = gui

	for _, b in BUTTONS do
		local btn = Instance.new("TextButton")
		btn.Name = b.name
		btn.Size = UDim2.fromOffset(b.size, b.size)
		btn.Position = b.pos
		btn.AnchorPoint = Vector2.new(0.5, 0.5)
		btn.BackgroundColor3 = Color3.fromRGB(20, 17, 15)
		btn.BackgroundTransparency = 0.35
		btn.Text = b.label
		btn.Font = Enum.Font.GothamBold
		btn.TextSize = 13
		btn.TextColor3 = Color3.fromRGB(225, 210, 185)
		btn.AutoButtonColor = false
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(1, 0)
		c.Parent = btn
		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.fromRGB(150, 120, 80)
		stroke.Transparency = 0.3
		stroke.Parent = btn
		btn.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.Touch then
				btn.BackgroundTransparency = 0.1
				handler(b.name, Enum.UserInputState.Begin)
			end
		end)
		btn.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.Touch then
				btn.BackgroundTransparency = 0.35
				handler(b.name, Enum.UserInputState.End)
			end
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

	local stickTouch: InputObject? = nil
	local origin = Vector2.zero
	UserInputService.TouchStarted:Connect(function(input, processed)
		if processed or stickTouch then
			return
		end
		local p = Vector2.new(input.Position.X, input.Position.Y)
		if p.X < gui.AbsoluteSize.X * 0.45 and p.Y > gui.AbsoluteSize.Y * 0.35 then
			stickTouch = input
			origin = p
			base.Position = UDim2.fromOffset(p.X, p.Y)
			base.Visible = true
		end
	end)
	UserInputService.TouchMoved:Connect(function(input)
		if input ~= stickTouch then
			return
		end
		local d = Vector2.new(input.Position.X, input.Position.Y) - origin
		local r = math.min(d.Magnitude, 55)
		local dir = if d.Magnitude > 1 then d.Unit else Vector2.zero
		knob.Position = UDim2.new(0.5, dir.X * r, 0.5, dir.Y * r)
		Movement.touchVector = Vector2.new(dir.X, -dir.Y) * (r / 55)
	end)
	UserInputService.TouchEnded:Connect(function(input)
		if input == stickTouch then
			stickTouch = nil
			base.Visible = false
			knob.Position = UDim2.fromScale(0.5, 0.5)
			Movement.touchVector = Vector2.zero
		end
	end)
end

return TouchControls
