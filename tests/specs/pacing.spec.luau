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
		local floors = { 900, 450, 1 }
		for index, id in expected do
			T.eq(phases:Current().Id, id)
			local ceiling = phases:CeilingHealth()
			local health, gated = phases:Damage(ceiling,99999)
			T.eq(gated,true)
			T.eq(health,floors[index])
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
				T.eq(phases:CeilingHealth(), health)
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
		T.ok(not table.find(a.Attacks,"Thrust"))
		T.ok(table.find(b.Attacks,"Thrust"))
		for _, id in { "TollChain","Uproot" } do
			T.ok(not table.find(b.Attacks,id))
			T.ok(table.find(c.Attacks,id))
		end
	end)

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
							if id ~= last then T.ok(seen[id],phase.Id .. " " .. id) end
						end
					end
				end
			end
		end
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
