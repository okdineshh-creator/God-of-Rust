--!strict
-- Data-driven moveset for the Cave Warden. The AI reads this table; add an
-- attack by adding an entry. Poses are joint rotations in degrees (X, Y, Z)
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
	Range: number,
	Arc: number, -- degrees, centred on the enemy's facing
	Lunge: number,
}
export type Attack = {
	Id: string,
	Label: string,
	Unblockable: boolean,
	Weights: { Close: number, Mid: number, Far: number },
	Hits: { Hit },
	Recovery: number,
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
				Range = 11,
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
				Range = 12.5,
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
				Range = 11,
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
				Range = 8,
				Arc = 60,
				Lunge = 10,
			},
		},
		Recovery = 1.5,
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
