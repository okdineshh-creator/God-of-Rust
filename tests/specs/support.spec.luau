--!nocheck
return function(T, load)
	local settings = load("SupportConfig")
	T.test("support: require distinct positive whole pass IDs", function()
		for _, ids in {{0,0},{1,1},{1,0},{0,2},{-1,2},{3,2.5}} do
			T.eq(settings.configured(ids[1],ids[2]),false)
		end
		T.eq(settings.configured(1,2),true)
	end)
	T.test("support: both passes include the whole palette, no arbitrary assets", function()
		for _,name in settings.Skins do
			T.eq(settings.canEquip("Pro",name),true)
			T.eq(settings.canEquip("Ultra",name),true)
			T.eq(settings.canEquip("Free",name),false)
		end
		T.eq(settings.canEquip("Pro","Other"),false)
		T.eq(settings.canEquip("Admin","Winter"),false)
	end)
	T.test("support: only Ultra can choose a wish in the correct chapter", function()
		for chapter, options in settings.Ballot do
			for _, option in options do
				T.eq(settings.canVote("Free",chapter,option),false)
				T.eq(settings.canVote("Pro",chapter,option),false)
				T.eq(settings.canVote("Ultra",chapter,option),true)
				T.eq(settings.canVote("Ultra",if chapter=="II" then "III" else "II",option),false)
			end
		end
		T.eq(settings.canVote("Ultra","IV","Other"),false)
		T.eq(settings.canVote("Ultra","II","arbitrary contact"),false)
	end)
end
