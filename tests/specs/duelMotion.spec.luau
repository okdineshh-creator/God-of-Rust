--!nocheck
return function(T,load)
	local m=load("Combat/DuelMotion")
	T.test("stance keeps the upper and lower leg lengths fixed even on overreach",function()
		for _,unit in {1,1.26,1.56} do
			for i=0,500 do
				local a,b=unit*1.53,unit*1.49
				local span,x,h=m.reach(a,b,i/80)
				T.near(x*x+h*h,a*a)
				T.near((span-x)^2+h*h,b*b)
				T.ok(h>0 and span<a+b)
			end
		end
	end)
	T.test("foot contacts start and end flat with a single raised step",function()
		local prev=0
		for i=0,100 do
			local t,h=m.stride(i/100)
			T.ok(t>=prev and t<=1 and h>=0 and h<=1)
			if i==0 or i==100 then T.near(h,0) end
			prev=t
		end
		T.near(prev,1)
	end)
	T.test("a change of acceleration preserves travel at three update rates",function()
		for _,fps in {30,60,120} do
			local sum=0
			for i=1,fps/5 do sum+=m.lunge(i*5/fps)*5/fps end
			T.near(sum,1)
		end
	end)
	T.test("all boss phases resolve a distinct animation contact for each hit",function()
		local attacks=load("EnemyAttacks")
		for id,spec in attacks.ById do
			local last=""
			for i in spec.Hits do
				local clip,index=m.clip(id,i)
				local data=load("AnimData/Vane_Atk_"..clip)
				local count=0
				for _,event in data.events do if event[2]=="hit" then count+=1 end end
				T.ok(index<=count and clip..index~=last,id)
				last=clip..index
			end
		end
	end)
	T.test("flinches peak once and blend out",function()
		T.near(m.flinch(0),0)
		T.near(m.flinch(.065),1)
		T.near(m.flinch(.42),0)
	end)
end
