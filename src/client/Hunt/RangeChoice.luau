--!strict
--[[
	RangeChoice

	The shooting range the player picked for this session with the range
	adjuster (RangeAdjustController): a Range at or under their full Range.
	Nothing is saved; a fresh session starts at max. At max (the default) it
	follows the player's Range as it grows. Aiming draws its wall from Get,
	and each shot sends GetSelected to the server, which clamps it to the
	saved Range (HuntService) - a choice can only shorten a shot.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Packages
local Signal = require(ReplicatedStorage.Shared.Packages.Signal)

--//Controllers
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)

local RangeChoice = {}

local changed = Signal.new()
-- Fires when the choice or the full Range changes.
RangeChoice.Changed = changed

-- nil = max (follow Range as it grows).
local chosen: number? = nil

-- The player's full Range, the most a shot can use.
function RangeChoice.GetMax(): number
	return PlayerDataClient.Get("Range") or 0
end

function RangeChoice.IsMax(): boolean
	return chosen == nil or chosen >= RangeChoice.GetMax()
end

-- The Range the next shot uses.
function RangeChoice.Get(): number
	local max = RangeChoice.GetMax()
	return if chosen then math.min(chosen, max) else max
end

-- What a shot sends the server: nil at max, so the server uses its own
-- (possibly newer) Range rather than a replicated value that may lag behind.
function RangeChoice.GetSelected(): number?
	return if RangeChoice.IsMax() then nil else RangeChoice.Get()
end

-- `range` at or over the full Range (or nil) goes back to max.
function RangeChoice.Set(range: number?)
	local new = if range and range < RangeChoice.GetMax() then math.max(math.round(range), 0) else nil
	if new == chosen then
		return
	end
	chosen = new
	changed:Fire()
end

function RangeChoice.Start()
	PlayerDataClient.Observe("Range", function()
		-- Range fell to or under the choice (a rebirth): that's max now.
		if chosen and chosen >= RangeChoice.GetMax() then
			chosen = nil
		end
		changed:Fire()
	end)
end

return RangeChoice
