--!strict
-- Presentation only. Distances are projected onto the line between the roots.
local Motion = {}

function Motion.ease(t: number): number
	t = math.clamp(t, 0, 1)
	return t*t*(3-2*t)
end

-- Transfer unused travel to the other fighter when one backs into a wall.
function Motion.split(distance: number, share: number, playerRoom: number, bossRoom: number): (number, number)
	local travel = math.min(distance, playerRoom + bossRoom)
	local limit = math.min(playerRoom, travel)
	-- Avoid an inverted clamp from cancellation at a fully blocked wall.
	local player = math.clamp(travel*share, math.clamp(travel-bossRoom,0,limit), limit)
	return player, travel-player
end

-- Match the hand-cut impact at 55% of the existing 4.5 second sequence.
Motion.cutAt = 0.55
function Motion.cutGap(start: number, t: number): number
	local ready = math.clamp(start, 5.4, 6.5)
	if t < .45 then
		return start + (ready-start)*Motion.ease(t/.45)
	elseif t < Motion.cutAt then
		return ready + (3.9-ready)*Motion.ease((t-.45)/.1)
	end
	return 3.9 + 3.6*Motion.ease((t-Motion.cutAt)/.26)
end

-- Delay only the presentation of a result, never the press or damage.
function Motion.contact(anim: string?, travel: number?): number
	if travel then return travel end
	if anim == "Hit" or anim == "Blocked" or anim == "Caught" or anim == "CaughtLate" then return .09 end
	if anim == "SlipCounter" or anim == "Slip" then return .15 end
	return 0
end

return Motion
