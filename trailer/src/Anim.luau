
--!nonstrict
-- GOR trailer animation: procedural FK posing on the skinned rigs + shot list. Pure functions of time.
local Anim = {}
local V3 = Vector3.new
local PI = math.pi
local function E(rx, ry, rz) return CFrame.fromEulerAnglesYXZ(rx or 0, ry or 0, rz or 0) end
local function arc(a, b)
	a = a.Unit; b = b.Unit
	local d = a:Dot(b)
	if d > 0.99999 then return CFrame.identity end
	local axis = a:Cross(b)
	if axis.Magnitude < 1e-5 then axis = a:Cross(V3(1, 0, 0)); if axis.Magnitude < 1e-3 then axis = a:Cross(V3(0, 1, 0)) end end
	return CFrame.fromAxisAngle(axis.Unit, math.acos(math.clamp(d, -1, 1)))
end
local function smooth(w) return w * w * (3 - 2 * w) end
local function lerp(a, b, w) return a + (b - a) * w end
local function seg(t, a, b) return math.clamp((t - a) / (b - a), 0, 1) end

local ORDER = { "pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "head", "clavicle_l", "upperarm_l", "lowerarm_l", "hand_l", "clavicle_r", "upperarm_r", "lowerarm_r", "hand_r", "thigh_l", "calf_l", "foot_l", "thigh_r", "calf_r", "foot_r" }
local PARENT = { spine_01 = "pelvis", spine_02 = "spine_01", spine_03 = "spine_02", neck_01 = "spine_03", head = "neck_01", clavicle_l = "spine_03", upperarm_l = "clavicle_l", lowerarm_l = "upperarm_l", hand_l = "lowerarm_l",
	clavicle_r = "spine_03", upperarm_r = "clavicle_r", lowerarm_r = "upperarm_r", hand_r = "lowerarm_r", thigh_l = "pelvis", calf_l = "thigh_l", foot_l = "calf_l", thigh_r = "pelvis", calf_r = "thigh_r", foot_r = "calf_r" }
local CHILD = { upperarm_l = "lowerarm_l", lowerarm_l = "hand_l", hand_l = "middle_01_l", upperarm_r = "lowerarm_r", lowerarm_r = "hand_r", thigh_l = "calf_l", calf_l = "foot_l", foot_l = "ball_l", thigh_r = "calf_r", calf_r = "foot_r", foot_r = "ball_r" }

---------------------------------------------------------------- Rig
local Rig = {}; Rig.__index = Rig
function Rig.new(model, bladeDir)
	local self = setmetatable({ model = model, root = model.RootPart, bones = {}, rest = {}, restDir = {}, restPos = {} }, Rig)
	local inv = self.root.CFrame:Inverse()
	for _, b in ipairs(self.root:GetDescendants()) do
		if b:IsA("Bone") then
			b.Transform = CFrame.identity
			self.bones[b.Name] = b
			local rel = inv * b.WorldCFrame
			self.rest[b.Name] = rel.Rotation; self.restPos[b.Name] = rel.Position
		end
	end
	for name, child in pairs(CHILD) do self.restDir[name] = (self.restPos[child] - self.restPos[name]).Unit end
	self.restDir.hand_r = bladeDir.Unit
	self.curl = {}
	for _, side in ipairs({ "l", "r" }) do
		local f = (self.restPos["middle_01_" .. side] - self.restPos["hand_" .. side]).Unit
		local a = (self.restPos["pinky_01_" .. side] - self.restPos["index_01_" .. side]).Unit
		local n = f:Cross(a).Unit
		if (self.restPos["thumb_03_" .. side] - self.restPos["index_01_" .. side]):Dot(n) < 0 then n = -n end
		self.curl[side] = f:Cross(n).Unit
	end
	return self
end
-- spec: bone -> CFrame (rotation in character space, carried by parents) or Vector3 (absolute direction in character space)
function Rig:solve(spec)
	local pose, total = {}, {}
	for _, name in ipairs(ORDER) do
		local s = spec[name]
		local pt = PARENT[name] and total[PARENT[name]] or CFrame.identity
		local r
		if s == nil and (name == "foot_l" or name == "foot_r") then s = self.restDir[name] end
		if s == nil then r = CFrame.identity
		elseif typeof(s) == "Vector3" then r = arc(self.restDir[name], pt:Inverse() * s.Unit)
		else r = s end
		pose[name] = r; total[name] = pt * r
	end
	for _, side in ipairs({ "l", "r" }) do
		local g = spec["grip_" .. side] or (side == "r" and 1.0 or 0.32)
		for _, fn in ipairs({ "index", "middle", "ring", "pinky" }) do
			for k = 1, 3 do pose[fn .. "_0" .. k .. "_" .. side] = CFrame.fromAxisAngle(self.curl[side], g * (k == 1 and 0.85 or 1.0)) end
		end
		for k = 1, 3 do pose["thumb_0" .. k .. "_" .. side] = CFrame.fromAxisAngle(self.curl[side], g * 0.3) end
	end
	pose._off = spec.off or V3(0, 0, 0)
	return pose
end
local function blend(a, b, w)
	if w <= 0 then return a elseif w >= 1 then return b end
	local out = {}
	for name, cf in pairs(a) do if name ~= "_off" then out[name] = cf:Lerp(b[name], w) end end
	out._off = a._off:Lerp(b._off, w)
	return out
end
function Rig:apply(pose, rootCF)
	if rootCF then self.model:PivotTo(rootCF) end
	for name, b in pairs(self.bones) do
		local r = pose[name]
		if r then
			local R = self.rest[name]
			local t = R:Inverse() * r * R
			if name == "pelvis" then t = CFrame.new(R:Inverse() * pose._off) * t end
			b.Transform = t
		else
			b.Transform = CFrame.identity
		end
	end
end
function Rig:reset() for _, b in pairs(self.bones) do b.Transform = CFrame.identity end end
-- face bones (Vane v02 rig): jaw and upper lids rotate about the character X axis, brows slide down and in (studs)
function Rig:face(jaw, brow, lid)
	local B, R = self.bones, self.rest
	if not B.jaw then return end
	B.jaw.Transform = R.jaw:Inverse() * CFrame.Angles(jaw, 0, 0) * R.jaw
	for _, s in ipairs({ "l", "r" }) do
		local n = "lid_" .. s
		B[n].Transform = R[n]:Inverse() * CFrame.Angles(lid, 0, 0) * R[n]
		n = "brow_" .. s
		B[n].Transform = CFrame.new(R[n]:Inverse() * V3((s == "l" and 1 or -1) * brow * 0.4, -brow, 0))
	end
end
-- keyed pose track: Catmull-Rom through the keys (continuous velocity, no stop-and-go) with overlapping action:
-- hips, spine and legs lead by 0.05 s, the head trails by 0.04 s.
local LEAD = { pelvis = 0.05, spine_01 = 0.05, spine_02 = 0.04, spine_03 = 0.03, thigh_l = 0.05, thigh_r = 0.05, calf_l = 0.05, calf_r = 0.05, foot_l = 0.05, foot_r = 0.05, _off = 0.05, neck_01 = -0.03, head = -0.04 }
function Rig:track(keys)
	local K = {}
	for i, k in ipairs(keys) do K[i] = { t = k[1], p = self:solve(k[2]) } end
	local n = #K
	local names = {}
	for name in pairs(K[1].p) do table.insert(names, name) end
	local function seg4(t)
		local i = 1
		while i < n - 1 and K[i + 1].t < t do i += 1 end
		local k1, k2 = K[i], K[i + 1]
		local k0, k3 = K[i - 1] or k1, K[i + 2] or k2
		local t1, t2 = k1.t, k2.t
		local t0 = (k0 ~= k1) and k0.t or (t1 - (t2 - t1))
		local t3 = (k3 ~= k2) and k3.t or (t2 + (t2 - t1))
		return k0, k1, k2, k3, t0, t1, t2, t3
	end
	local function value(name, t)
		if t <= K[1].t then return K[1].p[name] end
		if t >= K[n].t then return K[n].p[name] end
		local k0, k1, k2, k3, t0, t1, t2, t3 = seg4(t)
		local p0, p1, p2, p3 = k0.p[name], k1.p[name], k2.p[name], k3.p[name]
		local a1 = p0:Lerp(p1, (t - t0) / (t1 - t0)); local a2 = p1:Lerp(p2, (t - t1) / (t2 - t1)); local a3 = p2:Lerp(p3, (t - t2) / (t3 - t2))
		local b1 = a1:Lerp(a2, (t - t0) / (t2 - t0)); local b2 = a2:Lerp(a3, (t - t1) / (t3 - t1))
		return b1:Lerp(b2, (t - t1) / (t2 - t1))
	end
	return function(t)
		local out = {}
		for _, name in ipairs(names) do out[name] = value(name, t + (LEAD[name] or 0)) end
		return out
	end
end
Anim.Rig = Rig

---------------------------------------------------------------- locomotion specs
local function walkSpec(ph, p)
	local A, bend, lean, arm = p.A or 0.42, p.bend or 0.85, p.lean or -0.07, p.arm or 0.35
	local spec = {}
	local function leg(side, phase)
		local a = A * math.sin(phase)
		local b = 0.10 + bend * math.max(0, math.cos(phase)) ^ 1.4
		spec["thigh_" .. side] = V3((side == "l" and -1 or 1) * 0.07, -math.cos(a), -math.sin(a))
		spec["calf_" .. side] = V3((side == "l" and -1 or 1) * 0.04, -math.cos(a - b), -math.sin(a - b))
	end
	leg("l", ph); leg("r", ph + PI)
	local c = -arm * math.sin(ph)
	spec.upperarm_l = V3(-0.2, -math.cos(c), -math.sin(c)); spec.lowerarm_l = V3(-0.12, -math.cos(c + 0.45), -math.sin(c + 0.45))
	local d = arm * 0.45 * math.sin(ph)
	spec.upperarm_r = p.swordArm and p.swordArm[1] or V3(0.22, -math.cos(d + 0.05), -math.sin(d + 0.05))
	spec.lowerarm_r = p.swordArm and p.swordArm[2] or V3(0.1, -math.cos(d + 0.5), -math.sin(d + 0.5))
	spec.hand_r = p.blade or V3(0.12, -0.5, -0.86)
	spec.pelvis = E(lean * 0.4, 0.09 * math.sin(ph), 0.03 * math.sin(ph))
	spec.spine_01 = E(lean * 0.3, -0.05 * math.sin(ph), 0); spec.spine_02 = E(lean * 0.3, -0.07 * math.sin(ph), 0); spec.spine_03 = E(0, -0.05 * math.sin(ph), 0)
	spec.neck_01 = E(-lean * 0.5, 0, 0); spec.head = E(p.headUp or 0.02, 0, 0)
	spec.off = V3(0, (p.drop or -0.14) + (p.bob or 0.07) * math.cos(2 * ph), 0)
	return spec
end

---------------------------------------------------------------- the trailer
local T_HIT = 11.30
Anim.T_HIT = T_HIT
Anim.LENGTH = 15.0
local function pathX(z) return 5 * math.sin(z / 38) end

function Anim.new(ctx)
	local G = ctx.groundY
	local crone = Rig.new(ctx.crone, V3(-0.383, 0.329, -0.863))
	local vane = Rig.new(ctx.vane, V3(0, 1, 0))
	local self = { crone = crone, vane = vane }

	------------------------------------------------ Crone
	local C_READY = crone:solve({ off = V3(0, -0.28, 0), pelvis = E(-0.03, 0.25, 0), spine_02 = E(-0.05, -0.1, 0), head = E(0.08, -0.15, 0),
		thigh_l = V3(-0.2, -0.93, -0.32), calf_l = V3(-0.06, -0.97, 0.2), thigh_r = V3(0.22, -0.94, 0.26), calf_r = V3(0.06, -0.88, 0.46),
		upperarm_r = V3(0.3, -0.85, -0.38), lowerarm_r = V3(-0.05, -0.25, -0.96), hand_r = V3(-0.28, 0.5, -0.82),
		upperarm_l = V3(-0.3, -0.82, -0.48), lowerarm_l = V3(0.35, -0.15, -0.92), hand_l = V3(0.5, 0.1, -0.85) })
	local C_BLOCK = { off = V3(0, -0.5, 0), pelvis = E(0.04, 0, 0), spine_02 = E(0.1, 0, 0), neck_01 = E(0.15, 0, 0), head = E(0.25, 0, 0),
		thigh_l = V3(-0.25, -0.85, -0.46), calf_l = V3(-0.06, -0.92, 0.38), thigh_r = V3(0.26, -0.9, 0.35), calf_r = V3(0.06, -0.8, 0.6),
		upperarm_r = V3(0.45, -0.3, -0.84), lowerarm_r = V3(-0.6, 0.6, -0.55), hand_r = V3(-0.1, 0.62, -0.78),
		upperarm_l = V3(-0.3, -0.3, -0.9), lowerarm_l = V3(0.5, 0.5, -0.7), hand_l = V3(0.3, 0.7, -0.6), grip_l = 0.9 }
	local C_PRESS = { off = V3(0, -1.0, 0), pelvis = E(0.06, 0, 0), spine_02 = E(0.16, 0, 0), neck_01 = E(0.15, 0, 0), head = E(0.22, 0, 0),
		thigh_l = V3(-0.26, -0.7, -0.66), calf_l = V3(-0.06, -0.85, 0.52), thigh_r = V3(0.3, -0.8, 0.52), calf_r = V3(0.06, -0.6, 0.8),
		upperarm_r = V3(0.5, -0.4, -0.76), lowerarm_r = V3(-0.62, 0.66, -0.42), hand_r = V3(-0.12, 0.7, -0.7),
		upperarm_l = V3(-0.3, -0.4, -0.86), lowerarm_l = V3(0.5, 0.58, -0.64), hand_l = V3(0.3, 0.75, -0.55), grip_l = 0.9 }
	local C_PRESS2 = table.clone(C_PRESS); C_PRESS2.off = V3(0, -1.22, 0); C_PRESS2.spine_02 = E(0.2, 0, 0)
	local C_REB = table.clone(C_PRESS); C_REB.off = V3(0, -0.82, 0); C_REB.hand_r = V3(-0.12, 0.76, -0.64)
	local croneClash = crone:track({ { 10.5, C_BLOCK }, { 11.1, C_BLOCK }, { T_HIT + 0.02, C_BLOCK }, { T_HIT + 0.14, C_PRESS }, { T_HIT + 0.42, C_REB }, { 12.5, C_PRESS }, { 15, C_PRESS2 } })
	local CRONE_Z4 = 6.6

	local function croneState(t)
		if t < 3.4 then
			local z = 62 - 4.6 * t
			return V3(pathX(z), G, z), crone:solve(walkSpec(4.6 * t / 4.9 * 2 * PI, {}))
		elseif t < 9.6 then
			local u = t - 3.4
			local d = 4.6 * math.min(u, 2.2) + ((u > 2.2) and (4.6 * 0.45 * (1 - (1 - seg(u, 2.2, 3.1)) ^ 2)) or 0)
			local z = 27.5 - d
			local w = crone:solve(walkSpec(d / 4.9 * 2 * PI + 1.0, {}))
			return V3(pathX(z), G, z), blend(w, C_READY, smooth(seg(u, 2.2, 3.0)))
		else
			local v = t - 9.6
			local w = 1 - (1 - seg(v, 0, 1.25)) ^ 1.6
			local z = lerp(15.5, CRONE_Z4, w)
			local run = crone:solve(walkSpec(w * 9.3 / 6.4 * 2 * PI + 0.4, { A = 0.78, bend = 1.35, lean = -0.32, arm = 0.7, drop = -0.3, bob = 0.12, headUp = 0.3,
				swordArm = { V3(0.3, -0.75, 0.3), V3(0.15, -0.55, -0.7) }, blade = V3(0.2, 0.55, 0.6) }))
			return V3(lerp(0.3, -2.1, w), G, z), blend(run, croneClash(t), smooth(seg(t, 10.55, 11.0)))
		end
	end

	------------------------------------------------ Vane (character space: +X is his right, -Z is forward)
	local V_SEAT = { off = V3(0, -1.95, 0), pelvis = E(-0.12), spine_01 = E(-0.18), spine_02 = E(-0.2), spine_03 = E(-0.15), neck_01 = E(-0.2), head = E(-0.25),
		thigh_l = V3(-0.3, -0.10, -0.95), calf_l = V3(-0.05, -0.97, -0.15), thigh_r = V3(0.3, -0.10, -0.95), calf_r = V3(0.05, -0.97, -0.15),
		upperarm_l = V3(-0.32, -0.8, -0.5), lowerarm_l = V3(0.3, -0.5, -0.8), hand_l = V3(0.35, -0.55, -0.75),
		upperarm_r = V3(0.45, -0.6, -0.66), lowerarm_r = V3(0.2, 0.15, -0.97), hand_r = V3(-0.2, -0.74, -0.64) }
	local V_LOOK = table.clone(V_SEAT); V_LOOK.neck_01 = E(0.02); V_LOOK.head = E(0.18, -0.05, 0); V_LOOK.spine_03 = E(-0.08)
	local V_LEAN = table.clone(V_LOOK); V_LEAN.off = V3(0, -1.9, -0.5); V_LEAN.pelvis = E(-0.38); V_LEAN.spine_01 = E(-0.22); V_LEAN.head = E(0.4)
	local V_HALF = { off = V3(0, -0.95, -1.6), pelvis = E(-0.42), spine_01 = E(-0.1), spine_02 = E(-0.08), spine_03 = E(-0.05), neck_01 = E(0.1), head = E(0.25),
		thigh_l = V3(-0.26, -0.75, -0.6), calf_l = V3(-0.05, -0.95, 0.3), thigh_r = V3(0.26, -0.75, -0.6), calf_r = V3(0.05, -0.95, 0.3),
		upperarm_l = V3(-0.35, -0.85, -0.35), lowerarm_l = V3(-0.1, -0.7, -0.7), hand_l = V3(0, -0.7, -0.7),
		upperarm_r = V3(0.35, -0.8, -0.45), lowerarm_r = V3(0.15, -0.45, -0.88), hand_r = V3(-0.15, -0.6, -0.78) }
	local V_STAND = { off = V3(0, -0.05, -2.0), pelvis = E(0), spine_01 = E(0.02), spine_02 = E(0.03), spine_03 = E(0.02), neck_01 = E(-0.1), head = E(-0.14),
		thigh_l = V3(-0.24, -0.96, -0.12), calf_l = V3(-0.06, -1, 0.06), thigh_r = V3(0.26, -0.96, 0.1), calf_r = V3(0.1, -0.98, 0.14),
		upperarm_l = V3(-0.32, -0.93, -0.05), lowerarm_l = V3(-0.15, -0.9, -0.4), hand_l = V3(-0.05, -0.85, -0.5),
		upperarm_r = V3(0.3, -0.92, -0.2), lowerarm_r = V3(0.15, -0.6, -0.78), hand_r = V3(-0.25, -0.3, -0.92) }
	local V_SETTLE = table.clone(V_STAND); V_SETTLE.head = E(-0.2); V_SETTLE.hand_r = V3(-0.2, -0.08, -0.97); V_SETTLE.spine_02 = E(0.07)
	local vaneRise = vane:track({ { 4.7, V_SEAT }, { 5.5, V_LOOK }, { 6.7, V_LOOK }, { 7.3, V_LEAN }, { 7.95, V_HALF }, { 8.75, V_STAND }, { 9.6, V_SETTLE } })

	local V_A = { off = V3(0, -0.25, 0), pelvis = E(-0.05), spine_02 = E(-0.06), head = E(-0.15),
		thigh_l = V3(-0.12, -0.88, -0.45), calf_l = V3(-0.05, -0.98, -0.1), thigh_r = V3(0.12, -0.93, 0.36), calf_r = V3(0.05, -0.8, 0.6),
		upperarm_l = V3(-0.3, -0.9, 0.2), lowerarm_l = V3(-0.2, -0.85, -0.45), hand_l = V3(-0.1, -0.8, -0.6),
		upperarm_r = V3(0.5, -0.2, -0.5), lowerarm_r = V3(0.25, 0.6, -0.7), hand_r = V3(0, 0.85, 0.5) }
	local V_B = { off = V3(0, -0.3, 0), pelvis = E(-0.03), spine_02 = E(0.03), head = E(-0.18),
		thigh_r = V3(0.12, -0.88, -0.45), calf_r = V3(0.05, -0.98, -0.1), thigh_l = V3(-0.12, -0.93, 0.36), calf_l = V3(-0.05, -0.8, 0.6),
		upperarm_l = V3(-0.3, -0.6, -0.72), lowerarm_l = V3(-0.1, -0.3, -0.95), hand_l = V3(0, -0.2, -0.98),
		upperarm_r = V3(0.3, 0.75, 0.3), lowerarm_r = V3(0.05, 0.9, 0.4), hand_r = V3(-0.05, 0.45, 0.89) }
	local V_C = { off = V3(0, -0.45, 0), pelvis = E(0.05), spine_01 = E(0.1), spine_02 = E(0.12, -0.2, 0), spine_03 = E(0.1), head = E(-0.3, 0.1, 0),
		thigh_l = V3(-0.15, -0.8, -0.58), calf_l = V3(-0.05, -0.95, 0.2), thigh_r = V3(0.15, -0.9, 0.42), calf_r = V3(0.05, -0.75, 0.66),
		upperarm_l = V3(-0.35, -0.3, -0.88), lowerarm_l = V3(-0.1, 0.1, -0.98), hand_l = V3(0, 0.3, -0.95),
		upperarm_r = V3(0.25, 0.85, 0.45), lowerarm_r = V3(0.0, 0.75, 0.66), hand_r = V3(0, 0.2, 0.98) }
	local V_D = { off = V3(0, -0.7, 0), pelvis = E(-0.12), spine_01 = E(-0.15), spine_02 = E(-0.15, 0.25, 0), spine_03 = E(-0.1), neck_01 = E(0.1), head = E(-0.05, -0.1, 0),
		thigh_l = V3(-0.15, -0.72, -0.68), calf_l = V3(-0.05, -0.97, 0.22), thigh_r = V3(0.15, -0.88, 0.45), calf_r = V3(0.05, -0.72, 0.7),
		upperarm_l = V3(-0.5, -0.6, 0.6), lowerarm_l = V3(-0.3, -0.8, 0.5), hand_l = V3(-0.2, -0.9, 0.3),
		upperarm_r = V3(0.2, -0.2, -0.96), lowerarm_r = V3(0.05, -0.35, -0.93), hand_r = V3(-0.1, 0.0, -1) }
	local V_E = table.clone(V_D); V_E.off = V3(0, -0.9, 0); V_E.pelvis = E(-0.16); V_E.hand_r = V3(-0.1, -0.07, -1); V_E.head = E(-0.1, -0.1, 0)
	local V_C2 = table.clone(V_C); V_C2.off = V3(0, -0.5, 0); V_C2.spine_02 = E(0.17, -0.26, 0); V_C2.hand_r = V3(0.05, 0.08, 0.99); V_C2.upperarm_r = V3(0.25, 0.8, 0.52)
	local V_REB = table.clone(V_D); V_REB.off = V3(0, -0.62, 0); V_REB.hand_r = V3(-0.1, 0.12, -0.99); V_REB.upperarm_r = V3(0.2, -0.12, -0.97)
	local V_E2 = table.clone(V_E); V_E2.off = V3(0, -1.02, 0); V_E2.spine_01 = E(-0.2); V_E2.head = E(-0.16, -0.1, 0)
	local vaneClash = vane:track({ { 9.6, V_A }, { 10.25, V_B }, { 10.9, V_C }, { 11.1, V_C2 }, { T_HIT, V_D }, { T_HIT + 0.3, V_REB }, { 12.4, V_E }, { 15, V_E2 } })
	local VANE_Z4 = -3.5

	local function vaneState(t)
		if t < 9.6 then
			local breathe = math.sin(t * 1.7) * 0.012
			local pose = vaneRise(t)
			local p2 = table.clone(pose); p2.spine_02 = pose.spine_02 * E(breathe)
			return V3(-1, G, -14.3), p2
		else
			local w = smooth(seg(t, 9.6, 11.05))
			return V3(-0.6, G, lerp(-10.2, VANE_Z4, w)), vaneClash(t)
		end
	end

	local function blink(t, t0) return 1 - smooth(math.clamp(math.abs(t - t0) / 0.1, 0, 1)) end
	local FACE_SIGN = -1   -- negative X rotation opens the jaw / lowers the lid
	local function vaneFace(t)
		local jaw = math.rad(8) * smooth(seg(t, 10.3, 10.85)) * (1 - smooth(seg(t, 11.45, 11.9))) + math.rad(2.5) * smooth(seg(t, 12.0, 12.6))
		local brow = 0.02 * smooth(seg(t, 7.0, 9.2)) + 0.012 * smooth(seg(t, 10.2, 11.0))
		local lid = math.rad(30) * math.max(blink(t, 7.45), blink(t, 9.3), blink(t, 13.3)) + math.rad(7) * smooth(seg(t, 10.6, 11.3))
		return FACE_SIGN * jaw, brow, FACE_SIGN * lid
	end

	------------------------------------------------ camera
	local function shot(t)
		if t < 3.4 then
			local u = t / 3.4
			local cz = 62 - 4.6 * t
			local pos = V3(lerp(pathX(86) + 8.5, pathX(79) + 7.2, u), G + lerp(1.35, 1.9, u), lerp(86, 79.5, u))
			local look = V3(pathX(cz) * 0.6, G + 5.2, cz - 14)
			return { pos = pos, look = look, fov = 40, focus = (pos - V3(pathX(cz), G + 4, cz)).Magnitude, radius = 16, near = 0.6, far = 0.22, id = 1 }
		elseif t < 6.4 then
			local u = (t - 3.4) / 3.0
			local cpos = croneState(t)
			local pos = cpos + V3(lerp(2.0, 1.6, u), lerp(5.95, 5.75, u), lerp(3.6, 2.9, u))
			local look = V3(-1, G + 6.0, -13.5)
			return { pos = pos, look = look, fov = 30, focus = (pos - look).Magnitude, radius = 14, near = 0.7, far = 0.15, id = 2 }
		elseif t < 9.6 then
			local u = smooth((t - 6.4) / 3.2)
			local pos = V3(lerp(4.6, 3.8, u), G + lerp(1.1, 1.35, u), lerp(5.2, 4.0, u))
			local look = V3(-1, G + lerp(4.6, 6.6, smooth(seg(t, 6.9, 8.9))), lerp(-14.0, -12.4, u))
			return { pos = pos, look = look, fov = 46, focus = (pos - look).Magnitude, radius = 10, near = 0.35, far = 0.3, id = 3 }
		elseif t < 12.6 then
			local u = (t - 9.6) / 3.0
			local pos = V3(-18.5, G + 1.5, lerp(0.2, 1.6, u))
			local look = V3(0, G + lerp(5.0, 5.6, u), 0.8)
			return { pos = pos, look = look, fov = 44, focus = 18.5, radius = 9, near = 0.4, far = 0.35, id = 4 }
		else
			local u = seg(t, 12.6, 13.9)
			local pos = V3(lerp(0.9, 0.5, u), G + lerp(4.9, 5.1, u), lerp(10.4, 9.8, u))
			local look = V3(-1.5, G + 6.9, 0)
			return { pos = pos, look = look, fov = 32, focus = 8, radius = 5, near = 0.3, far = 0.5, id = 5 }
		end
	end

	function self:step(t)
		local ta = t   -- hitstop: poses freeze for 0.14 s on impact, camera keeps running
		if t > T_HIT then ta = T_HIT + math.max(0, t - T_HIT - 0.14) end
		local cp, cpose = croneState(ta)
		local vp, vpose = vaneState(ta)
		local cz = cp.Z
		local cdir = (t < 9.6) and V3(-5 / 38 * math.cos(cz / 38), 0, -1) or V3(0, 0, -1)
		crone:apply(cpose, CFrame.lookAt(cp, cp + cdir))
		vane:apply(vpose, CFrame.lookAt(vp, vp + V3(0.04, 0, 1)))
		vane:face(vaneFace(ta))
		local s = shot(t)
		local drift = V3(math.noise(t * 0.55, 1.3), math.noise(t * 0.55, 7.7), math.noise(t * 0.55, 4.1))
		s.pos += drift * 0.07; s.look += V3(drift.Z, drift.X, drift.Y) * 0.1
		s.fade = math.max(1 - seg(t, 0.05, 0.7), seg(t, 13.82, 13.9))   -- black overlay
		s.title = smooth(seg(t, 14.0, 14.5))
		s.hit = t >= T_HIT
		s.trail = t > 10.9 and t < T_HIT + 0.12
		s.t = t
		s.sinceHit = t - T_HIT
		return s
	end
	function self:reset() crone:reset(); vane:reset() end
	function self:bladePoint(which, along)
		local rig = (which == "crone") and crone or vane
		local hand = rig.bones.hand_r
		local cf = hand.TransformedWorldCFrame
		local dirLocal = (rig.root.CFrame.Rotation * rig.rest.hand_r):Inverse() * (rig.root.CFrame.Rotation * rig.restDir.hand_r)
		return cf.Position + (cf.Rotation * dirLocal) * along
	end
	return self
end
return Anim
