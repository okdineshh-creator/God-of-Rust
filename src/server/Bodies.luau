--!strict
-- Bodies do not bump (Combat v09, section 1.4). The player's collision rig
-- and the boss's sit in two collision groups that never collide with each
-- other; both still collide with the world (the Default group). Parts added
-- later (avatar loading swaps limbs, a weapon is welded on) join their owner's
-- group as they arrive.

local PhysicsService = game:GetService("PhysicsService")

local Bodies = {}

Bodies.Hero = "GOR_Hero"
Bodies.Boss = "GOR_Boss"

local registered = false

local function register()
	if registered then
		return
	end
	registered = true
	for _, name in { Bodies.Hero, Bodies.Boss } do
		if not PhysicsService:IsCollisionGroupRegistered(name) then
			local ok, problem = pcall(function()
				PhysicsService:RegisterCollisionGroup(name)
			end)
			if not ok then
				warn("[Bodies] could not register " .. name .. ": " .. tostring(problem))
			end
		end
	end
	PhysicsService:CollisionGroupSetCollidable(Bodies.Hero, Bodies.Boss, false)
end

local function put(instance: Instance, group: string)
	if instance:IsA("BasePart") then
		instance.CollisionGroup = group
	end
end

-- Every BasePart of `model`, now and later, into `group`. The connection dies
-- with the model.
function Bodies.assign(model: Model, group: string): RBXScriptConnection
	register()
	for _, d in model:GetDescendants() do
		put(d, group)
	end
	return model.DescendantAdded:Connect(function(d: Instance)
		put(d, group)
	end)
end

return Bodies
