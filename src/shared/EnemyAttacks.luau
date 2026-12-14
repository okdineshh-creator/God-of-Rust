--!strict
-- Data-driven movesets for the bosses. The AI reads this table; add an
-- attack by adding an entry, then list its Id in a boss phase
-- (shared/Bosses). The first four are Vane's phase 1 set, tuned in Studio
-- playtests as the Cave Warden. Poses are joint rotations in degrees (X, Y, Z)
-- applied on top of the rig's rest C0. Positive shoulder X raises the arm
-- forward, positive waist X leans back, positive Y turns to the enemy's left.
--
-- Each hit: the enemy blends to WindupPose over Windup seconds (the impact
-- time is sent to the client), lunges Lunge studs during the last 0.2 s,
-- then snaps to StrikePose at impact.

export type Pose = { [string]: { number } }
export type Hit = {
	Windup: number,
	WindupPose: Pose,
	StrikePose: Pose,
	Damage: number,
	BlockPosture: number, -- posture the player takes when blocking
	DeflectPosture: number, -- posture the enemy takes when perfectly deflected
	Range: number, -- measured reach of the weapon or limb at the strike (a hit lands within Range + Config.Hit.BodyRadius)
	Arc: number, -- degrees, centred on the enemy's facing
	Lunge: number,
	GuardPush: number?, -- a blocked hit drives the player back this many studs
}
export type Attack = {
	Id: string,
	Label: string,
	Unblockable: boolean,
	Weights: { Close: number, Mid: number, Far: number },
	Hits: { Hit },
	Recovery: number,
	Shatter: boolean?, -- connecting (guarded or not; only a dodge avoids it) shatters the player's posture
	Push: number?, -- studs the player is pushed back when it connects (default Config.Posture.ShatterPush for a Shatter)
}

local attacks: { Attack } = {
	{
		Id = "Overhead",
		Label = "Overhead chop",
		Unblockable = false,
		Weights = { Close = 3, Mid = 1.5, Far = 0 },
		Hits = {
			{
				Windup = 0.95,
				WindupPose = { RightShoulder = { 165, 0, 0 }, LeftShoulder = { 160, 0, 0 }, Waist = { 12, 0, 0 } },
				StrikePose = { RightShoulder = { 20, 0, 0 }, LeftShoulder = { 20, 0, 0 }, Waist = { -18, 0, 0 } },
				Damage = 32,
				BlockPosture = 35,
				DeflectPosture = 65,
				Range = 10.5,
				Arc = 70,
				Lunge = 4,
			},
		},
		Recovery = 1.0,
	},
	{
		Id = "Sweep",
		Label = "Horizontal sweep",
		Unblockable = false,
		Weights = { Close = 2, Mid = 2, Far = 0 },
		Hits = {
			{
				Windup = 0.8,
				WindupPose = { RightShoulder = { 85, -85, 0 }, LeftShoulder = { 25, 0, 0 }, Waist = { 0, -40, 0 } },
				StrikePose = { RightShoulder = { 85, 75, 0 }, LeftShoulder = { 25, 0, 0 }, Waist = { 0, 40, 0 } },
				Damage = 26,
				BlockPosture = 30,
				DeflectPosture = 55,
				Range = 10.5,
				Arc = 170,
				Lunge = 3,
			},
		},
		Recovery = 0.9,
	},
	{
		Id = "Combo",
		Label = "Two-hit combo",
		Unblockable = false,
		Weights = { Close = 2.5, Mid = 1, Far = 0 },
		Hits = {
			{
				Windup = 0.75,
				WindupPose = { RightShoulder = { 90, -70, 0 }, LeftShoulder = { 25, 0, 0 }, Waist = { 0, -30, 0 } },
				StrikePose = { RightShoulder = { 85, 65, 0 }, LeftShoulder = { 25, 0, 0 }, Waist = { 0, 35, 0 } },
				Damage = 20,
				BlockPosture = 24,
				DeflectPosture = 45,
				Range = 10.5,
				Arc = 150,
				Lunge = 3,
			},
			{
				Windup = 0.45,
				WindupPose = { RightShoulder = { 160, 25, 0 }, LeftShoulder = { 140, 0, 0 }, Waist = { 10, 15, 0 } },
				StrikePose = { RightShoulder = { 15, 0, 0 }, LeftShoulder = { 15, 0, 0 }, Waist = { -20, 0, 0 } },
				Damage = 28,
				BlockPosture = 32,
				DeflectPosture = 60,
				Range = 10.5,
				Arc = 70,
				Lunge = 5,
			},
		},
		Recovery = 1.2,
	},
	{
		Id = "Grab",
		Label = "Grab (cannot be deflected)",
		Unblockable = true,
		Weights = { Close = 1.2, Mid = 1.4, Far = 0 },
		Hits = {
			{
				Windup = 1.0,
				WindupPose = { RightShoulder = { 40, -35, 0 }, LeftShoulder = { 40, 35, 0 }, Waist = { 14, 0, 0 } },
				StrikePose = { RightShoulder = { 95, 15, 0 }, LeftShoulder = { 95, -15, 0 }, Waist = { -22, 0, 0 } },
				Damage = 45,
				BlockPosture = 0,
				DeflectPosture = 0,
				Range = 6,
				Arc = 90,
				Lunge = 10,
			},
		},
		Recovery = 1.5,
	},
	-- Vane, phase 2 (the comeback): faster, longer, meaner. ----------------------
	{
		Id = "TollChain",
		Label = "Three-toll chain",
		Unblockable = false,
		Weights = { Close = 2.4, Mid = 1.4, Far = 0 },
		Hits = {
			{
				Windup = 0.7,
				WindupPose = { RightShoulder = { 95, -75, 0 }, LeftShoulder = { 30, 0, 0 }, Waist = { 0, -35, 0 } },
				StrikePose = { RightShoulder = { 85, 70, 0 }, LeftShoulder = { 30, 0, 0 }, Waist = { 0, 38, 0 } },
				Damage = 20,
				BlockPosture = 24,
				DeflectPosture = 40,
				Range = 10.5,
				Arc = 150,
				Lunge = 3,
			},
			{
				Windup = 0.42,
				WindupPose = { RightShoulder = { 90, 70, 0 }, LeftShoulder = { 30, 0, 0 }, Waist = { 0, 35, 0 } },
				StrikePose = { RightShoulder = { 85, -65, 0 }, LeftShoulder = { 30, 0, 0 }, Waist = { 0, -35, 0 } },
				Damage = 22,
				BlockPosture = 26,
				DeflectPosture = 42,
				Range = 10.5,
				Arc = 150,
				Lunge = 3,
			},
			{
				Windup = 0.5,
				WindupPose = { RightShoulder = { 170, 10, 0 }, LeftShoulder = { 150, 0, 0 }, Waist = { 14, 0, 0 } },
				StrikePose = { RightShoulder = { 15, 0, 0 }, LeftShoulder = { 15, 0, 0 }, Waist = { -22, 0, 0 } },
				Damage = 30,
				BlockPosture = 34,
				DeflectPosture = 62,
				Range = 10.5,
				Arc = 70,
				Lunge = 5,
			},
		},
		Recovery = 1.3,
	},
	{
		Id = "Thrust",
		Label = "Long thrust",
		Unblockable = false,
		Weights = { Close = 0.8, Mid = 2.6, Far = 2.2 },
		Hits = {
			{
				Windup = 0.62,
				WindupPose = { RightShoulder = { 70, 20, 0 }, RightElbow = { 95, 0, 0 }, LeftShoulder = { 60, -20, 0 }, Waist = { 0, -28, 0 } },
				StrikePose = { RightShoulder = { 92, 0, 0 }, RightElbow = { 0, 0, 0 }, LeftShoulder = { 20, 0, 0 }, Waist = { -10, 22, 0 } },
				Damage = 28,
				BlockPosture = 30,
				DeflectPosture = 58,
				Range = 14,
				Arc = 40,
				Lunge = 8,
			},
		},
		Recovery = 1.1,
	},
	{
		Id = "Uproot",
		Label = "Uprooting sweep (cannot be deflected)",
		Unblockable = true,
		Weights = { Close = 1.3, Mid = 1.3, Far = 0 },
		Hits = {
			{
				Windup = 1.15,
				WindupPose = { RightShoulder = { 30, -80, 0 }, LeftShoulder = { 30, 40, 0 }, Waist = { -24, -45, 0 } },
				StrikePose = { RightShoulder = { 140, 60, 0 }, LeftShoulder = { 40, 0, 0 }, Waist = { 16, 45, 0 } },
				Damage = 40,
				BlockPosture = 0,
				DeflectPosture = 0,
				Range = 5.5,
				Arc = 150,
				Lunge = 6,
			},
		},
		Recovery = 1.5,
	},
	-- Vane, phases 2 and 3: the heel that breaks a guard, and the pike. ---------
	{
		Id = "IronHeel",
		Label = "Iron heel (cannot be guarded)",
		Unblockable = true,
		Shatter = true,
		Weights = { Close = 1.5, Mid = 0.9, Far = 0 },
		Hits = {
			{
				-- 0.85, not 0.62: phase Speed (0.9, 0.88) shortens it to about 0.75 s,
				-- still his quickest move but one a player can read and step out of.
				Windup = 0.85,
				WindupPose = { RightShoulder = { 30, 0, 0 }, LeftShoulder = { 45, 20, 0 }, Waist = { 18, 0, 0 } },
				StrikePose = { RightShoulder = { 10, 0, 0 }, LeftShoulder = { 30, 0, 0 }, Waist = { 24, 0, 0 } },
				Damage = 14,
				BlockPosture = 0,
				DeflectPosture = 0,
				Range = 6.5,
				Arc = 75,
				Lunge = 6,
			},
		},
		Recovery = 1.55,
	},
	{
		Id = "PikeThrust",
		Label = "Pike thrust",
		Unblockable = false,
		Weights = { Close = 0.6, Mid = 1.6, Far = 1.6 },
		Hits = {
			{
				Windup = 0.58,
				WindupPose = { RightShoulder = { 60, 25, 0 }, RightElbow = { 100, 0, 0 }, LeftShoulder = { 70, -10, 0 }, Waist = { 0, -30, 0 } },
				StrikePose = { RightShoulder = { 90, 0, 0 }, RightElbow = { 0, 0, 0 }, LeftShoulder = { 85, 10, 0 }, Waist = { -12, 20, 0 } },
				Damage = 30,
				BlockPosture = 34,
				DeflectPosture = 60,
				Range = 18,
				Arc = 28,
				Lunge = 9,
			},
		},
		Recovery = 1.05,
	},
	{
		Id = "PikeReap",
		Label = "Pike reap (cannot be guarded)",
		Unblockable = true,
		Weights = { Close = 1.6, Mid = 1.6, Far = 0.4 },
		Hits = {
			{
				Windup = 1.05,
				WindupPose = { RightShoulder = { 40, -85, 0 }, LeftShoulder = { 40, -40, 0 }, Waist = { -28, -50, 0 } },
				StrikePose = { RightShoulder = { 40, 80, 0 }, LeftShoulder = { 40, 40, 0 }, Waist = { -30, 50, 0 } },
				Damage = 38,
				BlockPosture = 0,
				DeflectPosture = 0,
				Range = 15,
				Arc = 210,
				Lunge = 4,
			},
		},
		Recovery = 1.5,
	},
	{
		Id = "PikeVault",
		Label = "Pike vault (cannot be guarded)",
		Unblockable = true,
		Weights = { Close = 0, Mid = 0.9, Far = 2.6 },
		Hits = {
			{
				Windup = 1.1,
				WindupPose = { RightShoulder = { 170, 0, 0 }, LeftShoulder = { 160, 0, 0 }, Waist = { 18, 0, 0 } },
				StrikePose = { RightShoulder = { 25, 0, 0 }, LeftShoulder = { 25, 0, 0 }, Waist = { -26, 0, 0 } },
				Damage = 42,
				BlockPosture = 0,
				DeflectPosture = 0,
				Range = 11.5,
				Arc = 50,
				Lunge = 22,
			},
		},
		Recovery = 1.6,
	},
	-- Vane, phase 3 (v08): the triple thrust that drives a guard back, and the
	-- charging skewer.
	{
		Id = "PikeTriple",
		Label = "Triple thrust",
		Unblockable = false,
		Weights = { Close = 1.6, Mid = 2.0, Far = 1.0 },
		Hits = {
			{
				Windup = 0.62,
				WindupPose = { RightShoulder = { 60, 25, 0 }, RightElbow = { 100, 0, 0 }, LeftShoulder = { 70, -10, 0 }, Waist = { 0, -30, 0 } },
				StrikePose = { RightShoulder = { 90, 0, 0 }, RightElbow = { 0, 0, 0 }, LeftShoulder = { 85, 10, 0 }, Waist = { -12, 20, 0 } },
				Damage = 22,
				BlockPosture = 32,
				DeflectPosture = 30,
				Range = 18,
				Arc = 30,
				Lunge = 6,
				GuardPush = 7,
			},
			{
				Windup = 0.40,
				WindupPose = { RightShoulder = { 65, 20, 0 }, RightElbow = { 95, 0, 0 }, LeftShoulder = { 72, -8, 0 }, Waist = { 0, -24, 0 } },
				StrikePose = { RightShoulder = { 90, 0, 0 }, RightElbow = { 0, 0, 0 }, LeftShoulder = { 85, 10, 0 }, Waist = { -12, 20, 0 } },
				Damage = 22,
				BlockPosture = 32,
				DeflectPosture = 30,
				Range = 18,
				Arc = 30,
				Lunge = 4,
				GuardPush = 7,
			},
			{
				Windup = 0.44,
				WindupPose = { RightShoulder = { 55, 30, 0 }, RightElbow = { 110, 0, 0 }, LeftShoulder = { 68, -14, 0 }, Waist = { 4, -34, 0 } },
				StrikePose = { RightShoulder = { 92, 0, 0 }, RightElbow = { 0, 0, 0 }, LeftShoulder = { 88, 10, 0 }, Waist = { -16, 24, 0 } },
				Damage = 26,
				BlockPosture = 32,
				DeflectPosture = 45,
				Range = 18,
				Arc = 30,
				Lunge = 5,
				GuardPush = 7,
			},
		},
		Recovery = 1.25,
	},
	{
		Id = "PikeSkewer",
		Label = "Pike skewer (cannot be guarded)",
		Unblockable = true,
		Weights = { Close = 0.8, Mid = 1.6, Far = 1.8 },
		Hits = {
			{
				Windup = 0.9,
				WindupPose = { RightShoulder = { 55, 25, 0 }, RightElbow = { 105, 0, 0 }, LeftShoulder = { 65, -15, 0 }, Waist = { 10, -32, 0 } },
				StrikePose = { RightShoulder = { 90, 0, 0 }, RightElbow = { 0, 0, 0 }, LeftShoulder = { 85, 10, 0 }, Waist = { -20, 18, 0 } },
				Damage = 40,
				BlockPosture = 0,
				DeflectPosture = 0,
				Range = 18,
				Arc = 24,
				Lunge = 14,
			},
		},
		Recovery = 1.5,
	},
	-- Grell, the cave guard: slower, shorter reach, teaches the basics. ---------
	{
		Id = "GuardChop",
		Label = "Guard's chop",
		Unblockable = false,
		Weights = { Close = 3, Mid = 1.5, Far = 0 },
		Hits = {
			{
				Windup = 1.05,
				WindupPose = { RightShoulder = { 160, 10, 0 }, LeftShoulder = { 40, 0, 0 }, Waist = { 10, -8, 0 } },
				StrikePose = { RightShoulder = { 25, 0, 0 }, LeftShoulder = { 20, 0, 0 }, Waist = { -16, 6, 0 } },
				Damage = 24,
				BlockPosture = 28,
				DeflectPosture = 55,
				Range = 8.2,
				Arc = 70,
				Lunge = 3.5,
			},
		},
		Recovery = 1.1,
	},
	{
		Id = "Backhand",
		Label = "Backhand cut",
		Unblockable = false,
		Weights = { Close = 2, Mid = 2, Far = 0 },
		Hits = {
			{
				Windup = 0.85,
				WindupPose = { RightShoulder = { 90, 70, 0 }, LeftShoulder = { 25, 0, 0 }, Waist = { 0, 35, 0 } },
				StrikePose = { RightShoulder = { 85, -70, 0 }, LeftShoulder = { 25, 0, 0 }, Waist = { 0, -35, 0 } },
				Damage = 20,
				BlockPosture = 24,
				DeflectPosture = 48,
				Range = 7.8,
				Arc = 160,
				Lunge = 2.5,
			},
		},
		Recovery = 0.95,
	},
	{
		Id = "OneTwo",
		Label = "Cut and chop",
		Unblockable = false,
		Weights = { Close = 2.2, Mid = 1, Far = 0 },
		Hits = {
			{
				Windup = 0.8,
				WindupPose = { RightShoulder = { 90, -70, 0 }, LeftShoulder = { 25, 0, 0 }, Waist = { 0, -30, 0 } },
				StrikePose = { RightShoulder = { 85, 65, 0 }, LeftShoulder = { 25, 0, 0 }, Waist = { 0, 32, 0 } },
				Damage = 16,
				BlockPosture = 20,
				DeflectPosture = 40,
				Range = 8,
				Arc = 150,
				Lunge = 2.5,
			},
			{
				Windup = 0.5,
				WindupPose = { RightShoulder = { 160, 20, 0 }, LeftShoulder = { 60, 0, 0 }, Waist = { 10, 12, 0 } },
				StrikePose = { RightShoulder = { 20, 0, 0 }, LeftShoulder = { 20, 0, 0 }, Waist = { -18, 0, 0 } },
				Damage = 22,
				BlockPosture = 26,
				DeflectPosture = 52,
				Range = 8.8,
				Arc = 70,
				Lunge = 4,
			},
		},
		Recovery = 1.25,
	},
	{
		Id = "Shove",
		Label = "Shoulder barge (cannot be deflected)",
		Unblockable = true,
		Weights = { Close = 1.1, Mid = 1.5, Far = 0 },
		Hits = {
			{
				Windup = 1.1,
				WindupPose = { RightShoulder = { 20, -20, 0 }, LeftShoulder = { 70, 50, 0 }, Waist = { 16, 30, 0 } },
				StrikePose = { RightShoulder = { 10, 0, 0 }, LeftShoulder = { 60, 70, 0 }, Waist = { -24, 30, 0 } },
				Damage = 30,
				BlockPosture = 0,
				DeflectPosture = 0,
				Range = 5,
				Arc = 80,
				Lunge = 9,
			},
		},
		Recovery = 1.6,
	},
}

local byId: { [string]: Attack } = {}
for _, attack in attacks do
	byId[attack.Id] = attack
end

return {
	List = attacks,
	ById = byId,
}
