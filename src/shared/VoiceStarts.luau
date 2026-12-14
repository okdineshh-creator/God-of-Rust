--!strict
-- Where each voice clip's sound actually begins, in seconds (measured in
-- Studio from the clip's loudness, 14 Dec 2026). Playback starts there so a
-- cry lands on the blow, not after it. A clip that is not listed starts at 0.

local Starts: { [number]: number } = {
	[9125652432] = 0.06,
	[9125652963] = 0.06,
	[9125651079] = 0.05,
	[9125652466] = 0.05,
	[9125652683] = 0.05,
	[9125651408] = 0.05,
	[9116454870] = 0.19,
	[9116455270] = 0.79,
	[9125573322] = 0.05,
	[9125650883] = 0.08,
	[9125651635] = 0.08,
	[9125652147] = 0.08,
	[9125651083] = 0.08,
	[9125652676] = 0.08,
	[9116454961] = 0.55,
	[9116455473] = 0.55,
}

return Starts
