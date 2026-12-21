--!strict
--[[
	HideWhileTraining

	Keeps the player's view clear while they train: a plot sign (the base
	and training UpgradeSigns) disappears for them - its parts go fully
	transparent locally, its SurfaceGuis switch off and its "!" afford
	notice stays down - and comes back as it was when they step off. Only
	the local view changes; the sign and its bindings stay in place. Stops
	on its own when the sign is destroyed.

	Reads PlayerData.OnTraining (TrainingConfig.X2Boost.ON_TRAINING_VALUE).
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local TrainingConfig = require(ReplicatedStorage.Shared.Configs.TrainingConfig)

--//Packages
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

--//Controllers
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)

local HideWhileTraining = {}

-- `suppressNotice` is the SetSuppressed AffordNoticeController.Attach
-- returned for the sign's "!", if it has one.
function HideWhileTraining.Bind(sign: Model, suppressNotice: ((hidden: boolean) -> ())?)
	local trove = Trove.new()
	trove:AttachToInstance(sign)
	-- The look each piece was authored with, restored on stepping off.
	local parts: { [BasePart]: number } = {}
	local surfaces: { [SurfaceGui]: boolean } = {}
	for _, item in sign:GetDescendants() do
		if item:IsA("BasePart") then
			parts[item] = item.LocalTransparencyModifier
		elseif item:IsA("SurfaceGui") then
			surfaces[item] = item.Enabled
		end
	end

	local function apply(training: boolean)
		for part, original in parts do
			part.LocalTransparencyModifier = if training then 1 else original
		end
		for gui, original in surfaces do
			gui.Enabled = not training and original
		end
		if suppressNotice then
			suppressNotice(training)
		end
	end

	trove:Add(task.spawn(function()
		local onTraining = PlayerDataClient.Await(TrainingConfig.X2Boost.ON_TRAINING_VALUE) :: BoolValue
		if not sign.Parent then
			return
		end
		trove:Connect(onTraining.Changed, apply)
		apply(onTraining.Value)
	end))
end

return HideWhileTraining
