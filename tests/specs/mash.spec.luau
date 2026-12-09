--!nocheck
return function(T, load)
	local MashMeter = load("Combat/MashMeter")

	local function spec(overrides)
		local s = { Target = 100, Gain = 10, Decay = 10, MaxRate = 10, Duration = 5 }
		for k, v in overrides or {} do
			s[k] = v
		end
		return s
	end

	-- Mash at `rate` presses per second for `seconds`, stepping at 60 Hz.
	local function mash(state, rate, seconds)
		local dt = 1 / 60
		local due = 0
		local t = 0
		while t < seconds and state.result == "Running" do
			due += rate * dt
			while due >= 1 do
				due -= 1
				MashMeter.press(state)
			end
			MashMeter.step(state, dt)
			t += dt
		end
		return t
	end

	T.test("mash: a steady human rate fills the meter", function()
		local state = MashMeter.new(spec())
		mash(state, 7, 5)
		T.eq(state.result, "Success")
	end)

	T.test("mash: doing nothing fails at the time limit", function()
		local state = MashMeter.new(spec())
		local t = mash(state, 0, 10)
		T.eq(state.result, "Fail")
		T.near(t, 5, 0.05)
		T.near(state.elapsed, 5, 1e-6)
	end)

	T.test("mash: too slow never gets there", function()
		local state = MashMeter.new(spec())
		mash(state, 1, 10)
		T.eq(state.result, "Fail")
	end)

	T.test("mash: an auto-clicker gains nothing over the rate cap", function()
		local human = MashMeter.new(spec({ Decay = 0, Duration = 0, Target = 1e9 }))
		local bot = MashMeter.new(spec({ Decay = 0, Duration = 0, Target = 1e9 }))
		mash(human, 10, 2)
		mash(bot, 500, 2)
		T.ok(bot.rejected > 0, "bot presses should be rejected")
		-- the bot may bank the 3-press burst, nothing more
		T.ok(bot.accepted <= human.accepted + 4, ("bot %d vs human %d"):format(bot.accepted, human.accepted))
	end)

	T.test("mash: a burst of bunched presses is accepted", function()
		local state = MashMeter.new(spec())
		T.ok(MashMeter.press(state))
		T.ok(MashMeter.press(state))
		T.ok(MashMeter.press(state))
		T.ok(not MashMeter.press(state), "fourth press in the same instant is dropped")
		T.eq(state.accepted, 3)
	end)

	T.test("mash: the meter never goes below zero or above the target", function()
		local state = MashMeter.new(spec({ Decay = 1000 }))
		MashMeter.press(state)
		MashMeter.step(state, 0.5)
		T.eq(state.value, 0)
		local full = MashMeter.new(spec({ Start = 95 }))
		MashMeter.press(full)
		T.eq(full.value, 100)
		T.eq(full.result, "Success")
		T.eq(MashMeter.fraction(full), 1)
	end)

	T.test("mash: a capped meter cannot be won and ends at the time limit", function()
		local state = MashMeter.new(spec({ Cap = 90, Start = 55, Duration = 3 }))
		mash(state, 12, 10)
		T.eq(state.result, "Fail")
		T.ok(state.value <= 90)
	end)

	T.test("mash: score grades how hard the player fought", function()
		local lazy = MashMeter.new(spec({ Cap = 90, Start = 55, Duration = 3, DecayRamp = 10 }))
		local hard = MashMeter.new(spec({ Cap = 90, Start = 55, Duration = 3, DecayRamp = 10 }))
		mash(lazy, 0, 10)
		mash(hard, 10, 10)
		T.ok(MashMeter.score(hard) > MashMeter.score(lazy) + 0.2, ("hard %.2f lazy %.2f"):format(MashMeter.score(hard), MashMeter.score(lazy)))
		T.ok(MashMeter.score(hard) <= 1 and MashMeter.score(lazy) >= 0)
	end)

	T.test("mash: presses after the result do nothing", function()
		local state = MashMeter.new(spec({ Start = 95 }))
		MashMeter.press(state)
		T.ok(not MashMeter.press(state))
		T.eq(MashMeter.step(state, 1), "Success")
	end)

	T.test("mash: the decay ramp makes a long struggle harder", function()
		local flat = MashMeter.new(spec({ Duration = 0, Target = 1e9 }))
		local ramp = MashMeter.new(spec({ Duration = 0, Target = 1e9, DecayRamp = 5 }))
		mash(flat, 6, 3)
		mash(ramp, 6, 3)
		T.ok(ramp.value < flat.value)
	end)
end
