--!nonstrict
-- The Riven Ford. Build offstage while the gate still exists, then swap
-- once. The collision deck is perfectly flush from bank to bank.
local road=require(game:GetService("ReplicatedStorage").Shared.Road)
local landforms=require(script.Parent.Landforms)
local atmosphere=require(script.Parent.Atmospherics)
local V,C,A,R=Vector3.new,CFrame.new,CFrame.Angles,Color3.fromRGB
local M,S=Enum.Material,Enum.PartType
local pi=math.pi
local rock,oak,rust,brass,linen,leaf=R(82,80,74),R(82,54,37),R(125,45,22),R(172,118,50),R(189,164,119),R(85,95,49)
return function()
	local folder=Instance.new("Folder")
	folder.Name="Arena"
	local group=Instance.new("Model")
	group.Name,group.Parent="RivenFord",folder
	local stamp=landforms(group,true,true)
	local random=Random.new(791)
	local function roll(a,b) return random:NextNumber(a,b) end
	local function part(name,size,at,color,mat,shape,solid)
		local p=Instance.new("Part")
		p.Name,p.Size,p.CFrame,p.Color,p.Material=name,size,at,color,mat
		p.Anchored,p.CanCollide,p.CanQuery,p.CanTouch=true,solid==true,solid==true,false
		p.Shape=shape or S.Block
		p.CastShadow=mat~=M.Neon and mat~=M.Glass and size.Magnitude>1.75 and size.Y>.15
		p.Parent=group
		return p
	end
	local function wall(size,at)
		local p=part("Bank",size,at,rock,M.Rock,nil,true)
		p.Transparency,p.CastShadow,p.CanQuery=1,false,false
	end
	local function pole(at,h,d,tint,material,solid)
		return part("Pier",V(h,d,d),at*A(0,0,pi/2),tint,material,S.Cylinder,solid)
	end
	local function light(p,brightness,range)
		local l=Instance.new("PointLight")
		l.Color,l.Range,l.Brightness,l.Parent=R(255,156,69),range,brightness,p
	end
	local function lamp(x,z)
		local c=C(x,0,z)
		pole(c*C(0,1.65,0),3.45,.51,oak,M.Wood,true)
		for _,y in {2.85,3.38,4.8} do
			pole(c*C(0,y,0),.16,if y<3 then .63 else 1.27,brass,M.Metal)
		end
		local glow=pole(c*C(0,4.08,0),1.3,.86,R(255,162,63),M.Neon)
		for i=1,5 do pole(c*A(0,i*pi*.4,0)*C(0,4.1,.44),1.4,.067,oak,M.Wood) end
		light(glow,1.7,11)
		part("Cap",V(1.77,.54,1.77),c*C(0,5.1,0),rock,M.Slate,S.Ball)
	end
	local function tree(x,z,h)
		local c=C(x,0,z)*A(0,roll(0,6),0)
		local tilt=A(.13,0,.08)
		pole(c*tilt*C(0,h*.47,0),h*1.08,h*.115,oak,M.Wood,true)
		for i=1,5 do
			local branch=c*tilt*C(0,h*.56,0)*A(0,i*2.4,roll(-.2,.2))*A(.93,0,0)
			pole(branch*C(0,h*.22,0),h*.46,h*.046,oak,M.Wood)
			stamp("Crown",branch*C(0,h*.47,0)*A(-1,0,0),V(roll(11,17),roll(5,9),roll(10,18)),
				leaf:Lerp(R(181,94,33),roll(0,.98)),M.LeafyGrass)
			stamp("Basalt",c*A(0,i*2.4,0)*C(0,.55,1.7)*A(.41,0,0),V(1.8,1.9,5.4),oak,M.Wood)
		end
	end
	-- Keep side passages open through the former circular arena boundary.
	local bx=road.bridgeX
    local bridges=road.bridges
	local edge=-104
	for _,x in bridges do
		local far=x-4.45
		wall(V(far-edge,9,12),C((far+edge)*.5,2,0))
		edge=x+4.45
	end
	wall(V(104-edge,9,12),C((104+edge)*.5,2,0))
	for _,side in {-1,1} do
		part("Meadow",V(214,3,55),C(0,-1.5,side*33.5),R(87,89,61),M.Ground,nil,true)
		wall(V(2,24,118),C(side*103,10,0))
		wall(V(212,24,2),C(0,10,side*57))

		for i=1,90 do
			local x=i*2.31-105
			if math.abs(x-bx)<6 or math.abs(x+58)<6 or math.abs(x-61)<6 then continue end
			local z=side*roll(5.7,6.7)
			stamp("Crag",C(x,-.64,z)*A(0,roll(0,6),0),V(roll(2,5),roll(1.6,4),roll(2,5)),rock:Lerp(leaf,roll(0,.8)),M.Slate)
			stamp("Reeds",C(x,.45,z*1.24),V(3,roll(1.35,2.8),3.3),leaf:Lerp(linen,roll(.12,.54)),M.Grass)
		end
		for i=1,8 do
			local z=(if i<=4 then roll(38,50) else roll(10,15))*side
			tree((if i%2==1 then 1 else -1)*roll(27,47),z,roll(14,27))
		end
	end
	local river=part("Millstream",V(240,.44,16),C(0,-1.36,0),R(57,99,103),M.Glass)
	river.Reflectance,river.Transparency=.19,.19
	part("Silt",V(240,.1,15),C(0,-1.9,0),R(35,52,46),M.Slate)
	for i=1,110 do
		local x,z=roll(-108,108),roll(-5.8,5.8)
		if i%3==0 then stamp("Crag",C(x,-1.7,z),V(2,roll(1,2.6),1.8),rock,M.Slate) end
		local p=part("Current",V(roll(1,6),.018,roll(.04,.17)),C(x,-1.115,z)*A(0,roll(-.06,.06),0),linen,M.Glass)
		p.Transparency,p.CastShadow=roll(.54,.85),false
	end
	local function path(x,z,x2,z2)
		local start,finish=V(x,0,z),V(x2,0,z2)
		local len=(finish-start).Magnitude
		local base=CFrame.lookAt(start,finish)
		for k=0,math.ceil(len/1.8) do
			local c=base*C(0,0,-k*1.8)
			local p=part("Cart track",V(.12,roll(7,10),roll(5,9)),c*C(0,-.03,0)*A(0,roll(-.27,.27),pi/2),
				R(105,86,62):Lerp(rock,roll(.12,.55)),M.Mud,S.Cylinder)
			p.CastShadow=false
			local side=if k%2==0 then 1 else -1
			stamp("Reeds",c*C(side*roll(5.6,8),.48,0),V(4,roll(.85,1.9),3.8),leaf:Lerp(linen,roll(0,.39)),M.Grass)
			for i=1,2 do
				stamp("Crag",c*C(roll(-4.2,4.2),.024,roll(-1,1))*A(0,roll(-.5,.5),0),V(roll(.4,2.1),roll(.13,.3),roll(.3,1.1)),rock,M.Slate)
			end
		end
	end
	path(-2,36,-11,18)
	path(-10,17,bx,7)
	path(bx,-7,15,-16)
	path(15,-17,-7,-32)
	path(-7,-32,-7,-38)
	local function crossing(x)
		for i=1,20 do
			local z=6.5-(i-.5)*.65
			part("Plank",V(roll(8.7,9.3),.35,.605),C(x,-.16,z),oak:Lerp(rock,roll(.15,.71)),M.WoodPlanks)
		end
		wall(V(9,.65,12),C(x,-.325,0))
		for _,side in {-1,1} do
			for _,z in {-6,0,6} do
				local c=C(x+side*4.15,.7,z)
				pole(c,4.3,.52,oak,M.Wood)
				pole(c*C(0,1.86,0),.24,.62,brass,M.Metal)
			end
			part("Rail",V(.28,.34,13.4),C(x+side*4.15,2.24,0),oak,M.Wood,nil,true)
		end
	end
	for _,x in bridges do crossing(x) end
	local camp=C(road.camp.x,0,road.camp.z)
	tree(-18.5,21,24)
	for i=1,11 do
		local b=camp*A(0,roll(.38,2.02),0)*C(0,.59,-roll(6.4,9))
		stamp("Basalt",b,V(roll(2,5),roll(2,6),4),rock,M.Rock)
	end
	-- Leave room for the scripted sit pose at local Z = -.28. The lip fits
	-- under the hips. The solid high back still stops a walking character.
	local bench=stamp("Basalt",camp*C(-.95,.35,.91),V(4.15,2.62,2.41),rock,M.Slate)
	bench.CanCollide,bench.CanQuery=false,false
	wall(V(3.1,1.9,1.09),camp*C(-.95,.59,1.64))
	local hearth=camp*C(.1,0,-4.3)
	wall(V(2.25,1.5,2.25),hearth*C(0,.5,0))
	for i=1,9 do
		stamp("Crag",hearth*A(0,i*.698,0)*C(0,.36,1.4),V(1.22,.82,1.04),rock,M.Basalt)
		part("Ember",V(2,.22,.28),hearth*A(0,i,.16)*C(0,i*.062,0),if i%2==0 then rust else oak,M.Wood)
	end
	local coals=pole(hearth*C(0,.25,0),.12,2,R(249,82,14),M.Neon)
	local fire=Instance.new("Fire")
	fire.Size,fire.Heat,fire.Parent=3.85,4,coals
	light(coals,4,15)
	local smoke=Instance.new("Smoke")
	smoke.Size,smoke.Opacity,smoke.RiseVelocity,smoke.Color,smoke.Parent=2.5,.12,2,linen,coals
	-- Weathered landing, lamp chains, and the ferryman's moored skiff.
	local post=C(road.boatman.x,0,road.boatman.z)*A(0,-.61,0)
	for _,side in {-1,1} do
		for _,z in {-3.3,if side<0 then 1.23 else 2.7} do pole(post*C(side*5.7,4,z),8.7,.53,oak,M.Wood,true) end
		local c=post*C(0,8.95,side*2.7)*A(side*.32,0,0)
		part("Eave",V(14,.54,6.1),c,rock,M.Slate).CanQuery=true
		for i=-7,7 do pole(c*C(i*.89,.24,0)*A(pi/2,0,0),6.12,.29,rock,M.Slate) end
		for i=1,6 do
			local at=post*C(side*5,6.88,-3+i*.94)
			part("Sailcloth",V(.09,roll(1.9,3.1),.89),at,if i%2==0 then linen else rust,M.Fabric)
		end
	end
	part("Beam",V(12,.61,.73),post*C(0,7.8,-3.4),oak,M.Wood).CanQuery=true
	for i=1,8 do
		part("Plank",V(1,.22,7.8),post*C(i-4.5,-.065,-.3),oak:Lerp(rock,roll(.3,.74)),M.Wood)
	end
	local boat=C(21,-.5,-3.2)*A(0,-.14,.02)
	part("Keel",V(12,.55,3.6),boat,oak,M.Wood)
	for _,side in {-1,1} do
		part("Gunwale",V(11,1.5,.24),boat*C(0,.64,side*1.75)*A(side*.22,0,0),oak,M.Wood)
		part("Bench",V(.99,.13,3.55),boat*C(side*2.7,.95,0),oak,M.Wood)
		part("Bow",V(.4,2,3.53),boat*C(side*5.7,.44,0)*A(0,0,-side*.28),oak,M.Wood)
	end
	local gate=C(road.shrine.x,0,road.shrine.z-2)
	for _,side in {-1,1} do
		for i=1,7 do
			part("Dressed stone",V(2.54,1.61,2.9),gate*C(side*5.65,1.63*i-.81,0)*A(0,roll(-.06,.06),0),rock:Lerp(leaf,roll(0,.28)),M.Slate,nil,true)
		end
		for i=1,6 do
			local c=gate*C(side*(5+i*2.45),3,roll(-2,2))
			stamp("Basalt",c,V(6,roll(9,16),6),rock,M.Rock)
		end
		for i=1,4 do
			local w=gate*C(side*(3.3+i*.68),8.4,1.5)*A(.09*i,0,.04)
			part("Oath ribbon",V(.63,roll(4,7),.05),w,rust,M.Fabric)
			part("Gold thread",V(.63,.15,.07),w*C(0,-1.47,0),brass,M.Metal)
		end
	end
	part("Lintel",V(17,1.91,3.61),gate*C(0,11.9,0),rock,M.Slate)
	part("Seal",V(2,2,.35),gate*C(0,11.7,1.81)*A(0,0,pi*.25),brass,M.Metal)
	for _,p in {{-15,15},{1.6,7},{10.4,-7},{8,-14},{20,-15},{5,-26},{-12,-30},{-2,-30}} do lamp(p[1],p[2]) end
	require(script.Parent.FordTrails)(stamp,part,pole,lamp,light)
	atmosphere(group,true)
	return folder
end
