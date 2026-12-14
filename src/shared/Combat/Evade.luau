--!strict
-- Judging an evade against a boss impact (Combat v09, section 1.3). Pure logic.
-- A dodge stamped at or before the impact, with the impact inside its
-- i-frames (plus the server's slack), avoids the hit. One stamped no more than
-- the perfect window before the impact is perfect.

local Evade = {}

-- `stamp` and `impact` are server times. Returns (dodged, perfect).
function Evade.judge(stamp: number, impact: number, iframes: number, tolerance: number, perfectWindow: number): (boolean, boolean)
	if stamp ~= stamp or impact ~= impact or impact < stamp or impact > stamp + iframes + tolerance then
		return false, false
	end
	return true, impact - stamp <= perfectWindow
end

return Evade
