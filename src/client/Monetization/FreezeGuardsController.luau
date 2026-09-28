--[[
	FreezeGuardsController

	The HUD.LeftIcons.LeftIconsFrame.FreezeGuards icon: click -> ask the server
	to prompt the FreezeGuards dev product (FreezeGuardsService). Nothing on
	the icon changes after a purchase - the freeze itself is world-visible
	and the countdown is the "Guards Frozen" row in ActiveBoosts - so unlike
	SpeedPassController there's no refresh to do on PromptProductPurchaseFinished.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Packages.Net)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local FreezeGuardsController = {}

function FreezeGuardsController.Start()
	local button = UIRef.Await({ "HUD", "Monetization", "FreezeGuards" })

	button.Activated:Connect(function()
		Net:RemoteEvent(RemoteConfig.Shop.RequestFreezeGuards.Name):FireServer()
	end)
end

return FreezeGuardsController
