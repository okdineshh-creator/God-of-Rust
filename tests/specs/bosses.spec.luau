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
						elseif hit.GuardPush then
							-- v08: a guard-driving thrust is built to be evaded, not guarded.
							T.ok(hit.GuardPush > 0 and hit.GuardPush < 20, attackId .. " guard push")
							T.ok(hit.DeflectPosture > 0, attackId)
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

	T.test("vane: 2400 health and the v08 phase table", function()
		local vane = Catalog.ById.Vane
		T.near(vane.Stats.MaxHealth, 2400, 1e-6)
		T.near(vane.Stats.Poise, 1.2)
		T.near(vane.Stats.MaxHealth * vane.Stats.CritFraction, 180, 1e-6, "a critical strike still takes 180")
		local expected = {
			{ Id = "Duel", Floor = 0.6, Speed = 1, Idle = 1.15, Damage = 0.9, PostureRegen = 1, Poise = 1.0,
				Attacks = { "Overhead", "Sweep", "Combo", "Grab" }, Exit = "SwordBreak" },
			{ Id = "Comeback", Floor = 0.3, Speed = 0.9, Idle = 0.7, Damage = 1.15, PostureRegen = 0.9, Poise = 1.2,
				Attacks = { "Overhead", "Sweep", "Combo", "Grab", "Thrust", "IronHeel" }, Exit = "LastBell" },
			{ Id = "LastToll", Floor = 0, Speed = 0.85, Idle = 0.4, Damage = 1.2, PostureRegen = 0.8, Poise = 1.6,
				Attacks = { "PikeThrust", "PikeTriple", "PikeReap", "PikeVault", "PikeSkewer" }, Exit = "Finisher", Weapon = "Pike" },
		}
		for index, want in expected do
			local phase = vane.Phases[index]
			T.eq(phase.Id, want.Id)
			for _, key in { "Floor", "Speed", "Idle", "Damage", "PostureRegen", "Poise" } do
				T.near(phase[key], want[key], 1e-9, want.Id .. "." .. key)
			end
			T.eq(#phase.Attacks, #want.Attacks, want.Id .. " attack count")
			for _, id in want.Attacks do
				T.ok(table.find(phase.Attacks, id), want.Id .. " is missing " .. id)
			end
			T.eq(phase.Exit, want.Exit)
			T.eq(phase.Weapon, want.Weapon)
		end
		T.eq(vane.Phases[3].FloorHealth, 1, "the finisher at 1 hp")
		local last = vane.Phases[3]
		T.eq(last.Unbreakable, true)
		T.near(last.Maim, 0.5)
		T.eq(last.Tolls, Config.Toll.Needed)
		T.eq(last.GuardAfter, nil, "no boss guard in an unbreakable phase")
		T.ok(not table.find(last.Attacks, "IronHeel") and not table.find(last.Attacks, "TollChain"))
		T.eq(vane.Phases[1].Unbreakable, nil)
		T.eq(vane.Phases[2].Maim, nil)
		T.eq(vane.Weapon, "Great")
		T.eq(Catalog.ById.Grell.Stats.Poise, 0.9)
		T.eq(vane.Exit.LastBell.Callout, "THE LAST TOLL")
		T.eq(vane.Exit.Finisher.Brawl, "VaneFinisher")
		T.eq(vane.Exit.Finisher.BreakHeal, nil, "the finisher cannot fail")
	end)

	T.test("phases: validate checks the v08 fields", function()
		local base = { Id = "P", Floor = 0, FloorHealth = 1, Attacks = { "A" }, Speed = 1, Idle = 1, Damage = 1, PostureRegen = 1, Exit = "X" }
		local function with(fields)
			local phase = table.clone(base)
			for k, v in fields do
				phase[k] = v
			end
			return BossPhases.validate({ phase })
		end
		T.empty(with({ Unbreakable = true, Maim = 0.5, Tolls = 3 }))
		T.ok(#with({ Maim = 0 }) >= 1, "Maim must be positive")
		T.ok(#with({ Maim = 1.5 }) >= 1, "Maim at most the whole bar")
		T.ok(#with({ Tolls = 0 }) >= 1, "at least one toll")
		T.ok(#with({ Tolls = 2.5 }) >= 1, "whole tolls only")
		T.ok(#with({ Tolls = 3, Exit = false }) >= 1, "the last punch needs an exit")
		T.ok(#with({ Unbreakable = true, GuardAfter = 3 }) >= 1, "no guard in an unbreakable phase")
	end)

	T.test("attacks: the heel and the pike match the contract", function()
		local function check(id, unblockable, shatter, hit, recovery, weights)
			local attack = Attacks.ById[id]
			T.ok(attack, id)
			T.eq(attack.Unblockable, unblockable, id .. " unblockable")
			T.eq(attack.Shatter == true, shatter, id .. " shatter")
			T.eq(#attack.Hits, 1, id)
			for key, value in hit do
				T.near(attack.Hits[1][key], value, 1e-9, id .. "." .. key)
			end
			T.near(attack.Recovery, recovery, 1e-9, id .. ".Recovery")
			T.near(attack.Weights.Close, weights[1], 1e-9, id .. " close")
			T.near(attack.Weights.Mid, weights[2], 1e-9, id .. " mid")
			T.near(attack.Weights.Far, weights[3], 1e-9, id .. " far")
		end
		check("IronHeel", true, true, { Windup = 0.85, Damage = 14, Range = 6.5, Arc = 75, Lunge = 6 }, 1.55, { 1.5, 0.9, 0 })
		check("PikeThrust", false, false,
			{ Windup = 0.58, Damage = 30, BlockPosture = 34, DeflectPosture = 60, Range = 18, Arc = 28, Lunge = 9 }, 1.05, { 0.6, 1.6, 1.6 })
		check("PikeReap", true, false, { Windup = 1.05, Damage = 38, Range = 15, Arc = 210, Lunge = 4 }, 1.5, { 1.6, 1.6, 0.4 })
		check("PikeVault", true, false, { Windup = 1.1, Damage = 42, Range = 11.5, Arc = 50, Lunge = 22 }, 1.6, { 0, 0.9, 2.6 })
		check("PikeSkewer", true, false, { Windup = 0.9, Damage = 40, Range = 18, Arc = 24, Lunge = 14 }, 1.5, { 0.8, 1.6, 1.8 })
	end)

	T.test("attacks: the triple thrust drives a guard back and nearly breaks it", function()
		local triple = Attacks.ById.PikeTriple
		T.eq(triple.Unblockable, false)
		T.eq(#triple.Hits, 3)
		local windups, damages, deflects, lunges = { 0.62, 0.40, 0.44 }, { 22, 22, 26 }, { 30, 30, 45 }, { 6, 4, 5 }
		local block = 0
		for i, hit in triple.Hits do
			T.near(hit.Windup, windups[i], 1e-9)
			T.near(hit.Damage, damages[i], 1e-9)
			T.near(hit.DeflectPosture, deflects[i], 1e-9)
			T.near(hit.Lunge, lunges[i], 1e-9)
			T.near(hit.BlockPosture, 32, 1e-9)
			T.near(hit.Range, 18, 1e-9)
			T.near(hit.Arc, 30, 1e-9)
			T.near(hit.GuardPush, 7, 1e-9)
			block += hit.BlockPosture
		end
		T.near(triple.Recovery, 1.25, 1e-9)
		T.near(triple.Weights.Close, 1.6, 1e-9)
		T.near(triple.Weights.Mid, 2.0, 1e-9)
		T.near(triple.Weights.Far, 1.0, 1e-9)
		T.eq(block, 96)
		T.ok(block < Config.Player.MaxPosture and block + 5 >= Config.Player.MaxPosture, "almost a guard break from a clean bar")
	end)

	T.test("attacks: v08 reach matches what is seen", function()
		T.eq(Config.Hit.BodyRadius, 1.0)
		local expected = {
			Overhead = { 10.5 }, Sweep = { 10.5 }, Combo = { 10.5, 10.5 }, Grab = { 6 }, Thrust = { 14 }, IronHeel = { 6.5 },
			TollChain = { 10.5, 10.5, 10.5 }, PikeThrust = { 18 }, PikeReap = { 15 }, PikeVault = { 11.5 },
			GuardChop = { 8.2 }, Backhand = { 7.8 }, OneTwo = { 8, 8.8 }, Shove = { 5 }, Uproot = { 5.5 },
		}
		for id, ranges in expected do
			local attack = Attacks.ById[id]
			T.eq(#attack.Hits, #ranges, id)
			for i, range in ranges do
				T.near(attack.Hits[i].Range, range, 1e-9, id .. " hit " .. i)
			end
		end
	end)

	T.test("attacks: a shatter attack can only be dodged", function()
		for id, attack in Attacks.ById do
			if attack.Shatter then
				T.ok(attack.Unblockable, id .. " shatters but can be guarded")
			end
			if attack.Push ~= nil then
				T.ok(attack.Push > 0 and attack.Push < 30, id .. " push")
			end
		end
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
			"Vane_Atk_PikeTriple",
			"Vane_Atk_PikeSkewer",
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
