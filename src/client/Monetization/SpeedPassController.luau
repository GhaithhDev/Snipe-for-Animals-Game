local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MarketplaceService = game:GetService("MarketplaceService")

local Net = require(ReplicatedStorage.Shared.Packages.Net)
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local SpeedPassConfig = require(ReplicatedStorage.Shared.Configs.SpeedPassConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local TreadmillConfig = require(ReplicatedStorage.Shared.Configs.TreadmillConfig)
local UIRef = require(script.Parent.Parent.UI.UIRef)
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)

local LocalPlayer = Players.LocalPlayer

local SpeedPassController = {}

local function tryShowLivePrice(label: TextLabel, productId: number)
	task.spawn(function()
		local ok, info = pcall(function()
			return MarketplaceService:GetProductInfo(productId, Enum.InfoType.Product)
		end)
		if ok and info and info.PriceInRobux then
			label.Text = `Only {info.PriceInRobux}`
		end
		-- On failure (e.g. still-placeholder product), leave the existing
		-- static label text untouched.
	end)
end

function SpeedPassController.Start()
	local x2Speed = UIRef.Await({ "HUD", "LeftIcons", "LeftIconsFrame", "x2Speed" })

	local button = x2Speed:WaitForChild("Button")
	local tierLabel = x2Speed:WaitForChild("TierLabel")
	local priceLabel = x2Speed:WaitForChild("PriceLabel")
	local notice = x2Speed:WaitForChild("Notice")
	local onTreadmill = PlayerDataClient.Await(TreadmillConfig.X2Boost.ON_TREADMILL_VALUE) :: BoolValue

	local currentNextTierProductId: number? = nil

	-- Standing on the treadmill is when the pass pays off, so that's when the
	-- icon calls for attention - never at MAX, with nothing left to sell.
	local function updateNotice()
		notice.Visible = onTreadmill.Value and currentNextTierProductId ~= nil
	end

	local function refresh()
		local status = Net:Invoke(RemoteConfig.Shop.GetShopStatus.Name)
		local owned = (status and status.SpeedPass) or {}
		local nextTier = SpeedPassConfig.GetNextTier(owned)

		if nextTier then
			tierLabel.Text = `{nextTier.Multiplier}x Speed`
			local passes = MonetizationConfig.GamePasses.SpeedPass
			currentNextTierProductId = passes and passes[nextTier.Id]

			priceLabel.Visible = true
			if currentNextTierProductId and currentNextTierProductId ~= 0 then
				tryShowLivePrice(priceLabel, currentNextTierProductId)
			end
		else
			tierLabel.Text = "MAX"
			currentNextTierProductId = nil
			priceLabel.Visible = false
		end
		updateNotice()
	end

	button.Activated:Connect(function()
		local status = Net:Invoke(RemoteConfig.Shop.GetShopStatus.Name)
		local owned = (status and status.SpeedPass) or {}
		local nextTier = SpeedPassConfig.GetNextTier(owned)
		if not nextTier then return end

		Net:RemoteEvent(RemoteConfig.Shop.RequestGamePassPurchase.Name):FireServer("SpeedPass", nextTier.Id)
	end)

	-- Roblox's own purchase-finished signal, already fired natively (and
	-- already consumed once by PurchaseLoadingController) - reused here
	-- instead of adding a new "purchase completed" remote.
	MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId, productId, isPurchased)
		if not isPurchased or userId ~= LocalPlayer.UserId then return end
		if productId == currentNextTierProductId then
			refresh()
		end
	end)

	onTreadmill.Changed:Connect(updateNotice)

	refresh()
end

return SpeedPassController
