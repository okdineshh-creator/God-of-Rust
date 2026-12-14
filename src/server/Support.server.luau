--!strict
-- No shop calls, remote, or data writes in local preview. No pass grants
-- combat advantages, blocks a story beat or changes an encounter.
local Players = game:GetService("Players")
local Market = game:GetService("MarketplaceService")
local RS = game:GetService("ReplicatedStorage")
local Config = require(RS:WaitForChild("Shared"):WaitForChild("SupportConfig"))
local passes = Config.Passes
if game:GetService("RunService"):IsStudio() or game.GameId == 0
	or not Config.configured(passes.Pro, passes.Ultra) then
	RS:SetAttribute("GOR_SupportLive",false)
	return
end

local action = Instance.new("RemoteEvent")
action.Name = "ForgeSupport"
local sessions: {[Player]: {busy: boolean, again: boolean, nextAction: number, nextVote: number, loaded: boolean}} = {}
local function wishes()
	return game:GetService("DataStoreService"):GetDataStore("ForgeWishes_v1")
end

-- Even if both passes are owned, Ultra includes Pro. Recheck on access
-- and never take a client attribute or purchase callback as proof.
local function verify(player: Player): string
	for _, tier in {"Ultra","Pro"} do
		local id = if tier == "Ultra" then passes.Ultra else passes.Pro
		if Market:UserOwnsGamePassAsync(player.UserId,id) then return tier end
	end
	return "Free"
end

local function displayVotes(player: Player, data: any)
	if type(data) ~= "table" then return end
	for _, chapter in {"II","III"} do
		local choice = data[chapter]
		if type(choice) == "string" and Config.canVote("Ultra",chapter,choice) then
			player:SetAttribute("GOR_Vote"..chapter,choice)
		end
	end
end

local function check(player: Player, op: string, value: string)
	local state = sessions[player]
	if not state then return end
	if state.busy then
		if op == "Refresh" then state.again = true end
		return
	end
	state.busy = true
	local verified, result = pcall(verify,player)
	if sessions[player] ~= state then return end
	local tier = if verified then result else "Free"
	player:SetAttribute("GOR_Member",tier)
	player:SetAttribute("GOR_Checked",verified)
	if tier == "Free" then
		player:SetAttribute("GOR_Skin","Default")
	elseif op == "Skin" and Config.canEquip(tier,value) then
		player:SetAttribute("GOR_Skin",value)
	end

	-- A feedback record holds only the two selected options. It grants
	-- nothing and can never stand in for a membership check.
	if tier == "Ultra" then
		local key = "v1_" .. tostring(player.UserId)
		local vote = Config.canVote(tier,op,value)
		if vote and os.clock() < state.nextVote then
			player:SetAttribute("GOR_WishState","Cooldown")
		elseif vote then
			state.nextVote = os.clock()+1.5
			player:SetAttribute("GOR_WishState","Saving")
			local ok, data = pcall(function()
				return wishes():UpdateAsync(key,function(previous)
					local row: {[string]: string} = if type(previous)=="table" then previous :: any else {}
					row[op] = value
					return row,{player.UserId},nil
				end)
			end)
			if sessions[player] ~= state then return end
			if ok then
				displayVotes(player,data)
				state.loaded = true
			end
			player:SetAttribute("GOR_WishState",if ok then "Saved" else "Failed")
		elseif not state.loaded then
			local ok, data = pcall(function() return wishes():GetAsync(key) end)
			if sessions[player] ~= state then return end
			if ok then
				displayVotes(player,data)
				state.loaded = true
			end
		end
	end
	state.busy = false
	if state.again then
		state.again = false
		task.defer(check,player,"Refresh","")
	end
end

local function join(player: Player)
	if sessions[player] then return end
	sessions[player] = {busy=false, again=false, nextAction=0, nextVote=0, loaded=false}
	player:SetAttribute("GOR_Skin","Default")
	task.spawn(check,player,"Refresh","")
	-- Free trials and refunds can change access without a purchase event.
	task.spawn(function()
		while player.Parent == Players do
			task.wait(60)
			if sessions[player] and player:GetAttribute("GOR_Member") ~= "Free" then
				check(player,"Refresh","")
			end
		end
	end)
end
Players.PlayerAdded:Connect(join)
Players.PlayerRemoving:Connect(function(player) sessions[player]=nil end)
for _, player in Players:GetPlayers() do join(player) end
Market.PromptGamePassPurchaseFinished:Connect(function(player,id,ok)
	if ok and (id == passes.Pro or id == passes.Ultra) then check(player,"Refresh","") end
end)
action.OnServerEvent:Connect(function(player,op,value)
	local state = sessions[player]
	if not state or state.busy or os.clock() < state.nextAction then return end
	if type(op)~="string" or type(value)~="string" or #op > 8 or #value > 24 then return end
	if op ~= "Refresh" and op ~= "Skin" and op ~= "II" and op ~= "III" then return end
	state.nextAction = os.clock() + .3
	check(player,op,value)
end)
action.Parent = RS
RS:SetAttribute("GOR_SupportLive",true)
