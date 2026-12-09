-- GOR local mesh builder. Turns the data files written by art/tools/emesh_export.py into skinned MeshParts
-- with EditableMesh / EditableImage. Nothing is uploaded: the result lives only in this Studio session
-- (it is not saved with the place), so it is a preview route for when the 3D importer cannot be used.
-- Usage (Edit mode, repo served by `python3 -m http.server 8765`):
--   local E = loadstring(game:GetService("HttpService"):GetAsync("http://127.0.0.1:8765/trailer/build/emesh.luau", true))()
--   return E.build({ base = "http://127.0.0.1:8765/trailer/emesh/vane2/", name = "Vane", skeleton = workspace.Vane, reuse = {...} })
local AssetService = game:GetService("AssetService")
local HttpService = game:GetService("HttpService")
local E = {}

local T = table.create(256, 0)
do
	local a = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
	for i = 1, 64 do T[a:byte(i) + 1] = i - 1 end
end
function E.b64(s: string): buffer
	local n = #s
	local pad = (s:sub(-2) == "==" and 2) or (s:sub(-1) == "=" and 1) or 0
	local src = buffer.fromstring(s)
	local out = buffer.create(n / 4 * 3)
	local o = 0
	for i = 0, n - 4, 4 do
		local v = T[buffer.readu8(src, i) + 1] * 262144 + T[buffer.readu8(src, i + 1) + 1] * 4096 + T[buffer.readu8(src, i + 2) + 1] * 64 + T[buffer.readu8(src, i + 3) + 1]
		buffer.writeu8(out, o, v // 65536); buffer.writeu8(out, o + 1, (v // 256) % 256); buffer.writeu8(out, o + 2, v % 256)
		o += 3
	end
	if pad == 0 then return out end
	local cut = buffer.create(n / 4 * 3 - pad); buffer.copy(cut, 0, out, 0, n / 4 * 3 - pad)
	return cut
end

local function get(url) return HttpService:GetAsync(url, true) end

-- bones: array of { name, parent (index or nil), cf (mesh space) }
function E.mesh(buf: buffer, bones, bake: boolean)
	local nV, nT = buffer.readu32(buf, 0), buffer.readu32(buf, 4)
	local oP = 8; local oN = oP + nV * 12; local oU = oN + nV * 3; local oB = oU + nV * 8; local oW = oB + nV * 4; local oI = oW + nV * 4
	local em = AssetService:CreateEditableMesh()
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
	if bake then
		local ok, res, baked = pcall(function() return AssetService:CreateDataModelContentAsync(content) end)
		if ok and baked then content = baked; em:Destroy() else warn("emesh bake failed", res) end
	end
	local part = AssetService:CreateMeshPartAsync(content, { CollisionFidelity = Enum.CollisionFidelity.Box, RenderFidelity = Enum.RenderFidelity.Precise })
	return part, nV, nT
end

-- returns editable content (needed by CreateSurfaceAppearanceAsync; client-local, not replicated) and, when bake is on,
-- baked content (plain texture use, replicates)
function E.image(buf: buffer, w: number, h: number, bake: boolean)
	local img = AssetService:CreateEditableImage({ Size = Vector2.new(w, h) })
	img:WritePixelsBuffer(Vector2.zero, Vector2.new(w, h), buf)
	local content = Content.fromObject(img)
	local baked = nil
	if bake then
		local ok, res, c = pcall(function() return AssetService:CreateDataModelContentAsync(content) end)
		if ok and c then baked = c else warn("image bake failed", res) end
	end
	return content, baked
end

-- opts: base (url of the data folder), name (model name), skeleton (Model with RootPart + Bones; cloned, not changed),
-- reuse = { [materialName] = partNameInSkeletonModel }  -> copies that part's SurfaceAppearance (already uploaded maps),
-- alpha = { [partSuffix] = true } -> SurfaceAppearance AlphaMode Transparency, bake (default true), rename = { from, to } part prefix.
function E.build(opts)
	local log = {}
	local bake = opts.bake ~= false
	local man = HttpService:JSONDecode(get(opts.base .. "manifest.json"))
	local src = opts.skeleton
	local model = Instance.new("Model"); model.Name = opts.name
	local root = src.RootPart:Clone()
	for _, d in root:GetDescendants() do if d:IsA("Bone") then d.Transform = CFrame.identity end end
	for _, c in root:GetChildren() do if not c:IsA("Bone") then c:Destroy() end end
	root.CFrame = CFrame.identity; root.Anchored = true; root.Parent = model; model.PrimaryPart = root
	local byName = {}
	for _, d in root:GetDescendants() do if d:IsA("Bone") then byName[d.Name] = d end end
	local rel = {}   -- bone -> CFrame in root space
	local function relOf(b)
		if rel[b] then return rel[b] end
		local p = b.Parent
		local r = (p:IsA("Bone") and relOf(p) or CFrame.identity) * b.CFrame
		rel[b] = r; return r
	end
	local added = 0
	for _, mb in ipairs(man.bones) do   -- bones the skeleton model does not have yet (face bones): identity rotation in root space
		if not byName[mb.n] then
			local parent = mb.p and byName[mb.p] or root
			local b = Instance.new("Bone"); b.Name = mb.n
			local target = CFrame.new(mb.pos[1], mb.pos[2], mb.pos[3])
			b.CFrame = (parent:IsA("Bone") and relOf(parent) or CFrame.identity):ToObjectSpace(target)
			b.Parent = parent; byName[mb.n] = b; added += 1
		end
	end
	local index = {}
	for i, mb in ipairs(man.bones) do index[mb.n] = i end
	local textures = {}
	for tname, t in pairs(man.textures) do
		local edit, baked = E.image(E.b64(get(opts.base .. "tex_" .. tname .. ".b64")), t.w, t.h, bake)
		textures[tname] = { edit = edit, baked = baked }
		task.wait()
	end
	local tris = 0
	for _, p in ipairs(man.parts) do
		local centre = Vector3.new(p.centre[1], p.centre[2], p.centre[3])
		local bones = table.create(#man.bones)
		for i, mb in ipairs(man.bones) do
			bones[i] = { name = mb.n, parent = mb.p and index[mb.p] or nil, cf = CFrame.new(-centre) * relOf(byName[mb.n]) }
		end
		local part, nV, nT = E.mesh(E.b64(get(opts.base .. p.n .. ".b64")), bones, bake)
		tris += nT
		local short = p.n:gsub("^[^_]+_", "")
		part.Name = (opts.prefix or "") .. short
		part.CanCollide = false; part.CanTouch = false; part.CanQuery = false; part.Massless = true; part.Anchored = false
		part.CFrame = CFrame.new(centre)
		local m = Instance.new("Motor6D"); m.Name = part.Name .. "Motor6D"; m.Part0 = root; m.Part1 = part; m.C0 = CFrame.new(centre); m.Parent = part
		local from = (opts.reuse and opts.reuse[p.mat]) or p.mat
		local donor = from and src:FindFirstChild(from)
		local sa = donor and donor:FindFirstChildOfClass("SurfaceAppearance")
		if sa then
			sa:Clone().Parent = part
		elseif donor then
			part.Material = donor.Material; part.Color = donor.Color
		elseif p.tex and textures[p.tex] then
			local tx = textures[p.tex]
			local ok, made = false, nil
			if not opts.plainTextures then
				-- baked content can be assigned to the map properties from plugin-level code (command bar, MCP) and survives into Play;
				-- CreateSurfaceAppearanceAsync works from any script but only with live EditableImages, which a play session loses
				ok, made = pcall(function() local sa = Instance.new("SurfaceAppearance"); sa.ColorMapContent = tx.baked; return sa end)
				if not ok or not tx.baked then ok, made = pcall(function() return AssetService:CreateSurfaceAppearanceAsync({ ColorMap = tx.edit }) end) end
			end
			if ok and made then
				if opts.alpha and opts.alpha[short] then made.AlphaMode = Enum.AlphaMode.Transparency end
				made.Parent = part
			else
				part.TextureContent = tx.baked or tx.edit
				if not opts.plainTextures then table.insert(log, "SA failed for " .. p.n .. ": " .. tostring(made)) end
			end
		end
		part.Parent = model
		table.insert(log, string.format("%s %d v %d t skinned=%s", part.Name, nV, nT, tostring(part.HasSkinnedMesh)))
		task.wait()
	end
	model:SetAttribute("GOR_EMesh", man.name)
	return model, { tris = tris, addedBones = added, log = log }
end

return E
