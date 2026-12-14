--!strict
-- The title and chapter ending explicitly open this optional screen.
local RS = game:GetService("ReplicatedStorage")
local Market = game:GetService("MarketplaceService")
local Input = game:GetService("UserInputService")
local Gui = game:GetService("GuiService")
local player = game:GetService("Players").LocalPlayer
local Config = require(RS:WaitForChild("Shared"):WaitForChild("SupportConfig"))
local UIStyle = require(script.Parent:WaitForChild("UIStyle"))
local Support = {}
local current: ScreenGui? = nil
local rgb, xy = Color3.fromRGB, UDim2.fromOffset
local gold, ivory, muted = rgb(238,178,104), rgb(242,227,204), rgb(197,182,163)
local night, steel, copper = rgb(15,16,20), rgb(29,37,42), rgb(53,35,28)

function Support.isOpen(): boolean
	return current ~= nil
end

local function frame(parent: Instance, name: string, x: number, y: number, w: number, h: number, color: Color3): Frame
	local item = Instance.new("Frame")
	item.Name, item.Position, item.Size = name,xy(x,y),xy(w,h)
	item.BackgroundColor3, item.BorderSizePixel, item.Parent = color,0,parent
	return item
end

local function label(parent: Instance, text: string, x: number, y: number, w: number, h: number, size: number, color: Color3, serif: boolean?): TextLabel
	local item = Instance.new("TextLabel")
	item.BackgroundTransparency, item.Position, item.Size = 1,xy(x,y),xy(w,h)
	item.TextColor3, item.TextSize, item.Text = color,size,text
	item.TextXAlignment = Enum.TextXAlignment.Left
	item.FontFace = if serif then UIStyle.title() else UIStyle.label()
	item.TextWrapped, item.Parent = true,parent
	return item
end

local function button(parent: Instance, text: string, x: number, y: number, width: number, click: () -> ()): TextButton
	local item = Instance.new("TextButton")
	item.Name, item.Text = text,text
	item.Position, item.Size = xy(x,y),xy(width,54)
	item.BackgroundColor3, item.BorderSizePixel, item.TextColor3 = rgb(65,49,38),0,ivory
	item.FontFace, item.TextSize = UIStyle.label(Enum.FontWeight.Medium),18
	local edge = Instance.new("UIStroke")
	edge.Color,edge.Transparency,edge.ApplyStrokeMode,edge.Parent = gold,.55,Enum.ApplyStrokeMode.Border,item
	item.Activated:Connect(click)
	item.Parent = parent
	return item
end

function Support.open(onClose: (() -> ())?)
	if current then return end
	local gui = Instance.new("ScreenGui")
	current = gui
	gui.Name,gui.DisplayOrder,gui.ResetOnSpawn = "ForgeSupport",65,false
	gui.ScreenInsets, gui.ZIndexBehavior = Enum.ScreenInsets.DeviceSafeInsets,Enum.ZIndexBehavior.Sibling
	gui.Parent = player:WaitForChild("PlayerGui")
	local veil = frame(gui,"Shade",0,0,0,0,rgb(3,3,6))
	veil.BackgroundTransparency,veil.Active,veil.Size = .27,true,UDim2.fromScale(1,1)
	local panel = frame(veil,"Ledger",0,0,740,378,night)
	panel.AnchorPoint,panel.Position = Vector2.new(.5,.5),UDim2.fromScale(.5,.5)
	local scale = Instance.new("UIScale")
	scale.Parent = panel
	local function fit()
		local sz=veil.AbsoluteSize
		scale.Scale=math.clamp(math.min((sz.X-12)/740,(sz.Y-12)/378),.1,1.35)
	end
	veil:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
	frame(panel,"Rule",0,0,740,2,gold)
	local title=label(panel,"Keep the forge burning",24,10,525,48,39,ivory,true)
	local intro=label(panel,"",25,53,551,42,17,muted)
	local body=frame(panel,"Passes",0,103,740,220,night)
	local message=label(panel,"",25,328,694,43,16,gold)
	message.TextXAlignment=Enum.TextXAlignment.Center
	local connections: {RBXScriptConnection} = {}
	local prior=Gui.SelectedObject
	local page="Passes"
	local live=RS:GetAttribute("GOR_SupportLive")==true
	local busy=false
	local pending: number?=nil
	local nextVote=0
	local prices: {[string]: number}={}
	local checked: {[string]: boolean}={}
	local function request(op: string, value: string)
		local remote = RS:FindFirstChild("ForgeSupport")
		if remote and remote:IsA("RemoteEvent") then remote:FireServer(op,value) end
	end
	local function close()
		if current~=gui then return end
		current=nil
		for _,conn in connections do conn:Disconnect() end
		gui:Destroy()
		if prior and prior.Parent then Gui.SelectedObject=prior end
		if onClose then onClose() end
	end
	local render: () -> ()
	local function back()
		if page=="Passes" then close() else
			page="Passes"
			render()
		end
	end
	local exit=button(panel,"Return",581,22,135,back)
	local function offer(name: string, x: number, id: number, base: number, description: string, owned: boolean)
		local card=frame(body,name,x,0,337,220,if name=="Pro" then copper else steel)
		frame(card,"Inlay",0,0,337,2,if name=="Pro" then gold else rgb(149,180,190))
		label(card,name,18,9,160,47,35,ivory,true)
		local price=prices[name]
		local text=if owned then "ACTIVE" elseif not live then tostring(base).." Robux"
			elseif price then tostring(price).." Robux" else ""
		label(card,text,153,13,165,36,18,gold).TextXAlignment=Enum.TextXAlignment.Right
		label(card,description,18,52,301,85,18,ivory)
		local available=live and price~=nil and player:GetAttribute("GOR_Checked")==true and not busy
		local caption=if owned then (if name=="Pro" then "Choose outfit" else "Cast your votes")
			elseif not live then "Preview only"
			elseif player:GetAttribute("GOR_Checked")==false then "Retry verification"
			elseif checked[name] and not price then "Unavailable"
			elseif not available then "Checking…"
			elseif name=="Ultra" and player:GetAttribute("GOR_Member")=="Pro" then "Buy separately"
			else "Get "..name
		local choice=button(card,caption,17,148,303,function()
			if busy then return end
			if owned then
				page=if name=="Pro" then "Wardrobe" else "Wishes"
				render()
			elseif player:GetAttribute("GOR_Checked")==false then
				request("Refresh","")
			elseif available and current==gui then
				busy,pending=true,id
				local ok=pcall(function() Market:PromptGamePassPurchase(player,id) end)
				if not ok then
					busy,pending=false,nil
					message.Text="Roblox couldn’t open this purchase. Try again later."
				end
			end
		end)
		if not owned and not available and (not live or player:GetAttribute("GOR_Checked")~=false) then
			choice.Interactable,choice.Selectable,choice.BackgroundTransparency,choice.TextColor3=false,false,.8,muted
		end
	end
	render=function()
		if current~=gui then return end
		body:ClearAllChildren()
		local tier=player:GetAttribute("GOR_Member")
		local ultra=tier=="Ultra"
		local member=ultra or tier=="Pro"
		if not member or (page=="Wishes" and not ultra) then page="Passes" end
		exit.Text=if page=="Passes" then "Return" else "Back"
		if page=="Wardrobe" then
			title.Text="The dyer’s table"
			intro.Text="Choose Crone’s colors for this session."
			message.Text="A change of cloth leaves your strength untouched."
			for i,name in Config.Skins do
				local x=24+(i-1)*176
				local card=frame(body,name,x,0,164,219,steel)
				local dye=({rgb(132,49,32),rgb(213,82,42),rgb(32,73,99),rgb(214,204,176)})[i]
				local swatch=frame(card,"Cloth",54,27,56,56,dye)
				swatch.Rotation=45
				local shade=Instance.new("UIGradient")
				shade.Color,shade.Rotation,shade.Parent=ColorSequence.new(Color3.new(1,1,1),rgb(111,107,103)),20,swatch
				label(card,name,0,98,164,38,26,ivory,true).TextXAlignment=Enum.TextXAlignment.Center
				button(card,if player:GetAttribute("GOR_Skin")==name then "Equipped" else "Wear",10,149,144,function()
					request("Skin",name)
				end)
			end
		elseif page=="Wishes" then
			title.Text="The forge council"
			intro.Text="Pick a setting for Part II and a story for Part III. Votes guide development."
			local state=player:GetAttribute("GOR_WishState")
			message.Text=if state=="Saving" then "Saving your vote…" elseif state=="Failed" then "Save failed. Try again."
				elseif state=="Cooldown" then "Please wait a moment and choose again."
				elseif state=="Saved" then "Vote saved. Choose again to change it." else "One vote per chapter. You can change your mind."
			for i,chapter in {"II","III"} do
				local y=(i-1)*109
				label(body,"P A R T   "..chapter,25,y,220,31,15,gold)
				local options: {string}=if i==1 then Config.Ballot.II else Config.Ballot.III
				for j,option in options do
					local pick=button(body,option,24+(j-1)*234,y+37,222,function()
						if state=="Saving" or os.clock()<nextVote then
							message.Text="Please wait a moment and choose again."
							return
						end
						nextVote=os.clock()+1.6
						request(chapter,option)
					end)
					if player:GetAttribute("GOR_Vote"..chapter)==option then
						pick.TextColor3,pick.BackgroundColor3=night,gold
					end
				end
			end
		else
			title.Text="Keep the forge burning"
			intro.Text="The game is free. Each optional pass is a one-time purchase."
			offer("Pro",24,Config.Passes.Pro,Config.BasePrices.Pro,"All three outfit colors. Early access to Part II is planned when it’s ready.",member)
			offer("Ultra",379,Config.Passes.Ultra,Config.BasePrices.Ultra,"Everything in Pro, plus a vote on the next setting and story in Parts II and III.",ultra)
			message.Text=if not live then "Passes are unavailable in this build. Part II is still in development."
				elseif tier=="Pro" then "Ultra costs its full price. Your Pro purchase won’t be deducted."
				else "Part II is still in development. There is no release date yet."
		end
		if Input.PreferredInput==Enum.PreferredInput.Gamepad then Gui.SelectedObject=exit end
	end
	for _,attr in {"GOR_Checked","GOR_Member","GOR_Skin","GOR_WishState","GOR_VoteII","GOR_VoteIII"} do
		table.insert(connections,player:GetAttributeChangedSignal(attr):Connect(render))
	end
	table.insert(connections,Input.InputBegan:Connect(function(key,processed)
		if not processed and not busy and key.KeyCode==Enum.KeyCode.ButtonB then back() end
	end))
	render()
	if not live then return end
	request("Refresh","")
	table.insert(connections, Market.PromptGamePassPurchaseFinished:Connect(function(owner,id,_ok)
		if owner~=player or id~=pending then return end
		busy,pending=false,nil
		render()
	end))
	for _,name in {"Pro","Ultra"} do
		local id=if name=="Pro" then Config.Passes.Pro else Config.Passes.Ultra
		task.spawn(function()
			local ok,info=pcall(function() return Market:GetProductInfoAsync(id,Enum.InfoType.GamePass) end)
			checked[name]=true
			if ok and info.IsForSale and type(info.PriceInRobux)=="number" then prices[name]=info.PriceInRobux end
			render()
		end)
	end
end

return Support
