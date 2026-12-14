--!nonstrict
-- Shared sculpted basalt, canopy and reeds. Compute convex collision once
-- per rock template. Only substantial ground-level stones need physics.
local assets=game:GetService("AssetService")
local V,C,A=Vector3.new,CFrame.new,CFrame.Angles
local pi=math.pi
local cache={}
local function template(name,seed)
	local rng=Random.new(seed)
	local function rand(lo,hi) return rng:NextNumber(lo,hi) end
	local mesh=assert(assets:CreateEditableMesh())
	local function triangle(a,b,c)
		local f=mesh:AddTriangle(a,b,c)
		local n=mesh:AddNormal()
		mesh:SetFaceNormals(f,{n,n,n})
	end
	local function crag(origin,size,layers,sides,rough)
		local rings={}
		local skew=V(rand(-.22,.22),0,rand(-.19,.19))
		local ribs={}
		for j=1,sides do ribs[j]=rand(.79,1.11) end
		for i=0,layers do
			local y=2*i/layers-1
			local ring={}
			for j=1,sides do
				local theta=(j+rand(-.13,.13))*2*pi/sides
				local r=(1-y^6)^.32*ribs[j]*rand(1-rough,1+rough)
				local point=V(math.cos(theta)*r,y+rand(-.11,.11),math.sin(theta)*r)+skew*y
				if math.abs(y)==1 then point=V(0,y,0)+skew*y end
				ring[j]=if j>1 and math.abs(y)==1 then ring[1] else mesh:AddVertex(origin+size*point)
			end
			if i>0 then
				local low=rings[i]
				for j=1,sides do
					local k=j%sides+1
					if i>1 then triangle(low[j],ring[j],low[k]) end
					if i<layers then triangle(low[k],ring[j],ring[k]) end
				end
			end
			rings[i+1]=ring
		end
	end
	local function leaf(start,bend,tip,width)
		local a=mesh:AddVertex(start)
		local b=mesh:AddVertex(bend-width)
		local c=mesh:AddVertex(tip)
		local d=mesh:AddVertex(bend+width)
		triangle(a,b,c)
		triangle(a,c,d)
		triangle(a,c,b)
		triangle(a,d,c)
	end
	if name=="Palm" then
		-- A whole fan in a single mesh, with a folded midrib and drooping tips.
		for i=1,11 do
			local rot=A(0,i*2.4,0)
			local f,w=rot.LookVector,rot.RightVector
			local h=rand(.37,1.18)
			local start=V(0,0,0)
			local mid=f*.47+V(0,h*.74,0)
			local tip=f*rand(.7,1.14)+V(0,h,0)
			leaf(start,mid,tip,w*rand(.09,.17))
			leaf(mid,f*.84+V(0,h*.95,0),tip-V(0,.18,0),w*.065)
		end
	elseif name=="Crown" or name=="Canopy" then
		local far=name=="Canopy"
		for i=1,if far then 9 else 14 do
			local theta=i*2.4
			local pos=V(math.cos(theta),rand(-.18,.17),math.sin(theta))*rand(.08,.66)
			crag(pos,V(rand(.29,.56),rand(.16,.36),rand(.3,.49)),if far then 3 else 4,if far then 6 else 7,.27)
			for j=1,if far then 7 else 22 do
				local dir=V(rand(-1,1),rand(-.4,.6),rand(-1,1)).Unit
				local side=dir:Cross(Vector3.yAxis)
				local start=pos+dir*.17
				leaf(start,start+dir*.27,start+dir*.51-Vector3.yAxis*.18,side*(if far then .16 else .1))
			end
		end
	elseif name=="Chip" then
		crag(V(0,0,0),V(1,1,1),4,7,.15)
	elseif name=="Reeds" then
		for i=1,105 do
			local start=V(rand(-1,1),0,rand(-1,1))
			local dir=A(0,rand(0,2*pi),0).LookVector
			local h=rand(.25,1.32)
			leaf(start,start+dir*.11+V(0,h*.61,0),start+dir*rand(.19,.58)+V(0,h,0),dir:Cross(Vector3.yAxis)*rand(.012,.047))
		end
	else
		crag(V(0,0,0),V(1,1,1),9,15,.14)
	end
	local result,data=assets:CreateDataModelContentAsync(Content.fromObject(mesh))
	mesh:Destroy()
	assert(result==Enum.CreateContentResult.Success)
	local function build(fidelity)
		return assets:CreateMeshPartAsync(data,{RenderFidelity=Enum.RenderFidelity.Precise,CollisionFidelity=fidelity})
	end
	local part
	if name=="Crag" or name=="Basalt" then
		local ok,hull=pcall(build,Enum.CollisionFidelity.Hull)
		if ok then part=hull end
	end
	-- Preserve the rendered mesh even on a server that cannot cook a hull.
	if not part then part=build(Enum.CollisionFidelity.Box) end
	part.Anchored,part.CanCollide,part.CanQuery,part.CanTouch=true,false,false,false
	part.Name=name
	cache[name]=part
end
return function(parent,grove,openFord)
	local rng=Random.new(if grove then 211 else 761)
	local function rand(lo,hi) return rng:NextNumber(lo,hi) end
	local names=if grove then {"Basalt","Crag","Crown","Reeds","Canopy","Palm","Chip"} else {"Basalt","Crag","Chip"}
	for i,name in names do
		if not cache[name] then
			local ok,problem=pcall(template,name,122+i*7)
			if not ok then warn("Local scenery fallback",name,problem) end
		end
	end
	local function stamp(name,at,size,tint,material)
		if name=="Crag" and size.Y<.85 then name="Chip" end
		local p=if cache[name] then cache[name]:Clone() else Instance.new("Part")
		if not cache[name] then
			p.Name=name
			local shape=Instance.new("SpecialMesh")
			shape.MeshType=if name=="Reeds" or name=="Palm" then Enum.MeshType.Wedge else Enum.MeshType.Sphere
			shape.Parent=p
		end
		local solid=(name=="Crag" or name=="Basalt") and material~=Enum.Material.Wood
			and size.Y>=1.75 and at.Y+size.Y*.5>1.35 and at.Y-size.Y*.5<7
			and math.abs(at.X)<(if openFord then 111 else 55) and math.abs(at.Z)<(if openFord then 66 else 55)
		p.Anchored,p.CanQuery,p.CanCollide,p.CanTouch=true,solid,solid,false
		p.CastShadow=name~="Reeds" and name~="Chip" and name~="Palm"
		p.Size,p.CFrame,p.Material,p.Color=size,at,material,tint
		p.Parent=parent
		return p
	end
	if openFord then return stamp end
	local rgb,m=Color3.fromRGB,Enum.Material
	local slate,basalt,green=rgb(67,70,72),rgb(39,44,46),rgb(63,81,41)
	for i=1,59 do
		local tilt=A(0,i*2*pi/59,0)
		local bank=tilt*C(0,0,-rand(47,55))
		local river=grove and bank.X>36
		if not grove then
			-- Continuous lining behind the broken rock face, right up to the vault.
			local wall=Instance.new("Part")
			wall.Anchored,wall.CanCollide,wall.CanQuery,wall.CanTouch=true,false,false,false
			wall.Size,wall.CFrame=V(8,49,5),tilt*C(0,22,-62)
			wall.Color,wall.Material,wall.Parent=basalt,m.Basalt,parent
			if bank.Z<0 and math.abs(bank.X)<16 then continue end
		end
		local h=if grove then rand(6,17) else rand(21,47)
		local at=bank*C(0,h*.31,if river then -27 else -4)*A(rand(-.25,.16),rand(-.65,.65),rand(-.21,.22))
		local tint=basalt:Lerp(slate,rand(.04,1))
		stamp(if i%2==0 then "Crag" else "Basalt",at,V(rand(11,19),h*1.42,rand(10,18)),tint,m.Rock)
		if grove then
			local distance=if river then 92 else 76
			local high=rand(31,68)
			stamp("Crag",tilt*C(0,high*.31,-distance),V(rand(18,39),high,rand(12,29)),rgb(57,75,75),m.Slate)
			stamp("Canopy",tilt*C(0,h*.92,if river then -73 else -51),V(17,6,12),green:Lerp(rgb(30,49,36),rand(0,.8)),m.LeafyGrass)
			for j=1,3 do
				local plants=tilt*C(rand(-3,3),.76,-rand(28,42))
				if plants.X<37 then stamp("Reeds",plants,V(6,rand(1.4,2.9),4),green:Lerp(rgb(150,119,58),rand(0,.65)),m.Grass) end
			end
		end
		for j=1,7 do
			local r=rand(23,43)
			local size=rand(.12,.53)*(if r>37 then 4 else 1)
			local pos=tilt*C(rand(-4,4),size*.18,-r)*A(rand(-.3,.3),rand(0,6),rand(-.3,.3))
			if not grove or pos.X<39 then stamp("Crag",pos,V(size*2,size,size*1.4),tint,m.Slate) end
		end
	end
	return stamp
end
