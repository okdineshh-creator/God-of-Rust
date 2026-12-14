--!strict
-- Published experiences alone may enable the optional shop. Use pass IDs,
-- never product IDs. Part I and its ending are independent of these settings.
local Config = {}
Config.Passes = { Pro = 0, Ultra = 0 }
Config.BasePrices = { Pro = 30, Ultra = 50 }
Config.Skins = {"Default", "Cinder", "Midnight", "Winter"}
Config.Ballot = {
	II = {"Drowned abbey", "Icebound pass", "Glass foundry"},
	III = {"A rival heir", "A lost city", "A broken oath"},
}

function Config.configured(pro: number, ultra: number): boolean
	return pro > 0 and ultra > 0 and pro % 1 == 0 and ultra % 1 == 0 and pro ~= ultra
end

function Config.canEquip(tier: string, value: string): boolean
	return (tier == "Pro" or tier == "Ultra") and table.find(Config.Skins, value) ~= nil
end

function Config.canVote(tier: string, chapter: string, value: string): boolean
	local options = if chapter == "II" then Config.Ballot.II elseif chapter == "III" then Config.Ballot.III else nil
	return tier == "Ultra" and options ~= nil and table.find(options, value) ~= nil
end

-- Retain every fabric, seam, texture and original color on the individual clone.
local clothing = {"Shawl","Shirt","TunicSkirt","ChestWrap","ArmWraps","Belt","Boots","Trousers"}
local colors: {[string]: {string}} = {
	Cinder = {"D5522A","3F322C","70271A","B2844E","B88563","633622","422E24","413333"},
	Midnight = {"204963","222633","273449","8B826C","637D86","3C3832","212021","242632"},
	Winter = {"D6CCB0","535E60","48615E","B69870","D3BE94","654F35","45392F","393D42"},
}
function Config.applySkin(model: Model, choice: any)
	local palette = if typeof(choice) == "string" then colors[choice] else nil
	for i, name in clothing do
		local part = model:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			local original = part:GetAttribute("ForgeOriginal")
			if palette then
				if original == nil then part:SetAttribute("ForgeOriginal", part.Color) end
				part.Color = Color3.fromHex(palette[i])
			elseif typeof(original) == "Color3" then
				part.Color = original
			end
		end
	end
end

return Config
