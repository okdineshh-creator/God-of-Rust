--!strict
-- The server owns both roots. Every move starts from the actual last frame,
-- including partial lifts, mid-stride entries and throws shortened by walls.
local Combat = game:GetService("ReplicatedStorage").Shared.Combat
local Brawl = require(Combat.Brawl)
local Motion = require(Combat.BrawlMotion)

local Puppet = {}
Puppet.__index = Puppet
local flat = Vector3.new(1,0,1)
local up = Vector3.yAxis

type Fields = {
	playerRoot: BasePart, bossRoot: BasePart, dir: Vector3,
	playerY: number, bossY: number, floor: number, walls: RaycastParams,
	p0: CFrame, b0: CFrame, p1: CFrame, b1: CFrame, initialGap: number,
	meter: number, lift: number, tip: number, arc: number, falling: boolean,
	t: number, duration: number, active: boolean,
}
export type Puppet = typeof(setmetatable({} :: Fields, Puppet))

function Puppet.new(player: BasePart, boss: BasePart, hum: Humanoid): Puppet
	local model = player.Parent
	local ph = model and model:FindFirstChildOfClass("Humanoid")
	local delta = (boss.Position-player.Position)*flat
	local dir = if delta.Magnitude > .01 then delta.Unit else player.CFrame.LookVector*flat
	local arena = workspace:FindFirstChild("Arena")
	local floor = arena and arena:FindFirstChild("Floor")
	-- Both Part 1 arenas are flat. Ignore the invisible spawn pad and dressing.
	local y = if floor and floor:IsA("BasePart") then floor.Position.Y+floor.Size.Y/2 else boss.Position.Y-hum.HipHeight-boss.Size.Y/2
	local walls = RaycastParams.new()
	walls.RespectCanCollide = true
	walls.FilterType = Enum.RaycastFilterType.Include
	walls.FilterDescendantsInstances = if arena then {arena} else {}
	local fields: Fields = {
		playerRoot=player, bossRoot=boss, dir=if dir.Magnitude > .01 then dir.Unit else Vector3.zAxis,
		playerY=if ph then y+ph.HipHeight+player.Size.Y/2 else player.Position.Y,
		bossY=y+hum.HipHeight+boss.Size.Y/2, floor=y, walls=walls,
		p0=player.CFrame, b0=boss.CFrame, p1=player.CFrame, b1=boss.CFrame, initialGap=delta.Magnitude,
		meter=0, lift=0, tip=0, arc=0, falling=false, t=1, duration=1, active=false,
	}
	return setmetatable(fields,Puppet)
end

function Puppet.Begin(self: Puppet)
	self.active = true
	for _, root in {self.playerRoot,self.bossRoot} do
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		root.Anchored = true
	end
end

local function room(self: Puppet, pos: Vector3, delta: Vector3, width: number): number
	if delta.Magnitude < .001 then return 0 end
	local center = pos*flat + up*(self.floor+3.35)
	local hit = workspace:Blockcast(CFrame.new(center),Vector3.new(width,6,width),delta,self.walls)
	return if hit then math.max(0,hit.Distance-.15) else delta.Magnitude
end

local function targets(self: Puppet, gap: number, share: number): (Vector3,Vector3)
	local p,b = self.p0.Position*flat, self.b0.Position*flat
	local change = (b-p):Dot(self.dir)-gap
	local dir = self.dir*math.sign(change)
	local distance = math.abs(change)
	local dp,db = Motion.split(distance,share,room(self,p,dir*distance,2.7),room(self,b,-dir*distance,3.4))
	return p+dir*dp+up*self.playerY, b-dir*db+up*self.bossY
end

function Puppet.Cut(self: Puppet, t: number)
	local p,b = targets(self,Motion.cutGap(self.initialGap,t),.43)
	local a = Motion.ease(t/.19)
	local recoil = Motion.ease((t-Motion.cutAt)/.06)*(1-Motion.ease((t-.61)/.29))
	self.playerRoot.CFrame = self.p0:Lerp(CFrame.lookAt(p,p+self.dir)*CFrame.Angles(.18*recoil,0,.12*recoil),a)
	self.bossRoot.CFrame = self.b0:Lerp(CFrame.lookAt(b,b-self.dir),a)
end

function Puppet.To(self: Puppet, pose: Brawl.Puppet?, anim: string?)
	if not pose then return end
	self.p0,self.b0 = self.playerRoot.CFrame,self.bossRoot.CFrame
	local gap = pose.Gap or ((self.b0.Position-self.p0.Position)*flat).Magnitude
	-- Leave space for the legs if Crone has no room for a step back.
	if pose.Floored then
		local clearance = self.bossY-self.floor+2.6
		gap = math.max(gap,clearance-room(self,self.p0.Position,-self.dir*clearance,2.7))
	end
	local p,b = targets(self,gap,if pose.Floored then .16 elseif anim=="Rise" then .9 else .64)
	local height = if pose.Floored then self.floor+self.bossRoot.Size.Z*.72-self.bossY else pose.Height or 0
	b += up*height
	self.p1 = CFrame.lookAt(p,p+self.dir)
	self.b1 = CFrame.lookAt(b,b-self.dir)*CFrame.Angles(math.rad(pose.Pitch or 0),0,0)
	self.lift,self.tip = pose.HeightByMeter or 0, pose.PitchByMeter or 0
	self.arc = if anim=="Rise" then 1.8 elseif anim=="ThrownOff" or anim=="ShakenOff" or anim=="Headbutt" then .7 else 0
	self.falling = pose.Floored == true
	self.meter,self.t,self.duration = 0,0,math.max(pose.Time or .2,.01)
end

-- Crone takes one step clear of the fallen body's feet. Do this within
-- the existing outro, after hit stop, while the corpse stays at impact.
function Puppet.Recover(self: Puppet, endGap: number)
	local player = self.playerRoot.CFrame
	local gap = (self.bossRoot.Position-player.Position):Dot(self.dir)
	local want = math.max(0, math.max(endGap,self.bossY-self.floor+2.6)-gap)
	local back = room(self,player.Position,-self.dir*want,2.7)
	self.p0,self.p1 = player,player-self.dir*back
	self.b0,self.b1 = self.bossRoot.CFrame,self.bossRoot.CFrame
	self.t,self.duration,self.falling = -.32,.62,false
	self.lift,self.tip,self.arc = 0,0,0
end

function Puppet.Step(self: Puppet, dt: number, meter: number)
	if not self.active or dt<=0 then return end
	self.t = math.min(1,self.t+dt/self.duration)
	self.meter += (math.clamp(meter,0,1)-self.meter)*(1-math.exp(-10*dt))
	local t = math.max(0,self.t)
	local a = Motion.ease(t)
	local arc = 4*t*(1-t)
	local p = self.p0:Lerp(self.p1,a)
	local b = self.b0:Lerp(self.b1,a)
	if self.falling then
		-- Accelerate vertically into contact while the body turns over.
		b += up*((self.b0.Y-self.b1.Y)*(a-t*t))
	end
	self.playerRoot.CFrame = (p+up*(self.arc*arc))*CFrame.Angles(self.arc*.24*arc,0,0)
	self.bossRoot.CFrame = (b+up*(self.lift*self.meter))*CFrame.Angles(math.rad(self.tip*self.meter),0,0)
end

-- No last-frame placement. A fallen boss stays anchored until the next reset.
function Puppet.End(self: Puppet, bossAlive: boolean)
	if not self.active then return end
	self.active = false
	for _,root in {self.playerRoot,self.bossRoot} do
		if root.Parent and (root==self.playerRoot or bossAlive) then
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
			root.Anchored = false
		end
	end
end

function Puppet.ContactPoint(self: Puppet): Vector3
	return self.playerRoot.Position:Lerp(self.bossRoot.Position,.5)+up*1.2
end

function Puppet.GroundPoint(self: Puppet, player: boolean?): Vector3
	return (if player then self.playerRoot else self.bossRoot).Position*flat + up*self.floor
end

return Puppet
