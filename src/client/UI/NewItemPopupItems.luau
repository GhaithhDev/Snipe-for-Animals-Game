--[[
	NewItemPopupItems

	What the new-item popup (NewItemPopupController) shows and does for each
	AffordabilityService key. The id is that feature's candidate the server
	picked: the next training dummy or base level as a string, a trail/aura
	id, or the next gun's name.

	  Describe(key, id)  the popup's name, price, stat line and picture (an
	                     Image, or a Model template for the Preview viewport)
	  Open(key, id)      what the popup's button does: an upgrade is bought
	                     right away (the server checks the price, as it does
	                     for the sign), as is a gun (GunLadderClient, which
	                     plays its purchase moment); a trail or aura opens the
	                     Aura & Trail panel. May yield.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AurasConfig = require(ReplicatedStorage.Shared.Configs.AurasConfig)
local BaseUpgradesConfig = require(ReplicatedStorage.Shared.Configs.BaseUpgradesConfig)
local GunShopConfig = require(ReplicatedStorage.Shared.Configs.GunShopConfig)
local GunsConfig = require(ReplicatedStorage.Shared.Configs.GunsConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local TrailsConfig = require(ReplicatedStorage.Shared.Configs.TrailsConfig)
local TrainingConfig = require(ReplicatedStorage.Shared.Configs.TrainingConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Controllers
local PopupController = require(script.Parent.PopupController)
local UIRef = require(script.Parent.UIRef)
local GunLadderClient = require(script.Parent.Parent.Guns.GunLadderClient)

export type Item = {
	Name: string,
	Price: number,
	Stat: string,
	Image: string?,
	Model: Model?,
}

type Kind = {
	Describe: (id: string) -> Item?,
	Open: (id: string) -> (),
}

local NewItemPopupItems = {}

local BaseModels = ReplicatedStorage.Shared.Assets.BaseModels

local function FindModel(folder: Instance?, name: string): Model?
	local model = folder and folder:FindFirstChild(name)
	return if model and model:IsA("Model") then model else nil
end

local function FirstImage(root: Instance?): string?
	local image = root and root:FindFirstChildWhichIsA("ImageLabel", true)
	return image and image.Image
end

-- A trail/aura's icon, read off its card in the Aura & Trail panel
-- (Main.Frames["Aura/Trail"].<Trails|Auras>.<id>) so the two never drift.
local function CardImage(listName: string, id: string): string?
	local panel = UIRef.Main():FindFirstChild("Frames")
	panel = panel and panel:FindFirstChild("Aura/Trail")
	local list = panel and panel:FindFirstChild(listName, true)
	return FirstImage(list and list:FindFirstChild(id))
end

local function Plural(count: number, word: string): string
	return if count == 1 then `{count} {word}` else `{count} {word}s`
end

local function FireRemote(remote: { Name: string }): () -> ()
	return function()
		Net:RemoteEvent(remote.Name):FireServer()
	end
end

local TrainingUpgrade: Kind = {
	Describe = function(id)
		local level = tonumber(id)
		local config = level and TrainingConfig.Levels[level]
		if not (config and config.UpgradeCost) then
			return nil
		end
		return {
			Name = `Level {level} Training Dummy`,
			Price = config.UpgradeCost,
			Stat = `{NumberFormat.Format(config.RangePerSecond)} Range / sec`,
			Model = FindModel(BaseModels:FindFirstChild(TrainingConfig.MODELS_FOLDER), id),
		}
	end,
	Open = FireRemote(RemoteConfig.Training.RequestUpgrade),
}

local BaseUpgrade: Kind = {
	Describe = function(id)
		local level = tonumber(id)
		local config = level and BaseUpgradesConfig.Levels[level]
		local previous = level and BaseUpgradesConfig.Levels[level - 1]
		if not (config and previous and config.UpgradeCost) then
			return nil
		end
		return {
			Name = `Level {level} Base`,
			Price = config.UpgradeCost,
			Stat = `+{Plural(config.AnimalCapacity - previous.AnimalCapacity, "Animal Slot")}`,
			-- the pen icon off the base's upgrade sign
			Image = FirstImage(BaseModels:FindFirstChild("UpgradeSign")),
		}
	end,
	Open = FireRemote(RemoteConfig.Base.RequestUpgrade),
}

-- Trails and auras are the same shape: each multiplies the Range the training dummy gives.
local function Cosmetic(config: { Items: { [string]: TrailsConfig.Item } }, listName: string): Kind
	return {
		Describe = function(id)
			local item = config.Items[id]
			if not item then
				return nil
			end
			return {
				Name = item.Name,
				Price = item.CashCost,
				Stat = `x{item.Multiplier} Range Boost`,
				Image = CardImage(listName, id),
			}
		end,
		Open = function()
			local panel = UIRef.Main():FindFirstChild("Frames")
			panel = panel and panel:FindFirstChild("Aura/Trail")
			if panel and panel:IsA("Frame") then
				PopupController.Open(panel)
			end
		end,
	}
end

local Gun: Kind = {
	Describe = function(id)
		local gun = GunsConfig.Guns[id]
		if not gun then
			return nil
		end
		return {
			Name = id,
			Price = gun.Price,
			Stat = TextTemplate.Fill(GunShopConfig.CARD.LUCK_TEXT, {
				luck = NumberFormat.Format(GunsConfig.MaxLuck(gun)),
				dice = #gun.Dice,
			}),
			Image = if gun.Image ~= "" then gun.Image else nil,
			Model = FindModel(ReplicatedStorage.Shared.Assets:FindFirstChild("Guns"), id),
		}
	end,
	Open = function(id)
		GunLadderClient.Buy(id)
	end,
}

local kinds: { [string]: Kind } = {
	TrainingUpgrade = TrainingUpgrade,
	BaseUpgrade = BaseUpgrade,
	Trail = Cosmetic(TrailsConfig, "Trails"),
	Aura = Cosmetic(AurasConfig, "Auras"),
	Gun = Gun,
}

function NewItemPopupItems.Describe(key: string, id: string): Item?
	local kind = kinds[key]
	return kind and kind.Describe(id)
end

function NewItemPopupItems.Open(key: string, id: string)
	local kind = kinds[key]
	if kind then
		kind.Open(id)
	end
end

return NewItemPopupItems
