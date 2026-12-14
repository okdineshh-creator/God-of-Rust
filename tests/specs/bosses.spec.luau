--!nocheck
return function(T, load)
	local BossPhases = load("Combat/BossPhases")
	local Catalog = load("Bosses/Catalog")
	local Attacks = load("EnemyAttacks")
	local AnimHooks = load("AnimHooks")
	local ImpactFrames = load("Combat/ImpactFrames")
	local Config = load("Config")

	local phases = {
		{ Id = "One", Floor = 0.5, Attacks = { "A" }, Speed = 1, Idle = 1, Damage = 1, PostureRegen = 1, Exit = "Break" },
		{ Id = "Two", Floor = 0, FloorHealth = 1, Attacks = { "A" }, Speed = 1, Idle = 1, Damage = 1, PostureRegen = 1, Exit = "Finish" },
	}

	T.test("phases: damage above the floor passes through", function()
		local p = BossPhases.new(100, phases)
		local health, gated = p:Damage(100, 30)
		T.eq(health, 70)
		T.eq(gated, false)
	end)

	T.test("phases: a huge hit cannot skip the phase, and gates exactly once", function()
		local p = BossPhases.new(100, phases)
		local health, gated = p:Damage(80, 9999)
		T.eq(health, 50)
		T.eq(gated, true)
		T.ok(p:IsGated())
		health, gated = p:Damage(health, 9999)
		T.eq(health, 50)
		T.eq(gated, false)
	end)

	T.test("phases: advance opens the next floor", function()
		local p = BossPhases.new(100, phases)
		p:Damage(100, 60)
		local nextPhase = p:Advance()
		T.eq(nextPhase.Id, "Two")
		T.ok(not p:IsGated())
		T.ok(p:IsLast())
		local health, gated = p:Damage(50, 20)
		T.eq(health, 30)
		T.eq(gated, false)
		health, gated = p:Damage(health, 500)
		T.eq(health, 1, "held at a sliver for the finisher")
		T.eq(gated, true)
		T.eq(p:Advance(), nil)
	end)

	T.test("phases: release lets a failed finisher be earned again", function()
		local p = BossPhases.new(100, phases)
		p:Reset(2)
		local health, gated = p:Damage(10, 50)
		T.eq(gated, true)
		p:Release()
		health = 13 -- healed by the break
		health, gated = p:Damage(health, 50)
		T.eq(health, 1)
		T.eq(gated, true)
	end)

	T.test("phases: a last phase with no exit lets the boss die", function()
		local p = BossPhases.new(100, { { Id = "Only", Floor = 0, Attacks = { "A" }, Speed = 1, Idle = 1, Damage = 1, PostureRegen = 1 } })
		local health, gated = p:Damage(10, 50)
		T.eq(health, 0)
		T.eq(gated, false)
	end)

	T.test("phases: bad damage values change nothing", function()
		local p = BossPhases.new(100, phases)
		T.eq((p:Damage(80, 0 / 0)), 80)
		T.eq((p:Damage(80, -50)), 80)
		T.eq((p:Damage(80, 0)), 80)
	end)

	T.test("phases: ceilings for retry checkpoints", function()
		local p = BossPhases.new(100, phases)
		T.eq(p:CeilingHealth(1), 100)
		T.eq(p:CeilingHealth(2), 50)
		p:Reset(2)
		T.eq(p:Index(), 2)
		T.eq(p:CeilingHealth(), 50)
		p:Reset(99)
		T.eq(p:Index(), 2)
		p:Reset()
		T.eq(p:Index(), 1)
	end)

	T.test("phases: validate catches bad tables", function()
		T.empty(BossPhases.validate(phases))
		local bad = {
			{ Id = "A", Floor = 0.3, Attacks = {}, Speed = 1, Idle = 1, Damage = 1, PostureRegen = 1 },
			{ Id = "B", Floor = 0.6, Attacks = {}, Speed = 0, Idle = 1, Damage = 1, PostureRegen = 1 },
		}
		T.ok(#BossPhases.validate(bad) >= 2)
		T.ok(#BossPhases.validate({}) >= 1)
	end)

	-- The real bosses -----------------------------------------------------------

	T.test("bosses: the order of fights is Grell then Vane", function()
		T.eq(Catalog.First, "Grell")
		T.eq(Config.Encounter.First, Catalog.First)
		T.eq(Catalog.ById.Grell.Next, "Vane")
		T.eq(Catalog.ById.Vane.Next, nil)
		T.eq(Catalog.get("Nobody"), nil)
	end)

	for id, def in Catalog.ById do
		T.test("bosses: " .. id .. " has the intended number of valid phases", function()
			T.eq(def.Id, id)
			T.eq(#def.Phases, if id == "Vane" then 3 else 2)
			T.empty(BossPhases.validate(def.Phases), id)
		end)

		T.test("bosses: " .. id .. " only lists attacks that exist", function()
			for _, phase in def.Phases do
				for _, attackId in phase.Attacks do
					local attack = Attacks.ById[attackId]
					T.ok(attack, id .. " phase " .. phase.Id .. " lists missing attack " .. attackId)
					T.ok(#attack.Hits >= 1)
					for _, hit in attack.Hits do
						T.ok(hit.Windup >= 0.4, attackId .. " wind-up is too short to read")
						T.ok(hit.Damage > 0 and hit.Damage < 60, attackId .. " damage out of range")
						if attack.Unblockable then
							T.eq(hit.DeflectPosture, 0, attackId)
						else
							T.ok(hit.DeflectPosture > hit.BlockPosture, attackId .. ": a deflect must hurt the boss more than a block hurts the player")
						end
					end
				end
			end
		end)

		T.test("bosses: " .. id .. " phase events point at things that exist", function()
			for _, phase in def.Phases do
				if phase.Exit then
					T.ok(def.Exit[phase.Exit], id .. ": missing exit event " .. phase.Exit)
				end
				if #phase.Attacks == 0 then
					local enter = def.Enter[phase.Id]
					T.ok(enter and enter.Brawl, id .. " phase " .. phase.Id .. " has no attacks and no brawl")
				end
			end
			for _, events in { def.Enter, def.Exit } do
				for name, event in events do
					if event.Brawl then
						T.ok(def.Brawls[event.Brawl], id .. "." .. name .. ": missing brawl " .. event.Brawl)
					end
					if event.Cutscene then
						T.ok(event.CutsceneTime and event.CutsceneTime > 0, id .. "." .. name .. ": cutscene needs a time")
					end
					if event.BreakHeal then
						T.ok(event.BreakHeal > 0 and event.BreakHeal < 0.5)
					end
				end
			end
			for phaseId in def.Enter do
				local found = false
				for _, phase in def.Phases do
					found = found or phase.Id == phaseId
				end
				T.ok(found, id .. ": Enter event for unknown phase " .. phaseId)
			end
		end)

		T.test("bosses: " .. id .. " brawl outcomes use impact presets that exist", function()
			for scriptId, script in def.Brawls do
				for stageId, stage in script.Stages do
					for _, outcome in { stage.Success, stage.Perfect, stage.Fail, stage.FailOut } do
						if outcome and outcome.Impact then
							T.ok(ImpactFrames.get(outcome.Impact), scriptId .. "." .. stageId .. ": unknown impact " .. outcome.Impact)
						end
					end
				end
			end
		end)

		T.test("bosses: " .. id .. " finishers kill, and only finishers", function()
			local kills = 0
			for _, script in def.Brawls do
				for _, stage in script.Stages do
					for _, outcome in { stage.Success, stage.Perfect, stage.Fail, stage.FailOut } do
						if outcome and outcome.Kill then
							kills += 1
							T.eq(outcome.End, "Win")
						end
					end
				end
			end
			T.ok(kills >= 1, id .. " has no killing blow")
		end)
	end

	T.test("bosses: Vane's second phase is faster and has new attacks", function()
		local one, two = Catalog.ById.Vane.Phases[1], Catalog.ById.Vane.Phases[2]
		T.ok(two.Speed < one.Speed)
		T.ok(two.Damage > one.Damage)
		T.ok(#two.Attacks > #one.Attacks)
		T.eq(one.Exit, "SwordBreak")
		T.eq(Catalog.ById.Vane.Exit.SwordBreak.SetWeapon, "Broken")
		T.eq(Catalog.ById.Vane.Exit.SwordBreak.Rage, true)
	end)

	T.test("bosses: the broken sword is shorter and quicker than the rusty one", function()
		local whole, broken = Config.PlayerAttacks, Config.BrokenSword
		T.eq(#broken.Light, #whole.Light)
		for i, light in broken.Light do
			T.ok(light.Range < whole.Light[i].Range)
			T.ok(light.Duration < whole.Light[i].Duration)
			T.ok(light.Windup < light.Duration)
		end
		T.ok(broken.Heavy.Range < whole.Heavy.Range)
	end)

	T.test("hooks: the catalog names every attack, brawl beat and cutscene", function()
		local names = AnimHooks.catalog(Catalog.ById)
		local set = {}
		for _, name in names do
			T.ok(not set[name], "duplicate " .. name)
			set[name] = true
		end
		for _, expected in {
			"Grell_Atk_GuardChop",
			"Vane_Atk_TollChain",
			"Grell_HandCut",
			"Grell_GrellRage_Lift",
			"Crone_GrellRage_Slam",
			"Vane_VaneSwordBreak_Struggle",
			"Crone_VaneFinisher_Strike",
			"Vane_Death",
			"Crone_Light1",
			"Crone_SwordBreak",
		} do
			T.ok(set[expected], "missing hook " .. expected)
		end
		T.ok(#names > 50)
	end)

	T.test("vane: the blade breaks on the struggle beat, whatever the player does", function()
		local Vane = Catalog.get("Vane")
		local struggle = Vane.Brawls.VaneSwordBreak.Stages.Struggle
		T.eq(struggle.Success.Weapon, "Broken")
		T.eq(struggle.Fail.Weapon, "Broken")
		T.eq(Vane.Exit.SwordBreak.SetWeapon, "Broken", "the event leaves the same weapon behind")
	end)

	T.test("hooks: no handler means the stand-in plays", function()
		T.eq(AnimHooks.hasHandler(), false)
		T.eq(AnimHooks.fire({}, "Crone_Light1", {}), false)
		local seen
		AnimHooks.setHandler(function(actor, name, params)
			seen = name .. ":" .. tostring(params.phase)
			return name == "Crone_Light1"
		end)
		T.eq(AnimHooks.fire({}, "Crone_Light1", { phase = "Windup" }), true)
		T.eq(seen, "Crone_Light1:Windup")
		T.eq(AnimHooks.fire({}, "Crone_Heavy"), false)
		T.eq(AnimHooks.fire(nil, "Crone_Light1"), false, "no actor, no animation")
		AnimHooks.setHandler(function()
			error("boom")
		end)
		T.eq(AnimHooks.fire({}, "Crone_Light1"), false, "a crashing handler falls back")
		AnimHooks.setHandler(nil)
	end)
end
