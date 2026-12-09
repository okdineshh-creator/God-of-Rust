--!strict
-- The two remotes. The server creates them; the client waits for them.
-- Action (client -> server): (kind: string, data: table)
-- Combat (server -> client): (event: string, data: table)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Deflect = require(script.Parent:WaitForChild("Combat"):WaitForChild("Deflect"))

local Net = {}

function Net.get(): (RemoteEvent, RemoteEvent)
	local folder = ReplicatedStorage:FindFirstChild("Remotes")
	if RunService:IsServer() and not folder then
		local f = Instance.new("Folder")
		f.Name = "Remotes"
		for _, name in { "Action", "Combat" } do
			local remote = Instance.new("RemoteEvent")
			remote.Name = name
			remote.Parent = f
		end
		f.Parent = ReplicatedStorage
		folder = f
	end
	local f = folder or ReplicatedStorage:WaitForChild("Remotes")
	return f:WaitForChild("Action") :: RemoteEvent, f:WaitForChild("Combat") :: RemoteEvent
end

-- Deflect window after empty taps; shared so client and server agree.
function Net.deflectWindow(config: any, whiffStacks: number): number
	return Deflect.window(config.Deflect, whiffStacks)
end

return Net
