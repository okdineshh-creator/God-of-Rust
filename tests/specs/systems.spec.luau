--!nocheck
return function(T, load)
	local TimeScale = load("Combat/TimeScale")
	local ImpactFrames = load("Combat/ImpactFrames")
	local Rage = load("Combat/Rage")
	local RateLimiter = load("Combat/RateLimiter")
	local Payload = load("Combat/Payload")
	local Deflect = load("Combat/Deflect")
	local Config = load("Config")

	local function run(ts, seconds)
		local t = 0
		while t < seconds do
			ts:Step(1 / 60)
			t += 1 / 60
		end
	end

	T.test("timescale: starts at real time", function()
		local ts = TimeScale.new()
		T.eq(ts:Get(), 1)
		T.ok(not ts:IsSlow())
	end)

	T.test("timescale: eases to the slowest request and back", function()
		local ts = TimeScale.new()
		ts:Set("a", 0.5)
		ts:Set("b", 0.2)
		ts:Step(1 / 60)
		T.ok(ts:Get() < 1 and ts:Get() > 0.2, "eased, not snapped: " .. ts:Get())
		run(ts, 1)
		T.near(ts:Get(), 0.2, 1e-3)
		ts:Clear("b")
		run(ts, 1)
		T.near(ts:Get(), 0.5, 1e-3)
		ts:Clear("a")
		run(ts, 1)
		T.eq(ts:Get(), 1)
	end)

	T.test("timescale: timed requests expire on real time", function()
		local ts = TimeScale.new()
		ts:Set("impact", 0.2, 0.5)
		run(ts, 0.4)
		T.ok(ts:Get() < 0.3)
		run(ts, 1)
		T.eq(ts:Get(), 1)
	end)

	T.test("timescale: scales are clamped and NaN is refused", function()
		local ts = TimeScale.new()
		ts:Set("zero", 0)
		run(ts, 2)
		T.ok(ts:Get() >= 0.05, "never freezes the world: " .. ts:Get())
		ts:ClearAll()
		ts:Set("nan", 0 / 0)
		run(ts, 1)
		T.eq(ts:Get(), 1)
		ts:Set("fast", 5)
		run(ts, 1)
		T.eq(ts:Get(), 1)
	end)

	T.test("impact frames: every preset is short and well formed", function()
		for name, preset in ImpactFrames.Presets do
			T.ok(#preset.Frames >= 1, name)
			T.ok(ImpactFrames.duration(preset) <= 0.35, name .. " frames run too long")
			T.ok(preset.HitStop <= 0.2, name .. " hit stop too long")
			T.ok(preset.Shake >= 0 and preset.Shake <= 1, name)
			if preset.SlowScale then
				T.ok(preset.SlowTime and preset.SlowTime > 0, name)
				T.ok(preset.SlowScale > 0 and preset.SlowScale < 1, name)
			end
		end
	end)

	T.test("impact frames: the timeline returns each frame in turn, then nil", function()
		local slam = ImpactFrames.get("Slam")
		T.eq(ImpactFrames.at(slam, 0).Mode, "Crush")
		T.eq(ImpactFrames.at(slam, 1 / 30 + 0.001).Mode, "Flash")
		T.eq(ImpactFrames.at(slam, 3 / 30 + 0.001).Mode, "Crush")
		T.eq(ImpactFrames.at(slam, ImpactFrames.duration(slam) + 0.001), nil)
		T.eq(ImpactFrames.at(slam, -1), nil)
		T.eq(ImpactFrames.get("Nope"), nil)
	end)

	T.test("rage: does nothing until enabled", function()
		local rage = Rage.new(Config.Rage)
		rage:Add("Deflect")
		T.eq(rage.value, 0)
		T.ok(not rage:CanActivate())
	end)

	T.test("rage: starts part full when the sword breaks, builds, and releases", function()
		local rage = Rage.new(Config.Rage)
		rage:Enable(true)
		T.eq(rage.value, Config.Rage.Start)
		for _ = 1, 10 do
			rage:Add("Deflect")
		end
		T.eq(rage:Fraction(), 1)
		T.ok(rage:CanActivate())
		T.eq(rage:DamageMult(), 1)
		T.ok(rage:Activate())
		T.ok(rage:IsActive())
		T.eq(rage:DamageMult(), Config.Rage.DamageMult)
		T.eq(rage:PostureMult(), Config.Rage.PostureMult)
		T.ok(not rage:Activate(), "cannot stack a second release")
		rage:Add("Hit")
		rage:Step(Config.Rage.ActiveTime / 2)
		T.near(rage:Fraction(), 0.5, 0.01)
		rage:Step(Config.Rage.ActiveTime)
		T.ok(not rage:IsActive())
		T.eq(rage.value, 0)
		T.eq(rage:DamageMult(), 1)
	end)

	T.test("rage: bleeds away after a quiet spell, but a full meter holds", function()
		local rage = Rage.new(Config.Rage)
		rage:Enable(true)
		local start = rage.value
		rage:Step(Config.Rage.DecayDelay - 0.1)
		T.eq(rage.value, start)
		rage:Step(2)
		T.ok(rage.value < start)
		for _ = 1, 20 do
			rage:Add("Deflect")
		end
		rage:Step(60)
		T.eq(rage:Fraction(), 1)
	end)

	T.test("rage: disabling clears it", function()
		local rage = Rage.new(Config.Rage)
		rage:Enable(true)
		rage:Enable(false)
		T.eq(rage.value, 0)
		T.ok(not rage:CanActivate())
	end)

	T.test("rate limiter: a burst passes, a flood is dropped, time refills", function()
		local limiter = RateLimiter.new({ Attack = { Rate = 5, Burst = 3 } }, { Rate = 1, Burst = 1 })
		local allowed = 0
		for _ = 1, 100 do
			if limiter:Allow("Attack", 10) then
				allowed += 1
			end
		end
		T.eq(allowed, 3)
		T.eq(limiter:Dropped(), 97)
		T.ok(not limiter:Allow("Attack", 10.1))
		T.ok(limiter:Allow("Attack", 10.3))
		T.ok(limiter:Allow("Unknown", 0))
		T.ok(not limiter:Allow("Unknown", 0.5), "unknown kinds use the fallback budget")
		T.ok(limiter:Allow("Unknown", 1.6))
	end)

	T.test("rate limiter: a clock that runs backwards cannot mint tokens", function()
		local limiter = RateLimiter.new({}, { Rate = 100, Burst = 1 })
		T.ok(limiter:Allow("x", 50))
		T.ok(not limiter:Allow("x", 10))
	end)

	T.test("rate limiter: every action kind has a budget", function()
		for _, kind in { "Attack", "Guard", "Dodge", "Heal", "Crit", "Rage", "Brawl", "Retry", "Continue" } do
			local limit = Config.Remote.Limits[kind]
			T.ok(limit and limit.Rate > 0 and limit.Burst >= 1, kind)
		end
		-- the brawl budget must not starve an honest masher
		T.ok(Config.Remote.Limits.Brawl.Rate >= 14)
	end)

	T.test("payload: numbers reject NaN, infinity, wrong types and out of range", function()
		T.eq(Payload.number(5, 0, 10), 5)
		T.eq(Payload.number(0 / 0, 0, 10), nil)
		T.eq(Payload.number(math.huge, 0, 10), nil)
		T.eq(Payload.number(-math.huge, 0, 10), nil)
		T.eq(Payload.number("5", 0, 10), nil)
		T.eq(Payload.number(nil, 0, 10), nil)
		T.eq(Payload.number({}, 0, 10), nil)
		T.eq(Payload.number(11, 0, 10), nil)
		T.eq(Payload.integer(2, 1, 3), 2)
		T.eq(Payload.integer(2.5, 1, 3), nil)
		T.eq(Payload.clamped(99, 0, 10), 10)
		T.eq(Payload.clamped(0 / 0, 0, 10), nil)
	end)

	T.test("payload: enums, booleans and tables", function()
		local allowed = { Attack = true, Guard = true }
		T.eq(Payload.enum("Attack", allowed), "Attack")
		T.eq(Payload.enum("Nope", allowed), nil)
		T.eq(Payload.enum(5, allowed), nil)
		T.eq(Payload.enum(string.rep("A", 200), allowed), nil)
		T.eq(Payload.boolean(true), true)
		T.eq(Payload.boolean(1), nil)
		T.ok(Payload.fields({ a = 1 }))
		T.eq(Payload.fields("x"), nil)
		T.eq(Payload.fields(nil), nil)
	end)

	local rules = Config.Deflect
	local function tap(stamp, stacks)
		return { stamp = stamp, window = Deflect.window(rules, stacks or 0), used = false }
	end

	T.test("deflect: an on-time tap is perfect", function()
		T.eq(Deflect.judge(rules, tap(9.9), false, 10, false), "Perfect")
		T.eq(Deflect.judge(rules, tap(10.0), false, 10, false), "Perfect")
		T.eq(Deflect.judge(rules, tap(9.8), false, 10, false), "Perfect")
	end)

	T.test("deflect: an early tap is only a block", function()
		T.eq(Deflect.judge(rules, tap(9.6), false, 10, false), "Block")
	end)

	T.test("deflect: a tap long before, then released, is a clean hit", function()
		T.eq(Deflect.judge(rules, tap(9.0), false, 10, false), "Hit")
	end)

	T.test("deflect: holding guard blocks whenever it was pressed", function()
		T.eq(Deflect.judge(rules, tap(5.0), true, 10, false), "Block")
	end)

	T.test("deflect: a late tap, no tap, or an unblockable attack is a hit", function()
		T.eq(Deflect.judge(rules, tap(10.2), true, 10, false), "Hit")
		T.eq(Deflect.judge(rules, nil, true, 10, false), "Hit")
		T.eq(Deflect.judge(rules, tap(9.9), true, 10, true), "Hit")
	end)

	T.test("deflect: empty taps shrink the window down to the minimum", function()
		T.near(Deflect.window(rules, 0), rules.Window)
		T.ok(Deflect.window(rules, 1) < Deflect.window(rules, 0))
		T.near(Deflect.window(rules, 50), rules.MinWindow)
		-- 0.19 s early: perfect on a fresh window, only a block after three whiffs
		T.eq(Deflect.judge(rules, tap(9.81, 0), false, 10, false), "Perfect")
		T.eq(Deflect.judge(rules, tap(9.81, 3), false, 10, false), "Block")
	end)

	T.test("deflect: a used tap blocks while held and never deflects", function()
		local spent = tap(9.9)
		spent.used = true
		T.eq(Deflect.judge(rules, spent, true, 10, false), "Block", "held")
		T.eq(Deflect.judge(rules, spent, false, 10, false), "Block", "a recent press still blocks")
		local held = Deflect.heldTap()
		T.eq(Deflect.judge(rules, held, true, 10, false), "Block")
		T.eq(Deflect.judge(rules, held, false, 10, false), "Hit", "released: nothing in the way")
		T.eq(Deflect.judge(rules, held, true, 10, true), "Hit", "unblockable")
	end)

	T.test("deflect: one press per hit, and mashing only blocks", function()
		T.eq(Deflect.canPerfect(rules, 0, false), true)
		T.eq(Deflect.canPerfect(rules, 0, true), false, "second press at the same hit")
		T.eq(Deflect.canPerfect(rules, rules.WhiffLock - 1, false), true)
		T.eq(Deflect.canPerfect(rules, rules.WhiffLock, false), false, "hammering the button")
		-- A masher: a press every 0.15 s for 3 s before an impact at t = 10.
		local stacks, whiffUntil, committed, best = 0, 0, false, "Hit"
		local t = 7
		while t <= 10.05 do
			local live = if t < whiffUntil then stacks else 0
			local press = tap(t, live)
			press.used = not Deflect.canPerfect(rules, live, committed)
			if Deflect.isWhiff(rules, t, 10) then
				stacks, whiffUntil = live + 1, t + rules.WhiffDuration
			else
				committed = true
			end
			local verdict = Deflect.judge(rules, press, true, 10, false)
			if verdict == "Perfect" then
				best = "Perfect"
			elseif verdict == "Block" and best == "Hit" then
				best = "Block"
			end
			t += 0.15
		end
		T.eq(best, "Block", "mashing never earns a perfect deflect")
	end)

	T.test("deflect: client stamps can only move a little into the past", function()
		T.eq(Deflect.clampStamp(99.9, 100, 0.3), 99.9)
		T.eq(Deflect.clampStamp(50, 100, 0.3), 99.7)
		T.eq(Deflect.clampStamp(500, 100, 0.3), 100)
		T.eq(Deflect.clampStamp(0 / 0, 100, 0.3), 100)
		T.eq(Deflect.clampStamp("now", 100, 0.3), 100)
		T.eq(Deflect.clampStamp(nil, 100, 0.3), 100)
	end)

	T.test("deflect: whiff detection", function()
		T.ok(Deflect.isWhiff(rules, 10, -math.huge), "nothing coming")
		T.ok(Deflect.isWhiff(rules, 10, 12), "too far ahead")
		T.ok(not Deflect.isWhiff(rules, 10, 10.3), "a hit is coming")
		T.ok(Deflect.isWhiff(rules, 10, 9.5), "the hit already landed")
	end)
end
