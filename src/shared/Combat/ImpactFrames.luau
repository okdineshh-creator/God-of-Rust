--!strict
-- Impact frames: a few frames of crushed, drained colour on the heaviest
-- hits, with a hit stop, a camera kick and a beat of slow motion after.
-- This file is the data and the timeline lookup (pure, unit tested); the
-- client's ImpactFx module turns a frame into ColorCorrection values.
--
-- Kept restrained on purpose: no cartoon inversion, no long white-outs. The
-- frame reads as a photographic flash, then the grade returns.

local ImpactFrames = {}

-- How one frame grades the screen.
--   Flash: bright, drained, hard contrast (the strike lights the scene)
--   Crush: dark, drained, hard contrast (silhouettes)
--   Rust:  warm rust tint, half drained (the rage beats)
export type Mode = "Flash" | "Crush" | "Rust"

export type Frame = { Mode: Mode, Time: number }

export type Preset = {
	Frames: { Frame },
	HitStop: number, -- seconds the fighters freeze
	Shake: number, -- camera trauma added (0..1)
	SlowScale: number?, -- slow motion after the frames ...
	SlowTime: number?, -- ... for this many real seconds
	Sound: string?, -- Effects sound name
	Dust: boolean?, -- ground dust burst at the impact point
}

local FRAME = 1 / 30

local presets: { [string]: Preset } = {
	-- A landed punch or a won clinch.
	Light = {
		Frames = { { Mode = "Flash", Time = FRAME } },
		HitStop = 0.05,
		Shake = 0.3,
		Sound = "Hit",
	},
	-- A heavy blow: flash, then a silhouette frame.
	Heavy = {
		Frames = { { Mode = "Flash", Time = FRAME }, { Mode = "Crush", Time = FRAME * 2 } },
		HitStop = 0.1,
		Shake = 0.6,
		SlowScale = 0.35,
		SlowTime = 0.35,
		Sound = "Heavy",
	},
	-- Crone lands after the blade breaks.
	Landing = {
		Frames = { { Mode = "Crush", Time = FRAME } },
		HitStop = .075, Shake = .48, Sound = "Hurt", Dust = true,
	},
	-- The body hits the ground.
	Slam = {
		Frames = {
			{ Mode = "Crush", Time = FRAME },
			{ Mode = "Flash", Time = FRAME * 2 },
			{ Mode = "Crush", Time = FRAME * 2 },
		},
		HitStop = 0.16,
		Shake = 1.0,
		SlowScale = 0.2,
		SlowTime = 0.7,
		Sound = "Crit",
		Dust = true,
	},
	-- The sword snaps.
	Break = {
		Frames = {
			{ Mode = "Flash", Time = FRAME * 2 },
			{ Mode = "Crush", Time = FRAME * 3 },
			{ Mode = "Rust", Time = FRAME * 4 },
		},
		HitStop = 0.18,
		Shake = 0.85,
		SlowScale = 0.15,
		SlowTime = 1.1,
		Sound = "GuardBreak",
	},
	-- Rage catches: a held rust-tinted beat.
	Rage = {
		Frames = { { Mode = "Rust", Time = FRAME * 3 }, { Mode = "Flash", Time = FRAME } },
		HitStop = 0.08,
		Shake = 0.45,
		SlowScale = 0.4,
		SlowTime = 0.4,
		Sound = "Heavy",
	},
	-- The player is thrown off or struck inside the brawl.
	Hurt = {
		Frames = { { Mode = "Crush", Time = FRAME * 2 } },
		HitStop = 0.07,
		Shake = 0.55,
		Sound = "Hurt",
	},
}

ImpactFrames.Presets = presets

function ImpactFrames.get(name: string): Preset?
	return presets[name]
end

-- Total length of the graded frames, in seconds.
function ImpactFrames.duration(preset: Preset): number
	local total = 0
	for _, frame in preset.Frames do
		total += frame.Time
	end
	return total
end

-- Which frame shows `t` seconds after the impact; nil once the frames are over.
function ImpactFrames.at(preset: Preset, t: number): Frame?
	if t < 0 then
		return nil
	end
	local edge = 0
	for _, frame in preset.Frames do
		edge += frame.Time
		if t < edge then
			return frame
		end
	end
	return nil
end

return ImpactFrames
