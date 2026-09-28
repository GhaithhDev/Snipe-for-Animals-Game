--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

--//Controllers
local DangerCornersController = require(script.Parent.Parent.UI.DangerCornersController)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local localPlayer = Players.LocalPlayer

local CarryEggsController = {}

local mainGui: ScreenGui
local dropButton: TextButton

-- reused across spawns: :Clean()'d at the start of every ListenToCharacter
-- call so only the current character's connections are ever live
local characterTrove = Trove.new()

local function IsEgg(instance: Instance): boolean
	return instance:IsA("Model") and instance:GetAttribute("EggName") ~= nil and not instance:IsA("Tool")
end

-- The server parents every carried egg under the character, so counting those
-- children is the whole carry state - there is no remote for it.
local function CountCarriedEggs(character: Model): number
	local count = 0
	for _, child in character:GetChildren() do
		if IsEgg(child) then
			count += 1
		end
	end
	return count
end

local function SetCarrying(isCarrying: boolean)
	dropButton.Visible = isCarrying
	DangerCornersController.ToggleDangerCorners(isCarrying)
end

local function ListenToCharacter(character: Model)
	characterTrove:Clean()

	local function Refresh()
		SetCarrying(CountCarriedEggs(character) > 0)
	end

	Refresh()

	characterTrove:Connect(character.ChildAdded, function(child)
		if IsEgg(child) then
			Refresh()
		end
	end)
	-- Re-counts rather than clearing: with a carry capacity above 1, dropping
	-- one of several would otherwise hide the drop button and the danger
	-- corners while the rest are still welded on.
	characterTrove:Connect(character.ChildRemoved, function(child)
		if IsEgg(child) then
			Refresh()
		end
	end)

	local humanoid = character:FindFirstChildWhichIsA("Humanoid") or character:WaitForChild("Humanoid")
	characterTrove:Connect(humanoid.Died, function()
		SetCarrying(false)
	end)

	characterTrove:Connect(localPlayer.CharacterRemoving, function()
		SetCarrying(false)
	end)
end

function CarryEggsController.Start()
	mainGui = UIRef.Main()
	dropButton = mainGui:WaitForChild("Frames"):WaitForChild("DropEgg") :: TextButton
	dropButton.Visible = false
	local dropTextButton = dropButton:WaitForChild("TextButton")
	if dropTextButton then
		dropTextButton.Activated:Connect(function()
			Net:RemoteEvent(RemoteConfig.Eggs.DropEgg.Name):FireServer()
		end)
	end

	if localPlayer.Character then
		ListenToCharacter(localPlayer.Character)
	end
	localPlayer.CharacterAdded:Connect(ListenToCharacter)
end

return CarryEggsController
