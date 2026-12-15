--!strict
--[[
	HuntArmPose

	Poses the local character's right arm from code for the gun toss
	(HuntEntryController): raised `shoulder` degrees forward through the
	shoulder (0 hanging at the side, 180 straight up) with the elbow bent
	`elbow` degrees (0 straight; R6 has no elbow) and the waist turned back
	square to the legs (the rifle hold twists it, which would throw the
	raised arm out to the side), blended over whatever
	the gun's hold animation is doing by `weight` (0 = the animation alone,
	1 = the code pose alone). It writes the shoulder joint's Transform every
	PreSimulation (the elbow too), after the Animator has written its own, so it wins without
	stopping the hold animation, and the arm falls back into that hold the
	moment the weight reaches 0.

	Local only: other players keep seeing the plain hold pose, which is fine
	for a cutscene only the shooter watches.

	Reads from the character: RightUpperArm.RightShoulder,
	RightLowerArm.RightElbow and UpperTorso.Waist (R15) or Torso["Right Shoulder"] (R6), either a Motor6D or, on rigs with Roblox's
	upgraded avatar joints, an AnimationConstraint (both animate through
	Transform).
]]

--//Services
local RunService = game:GetService("RunService")

local HuntArmPose = {}

-- Both animate through Transform; upgraded avatar joints are AnimationConstraints.
type Joint = Motor6D | AnimationConstraint

local shoulder: Joint? = nil
local elbow: Joint? = nil
local waist: Joint? = nil
-- The joint-space axis that raises the arm (and bends the elbow) forward on this rig.
local raiseAxis = Vector3.xAxis
local shoulderAngle = 0
local elbowAngle = 0
local weight = 0
local connection: RBXScriptConnection? = nil

-- The right shoulder joint and the axis its Transform turns about to raise
-- the arm forward: R15's joint frame matches the torso's, R6's is turned a
-- quarter about Y so its Z axis points out to the side.
local function AsJoint(instance: Instance?): Joint?
	if instance and (instance:IsA("Motor6D") or instance:IsA("AnimationConstraint")) then
		return instance :: any
	end
	return nil
end

local function FindShoulder(character: Model): (Joint?, Vector3)
	local upperArm = character:FindFirstChild("RightUpperArm")
	local r15 = AsJoint(upperArm and upperArm:FindFirstChild("RightShoulder"))
	if r15 then
		return r15, Vector3.xAxis
	end
	local torso = character:FindFirstChild("Torso")
	local r6 = AsJoint(torso and torso:FindFirstChild("Right Shoulder"))
	if r6 then
		return r6, Vector3.zAxis
	end
	return nil, Vector3.xAxis
end

-- Turns `joint` `degrees` about the raise axis, `weight` of the way over
-- what the Animator gave it this frame.
local function Pose(joint: Joint?, degrees: number)
	if not joint or joint.Parent == nil then
		return
	end
	local animated = joint.Transform
	local posed = CFrame.new(animated.Position) * CFrame.fromAxisAngle(raiseAxis, math.rad(degrees))
	joint.Transform = animated:Lerp(posed, math.clamp(weight, 0, 1))
end

local function Apply()
	if weight <= 0 then
		return
	end
	Pose(shoulder, shoulderAngle)
	Pose(elbow, elbowAngle)
	Pose(waist, 0)
end

-- Starts posing `character`'s arm (weight 0 until Set says otherwise).
-- Returns false on a rig with no right shoulder joint.
function HuntArmPose.Begin(character: Model): boolean
	HuntArmPose.Stop()
	local joint, axis = FindShoulder(character)
	if not joint then
		return false
	end
	shoulder, raiseAxis = joint, axis
	local lowerArm = character:FindFirstChild("RightLowerArm")
	elbow = AsJoint(lowerArm and lowerArm:FindFirstChild("RightElbow"))
	local upperTorso = character:FindFirstChild("UpperTorso")
	waist = AsJoint(upperTorso and upperTorso:FindFirstChild("Waist"))
	shoulderAngle, elbowAngle, weight = 0, 0, 0
	connection = RunService.PreSimulation:Connect(Apply)
	return true
end

-- The pose from this frame on: the arm raised `newShoulder` degrees, the
-- elbow bent `newElbow`, `newWeight` of the way over the animation.
function HuntArmPose.Set(newShoulder: number, newElbow: number, newWeight: number)
	shoulderAngle, elbowAngle, weight = newShoulder, newElbow, newWeight
end

-- Hands the arm back to the animation.
function HuntArmPose.Stop()
	if connection then
		connection:Disconnect()
		connection = nil
	end
	-- The Animator rewrites a joint it animates next frame anyway; this only
	-- matters if nothing animates the shoulder, which would keep the pose.
	for _, joint in { shoulder, elbow, waist } do
		if joint and joint.Parent then
			joint.Transform = CFrame.identity
		end
	end
	shoulder, elbow, waist = nil, nil, nil
	shoulderAngle, elbowAngle, weight = 0, 0, 0
end

return HuntArmPose
