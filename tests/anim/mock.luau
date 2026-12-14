-- minimal Roblox datatype mocks for offline tests (quaternion CFrame, Vector3, Bone tree)
local V = {}
V.__index = function(t, k)
	if k == "Magnitude" then return math.sqrt(t.X * t.X + t.Y * t.Y + t.Z * t.Z) end
	if k == "Unit" then local n = math.sqrt(t.X * t.X + t.Y * t.Y + t.Z * t.Z); return setmetatable({ X = t.X / n, Y = t.Y / n, Z = t.Z / n }, V) end
	return rawget(V, k)
end
local function vec(x, y, z) return setmetatable({ X = x, Y = y, Z = z }, V) end
V.__add = function(a, b) return vec(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V.__sub = function(a, b) return vec(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
V.__mul = function(a, b) if type(b) == "number" then return vec(a.X * b, a.Y * b, a.Z * b) else return vec(a * b.X, a * b.Y, a * b.Z) end end
V.__div = function(a, b) return vec(a.X / b, a.Y / b, a.Z / b) end
V.__unm = function(a) return vec(-a.X, -a.Y, -a.Z) end
function V:Lerp(b, t) return self + (b - self) * t end
function V:Dot(b) return self.X * b.X + self.Y * b.Y + self.Z * b.Z end
V.__type = "Vector3"
Vector3 = { new = function(x, y, z) return vec(x or 0, y or 0, z or 0) end, zero = vec(0, 0, 0) }

local C = {}
local function qmul(a, b) -- {x,y,z,w}
	return { a[4] * b[1] + a[1] * b[4] + a[2] * b[3] - a[3] * b[2], a[4] * b[2] - a[1] * b[3] + a[2] * b[4] + a[3] * b[1], a[4] * b[3] + a[1] * b[2] - a[2] * b[1] + a[3] * b[4], a[4] * b[4] - a[1] * b[1] - a[2] * b[2] - a[3] * b[3] }
end
local function qrot(q, v)
	local p = qmul(qmul(q, { v.X, v.Y, v.Z, 0 }), { -q[1], -q[2], -q[3], q[4] })
	return vec(p[1], p[2], p[3])
end
local function cf(p, q)
	local n = math.sqrt(q[1] ^ 2 + q[2] ^ 2 + q[3] ^ 2 + q[4] ^ 2)
	return setmetatable({ p = p, q = { q[1] / n, q[2] / n, q[3] / n, q[4] / n } }, C)
end
C.__index = function(t, k)
	if k == "LookVector" then return qrot(t.q, vec(0, 0, -1)) end
	if k == "Position" then return t.p end
	if k == "Rotation" then return cf(vec(0, 0, 0), t.q) end
	if k == "Y" then return t.p.Y end
	return C[k]
end
C.__mul = function(a, b)
	if getmetatable(b) == V then return a.p + qrot(a.q, b) end
	return cf(a.p + qrot(a.q, b.p), qmul(a.q, b.q))
end
function C:Inverse() local qi = { -self.q[1], -self.q[2], -self.q[3], self.q[4] }; return cf(qrot(qi, self.p) * -1, qi) end
function C:Lerp(b, t)
	local q1, q2 = self.q, b.q
	local d = q1[1] * q2[1] + q1[2] * q2[2] + q1[3] * q2[3] + q1[4] * q2[4]
	if d < 0 then q2 = { -q2[1], -q2[2], -q2[3], -q2[4] }; d = -d end
	local a, bb
	if d > 0.9995 then a, bb = 1 - t, t else local th = math.acos(d); a, bb = math.sin((1 - t) * th) / math.sin(th), math.sin(t * th) / math.sin(th) end
	return cf(self.p:Lerp(b.p, t), { q1[1] * a + q2[1] * bb, q1[2] * a + q2[2] * bb, q1[3] * a + q2[3] * bb, q1[4] * a + q2[4] * bb })
end
CFrame = {
	new = function(x, y, z, qx, qy, qz, qw)
		if getmetatable(x) == V then return cf(x, { 0, 0, 0, 1 }) end
		if qx then return cf(vec(x, y, z), { qx, qy, qz, qw }) end
		return cf(vec(x or 0, y or 0, z or 0), { 0, 0, 0, 1 })
	end,
	Angles = function(rx, ry, rz) -- only yaw is used here
		return cf(vec(0, 0, 0), { 0, math.sin(ry / 2), 0, math.cos(ry / 2) })
	end,
	fromAxisAngle = function(ax, ang) local s = math.sin(ang / 2); return cf(vec(0, 0, 0), { ax.X * s, ax.Y * s, ax.Z * s, math.cos(ang / 2) }) end,
}
CFrame.identity = CFrame.new()
local rawtype = type
typeof = function(v) local mt = getmetatable(v); if mt == V then return "Vector3" elseif mt == C then return "CFrame" end; return rawtype(v) end

