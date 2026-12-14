--!nocheck
return function(T,load)
	local road=load("Road")
	T.test("crossing only opens after sitting and speaking to Orren", function()
		local stage="Camp"
		for _,s in {"Rest","Find","Toll","Ask","Key","Gate","Vane"} do
			local p=road.beats[stage].point
			stage=road.advance(stage,stage,p.x,p.z,5)
			T.eq(stage,s)
		end
	end)
	T.test("distant, skipped and duplicate actions cannot advance the road", function()
		T.eq(road.advance("Camp","Camp",road.spawn.x,road.spawn.z,30),nil)
		T.eq(road.advance("Camp","Gate",road.shrine.x,road.shrine.z,30),nil)
		T.eq(road.advance("Rest","Camp",road.camp.x,road.camp.z,30),nil)
		T.eq(road.advance("Rest","Rest",road.camp.x,road.camp.z,.1),nil)
		T.eq(road.advance("Find","Find",road.camp.x,road.camp.z,30),nil)
		T.eq(road.advance("Gate","Gate",0/0,0,100),nil)
	end)
	T.test("returning the little key completes the chapter only after Orren speaks",function()
		local stage="Return"
		for _,s in {"HandOver","Home","Close","End"} do
			local p=road.boatman
			T.eq(road.advance(stage,"End",p.x,p.z,30),nil)
			stage=road.advance(stage,stage,p.x,p.z,30)
			T.eq(stage,s)
		end
		T.eq(road.advance("End","End",0,0,30),nil)
	end)
	T.test("rest and conversation never advance on a timer",function()
		for _,s in {"Rest","Toll","Ask","Key","Gate"} do
			local p=road.beats[s].point
			T.eq(road.advance(s,nil,p.x,p.z,1e8),nil)
		end
	end)
end
