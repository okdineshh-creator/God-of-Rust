local SCALE = 3.52832
math.randomseed(7)
local function rnd() local ax = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5); local n = math.sqrt(ax:Dot(ax)); return CFrame.fromAxisAngle(ax * (1 / n), math.random() * 6) end
-- mock skeleton: every bone gets an arbitrary local frame, as an importer might choose
local rootCF = CFrame.new(Vector3.new(10, 2, -5)) * rnd()
local bones, list = {}, {}
local F = {}
for _, b in E.bones do
	local restArm = CFrame.new(0, 0, 0, b.q[1], b.q[2], b.q[3], b.q[4])
	F[b.n] = restArm * rnd()
	local world = rootCF * (CFrame.new(Vector3.new(b.h[1], b.h[2], b.h[3]) * SCALE) * F[b.n])
	local bone = { Name = b.n, Transform = CFrame.identity, WorldCFrame = world, parent = b.p, IsA = function(_, c) return c == "Bone" end }
	bones[b.n] = bone; table.insert(list, bone)
end
for _, b in list do
	local pw = b.parent and bones[b.parent].WorldCFrame or rootCF
	b.CFrame = pw:Inverse() * b.WorldCFrame
end
local rootPart = { CFrame = rootCF, GetDescendants = function() return list end }
local model = { PrimaryPart = rootPart, FindFirstChild = function(_, n) return n == "RootPart" and rootPart or nil end, GetAttribute = function() return nil end }
local player = AnimPlayer.new(model)
print("scale", player.scale)
local track = AnimPlayer.track(clip)
print("track", track.name, track.frames, #track.bones, buffer.len(track.rot), buffer.len(track.pos), buffer.len(track.root))
local worst = { rot = 0, pos = 0, rb = "", pb = "" }
for fstr, exp in E.frames do
	local f = tonumber(fstr)
	player:play(track, f / 30)
	local W = {}
	for _, b in list do
		local pw = b.parent and W[b.parent] or rootCF
		W[b.Name] = pw * b.CFrame * b.Transform
	end
	for _, b in list do
		local e = exp[b.Name]
		local want = rootCF * (CFrame.new(Vector3.new(e.h[1], e.h[2], e.h[3]) * SCALE) * (CFrame.new(0, 0, 0, e.d[1], e.d[2], e.d[3], e.d[4]) * F[b.Name]))
		local got = W[b.Name]
		local dq = (want:Inverse() * got).q
		local ang = 2 * math.acos(math.min(1, math.abs(dq[4])))
		local dp = got.p - want.p; local dist = math.sqrt(dp:Dot(dp))
		if ang > worst.rot then worst.rot = ang; worst.rb = b.Name .. "@" .. fstr end
		if dist > worst.pos then worst.pos = dist; worst.pb = b.Name .. "@" .. fstr end
	end
end
print(string.format("worst rotation error %.4f rad (%s), worst position error %.4f studs (%s)", worst.rot, worst.rb, worst.pos, worst.pb))
local r0 = AnimPlayer.rootCFrame(track, 0); local r1 = AnimPlayer.rootCFrame(track, 5.4)
print("root start", r0.p.X, r0.p.Y, r0.p.Z, "end", r1.p.X, r1.p.Y, r1.p.Z)
print("events", table.concat(AnimPlayer.events(track, 1.6, 1.8), ","))
local a = AnimPlayer.sample(nil, track, 0.5); local b = AnimPlayer.sample(nil, track, 2.0); local m = AnimPlayer.blend(a, b, 0.5); player:apply(m)
print(worst.rot < 0.01 and worst.pos < 0.02 and "PASS" or "FAIL")
