--!strict
--[[
	WildCrossing

	The path a wild animal takes across the valley: out of one gate, zigzagging
	to the gate opposite, with a hop on the way for some. It depends only on
	the animal (HuntConfig.WildAnimal) and the server's clock, so the client
	drawing it (WildAnimalsController) and the server checking a shot against
	it (HuntService) always agree without sending positions.

	Numbers: HuntConfig.CROSSING and WILD_WALK_SPEED.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local HuntConfig = require(ReplicatedStorage.Shared.Configs.HuntConfig)

local CROSSING = HuntConfig.CROSSING

local WildCrossing = {}

-- Seconds a crossing from `from` to `to` takes. Every animal gets the hop's
-- time, whether it hops or not, so a lane keeps its spacing.
function WildCrossing.Duration(from: Vector3, to: Vector3): number
	return (to - from).Magnitude / HuntConfig.WILD_WALK_SPEED + CROSSING.JUMP_DURATION
end

-- -1 to 1 and back, `progress` (0-1) of the way through the zigzag: a triangle
-- wave with its corners rounded off.
local function Zigzag(progress: number): number
	local sharpness = CROSSING.TURN_SHARPNESS
	return math.asin(sharpness * math.sin(2 * math.pi * CROSSING.ZIGZAGS * progress)) / math.asin(sharpness)
end

-- The spot on the ground `t` (0-1) of the way across.
local function PointAt(wild: HuntConfig.WildAnimal, t: number): Vector3
	local point = wild.Entrance:Lerp(wild.Destination, t)
	local progress = (t - CROSSING.ZIGZAG_FROM) / (CROSSING.ZIGZAG_TO - CROSSING.ZIGZAG_FROM)
	if progress <= 0 or progress >= 1 then
		return point
	end
	local ease = math.min(1, math.min(progress, 1 - progress) / CROSSING.ZIGZAG_EASE)
	-- Gates face each other along X, so the swing is along Z (up and down the valley).
	return point + Vector3.zAxis * (Zigzag(progress) * wild.Sway * ease)
end

-- Where `wild`'s feet are at server time `now`, the way it's heading, and
-- whether it's in the air.
function WildCrossing.Sample(wild: HuntConfig.WildAnimal, now: number): (Vector3, Vector3, boolean)
	local elapsed = now - wild.StartsAt
	local walkTime = wild.EndsAt - wild.StartsAt
	local height, jumping = 0, false
	if wild.JumpAt then
		-- The walk's clock stands still during the hop.
		walkTime -= CROSSING.JUMP_DURATION
		local takeoff = walkTime * wild.JumpAt
		local progress = (elapsed - takeoff) / CROSSING.JUMP_DURATION
		if progress >= 1 then
			elapsed -= CROSSING.JUMP_DURATION
		elseif progress >= 0 then
			jumping = true
			elapsed = takeoff
			height = 4 * CROSSING.JUMP_HEIGHT * progress * (1 - progress)
		end
	end
	local t = math.clamp(elapsed / walkTime, 0, 1)
	local facing = PointAt(wild, t + CROSSING.FACING_STEP) - PointAt(wild, t - CROSSING.FACING_STEP)
	return PointAt(wild, t) + Vector3.yAxis * height, facing, jumping
end

return WildCrossing
