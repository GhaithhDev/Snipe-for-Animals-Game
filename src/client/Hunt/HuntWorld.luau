--!strict
--[[
	HuntWorld

	The ground the hunt plays out on: what's under a point (for its colour)
	and which area a point is in. Heights come from AreaGround, the floors
	the wild animals walk on.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local HuntConfig = require(ReplicatedStorage.Shared.Configs.HuntConfig)

--//Modules
local ShootingLine = require(ReplicatedStorage.Shared.Modules.ShootingLine)

local HuntWorld = {}

-- The area under `position`, nil while it's still short of GreenFields (over
-- the hub).
function HuntWorld.AreaAt(line: BasePart, position: Vector3): string?
	local distance = ShootingLine.Distance(line, position)
	return if distance >= 0 then AreasConfig.GetAreaAtDistance(distance) else nil
end

-- Whatever is visible right at `position` on the ground (terrain, a floor,
-- a rock), for tinting dust its colour. The ray starts only
-- DUST_TINT_RAY_HEIGHT above it, so nothing overhead is taken for the
-- ground. Nil if nothing's there (yet - the far areas may still be
-- streaming in).
function HuntWorld.GroundHit(position: Vector3, exclude: { Instance }): RaycastResult?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
	local reach = HuntConfig.DUST_TINT_RAY_HEIGHT
	local origin = Vector3.new(position.X, position.Y + reach, position.Z)
	return Workspace:Raycast(origin, Vector3.new(0, -reach * 2, 0), params)
end

-- The colour of what `hit` struck: a part's Color, or terrain's colour for
-- its material.
function HuntWorld.GroundColor(hit: RaycastResult): Color3
	local instance = hit.Instance
	if instance:IsA("Terrain") then
		return instance:GetMaterialColor(hit.Material)
	end
	return if instance:IsA("BasePart") then instance.Color else Color3.new(1, 1, 1)
end

return HuntWorld
