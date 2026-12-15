--!strict
--[[
	AreaGround

	The height of the area floors (Workspace.Functional.AreaFloors,
	AreasConfig.FLOORS_NAME) under a point: the one surface wild animals
	spawn and walk on, so anything placed where an animal stood (its egg,
	the reveal, the Max Range wall) lands at the same height. Only the floors
	are hit, never trees, props or invisible parts above them.

	StreamingEnabled: a far floor may not be on the client yet, so every
	caller passes the height to use until it is (the animal's own bottom,
	say), never a world-wide constant.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local HuntConfig = require(ReplicatedStorage.Shared.Configs.HuntConfig)

local AreaGround = {}

local function FloorsFolder(): Instance?
	local functional = Workspace:FindFirstChild("Functional")
	return functional and functional:FindFirstChild(AreasConfig.FLOORS_NAME)
end

-- The floor straight under (or just over) `position`, nil if none is there
-- (yet).
function AreaGround.Hit(position: Vector3): RaycastResult?
	local floors = FloorsFolder()
	if not floors then
		return nil
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { floors }
	local reach = HuntConfig.GROUND_RAY_HEIGHT
	local origin = Vector3.new(position.X, position.Y + reach, position.Z)
	return Workspace:Raycast(origin, Vector3.new(0, -reach * 2, 0), params)
end

-- The floor's height under `position`, or `fallback` while there's none.
function AreaGround.Y(position: Vector3, fallback: number): number
	local hit = AreaGround.Hit(position)
	return if hit then hit.Position.Y else fallback
end

return AreaGround
