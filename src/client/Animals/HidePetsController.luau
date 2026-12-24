--[[
	HidePetsController

	Client-side "Hide your pets" / "Hide other players pets" settings. Makes every
	base animal in a plot invisible (parts transparent, StatsGui disabled) based on
	whether the plot's Owner attribute is the local player. While training or on
	a hunt every base animal is hidden whatever the settings say, effects and
	all, so none stands in front of the camera. Each part's own
	Transparency is remembered before hiding so unhiding restores it exactly.

	The remembered value is an attribute on the part itself, not a weak-keyed
	table: Roblox's Lua wrapper for a part gets garbage-collected while the part
	is still in the world, which silently dropped the entry and left pets
	invisible after the setting was turned off. The attribute lives exactly as
	long as the part, and is set on the client only so it never replicates.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local PlotConfig = require(ReplicatedStorage.Shared.Configs.PlotConfig)
local TrainingConfig = require(ReplicatedStorage.Shared.Configs.TrainingConfig)

--//Packages
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

--//Controllers
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local WeightHoverController = require(script.Parent.WeightHoverController)

local localPlayer = Players.LocalPlayer

local HidePetsController = {}

-- BaseAnimalMoneyController's "+$X" popup keeps showing over hidden animals
local MONEY_GUI_NAME = "GeneratedMoneyGui"

-- What the camera override (training or a hunt) is on for. Either one hides every pet.
local training = false
local hunting = false
local cameraActive = false
local hideOwnPets = false
local hideOthersPets = false

-- One Trove per plot, every plot stays tracked simultaneously (same shape as
-- WeightHoverController).
local plotTroves: { [Instance]: any } = {}

local ORIGINAL_ATTRIBUTE = PlotConfig.HIDDEN_PET_TRANSPARENCY_ATTRIBUTE

local function HidePart(part: BasePart)
	-- Only the first hide records it: a second one would save the 1 we set.
	if part:GetAttribute(ORIGINAL_ATTRIBUTE) == nil then
		part:SetAttribute(ORIGINAL_ATTRIBUTE, part.Transparency)
	end
	part.Transparency = 1
end

local function ShowPart(part: BasePart)
	local original = part:GetAttribute(ORIGINAL_ATTRIBUTE)
	if typeof(original) == "number" then
		part.Transparency = original
		part:SetAttribute(ORIGINAL_ATTRIBUTE, nil)
	end
end

-- Turns `property` off while the camera override is on, remembering what it
-- was in an attribute, and puts it back after.
local function Suppress(instance: any, property: string, active: boolean)
	local key = "CameraSaved" .. property
	local original = instance:GetAttribute(key)
	if active then
		if original == nil then
			instance:SetAttribute(key, instance[property])
		end
		instance[property] = false
	elseif original ~= nil then
		instance[property] = original
		instance:SetAttribute(key, nil)
	end
end

local function ApplyToInstance(instance: Instance, hidden: boolean)
	if instance:IsA("BasePart") then
		if hidden then
			HidePart(instance)
		else
			ShowPart(instance)
		end
		if not instance.CanCollide then
			Suppress(instance, "CanQuery", cameraActive)
		end
	elseif instance:IsA("BillboardGui") and instance.Name ~= MONEY_GUI_NAME then
		instance.Enabled = not hidden
	elseif instance:IsA("Highlight") or instance:IsA("BillboardGui")
		or instance:IsA("ProximityPrompt") or instance:IsA("ParticleEmitter")
		or instance:IsA("Beam") or instance:IsA("Trail") or instance:IsA("Light") then
		Suppress(instance, "Enabled", cameraActive)
	end
end

local function ApplyToModel(model: Model, hidden: boolean)
	for _, descendant in model:GetDescendants() do
		ApplyToInstance(descendant, hidden)
	end
end

local function ShouldHide(plotFolder: Instance): boolean
	if cameraActive then
		return true
	end
	local isOwner = plotFolder:GetAttribute(PlotConfig.OWNER_ATTRIBUTE) == localPlayer.UserId
	if isOwner then
		return hideOwnPets
	end
	return hideOthersPets
end

local function ApplyToPlot(plotFolder: Instance)
	local baseAnimalsFolder = plotFolder:FindFirstChild("BaseAnimals")
	if not baseAnimalsFolder then
		return
	end
	local hidden = ShouldHide(plotFolder)
	for _, model in baseAnimalsFolder:GetChildren() do
		if model:IsA("Model") then
			ApplyToModel(model, hidden)
		end
	end
end

local function TrackModel(model: Model, plotFolder: Instance, trove: any)
	ApplyToModel(model, ShouldHide(plotFolder))
	-- Parts/billboards that replicate after the model itself
	trove:Connect(model.DescendantAdded, function(descendant)
		ApplyToInstance(descendant, ShouldHide(plotFolder))
	end)
end

local function TrackFolder(baseAnimalsFolder: Instance, plotFolder: Instance, trove: any)
	for _, model in baseAnimalsFolder:GetChildren() do
		if model:IsA("Model") then
			TrackModel(model, plotFolder, trove)
		end
	end
	trove:Connect(baseAnimalsFolder.ChildAdded, function(child)
		if child:IsA("Model") then
			TrackModel(child, plotFolder, trove)
		end
	end)
end

local function ListenToPlot(plotFolder: Instance)
	-- BaseAnimals is created lazily by the server after the Owner attribute is
	-- set, so both signals below re-run Refresh; they live outside the trove so
	-- Refresh's Clean never disconnects them.
	local trove = Trove.new()
	plotTroves[plotFolder] = trove

	local function Refresh()
		trove:Clean()
		local baseAnimalsFolder = plotFolder:FindFirstChild("BaseAnimals")
		if baseAnimalsFolder then
			TrackFolder(baseAnimalsFolder, plotFolder, trove)
		end
	end

	Refresh()
	plotFolder:GetAttributeChangedSignal(PlotConfig.OWNER_ATTRIBUTE):Connect(Refresh)
	plotFolder.ChildAdded:Connect(Refresh)
end

local function RefreshAll()
	for plotFolder in plotTroves do
		ApplyToPlot(plotFolder)
	end
end

function HidePetsController.SetHideOwnPets(hidden: boolean)
	hideOwnPets = hidden
	RefreshAll()
end

function HidePetsController.SetHideOthersPets(hidden: boolean)
	hideOthersPets = hidden
	RefreshAll()
end

-- Going over every pet is slow, so only when the override really changes. The
-- hover outline is dropped first: it swaps the pet's own outline off, and that
-- would be remembered as how it was.
local function RefreshCameraOverride()
	local active = training or hunting
	if active == cameraActive then
		return
	end
	cameraActive = active
	WeightHoverController.SetBlocked(active)
	RefreshAll()
end

-- Hides every base animal for as long as a hunt has the camera.
function HidePetsController.SetHunting(active: boolean)
	hunting = active
	RefreshCameraOverride()
end

function HidePetsController.Start()
	PlayerDataClient.Observe(TrainingConfig.X2Boost.ON_TRAINING_VALUE, function(active)
		training = active == true
		RefreshCameraOverride()
	end)
	local plotsFolder = Workspace:WaitForChild("Functional"):WaitForChild("Spawns"):WaitForChild("Plots")
	for _, plotFolder in plotsFolder:GetChildren() do
		ListenToPlot(plotFolder)
	end
	plotsFolder.ChildAdded:Connect(ListenToPlot)
end

return HidePetsController
