--!strict
-- Rage brawl sequencer. Pure logic (no Roblox APIs): the server runs it as
-- the authority, the unit tests run it directly.
--
-- A brawl is a script of stages. Each stage has a lead-in (Intro, the wind-up
-- animation), a prompt (Mash a button, or one Timed press, or nothing for an
-- Auto beat), and a follow-through (Outro, the impact). The stage's outcome
-- names the next stage or ends the brawl, and carries the damage, the impact
-- frame preset and the animation hook for that beat.
--
-- All times are real seconds. Slow motion is presentation: the TimeScale on a
-- stage tells the server and client how slow the world runs while the prompt
-- is open, it never changes how long the player has.

local MashMeter = require(script.Parent.MashMeter)
local TimedPress = require(script.Parent.TimedPress)

local Brawl = {}

export type Action = "Attack" | "Guard" | "Dodge"
export type EndResult = "Win" | "Lose" | "Break"
export type Verdict = "Success" | "Perfect" | "Fail"
export type Phase = "Idle" | "Intro" | "Prompt" | "Outro" | "Done"

-- Where the server's stand-in puppet puts the boss relative to the player
-- (used until real animations take over; see server/BrawlPuppet).
export type Puppet = {
	Gap: number?, -- studs between the two roots
	Height: number?, -- studs the boss is lifted off the ground (negative = sunk, kneeling)
	Floored: boolean?, -- the boss lies on the ground (overrides Height)
	HeightByMeter: number?, -- extra lift scaled by the mash meter (0..1)
	Pitch: number?, -- degrees the boss is tipped back (90 = flat on his back, negative = bowed forward)
	PitchByMeter: number?, -- extra pitch scaled by the mash meter (0..1)
	Time: number?, -- seconds to blend to this pose
}

export type Outcome = {
	Next: string?, -- next stage id ...
	End: EndResult?, -- ... or end the brawl
	BossDamage: number?, -- health removed from the boss
	Kill: boolean?, -- the boss dies (finisher)
	PlayerDamage: number?, -- health removed from the player
	MitigateByScore: number?, -- 0..1 share of PlayerDamage removed at a perfect mash score
	Impact: string?, -- ImpactFrames preset name
	Anim: string?, -- animation hook suffix, fired as <Script>_<Stage>_<Anim>
	Puppet: Puppet?,
	Popup: string?, -- HUD callout
	Weapon: ("Rusty" | "Broken" | "None")?, -- the player's weapon changes on this beat
}

export type Stage = {
	Id: string,
	Kind: "Auto" | "Mash" | "Timed",
	Action: Action?,
	Label: string, -- HUD prompt text
	Intro: number,
	Outro: number,
	TimeScale: number?, -- slow motion while the prompt is open
	Mash: MashMeter.Spec?,
	Timed: TimedPress.Spec?,
	Puppet: Puppet?,
	Success: Outcome,
	Perfect: Outcome?, -- Timed only; falls back to Success
	Fail: Outcome?, -- required unless Auto
	MaxFails: number?, -- after this many fails of this stage ...
	FailOut: Outcome?, -- ... this outcome replaces Fail
}

export type Script = {
	Id: string,
	Start: string,
	Stages: { [string]: Stage },
}

export type Event = {
	type: "Stage" | "Prompt" | "Result" | "End",
	stage: Stage?,
	verdict: Verdict?,
	outcome: Outcome?,
	score: number?, -- mash score 0..1 (1 for a Timed Perfect, 0.5 Good)
	playerDamage: number?, -- after mitigation
	result: EndResult?,
}

export type Session = {
	script: Script,
	stage: Stage?,
	phase: Phase,
	t: number, -- seconds in the current phase
	clock: number, -- seconds since start
	meter: MashMeter.State?,
	fails: { [string]: number },
	pending: Outcome?,
	result: EndResult?,
	grace: number, -- seconds a timed prompt stays open past its deadline for late packets
}

local MAX_TRANSITIONS_PER_STEP = 16

-- Check a script before it ever runs. Returns a list of problems (empty = ok).
function Brawl.validate(script: Script): { string }
	local problems: { string } = {}
	local function bad(text: string)
		table.insert(problems, script.Id .. ": " .. text)
	end
	if not script.Stages[script.Start] then
		bad("start stage '" .. script.Start .. "' does not exist")
	end
	local hasEnd = false
	for id, stage in script.Stages do
		if stage.Id ~= id then
			bad("stage key '" .. id .. "' does not match its Id '" .. stage.Id .. "'")
		end
		if stage.Intro < 0 or stage.Outro < 0 then
			bad(id .. ": Intro and Outro cannot be negative")
		end
		if stage.Kind == "Mash" then
			if not stage.Mash then
				bad(id .. ": Mash stage has no Mash spec")
			end
			if not stage.Action then
				bad(id .. ": Mash stage has no Action")
			end
		elseif stage.Kind == "Timed" then
			if not stage.Timed then
				bad(id .. ": Timed stage has no Timed spec")
			end
			if not stage.Action then
				bad(id .. ": Timed stage has no Action")
			end
		end
		if stage.Kind ~= "Auto" and not stage.Fail then
			bad(id .. ": needs a Fail outcome")
		end
		if stage.Mash and stage.Mash.Cap and stage.Mash.Cap < stage.Mash.Target and stage.Mash.Duration <= 0 then
			bad(id .. ": a capped meter with no time limit never ends")
		end
		if stage.MaxFails and not stage.FailOut then
			bad(id .. ": MaxFails without a FailOut outcome")
		end
		local outcomes: { Outcome? } = { stage.Success, stage.Perfect, stage.Fail, stage.FailOut }
		for i = 1, 4 do
			local outcome = outcomes[i]
			if outcome then
				if outcome.Next and outcome.End then
					bad(id .. ": an outcome has both Next and End")
				elseif not outcome.Next and not outcome.End then
					bad(id .. ": an outcome has neither Next nor End")
				elseif outcome.Next and not script.Stages[outcome.Next] then
					bad(id .. ": outcome points at missing stage '" .. outcome.Next .. "'")
				end
				if outcome.End then
					hasEnd = true
				end
				local mitigate = outcome.MitigateByScore
				if mitigate and (mitigate < 0 or mitigate > 1) then
					bad(id .. ": MitigateByScore must be 0..1")
				end
			end
		end
	end
	if not hasEnd then
		bad("no outcome ends the brawl")
	end
	return problems
end

-- `grace` keeps a timed prompt open a moment past its deadline, so a press
-- made in time but delivered late (see `ago` in Brawl.press) still counts.
function Brawl.new(script: Script, grace: number?): Session
	return {
		script = script,
		stage = nil,
		phase = "Idle",
		t = 0,
		clock = 0,
		meter = nil,
		fails = {},
		pending = nil,
		result = nil,
		grace = math.max(0, grace or 0),
	}
end

-- Fill of the current prompt, 0..1 (mash meter, or time toward the moment).
function Brawl.fraction(session: Session): number
	local stage = session.stage
	if not stage or session.phase ~= "Prompt" then
		return 0
	end
	if session.meter then
		return MashMeter.fraction(session.meter)
	end
	if stage.Timed then
		return math.clamp(session.t / stage.Timed.At, 0, 1)
	end
	return 0
end

local function enter(session: Session, id: string, events: { Event })
	local stage = session.script.Stages[id]
	assert(stage, "Brawl: missing stage " .. id)
	session.stage = stage
	session.phase = "Intro"
	session.t = 0
	session.meter = nil
	session.pending = nil
	table.insert(events, { type = "Stage", stage = stage })
end

local function finish(session: Session, result: EndResult, events: { Event })
	session.phase = "Done"
	session.result = result
	session.meter = nil
	table.insert(events, { type = "End", result = result })
end

local function resolve(session: Session, verdict: Verdict, timedScore: number?, events: { Event })
	local stage = session.stage :: Stage
	local outcome: Outcome
	if verdict == "Fail" then
		local count = (session.fails[stage.Id] or 0) + 1
		session.fails[stage.Id] = count
		local failOut = stage.FailOut
		if failOut and stage.MaxFails and count >= stage.MaxFails then
			outcome = failOut
		else
			outcome = stage.Fail or stage.Success
		end
	elseif verdict == "Perfect" then
		outcome = stage.Perfect or stage.Success
	else
		outcome = stage.Success
	end

	local score = timedScore or 0
	local meter = session.meter
	if meter then
		score = if verdict == "Fail" then MashMeter.score(meter) else 1
	end
	local damage = outcome.PlayerDamage or 0
	if outcome.MitigateByScore then
		damage *= 1 - outcome.MitigateByScore * score
	end

	session.phase = "Outro"
	session.t = 0
	session.pending = outcome
	table.insert(events, {
		type = "Result",
		stage = stage,
		verdict = verdict,
		outcome = outcome,
		score = score,
		playerDamage = damage,
	})
end

local function openPrompt(session: Session, events: { Event })
	local stage = session.stage :: Stage
	session.phase = "Prompt"
	session.t = 0
	if stage.Kind == "Auto" then
		resolve(session, "Success", nil, events)
		return
	end
	if stage.Kind == "Mash" and stage.Mash then
		session.meter = MashMeter.new(stage.Mash)
	end
	table.insert(events, { type = "Prompt", stage = stage })
end

function Brawl.start(session: Session): { Event }
	local events: { Event } = {}
	if session.phase == "Idle" then
		enter(session, session.script.Start, events)
	end
	return events
end

function Brawl.step(session: Session, dt: number): { Event }
	local events: { Event } = {}
	if session.phase == "Idle" or session.phase == "Done" or dt <= 0 then
		return events
	end
	session.clock += dt
	local remaining = dt
	for _ = 1, MAX_TRANSITIONS_PER_STEP do
		local stage = session.stage
		local phase: Phase = session.phase
		if not stage or phase == "Done" or phase == "Idle" then
			break
		end
		if phase == "Intro" then
			local left = stage.Intro - session.t
			if remaining < left then
				session.t += remaining
				break
			end
			remaining -= math.max(left, 0)
			openPrompt(session, events)
		elseif phase == "Prompt" then
			local meter = session.meter
			if meter then
				local before = meter.elapsed
				local result = MashMeter.step(meter, remaining)
				session.t = meter.elapsed
				if result == "Running" then
					break
				end
				remaining = math.max(0, remaining - (meter.elapsed - before))
				resolve(session, if result == "Success" then "Success" else "Fail", nil, events)
			elseif stage.Timed then
				local left = TimedPress.deadline(stage.Timed) + session.grace - session.t
				if remaining < left then
					session.t += remaining
					break
				end
				remaining -= math.max(left, 0)
				resolve(session, "Fail", 0, events)
			else
				resolve(session, "Success", nil, events)
			end
		else
			local left = stage.Outro - session.t
			if remaining < left then
				session.t += remaining
				break
			end
			remaining -= math.max(left, 0)
			local outcome = session.pending
			if outcome and outcome.End then
				finish(session, outcome.End, events)
			elseif outcome and outcome.Next then
				enter(session, outcome.Next, events)
			else
				finish(session, "Break", events)
			end
		end
	end
	return events
end

-- A button press. `ago` is how long before now the press really happened
-- (latency compensation, already clamped by the caller); `tolerance` widens
-- the timed windows.
function Brawl.press(session: Session, action: string, ago: number?, tolerance: number?): { Event }
	local events: { Event } = {}
	local stage = session.stage
	if not stage or session.phase ~= "Prompt" or stage.Action ~= action then
		return events
	end
	local meter = session.meter
	if meter then
		MashMeter.press(meter)
		if meter.result == "Success" then
			resolve(session, "Success", nil, events)
		end
	elseif stage.Timed then
		local pressedAt = math.max(0, session.t - (ago or 0))
		local verdict = TimedPress.judge(stage.Timed, pressedAt, tolerance)
		if verdict == "Perfect" then
			resolve(session, "Perfect", 1, events)
		elseif verdict == "Good" then
			resolve(session, "Success", 0.5, events)
		else
			resolve(session, "Fail", 0, events)
		end
	end
	return events
end

-- End the brawl from outside (the player died, the fight was reset).
function Brawl.abort(session: Session, result: EndResult): { Event }
	local events: { Event } = {}
	if session.phase ~= "Done" then
		finish(session, result, events)
	end
	return events
end

function Brawl.isDone(session: Session): boolean
	return session.phase == "Done"
end

return Brawl
