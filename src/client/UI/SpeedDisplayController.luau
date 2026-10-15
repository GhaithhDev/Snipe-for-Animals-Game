--[[
	SpeedDisplayController

	Writes the Speed stat into HUD.Stats.Speed.Amount. The speed shown is
	PlayerData.Speed minus what's still flying in (UIEffects/SpeedCollect), so a UFO
	or treadmill gain ticks up as its frames land instead of jumping. It refreshes
	off SpeedCollect.Changed rather than the raw NumberValue because SpeedCollect
	fires that only after its in-flight value is up to date.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Packages
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

--//Controllers
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local SpeedCollect = require(script.Parent.Parent.UIEffects.SpeedCollect)
local UIRef = require(script.Parent.UIRef)

local SpeedDisplayController = {}

local amountLabel: TextLabel

local function Refresh(speedValue: NumberValue)
	local shown = math.max(speedValue.Value - SpeedCollect.InFlightValue(), 0)
	amountLabel.Text = NumberFormat.Format(shown)
end

function SpeedDisplayController.Start()
	amountLabel = UIRef.Await({ "HUD", "Stats", "Speed", "Amount" }) :: TextLabel

	local speedValue = PlayerDataClient.Await("Speed") :: NumberValue

	SpeedCollect.Changed:Connect(function()
		Refresh(speedValue)
	end)
	Refresh(speedValue)
end

return SpeedDisplayController
