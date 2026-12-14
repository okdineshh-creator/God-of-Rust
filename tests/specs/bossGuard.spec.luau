--!nocheck
return function(T, load)
	local BossGuard = load("Combat/BossGuard")
	local Config = load("Config")
	local Catalog = load("Bosses/Catalog")
	local C = Config.BossGuard

	T.test("boss guard: the first blows of a string land, the next one is turned", function()
		local t = BossGuard.new()
		for i = 1, 3 do
			T.eq(BossGuard.turns(t, C, 3, i * 0.4, true, false), false, "blow " .. i)
		end
		T.eq(BossGuard.turns(t, C, 3, 1.6, true, false), true, "the fourth is turned")
		T.eq(BossGuard.turns(t, C, 3, 2.0, true, false), false, "and the string starts over")
	end)

	T.test("boss guard: blows into an attack, a recovery or a stagger always land", function()
		local t = BossGuard.new()
		for i = 1, 8 do
			T.eq(BossGuard.turns(t, C, 3, i * 0.4, false, false), false)
		end
		T.eq(BossGuard.turns(t, C, 3, 3.6, true, false), true, "but they count: free again, he turns the next")
	end)

	T.test("boss guard: a pause starts the string over; rage and a phase without a guard are never turned", function()
		local t = BossGuard.new()
		for i = 1, 3 do
			BossGuard.turns(t, C, 3, i * 0.4, true, false)
		end
		T.eq(BossGuard.turns(t, C, 3, 1.2 + C.Memory + 0.1, true, false), false, "after a pause")
		t = BossGuard.new()
		for i = 1, 10 do
			T.eq(BossGuard.turns(t, C, 3, i * 0.4, true, true), false, "raging")
		end
		t = BossGuard.new()
		for i = 1, 10 do
			T.eq(BossGuard.turns(t, C, nil, i * 0.4, true, false), false, "no GuardAfter")
		end
	end)

	T.test("boss guard: reset forgets the string", function()
		local t = BossGuard.new()
		for i = 1, 3 do
			BossGuard.turns(t, C, 3, i * 0.4, true, false)
		end
		BossGuard.reset(t)
		T.eq(BossGuard.turns(t, C, 3, 1.6, true, false), false)
	end)

	T.test("boss guard: Vane tightens by phase, Grell is lenient, the numbers are sane", function()
		local vane, grell = Catalog.ById.Vane, Catalog.ById.Grell
		T.eq(vane.Phases[1].GuardAfter, 4)
		T.eq(vane.Phases[2].GuardAfter, 3)
		T.eq(vane.Phases[3].GuardAfter, nil, "v08: never in the unbreakable last phase")
		T.eq(grell.Phases[1].GuardAfter, 5)
		T.ok(C.Memory > Config.PlayerAttacks.Light[3].Duration, "a full light chain is one string")
		T.ok(C.PostureShare > 0 and C.PostureShare < 1)
		T.ok(C.PlayerPosture > 0 and C.PlayerPosture < Config.Player.MaxPosture / 4)
		T.ok(C.Riposte < 0.5)
	end)
end
