--!nonstrict
-- Server decoder for the bundled clothed cast. Only the finished session content replicates.
local AssetService=game:GetService("AssetService")
local encoding=game:GetService("EncodingService")
local E={}
local function read(group,name)
    local folder=group:WaitForChild(name,10)
    local blocks={}
    for i=1,#folder:GetChildren() do blocks[i]=folder[tostring(i)].Value end
    local text=table.concat(blocks)
    if name=="manifest" then return game:GetService("HttpService"):JSONDecode(text) end
    return encoding:DecompressBuffer(encoding:Base64Decode(buffer.fromstring(text)),Enum.CompressionAlgorithm.Zstd)
end
-- bones: array of { name, parent (index or nil), cf (mesh space) }
function E.mesh(buf: buffer, bones)
	local nV, nT = buffer.readu32(buf, 0), buffer.readu32(buf, 4)
	local oP = 8; local oN = oP + nV * 12; local oU = oN + nV * 3; local oB = oU + nV * 8; local oW = oB + nV * 4; local oI = oW + nV * 4
	local em = assert(AssetService:CreateEditableMesh(), "No editable mesh budget")
	local bid = table.create(#bones)
	for i, b in ipairs(bones) do
		bid[i] = em:AddBone({ Name = b.name, ParentId = b.parent and bid[b.parent] or nil, CFrame = b.cf, Virtual = false })
	end
	local vid, nid, uid = table.create(nV), table.create(nV), table.create(nV)
	local f32, i8, u8 = buffer.readf32, buffer.readi8, buffer.readu8
	for i = 0, nV - 1 do
		local p = oP + i * 12
		local v = em:AddVertex(Vector3.new(f32(buf, p), f32(buf, p + 4), f32(buf, p + 8)))
		vid[i + 1] = v
		p = oN + i * 3
		nid[i + 1] = em:AddNormal(Vector3.new(i8(buf, p) / 127, i8(buf, p + 1) / 127, i8(buf, p + 2) / 127))
		p = oU + i * 8
		uid[i + 1] = em:AddUV(Vector2.new(f32(buf, p), f32(buf, p + 4)))
		local ids, ws = {}, {}
		for k = 0, 3 do
			local w = u8(buf, oW + i * 4 + k)
			if w > 0 then ids[#ids + 1] = bid[u8(buf, oB + i * 4 + k) + 1]; ws[#ws + 1] = w / 255 end
		end
		em:SetVertexBones(v, ids); em:SetVertexBoneWeights(v, ws)
		if i % 4000 == 3999 then task.wait() end
	end
	local u32 = buffer.readu32
	for t = 0, nT - 1 do
		local p = oI + t * 12
		local a, b, c = u32(buf, p) + 1, u32(buf, p + 4) + 1, u32(buf, p + 8) + 1
		local f = em:AddTriangle(vid[a], vid[b], vid[c])
		em:SetFaceNormals(f, { nid[a], nid[b], nid[c] })
		em:SetFaceUVs(f, { uid[a], uid[b], uid[c] })
		if t % 4000 == 3999 then task.wait() end
	end
	local content = Content.fromObject(em)
    local result,baked=AssetService:CreateDataModelContentAsync(content)
    em:Destroy()
    assert(result==Enum.CreateContentResult.Success,tostring(result))
    return AssetService:CreateMeshPartAsync(baked,{CollisionFidelity=Enum.CollisionFidelity.Box,RenderFidelity=Enum.RenderFidelity.Precise})
end
local rgb=Color3.fromRGB
local cloth={Gambeson=rgb(48,58,65),Tabard=rgb(42,77,81),Shawl=rgb(132,49,32),Shirt=rgb(68,71,67),
    Trousers=rgb(48,45,44),TunicSkirt=rgb(66,51,42),ArmWraps=rgb(151,118,83),ChestWrap=rgb(138,116,88)}
local hide={Leather=rgb(77,46,31),Belt=rgb(82,50,35),Boots=rgb(54,37,29),Torso=rgb(105,75,54)}

local function vec(p) return Vector3.new(p[1],p[2],p[3]) end
return function(bundle)
    local group=game:GetService("ServerStorage").Cast[bundle]
    local man=read(group,"manifest")
    local model=Instance.new("Model")
    local root=Instance.new("Part")
    root.Name,root.Anchored,root.Transparency,root.CanCollide,root.CanTouch,root.CanQuery="RootPart",true,1,false,false,false
    root.CFrame,root.Parent=CFrame.identity,model
    model.PrimaryPart=root
    local bones,frames,index={},{},{}
    for i,b in man.bones do
        local node=Instance.new("Bone")
        local cf=CFrame.new(vec(b.pos))
        node.Name,node.CFrame,node.Parent=b.n,(frames[b.p] or CFrame.identity):ToObjectSpace(cf),bones[b.p] or root
        bones[b.n],frames[b.n],index[b.n]=node,cf,i
    end
    for _,p in man.parts do
        if p.n=="C3_Sword" then
            local broken=table.clone(p)
            broken.broken=true
            table.insert(man.parts,broken)
            break
        end
    end
    for _,p in man.parts do
        local centre=CFrame.new(vec(p.centre))
        local spec={}
        for i,b in man.bones do spec[i]={name=b.n,parent=index[b.p],cf=centre:ToObjectSpace(frames[b.n])} end
        local bytes=read(group,p.n)
        if p.broken then
            -- Fold only the tip back to a jagged fracture line, leaving the grip in its original pose.
            local count=buffer.readu32(bytes,0)
            for i=0,count-1 do
                local off=8+i*12
                local point=vec(p.centre)+Vector3.new(buffer.readf32(bytes,off),buffer.readf32(bytes,off+4),buffer.readf32(bytes,off+8))
                local d=point-frames.hand_r.Position
                if d.Magnitude>1.35 then
                    local tip=frames.hand_r.Position+d.Unit*(1.35+.09*math.sin(point.X*41))-vec(p.centre)
                    buffer.writef32(bytes,off,tip.X)
                    buffer.writef32(bytes,off+4,tip.Y)
                    buffer.writef32(bytes,off+8,tip.Z)
                end
            end
        end
        local part=E.mesh(bytes,spec)
        local name=if p.broken then "Broken" else p.n:gsub("^[^_]+_","")
        part.Name,part.CFrame,part.Massless=name,centre,true
        part.CanCollide,part.CanTouch,part.CanQuery=false,false,false
        pcall(function() part.DoubleSided=true end)
        if p.tex then
            local t=man.textures[p.tex]
            local size=Vector2.new(t.w,t.h)
            local img=assert(AssetService:CreateEditableImage({Size=size}), "No editable image budget")
            img:WritePixelsBuffer(Vector2.zero,size,read(group,"tex_"..p.tex))
            local map=Content.fromObject(img)
            part.Color=if name=="Head" or name=="Body" then rgb(188,169,157) else rgb(238,228,218)
            local result,baked=AssetService:CreateDataModelContentAsync(map)
            img:Destroy()
            assert(result==Enum.CreateContentResult.Success,tostring(result))
            part.TextureContent=baked
        elseif cloth[name] or hide[name] then
            part.Material=if hide[name] then Enum.Material.Leather else Enum.Material.Fabric
            part.Color=cloth[name] or hide[name]
        else
            part.Material=Enum.Material.Metal
            if name=="Iron0" or name=="Iron3" or name=="Iron5" then part.Material=Enum.Material.CorrodedMetal end
            part.Color=if name=="Keys" then rgb(198,143,68) elseif (name=="Sword" or name=="Broken") then rgb(161,120,88) elseif name=="Iron0" then rgb(95,109,119) elseif name=="LongToll" then rgb(184,178,148) else rgb(122,131,134)
        end
        local motor=Instance.new("Motor6D")
        motor.Part0,motor.Part1,motor.C0,motor.Parent=root,part,centre,part
        part.Parent=model
        task.wait()
    end
    model:SetAttribute("Parts",#man.parts)
    model:SetAttribute("Bones",#man.bones)
    local maps=0
    for _,p in man.parts do if p.tex then maps+=1 end end
    model:SetAttribute("Maps",maps)
    return model
end
