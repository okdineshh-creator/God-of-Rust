--!strict
-- Crone's memory. Local scenery is released as soon as the opening ends.
local v, cf, rgb = Vector3.new, CFrame.new, Color3.fromRGB
return function(): Model
	local scene = Instance.new("Model")
	scene.Name = "ForgeMemory"
	local function piece(size: Vector3, at: CFrame, color: Color3, material: Enum.Material): Part
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery = true, false, false, false
		p.Size, p.CFrame, p.Color, p.Material = size, cf(0,0,-37)*at, color, material
		p.Parent = scene
		return p
	end
	local function lamp(p: Part, radius: number, intensity: number, tint: Color3)
		local l = Instance.new("PointLight")
		l.Color, l.Range, l.Brightness, l.Parent = tint, radius, intensity, p
	end
	local metal, wood, scale = Enum.Material.Metal, Enum.Material.Wood, Enum.Material.CorrodedMetal
	local soot, rust, ore = rgb(45,39,36), rgb(66,41,29), rgb(46,50,56)
	local rng = Random.new(23)
	piece(v(12,1.25,4),cf(0,.74,-3.65),soot,Enum.Material.Cobblestone)
	for s=-1,1,2 do
		piece(v(3.7,12,4),cf(4.2*s,6,-3.65),soot,Enum.Material.Cobblestone)
		for i=0,6 do
			piece(v(1.2,.94,1.1),cf(3*s,i+.53,-1.7),rgb(76,60,49),Enum.Material.Slate)
		end
	end
	piece(v(8,5,4),cf(0,8.3,-3.65),soot,Enum.Material.Cobblestone)
	piece(v(8,.62,4.5),cf(0,5.6,-3.65),rust,scale)
	piece(v(6,6,.6),cf(0,3,-5.4),soot,Enum.Material.Cobblestone)
	for i=1,45 do
		local hot = i%3 == 1
		local coal = piece(v(.75,.55,.63),cf(rng:NextNumber(-2.18,2.18),rng:NextNumber(1.35,1.75),rng:NextNumber(-4.5,-2))*CFrame.Angles(i,i/3,0),
			if hot then rgb(247,69,9) else soot, if hot then Enum.Material.Neon else Enum.Material.Basalt)
		coal.CastShadow = false
		if i%15==1 then
			local fire = Instance.new("Fire")
			fire.Size, fire.Heat, fire.Parent = 4.8, 5, coal
		end
	end
	local bed = piece(v(4.5,.18,2),cf(0,1.45,-3.3),rgb(255,96,19),Enum.Material.Neon)
	lamp(bed,14,2.1,rgb(255,108,36))
	local stump = piece(v(2.1,2.55,2.55),cf(.9,1.14,1)*CFrame.Angles(0,0,math.pi/2),rgb(67,41,27),wood)
	stump.Shape = Enum.PartType.Cylinder
	for _,y in {.45,1.9} do
		piece(v(.24,2.64,2.64),cf(.9,y,1)*CFrame.Angles(0,0,math.pi/2),rust,scale).Shape = Enum.PartType.Cylinder
	end
	local base = cf(.9,2.35,1)*CFrame.Angles(0,-.35,0)
	piece(v(2.65,.32,1.64),base,soot,metal)
	piece(v(1.36,.87,1.07),base*cf(0,.5,0),ore,metal)
	piece(v(2.15,.35,1.35),base*cf(0,.94,0),ore,metal)
	piece(v(3.6,.53,1.55),base*cf(.15,1.32,0),ore,metal)
	piece(v(3.65,.12,1.6),base*cf(.15,1.64,0),rgb(129,135,143),metal)
	for i=1,8 do
		local d=1.16-.12*i
		piece(v(.23,d*.55,d),base*cf(-1.55-i*.19,1.54-d*.22,0),ore,metal).Shape=Enum.PartType.Cylinder
	end
	local billet = base*cf(-.24,1.81,0)*CFrame.Angles(0,-.32,0)
	piece(v(2.2,.19,.41),billet*cf(-1.12,0,0),rust,scale)
	local tip = piece(v(1.86,.19,.41),billet*cf(.9,0,0),rgb(245,98,19),Enum.Material.Neon)
	lamp(tip,4,.76,rgb(255,99,27))
	for i=1,6 do
		piece(v(.34,8,.46),cf(-6+i*.42,3.6,.3-i*.25)*CFrame.Angles(0,0,-.28),rust,scale)
	end
	-- Close the open side of the memory set during the dolly out.
	piece(v(50,22,.9),cf(-12,8,-7),rgb(33,29,27),Enum.Material.Basalt)
	piece(v(45,.45,26),cf(0,-.25,0),rgb(49,38,31),Enum.Material.Slate)
	for i=0,11 do
		piece(v(.42,12,.45),cf(-5.4-i*.91,5.4,-4.5)*CFrame.Angles(0,0,-.21),rust,scale)
	end
	scene.Parent = workspace
	return scene
end
