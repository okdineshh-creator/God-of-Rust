--!strict
-- Thin shafts aligned to the same local lights as the pools on the floor.
local V,C,R=Vector3.new,CFrame.new,Color3.fromRGB
return function(parent: Model,grove: boolean)
	local random=Random.new(881)
	local function socket(at: CFrame,size: Vector3): Part
		local p=Instance.new("Part")
		p.Name,p.Size,p.CFrame="Air",size,at
		p.Anchored,p.CanQuery,p.CanTouch,p.CanCollide,p.CastShadow,p.Transparency=true,false,false,false,false,1
		p.Parent=parent
		return p
	end
	local function shaft(high: Vector3,low: Vector3,radius: number,tint: Color3)
		local p=socket(CFrame.lookAt(high,low),V(.1,.1,.1))
		local light=Instance.new("SpotLight")
		light.Face,light.Range,light.Brightness=Enum.NormalId.Front,58,if grove then 2.5 else 3.15
		light.Angle,light.Color,light.Shadows,light.Parent=38,tint,true,p
		for i=1,if grove then 3 else 5 do
			local top=Instance.new("Attachment")
			top.Position,top.Parent=V(random:NextNumber(-1,1),0,0),p
			local bottom=Instance.new("Attachment")
			bottom.Parent=p
			bottom.WorldPosition=low+V(random:NextNumber(-2,2),0,random:NextNumber(-2,2))
			local beam=Instance.new("Beam")
			beam.Attachment0,beam.Attachment1=top,bottom
			beam.LightEmission,beam.LightInfluence,beam.Color=.76,.24,ColorSequence.new(tint)
			beam.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(.35,.971),
				NumberSequenceKeypoint.new(.73,.982),NumberSequenceKeypoint.new(1,1)})
			beam.Width0,beam.Width1,beam.FaceCamera,beam.Parent=radius*i*(if grove then .3 else .19),radius*i*(if grove then .7 else .44),true,p
		end
		local motes=Instance.new("ParticleEmitter")
		motes.Texture="rbxasset://textures/particles/sparkles_main.dds"
		motes.Color=ColorSequence.new(tint)
		motes.Speed,motes.Lifetime,motes.Rate=NumberRange.new(.35,.97),NumberRange.new(5,8),if grove then 7 else 11
		motes.EmissionDirection,motes.SpreadAngle=Enum.NormalId.Bottom,Vector2.new(37,37)
		motes.Size,motes.Transparency=NumberSequence.new(.095,.034),NumberSequence.new(.45,1)
		motes.LightEmission,motes.Acceleration=.58,V(.1,-.18,.11)
		motes.Parent=socket(C(low+V(0,12,0)),V(radius*1.7,9,radius))
	end
	if grove then
		shaft(V(-23,32,-21),V(-5,0,-12),7,R(255,212,142))
		shaft(V(11,37,7),V(26,0,14),8,R(255,219,161))
	else
		shaft(V(-25,39,-17),V(-10,0,-9),6,R(169,212,255))
		shaft(V(6,38,8),V(17,0,18),4,R(168,214,255))
	end
	for _,node in parent:GetDescendants() do
		if node:IsA("Fire") and node.Parent and node.Parent:IsA("BasePart") then
			local p=Instance.new("ParticleEmitter")
			p.Texture="rbxasset://textures/particles/sparkles_main.dds"
			p.Color=ColorSequence.new(R(255,204,109),R(254,67,14))
			p.Size,p.Lifetime,p.Rate=NumberSequence.new(.15,.02),NumberRange.new(.8,2.2),if grove then 9 else 17
			p.Speed,p.Drag,p.Acceleration=NumberRange.new(2,6),.6,V(1.4,2,0)
			p.SpreadAngle,p.LightEmission,p.Parent=Vector2.new(26,26),1,node.Parent
		end
	end
end
