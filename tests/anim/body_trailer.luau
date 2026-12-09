-- test body: trailer/src/AnimV2.luau on two mock characters (Crone at 3.52832 studs per metre, Vane at 5.4914)
-- compared with where Blender puts roots, hands, feet, heads, blades and the clash point.
local G = 2.0
math.randomseed(11)
local function rnd() local ax = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5); return CFrame.fromAxisAngle(ax.Unit, math.random() * 6) end
local function makeModel(studs)
	local rootPart = { Name = "RootPart", CFrame = CFrame.new(Vector3.new(3, 9, -4)) }
	local list, byName = {}, {}
	local BoneMT = {}
	BoneMT.__index = function(b, k)
		if k == "WorldCFrame" then return (b.parent and b.parent.WorldCFrame or rootPart.CFrame) * b.CFrame end
		if k == "TransformedWorldCFrame" then return (b.parent and b.parent.TransformedWorldCFrame or rootPart.CFrame) * b.CFrame * b.Transform end
		return nil
	end
	local restRel = {}
	for _, b in E.bones do
		restRel[b.n] = CFrame.new(Vector3.new(b.h[1], b.h[2], b.h[3]) * studs) * (CFrame.new(0, 0, 0, b.q[1], b.q[2], b.q[3], b.q[4]) * rnd())
		local bone = setmetatable({ Name = b.n, Transform = CFrame.identity, parent = b.p and byName[b.p] or nil, IsA = function(_, c) return c == "Bone" end }, BoneMT)
		bone.CFrame = (b.p and restRel[b.p]:Inverse() or CFrame.identity) * restRel[b.n]
		byName[b.n] = bone; table.insert(list, bone)
	end
	rootPart.GetDescendants = function() return list end
	local model = { PrimaryPart = rootPart }
	function model:FindFirstChild(n) return n == "RootPart" and rootPart or nil end
	function model:GetAttribute() return nil end
	function model:PivotTo(cf) rootPart.CFrame = cf end
	return model, byName
end
local crone, cb = makeModel(3.52832)
local vane, vb = makeModel(3.52832 * 1.556399941444397)
local anim = Anim.new({ crone = crone, vane = vane, groundY = G })
print("steps", #Anim.STEPS, "first", Anim.STEPS[1].t, Anim.STEPS[1].who, Anim.STEPS[1].foot)
local worst, where = 0, ""
local function near(label, got, want, tol)
	local d = (got - (Vector3.new(want[1], want[2], want[3]))).Magnitude
	if d / tol > worst then worst = d / tol; where = string.format("%s off by %.4f (allowed %.3f)", label, d, tol) end
end
local up = Vector3.new(0, G, 0)
for fstr, exp in X do
	local f = tonumber(fstr)
	local t = f / 30
	if t > Anim.T_HIT then t += 0.14 end -- hitstop shifts pose time
	local s = anim:step(t)
	assert(s.pos and s.look and s.fov, "shot state")
	for who, bones in { crone = cb, vane = vb } do
		local e = exp[who]
		local m = (who == "crone") and crone or vane
		near(who .. " root@" .. fstr, m.PrimaryPart.CFrame.Position - up, e.root, 0.02)
		near(who .. " hand@" .. fstr, bones.hand_r.TransformedWorldCFrame.Position - up, e.hand, 0.05)
		near(who .. " foot_l@" .. fstr, bones.foot_l.TransformedWorldCFrame.Position - up, e.foot_l, 0.05)
		near(who .. " head@" .. fstr, bones.head.TransformedWorldCFrame.Position - up, e.head, 0.05)
		local p0, p1 = anim:bladePoint(who, 0), anim:bladePoint(who, 1)
		near(who .. " blade@" .. fstr, p1 - p0, e.blade, 0.02)
	end
	if exp.contact then
		local c, gap = anim:clashPoint()
		c -= up
		print(string.format("frame %s clash point %.2f %.2f %.2f (blade centre lines %.2f studs apart), Blender aim point %.2f %.2f %.2f", fstr, c.X, c.Y, c.Z, gap, exp.contact[1], exp.contact[2], exp.contact[3]))
		-- the aim point is a keying target near the blades, not on them: the blades themselves must meet (gap) close to it
		near("clash@" .. fstr, c, exp.contact, 0.7)
		if gap / 0.45 > worst then worst = gap / 0.45; where = string.format("blades %.2f studs apart at frame %s (allowed 0.45)", gap, fstr) end
	end
end
anim:reset()
print("worst: " .. where)
print(worst <= 1 and "PASS" or "FAIL")
