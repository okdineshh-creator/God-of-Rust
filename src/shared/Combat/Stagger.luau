--!strict
-- How hard a perfect deflect rocks a boss. Pure logic.
--
-- Poise is a boss's size and level: Stats.Poise times the phase's Poise
-- multiplier. The heavier he stands, the shorter he stays open after a
-- deflect, and only a precise deflect on a light boss can cut a chain short.

local Stagger = {}

local MIN_RECOIL = 0.35
local MAX_RECOIL = 1.6
local PRECISE_BONUS = 0.25 -- extra seconds open after a precise deflect
local FLINCH = 0.12 -- seconds a deflected chain hesitates, at poise 1

-- Seconds the boss stays open (counter window) after a deflect that
-- interrupts him. `counterTime` is the boss's Stats.CounterTime.
function Stagger.recoil(counterTime: number, poise: number, precise: boolean): number
	local p = math.max(poise, 0.05)
	return math.clamp(counterTime / p + (if precise then PRECISE_BONUS else 0), MIN_RECOIL, MAX_RECOIL)
end

-- Does a deflect stop the attack here? Always on its last hit; mid-chain only
-- a precise deflect on a boss of poise 1 or less.
function Stagger.interrupts(poise: number, precise: boolean, isLast: boolean): boolean
	return isLast or (precise and poise <= 1.0)
end

-- Seconds added to the next wind-up of a chain that was deflected but not
-- interrupted.
function Stagger.flinch(poise: number): number
	return FLINCH / math.max(poise, 0.05)
end

return Stagger
