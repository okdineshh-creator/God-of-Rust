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
		for _, kind in { "Attack", "Guard", "Dodge", "Heal", "Crit", "Rage", "Brawl", "Retry", "Continue", "Rise", "Take", "SkipIntro" } do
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

	T.test("deflect tiers: a press close to impact is precise, an earlier one only perfect", function()
		local verdict, precise = Deflect.judge(rules, tap(9.95), false, 10, false)
		T.eq(verdict, "Perfect")
		T.eq(precise, true)
		verdict, precise = Deflect.judge(rules, tap(9.92), false, 10, false)
		T.eq(verdict, "Perfect")
		T.eq(precise, true, "inside PreciseWindow")
		verdict, precise = Deflect.judge(rules, tap(9.85), false, 10, false)
		T.eq(verdict, "Perfect")
		T.eq(precise, false, "perfect, not precise")
		verdict, precise = Deflect.judge(rules, tap(10.04), false, 10, false)
		T.eq(verdict, "Perfect")
		T.eq(precise, true, "the late side keeps the server tolerance")
	end)

	T.test("deflect tiers: blocks, hits, used presses and old rules are never precise", function()
		local _, precise = Deflect.judge(rules, tap(9.6), false, 10, false)
		T.eq(precise, false, "block")
		_, precise = Deflect.judge(rules, tap(9.97), false, 10, true)
		T.eq(precise, false, "unblockable")
		local spent = tap(9.97)
		spent.used = true
		local verdict
		verdict, precise = Deflect.judge(rules, spent, true, 10, false)
		T.eq(verdict, "Block")
		T.eq(precise, false, "one perfect per hit")
		local old = table.clone(rules)
		old.PreciseWindow = nil
		verdict, precise = Deflect.judge(old, tap(9.97), false, 10, false)
		T.eq(verdict, "Perfect")
		T.eq(precise, false, "no PreciseWindow, no precise tier")
	end)

	T.test("deflect tiers: the precise window survives whiff shrink and pays more", function()
		T.ok(rules.PreciseWindow < rules.Window)
		T.ok(rules.PreciseWindow <= rules.MinWindow, "a shrunk window still holds the precise tier")
		T.ok(rules.PreciseMult > 1)
		local verdict, precise = Deflect.judge(rules, tap(9.95, 50), false, 10, false)
		T.eq(verdict, "Perfect")
		T.eq(precise, true)
	end)

	T.test("posture: regen scales with health and the shatter numbers hang together", function()
		local P, PO = Config.Player, Config.Posture
		T.near(P.PostureRegenMinFactor, 0.45)
		T.near(P.PostureRegenMinFactor + (1 - P.PostureRegenMinFactor) * 1, 1, 1e-9, "full health regens at the old rate")
		T.ok(PO.ShatterDelay > 0 and PO.ShatterRegen > 0)
		T.ok(PO.HeavyRelief > PO.HitRelief and PO.HitRelief > 0)
		T.ok(PO.ShatterStun < P.GuardBreakStun, "the shatter stun is shorter than a guard break")
		-- Untouched, the lock lasts its delay plus a full drain: long, but not forever.
		local lock = PO.ShatterDelay + P.MaxPosture / PO.ShatterRegen
		T.ok(lock > 8 and lock < 14, "lock " .. lock)
	end)

	-- Lessons -------------------------------------------------------------------
	local Lessons = load("Combat/Lessons")
	local L = Config.Lessons

	T.test("lessons: config and list match the contract", function()
		T.eq(L.Enabled, true)
		T.near(L.SlowScale, 0.06)
		T.near(L.SlowLead, 0.40)
		T.near(L.SlowMax, 8)
		T.near(L.DamageScale, 0.5)
		T.eq(L.Tries, 3)
		local Attacks = load("EnemyAttacks")
		local Catalog = load("Bosses/Catalog")
		for _, lesson in Lessons.List do
			local def = Catalog.ById[lesson.Boss]
			T.ok(def, lesson.Id .. ": unknown boss")
			T.ok(Attacks.ById[lesson.Attack], lesson.Id .. ": unknown attack")
			local found = false
			for _, phase in def.Phases do
				if phase.Id == lesson.Phase then
					found = table.find(phase.Attacks, lesson.Attack) ~= nil
				end
			end
			T.ok(found, lesson.Id .. ": its attack is not in its phase")
			if lesson.Action == "Guard" then
				T.ok(not Attacks.ById[lesson.Attack].Unblockable, lesson.Id .. ": a guard lesson needs a blockable hit")
			end
		end
		T.eq(Lessons.ById.Deflect.Attack, "GuardChop")
		T.eq(Lessons.ById.Evade.Attack, "Shove")
		T.eq(Lessons.ById.Heel.Attack, "IronHeel")
		T.eq(Lessons.ById.Reap.Attack, "PikeReap")
		local thrusts = Lessons.ById.Thrusts
		T.eq(thrusts.Boss, "Vane")
		T.eq(thrusts.Phase, "LastToll")
		T.eq(thrusts.Attack, "PikeTriple")
		T.eq(thrusts.At, 2)
		T.eq(thrusts.After, "Reap")
		T.eq(thrusts.Action, "Dodge")
		T.eq(thrusts.Slow, true)
		-- About six real seconds of hang, inside the slow's limit.
		T.ok(L.SlowLead / L.SlowScale > 5 and L.SlowLead / L.SlowScale <= L.SlowMax)
	end)

	T.test("lessons: Thrusts comes on the second LastToll attack after Reap is done", function()
		local book = Lessons.newBook()
		T.eq(Lessons.due(book, "Vane", "LastToll", 0).Id, "Reap")
		T.eq(Lessons.settle(book, Lessons.ById.Reap, "Dodged", L.Tries, 1), "Done")
		T.eq(Lessons.due(book, "Vane", "LastToll", 1), nil, "the first attack after it is free")
		T.eq(Lessons.due(book, "Vane", "LastToll", 2).Id, "Thrusts")
		T.eq(Lessons.settle(book, Lessons.ById.Thrusts, "Block", L.Tries, 3), "Missed", "guarding it is not the lesson")
		T.eq(Lessons.settle(book, Lessons.ById.Thrusts, "Dodged", L.Tries, 4), "Done")
		T.eq(Lessons.due(book, "Vane", "LastToll", 5), nil)
	end)

	T.test("time scale: the lesson slow is honoured, not clamped away", function()
		local TimeScale = load("Combat/TimeScale")
		local t = TimeScale.new()
		t:Set("Lesson", L.SlowScale, L.SlowMax)
		for _ = 1, 60 do
			t:Step(1 / 60)
		end
		T.near(t:Get(), L.SlowScale, 1e-3)
		t:Clear("Lesson")
		for _ = 1, 120 do
			t:Step(1 / 60)
		end
		T.near(t:Get(), 1, 1e-3)
	end)

	T.test("lessons: Deflect on Grell's first attack, Evade on the second after it", function()
		local book = Lessons.newBook()
		T.eq(Lessons.due(book, "Grell", "Duel", 0).Id, "Deflect")
		T.eq(Lessons.due(book, "Vane", "Duel", 0), nil, "nothing for Vane's first phase")
		T.eq(Lessons.settle(book, Lessons.ById.Deflect, "Perfect", L.Tries, 1), "Done")
		T.eq(Lessons.due(book, "Grell", "Duel", 1), nil, "the first attack after it is free")
		T.eq(Lessons.due(book, "Grell", "Duel", 2).Id, "Evade", "the second is the shove")
		T.eq(Lessons.settle(book, Lessons.ById.Evade, "Dodged", L.Tries, 2), "Done")
		T.eq(Lessons.due(book, "Grell", "Duel", 3), nil, "done lessons never come back")
	end)

	T.test("lessons: Heel on Vane's first Comeback attack, Reap on his first LastToll attack", function()
		local book = Lessons.newBook()
		T.eq(Lessons.due(book, "Vane", "Comeback", 0).Id, "Heel")
		T.eq(Lessons.due(book, "Vane", "LastToll", 0).Id, "Reap")
	end)

	T.test("lessons: a missed slow lesson repeats up to Tries, then is done", function()
		local book = Lessons.newBook()
		local reap = Lessons.ById.Reap
		for i = 1, L.Tries do
			T.eq(Lessons.due(book, "Vane", "LastToll", i - 1), reap, "try " .. i)
			T.eq(Lessons.settle(book, reap, "Hit", L.Tries, i), "Missed")
		end
		T.ok(Lessons.due(book, "Vane", "LastToll", L.Tries) ~= reap, "used up: the reap is not taught again")
		-- (v08: the Thrusts lesson, waiting on the reap, now follows.)
		T.eq(Lessons.due(book, "Vane", "LastToll", L.Tries).Id, "Thrusts")
	end)

	T.test("lessons: a hit that never resolved, or a walk out of reach, costs no try", function()
		local book = Lessons.newBook()
		local deflect = Lessons.ById.Deflect
		for _ = 1, 10 do
			T.eq(Lessons.settle(book, deflect, "Void", L.Tries, 1), "Missed")
			T.eq(Lessons.settle(book, deflect, "Away", L.Tries, 1), "Missed")
		end
		T.eq(book.Deflect.tries, 0)
		T.eq(Lessons.due(book, "Grell", "Duel", 0), deflect)
		T.eq(Lessons.settle(book, deflect, "Block", L.Tries, 1), "Missed", "a block is not a deflect")
		T.eq(book.Deflect.tries, 1)
	end)

	T.test("lessons: the heel is taught in slow motion until it is evaded", function()
		local book = Lessons.newBook()
		local heel = Lessons.ById.Heel
		T.eq(heel.Slow, true)
		T.eq(heel.Action, "Dodge")
		T.eq(Lessons.settle(book, heel, "Away", L.Tries, 1), "Missed", "out of reach teaches nothing")
		T.eq(Lessons.settle(book, heel, "Hit", L.Tries, 1), "Missed")
		T.eq(Lessons.due(book, "Vane", "Comeback", 3), heel, "it comes again")
		T.eq(Lessons.settle(book, heel, "Dodged", L.Tries, 4), "Done")
		T.eq(Lessons.due(book, "Vane", "Comeback", 5), nil)
	end)

	T.test("lessons: they survive a retry, and the shove counts again from the phase start", function()
		local book = Lessons.newBook()
		Lessons.settle(book, Lessons.ById.Deflect, "Perfect", L.Tries, 4)
		T.eq(Lessons.due(book, "Grell", "Duel", 4), nil)
		-- Died and retried: the phase starts over at zero attacks.
		T.eq(Lessons.due(book, "Grell", "Duel", 0), nil, "the first attack is free")
		T.eq(Lessons.due(book, "Grell", "Duel", 1).Id, "Evade")
	end)

	T.test("lessons: reset and mark all done", function()
		local book = Lessons.newBook()
		Lessons.setAll(book, true)
		for _, lesson in Lessons.List do
			T.eq(Lessons.due(book, lesson.Boss, lesson.Phase, 10), nil, lesson.Id)
		end
		Lessons.setAll(book, false)
		T.eq(Lessons.due(book, "Grell", "Duel", 0).Id, "Deflect")
		T.eq(Lessons.describe(book).Deflect, "Pending:0")
	end)
end
