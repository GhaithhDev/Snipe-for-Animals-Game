--!strict
--[[
	TrainingDummyRun

	The dummy's run-out when training starts: it turns its back on the
	player, hops TrainingConfig.DUMMY_RUN.Distance studs away (rocking side
	to side on each hop) and turns round to face them again. Pure poses: the
	caller (TrainingShotsController) pivots the dummy every frame until
	DUMMY_RUN_TIME has passed, then leaves it at RunEnd.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local TrainingConfig = require(ReplicatedStorage.Shared.Configs.TrainingConfig)

local TrainingDummyRun = {}

local function Smooth(x: number): number
	return x * x * (3 - 2 * x)
end

-- A hop-shaped 0 -> 1 -> 0 arc over u in [0, 1].
local function Arc(u: number): number
	return 4 * u * (1 - u)
end

-- Where the dummy stands once the run-out is over, facing the player.
function TrainingDummyRun.RunEnd(rest: CFrame): CFrame
	return rest * CFrame.new(0, 0, TrainingConfig.DUMMY_RUN.Distance)
end

-- The dummy's CFrame `elapsed` seconds into the run-out from `rest`.
function TrainingDummyRun.Pose(rest: CFrame, elapsed: number): CFrame
	local motion = TrainingConfig.DUMMY_RUN
	local runTime = motion.Hops * motion.HopTime
	local yaw, lift, roll, distance = 0, 0, 0, 0
	if elapsed < motion.Turn then
		local u = elapsed / motion.Turn
		yaw = math.pi * Smooth(u)
		lift = motion.TurnLift * Arc(u)
	elseif elapsed < motion.Turn + runTime then
		local stride = (elapsed - motion.Turn) / motion.HopTime
		local index = math.floor(stride)
		local arc = Arc(stride - index)
		distance = motion.Distance * stride / motion.Hops
		lift = motion.Height * arc
		roll = math.rad(motion.HopRoll) * arc * (if index % 2 == 0 then 1 else -1)
		yaw = math.pi
	else
		local u = math.clamp((elapsed - motion.Turn - runTime) / motion.Turn, 0, 1)
		distance = motion.Distance
		yaw = math.pi * (1 + Smooth(u))
		lift = motion.TurnBackLift * Arc(u)
	end
	return rest * CFrame.new(0, lift, distance) * CFrame.Angles(0, yaw, roll)
end

return TrainingDummyRun
