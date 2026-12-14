--!nocheck
-- Combat v08: the thrown sword (shared/Combat/Toll), the second wind
-- (shared/Combat/SecondWind) and the rage meter's Empty.
return function(T, load)
	local Toll = load("Combat/Toll")
	local SecondWind = load("Combat/SecondWind")
	local Rage = load("Combat/Rage")
	local Config = load("Config")
	local Catalog = load("Bosses/Catalog")
	local Phases = load("Combat/BossPhases")
	local TC = Config.Toll

	T.test("toll: three equal segments from the ceiling down to the floor", function()
		local s = Toll.new(3, 721, 1)
		T.near(Toll.edgeOf(s, 1), 481, 1e-9)
		T.near(Toll.edgeOf(s, 2), 241, 1e-9)
		T.near(Toll.edgeOf(s, 3), 1, 1e-9)
		T.near(Toll.edgeOf(s, 0), 721, 1e-9)
		T.near(Toll.edge(s), 481, 1e-9)
		T.ok(not Toll.done(s))
	end)

	T.test("toll: ordinary blows never cross the segment edge", function()
		local s = Toll.new(3, 721, 1)
		T.near(Toll.limit(s, 721, 100), 100, 1e-9, "inside the segment it all lands")
		T.near(Toll.limit(s, 500, 100), 19, 1e-9, "held at the edge")
		T.near(Toll.limit(s, 481, 100), 0, 1e-9, "at the edge nothing lands")
		T.eq(Toll.limit(s, 600, 0 / 0), 0, "NaN lands nothing")
		T.eq(Toll.limit(s, 600, -5), 0)
	end)

	T.test("toll: a punch drops him to the next edge; the last one reaches the floor", function()
		local s = Toll.new(3, 721, 1)
		T.near(Toll.punch(s), 481, 1e-9)
		T.eq(s.tolls, 1)
		T.near(Toll.edge(s), 241, 1e-9)
		T.near(Toll.limit(s, 300, 100), 59, 1e-9)
		T.near(Toll.punch(s), 241, 1e-9)
		-- Last segment: blows stop a margin above the floor.
		T.near(Toll.limit(s, 241, 1000), 240 - Toll.Margin, 1e-9)
		T.near(Toll.punch(s), 1, 1e-9)
		T.ok(Toll.done(s))
		T.near(Toll.punch(s), 1, 1e-9, "no fourth toll")
		T.eq(s.tolls, 3)
		T.near(Toll.limit(s, 50, 30), 30, 1e-9, "once done the limit is off")
	end)

	T.test("toll: Vane's last phase, punched three times, gates at the finisher", function()
		local vane = Catalog.ById.Vane
		local phases = Phases.new(vane.Stats.MaxHealth, vane.Phases)
		phases:Reset(3)
		local last = phases:Current()
		T.eq(last.Tolls, TC.Needed)
		local s = Toll.new(last.Tolls, phases:CeilingHealth(), phases:FloorHealth())
		local health = phases:CeilingHealth()
		-- Wailing on him alone never ends it.
		for _ = 1, 200 do
			local amount = Toll.limit(s, health, 60)
			local after, gated = phases:Damage(health, amount)
			T.ok(not gated)
			health = after
		end
		T.near(health, Toll.edge(s), 1e-6)
		for i = 1, TC.Needed do
			local target = Toll.punch(s)
			local after, gated = phases:Damage(health, math.max(health - target, 1e-3))
			health = after
			T.eq(gated, i == TC.Needed, "punch " .. i)
		end
		T.eq(phases:Current().Exit, "Finisher")
	end)

	T.test("toll: a hurled sword lands inside, clear of the player and of its last spot", function()
		for k = 0, 39 do
			local roll = k / 40
			local a = roll * math.pi * 2
			local fromX, fromZ = math.cos(a) * 20, math.sin(a) * 20
			local px, pz = math.cos(a + 2) * 15, math.sin(a + 2) * 15
			local lx, lz = fromX + 5, fromZ - 3
			local x, z = Toll.landing(fromX, fromZ, px, pz, lx, lz,
				TC.ThrowDistance, TC.ArenaRadius, TC.PlayerClear, TC.SpotClear, roll)
			T.ok(math.sqrt(x * x + z * z) <= TC.ArenaRadius + 1e-6, "inside the arena")
			T.ok(math.sqrt((x - px) ^ 2 + (z - pz) ^ 2) >= TC.PlayerClear, "clear of the player")
			T.ok(math.sqrt((x - lx) ^ 2 + (z - lz) ^ 2) >= TC.SpotClear, "clear of the last spot")
		end
	end)

	T.test("toll: the first throw with no last spot only needs the player clear", function()
		local x, z = Toll.landing(0, -12, 0, 24, nil, nil, TC.ThrowDistance, TC.ArenaRadius, TC.PlayerClear, TC.SpotClear, 0.3)
		T.near(math.sqrt(x * x + (z + 12) ^ 2), TC.ThrowDistance, 1e-6)
		T.ok(math.sqrt(x * x + (z - 24) ^ 2) >= TC.PlayerClear)
	end)

	T.test("toll: config is self-consistent", function()
		T.eq(TC.Needed, 3)
		T.ok(TC.SpotClear >= 12, "contract: at least 12 studs from the last spot")
		T.ok(TC.PlayerClear >= 9, "contract: about 9 studs from the player")
		T.ok(TC.ArenaRadius < 36, "inside the boss's own leash")
		T.ok(TC.PunchWindup < TC.PunchDuration)
		T.ok(TC.Slash.Windup < TC.Slash.Duration)
		T.ok(TC.PunchWindup < TC.Reel, "a punch pressed at once lands inside the reel")
		T.ok(Config.Remote.Limits.Take and Config.Remote.Limits.Rise)
	end)

	T.test("second wind: ready only with a full meter, unused, outside scripted beats, in the last phase", function()
		local base = { rageEnabled = true, rageFraction = 1, rageActive = false, used = false, scripted = false, lastPhase = true }
		T.eq(SecondWind.ready(base), true)
		local function with(k, v)
			local f = table.clone(base)
			f[k] = v
			return SecondWind.ready(f)
		end
		T.eq(with("rageEnabled", false), false)
		T.eq(with("rageFraction", 0.99), false)
		T.eq(with("rageActive", true), false, "a release in progress is not a full meter")
		T.eq(with("used", true), false, "once per attempt")
		T.eq(with("scripted", true), false, "never in a brawl or cutscene")
		T.eq(with("lastPhase", false), false, "v09: the rise belongs to the last phase")
	end)

	T.test("second wind: config", function()
		local SW = Config.SecondWind
		T.eq(SW.Health, 50)
		T.eq(SW.Window, 5)
		T.near(SW.Invulnerable, 1.5)
		T.near(SW.BossIdle, 1.2)
		T.ok(SW.Health < Config.Player.MaxHealth)
	end)

	T.test("rage: Empty spends the meter and ends a release", function()
		local rage = Rage.new(Config.Rage)
		rage:Enable(true)
		for _ = 1, 100 do
			rage:Add("Deflect")
		end
		T.eq(rage:Fraction(), 1)
		rage:Empty()
		T.eq(rage:Fraction(), 0)
		T.ok(not rage:IsActive())
		for _ = 1, 100 do
			rage:Add("Deflect")
		end
		T.ok(rage:Activate())
		rage:Empty()
		T.ok(not rage:IsActive())
		T.eq(rage:Fraction(), 0)
		T.ok(rage.enabled, "the meter stays on")
	end)
end
