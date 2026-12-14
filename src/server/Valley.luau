--!strict
-- The same toll road passes beneath the gate and through the ruined shrine.
-- The causeway remains flush. Columns, stonework, trees and the brazier
-- drums use solid bodies while cloth, grit and foliage are decorative.
local V,C,A,R = Vector3.new,CFrame.new,CFrame.Angles,Color3.fromRGB
local M,S = Enum.Material,Enum.PartType
local pi = math.pi
local coal,rock,ash,iron,bronze,oak,cloth = R(32,33,36),R(63,66,70),R(102,99,88),R(46,42,37),R(124,84,50),R(62,40,27),R(119,32,19)
local green = R(52,72,44)

return function(arena: Folder, grove: boolean)
	local group = Instance.new("Model")
	group.Name = if grove then "VerdantReach" else "Gatehouse"
	local stamp=require(script.Parent.Landforms)(group,grove)
	local random = Random.new(if grove then 921 else 318)
	local function rand(lo: number,hi: number): number return random:NextNumber(lo,hi) end
	local function make(size: Vector3, at: CFrame, col: Color3, mat: Enum.Material, shape: Enum.PartType?): Part
		local p = Instance.new("Part")
		p.Name = mat.Name
		p.Anchored,p.CanCollide,p.CanTouch,p.CanQuery = true,false,false,false
		p.Size,p.CFrame,p.Color,p.Material = size,at,col,mat
		p.Shape = shape or S.Block
		if shape==S.Ball and size.X~=size.Y then
			p.Shape=S.Block
			p.Size=size
			local mesh=Instance.new("SpecialMesh")
			mesh.MeshType,mesh.Parent=Enum.MeshType.Sphere,p
		end
		p.CastShadow = size.Magnitude>2 and mat~=M.Neon and mat~=M.Grass and size.Y>.18
		if size.Y>6 and size.X>2 and size.Z>1 then p.CanQuery=true end
		p.Parent = group
		return p
	end
	local function solid(p: Part)
		p.CanQuery,p.CanCollide=true,true
	end
	local function beam(a: Vector3,b: Vector3,w: number,color: Color3,mat: Enum.Material)
		return make(V(w,w,(b-a).Magnitude+.06),CFrame.lookAt((a+b)/2,b),color,mat)
	end
	local function round(at: CFrame,width: number,height: number,col: Color3,mat: Enum.Material)
		return make(V(height,width,width),at*A(0,0,pi/2),col,mat,S.Cylinder)
	end
	local function light(p: Part,tint: Color3,reach: number,power: number)
		local l = Instance.new("PointLight")
		l.Color,l.Range,l.Brightness,l.Parent=tint,reach,power,p
		l.Shadows=not grove or (p.Position.Z<0 and math.abs(p.Position.X)<14)
	end
	local function haze(at: CFrame,color: Color3,rate: number,width: number,speed: number)
		local socket=make(V(width,.1,1),at,coal,M.SmoothPlastic)
		socket.Transparency=1
		local mist=Instance.new("ParticleEmitter")
		mist.Texture="rbxasset://textures/particles/smoke_main.dds"
		mist.Color=ColorSequence.new(color)
		mist.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(.28,.86),NumberSequenceKeypoint.new(1,1)})
		mist.Size=NumberSequence.new(width*.51,width*1.12)
		mist.Rotation=NumberRange.new(0,360)
		mist.RotSpeed=NumberRange.new(-12,12)
		mist.Speed=NumberRange.new(speed*.65,speed)
		mist.Lifetime=NumberRange.new(3,5)
		mist.Acceleration=V(.8,.05,0)
		mist.Rate,mist.Parent=if grove then rate*.52 else rate,socket
	end
	local function branch(a: Vector3,b: Vector3,w: number)
		local p=make(V((a-b).Magnitude+.23,w,w),CFrame.lookAt((a+b)/2,b)*A(0,pi/2,0),oak,M.Wood,S.Cylinder)
		if w>1 and math.min(a.Y,b.Y)<4 then solid(p) end
	end
	local function brazier(at: CFrame)
		round(at*C(0,.35,0),3.1,.8,rock,M.Slate)
		round(at*C(0,1.54,0),1.7,2.1,coal,M.Basalt)
		local core=round(at*C(0,2,0),2.52,4,coal,M.Basalt)
		core.Transparency,core.CastShadow=1,false
		solid(core)
		round(at*C(0,2.64,0),2.5,.4,bronze,M.CorrodedMetal)
		for i=0,9 do
			make(V(.22,1.35,.18),at*A(0,i*pi/5,0)*C(0,3.37,1.18)*A(.3,0,0),iron,M.Metal)
		end
		round(at*C(0,3.96,0),2.96,.14,iron,M.Metal)
		local embers=round(at*C(0,3.34,0),2.35,.32,R(255,89,12),M.Neon)
		local flame=Instance.new("Fire")
		flame.Color,flame.SecondaryColor=R(255,186,73),R(207,49,5)
		flame.Size,flame.Heat,flame.Parent=6,7,embers
		light(embers,R(255,149,73),23,2.75)
		haze(at*C(0,4,0),R(90,80,70),3,3,2.3)
	end
	local function banner(at: CFrame,height: number)
		make(V(4.8,.18,.25),at,bronze,M.Metal)
		for i=-3,3 do
			local length=height-rand(0,.9)-math.abs(i)*.58
			local wave=math.sin(i*1.6)
			local ribbon=at*C(i*.55,-length*.5,wave*.09)*A(-.045,.19*wave,0)
			make(V(.59,length,.12),ribbon,if math.abs(i)==3 then bronze else cloth,M.Fabric)
		end
		for _,y in {-2,-3.3} do
			for _,s in {-1,1} do
				make(V(.16,1.6,.09),at*C(s*.51,y,.36)*A(0,0,s*(if y==-2 then .72 else -.72)),R(199,145,79),M.Fabric)
			end
		end
	end
	-- Broken, flush flagstone causeway and thin, wet seams along the verge.
	for row=-8,8 do
		for col=-3,3 do
			local x,z = col*4+rand(-.32,.32), row*4.85+rand(-.35,.35)
			if rand(0,1)>(if grove then .56 else .13) and math.abs(z)<39 then
				make(V(rand(3.2,3.86),.17,rand(3.7,4.65)),C(x,rand(.025,.06),z)*A(0,rand(-.075,.075),0),
					rock:Lerp(if grove then R(105,96,76) else ash,rand(.08,.55)),M.Slate)
			end
		end
	end
	for i=1,31 do
		local x=rand(9,33)*(if i%2==0 then -1 else 1)
		local z=rand(-33,33)
		local patch=C(x,.11,z)*A(0,rand(-.38,.38),0)
		for j=1,3 do
			local p=stamp("Crag",patch*C(rand(-.62,.62),0,rand(-.9,.9)),V(rand(.5,2.6),.055,rand(1,5.7)),
				if grove then R(42,57,55) else R(32,35,38),M.SmoothPlastic)
			p.Reflectance,p.Transparency,p.CastShadow=.035,.48,false
		end
	end
	for _,p in arena:GetChildren() do
		if not p:IsA("BasePart") then continue end
		if p.Name=="Trunk" or p.Name=="Thicket" or p.Name=="Rock" then
			p.Transparency=1
			p.CastShadow=false
		elseif p.Name=="Pillar" then
			local h=p.Size.X
			local base=C(p.Position.X,0,p.Position.Z)
			p.Color=if grove then R(85,90,72) else rock
			p.Material=M.Slate
			for _,y in {.5,1.52,h-1,h-.24} do
				round(base*C(0,y,0),if y==.5 then 6.7 else 5.7,.66,if y==1.52 then bronze else ash,M.Basalt)
			end
			for i=0,7 do
				make(V(.36,h-2,.45),base*A(0,i*pi/4,0)*C(0,h/2,2.46),coal,M.Slate)
			end
			if grove then make(V(6.4,1.65,5.8),base*C(0,h+.22,0),green,M.Grass,S.Ball) end
		elseif p.Name=="Torch" then
			p.Transparency,p.CanCollide,p.CanQuery=1,false,false
			for _,child in p:GetDescendants() do
				if child:IsA("Fire") then child.Enabled=false elseif child:IsA("PointLight") then child.Enabled=false end
			end
			brazier(C(p.Position.X,0,p.Position.Z))
		end
	end
	for i=0,37 do
		local angle=i*pi/19
		local pivot=A(0,angle,0)
		local at=pivot*C(0,0,-rand(50,54))
		local river=grove and at.X>40
		if not river then
			for j=1,3 do
				local scale=rand(2.3,6.5)
				local stone=at*C(rand(-6,6),scale*.23,rand(3,9))*A(rand(-.22,.24),rand(-1,1),rand(-.3,.3))
				stamp("Basalt",stone,V(scale*1.8,scale,scale*1.4),rock:Lerp(coal,rand(.1,.86)),M.Rock)
				if grove then make(V(scale*1.6,scale*.46,scale*1.2),stone*C(0,scale*.38,0),green,M.Grass,S.Ball) end
			end
		end
		if grove then
			local tree=at*C(0,0,if river then -17 else rand(-5,3))
			local top=tree*C(rand(-6,6),rand(23,41),0)
			local fork=tree.Position:Lerp(top.Position,.51)+V(rand(-2,2),0,rand(-2,2))
			local width=rand(1.45,3.4)
			branch(tree.Position,fork,width)
			branch(fork,top.Position,width*.65)
			for j=1,4 do
				local limb=top*C(rand(-13,13),rand(-9,4),rand(-8,8))
				local elbow=fork:Lerp(limb.Position,.6)-V(0,2,0)
				branch(fork,elbow,width*.4)
				branch(elbow,limb.Position,width*.23)
				local shade=green:Lerp(R(20,41,36),rand(0,.8))
				-- Keep the broad, irregular canopy envelope with a single distant
				-- crown per limb. Near the shrine the fine leaves stay full size.
				local crown=limb*A(rand(-.35,.35),j,rand(-.4,.4))
				stamp("Canopy",crown,V(rand(18,23),rand(8,12),rand(16,21)),shade:Lerp(R(109,89,37),rand(0,.6)),M.LeafyGrass)
				local vine=rand(3,13)
				make(V(.09,vine,.12),limb*C(0,-vine*.5,0),green,M.Grass)
			end
			if i%4==0 then haze(tree*C(0,7,7),R(130,154,145),3,14,.57) end
			for j=1,4 do
				local palm=pivot*C(rand(-5,5),.35,-rand(34,43))
				if palm.X>38 then continue end
				stamp("Palm",palm*C(0,1.16,0)*A(0,j,0),V(5,rand(3.1,4.35),5),green:Lerp(R(114,122,53),rand(0,.58)),M.Grass)
			end
		elseif i%3==0 then
			local atArch=pivot*C(0,0,-41)
			if i~=0 then
				for _,s in {-1,1} do
					make(V(3.4,21,4),atArch*C(s*7.6,10,0),coal,M.Slate)
					make(V(4,1,4.7),atArch*C(s*7.6,16,0),ash,M.Basalt)
				end
				for k=0,10 do
					local a=(k+.5)*pi/11
					make(V(2.24,2.1,4.4),atArch*C(7.6*math.cos(a),16+7.6*math.sin(a),0)*A(0,0,a-pi/2),rock,M.Slate)
				end
				banner(atArch*C(7.6,15,2.3),10)
			end
			local chain=pivot*C(0,0,-31)
			for j=1,16 do
				local t=j/16
				local pt=chain*C(20*t,24-5*math.sin(t*pi),0)*A(0,j*pi/2,.67*math.cos(t*pi))
				make(V(.38,1.7,.34),pt*A(0,0,-pi/2),iron,M.CorrodedMetal)
			end
			haze(atArch*C(0,.45,4),R(144,159,175),2,11,.52)
		end
	end
	if grove then
		local shrine=C(0,0,-35)
		-- Vermilion votives on the river side echo the ribbons at the ford.
		for _,z in {-16,-5,6,17} do
			local post=C(37,0,z)*A(0,-pi*.5,0)
			local h=if math.abs(z)>10 then 8.2 else 6.6
			solid(round(post*C(0,h*.5,0),.79,h,oak,M.Wood))
			round(post*C(0,h-.53,0),1.05,.31,bronze,M.Metal)
			local shell=round(post*C(0,h+.62,0),1.36,1.93,R(253,144,59),M.Neon)
			local glow=Instance.new("PointLight")
			glow.Brightness,glow.Range,glow.Color,glow.Parent=.91,10,R(255,148,83),shell
			for _,y in {h-.34,h+1.58} do round(post*C(0,y,0),1.69,.22,iron,M.Metal) end
			for j=-1,1 do
				make(V(.24,2.66-.51*math.abs(j),.09),post*C(j*.26,h-2,.49)*A(.05*j,0,.07*j),cloth,M.Fabric)
			end
		end
		-- Fallen leaves collect at the edges, clear of combat silhouettes.
		for j=1,38 do
			local bank=A(0,j*2.39996,0)*C(0,.195,-rand(21,34))
			local tint=if j%3==0 then R(152,72,34) else R(108,104,43)
			for k=1,3 do
				stamp("Chip",bank*C(rand(-1,1),.008*k,rand(-1,1))*A(.07,k,.03),
					V(rand(.16,.32),.036,rand(.35,.63)),tint,M.Grass)
			end
		end
		for i=1,5 do
			solid(make(V(28-i*1.2,.52,11-i),shrine*C(0,i*.48,i*-.5),rock,M.Slate))
		end
		for _,s in {-1,1} do
			solid(make(V(2,19,2.1),shrine*C(s*8,10,-2),oak,M.Wood))
			beam((shrine*C(s*8,11,-2)).Position,(shrine*C(s*3,16,-2)).Position,.83,oak,M.Wood)
			banner(shrine*C(s*8,15,-.75),10)
			brazier(shrine*C(s*13,0,3))
			make(V(15,.92,9),shrine*C(s*7,18,-2)*A(0,0,-s*.23),coal,M.Slate)
		end
		make(V(29,1.5,2.6),shrine*C(0,16,-2),oak,M.Wood)
		for i=-4,4 do
			local h=rand(2,5)
			make(V(.09,h,.09),shrine*C(i*1.35,15-h/2,-2),oak,M.Fabric)
			round(shrine*C(i*1.35,15-h,-2),.79,.94,bronze,M.Metal)
		end
		for _,s in {-1,1} do
			for i=0,8 do
				local x=s*(1.1+1.68*i)
				local y=20.1-i*.52+.032*i*i
				round(shrine*C(x,y,-1.65)*A(pi/2,0,0),.61,10,coal,M.Slate)
				make(V(1.73,.41,10),shrine*C(x,y-.38,-1.65)*A(0,0,-s*(.29-i*.031)),rock,M.Slate)
			end
			for j=1,4 do
				local trunk=C(s*rand(18,29),0,-rand(34,42))
				local elbow=trunk*C(-s*4,14,0)
				branch(trunk.Position,elbow.Position,1.54)
				for i=1,4 do
					local point=elbow*C(rand(-8,8),rand(3,15),rand(-4,6))
					branch(elbow.Position,point.Position,.56)
					stamp("Crown",point,V(14,6,12),R(100+10*i,52+3*i,26),M.LeafyGrass)
				end
			end
		end
		local water=make(V(24,.12,75),C(52,.11,0),R(49,94,101),M.Glass)
		water.Reflectance,water.Transparency=.18,.19
		for i=1,28 do
			make(V(rand(.2,.65),.05,rand(2,12)),C(rand(41,57),.18,rand(-30,30)),R(134,172,169),M.Glass).Transparency=.38
		end
		for z=-24,24,16 do haze(C(42,.17,z),R(195,215,215),4,11,.8) end
		local pot=C(-15,.32,-22)
		solid(round(pot,2.8,1.65,iron,M.CorrodedMetal))
		round(pot*C(0,.84,0),3,.19,bronze,M.Metal)
		round(pot*C(0,.95,0),2.56,.07,coal,M.Basalt)
		for i=-3,3 do make(V(.15,.14,.14),pot*C(i*.2,.06,1.36),bronze,M.Metal,S.Ball) end
	else
		-- Broken cavern lip behind the opening pose. The viewing corridor
		-- from the stand-up camera through the spawn remains unobstructed.
		local cavern=Random.new(652)
		for _,s in {-1,1} do
			for j=0,4 do
				local u=j*.27
				local x=s*(13*math.cos(u)+1)
				local y=13.65*math.sin(u)+2.3
				local at=C(x,y,33+j*.28)*A(.04,s*.13,s*u)
				stamp("Basalt",at,V(7.42,10,13.45),coal:Lerp(rock,cavern:NextNumber(.13,.86)),M.Basalt)
				stamp("Crag",at*C(0,1.1,-4.87),V(4,6.4,5.12),rock,M.Rock)
			end
			for j=1,9 do
				local pos=C(s*cavern:NextNumber(9.7,13.8),.3,cavern:NextNumber(25,31))
				stamp("Crag",pos*A(.1,j,.05),V(2.1,cavern:NextNumber(1,3.71),2.67),ash:Lerp(coal,.51),M.Rock)
			end
			local at=C(s*7.88,0,30)
			for j=1,3 do
				local h=cavern:NextNumber(.36,1.02)
				local wax=at*C(j*.38,h*.5+.17,j%2*.41)
				round(wax,.29,h,R(180,146,104),M.SmoothPlastic)
				local flame=make(V(.15,.45,.15),wax*C(0,h*.5+.16,0),R(253,171,69),M.Neon,S.Ball)
				if j==2 then
					local glow=Instance.new("PointLight")
					glow.Range,glow.Brightness,glow.Color,glow.Parent=9,1.54,R(254,157,62),flame
				end
			end
		end
		stamp("Basalt",C(0,16.5,34),V(15,7,14),coal,M.Basalt)
		haze(C(-3,.33,32),R(121,151,177),1.32,9,.38)
		-- A cool fill down the centre keeps guard and cloth readable behind the torch pools.
		local fill=make(V(.1,.1,.1),C(-4,13,15),coal,M.Metal)
		fill.Transparency=1
		local wash=Instance.new("PointLight")
		wash.Color,wash.Range,wash.Brightness,wash.Parent=R(183,202,228),35,1.44,fill
		for _,s in {-1,1} do
			brazier(C(s*8.4,0,-39))
			banner(C(s*14,20,-40.5),15)
			for k=0,7 do
				local pos=C(s*(5+1.3*k),16.5-k*.46,-42)
				make(V(1.04,rand(2,7),1.15),pos*A(.03,0,-s*.06),iron,M.CorrodedMetal)
			end
		end
		local rim=make(V(.2,.2,.2),C(0,18,-23),coal,M.Metal)
		rim.Transparency=1
		light(rim,R(150,192,224),44,2.8)
		haze(C(0,.1,-26),R(119,146,162),3,15,.6)
	end
	require(script.Parent.Atmospherics)(group,grove)
	group.Parent=arena
end
