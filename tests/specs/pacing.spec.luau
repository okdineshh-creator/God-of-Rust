--!nocheck
return function(T, load)
	local Phases = load("Combat/BossPhases")
	local bosses = load("Bosses/Catalog").ById
	local attacks = load("EnemyAttacks").ById
	local config = load("Config")
	local Tactics = load("Bosses/Tactics")

	local function attackList(phase)
		local list = {}
		for _, id in phase.Attacks do table.insert(list, attacks[id]) end
		return list
	end

	T.test("pacing: three perfect counter heavies cannot skip a phase", function()
		for _, def in bosses do
			local stats = def.Stats
			local phases = Phases.new(stats.MaxHealth, def.Phases)
			for index, phase in def.Phases do
				if #phase.Attacks == 0 then continue end
				phases:Reset(index)
				local health = phases:CeilingHealth()
				local heavy = if index == 1 then config.PlayerAttacks.Heavy else config.BrokenSword.Heavy
				local rage = if index == 1 then 1 else config.Rage.DamageMult
				for _ = 1, 3 do
					local gated
					health, gated = phases:Damage(health, heavy.Damage * stats.CounterDamageMultiplier * rage)
					T.ok(not gated, def.Id .. " " .. phase.Id)
				end
			end
		end
	end)

	T.test("pacing: expanding health pools does not amplify critical damage", function()
		for id, expected in { Grell = 105, Vane = 180 } do
			local stats = bosses[id].Stats
			T.near(stats.MaxHealth * stats.CritFraction, expected)
		end
	end)

	T.test("pacing: Grell spends half his health in the duel before disarming Crone", function()
		local grell = bosses.Grell
		local phases = Phases.new(grell.Stats.MaxHealth, grell.Phases)
		local health, count = phases:CeilingHealth(), 0
		while not phases:IsGated() and count < 100 do
			health = phases:Damage(health,config.PlayerAttacks.Heavy.Damage)
			count += 1
		end
		T.ok(count >= 10 and count <= 14)
		T.eq(health, grell.Stats.MaxHealth / 2)
		T.eq(grell.Exit[phases:Current().Exit].SetWeapon, "None")
		T.eq(grell.Enter[phases:Advance().Id].Brawl, "GrellRage")
	end)

	T.test("pacing: Vane has three distinct fights, checkpoints and one finisher", function()
		local vane = bosses.Vane
		local phases = Phases.new(vane.Stats.MaxHealth,vane.Phases)
		local weapon, rage = "Rusty", false
		local expected = { "Duel", "Comeback", "LastToll" }
		local floors = { 1296, 648, 1 } -- 60% and 30% of 2160, then the finisher's sliver
		for index, id in expected do
			T.eq(phases:Current().Id, id)
			local ceiling = phases:CeilingHealth()
			local health, gated = phases:Damage(ceiling,99999)
			T.eq(gated,true)
			T.near(health,floors[index],1e-6)
			local event = vane.Exit[phases:Current().Exit]
			weapon = event.SetWeapon or weapon
			if event.Rage ~= nil then rage = event.Rage end
			T.eq(weapon,"Broken")
			T.ok(rage)
			if index < 3 then
				T.ok(event.Brawl ~= "VaneFinisher")
				local nextPhase = phases:Advance()
				T.ok(nextPhase.Idle < vane.Phases[index].Idle)
				T.ok(nextPhase.Speed < vane.Phases[index].Speed)
				phases:Reset(index+1)
				T.near(phases:CeilingHealth(), health, 1e-6, "a retry restarts at the floor just passed")
			else
				T.eq(event.Brawl, "VaneFinisher")
				phases:Release()
				local recovered = health + vane.Stats.MaxHealth * event.BreakHeal
				T.ok(recovered < ceiling)
				T.eq(select(2,phases:Damage(recovered,99999)),true)
			end
		end
	end)

	T.test("pacing: each Vane phase has a new challenge distinct from the previous one", function()
		local a,b,c = table.unpack(bosses.Vane.Phases)
		for _, id in { "Thrust","IronHeel" } do
			T.ok(not table.find(a.Attacks,id))
			T.ok(table.find(b.Attacks,id))
		end
		for _, id in { "TollChain","PikeThrust","PikeReap","PikeVault" } do
			T.ok(not table.find(b.Attacks,id))
			T.ok(table.find(c.Attacks,id))
		end
		T.eq(c.Weapon, "Pike")
		T.ok(not table.find(c.Attacks,"Uproot"), "the pike's reap replaces the uproot")
	end)

	T.test("pacing: critical strikes and retries still hold with the new floors", function()
		local vane = bosses.Vane
		local stats = vane.Stats
		local crit = stats.MaxHealth * stats.CritFraction
		local phases = Phases.new(stats.MaxHealth, vane.Phases)
		for index in vane.Phases do
			phases:Reset(index)
			local ceiling = phases:CeilingHealth()
			local floor = phases:FloorHealth()
			-- Every phase takes several critical strikes, and none can skip its floor.
			T.ok((ceiling - floor) / crit >= 3, vane.Phases[index].Id .. " is over in too few criticals")
			local health, gated = ceiling, false
			local count = 0
			while not gated and count < 50 do
				health, gated = phases:Damage(health, crit)
				count += 1
			end
			T.ok(gated)
			T.near(health, floor, 1e-6)
		end
		-- A failed finisher heals 12% but never past the LastToll ceiling.
		phases:Reset(3)
		T.ok(1 + stats.MaxHealth * vane.Exit.Finisher.BreakHeal < phases:CeilingHealth())
	end)

	-- Base weight of an attack at a distance (zero = never chosen there by design,
	-- like the pike vault up close).
	local function baseWeight(attack, stats, dist)
		local odds = attack.Weights
		if dist <= stats.CloseRange then return odds.Close end
		if dist <= stats.MidRange then return odds.Mid end
		return if odds.Far > 0 then odds.Far else odds.Mid * .6
	end

	T.test("pacing: no unintended consecutive repeats and all attacks remain reachable", function()
		for _, def in bosses do
			for _, phase in def.Phases do
				local list = attackList(phase)
				for _, dist in { 5, 12, 30 } do
					for _, last in phase.Attacks do
						local seen = {}
						for i=0,100 do
							local a = Tactics.choose(list,def.Stats,phase.Id,last,"",dist,0,0,1,i/100)
							T.ok(a and a.Id ~= last)
							seen[a.Id] = true
						end
						for _, id in phase.Attacks do
							if id ~= last and baseWeight(attacks[id], def.Stats, dist) > 0 then
								T.ok(seen[id],phase.Id .. " " .. id .. " at " .. dist)
							end
						end
					end
				end
			end
		end
	end)

	local function count(list, stats, phase, id, dist, context)
		local n = 0
		for i=1,400 do
			local a = Tactics.choose(list,stats,phase,"","",dist,0,0,.9,i/400,context)
			if a.Id == id then n += 1 end
		end
		return n
	end

	T.test("tactics: a guard that stays up draws the iron heel", function()
		local vane = bosses.Vane
		for _, index in { 2, 3 } do
			local phase = vane.Phases[index]
			local list = attackList(phase)
			local open = count(list,vane.Stats,phase.Id,"IronHeel",6,{ guard = 0, healing = false })
			local shut = count(list,vane.Stats,phase.Id,"IronHeel",6,{ guard = 1, healing = false })
			T.ok(open > 0, phase.Id)
			T.ok(shut > open * 1.5, phase.Id .. " " .. open .. " -> " .. shut)
			T.eq(count(list,vane.Stats,phase.Id,"IronHeel",6,nil), open, "no context reads as no guard")
		end
		-- Never while the player's posture is broken or only just back.
		for _, index in { 2, 3 } do
			local phase = vane.Phases[index]
			T.eq(count(attackList(phase),vane.Stats,phase.Id,"IronHeel",6,{ guard = 1, healing = false, respite = true }), 0, phase.Id)
		end
		-- The heel is a close move: far less likely from across the field.
		local list = attackList(vane.Phases[2])
		local far = 0
		for i=1,200 do
			local a = Tactics.choose(list,vane.Stats,"Comeback","","",40,0,0,.9,i/200,{ guard = 1, healing = false })
			if a.Id == "IronHeel" then far += 1 end
		end
		T.ok(far < count(list,vane.Stats,"Comeback","IronHeel",6,{ guard = 1, healing = false }))
	end)

	T.test("tactics: a drinking player draws the thrust, and the idle is cut", function()
		local vane = bosses.Vane
		local drinking = { guard = 0, healing = true }
		local idle = { guard = 0, healing = false }
		for id, phase in { Thrust = vane.Phases[2], PikeThrust = vane.Phases[3] } do
			local list = attackList(phase)
			local calm = count(list,vane.Stats,phase.Id,id,12,idle)
			local punish = count(list,vane.Stats,phase.Id,id,12,drinking)
			T.ok(punish > calm * 1.4, phase.Id .. " " .. calm .. " -> " .. punish)
			T.eq(Tactics.idleCap(phase.Id,drinking), Tactics.HealIdle)
			T.eq(Tactics.idleCap(phase.Id,idle), nil)
		end
		T.near(Tactics.HealIdle, 0.15)
		-- The first phase lets the player drink.
		T.eq(Tactics.idleCap("Duel",drinking), nil)
		local duel = attackList(vane.Phases[1])
		T.eq(count(duel,vane.Stats,"Duel","Sweep",12,drinking), count(duel,vane.Stats,"Duel","Sweep",12,idle))
	end)

	T.test("pacing: lateral movement and accumulated pressure change the move mix", function()
		local vane = bosses.Vane
		local list = attackList(vane.Phases[1])
		local function sweeps(strafe, pressure)
			local count=0
			for i=1,200 do
				local a = Tactics.choose(list,vane.Stats,"Duel","","",6,strafe,pressure,.9,i/200)
				if a.Id=="Sweep" then count+=1 end
			end
			return count
		end
		local base = sweeps(0,0)
		T.ok(sweeps(7,0)>base)
		T.eq(sweeps(-7,0),sweeps(7,0))
		T.ok(sweeps(0,.75)>base)
	end)
end
