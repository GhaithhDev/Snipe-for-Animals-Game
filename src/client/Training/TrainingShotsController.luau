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

	Before the first shot the dummy runs out to its spot (TrainingDummyRun),
	and the server holds the first Range gain back for as long. While
	training the camera goes over the shoulder (TrainingCamera), the HUD
	clears down (TrainingHUD) and the progress panel shows
	(TrainingProgressPanel). Shots play into TrainingConfig.SOUND_GROUP,
	which the minigames mute while they're open.

	The Leave button (Main.Frames.TrainingLeave) shows with the progress
	panel and steps off (Training.RequestLeave); jumping does too.

	Reads PlayerData.OnTraining, TrainingX2Active and TrainingLevel, and the
	dummy model from TrainingController.
]]

--//Services
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local TrainingConfig = require(ReplicatedStorage.Shared.Configs.TrainingConfig)
local TutorialConfig = require(ReplicatedStorage.Shared.Configs.TutorialConfig)

--//Packages
local ModelSquash = require(ReplicatedStorage.Shared.Packages.ModelSquash)
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local PartUtils = require(ReplicatedStorage.Shared.Packages.PartUtils)
local VFXUtils = require(ReplicatedStorage.Shared.Packages.VFXUtils)

--//Controllers
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local HeldGunController = require(script.Parent.Parent.Guns.HeldGunController)
local TrainingController = require(script.Parent.Parent.Plot.TrainingController)
local UIRef = require(script.Parent.Parent.UI.UIRef)

--//Modules
local HuntSounds = require(script.Parent.Parent.Hunt.HuntSounds)
local RangeIncreaseOverHeadController = require(script.Parent.Parent.UI.RangeIncreaseOverHeadController)
local TrainingPose = require(script.Parent.TrainingPose)
local TrainingCamera = require(script.Parent.TrainingCamera)
local TrainingDummyRun = require(script.Parent.TrainingDummyRun)
local TrainingHUD = require(script.Parent.TrainingHUD)
local TrainingProgressPanel = require(script.Parent.TrainingProgressPanel)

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

-- A thin streak from the muzzle to the dummy, gone in a blink.
local function ShowTracer(from: Vector3, to: Vector3)
	local style = TrainingConfig.TRACER
	local ray = PartUtils.createInvisiblePart()
	ray.Name = "TrainingTracer"
	ray.CastShadow = false
	ray.Material = Enum.Material.Neon
	ray.Color = style.Color
	ray.Transparency = 0
	ray.Size = Vector3.new(style.Width, style.Width, (to - from).Magnitude)
	ray.CFrame = CFrame.lookAt((from + to) / 2, to)
	TweenService:Create(ray, TweenInfo.new(style.FadeTime), { Transparency = 1 }):Play()
	Debris:AddItem(ray, style.FadeTime)
end

local function Shoot(interval: number)
	local character = localPlayer.Character
	if not character then
		return
	end
	TrainingPose.Fire(interval)
	local muzzle = HeldGunController.Fire(character)
	HuntSounds.Play(TrainingConfig.SHOT_SOUND, nil, TrainingConfig.SHOT_VOLUME, TrainingConfig.SOUND_GROUP)
	local dummy = TrainingController.GetTrainingModel()
	if dummy then
		if muzzle then
			ShowTracer(muzzle.WorldPosition, dummy:GetBoundingBox().Position)
		end
		HitDummy(dummy)
		local hits = localPlayer:GetAttribute("TutorialDummyHits")
		if type(hits) == "number" and hits < TutorialConfig.TrainingShotsRequired then
			Net:RemoteEvent(RemoteConfig.Training.TutorialHit.Name):FireServer()
		end
		local level = PlayerDataClient.Get("TrainingLevel") or 1
		local config = TrainingConfig.Levels[level] or TrainingConfig.Levels[1]
		local amount = localPlayer:GetAttribute("TrainingRangePerShot")
		if typeof(amount) ~= "number" then
			amount = config.RangePerSecond / (TrainingConfig.RANGE_TICK_INTERVAL * config.ShotsPerSecond)
		end
		RangeIncreaseOverHeadController.ShowShot(dummy,amount,interval)
	end
end

local function ResetDummy()
	SettleDummy()
	local model = TrainingController.GetTrainingModel()
	local rest = TrainingController.GetDummyRest()
	if model and rest then
		model:PivotTo(rest)
	end
end

-- The dummy runs out first (TrainingDummyRun), then the shots start; a
-- dummy swapped mid-session (an upgrade) is put at the run's end spot.
local function ShootWhileTraining(mySession: number)
	local start = os.clock()
	local placed: Model? = nil
	local lastShot = -math.huge
	while session == mySession and onTraining.Value do
		local dummy = TrainingController.GetTrainingModel()
		local rest = TrainingController.GetDummyRest()
		local elapsed = os.clock() - start
		if not dummy or not rest then
			RunService.RenderStepped:Wait()
		elseif elapsed < TrainingConfig.DUMMY_RUN_TIME then
			dummy:PivotTo(TrainingDummyRun.Pose(rest, elapsed))
			RunService.RenderStepped:Wait()
		else
			if dummy ~= placed then
				dummy:PivotTo(TrainingDummyRun.RunEnd(rest))
				placed = dummy
			end
			local interval = SecondsPerShot()
			if elapsed-lastShot >= interval then
				lastShot = elapsed
				Shoot(interval)
			end
			RunService.RenderStepped:Wait()
		end
	end
end

local function StopSession()
	session += 1
	TrainingPose.Stop()
	RangeIncreaseOverHeadController.ClearTraining()
	TrainingCamera.Stop()
	ResetDummy()
end

local function OnTrainingChanged()
	if onTraining.Value then
		session += 1
		TrainingCamera.Begin(TrainingController.GetDummyRest)
		local character = localPlayer.Character
		if character then
			TrainingPose.Begin(character,function()
				local dummy = TrainingController.GetTrainingModel()
				return if dummy then dummy:GetBoundingBox().Position else nil
			end)
		end
		task.spawn(ShootWhileTraining, session)
	else
		StopSession()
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

	task.spawn(TrainingProgressPanel.Bind, onTraining, leaveButton)
	task.spawn(TrainingHUD.Bind, onTraining)
	localPlayer.CharacterRemoving:Connect(StopSession)
	onTraining.Changed:Connect(OnTrainingChanged)
	RunService.RenderStepped:Connect(UpdateSquash)
	if onTraining.Value then
		OnTrainingChanged()
	end
end

return TrainingShotsController
