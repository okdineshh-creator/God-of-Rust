--!strict
-- Deflect timing judge. Pure logic, lifted out of the duel so the rules can
-- be unit tested: an on-time tap is a perfect deflect, an early tap (or a
-- held guard) is a block that costs posture, and anything else is a clean hit.

local Deflect = {}

export type Tap = { stamp: number, window: number, used: boolean }

export type Rules = {
	Window: number,
	MinWindow: number,
	WhiffShrink: number,
	EarlyBlockWindow: number,
	ServerTolerance: number,
	MaxClockSkew: number,
}

export type Verdict = "Perfect" | "Block" | "Hit"

-- Deflect window after `whiffStacks` empty taps.
function Deflect.window(rules: Rules, whiffStacks: number): number
	return math.max(rules.MinWindow, rules.Window - rules.WhiffShrink * math.max(0, whiffStacks))
end

-- A client timestamp can only move a press a little into the past, never
-- into the future. Anything that is not a real number becomes arrival time.
function Deflect.clampStamp(stamp: unknown, arrival: number, maxSkew: number): number
	if typeof(stamp) ~= "number" then
		return arrival
	end
	local t = stamp :: number
	if t ~= t then
		return arrival
	end
	return math.clamp(t, arrival - maxSkew, arrival)
end

-- Judge the guard state against an impact at server time `impact`.
function Deflect.judge(rules: Rules, tap: Tap?, guarding: boolean, impact: number, unblockable: boolean): Verdict
	if unblockable or not tap then
		return "Hit"
	end
	local slack = rules.ServerTolerance
	if tap.stamp >= impact - tap.window - slack and tap.stamp <= impact + slack then
		return "Perfect"
	end
	local held = guarding and tap.stamp <= impact + slack
	local early = tap.stamp >= impact - rules.EarlyBlockWindow and tap.stamp < impact
	if held or early then
		return "Block"
	end
	return "Hit"
end

-- Does a tap at `stamp` count as an empty swing at the air? True when no
-- blockable impact is close enough for it to matter.
function Deflect.isWhiff(rules: Rules, stamp: number, pendingImpact: number): boolean
	local lead = pendingImpact - stamp
	return lead < -rules.ServerTolerance or lead > rules.EarlyBlockWindow
end

return Deflect
