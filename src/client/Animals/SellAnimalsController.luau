--//Services
local Players = game:GetService("Players")
local CollectoinService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

--//Pacakges
local InventoryConfig = require(ReplicatedStorage.Shared.Configs.InventoryConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local Tags = require(ReplicatedStorage.Shared.Configs.Tags)
local InstanceUtils = require(ReplicatedStorage.Shared.Packages.InstanceUtils)
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)
local UIRef = require(script.Parent.Parent.UI.UIRef)

--//Configs
local ENABLE_SHOP_RANGE = 8

local SELL_THIS_TEXT = {
	[InventoryConfig.Categories.Pets] = "Sell this pet!",
	[InventoryConfig.Categories.Eggs] = "Sell this egg!",
}
local SELL_THIS_EMPTY_TEXT = "Sell what you're holding!"
local SELL_ALL_TEXT = "Sell All Pets & Eggs in Inventory!"

-- Resolved on first use, not at module scope: init.client.luau requires every
-- controller synchronously, so a wait out here stalls every controller queued
-- behind this one until the asset replicates.
local sellUiTemplate: Instance? = nil
local function SellUiTemplate(): Instance
	if not sellUiTemplate then
		sellUiTemplate = InstanceUtils.AwaitPath(ReplicatedStorage, { "Shared", "Assets", "BillBoards", "SellAnimalsGui" }, "SellAnimals")
	end
	return sellUiTemplate :: Instance
end

--//Cache
local localPlayer = nil
local isShopOpened = false
local isRecentlyClosed = false
local isProximityOpened = false
local sellGui = nil
local sellThisLabel = nil
local standingOnHitbox = false

local ZoomController = nil
local SellAnimalsController = {}

-- Both Tool builders stamp a Category ("Eggs" in SpawnsEggsService.CreateEggTool,
-- "Pets" in InventoryService.CreateAnimalTool); a bat has neither.
local function GetHeldCategory(): string?
	local character = localPlayer and localPlayer.Character
	local tool = character and character:FindFirstChildWhichIsA("Tool")
	return tool and tool:GetAttribute(InventoryConfig.CATEGORY_ATTRIBUTE)
end

local function RefreshSellText()
	if not sellThisLabel then
		return
	end

	local category = GetHeldCategory()
	sellThisLabel.Text = (category and SELL_THIS_TEXT[category]) or SELL_THIS_EMPTY_TEXT
end

-- Mirrors SellAll's server-side scope (InventoryEggs + InventoryAnimals): every
-- entry in those has a matching Tool, sitting in the Backpack or - if it's the
-- equipped one - under the character.
local function HasSellableItems(): boolean
	if not localPlayer then
		return false
	end

	local containers = { localPlayer:FindFirstChildOfClass("Backpack"), localPlayer.Character }
	for _, container in containers do
		if not container then
			continue
		end
		for _, child in container:GetChildren() do
			if child:IsA("Tool") and (child:GetAttribute("EggId") or child:GetAttribute("AnimalId")) then
				return true
			end
		end
	end

	return false
end

local function SetPromptsTextTo(text: string)
	for _, prompt in CollectoinService:GetTagged(Tags.SellAnimalsPrompt) do
		prompt.ActionText = text
	end
end

local function ToggleFrame()
	if not sellGui then
		return
	end
	sellGui.Enabled = not sellGui.Enabled
	if sellGui.Enabled then
		-- Same arrival sound PopupController gives every other panel - this
		-- billboard is toggled here, not through PopupController.Open.
		SoundController.PlayLocalSound(SoundService.SFX.PopupOpen)
		ZoomController.ZoomOut()
		SetPromptsTextTo("Close")
		RefreshSellText()
		if localPlayer.Character then
			sellGui.Adornee = localPlayer.Character.PrimaryPart
		end
	else
		ZoomController.ZoomIn()
		SetPromptsTextTo("Open")
		return true
	end
end

local function LookForShopOpenChangeState()
	local character = localPlayer.Character
	if not character then
        if isShopOpened then
            ToggleFrame()
        end
		return
	end

	if not sellGui then
		return
	end

	for _, sellShopHitbox in CollectoinService:GetTagged(Tags.SellAnimalsHitbox) do

        if standingOnHitbox and sellShopHitbox ~= standingOnHitbox then 
            return 
        end
		local position = character:GetPivot().Position
		local distance = (sellShopHitbox.Position - position).Magnitude
		if distance <= ENABLE_SHOP_RANGE and not sellGui.Enabled and not isRecentlyClosed then
			isProximityOpened = true
			isShopOpened = true
			standingOnHitbox = sellShopHitbox
			ToggleFrame()
		elseif distance > ENABLE_SHOP_RANGE then
			isRecentlyClosed = false
			if isShopOpened and isProximityOpened then
                standingOnHitbox = nil
				isProximityOpened = false
				isShopOpened = false
				if sellGui.Enabled then
					ToggleFrame()
				end
				
			end
		end
	end
end

local function OnAnimalsPromptAdded(prompt: ProximityPrompt)
	local promptTrove = Trove.new()
	if not prompt or not prompt:IsA("ProximityPrompt") then
		return
	end
	promptTrove:Connect(prompt.Triggered, function()
		local closed = ToggleFrame()
		if closed then
			isRecentlyClosed = true
		end
	end)

	prompt.Destroying:Once(function()
		promptTrove:Destroy()
	end)
end

local function SetupSellUI()
	local InteractableBoardsFolder = UIRef.Await({ "Main", "InteractableBoards" })

	if not InteractableBoardsFolder then
		warn("SellAnimalsControlelr wasn't started properly, the InteractableBoards folder wasn't found")
		return
	end

	local sellUI = SellUiTemplate():Clone()
	sellUI.Parent = InteractableBoardsFolder

	local background = sellUI:WaitForChild("Background")
	sellThisLabel = background:WaitForChild("SellThis"):WaitForChild("TextLabel")
	background:WaitForChild("SellAll"):WaitForChild("TextLabel").Text = SELL_ALL_TEXT

	background:WaitForChild("Exit").Activated:Connect(function()
		local closed = ToggleFrame()
		if closed then
			isRecentlyClosed = true
		end
	end)

	-- Both buttons predict the outcome locally so the sale sounds instant. The
	-- prediction matches what the server will decide, so a rejected sell (empty
	-- hands / empty inventory) stays silent and only its error toast plays.
	background:WaitForChild("SellThis").Activated:Connect(function()
		local holding = GetHeldCategory() ~= nil

		local closed = ToggleFrame()
		if closed then
			isRecentlyClosed = true
		end
		if holding then
			SoundController.PlayLocalSound(SoundService.SFX.SellBrainrot)
		end
		Net:RemoteEvent(RemoteConfig.Inventory.SellHoldingTool.Name):FireServer()
	end)

	background:WaitForChild("SellAll").Activated:Connect(function()
		local hasItems = HasSellableItems()

		local closed = ToggleFrame()
		if closed then
			isRecentlyClosed = true
		end
		if hasItems then
			SoundController.PlayLocalSound(SoundService.SFX.SellBrainrot)
		end
		Net:RemoteEvent(RemoteConfig.Inventory.SellAll.Name):FireServer()
	end)

	sellGui = sellUI
end

function SellAnimalsController.Start(controllers)
	ZoomController = controllers.ZoomController
	localPlayer = Players.LocalPlayer

	SetupSellUI()
	RefreshSellText()

	-- Equipping reparents the Tool onto the character, so this is the signal
	-- that the held item changed.
	local function WatchCharacter(character: Model)
		character.ChildAdded:Connect(RefreshSellText)
		character.ChildRemoved:Connect(RefreshSellText)
		RefreshSellText()
	end
	if localPlayer.Character then
		WatchCharacter(localPlayer.Character)
	end
	localPlayer.CharacterAdded:Connect(WatchCharacter)

	for _, prompt in CollectoinService:GetTagged(Tags.SellAnimalsPrompt) do
		OnAnimalsPromptAdded(prompt)
	end
	CollectoinService:GetInstanceAddedSignal(Tags.SellAnimalsPrompt):Connect(OnAnimalsPromptAdded)

	RunService.RenderStepped:Connect(LookForShopOpenChangeState)
end

return SellAnimalsController
