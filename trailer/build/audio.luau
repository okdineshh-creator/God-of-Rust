-- GOR trailer audio. Run in Studio Edit. Rebuilds SoundService.GOR_Audio.
-- All free Creator Store audio. "PSE" = Pro Sound Effects and "APM" = APM Music, the libraries Roblox licenses for use inside experiences.
local SS = game:GetService("SoundService")
local old = SS:FindFirstChild("GOR_Audio"); if old then old:Destroy() end
local F = Instance.new("Folder"); F.Name = "GOR_Audio"
local list = {
	Amb_Jungle = 9112800640,      -- PSE Jungle Ambience 1 (loop)
	Amb_Fire = 150367086,         -- GearTitan Torch_Burn
	Music_Shadows = 9044407294,   -- APM Back to the Shadows 30A
	Music_Ominous = 1836341736,   -- APM Ominous (spare)
	Music_Fear = 1839260480,      -- APM Fear (spare)
	Clash_Sword = 9119747138,     -- PSE Sword Impact 202
	Clash_Metal = 9116669675,     -- PSE Metal Impact 10
	Clash_Metal2 = 9116670099,    -- PSE Metal Impact 7 (also the capture sync click)
	Clash_Boom = 1837830314,      -- APM BOOM Simple Ambient Thump 04
	Whoosh_Fast = 9120718279,     -- PSE Whoosh Fast Swish By 1
	Whoosh_Heavy = 9125959352,    -- PSE Slowed Whip Swishes Whomping Airy Whoosh Bys
	Armor_Clink = 9113154271,     -- PSE Armor Clink 7
	Dirt_Impact = 9114087861,     -- PSE Dirt Impacts 3
	Step_A = 111154292786687,     -- community upload Dirt_step_05 (replace with own recording before release)
	Step_B = 129873522422425,     -- community upload Dirt_step_08 (replace with own recording before release)
	Sting_Storm = 1843023322,     -- APM Storm Hit
}
for n, id in pairs(list) do
	local s = Instance.new("Sound"); s.Name = n; s.SoundId = "rbxassetid://" .. id; s.Volume = 0.5; s.Parent = F
end
F.Parent = SS
return "GOR_Audio sounds: " .. #F:GetChildren()
