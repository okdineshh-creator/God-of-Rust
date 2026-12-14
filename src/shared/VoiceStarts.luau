--!strict
-- Where each voice clip's sound actually begins, in seconds (measured in
-- Studio from the clip's loudness). Playback starts there so a cry lands on
-- the blow, not after it. A clip that is not listed starts at 0.

local Starts: { [number]: number } = {}

return Starts
