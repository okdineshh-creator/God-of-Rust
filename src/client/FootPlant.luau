--!nonstrict
-- Feet on the ground for the skinned doubles (hero and bosses, roaming and
-- in a duel). The last pass over a body's pose each frame, after the clips,
-- DuelPose and the condition layer:
--   * each foot ray-casts to the ground; the ankle sits that far above or
--     below the floor the root stands on, the foot tipped to the surface
--     (at most MAX_TILT); the hips drop on a spring so the lower foot reaches;
--     the chest leans a little into a slope;
--   * a foot that bears weight is locked where it landed (world space) until
--     the pose lifts it, then swings, eased in and out, to where the pose
--     puts it; a foot left too far behind, or turned too far, takes a step;
--   * `gait` keeps the walk/run clip's cycle on the distance travelled.
--
-- Conventions (read from Cast, DuelPose and AnimPlayer):
--   The visual RootPart stands on the floor under the server capsule: its
--   origin is ground level, +X right, +Y up, -Z forward, units are studs.
--   Bones chain RootPart > Root > pelvis > thigh_x > calf_x > foot_x (x = l, r);
--   a bone's frame in RootPart space is parent frame * bone.CFrame * bone.Transform.
--   The ankle is the foot bone's origin; hip to knee is |calf.CFrame.Position|,
--   knee to ankle |foot.CFrame.Position|. "u" = player.scale / 3.52832, DuelPose's
--   rig unit, scales every length threshold to the body's size.
-- Budget: two raycasts per body per frame; no instances; state tables are
-- made once per body.

local FootPlant = {}

local up = Vector3.yAxis

-- Tuning. Lengths in studs unless marked "u" (rig units). Spring rates are
-- natural frequencies (rad/s): about 3.9/rate seconds to 90% of a change.
local MAX_TILT = math.rad(25) -- the foot follows the ground's slope up to this
local MAX_DROP = 1.2       -- studs the hips may sink so the lower foot reaches
local MAX_RISE = 1.6       -- u: highest step a foot is lifted onto
local RAY_UP = 2.5         -- u: the foot's ray starts this far over the root's floor
local RAY_DOWN = 4         -- u: and looks this far under it
local WEIGHT_RATE = 9      -- the whole pass fading in and out
local DROP_RATE = 11       -- hips sinking and rising: stairs and slopes never pop
local GROUND_RATE = 26     -- a foot's ground height (a step edge under a swinging foot)
local CONTACT_RATE = 18    -- a foot taking and leaving the slope's tilt
local LEAN_RATE = 6        -- chest lean into a slope
local LEAN_GAIN = .4       -- chest lean per radian of slope
local LEAN_MAX = .12       -- radians
local CONTACT_ON = .14     -- u: the posed ankle this close to its rest height bears weight
local CONTACT_OFF = .24    -- u: and lifts off above this
local STEP_MOVING = .55    -- u: a locked foot this far from the pose's foot steps (moving)
local STEP_STILL = .2      -- u: standing: stopping settles the feet under the hips
local STILL_SPEED = 1.2    -- studs/s under which the body counts as standing
local LOCK_SPEED = 1.6     -- u/s: a posed foot moving slower than this over the ground can be locked
local RELEASE_SPEED = 2.8  -- u/s: one moving faster is stepping (DuelPose's own steps): let it go
local VEL_RATE = 30        -- smoothing of that speed
local SLIP_MAX = 1.4       -- u: a lock this far off releases whatever the other foot does
local SNAP = 3             -- u: further than this is a teleport: no swing
local TURN_STEP = math.rad(35) -- turning on the spot past this takes a step
local SWING_TIME = .24     -- seconds a released foot takes to reach the pose
local STEP_LIFT = .32      -- u: highest arc of a forced step
local REACH = .985         -- share of the full leg a planted leg may use
local POLE_BIAS = .12      -- share of the leg: knee pushed forward when the leg is straight
local MIN_GAIT = .35       -- the gait clip's weight below which its stride stops shrinking

local NEED = { "Root", "pelvis", "spine_01", "thigh_l", "calf_l", "foot_l", "thigh_r", "calf_r", "foot_r" }

local ray = RaycastParams.new()
ray.FilterType = Enum.RaycastFilterType.Exclude
ray.RespectCanCollide = true -- non-colliding parts (FX, markers, props) are never ground
ray.IgnoreWater = true

-- Everything the feet must not stand on: fighters, their doubles, weapons,
-- the relic. Cast calls this when the list changes, never per frame.
function FootPlant.ignore(list)
	ray.FilterDescendantsInstances = list
end

-- Critically damped spring, exact for any step (as Condition.spring).
local function spring(x, vel, goal, rate, dt)
	local e = math.exp(-rate * dt)
	local delta = x - goal
	local tmp = (vel + rate * delta) * dt
	return goal + (delta + tmp) * e, (vel - rate * tmp) * e
end
local function smooth(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end
local function align(a, b)
	local axis = a:Cross(b)
	if axis.Magnitude < .00001 then return CFrame.identity end
	return CFrame.fromAxisAngle(axis.Unit, math.atan2(axis.Magnitude, a:Dot(b)))
end
-- Two-bone reach: the clamped span, the knee's distance along it and its offset.
local function reach(a, b, length)
	local span = math.clamp(length, math.abs(a - b) + .001, a + b - .001)
	local along = (a * a - b * b + span * span) / (2 * span)
	return span, along, math.sqrt(math.max(0, a * a - along * along))
end
-- How far below its reach a point is for a hip at H with a leg of length L.
local function shortfall(H, p, L)
	local dx, dz = p.X - H.X, p.Z - H.Z
	return (H.Y - p.Y) - math.sqrt(math.max(0, L * L - dx * dx - dz * dz))
end

local function setup(s)
	local b = s.driver and s.driver.player and s.driver.player.bones
	if not b then return false end
	for _, name in NEED do
		if not b[name] then return false end
	end
	local st = {
		u = s.driver.player.scale / 3.52832,
		w = 0, wV = 0, drop = 0, dropV = 0, lean = 0, leanV = 0,
		root = b.Root, pelvis = b.pelvis, spine = b.spine_01,
		feet = {},
	}
	local hip = b.Root.CFrame * b.pelvis.CFrame
	for side = -1, 1, 2 do
		local x = if side < 0 then "_l" else "_r"
		local thigh, calf, foot = b["thigh" .. x], b["calf" .. x], b["foot" .. x]
		local ankle = hip * thigh.CFrame * calf.CFrame * foot.CFrame
		st.feet[side] = {
			thigh = thigh, calf = calf, foot = foot,
			upper = calf.CFrame.Position.Magnitude, lower = foot.CFrame.Position.Magnitude,
			restY = ankle.Position.Y,
			contact = false, locked = false, lock = Vector3.zero, lockYaw = 0,
			swing = nil, swingOff = Vector3.zero, vel = 0, prev = nil,
			ground = 0, groundV = 0, cw = 0, cwV = 0, normal = up,
			T = CFrame.identity, F = CFrame.identity, A = Vector3.zero, world = Vector3.zero, target = Vector3.zero,
		}
	end
	return st
end

local function release(f, aw, swing)
	f.locked = false
	f.swing = if swing then 0 else nil
	f.swingOff = if swing then Vector3.new(f.lock.X - aw.X, 0, f.lock.Z - aw.Z) else Vector3.zero
end

-- Before the driver steps: make the locomotion clip advance by the ground
-- covered (stride = the clip's authored stride at this body's size, shorter
-- while the gait is only part blended in), not by time. AnimDriver advances
-- moveT by its own speed estimate; this replays that estimate exactly and
-- moves moveT by the difference, so the sample it takes is ours.
function FootPlant.gait(s, dt)
	local d = s.driver
	local mv = d and d.move
	if not mv or not mv.speed or mv.speed <= 0 or dt <= 0 or not mv.length or mv.length <= 0 then return end
	local pos = d.root.Position
	local delta = pos - d.lastPos
	local dist = Vector3.new(delta.X, 0, delta.Z).Magnitude
	local sp = dist / dt
	if sp > 200 then return end -- the driver drops this frame as a teleport
	-- The driver's own numbers for this frame (AnimDriver Driver:update).
	local speed = d.speed + (sp - d.speed) * (1 - math.exp(-dt * 15))
	local stance = d.stance or 0
	stance += ((if d.inReach then 1 else 0) - stance) * (1 - math.exp(-dt * 7.4))
	local w = math.clamp(speed / (mv.speed * .45), 0, 1)
	w *= 1 - stance * (1 - math.clamp((speed - 6) / 8, .12, 1))
	if w <= .01 then return end -- the driver resets the cycle
	local facing = delta:Dot(d.root.CFrame.LookVector)
	local reverse = d.reverse
	if facing < -delta.Magnitude * .48 then reverse = true
	elseif facing > -delta.Magnitude * .16 then reverse = false end
	local sign = if reverse then -1 else 1
	local theirs = sign * dt * math.clamp(speed / mv.speed, .45, 1.7)
	local unit = d.player.scale / 3.52832
	local ours = sign * dist / (mv.speed * unit * math.max(w, MIN_GAIT))
	d.moveT = (d.moveT + ours - theirs) % mv.length
end

-- `goal`: 1 to plant, 0 to hand the legs back to the pose (eased either way).
function FootPlant.step(s, dt, goal)
	local st = s.plant
	if st == nil then
		st = setup(s)
		s.plant = st
	end
	if not st then return end
	local w, wv = spring(st.w, st.wV, goal, WEIGHT_RATE, dt)
	if w < 0 or w > 1 then w, wv = math.clamp(w, 0, 1), 0 end
	st.w, st.wV = w, wv
	local feet = st.feet
	if w < .001 then
		if goal <= 0 then
			for side = -1, 1, 2 do
				local f = feet[side]
				f.locked, f.swing, f.cw, f.cwV, f.ground, f.groundV = false, nil, 0, 0, 0, 0
			end
			st.drop, st.dropV, st.lean, st.leanV = 0, 0, 0, 0
		end
		return
	end
	local u = st.u
	local rootCF = s.model.RootPart.CFrame
	local rootY = rootCF.Position.Y
	local look = rootCF.LookVector
	local yaw = math.atan2(-look.X, -look.Z)
	local speed = s.driver.speed or 0
	-- Standing still, a foot left out of place settles; moving or mid-move, only a long way off.
	local stepErr = (if speed < STILL_SPEED and s.driver.action == nil then STEP_STILL else STEP_MOVING) * u
	-- The body's visual offset (a blow's slide) is not the foot moving.
	local extra = if typeof(s.extra) == "Vector3" then s.extra else Vector3.zero

	-- The posed ankles, and which of them bear weight.
	local Rf = st.root.CFrame * st.root.Transform
	local Pf = Rf * st.pelvis.CFrame * st.pelvis.Transform
	for side = -1, 1, 2 do
		local f = feet[side]
		local Tf = Pf * f.thigh.CFrame * f.thigh.Transform
		local Ff = Tf * f.calf.CFrame * f.calf.Transform * f.foot.CFrame * f.foot.Transform
		f.T, f.F = Tf, Ff
		f.A = Ff.Position
		f.contact = f.A.Y - f.restY < (if f.contact then CONTACT_OFF else CONTACT_ON) * u
		f.world = rootCF * f.A
		local p = f.world - extra
		local prev = f.prev
		if prev and dt > 0 then
			local moving = Vector3.new(p.X - prev.X, 0, p.Z - prev.Z).Magnitude / dt
			f.vel += (moving - f.vel) * (1 - math.exp(-dt * VEL_RATE))
		end
		f.prev = p
	end

	-- Locks: keep, release with a step, or take.
	for side = -1, 1, 2 do
		local f, o = feet[side], feet[-side]
		local aw = f.world
		if f.locked then
			local err = Vector3.new(f.lock.X - aw.X, 0, f.lock.Z - aw.Z).Magnitude
			local turn = math.abs((yaw - f.lockYaw + math.pi) % (2 * math.pi) - math.pi)
			if err > SNAP * u then
				release(f, aw, false)
			elseif not f.contact or err > SLIP_MAX * u or f.vel > RELEASE_SPEED * u
				or (o.swing == nil and (err > stepErr or turn > TURN_STEP)) then
				release(f, aw, true)
			end
		end
		if f.swing then
			if dt > 0 then f.swing += dt / SWING_TIME end
			if f.swing >= 1 then f.swing = nil end
		end
		if not f.locked and not f.swing and f.contact and f.vel < LOCK_SPEED * u then
			f.locked, f.lock, f.lockYaw = true, Vector3.new(aw.X, 0, aw.Z), yaw
		end
	end

	-- Targets, the ground under them, and how far the hips must sink.
	local dropGoal, nz, ny = 0, 0, 0
	for side = -1, 1, 2 do
		local f = feet[side]
		local aw = f.world
		local tx, tz, lift = aw.X, aw.Z, 0
		if f.locked then
			tx, tz = f.lock.X, f.lock.Z
		elseif f.swing then
			local k = 1 - smooth(f.swing)
			local off = f.swingOff
			tx += off.X * k
			tz += off.Z * k
			lift = math.sin(math.pi * f.swing) * math.min(off.Magnitude * .45, STEP_LIFT * u)
		end
		local hit = workspace:Raycast(Vector3.new(tx, rootY + RAY_UP * u, tz), Vector3.new(0, -(RAY_UP + RAY_DOWN) * u, 0), ray)
		local gy, normal = 0, up
		if hit then
			gy = math.clamp(hit.Position.Y - rootY, -MAX_DROP, MAX_RISE * u)
			normal = rootCF:VectorToObjectSpace(hit.Normal)
		end
		f.normal = normal
		f.ground, f.groundV = spring(f.ground, f.groundV, gy, GROUND_RATE, dt)
		local bearing = f.locked or (f.contact and not f.swing)
		local cw, cv = spring(f.cw, f.cwV, if bearing then 1 else 0, CONTACT_RATE, dt)
		if cw < 0 or cw > 1 then cw, cv = math.clamp(cw, 0, 1), 0 end
		f.cw, f.cwV = cw, cv
		local rel = rootCF:PointToObjectSpace(Vector3.new(tx, rootY, tz))
		f.target = f.A:Lerp(Vector3.new(rel.X, f.A.Y + f.ground + lift, rel.Z), w)
		if bearing then
			-- Sink only for what the ground asks beyond what the pose already asks.
			local H, L = f.T.Position, (f.upper + f.lower) * REACH
			local need = math.max(0, shortfall(H, f.target, L)) - math.max(0, shortfall(H, f.A, L))
			if need > dropGoal then dropGoal = need end
		end
		nz += normal.Z * cw
		ny += normal.Y * cw
	end
	local drop, dv = spring(st.drop, st.dropV, math.min(dropGoal, MAX_DROP), DROP_RATE, dt)
	if drop < 0 then drop, dv = 0, 0 end
	st.drop, st.dropV = drop, dv
	drop *= w
	local slope = if ny > .01 then math.atan2(nz, ny) else 0
	st.lean, st.leanV = spring(st.lean, st.leanV, math.clamp(-LEAN_GAIN * slope, -LEAN_MAX, LEAN_MAX), LEAN_RATE, dt)
	if math.abs(st.lean * w) > .0005 then
		-- Uphill (the ground's normal leans back, +Z) tips the chest forward (-X turn).
		st.spine.Transform *= CFrame.Angles(st.lean * w, 0, 0)
	end

	-- The hips, then each leg solved to its target.
	local P2 = Pf
	if drop > .0005 then
		P2 = CFrame.new(0, -drop, 0) * Pf
		st.pelvis.Transform = (Rf * st.pelvis.CFrame):Inverse() * P2
	end
	for side = -1, 1, 2 do
		local f = feet[side]
		local target = f.target
		local n = f.normal
		local tiltAxis = up:Cross(n)
		local tiltAngle = 0
		if tiltAxis.Magnitude > .0001 then
			tiltAngle = math.min(math.atan2(tiltAxis.Magnitude, up:Dot(n)), MAX_TILT) * f.cw * w
		end
		if drop > .0005 or (target - f.A).Magnitude > .002 or tiltAngle > .002 then
			local thighParent = P2 * f.thigh.CFrame
			local Tf = thighParent * f.thigh.Transform
			local H = Tf.Position
			local K = (Tf * f.calf.CFrame * f.calf.Transform).Position
			local delta = target - H
			local dist = delta.Magnitude
			if dist > .01 then
				local axis = delta.Unit
				local L = f.upper + f.lower
				local knee = K - H
				local bend = knee - axis * knee:Dot(axis)
				-- A straight leg has no knee plane of its own: lean it forward and out.
				local straight = 1 - smooth(bend.Magnitude / (.12 * L))
				if straight > 0 then
					local bias = Vector3.new(.2 * side, 0, -1)
					bend += (bias - axis * bias:Dot(axis)) * (POLE_BIAS * L * straight)
				end
				if bend.Magnitude > .0001 then
					local span, along, h = reach(f.upper, f.lower, dist)
					local kneeAt = H + axis * along + bend.Unit * h
					local T2 = CFrame.new(H) * align(knee, kneeAt - H) * Tf.Rotation
					f.thigh.Transform = thighParent:Inverse() * T2
					local calfParent = T2 * f.calf.CFrame
					local C0 = calfParent * f.calf.Transform
					local ankle0 = (C0 * f.foot.CFrame * f.foot.Transform).Position
					local C2 = CFrame.new(C0.Position) * align(ankle0 - C0.Position, H + axis * span - C0.Position) * C0.Rotation
					f.calf.Transform = calfParent:Inverse() * C2
					-- The foot keeps its posed turn, tipped to the ground under it.
					local footParent = C2 * f.foot.CFrame
					local at = (footParent * f.foot.Transform).Position
					local tilt = if tiltAngle > .0001 then CFrame.fromAxisAngle(tiltAxis.Unit, tiltAngle) else CFrame.identity
					f.foot.Transform = footParent:Inverse() * (CFrame.new(at) * tilt * f.F.Rotation)
				end
			end
		end
	end
end

-- Forget the locks (a reset or a teleport): the feet take the pose at once.
function FootPlant.reset(s)
	local st = s.plant
	if not st then return end
	for side = -1, 1, 2 do
		local f = st.feet[side]
		f.locked, f.swing, f.swingOff, f.prev, f.vel = false, nil, Vector3.zero, nil, 0
	end
end

return FootPlant
