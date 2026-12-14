--!strict
-- The streamed score. One original suite (art/music/v07/GOR_Suite_v07.mp3),
-- played by region so the same theme follows the player from the title screen
-- to the last bell. Times are seconds into that file.
--
-- SuiteId stays 0 until the owner uploads the file to Roblox and grants this
-- experience permission to play it. While it is 0, or if the asset fails to
-- load, Score falls back to the procedural ostinatos.
export type Region = {
	From: number, -- where a fresh entry into this region starts
	LoopStart: number,
	LoopEnd: number,
	Gain: number, -- evens out the suite's own crescendo between regions
}

local Music = {
	SuiteId = 0,
	Volume = 0.5,
	Crossfade = 1.4, -- seconds between regions
	Regions = {
		Title = { From = 0.84, LoopStart = 20.714, LoopEnd = 77.603, Gain = 1.9 },
		Grell = { From = 84.5, LoopStart = 88.969, LoopEnd = 112.979, Gain = 1.05 },
		Vane = { From = 120.0, LoopStart = 134.091, LoopEnd = 190.098, Gain = 0.8 },
		LastToll = { From = 134.091, LoopStart = 134.091, LoopEnd = 190.098, Gain = 0.95 },
	} :: { [string]: Region },
	-- Score section name -> region. A section that is not listed is silence.
	Sections = {
		Forge = "Title",
		Embers = "Title",
		Ford = "Title",
		Grell = "Grell",
		Vane = "Vane",
		LastToll = "LastToll",
	} :: { [string]: string },
}

return Music
