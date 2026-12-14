--!strict
-- Shared motion curves. Timings and hit verdicts remain in the duel state machine.
local Motion = {}
function Motion.smooth(t: number): number
	t=math.clamp(t,0,1)
	return t*t*(3-2*t)
end
function Motion.reach(a: number,b: number,length: number): (number,number,number)
	local span=math.clamp(length,math.abs(a-b)+.001,a+b-.001)
	local along=(a*a-b*b+span*span)/(2*span)
	return span,along,math.sqrt(math.max(0,a*a-along*along))
end
function Motion.clip(id: string,hit: number): (string,number)
	if id=="TollChain" and hit>=3 then return "Overhead",1 end
	-- The Combo clip has two contacts: the triple's third thrust plays the thrust clip.
	if id=="PikeTriple" and hit>=3 then return "Sweep",1 end
	local names={GuardChop="Overhead",Backhand="Sweep",OneTwo="Combo",Shove="Grab",
		TollChain="Combo",Thrust="Sweep",Uproot="Grab",
		IronHeel="Grab",PikeThrust="Sweep",PikeReap="Grab",PikeVault="Overhead",
		PikeTriple="Combo",PikeSkewer="Sweep"}
	return names[id] or id,hit
end
function Motion.stride(t: number): (number,number)
	t=math.clamp(t,0,1)
	return Motion.smooth(t),16*t*t*(1-t)*(1-t)
end
function Motion.lunge(t: number): number
	-- Integral over the original duration is one, with a short settle at contact.
	return 1-.66*math.cos(2*math.pi*math.clamp(t,0,1))
end
function Motion.flinch(t: number): number
	return Motion.smooth(t/.065)*(1-Motion.smooth((t-.065)/.31))
end
return Motion
