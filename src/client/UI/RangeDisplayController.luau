--[[
	RangeDisplayController

	Writes the Range stat into HUD.Stats.Range.Amount. The range shown is
	PlayerData.Range minus what's still flying in (UIEffects/RangeCollect), so a UFO
	or training dummy gain ticks up as its frames land instead of jumping. It refreshes
	off RangeCollect.Changed rather than the raw NumberValue because RangeCollect
	fires that only after its in-flight value is up to date.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Packages
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

--//Controllers
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local RangeCollect = require(script.Parent.Parent.UIEffects.RangeCollect)
local UIRef = require(script.Parent.UIRef)

local RangeDisplayController = {}

local amountLabel: TextLabel

local function Refresh(rangeValue: NumberValue)
	local shown = math.max(rangeValue.Value - RangeCollect.InFlightValue(), 0)
	amountLabel.Text = NumberFormat.Format(shown)
end

function RangeDisplayController.Start()
	amountLabel = UIRef.Await({ "HUD", "Stats", "Range", "Amount" }) :: TextLabel

	local rangeValue = PlayerDataClient.Await("Range") :: NumberValue

	RangeCollect.Changed:Connect(function()
		Refresh(rangeValue)
	end)
	Refresh(rangeValue)
end

return RangeDisplayController
