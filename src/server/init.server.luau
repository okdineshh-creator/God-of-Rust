--!strict
-- God of Rust: grey-box duel server entry.
local Duel = require(script:WaitForChild("Duel"))
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- The animation driver publishes the boss's animation hooks to the clients
-- (shared/AnimDriver, owned by the animation work). It registers the one
-- AnimHooks handler; without it the procedural stand-ins play.
local animDriver = ReplicatedStorage:WaitForChild("Shared"):FindFirstChild("AnimDriver")
if animDriver and animDriver:IsA("ModuleScript") then
	local ok, problem = pcall(function()
		(require(animDriver) :: any).startServer()
	end)
	if not ok then
		warn("[GoR] AnimDriver did not start: " .. tostring(problem))
	end
end

Duel.start()
