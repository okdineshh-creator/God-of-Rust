--!strict
-- Timed prompt: one press judged against a moment. Pure logic.
--
-- The prompt opens at t = 0. The ideal moment is At seconds later (the HUD
-- ring closes on it). A press inside [At - Early, At + Late] is Good; inside
-- [At - Perfect, At + Perfect] it is Perfect; anything else, or no press by
-- At + Late, is a Miss. An early press spends the attempt.

local TimedPress = {}

export type Spec = {
	At: number, -- seconds after the prompt opens
	Early: number, -- good window before At
	Late: number, -- good window after At
	Perfect: number, -- half width of the perfect window
}

export type Verdict = "Perfect" | "Good" | "Miss"

function TimedPress.validate(spec: Spec)
	assert(spec.At > 0, "TimedPress: At must be positive")
	assert(spec.Early >= 0 and spec.Late >= 0 and spec.Perfect >= 0, "TimedPress: windows cannot be negative")
end

-- When the prompt gives up waiting.
function TimedPress.deadline(spec: Spec): number
	return spec.At + spec.Late
end

-- Judge a press made `pressedAt` seconds after the prompt opened.
-- `tolerance` widens every window (server-side slack for latency).
function TimedPress.judge(spec: Spec, pressedAt: number, tolerance: number?): Verdict
	local slack = tolerance or 0
	local offset = pressedAt - spec.At
	if math.abs(offset) <= spec.Perfect + slack then
		return "Perfect"
	end
	if offset >= -(spec.Early + slack) and offset <= spec.Late + slack then
		return "Good"
	end
	return "Miss"
end

return TimedPress
