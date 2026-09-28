--[[
	EggCarryConfig

	How many eggs a rig can hold at once (CarryEggsService refuses a pickup once
	that many are already welded on), and how a load is laid out: with more than
	one egg on board there is no single CARRY_OFFSET any more, so SlotCFrame in
	CarryEggsService lays them out in rows in front of the player, centred on
	EggsConfig.CARRY_OFFSET.
]]

local EggCarryConfig = {}

EggCarryConfig.Capacity = 1

------------------------------------------------------------------------
-- Layout of the carried eggs
------------------------------------------------------------------------

-- Slots fill left to right, then start a new row above.
EggCarryConfig.Columns = 3
-- Studs between slot centres. Eggs are carried at full size, so this is wide
-- enough that the biggest ones don't intersect.
EggCarryConfig.Pitch = Vector3.new(4.5, 4.5, 0)
-- Max random tilt per egg, in degrees, so a full load reads as a pile rather
-- than a lattice. Seeded by slot index, so a re-layout doesn't reshuffle.
EggCarryConfig.JitterDegrees = 8

return EggCarryConfig
