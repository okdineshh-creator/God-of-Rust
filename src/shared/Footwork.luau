--!strict
-- A travelling plant followed by a shorter lifted recovery. Local velocity
-- sets the direction independently of facing, including during a retreat.
local Rig = require(script.Parent.Rig)
local Footwork = {}
local tau = 2*math.pi
local function leg(rig: Rig.Rig, side: string, sign: number, phase: number, amount: number,
	advance: number, lateral: number, stance: number, drop: number)
	local t = phase%1
	local swing = math.clamp((t-.56)/.44,0,1)
	local travel = if t < .56 then .5-t/.56 else -.5+swing*swing*(3-2*swing)
	local lift = math.sin(swing*math.pi)^2*amount
	-- Normalized to the leg length, so the taller opponent can take longer steps.
	local f = advance*travel + sign*.095*stance
	local x = lateral*travel + sign*(.035+.06*stance)
	local y = 1-drop-.165*lift
	local length = math.clamp(math.sqrt(f*f+x*x+y*y),.52,1)
	local half = math.acos(length)
	local pitch = math.atan2(f,y)
	local roll = math.atan2(x,y)
	rig:SetLeg(side.."Hip",CFrame.Angles(pitch+half,-sign*.09*stance,roll))
	rig:SetLeg(side.."Knee",CFrame.Angles(-2*half,0,0))
	rig:SetLeg(side.."Ankle",CFrame.Angles(half-pitch-.19*lift,0,-roll))
end
function Footwork.step(rig: Rig.Rig, root: BasePart, dt: number, phase: number, amount: number,
	speedLimit: number, stance: number, breath: number, action: number): (number,number)
	local velocity = root.CFrame:VectorToObjectSpace(root.AssemblyLinearVelocity)
	local speed = Vector2.new(velocity.X,velocity.Z).Magnitude
	local weight = math.clamp(speed/3.8,0,1)
	amount += (weight-amount)*(1-math.exp(-dt*15))
	local stride = math.clamp(speed/math.max(speedLimit,1),0,1)
	local span = .46+.43*stride
	local legLength = math.max(root.Size.Y*1.13,2.45)
	phase = (phase + dt*math.min(speed,speedLimit)*.56/(span*legLength))%1
	local lateral = velocity.X/math.max(speed,1)*amount*span*.76
	local advance = -velocity.Z/math.max(speed,1)*amount*span
	local shift = math.sin(phase*tau)*amount
	local drop = .012+.042*stance+(.035+.028*math.cos(phase*tau*2))*amount+.038*action
	leg(rig,"Right",1,phase,amount,advance,lateral,stance,drop)
	leg(rig,"Left",-1,phase+.5,amount,advance,lateral,stance,drop)
	local rise = .025*math.sin(breath)
	rig:SetLeg("Root",CFrame.new(.095*shift,-legLength*drop+rise,-.24*action)
		*CFrame.Angles(-.105*advance-.05*stance-.095*action,.115*shift-.14*stance+.2*action,-.05*shift-.06*lateral))
	return phase,amount
end
return Footwork
