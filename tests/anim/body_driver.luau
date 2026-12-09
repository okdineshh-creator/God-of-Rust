-- test body: src/shared/AnimDriver.luau state machine on a mock skinned model (no Studio).
-- Checks that every exported clip decodes, that actions fade back to the idle pose, that a boss attack is
-- time-warped so its hit lands when the game says, and that loops and held poses behave.
math.randomseed(5)
local function makeModel(name, studs)
	local rootPart = { Name = "RootPart", CFrame = CFrame.new(Vector3.new(0, 3, 0)), Position = Vector3.new(0, 3, 0) }
	local list, byName, restRel = {}, {}, {}
	local BoneMT = {}
	BoneMT.__index = function(b, k)
		if k == "WorldCFrame" then return (b.parent and b.parent.WorldCFrame or rootPart.CFrame) * b.CFrame end
		return nil
	end
	for _, b in E.bones do
		restRel[b.n] = CFrame.new(Vector3.new(b.h[1], b.h[2], b.h[3]) * studs) * CFrame.new(0, 0, 0, b.q[1], b.q[2], b.q[3], b.q[4])
		local bone = setmetatable({ Name = b.n, Transform = CFrame.identity, parent = b.p and byName[b.p] or nil, IsA = function(_, c) return c == "Bone" end }, BoneMT)
		bone.CFrame = (b.p and restRel[b.p]:Inverse() or CFrame.identity) * restRel[b.n]
		byName[b.n] = bone; table.insert(list, bone)
	end
	rootPart.GetDescendants = function() return list end
	rootPart.FindFirstChild = function(_, n) return byName[n] end
	local model = { Name = name, PrimaryPart = rootPart, Parent = {} }
	function model:FindFirstChild(n) return n == "RootPart" and rootPart or nil end
	function model:GetAttribute() return nil end
	return model, byName, rootPart
end
local fails = {}
local function check(ok, msg) if not ok then table.insert(fails, msg) end end
local function angle(a, b) local q = (a:Inverse() * b).q; return 2 * math.acos(math.min(1, math.abs(q[4]))) end
local function run(driver, seconds, each)
	local n = math.floor(seconds * 60 + 0.5)
	for i = 1, n do driver:update(1 / 60); if each then each(i / 60) end end
end

-- every clip decodes to buffers of the right size
local count = 0
for name, holder in DATA do
	local t = AnimPlayer.track(holder.module)
	count += 1
	check(buffer.len(t.rot) == t.frames * #t.bones * 8, name .. ": rot size")
	check(buffer.len(t.pos) == t.frames * #t.posBones * 12, name .. ": pos size")
	check(buffer.len(t.root) == t.frames * 16, name .. ": root size")
	if t.loop then
		local a, b = AnimPlayer.sample(nil, t, 0), AnimPlayer.sample(nil, t, t.length - 1e-4)
		local worst = 0
		for bone, q in a.rot do worst = math.max(worst, angle(q, b.rot[bone])) end
		check(worst < 0.03, string.format("%s: loop seam jumps %.3f rad", name, worst))
	end
end
print("clips decoded", count)

-- Crone: idle, then a light attack, then back to idle
local crone, cb = makeModel("Crone", 3.52832)
local d = AnimDriver.attach(crone)
check(d ~= nil and d.prefix == "Crone", "attach Crone")
check(AnimDriver.attach({ Name = "Dummy", FindFirstChild = function() return nil end }) == nil, "non-skinned model must not attach")
local events = {}
d.onEvent = function(_, e) table.insert(events, e) end
run(d, 0.5)
local idleHand = cb.hand_r.Transform
check(AnimDriver.handle(d, "Crone_Light1", {}), "Light1 handled")
local moved = 0
run(d, 0.2, function() moved = math.max(moved, angle(idleHand, cb.upperarm_r.Transform)) end)
check(moved > 0.3, "Light1 must move the sword arm")
check(table.find(events, "hit") ~= nil and table.find(events, "swing") ~= nil, "Light1 events fired")
run(d, 1.2)
check(d.action == nil, "Light1 ends")
check(not AnimDriver.handle(d, "Crone_RageOn", {}), "unknown move falls back to the stand-in")
check(not AnimDriver.handle(d, "Vane_Idle", {}), "another character's hook is ignored")
-- guard holds until GuardEnd
check(AnimDriver.handle(d, "Crone_Guard", {}), "Guard handled")
run(d, 2.0)
check(d.action and d.action.short == "Guard", "Guard loop still held after 2 s")
AnimDriver.handle(d, "Crone_GuardEnd", {}); run(d, 0.4)
check(d.action == nil, "GuardEnd releases")
-- death holds its last pose
AnimDriver.handle(d, "Crone_Death", {}); run(d, 4.0)
check(d.action and d.action.short == "Death" and math.abs(d.action.t - d.action.track.length) < 1e-3, "Death holds the last frame")
-- running: the loop plays and footsteps fire
local crone2, _, root2 = makeModel("Crone", 3.52832)
local d2 = AnimDriver.attach(crone2)
local steps = 0
d2.onEvent = function(_, e) if string.sub(e, 1, 5) == "step_" then steps += 1 end end
for i = 1, 120 do root2.Position = Vector3.new(0, 3, -i * 16 / 60); d2:update(1 / 60) end
check(math.abs(d2.speed - 16) < 0.5, string.format("ground speed measured %.2f, expected 16", d2.speed))
check(steps >= 5 and steps <= 9, "run footsteps in 2 s: " .. steps)

-- Vane: the combo's two hits land when the game says (slower phase: 0.75 / 0.88 and 0.45 / 0.88)
local vane = makeModel("GOR_Boss_Vane", 5.4914)
local v = AnimDriver.attach(vane)
check(v ~= nil and v.prefix == "Vane", "attach Vane by model name")
local w1, w2 = 0.75 / 0.88, 0.45 / 0.88
check(AnimDriver.handle(v, "Vane_Atk_Combo", { phase = "Windup", duration = w1, hit = 1 }), "Combo windup handled")
run(v, w1)
local hits = v.action.hits
check(math.abs(v.action.t - hits[1]) < 0.03, string.format("first hit: clip at %.3f, hit at %.3f", v.action.t, hits[1]))
AnimDriver.handle(v, "Vane_Atk_Combo", { phase = "Strike", hit = 1 })
AnimDriver.handle(v, "Vane_Atk_Combo", { phase = "Windup", duration = w2, hit = 2 })
run(v, w2)
check(math.abs(v.action.t - hits[2]) < 0.03, string.format("second hit: clip at %.3f, hit at %.3f", v.action.t, hits[2]))
AnimDriver.handle(v, "Vane_Atk_Combo", { phase = "Strike", hit = 2 })
AnimDriver.handle(v, "Vane_Atk_Combo", { phase = "Recover", duration = 1.2 })
run(v, 1.3)
check(v.action == nil, "Combo recovers in the time given")
-- posture break: in, loop, end
AnimDriver.handle(v, "Vane_Broken", { duration = 3.0 }); run(v, 1.5)
check(v.action and v.action.short == "BrokenLoop", "Broken hands over to its loop")
AnimDriver.handle(v, "Vane_BrokenEnd", {}); run(v, 0.2)
check(v.action and v.action.short == "BrokenEnd", "BrokenEnd plays")
run(v, 1.5)
check(v.action == nil, "BrokenEnd finishes")
AnimDriver.handle(v, "Vane_Recoil", { duration = 0.9 }); run(v, 1.0)
check(v.action == nil, "Recoil fits its 0.9 s")

print(string.format("measured: run speed %.2f studs/s, %d footsteps in 2 s, combo hits at %.3f and %.3f s, sword arm moved %.2f rad", d2.speed, steps, hits[1], hits[2], moved))
for _, f in fails do print("FAIL: " .. f) end
print(#fails == 0 and "PASS" or "FAIL")
