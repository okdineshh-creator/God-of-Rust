--!strict
-- Permanent gate at the back of Grell's hollow, beyond the fighting line.
local v, cf, rgb = Vector3.new, CFrame.new, Color3.fromRGB
return function(arena: Folder)
	local gate = Instance.new("Model")
	gate.Name = "LowGate"
	local function block(size: Vector3, at: CFrame, color: Color3, mat: Enum.Material, solid: boolean?): Part
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanTouch = true, solid == true, false
		p.CanQuery = solid == true or size.Y > 8
		p.Material, p.Color, p.Size, p.CFrame = mat, color, size, at
		p.Parent = gate
		return p
	end
	local stone, iron, flag = rgb(74,72,68), rgb(62,44,35), rgb(103,31,22)
	local slate, metal = Enum.Material.Slate, Enum.Material.CorrodedMetal
	block(v(19,26,1),cf(0,13,-49),rgb(19,18,18),slate,true)
	for n = -7,7 do
		block(v(.48,25,.52), cf(n*1.25,12.4,-47),iron,metal)
	end
	for n = 1,4 do
		block(v(21,.8,.7),cf(0,n*5-2,-46.7),iron,metal)
	end
	for s = -1,1,2 do
		block(v(24,30,5),cf(s*23,15,-48),stone,Enum.Material.Cobblestone,true)
		for n = 0,4 do
			block(v(4.6,2.96,6),cf(s*11.25,n*3+1.5,-45),stone,slate,true)
		end
		for _,y in {1,14} do
			block(v(6,1.6,7),cf(s*11.25,y,-45),iron,metal)
		end
		block(v(3.9,15,.18),cf(s*17,12,-44.9),flag,Enum.Material.Fabric)
		block(v(5.4,.3,.4),cf(s*17,19.6,-44.7),iron,metal)
		for _,x in {-1,1} do
			block(v(.14,14.8,.12),cf(s*17+x*1.63,12,-44.75),rgb(175,121,70),metal)
		end
		local glow = Instance.new("PointLight")
		glow.Color, glow.Range, glow.Brightness = rgb(255,134,58), 23, 2.4
		glow.Parent = block(v(1.3,.65,1.3),cf(11.25*s,8,-40.7),rgb(255,123,36),Enum.Material.Neon)
		local fire = Instance.new("Fire")
		fire.Heat, fire.Size, fire.Parent = 5, 4, glow.Parent
		block(v(2,1,2.9),cf(s*11.25,7.4,-41),iron,metal)
	end
	for i=0,16 do
		local a = math.pi*(i+.5)/17
		block(v(4.7,2.05,6),cf(11.25*math.cos(a),15+11.25*math.sin(a),-45)*CFrame.Angles(0,0,a),stone,slate)
	end
	-- Brass sun seal and weathered iron bands catch the torchlight.
	local gold=rgb(179,122,59)
	for i=0,15 do
		local a=i*math.pi/8
		local turn=cf(0,11.35,-46.15)*CFrame.Angles(0,0,a)
		block(v(1.54,.36,.29),turn*cf(0,3.81,0),gold,Enum.Material.Metal)
		block(v(.27,if i%2==0 then 1.66 else .93,.32),turn*cf(0,2.5,0),gold,Enum.Material.Metal)
	end
	local seal=cf(0,11.35,-45.92)*CFrame.Angles(0,0,math.pi*.25)
	block(v(2.89,2.89,.31),seal,gold,Enum.Material.Metal)
	block(v(2.18,2.18,.34),seal*cf(0,0,.09),iron,metal)
	block(v(.96,.96,.44),seal*cf(0,0,.22),gold,Enum.Material.Metal)
	for _,s in {-1,1} do
		for j=0,8 do
			local x=s*(1+j*1.14)
			block(v(.26,.26,.32),cf(x,3,-46.28),gold,Enum.Material.Metal)
			local at=cf(x,17+j*.45,-45.8)*CFrame.Angles(0,0,s*.39)
			block(v(1.34,.36,.32),at,iron,metal)
		end
	end
	gate.Parent = arena
end
