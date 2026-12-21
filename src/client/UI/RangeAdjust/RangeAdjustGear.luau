--[[
	RangeAdjustGear

	Keeps HUD.Stats.Range.Adjust - the gear that opens the range adjuster -
	just right of the Range stat's number, wherever its text ends. Amount is a
	wide, left-aligned, scaled TextLabel, so "8" and "1.25M" end in very
	different places and an authored position can't follow both.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local RangeAdjustConfig = require(ReplicatedStorage.Shared.Configs.RangeAdjustConfig)

local RangeAdjustGear = {}

-- The text's right edge, as a scale of the stat's width. Both sizes come from
-- the same AbsoluteSize space, so the stat's pop (its UIScale) cancels out.
local function TextEndScale(stat: GuiObject, amount: TextLabel): number
	local width = stat.AbsoluteSize.X
	if width <= 0 then
		return 1
	end
	return (amount.AbsolutePosition.X + amount.TextBounds.X - stat.AbsolutePosition.X) / width
end

local function Place(stat: GuiObject, amount: TextLabel, gear: GuiObject)
	gear.Position = UDim2.new(TextEndScale(stat, amount) + RangeAdjustConfig.GEAR_GAP, 0, gear.Position.Y.Scale, gear.Position.Y.Offset)
end

function RangeAdjustGear.Bind(stat: GuiObject, amount: TextLabel, gear: GuiObject)
	local function place()
		Place(stat, amount, gear)
	end
	amount:GetPropertyChangedSignal("TextBounds"):Connect(place)
	stat:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
	place()
end

return RangeAdjustGear
