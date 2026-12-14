--!nonstrict
-- The two old pilgrim routes. All dressing is static or runs in native
-- particle emitters. Neither loop needs a server clock or a quest state.
local V,C,A,R=Vector3.new,CFrame.new,CFrame.Angles,Color3.fromRGB
local M,S=Enum.Material,Enum.PartType
local pi=math.pi
local pine,walnut,iron,rock,roof=R(90,61,44),R(58,37,29),R(49,43,39),R(88,88,79),R(44,57,60)
local brass,ink,red,paper,moss=R(177,122,55),R(25,28,28),R(143,43,26),R(235,204,150),R(85,99,50)
local sides={-1,1}
return function(stamp,part,pole,lamp,light)
	local random=Random.new(389)
	local function rand(a,b) return random:NextNumber(a,b) end
	local function textFace(p,face,line,tint)
		local gui=Instance.new("SurfaceGui")
		gui.Name,gui.Face,gui.LightInfluence="Inscription",face,.23
		gui.SizingMode,gui.PixelsPerStud=Enum.SurfaceGuiSizingMode.PixelsPerStud,38
		gui.MaxDistance,gui.Parent=52,p
		local words=Instance.new("TextLabel")
		words.Size,words.Position=UDim2.fromScale(.93,.87),UDim2.fromScale(.035,.065)
		words.TextScaled,words.BackgroundTransparency,words.Font=true,1,Enum.Font.Garamond
		words.Text,words.TextColor3,words.Parent=line,tint,gui
	end
	local function tablet(c,name)
		pole(c*C(0,2.45,0),5.15,.65,pine,M.Wood,true)
		local plaque=part(name,V(7,1.8,.43),c*C(0,4.55,0),ink,M.WoodPlanks)
		for _,s in sides do
			part("Gilt edge",V(7.25,.08,.47),c*C(0,4.55+s*.84,0),brass,M.Metal)
		end
		textFace(plaque,Enum.NormalId.Back,name,paper)
		textFace(plaque,Enum.NormalId.Front,name,paper)
	end
	local function lintel(c,w)
		part("Crossbeam",V(w,.85,1.16),c,walnut,M.Wood)
		for _,s in sides do
			local c1=c*C(s*(w*.5-.65),.54,0)*A(0,0,s*.32)
			part("Eave",V(3.9,.72,1.84),c1,roof,M.Slate)
			pole(c1*C(s*1.62,0,0)*A(0,0,pi/2),.3,1.89,brass,M.Metal)
		end
		part("Ridge",V(w-4,.71,1.83),c*C(0,.39,0),roof,M.Slate)
	end
	local function sealed(x,z,name)
		local side=math.sign(x)
		local c=CFrame.lookAt(V(x,0,z),V(x+side,0,z))
		-- Stone returns continue to the cliff on both sides. The structure
		-- has a solid core even where the two visible doors meet.
		local doors=part(name,V(13,12,1.6),c*C(0,6,0),walnut,M.WoodPlanks,nil,true)
		doors:SetAttribute("Locked",true)
		part("Retaining wall",V(52,16,1),c*C(0,6,-2),rock,M.Basalt,nil,true)
		for _,s in sides do
			for i=1,4 do
				stamp("Basalt",c*C(s*(9+i*4),6,-2)*A(0,i,0),V(11,rand(18,30),13),rock,M.Basalt)
			end
			for i=0,5 do
				part("Doorpost",V(3,2.4,4),c*C(7*s,1.19+2.42*i,0),rock:Lerp(ink,rand(.1,.4)),M.Slate,nil,true)
			end
			part("Strap",V(.38,11.9,.2),c*C(.22*s,6,.87),iron,M.CorrodedMetal)
			part("Bar",V(12.3,.55,.4),c*C(0,5.4+s*2.9,.99),iron,M.Metal)
			part("Brace",V(11,.62,.56),c*C(0,5.4,1.16)*A(0,0,s*.54),walnut,M.Wood)
			for j=-4,4 do
				part("Stud",V(.21,.19,.18),c*C(j*1.17,5.4+s*2.9,1.21),brass,M.Metal,S.Ball)
			end
			local foot=c*C(s*7.15,0,4.36)
			lamp(foot.X,foot.Z)
		end
		lintel(c*C(0,14,0),20)
		local title=part("Pass name",V(12,2.5,.67),c*C(0,11.07,1.1),ink,M.Slate)
		textFace(title,Enum.NormalId.Back,string.upper(name),paper)
		local seal=part("Seal",V(5.8,2.14,.34),c*C(0,5.45,1.62),red,M.Metal)
		textFace(seal,Enum.NormalId.Back,"LOCKED",paper)
		for _,s in sides do
			part("Gilt edge",V(6,.13,.41),c*C(0,5.45+s*1.02,1.62),brass,M.Metal)
		end
		-- Distant stepped silhouette, visible above the gate on approach.
		for i=1,5 do
			local high=20+i*7
			local w=33-i*3
			part("Distant wall",V(w-7,9,w-7),c*C(5,high-4,-42),walnut,M.Wood)
			for _,s in sides do
				part("Distant roof",V(w,1.86,w*.55),c*C(5,high,s*w*.25)*A(s*.35,0,0),roof,M.Slate)
			end
		end
	end

	-- Meadow boundary, broken hill line and distant crags. Keep geometry
	-- behind the exits so the inscriptions remain visible at eye height.
	local function rim(x,z,side)
		local h=rand(13,36)
		local at=C(x,h*.29,z)*A(.06,rand(-.46,.42),.08)
		stamp("Basalt",at,V(22,h,22),rock:Lerp(roof,rand(0,.95)),M.Rock)
		stamp("Canopy",C(x,h*.69,z),V(24,7,20),moss:Lerp(roof,rand(.1,.7)),M.LeafyGrass)
		local high=rand(39,93)
		stamp("Crag",C(x*1.43,high*.27,z*1.5+side*4)*A(0,rand(-.8,.71),-.17),
			V(42,high,34),R(72,91,92),M.Slate)
	end
	for _,s in sides do
		for i=-8,8 do rim(i*13,s*rand(62,66),s) end
		for i=-4,4 do
			if math.abs(i*13-24*s)>14 then rim(s*109,i*13,s) end
		end
	end

	-- The orchard thins at road level. Clumps of crowns and tapered fallen
	-- shade make the two banks distinct without a part for each individual leaf.
	local function orchard(x,z,redLeaf)
		local c=C(x,0,z)*A(0,rand(0,6.28),0)
		local h=rand(13,24)
		pole(c*C(0,h*.42,0),h*.88,2.27,walnut,M.Wood,true)
		for j=1,4 do
			local arm=c*C(0,h*.52,0)*A(0,j*2.4,rand(.44,.99))
			pole(arm*C(0,h*.22,0),h*.52,.87,pine,M.Wood)
			local tint=if redLeaf then R(155,52,24):Lerp(R(227,135,39),rand(.03,.72)) else moss:Lerp(roof,rand(.09,.65))
			stamp("Canopy",arm*C(0,h*.5,0)*A(0,0,-.64),V(16,7.35,14),tint,M.LeafyGrass)
		end
		if redLeaf then
			local anchor=part("Leaf fall",V(10,.2,9),c*C(0,h*.64,0),ink,M.Slate)
			anchor.Transparency,anchor.CastShadow=1,false
			local fall=Instance.new("ParticleEmitter")
			fall.Texture="rbxasset://textures/particles/sparkles_main.dds"
			fall.Lifetime,fall.Speed,fall.Rate=NumberRange.new(3,6),NumberRange.new(.5,1.25),3
			fall.Drag,fall.Acceleration,fall.RotSpeed=.47,V(1.3,-2.2,-.52),NumberRange.new(-67,67)
			fall.Size,fall.Color=NumberSequence.new(.17,.11),ColorSequence.new(R(255,181,69),R(175,55,21))
			fall.Transparency,fall.LightEmission,fall.Parent=NumberSequence.new(.04,.85),.23,anchor
		end
	end
	for _,p in {{-81,39},{-65,15},{-85,-40},{-36,-33},{27,31},{46,-39},{80,-9},{79,39},{14,49},{-14,45},{-43,38},{-79,-12}} do
		orchard(p[1],p[2],p[1]<0 or p[2]>0)
	end

	local function trail(points)
		local prev
		for _,xy in points do
			local dest=V(xy[1],0,xy[2])
			if prev then
				local n=math.ceil((prev-dest).Magnitude/4.8)
				for k=1,n do
					local at=CFrame.lookAt(prev:Lerp(dest,(k-.5)/n),dest)
					local mud=part("Pilgrim track",V(.13,rand(6.8,8.6),rand(8.4,10.4)),
						at*C(0,rand(-.059,-.022),0)*A(0,rand(-.25,.25),pi/2),
						R(124,100,73):Lerp(rock,rand(.11,.61)),M.Ground,S.Cylinder)
					mud.CastShadow=false
					local flank=if k%2==0 then 1 else -1
					local verge=at*C(flank*rand(4,6),.43,0)
					stamp("Reeds",verge,V(4.8,rand(1.24,2.3),4.25),moss:Lerp(paper,rand(.01,.32)),M.Grass)
					stamp("Chip",at*C(flank*3.4,.06,0),V(1.1,.23,2.02),rock,M.Slate)
				end
			end
			prev=dest
		end
	end
	trail({{-8,28},{-26,33},{-54,24},{-58,7}})
	trail({{-58,-7},{-58,-25},{-94,-25}})
	trail({{-58,-25},{-38,-21},{-17,-20},{-4,-28}})
	trail({{-2,32},{14,23},{37,23},{60,24},{94,24}})
	trail({{61,7},{60,24}})
	trail({{61,-7},{60,-24},{38,-28},{16,-18}})

	-- A cast bell in the walled orange grove.
	local bell=C(-54,0,35)
	for _,s in sides do
		pole(bell*C(s*5.55,6.5,0),13,1.52,red,M.Wood,true)
		for _,y in {1,10.8,12.5} do pole(bell*C(s*5.55,y,0),.41,1.84,brass,M.Metal) end
		for j=1,4 do
			local c=bell*C(s*(7+j*3),1.9,1.1)
			stamp("Basalt",c,V(4.6,rand(4,7),4.39),rock,M.Slate)
		end
	end
	lintel(bell*C(0,13,0),17)
	pole(bell*C(0,11.4,0),2.9,.5,iron,M.Metal)
	pole(bell*C(0,7.97,0),5.5,5.45,brass,M.CorrodedMetal)
	for j=1,6 do
		local width=if j<4 then 7.1-j*.43 else 5.73
		pole(bell*C(0,4.69+j*.52,0),.51,width,if j%2==0 then brass else iron,M.Metal)
	end
	pole(bell*C(0,4.37,0),1.66,.53,iron,M.Metal)
	lamp(-46,30)
	tablet(C(-45,0,21)*A(0,1.27,0),"Bell Garden")

	-- The abandoned mill has an overshot wooden wheel sunk into the stream.
	local mill=C(-70,0,-13)
	part("Mill",V(12,11,12),mill*C(0,5.5,0),walnut,M.WoodPlanks,nil,true)
	for _,s in sides do
		part("Eave",V(16,1,9),mill*C(0,11.8,s*3.7)*A(.43*s,0,0),roof,M.Slate)
		for _,q in sides do pole(mill*C(s*6.1,5.4,q*6.1),11,1.1,pine,M.Wood,true) end
		for i=-2,2 do
			part("Window",V(1.58,2.17,.18),mill*C(i*1.93,7.9,s*6.06),R(214,106,42),M.Neon)
		end
		for _,h in {6.6,9.2} do part("Sill",V(12,.37,.41),mill*C(0,h,s*6.14),iron,M.Metal) end
	end
	local wheel=mill*C(0,4.8,8.5)
	pole(wheel*A(pi/2,0,0),6,1.3,iron,M.CorrodedMetal)
	for i=1,16 do
		local at=wheel*A(0,0,i*pi/8)
		part("Bucket",V(2.56,.48,2.4),at*C(0,6.03,0),pine,M.Wood)
		if i%2==0 then part("Spoke",V(.47,6,.55),at*C(0,3,0),walnut,M.Wood) end
		part("Rim",V(2.47,.37,.21),at*C(0,5.79,1.23),iron,M.CorrodedMetal)
	end
	lamp(-64,-20)
	tablet(C(-50,0,-28)*A(0,.84,0),"Ember Mill")

	-- Ruins of a roofless court. A fluted pillar marks the eastern bridge.
	for i=1,11 do
		local angle=.17+i*pi/12
		local c=C(60+math.cos(angle)*13,0,30+math.sin(angle)*13)
		local h=rand(4,16)
		pole(c*C(0,h*.5,0),h,2.46,rock,M.Slate,true)
		for _,y in {.36,h-.45} do pole(c*C(0,y,0),.85,3.25,roof,M.Basalt) end
		if i%3==1 then
			local panel=c*C(0,h*.61,-1.29)
			part("Votive",V(1.63,h*.63,.1),panel,red,M.Fabric)
			part("Sunburst",V(.89,.89,.12),panel*A(0,0,.785),brass,M.Metal)
		end
	end
	lamp(54,31)
	tablet(C(50,0,20)*A(0,-1.3,0),"Pilgrim Court")

	local watch=C(61,0,-36)
	for _,s in sides do
		for _,q in sides do
			local foot=watch*C(s*5,0,q*4.4)
			pole(foot*C(0,11.52,0),24,1.2,walnut,M.Wood,true)
			part("Crossbrace",V(12.96,.57,.5),watch*C(0,6,q*4.4)*A(0,0,.67*s),pine,M.Wood)
		end
		part("Landing",V(13,.5,11),watch*C(0,14+s*2,0),pine,M.WoodPlanks,nil,true)
		part("Roof",V(16,1,8.2),watch*C(0,24,s*3.7)*A(.44*s,0,0),roof,M.Slate)
		part("Pennant",V(2.78,7,.15),watch*C(s*5.4,17,5.2),red,M.Fabric)
	end
	local beacon=pole(watch*C(0,19,0),3,2.71,R(246,138,56),M.Neon)
	light(beacon,2.74,19)
	lamp(54,-29)
	tablet(C(49,0,-22)*A(0,-.9,0),"Fisher’s Watch")
	sealed(-94,-25,"Ashen Pass")
	sealed(94,24,"Salt Road")
end
