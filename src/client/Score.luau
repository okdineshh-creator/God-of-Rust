--!strict
-- Two scores share this module. The streamed suite (shared/Music) plays when
-- its asset id is set and loads. Otherwise the original ostinatos play on the
-- five PSE effects already in Effects: no imported music or recording.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Music = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Music"))
local Score = {}
local bank = Instance.new("Folder")
bank.Name, bank.Parent = "IronAndAsh", SoundService
local output = Instance.new("AudioDeviceOutput")
output.Parent = bank
local function wire(a: Instance,b: Instance)
	local w=Instance.new("Wire")
	w.SourceInstance,w.TargetInstance,w.Parent=a,b,bank
end
local function voice(name: string,id: number,cut: number): AudioPlayer
	local p=Instance.new("AudioPlayer")
	p.Name,p.Asset,p.Parent=name,"rbxassetid://"..id,bank
	local f=Instance.new("AudioFilter")
	f.FilterType,f.Frequency,f.Parent=Enum.AudioFilterType.Lowpass12dB,cut,bank
	wire(p,f)
	wire(f,output)
	return p
end
local bass = voice("Floor",9114087861,290)
local skin = voice("Pulse",9113154271,830)
local bell = voice("Bell",9116670099,2150)
local answer = voice("Answer",9116670099,1750)
local blow = voice("Hammer",9116669675,3100)
local air = voice("Breath",9125959352,530)
local function note(p: AudioPlayer, pitch: number, volume: number)
	if not p.IsReady then return end
	p.TimePosition,p.PlaybackSpeed,p.Volume=0,pitch,volume
	p:Play()
end
local section, serial = "",0
local notes: {[string]: {number}} = {
	Ford={0,7,12,3,0,-5,7,3}, Embers={0,7,3,0}, LastToll={0,-2,1,-5,7,3,1,-2},
	Forge={0,7,3,-2}, Grell={0,3,7,1,0,-2,3,-5}, Vane={0,-5,1,7,3,1,-5,-2}
}
-- Streamed suite: two players on the same asset so regions can crossfade.
local decks: {AudioPlayer} = {}
local live = 0
if Music.SuiteId ~= 0 then
	for i=1,2 do
		local p=Instance.new("AudioPlayer")
		p.Name,p.Asset,p.Volume,p.Looping="Suite"..i,"rbxassetid://"..Music.SuiteId,0,true
		p.Parent=bank
		wire(p,output)
		decks[i]=p
	end
end
local function fade(p: AudioPlayer, volume: number, seconds: number, stop: boolean?)
	local tween=TweenService:Create(p,TweenInfo.new(seconds,Enum.EasingStyle.Sine,Enum.EasingDirection.InOut),{Volume=volume})
	tween:Play()
	if stop then
		tween.Completed:Once(function(state)
			if state==Enum.PlaybackState.Completed and p.Volume<=.001 then p:Stop() end
		end)
	end
end
-- Returns true when the suite took the section, false to use the ostinatos.
local function stream(name: string): boolean
	local first=decks[1]
	if not first or not first.IsReady then return false end
	local region=Music.Regions[Music.Sections[name] or ""]
	local old=decks[live]
	if old then fade(old,0,Music.Crossfade,true) end
	if not region then
		live=0
		return true
	end
	live=if live==1 then 2 else 1
	local p=decks[live]
	p:Stop()
	p.LoopRegion=NumberRange.new(region.LoopStart,region.LoopEnd)
	p.TimePosition=region.From
	p.Volume=0
	p:Play()
	fade(p,Music.Volume*region.Gain,Music.Crossfade)
	return true
end
function Score.set(name: string)
	if name == section then return end
	serial += 1
	section = name
	bank:SetAttribute("Section",name)
	local token = serial
	local phrase = notes[name]
	if stream(name) then
		bank:SetAttribute("Streamed",true)
		for _,p in {bass,skin,bell,answer,blow,air} do
			TweenService:Create(p,TweenInfo.new(.55),{Volume=0}):Play()
		end
		return
	end
	bank:SetAttribute("Streamed",false)
	local suite=decks[1]
	if suite and not suite.IsReady then
		-- The suite is still loading: hand over to it once it is ready.
		task.spawn(function()
			local waited=0
			while token==serial and not suite.IsReady and waited<20 do waited+=task.wait(.25) end
			if token==serial and suite.IsReady then
				section=""
				Score.set(name)
			end
		end)
	end
	if not phrase then
		for _,p in {bass,skin,bell,answer,blow,air} do
			TweenService:Create(p,TweenInfo.new(.55),{Volume=0}):Play()
		end
		return
	end
	local quiet = name == "Forge" or name=="Ford" or name=="Embers"
	local beat = if name=="Ford" then 1.06 elseif name=="LastToll" then .264 elseif quiet then .72 elseif name=="Grell" then .39 else .32
	task.spawn(function()
		local n=0
		local deadline=os.clock()
		while token == serial do
			local i=n%16
			if i%4==0 then
				local key=phrase[math.floor(n/4)%#phrase+1]
				note(if i%8==0 then bell else answer,(if quiet then .38 else .31)*2^(key/12),if quiet then .085 else .115)
			end
			if i==0 or i==8 then note(air,.31,if quiet then .082 else .14) end
			if (i==0 and name~="Ford") or (not quiet and (i==6 or i==10 or i==14)) then
				note(bass,if i==0 then .42 else .54,if quiet then .14 else .27)
			end
			if not quiet and (i==3 or i==7 or i==13 or (name=="Vane" and i==11)) then note(skin,.76,.095) end
			if not quiet and i==8 then note(blow,.49,.08) end
			n+=1
			deadline+=beat
			task.wait(math.max(.05,deadline-os.clock()))
			if os.clock()-deadline>beat then deadline=os.clock() end
		end
	end)
end
function Score.cue(name: string)
	if name=="Keys" then note(bell,1.65,.18)
		note(answer,1.34,.11)
	elseif name=="Lesson" then note(blow,.92,.28)
	elseif name=="Fire" then note(air,.62,.38)
	elseif name=="Stand" then note(skin,.65,.25)
	elseif name=="Gate" then note(bass,.49,.46) end
end
return Score
