--!nocheck
return function(T, load)
	local Brawl = load("Combat/Brawl")
	local Catalog = load("Bosses/Catalog")

	local function types(events)
		local out = {}
		for _, e in events do
			table.insert(out, e.type)
		end
		return table.concat(out, ",")
	end

	-- A bot that plays a brawl. `skill` decides what it does on each prompt:
	-- "perfect" presses on the moment and mashes fast, "good" presses a
	-- little early, "idle" never presses.
	local function play(script, skill, maxSeconds)
		local session = Brawl.new(script)
		local log = { stages = {}, results = {}, bossDamage = 0, playerDamage = 0, killed = false, result = nil }
		local dt = 1 / 60
		local mashDue = 0
		local function handle(events)
			for _, e in events do
				if e.type == "Stage" then
					table.insert(log.stages, e.stage.Id)
				elseif e.type == "Result" then
					table.insert(log.results, e.stage.Id .. ":" .. e.verdict)
					log.bossDamage += e.outcome.BossDamage or 0
					log.playerDamage += e.playerDamage
					if e.outcome.Kill then
						log.killed = true
					end
				elseif e.type == "End" then
					log.result = e.result
				end
			end
		end
		handle(Brawl.start(session))
		local t = 0
		while not Brawl.isDone(session) and t < (maxSeconds or 120) do
			local stage = session.stage
			if session.phase == "Prompt" and stage and skill ~= "idle" then
				if stage.Kind == "Mash" then
					mashDue += (if skill == "slow" then 2 else 9) * dt
					while mashDue >= 1 and session.phase == "Prompt" do
						mashDue -= 1
						handle(Brawl.press(session, stage.Action))
					end
				elseif stage.Kind == "Timed" then
					local at = stage.Timed.At - (if skill == "good" then stage.Timed.Early * 0.8 else 0)
					if session.t >= at then
						handle(Brawl.press(session, stage.Action))
					end
				end
			end
			handle(Brawl.step(session, dt))
			t += dt
		end
		log.time = t
		return log, session
	end

	local tiny = {
		Id = "Tiny",
		Start = "A",
		Stages = {
			A = { Id = "A", Kind = "Auto", Label = "", Intro = 0.5, Outro = 0.25, Success = { Next = "B", BossDamage = 5 } },
			B = {
				Id = "B",
				Kind = "Timed",
				Action = "Attack",
				Label = "HIT",
				Intro = 0.1,
				Outro = 0.1,
				Timed = { At = 0.5, Early = 0.2, Late = 0.1, Perfect = 0.05 },
				Success = { End = "Win", BossDamage = 10 },
				Perfect = { End = "Win", BossDamage = 20, Kill = true },
				Fail = { Next = "B", PlayerDamage = 7 },
				MaxFails = 2,
				FailOut = { End = "Break", PlayerDamage = 9 },
			},
		},
	}

	T.test("brawl: the tiny script validates", function()
		T.empty(Brawl.validate(tiny))
	end)

	T.test("brawl: validate catches broken scripts", function()
		local broken = {
			Id = "Broken",
			Start = "Nope",
			Stages = {
				A = { Id = "A", Kind = "Mash", Label = "", Intro = 0, Outro = 0, Success = { Next = "Missing" } },
			},
		}
		local problems = Brawl.validate(broken)
		T.ok(#problems >= 5, "expected several problems, got " .. #problems)
	end)

	T.test("brawl: events arrive in order Stage, Prompt, Result, End", function()
		local session = Brawl.new(tiny)
		T.eq(types(Brawl.start(session)), "Stage")
		T.eq(types(Brawl.step(session, 0.4)), "")
		-- Auto stage: intro ends, resolves at once, no Prompt event
		T.eq(types(Brawl.step(session, 0.2)), "Result")
		T.eq(types(Brawl.step(session, 0.2)), "Stage")
		T.eq(session.stage.Id, "B")
		T.eq(types(Brawl.step(session, 0.1)), "Prompt")
		T.eq(types(Brawl.step(session, 0.45)), "")
		T.near(session.t, 0.5, 1e-6)
		local events = Brawl.press(session, "Attack")
		T.eq(types(events), "Result")
		T.eq(events[1].verdict, "Perfect")
		T.eq(types(Brawl.step(session, 0.2)), "End")
		T.eq(session.result, "Win")
		T.ok(Brawl.isDone(session))
	end)

	T.test("brawl: one big step crosses several phases without losing time", function()
		local session = Brawl.new(tiny)
		Brawl.start(session)
		-- intro 0.5 + outro 0.25 + intro 0.1 = 0.85; 0.95 leaves 0.1 in the prompt
		local events = Brawl.step(session, 0.95)
		T.eq(types(events), "Result,Stage,Prompt")
		T.near(session.t, 0.1, 1e-6)
	end)

	T.test("brawl: the wrong button and presses outside a prompt are ignored", function()
		local session = Brawl.new(tiny)
		Brawl.start(session)
		T.eq(#Brawl.press(session, "Attack"), 0)
		Brawl.step(session, 0.9)
		T.eq(#Brawl.press(session, "Guard"), 0)
		T.eq(session.phase, "Prompt")
	end)

	T.test("brawl: an early press spends the attempt", function()
		local session = Brawl.new(tiny)
		Brawl.start(session)
		Brawl.step(session, 0.9)
		local events = Brawl.press(session, "Attack")
		T.eq(events[1].verdict, "Fail")
		T.eq(events[1].playerDamage, 7)
	end)

	T.test("brawl: latency compensation judges the press where it happened", function()
		local session = Brawl.new(tiny, 0.1)
		Brawl.start(session)
		Brawl.step(session, 0.85 + 0.68) -- 0.68 s into the prompt: past the late window, inside the grace
		T.eq(session.phase, "Prompt")
		local events = Brawl.press(session, "Attack", 0.1) -- pressed 0.1 s ago
		T.eq(events[1].verdict, "Success")
	end)

	T.test("brawl: a late press with no compensation is a miss, and grace runs out", function()
		local session = Brawl.new(tiny, 0.1)
		Brawl.start(session)
		Brawl.step(session, 0.85 + 0.68)
		T.eq(Brawl.press(session, "Attack")[1].verdict, "Fail")
		local other = Brawl.new(tiny, 0.1)
		Brawl.start(other)
		local events = Brawl.step(other, 0.85 + 0.71)
		T.eq(events[#events].verdict, "Fail")
	end)

	T.test("brawl: no press times out as a fail, MaxFails switches to FailOut", function()
		local log = play(tiny, "idle")
		T.eq(table.concat(log.results, " "), "A:Success B:Fail B:Fail")
		T.eq(log.result, "Break")
		T.eq(log.playerDamage, 7 + 9)
	end)

	T.test("brawl: abort ends it once", function()
		local session = Brawl.new(tiny)
		Brawl.start(session)
		T.eq(types(Brawl.abort(session, "Lose")), "End")
		T.eq(types(Brawl.abort(session, "Lose")), "")
		T.eq(#Brawl.step(session, 1), 0)
	end)

	-- The real scripts ---------------------------------------------------------

	T.test("brawl: every boss script validates", function()
		for _, def in Catalog.ById do
			for id, script in def.Brawls do
				T.eq(script.Id, id)
				T.empty(Brawl.validate(script), id)
			end
		end
	end)

	T.test("grell rage: a perfect run ends in the slam", function()
		local log = play(Catalog.ById.Grell.Brawls.GrellRage, "perfect")
		T.eq(log.result, "Win")
		T.ok(log.killed, "the slam kills")
		T.eq(log.playerDamage, 0)
		T.eq(table.concat(log.stages, ">"), "Charge>Clinch>Pummel1>Pummel2>Pummel3>Counter>Lift>Slam")
		T.ok(log.time < 25, "a clean run should be brisk, took " .. log.time)
	end)

	T.test("grell rage: a good (not perfect) run still wins", function()
		local log = play(Catalog.ById.Grell.Brawls.GrellRage, "good")
		T.eq(log.result, "Win")
		T.ok(log.killed)
	end)

	T.test("grell rage: doing nothing never wins and keeps hurting", function()
		local log = play(Catalog.ById.Grell.Brawls.GrellRage, "idle", 60)
		T.eq(log.result, nil)
		T.ok(not log.killed)
		T.ok(log.playerDamage >= 100, "an idle player should be dead within a minute, took " .. log.playerDamage)
	end)

	T.test("grell rage: boss damage before the slam never exceeds the phase's health", function()
		local def = Catalog.ById.Grell
		local log = play(def.Brawls.GrellRage, "perfect")
		T.ok(log.bossDamage < def.Stats.MaxHealth * def.Phases[1].Floor, "damage " .. log.bossDamage)
	end)

	T.test("vane sword break: the blade breaks however well the player fights", function()
		for _, skill in { "perfect", "good", "slow", "idle" } do
			local log = play(Catalog.ById.Vane.Brawls.VaneSwordBreak, skill)
			T.eq(log.result, "Win", skill)
			T.eq(table.concat(log.stages, ">"), "Bind>Struggle>Thrown", skill)
			T.ok(not log.killed)
		end
	end)

	T.test("vane sword break: fighting the bind hurts less", function()
		local script = Catalog.ById.Vane.Brawls.VaneSwordBreak
		local fought = play(script, "perfect")
		local idle = play(script, "idle")
		T.ok(fought.playerDamage < idle.playerDamage - 15, ("fought %.1f idle %.1f"):format(fought.playerDamage, idle.playerDamage))
		T.ok(idle.playerDamage < 100, "the scripted break must not kill from full health")
		T.ok(fought.playerDamage > 0, "the break always costs something")
	end)

	T.test("vane finisher: Auto beats only, it cannot fail and ends with RUST ALWAYS WINS", function()
		local script = Catalog.ById.Vane.Brawls.VaneFinisher
		T.empty(Brawl.validate(script))
		local popup = nil
		for _, stage in script.Stages do
			T.eq(stage.Kind, "Auto", stage.Id)
			T.eq(stage.Fail, nil, stage.Id)
			if stage.Success.Kill then
				popup = stage.Success.Popup
			end
		end
		T.eq(popup, "RUST ALWAYS WINS")
		for _, skill in { "perfect", "idle" } do
			local run = play(script, skill)
			T.eq(run.result, "Win", skill)
			T.ok(run.killed, skill)
			T.eq(run.playerDamage, 0, skill)
		end
	end)
end
