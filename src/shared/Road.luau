--!strict
-- River path after the Low Gate. Only the server can advance a crossing.
local Road = {}
export type Point = { x:number, z:number, range:number }
export type Beat = { point:Point, label:string, line:string?, speaker:string?, action:string, next:string, delay:number? }
Road.spawn = {x=-2,z=33}
Road.camp = {x=-11,z=17,range=5.5}
Road.boatman = {x=15,z=-17,range=7}
Road.shrine = {x=-7,z=-32,range=6}
Road.bridgeX = 6
Road.bridges = {-58,6,61}
Road.regions = {
    {x=-54,z=24,name="Bell Garden"},
    {x=-58,z=-25,name="Ember Mill"},
    {x=60,z=24,name="Pilgrim Court"},
    {x=60,z=-24,name="Fisher’s Watch"},
}
Road.seals = {
    {x=-94,z=-25,name="Ashen Pass"},
    {x=94,z=24,name="Salt Road"},
}
function Road.guardNear(x:number,y:number,z:number,bx:number,bz:number): boolean
    return y>-2 and y<10 and (x-bx)^2+(z-bz)^2<=23^2
end
function Road.inBounds(x:number,y:number,z:number): boolean
    return y>=-5 and math.abs(x)<=108 and math.abs(z)<=62
end
Road.beats = {
    Roam = {point=Road.boatman,label="Explore the ford or return to Orren",action="End your journey",next="End"},
	Camp = {point=Road.camp, label="Rest beside the fire", action="Sit", next="Rest"},
	Rest = {point=Road.camp, label="Health and flasks restored", speaker="CRONE",
		line="My hand still closes. That will have to do.", action="Stand", next="Find", delay=1.6},
	Find = {point=Road.boatman, label="Cross the river and find the ferryman", action="Speak", next="Toll"},
	Toll = {point=Road.boatman, label="The ferryman", speaker="ORREN",
		line="Hear those keys? One for every house he emptied.", action="Listen", next="Ask", delay=.38},
	Ask = {point=Road.boatman, label="The ferryman", speaker="CRONE",
		line="The man at the shrine. Haldor Vane?", action="Listen", next="Key", delay=.38},
	Key = {point=Road.boatman, label="The ferryman", speaker="ORREN",
		line="Aye. If you go up there… the little brass one is mine.", action="Take the path", next="Gate", delay=.38},
	Return = {point=Road.boatman, label="Return the brass key to Orren", action="Give the brass key", next="HandOver"},
	HandOver = {point=Road.boatman, label="The brass key", speaker="CRONE",
		line="The little one. Is this it?", action="Listen", next="Home", delay=1.1},
	Home = {point=Road.boatman, label="The brass key", speaker="ORREN",
		line="There’s a nick in the brass. My girl cut it there, trying to write her name.", action="Listen", next="Close", delay=.42},
	Close = {point=Road.boatman, label="The brass key", speaker="ORREN",
		line="She’ll be asleep by now. For once I won’t have to wake her.", action="Finish the chapter", next="End", delay=.42},
	Gate = {point=Road.shrine, label="Follow the lamps to the shrine", action="Enter Vane’s clearing", next="Vane"},
} :: {[string]: Beat}

function Road.canReach(beat:Beat, x:number, z:number): boolean
	local p = beat.point
	return (p.x-x)^2+(p.z-z)^2 <= p.range^2
end

function Road.advance(stage:string, requested:unknown, x:number, z:number, elapsed:number): string?
	local b = Road.beats[stage]
	if b and stage==requested and elapsed >= (b.delay or 0) and Road.canReach(b,x,z) then return b.next end
	return nil
end
return Road
