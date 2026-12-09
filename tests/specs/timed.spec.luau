--!nocheck
return function(T, load)
	local TimedPress = load("Combat/TimedPress")
	local spec = { At = 1.0, Early = 0.3, Late = 0.2, Perfect = 0.08 }

	T.test("timed: on the moment is Perfect", function()
		T.eq(TimedPress.judge(spec, 1.0), "Perfect")
		T.eq(TimedPress.judge(spec, 0.93), "Perfect")
		T.eq(TimedPress.judge(spec, 1.07), "Perfect")
	end)

	T.test("timed: inside the window is Good", function()
		T.eq(TimedPress.judge(spec, 0.75), "Good")
		T.eq(TimedPress.judge(spec, 1.19), "Good")
	end)

	T.test("timed: too early or too late is a Miss", function()
		T.eq(TimedPress.judge(spec, 0.2), "Miss")
		T.eq(TimedPress.judge(spec, 0.69), "Miss")
		T.eq(TimedPress.judge(spec, 1.21), "Miss")
	end)

	T.test("timed: tolerance widens every window", function()
		T.eq(TimedPress.judge(spec, 1.24, 0.06), "Good")
		T.eq(TimedPress.judge(spec, 0.88, 0.06), "Perfect")
	end)

	T.test("timed: deadline is the end of the late window", function()
		T.near(TimedPress.deadline(spec), 1.2)
	end)
end
