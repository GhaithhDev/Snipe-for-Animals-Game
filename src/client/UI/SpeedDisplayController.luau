--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Packages
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

--//Controllers
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local UIRef = require(script.Parent.UIRef)

local SpeedDisplayController = {}

local amountLabel: TextLabel

local function Refresh(speedValue: NumberValue)
	amountLabel.Text = `{NumberFormat.Format(speedValue.Value)} Speed`
end

function SpeedDisplayController.Start()
	amountLabel = UIRef.Await({ "HUD", "SpeedBackground", "SpeedAmount" }) :: TextLabel

	local speedValue = PlayerDataClient.Await("Speed") :: NumberValue

	speedValue:GetPropertyChangedSignal("Value"):Connect(function()
		Refresh(speedValue)
	end)
	Refresh(speedValue)
end

return SpeedDisplayController
