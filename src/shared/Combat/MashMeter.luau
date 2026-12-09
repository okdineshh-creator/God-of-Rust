--!strict
-- Mash prompt meter. Pure logic (no Roblox APIs) so the server, the client
-- prediction and the unit tests all run the same code.
--
-- The meter fills by Gain per accepted press and drains by Decay per second.
-- Presses are rate limited with a small token bucket: a short burst is
-- accepted (network jitter bunches honest presses together) but the sustained
-- rate can never exceed MaxRate, so an auto-clicker gains nothing over a
-- fast human.

local MashMeter = {}

export type Spec = {
	Target: number, -- value that wins
	Gain: number, -- added per accepted press
	Decay: number, -- drained per second
	DecayRamp: number?, -- extra drain per second, per second elapsed (a struggle that gets harder)
	MaxRate: number, -- presses per second the meter accepts
	Duration: number, -- seconds until the prompt fails; 0 = no time limit
	Start: number?, -- starting value
	Cap: number?, -- value can never exceed this (a struggle that cannot be won)
}

export type Result = "Running" | "Success" | "Fail"

export type State = {
	spec: Spec,
	value: number,
	elapsed: number,
	tokens: number,
	accepted: number,
	rejected: number,
	area: number, -- integral of the fill fraction over time, for score()
	result: Result,
}

local BURST = 3

function MashMeter.new(spec: Spec): State
	assert(spec.Target > 0, "MashMeter: Target must be positive")
	assert(spec.Gain > 0, "MashMeter: Gain must be positive")
	assert(spec.MaxRate > 0, "MashMeter: MaxRate must be positive")
	return {
		spec = spec,
		value = math.clamp(spec.Start or 0, 0, spec.Cap or spec.Target),
		elapsed = 0,
		tokens = BURST,
		accepted = 0,
		rejected = 0,
		area = 0,
		result = "Running",
	}
end

function MashMeter.fraction(state: State): number
	return math.clamp(state.value / state.spec.Target, 0, 1)
end

-- Average fill over the life of the prompt, 0..1. Used to grade struggles
-- that cannot be won (how hard did the player fight it).
function MashMeter.score(state: State): number
	if state.elapsed <= 0 then
		return MashMeter.fraction(state)
	end
	return math.clamp(state.area / state.elapsed, 0, 1)
end

-- One press. Returns true when the press counted.
function MashMeter.press(state: State): boolean
	if state.result ~= "Running" then
		return false
	end
	if state.tokens < 1 then
		state.rejected += 1
		return false
	end
	state.tokens -= 1
	state.accepted += 1
	local spec = state.spec
	state.value = math.min(state.value + spec.Gain, spec.Cap or spec.Target)
	if state.value >= spec.Target then
		state.value = spec.Target
		state.result = "Success"
	end
	return true
end

function MashMeter.step(state: State, dt: number): Result
	if state.result ~= "Running" or dt <= 0 then
		return state.result
	end
	local spec = state.spec
	-- Never step past the time limit, so the score and the drain are exact.
	if spec.Duration > 0 then
		dt = math.min(dt, spec.Duration - state.elapsed)
	end
	state.area += MashMeter.fraction(state) * dt
	state.elapsed += dt
	state.tokens = math.min(BURST, state.tokens + spec.MaxRate * dt)
	local drain = spec.Decay + (spec.DecayRamp or 0) * state.elapsed
	state.value = math.max(0, state.value - drain * dt)
	if spec.Duration > 0 and state.elapsed >= spec.Duration - 1e-9 then
		state.result = "Fail"
	end
	return state.result
end

return MashMeter
