--!nocheck
-- Offline, isolated server exercise using stand-ins. No Roblox API or purchase.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local code = fs.readFile("src/server/Support.server.luau")
local function event()
	return {Connect=function(self,f) self.fire=f end}
end
local function attrs()
	return {SetAttribute=function(self,key,value) self[key]=value end,
		GetAttribute=function(self,key) return self[key] end}
end
local function harness(studio, configured)
	local config=luau.load(fs.readFile("src/shared/SupportConfig.luau"))()
	if configured then config.Passes={Pro=1,Ultra=2} end
	local t,access,store=10,{},{}
	local p=attrs()
	p.UserId=55
	local rs=attrs()
	function rs:WaitForChild() return self end
	local users={PlayerAdded=event(),PlayerRemoving=event(),GetPlayers=function() return {p} end}
	local market={PromptGamePassPurchaseFinished=event(),calls=0}
	function market:UserOwnsGamePassAsync(_,id)
		self.calls+=1
		if access.fail then error("offline") end
		return access[id]==true
	end
	local db={}
	function db:GetAsync(k) return store[k] end
	function db:UpdateAsync(k,fn)
		if access.saveFail then error("offline") end
		store[k]=fn(store[k])
		return store[k]
	end
	local remote={OnServerEvent=event()}
	local services={Players=users,ReplicatedStorage=rs,MarketplaceService=market,
		RunService={IsStudio=function() return studio end},
		DataStoreService={GetDataStore=function() return db end}}
	luau.load(code,{environment={
		game={GameId=1,GetService=function(_,name) return services[name] end},
		Instance={new=function() return remote end},
		task={spawn=function(f,...) f(...) end},
		os={clock=function() return t end},
		require=function() return config end,
	}})()
	local function act(op,value)
		t+=2
		remote.OnServerEvent.fire(p,op,value)
	end
	return act,access,store,p,rs,market
end
for _,flags in {{true,true},{false,false}} do
	local _,_,_,_,rs,market=harness(flags[1],flags[2])
	assert(rs.GOR_SupportLive==false and market.calls==0)
end
local act,access,store,p,rs,market=harness(false,true)
assert(rs.GOR_SupportLive and p.GOR_Member=="Free")
market.PromptGamePassPurchaseFinished.fire(p,2,true)
assert(p.GOR_Member=="Free")
act("Skin","Winter")
assert(p.GOR_Skin=="Default")
access[1]=true
act("Skin","Winter")
assert(p.GOR_Skin=="Winter" and p.GOR_Member=="Pro")
act("II","Glass foundry")
assert(next(store)==nil)
access[2]=true
act("II","unlisted")
assert(next(store)==nil and p.GOR_Member=="Ultra")
act("II","Glass foundry")
act("III","A rival heir")
act("II","Icebound pass")
local row=store.v1_55
assert(row.II=="Icebound pass" and row.III=="A rival heir")
access.saveFail=true
act("II","Glass foundry")
assert(row.II=="Icebound pass" and p.GOR_WishState=="Failed")
access.fail=true
act("Skin","Winter")
assert(p.GOR_Skin=="Default" and p.GOR_Member=="Free" and p.GOR_Checked==false)
print("Pass preview, permission, failure, skin and vote checks passed")
