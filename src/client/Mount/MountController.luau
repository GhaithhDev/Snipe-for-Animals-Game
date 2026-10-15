--[[
	MountController

	The client's ways onto a pet - every one just asks MountService, which
	decides:
	  * R / HUD.RideButton while holding a pet Tool (or riding, to get off)
	  * a "Ride" ProximityPrompt on each pet in the local player's own base
	The EquipAnimals cards carry their own Ride button (EquipAnimalsController).
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

--//Configs
local MountConfig = require(ReplicatedStorage.Shared.Configs.MountConfig)
local PlotConfig = require(ReplicatedStorage.Shared.Configs.PlotConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local ProximityPromptsUtils = require(ReplicatedStorage.Shared.Packages.ProximityPromptsUtils)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local localPlayer = Players.LocalPlayer

local MountController = {}

local characterTrove = Trove.new()
local heldAnimalTool: Tool? = nil
local rideButtonFrame: GuiObject? = nil
local rideButtonLabel: TextLabel? = nil
local rideButton: GuiButton? = nil

-- With StreamingEnabled, DescendantAdded fires again for the same pet each
-- time it streams back in.
local trackedPets: { [Model]: boolean } = {}

function MountController.IsMounted(): boolean
	return localPlayer:GetAttribute(MountConfig.MOUNTED_ATTRIBUTE) ~= nil
end

function MountController.RequestMount(animalId: string)
	Net:RemoteEvent(RemoteConfig.Mount.Mount.Name):FireServer(animalId)
end

function MountController.RequestDismount()
	Net:RemoteEvent(RemoteConfig.Mount.Dismount.Name):FireServer()
end

local function ToggleRide()
	if MountController.IsMounted() then
		MountController.RequestDismount()
		return
	end

	local animalId = heldAnimalTool and heldAnimalTool:GetAttribute("AnimalId")
	if typeof(animalId) == "string" then
		MountController.RequestMount(animalId)
	end
end

local function RefreshRideButton()
	if not rideButtonFrame then
		return
	end
	local mounted = MountController.IsMounted()
	rideButtonFrame.Visible = mounted or heldAnimalTool ~= nil
	-- Raised button: green Ride is its Ready look, red Dismount its NotReady one.
	local main = rideButton and rideButton:FindFirstChild("Main")
	if main then
		main.ReadyColor.Enabled = not mounted
		main.NotReadyColor.Enabled = mounted
		rideButton.ReadyShade.Visible = not mounted
		rideButton.NotReadyShade.Visible = mounted
	end
	if rideButtonLabel then
		rideButtonLabel.Text = if mounted then MountConfig.DISMOUNT_TEXT else MountConfig.RIDE_TEXT
	end
end

local function IsAnimalTool(instance: Instance): boolean
	return instance:IsA("Tool") and instance:GetAttribute("AnimalId") ~= nil
end

local function ListenToCharacter(character: Model)
	characterTrove:Clean()
	heldAnimalTool = nil

	for _, child in character:GetChildren() do
		if IsAnimalTool(child) then
			heldAnimalTool = child :: Tool
		end
	end

	characterTrove:Connect(character.ChildAdded, function(child)
		if IsAnimalTool(child) then
			heldAnimalTool = child :: Tool
			RefreshRideButton()
		end
	end)
	characterTrove:Connect(character.ChildRemoved, function(child)
		if child == heldAnimalTool then
			heldAnimalTool = nil
			RefreshRideButton()
		end
	end)

	RefreshRideButton()
end

local function CreatePetPrompt(petModel: Model)
	local rootPart = petModel:FindFirstChild("HumanoidRootPart") or petModel:WaitForChild("HumanoidRootPart", 10)
	if not rootPart or not petModel.Parent then
		return
	end

	local _, size = petModel:GetBoundingBox()
	local prompt = ProximityPromptsUtils.Create()
	prompt.Name = MountConfig.PROMPT_NAME
	prompt.ActionText = MountConfig.RIDE_TEXT
	prompt.ObjectText = petModel.Name
	prompt.RequiresLineOfSight = false
	-- Measured from the root, so a big pet is reachable from its sides too.
	prompt.MaxActivationDistance = MountConfig.PROMPT_MAX_DISTANCE + math.max(size.X, size.Z) / 2
	prompt.Parent = rootPart

	prompt.Triggered:Connect(function()
		local animalId = petModel:GetAttribute("AnimalId")
		if typeof(animalId) == "string" then
			MountController.RequestMount(animalId)
		end
	end)
end

local function IsOwnPlot(plotFolder: Instance?): boolean
	return plotFolder ~= nil and plotFolder:GetAttribute(PlotConfig.OWNER_ATTRIBUTE) == localPlayer.UserId
end

local function OnPlotDescendantAdded(descendant: Instance)
	if not descendant:IsA("Model") or trackedPets[descendant] then
		return
	end
	local folder = descendant.Parent
	if not folder or folder.Name ~= "BaseAnimals" or not IsOwnPlot(folder.Parent) then
		return
	end

	trackedPets[descendant] = true
	descendant.Destroying:Connect(function()
		trackedPets[descendant] = nil
	end)
	task.spawn(CreatePetPrompt, descendant)
end

local function OnInputBegan(input: InputObject, gameProcessedEvent: boolean)
	if gameProcessedEvent or input.KeyCode ~= MountConfig.RIDE_KEY then
		return
	end
	ToggleRide()
end

function MountController.Start()
	UserInputService.InputBegan:Connect(OnInputBegan)

	localPlayer:GetAttributeChangedSignal(MountConfig.MOUNTED_ATTRIBUTE):Connect(RefreshRideButton)

	if localPlayer.Character then
		ListenToCharacter(localPlayer.Character)
	end
	localPlayer.CharacterAdded:Connect(ListenToCharacter)

	UIRef.OnReady({ "HUD", "RideButton" }, function(frame)
		rideButtonFrame = frame :: GuiObject
		local button = frame:FindFirstChildWhichIsA("GuiButton", true)
		rideButton = button
		-- Recursive: the raised button keeps its label inside Main.
		rideButtonLabel = button and button:FindFirstChildWhichIsA("TextLabel", true) or nil
		if button then
			(button :: GuiButton).Activated:Connect(ToggleRide)
		end
		RefreshRideButton()
	end)

	local plotsFolder = Workspace:WaitForChild("Functional"):WaitForChild("Spawns"):WaitForChild("Plots")
	for _, descendant in plotsFolder:GetDescendants() do
		OnPlotDescendantAdded(descendant)
	end
	plotsFolder.DescendantAdded:Connect(OnPlotDescendantAdded)
end

return MountController
