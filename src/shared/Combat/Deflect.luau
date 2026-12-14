--!strict
-- Deflect timing judge. Pure logic, lifted out of the duel so the rules can
-- be unit tested: an on-time tap is a perfect deflect, an early tap (or a
-- held guard) is a block that costs posture, and anything else is a clean hit.

local Deflect = {}

-- `used` = this press can no longer be a perfect deflect (it already
-- deflected a hit, or it was a second try at the same hit); it still blocks.
export type Tap = { stamp: number, window: number, used: boolean }

export type Rules = {
	Window: number,
	MinWindow: number,
	WhiffShrink: number,
	WhiffLock: number?, -- this many empty taps in a row: the next presses only block
	EarlyBlockWindow: number,
	ServerTolerance: number,
	MaxClockSkew: number,
	PreciseWindow: number?, -- a perfect press at most this long before impact is precise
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

-- Judge the guard state against an impact at server time `impact`. The
-- second result is true for a precise deflect: a perfect press no more than
-- PreciseWindow before impact (the usual slack on the late side only).
function Deflect.judge(rules: Rules, tap: Tap?, guarding: boolean, impact: number, unblockable: boolean): (Verdict, boolean)
	if unblockable or not tap then
		return "Hit", false
	end
	local slack = rules.ServerTolerance
	if not tap.used and tap.stamp >= impact - tap.window - slack and tap.stamp <= impact + slack then
		local preciseWindow = rules.PreciseWindow
		local precise = preciseWindow ~= nil and tap.stamp >= impact - math.min(preciseWindow, tap.window)
		return "Perfect", precise
	end
	local held = guarding and tap.stamp <= impact + slack
	local early = tap.stamp >= impact - rules.EarlyBlockWindow and tap.stamp < impact
	if held or early then
		return "Block", false
	end
	return "Hit", false
end

-- A tap that stands for a guard held since before anyone was counting: it
-- blocks while the button stays down and can never be a perfect deflect.
function Deflect.heldTap(): Tap
	return { stamp = -math.huge, window = 0, used = true }
end

-- Can a press at `stamp` still be a perfect deflect? No when the player is
-- hammering the button (`whiffStacks` empty taps in a row), or already
-- pressed once for the hit that is coming (`committed`): one press per hit.
function Deflect.canPerfect(rules: Rules, whiffStacks: number, committed: boolean): boolean
	if committed then
		return false
	end
	local lock = rules.WhiffLock
	return not (lock and whiffStacks >= lock)
end

-- Does a tap at `stamp` count as an empty swing at the air? True when no
-- blockable impact is close enough for it to matter.
function Deflect.isWhiff(rules: Rules, stamp: number, pendingImpact: number): boolean
	local lead = pendingImpact - stamp
	return lead < -rules.ServerTolerance or lead > rules.EarlyBlockWindow
end

return Deflect
