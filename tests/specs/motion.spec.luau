--!nocheck
return function(T,load)
	local M = load("Combat/BrawlMotion")
	local bosses = load("Bosses/Catalog")
	T.test("disarm from touching, duel and spawn distances is continuous",function()
		for _,gap in {0,.5,3,7,12,36} do
			local last = M.cutGap(gap,0)
			T.near(last,gap)
			for frame=1,270 do
				local nextGap = M.cutGap(gap,frame/270)
				T.ok(math.abs(nextGap-last)<.4)
				last = nextGap
			end
			T.near(M.cutGap(gap,M.cutAt),3.9)
			T.near(last,7.5)
		end
	end)
	T.test("wall transfers travel or shortens the move",function()
		for _,rooms in {{0,15},{15,0},{4,3},{0,0},{20,20}} do
			for _,gap in {0,3,8,14,36} do
				local p,b = M.split(gap,.64,rooms[1],rooms[2])
				T.ok(p>=0 and p<=rooms[1]+1e-6 and b>=0 and b<=rooms[2]+1e-6)
				T.near(p+b,math.min(gap,rooms[1]+rooms[2]))
			end
		end
	end)
	T.test("each contact fits its original outro, including failed throws",function()
		for _,boss in bosses.ById do
			for _,script in boss.Brawls do
				for _,stage in script.Stages do
					for _,outcome in {stage.Success,stage.Perfect,stage.Fail} do
						local pose = outcome.Puppet
						local delay = M.contact(outcome.Anim,pose and pose.Time)
						T.ok(delay >= 0 and delay <= stage.Outro,stage.Id)
						if outcome.Kill or (pose and outcome.PlayerDamage) then
							T.ok(delay>0)
							T.near(delay,pose.Time)
						end
					end
				end
			end
		end
	end)
	T.test("overhead and fall terminate at authored heights without a release jump",function()
		local stages = bosses.ById.Grell.Brawls.GrellRage.Stages
		T.eq(stages.Lift.Success.Puppet.Height,stages.Slam.Puppet.Height)
		T.ok(stages.Slam.Perfect.Puppet.Floored)
		local vane = bosses.ById.Vane.Brawls
		local thrown = vane.VaneSwordBreak.Stages.Thrown
		T.near(thrown.Puppet.Time,thrown.Intro)
		T.eq(thrown.Success.Impact,"Landing")
		-- v08: the finisher kneels him, then lays him down; it cannot fail.
		local stages = vane.VaneFinisher.Stages
		T.eq(stages.Drag.Success.Anim,"Kneels")
		T.ok(stages.Drag.Success.Puppet.Time<stages.Drag.Outro)
		T.ok(stages.Strike.Success.Puppet.Floored)
		T.ok(stages.Strike.Success.Puppet.Time<stages.Strike.Outro)
	end)
end
