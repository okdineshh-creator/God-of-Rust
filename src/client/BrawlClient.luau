--!strict
-- Client side of a rage brawl. The server (server/BrawlRunner) owns the
-- sequence and every verdict; this module shows each beat (prompt UI, impact
-- frames, Crone's stand-in poses and animation hooks) and sends the button
-- presses. The mash bar is predicted locally so it answers the press at once,
-- and is pulled toward the server's value as updates arrive.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnimHooks = require(Shared:WaitForChild("AnimHooks"))
local Catalog = require(Shared:WaitForChild("Bosses"):WaitForChild("Catalog"))
local Combat = Shared:WaitForChild("Combat")
local Brawl = require(Combat:WaitForChild("Brawl"))
local MashMeter = require(Combat:WaitForChild("MashMeter"))
local Poses = require(script.Parent.BrawlPoses)
local BrawlUI = require(script.Parent:WaitForChild("BrawlUI"))
local Effects = require(script.Parent:WaitForChild("Effects"))
local CameraRig = require(script.Parent:WaitForChild("CameraRig"))
local ImpactFx = require(script.Parent:WaitForChild("ImpactFx"))

local BrawlClient = {}
BrawlClient.active = false

export type Context = {
	ui: BrawlUI.BrawlUI,
	action: RemoteEvent,
	character: () -> Model?,
	boss: () -> Model?,
	popup: (text: string, color: Color3, size: number?) -> (),
	onBegin: () -> (),
	onEnd: (result: string) -> (),
}

local PROGRESS_HOOK_RATE = 10 -- meter-driven animation updates per second
local SERVER_PULL = 0.35 -- how far each server update pulls the predicted meter

local ctx: Context? = nil
local current: Brawl.Script? = nil
local stage: Brawl.Stage? = nil
local promptOpen = false
local meter: MashMeter.State? = nil
local timedSent = false
local hookTimer = 0

function BrawlClient.init(context: Context)
	ctx = context
end

-- Fire Crone's hook for this beat. True when a real animation took it.
local function hook(params: AnimHooks.Params): boolean
	local c, s, b = ctx, current, stage
	if not c or not s or not b then
		return false
	end
	params.other = c.boss()
	return AnimHooks.fire(c.character(), AnimHooks.brawl("Crone", s.Id, b.Id), params)
end

local handlers: { [string]: (c: Context, d: { [string]: any }) -> () } = {}

handlers.BrawlBegin = function(c, d)
	local def = if typeof(d.boss) == "string" then Catalog.get(d.boss) else nil
	current = if def and typeof(d.script) == "string" then def.Brawls[d.script] else nil
	stage = nil
	promptOpen = false
	meter = nil
	BrawlClient.active = true
	c.ui:letterbox(true)
	c.onBegin()
end

handlers.BrawlStage = function(c, d)
	local s = current
	local b = if s and typeof(d.stage) == "string" then s.Stages[d.stage] else nil
	stage = b
	promptOpen = false
	meter = nil
	timedSent = false
	if not b then
		c.ui:hidePrompt()
		return
	end
	if b.Id=="Opening" then c.ui:clearCallout() end
	c.ui:showLead(if b.Kind == "Auto" then "" else b.Label)
	local played = hook({ phase = "Intro", duration = b.Intro })
	Poses.play(c.character(),c.boss(),not played,d.fallback==true,b.Id,"Intro",b.Intro)
end

handlers.BrawlPrompt = function(c, d)
	local b = stage
	local action: Brawl.Action? = if b then b.Action else nil
	if not b or not action or b.Id ~= d.stage then
		return
	end
	promptOpen = true
	timedSent = false
	hookTimer = 0
	if b.Kind == "Mash" and b.Mash then
		local state = MashMeter.new(b.Mash)
		meter = state
		c.ui:showMash(b.Label, action, MashMeter.fraction(state))
	elseif b.Kind == "Timed" and b.Timed then
		local at = if typeof(d.at) == "number" then d.at else workspace:GetServerTimeNow()
		c.ui:showTimed(b.Label, action, at, b.Timed.At, b.Timed.Perfect)
	end
	local played = hook({ phase = "Prompt", speed = b.TimeScale or 1 })
	Poses.play(c.character(),c.boss(),not played,d.fallback==true,b.Id,"Prompt",if b.Timed then b.Timed.At else 1)
end

handlers.BrawlProgress = function(_c, d)
	local state = meter
	if state and typeof(d.f) == "number" then
		local server = math.clamp(d.f, 0, 1) * state.spec.Target
		state.value += (server - state.value) * SERVER_PULL
	end
end

handlers.BrawlResult = function(c, d)
	promptOpen = false
	meter = nil
	local verdict: string? = if typeof(d.verdict) == "string" then d.verdict else nil
	local b = stage
	if not b or b.Id ~= d.stage then return end
	c.ui:resolve(if b.Kind ~= "Auto" and b.Id ~= "Struggle" then verdict else nil)
	local anim: string? = if typeof(d.anim)=="string" then d.anim else nil
	local played = hook({phase="Result",verdict=verdict,anim=anim})
	Poses.play(c.character(),c.boss(),not played,d.fallback==true,b.Id,"Result",b.Outro,anim,d.travel)
	if anim=="Slam" or anim=="Falls" then Effects.play("SwingHeavy") end
end

handlers.BrawlContact = function(c,d)
	if not BrawlClient.active or not stage or stage.Id~=d.stage then return end
	local pos: Vector3? = if typeof(d.pos) == "Vector3" then d.pos else nil
	ImpactFx.play(if typeof(d.impact) == "string" then d.impact else nil, pos)
	CameraRig.strike(if d.anim=="Slam" or d.anim=="Falls" then 1 else .57, if d.anim=="Caught" then -1 else 1)
	local hurt = typeof(d.damage) == "number" and d.damage > 0
	if hurt then
		Effects.flash(Color3.fromRGB(150, 0, 0), 0.3, 0.3)
	end
	if typeof(d.popup) == "string" then
		c.popup(d.popup, if hurt then Color3.fromRGB(255, 90, 60) else Color3.fromRGB(255, 215, 150), 44)
	end
	if pos and (d.anim=="Caught" or d.anim=="CaughtLate" or d.anim=="Blocked" or d.anim=="Hit") then
		Effects.spark(pos,Color3.fromRGB(248,164,66),if d.anim=="Hit" then 8 else 31,1)
	end
end

handlers.BrawlEnd = function(c, d)
	BrawlClient.active = false
	promptOpen = false
	meter = nil
	stage = nil
	current = nil
	c.ui:hidePrompt()
	c.ui:letterbox(false)
	Poses.release()
	c.onEnd(if typeof(d.result) == "string" then d.result else "Break")
end

-- A Combat event. True when it belonged to the brawl.
function BrawlClient.handle(event: string, data: { [string]: any }): boolean
	local fn = handlers[event]
	local c = ctx
	if not fn or not c then
		return false
	end
	fn(c, data)
	return true
end

-- A button press while a brawl is running. True when the brawl took it
-- (the duel must not also act on it).
function BrawlClient.press(action: BrawlUI.Action): boolean
	local c = ctx
	if not BrawlClient.active or not c then
		return false
	end
	local b = stage
	if not promptOpen or not b or b.Action ~= action then
		return true
	end
	local state = meter
	if state then
		-- The local meter has the same press budget as the server's, so a
		-- press it refuses would be refused there too: do not send it. Only
		-- the server ends the prompt, so the local copy is never "finished".
		state.result = "Running"
		if MashMeter.press(state) then
			c.action:FireServer("Brawl", { a = action, t = workspace:GetServerTimeNow() })
			c.ui:press()
		end
	elseif not timedSent then
		timedSent = true
		c.action:FireServer("Brawl", { a = action, t = workspace:GetServerTimeNow() })
		c.ui:press()
	end
	return true
end

function BrawlClient.step(realDt: number)
	local c = ctx
	local state = meter
	if not c or not state or not promptOpen then
		return
	end
	state.result = "Running" -- the server decides when it is over
	MashMeter.step(state, realDt)
	local fraction = MashMeter.fraction(state)
	c.ui:setMeter(fraction)
	Poses.progress(fraction)
	hookTimer -= realDt
	if hookTimer <= 0 and AnimHooks.hasHandler() then
		hookTimer = 1 / PROGRESS_HOOK_RATE
		hook({ phase = "Progress", progress = fraction })
	end
end

-- The fight was reset under us.
function BrawlClient.reset()
	Poses.reset()
	local c = ctx
	local was = BrawlClient.active
	BrawlClient.active = false
	promptOpen = false
	meter = nil
	stage = nil
	current = nil
	if c then
		c.ui:hidePrompt()
		c.ui:letterbox(false)
		if was then
			c.onEnd("Break")
		end
	end
end

return BrawlClient
