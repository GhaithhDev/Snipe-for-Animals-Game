--[[
	HuntStance

	The kneeling stance on the shooting line: down on one knee, both hands on
	the gun, breathing while it aims and kicking back on the shot. Poses the
	joints directly every frame (Guns/GunPoseSolver) while the root stays
	anchored on the line; the planted foot is matched to the avatar's own
	proportions. Only this client sees it. R15 only; any other rig just stands.

	The gun held is the character's GunsConfig.HELD_MODEL_NAME model. The
	pose's angles and offsets were tuned by eye and live here.
]]

local RunService = game:GetService("RunService")
local Guns = require(game.ReplicatedStorage.Shared.Configs.GunsConfig)
local solver = require(script.Parent.Parent.Guns.GunPoseSolver)
local apply, arm = solver.apply, solver.arm
local Pose = {}
local connection, rig, weapon
local fired = -math.huge
local targetPoint

-- The leg joints' kneeling transforms, the lower torso they carry and how far
-- it drops; nil if the rig is missing one.
local function kneel(r,root,humanoid,character)
	for _,name in {"Root","LeftHip","LeftKnee","LeftAnkle","RightHip","RightKnee","RightAnkle"} do
		r[name]=solver.joint(character,name)
		if not r[name] then return end
	end
	local legs={}
	local function segment(name, parent, angle)
		local j=r[name]
		legs[name]=CFrame.Angles(math.rad(angle),0,0)
		return parent*j.a*legs[name]*j.b:Inverse()
	end
	local lower=r.Root.a*r.Root.b:Inverse()
	local floor=-humanoid.HipHeight-root.Size.Y/2
	local function sole(side,hip,knee,ankle)
		local thigh=segment(side.."Hip",lower,hip)
		local shin=segment(side.."Knee",thigh,knee)
		local foot=segment(side.."Ankle",shin,ankle)
		local size=character[side.."Foot"].Size
		return foot.Y-(math.abs(foot.UpVector.Y)*size.Y+math.abs(foot.LookVector.Y)*size.Z+math.abs(foot.RightVector.Y)*size.X)/2
	end
	-- Match the planted foot to the back toes for different avatar proportions.
	local back=sole("Right",3,-95,27)
	local lo,hi=35,105
	for _=1,10 do
		local angle=(lo+hi)/2
		if sole("Left",angle,-angle-6,6)<back then lo=angle else hi=angle end
	end
	local drop=math.min(0,floor-back)
	legs.Root=r.Root.a:Inverse()*CFrame.new(0,drop,0)*r.Root.a
	return legs,CFrame.new(0,drop,0)*lower,drop
end

-- Stands back up.
function Pose.Stop()
	if connection then connection:Disconnect() connection=nil end
	if rig then
		for _,j in rig do
			if j.motor.Parent then j.motor.Transform=j.original end
		end
	end
	rig,weapon,targetPoint=nil,nil,nil
	fired=-math.huge
end
-- Swings the gun onto `point` and kicks it back.
function Pose.Fire(point: Vector3)
	targetPoint=point
	fired=os.clock()
end
-- Back to breathing along the valley, after a shot the server refused.
function Pose.Relax()
	targetPoint=nil
end
-- Kneels and holds the stance until Stop.
function Pose.Begin(character: Model, root: BasePart, humanoid: Humanoid)
	Pose.Stop()
	local r=solver.bind(character)
	local grip=character:FindFirstChild("RightGripAttachment",true)
	if not (r and grip) then return end
	local legs,lower,drop=kneel(r,root,humanoid,character)
	if not legs then return end
	for _,j in r do j.original=j.motor.Transform end
	rig=r
	local start=os.clock()
	local style,offset,length,barrel
	connection=RunService.PreSimulation:Connect(function()
		local gun=character:FindFirstChild(Guns.HELD_MODEL_NAME)
		if not gun or not gun.PrimaryPart or gun:GetAttribute(Guns.HIDDEN_ATTRIBUTE) or not root.Parent then return end
		if gun~=weapon then
			local muzzle=gun:FindFirstChild(Guns.MUZZLE_NAME,true)
			if not muzzle then return end
			local _,config=Guns.Resolve(gun:GetAttribute(Guns.GUN_ATTRIBUTE))
			local p=gun.PrimaryPart.CFrame:PointToObjectSpace(muzzle.WorldPosition)
			length,barrel=p.Y,p.Z
			style=config.Animations
			offset=(grip.CFrame*(config.Grip or Guns.DEFAULT_GRIP)):Inverse()
			if not weapon then start=os.clock() end
			weapon=gun
		end
		local now=os.clock()
		local t=now-start
		local blend=math.clamp(t/.16,0,1)
		blend=blend*blend*(3-2*blend)
		for name,cf in legs do apply(r[name],cf,blend) end
		local breath=math.sin(t*1.85)
		local pistol=style=="Pistol"
		local heavy=style=="Shotgun"
		local u=math.min(1,(now-fired)/.42)
		local kick=math.sin(u*math.pi)*math.exp(-5*u)*4.55
		local settle=math.sin(math.pi*math.clamp((u-.48)/.52,0,1))
		local yaw=pistol and -.18 or -.46
		local lean=CFrame.Angles(-.16+.01*breath+.085*kick,yaw,-.035)
		apply(r.Waist,lean,blend)
		apply(r.Neck,CFrame.Angles(.095-.03*kick,-yaw*.92,-.11),blend)
		local torso=lower*r.Waist.a*lean*r.Waist.b:Inverse()
		local anchor=Vector3.new(pistol and .2 or .43,drop+.79-barrel+.022*breath,pistol and -1.5 or -1.02)
		local aim=if targetPoint then root.CFrame:PointToObjectSpace(targetPoint) else anchor+Vector3.new(.055*math.sin(t*1.23),barrel+.05*breath,-20)
		local goal=aim-anchor-Vector3.yAxis*barrel
		if goal.Magnitude<.1 then return end
		local aimFrame=CFrame.lookAt(anchor,anchor+goal)
		local lift=math.rad((pistol and 11 or heavy and 8 or 5)*kick-1.15*settle-14*(1-blend))
		local pose=aimFrame*CFrame.new(0,.045*kick,kick*(heavy and .26 or .16))*CFrame.Angles(lift,0,-.025*kick)
		local handle=pose*CFrame.Angles(-math.pi/2,0,0)
		local right=handle*offset
		local forward=math.clamp(length*.34,.72,1.12)
		local support=if pistol then right*CFrame.new(-.43,-.09,.04) else pose*CFrame.new(-.22,barrel-.37,-forward+.13*settle)*CFrame.Angles(math.pi/2,-.2,-.5)
		arm(r,"Right",torso,right,1,blend)
		arm(r,"Left",torso,support,-1,blend)
	end)
end
return Pose
