--!strict
--[[
	TrainingShotsController

	What the player sees while training on their dummy: they shoot it over
	and over. Each shot fires the gun (HeldGunController.Fire: the shoot
	animation, which replicates so everyone sees it, and the muzzle flash),
	plays a quieter bang, bursts TrainingConfig.HIT_VFX on the dummy and
	squashes it a little, springing back. The dummy's level sets the pace
	(Levels[level].ShotsPerSecond) and the x2 boost doubles it. The Range
	itself comes from the server (TrainingService); this is only the look.

	The Leave button (Main.Frames.TrainingLeave) shows while training and
	steps off (Training.RequestLeave); jumping does too.

	Reads PlayerData.OnTraining, TrainingX2Active and TrainingLevel, and the
	dummy model from TrainingController.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local TrainingConfig = require(ReplicatedStorage.Shared.Configs.TrainingConfig)

--//Packages
local ModelSquash = require(ReplicatedStorage.Shared.Packages.ModelSquash)
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local VFXUtils = require(ReplicatedStorage.Shared.Packages.VFXUtils)

--//Controllers
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local HeldGunController = require(script.Parent.Parent.Guns.HeldGunController)
local TrainingController = require(script.Parent.Parent.Plot.TrainingController)
local UIRef = require(script.Parent.Parent.UI.UIRef)

--//Modules
local HuntSounds = require(script.Parent.Parent.Hunt.HuntSounds)

local localPlayer = Players.LocalPlayer
local X2Boost = TrainingConfig.X2Boost

local TrainingShotsController = {}

local onTraining: BoolValue
local x2Active: BoolValue
-- Bumped on every start and stop, so a shooting loop from an earlier session
-- ends instead of running alongside the next one.
local session = 0
-- The dummy's squash in progress: its rest shape and pivot, and when it was hit.
local squash: { Shape: ModelSquash.Rest, Pivot: CFrame, HitAt: number }? = nil

local function SecondsPerShot(): number
	local level = PlayerDataClient.Get("TrainingLevel") or 1
	local config = TrainingConfig.Levels[level] or TrainingConfig.Levels[1]
	local multiplier = if x2Active.Value then X2Boost.MULTIPLIER else 1
	return 1 / (config.ShotsPerSecond * multiplier)
end

local function SettleDummy()
	if squash then
		ModelSquash.Apply(squash.Shape, squash.Pivot, Vector3.yAxis, 0)
		squash = nil
	end
end

local function HitDummy(dummy: Model)
	local vfx = ReplicatedStorage.Shared.Assets:FindFirstChild("VFX")
	local template = vfx and vfx:FindFirstChild(TrainingConfig.HIT_VFX)
	if template and template:IsA("Attachment") then
		local boundingBox = dummy:GetBoundingBox()
		VFXUtils.Burst(template, CFrame.new(boundingBox.Position))
	end
	-- A hit mid-spring restarts it from the rest shape captured on the first;
	-- a swapped dummy (an upgrade) gets its own.
	if squash and squash.Shape.Model == dummy then
		squash.HitAt = os.clock()
		return
	end
	SettleDummy()
	squash = { Shape = ModelSquash.Capture(dummy), Pivot = dummy:GetPivot(), HitAt = os.clock() }
end

-- The dummy springing back from its last hit, every frame.
local function UpdateSquash()
	local current = squash
	if not current then
		return
	end
	if not current.Shape.Model.Parent then
		squash = nil
		return
	end
	local elapsed = os.clock() - current.HitAt
	if elapsed >= TrainingConfig.HIT_SETTLE_TIME then
		SettleDummy()
		return
	end
	local amount = ModelSquash.Spring(TrainingConfig.HIT_SQUASH, elapsed, TrainingConfig.HIT_SPRING, TrainingConfig.HIT_DAMPING)
	ModelSquash.Apply(current.Shape, current.Pivot, Vector3.yAxis, amount)
end

local function Shoot()
	local character = localPlayer.Character
	if not character then
		return
	end
	HeldGunController.Fire(character)
	HuntSounds.Play(TrainingConfig.SHOT_SOUND, nil, TrainingConfig.SHOT_VOLUME)
	local dummy = TrainingController.GetTrainingModel()
	if dummy then
		HitDummy(dummy)
	end
end

local function ShootWhileTraining(mySession: number)
	while session == mySession and onTraining.Value do
		Shoot()
		task.wait(SecondsPerShot())
	end
end

local function OnTrainingChanged(leaveButton: GuiObject)
	session += 1
	leaveButton.Visible = onTraining.Value
	if onTraining.Value then
		task.spawn(ShootWhileTraining, session)
	else
		SettleDummy()
	end
end

function TrainingShotsController.Start()
	onTraining = PlayerDataClient.Await(X2Boost.ON_TRAINING_VALUE) :: BoolValue
	x2Active = PlayerDataClient.Await(X2Boost.X2_ACTIVE_VALUE) :: BoolValue
	local leaveButton = UIRef.Await({ "Main", "Frames", "TrainingLeave" }) :: GuiButton
	leaveButton.Visible = false
	leaveButton.Activated:Connect(function()
		HuntSounds.Play(TrainingConfig.LEAVE_SOUND)
		Net:RemoteEvent(RemoteConfig.Training.RequestLeave.Name):FireServer()
	end)

	onTraining.Changed:Connect(function()
		OnTrainingChanged(leaveButton)
	end)
	RunService.RenderStepped:Connect(UpdateSquash)
	if onTraining.Value then
		OnTrainingChanged(leaveButton)
	end
end

return TrainingShotsController
