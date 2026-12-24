--[[
	TrainingPose

	How the player holds and fires the gun at the training dummy: turned to
	the target, both hands on the gun, kicking back with each shot. Poses the
	joints directly every frame (Guns/GunPoseSolver), so the gun's own weld to
	the hand is left alone. R15 only; any other rig keeps its animations.

	The gun held is the character's GunsConfig.HELD_MODEL_NAME model. The
	pose's angles and offsets were tuned by eye and live here.
]]

local RunService = game:GetService("RunService")
local Guns = require(game.ReplicatedStorage.Shared.Configs.GunsConfig)
local Pose = {}
local connection, rig, weapon
local fired = -math.huge
local period = .5
local solver = require(script.Parent.Parent.Guns.GunPoseSolver)
local IdlePause = require(script.Parent.Parent.Animation.IdlePause)
local bind, apply, arm = solver.bind, solver.apply, solver.arm
-- Gives the avatar its idle animation back; nil while it isn't paused.
local resumeIdle: (() -> ())? = nil

-- Lets go of the body.
function Pose.Stop()
	if resumeIdle then
		resumeIdle()
		resumeIdle = nil
	end
	if connection then connection:Disconnect() connection=nil end
	if rig then
		for _,j in rig do
			if j.before and j.motor.Parent then j.motor.Transform=j.before end
		end
	end
	rig,weapon=nil,nil
	fired=-math.huge
end
-- Kicks the gun back; `interval` is the seconds until the next shot.
function Pose.Fire(interval: number)
	fired=os.clock()
	period=interval
end
-- Poses `character` aiming at `getTarget()` (its last spot while nil) until Stop.
function Pose.Begin(character: Model, getTarget: () -> Vector3?)
	Pose.Stop()
	local r=bind(character)
	local root=character.PrimaryPart
	local lower=character:FindFirstChild("LowerTorso")
	local grip=character:FindFirstChild("RightGripAttachment",true)
	if not (r and root and lower and grip) then return end
	resumeIdle = IdlePause.Pause(character)
	rig=r
	local start=os.clock()
	local aim=Vector3.new(0,.3,-18)
	local style,offset,length,barrel
	connection=RunService.PreSimulation:Connect(function(dt)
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
			weapon=gun
			start=os.clock()
		end
		local target=getTarget()
		local base=root.CFrame
		if target then aim=aim:Lerp(base:PointToObjectSpace(target),1-math.exp(-dt*18)) end
		local now=os.clock()
		local t=now-start
		local blend=math.clamp(t/.32,0,1)
		blend=blend*blend*(3-2*blend)
		local pistol=style=="Pistol"
		local heavy=style=="Shotgun"
		local duration=math.min(period*.91,heavy and .38 or .31)
		local u=math.min(1,(now-fired)/duration)
		local kick=math.sin(u*math.pi)*math.exp(-5*u)*4.55
		local settle=math.sin(math.pi*math.clamp((u-.48)/.52,0,1))
		local yaw=pistol and -.16 or -.42
		local lean=CFrame.Angles(-.12+.085*kick,yaw,-.035)
		apply(r.Waist,lean,blend)
		apply(r.Neck,CFrame.Angles(.075-.03*kick,-yaw*.88,-.075),blend)
		local torso=base:ToObjectSpace(lower.CFrame)*r.Waist.a*lean*r.Waist.b:Inverse()
		local anchor=Vector3.new(pistol and .22 or .48,.64-barrel,pistol and -1.53 or -1.05)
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
