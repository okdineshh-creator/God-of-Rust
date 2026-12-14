--!nocheck
return function(T, load)
	local Stagger = load("Combat/Stagger")
	local Catalog = load("Bosses/Catalog")

	local function poise(bossId, phaseIndex)
		local def = Catalog.ById[bossId]
		return def.Stats.Poise * (def.Phases[phaseIndex].Poise or 1)
	end

	T.test("stagger: recoil is counter time over poise, plus a precise bonus, clamped", function()
		T.near(Stagger.recoil(1.0, 1.0, false), 1.0)
		T.near(Stagger.recoil(1.0, 1.0, true), 1.25)
		T.near(Stagger.recoil(0.9, 1.8, false), 0.5)
		T.eq(Stagger.recoil(0.9, 10, false), 0.35, "never shorter than the floor")
		T.eq(Stagger.recoil(3, 0.5, true), 1.6, "never longer than the ceiling")
	end)

	T.test("stagger: only the last hit, or a precise deflect on a light boss, interrupts", function()
		T.eq(Stagger.interrupts(1.68, false, true), true)
		T.eq(Stagger.interrupts(1.68, true, true), true)
		T.eq(Stagger.interrupts(0.9, true, false), true)
		T.eq(Stagger.interrupts(1.0, true, false), true, "poise 1 is still light enough")
		T.eq(Stagger.interrupts(0.9, false, false), false, "a perfect deflect does not cut a chain")
		T.eq(Stagger.interrupts(1.2, true, false), false, "a heavy boss rides out a precise deflect")
	end)

	T.test("stagger: a deflected chain hesitates less the heavier the boss", function()
		T.near(Stagger.flinch(1), 0.12)
		T.near(Stagger.flinch(0.9), 0.12 / 0.9)
		T.ok(Stagger.flinch(1.68) < Stagger.flinch(1.2))
		T.ok(Stagger.flinch(0) < math.huge, "no division by zero")
	end)

	T.test("stagger: Grell is light, Vane gets heavier every phase", function()
		T.near(poise("Grell", 1), 0.9)
		local last = 0
		for index, expected in { 1.2, 1.44, 1.92 } do
			local p = poise("Vane", index)
			T.near(p, expected, 1e-9, "Vane phase " .. index)
			T.ok(p > last)
			last = p
		end
	end)

	T.test("stagger: the contract's open times (size and level decide the stagger)", function()
		local grell, vane = Catalog.ById.Grell.Stats, Catalog.ById.Vane.Stats
		-- A precise deflect cuts Grell's chain and opens him for about 1.36 s.
		T.ok(Stagger.interrupts(poise("Grell", 1), true, false))
		T.near(Stagger.recoil(grell.CounterTime, poise("Grell", 1), true), 1.36, 0.01)
		-- Vane in his last phase (v08 poise 1.6): about 0.47 s, 0.72 s when precise.
		T.ok(not Stagger.interrupts(poise("Vane", 3), true, false))
		T.near(Stagger.recoil(vane.CounterTime, poise("Vane", 3), false), 0.47, 0.01)
		T.near(Stagger.recoil(vane.CounterTime, poise("Vane", 3), true), 0.72, 0.01)
	end)
end
