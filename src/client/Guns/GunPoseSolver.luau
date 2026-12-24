--[[
	GunPoseSolver

	Poses an R15 body's joints by code so both hands land on a gun, for the
	hunt's stance (HuntStance) and the training pose (TrainingPose). A joint is
	{ motor, a, b }: the Motor6D or AnimationConstraint and its two attachment
	frames. Everything works in the root part's space.

	  joint  one named joint of a character, nil if it has none
	  bind   the upper body's joints, nil if the rig isn't R15
	  apply  blends a joint towards a transform, by weight
	  arm    bends one arm so its hand sits at `hand`
]]

local function joint(character, name)
	local j = character:FindFirstChild(name,true)
	if not j then return end
	if j:IsA("AnimationConstraint") and j.Attachment0 and j.Attachment1 then
		return {motor=j,a=j.Attachment0.CFrame,b=j.Attachment1.CFrame}
	elseif j:IsA("Motor6D") then
		return {motor=j,a=j.C0,b=j.C1}
	end
end
local function bind(c)
	local r = {}
	for _,name in {"Waist","Neck","RightShoulder","RightElbow","RightWrist","LeftShoulder","LeftElbow","LeftWrist"} do
		r[name]=joint(c,name)
		if not r[name] then return end
	end
	return r
end
local function apply(j,transform,weight)
	local m = j.motor
	if m.Parent then
		j.before=m.Transform
		m.Transform=j.before:Lerp(transform,weight)
	end
end
-- Map a bone's actual attachment axis onto the desired segment without rolling the sleeve.
local function basis(axis)
	local y = -axis.Unit
	local z = Vector3.xAxis:Cross(y)
	if z.Magnitude < .001 then z = Vector3.zAxis:Cross(y) end
	return CFrame.fromMatrix(Vector3.zero,y:Cross(z.Unit),y,z.Unit)
end
local function arm(r,side,torso,hand,sign,weight)
	local s,e,w = r[side.."Shoulder"],r[side.."Elbow"],r[side.."Wrist"]
	local shoulder=torso*s.a
	local upper=e.a.Position-s.b.Position
	local lower=w.a.Position-e.b.Position
	local a,b=upper.Magnitude,lower.Magnitude
	local delta=(hand*w.b).Position-shoulder.Position
	if math.min(a,b,delta.Magnitude)<.001 then return end
	local d=math.clamp(delta.Magnitude,math.abs(a-b)+.001,a+b-.001)
	local axis=delta.Unit
	local pole=Vector3.new(sign*.74,-1,.28)
	local bend=pole-axis*pole:Dot(axis)
	if bend.Magnitude<.001 then return end
	local along=(a*a-b*b+d*d)/(2*d)
	local first=axis*along+bend.Unit*math.sqrt(math.max(0,a*a-along*along))
	local second=axis*d-first
	local upperRot=basis(first)*basis(upper):Inverse()
	local lowerRot=basis(second)*basis(lower):Inverse()
	apply(s,shoulder.Rotation:Inverse()*upperRot*s.b.Rotation,weight)
	apply(e,(upperRot*e.a.Rotation):Inverse()*lowerRot*e.b.Rotation,weight)
	apply(w,(lowerRot*w.a.Rotation):Inverse()*hand.Rotation*w.b.Rotation,weight)
end
return {joint=joint, bind=bind, apply=apply, arm=arm}
