--!strict
--[[
	ShootingLine

	The shooting line both sides measure the hunt on: the part
	Workspace.Functional.ShootingLine (AreasConfig.LINE_NAME), the glowing
	strip across the valley that players step onto to aim. Its flattened
	LookVector is the direction down the valley, and a point's distance is
	how far along that direction it lies, AreasConfig.LINE_START_OFFSET
	taken off so 0 is where GreenFields begins - the same measure AreaEnds
	puts the area edges on, and HuntConfig.GetMaxDistance turns Range into.

	The line sits at the hub, so it never streams out on a client standing
	near it.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local AreaEnds = require(ReplicatedStorage.Shared.Configs.AreaEnds)
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)

--//Packages
local PartUtils = require(ReplicatedStorage.Shared.Packages.PartUtils)

local ShootingLine = {}

-- The line part, nil if it isn't there (yet).
function ShootingLine.Get(): BasePart?
	local functional = Workspace:FindFirstChild("Functional")
	local line = functional and functional:FindFirstChild(AreasConfig.LINE_NAME)
	return if line and line:IsA("BasePart") then line else nil
end

-- The direction down the valley, flat.
function ShootingLine.Direction(line: BasePart): Vector3
	return AreaEnds.LineDirection(line)
end

-- How far down the valley `position` is (0 = where GreenFields begins;
-- negative behind it, over the hub).
function ShootingLine.Distance(line: BasePart, position: Vector3): number
	return (position - line.Position):Dot(ShootingLine.Direction(line)) - AreasConfig.LINE_START_OFFSET
end

-- The point `distance` down the valley straight ahead of `from` (keeping
-- from's sideways offset along the line and its height).
function ShootingLine.Ahead(line: BasePart, from: Vector3, distance: number): Vector3
	return from + ShootingLine.Direction(line) * (distance - ShootingLine.Distance(line, from))
end

-- Whether `position` is standing on the line, give or take `slack` studs
-- (height ignored, so a jump still counts).
function ShootingLine.IsOn(line: BasePart, position: Vector3, slack: number?): boolean
	return PartUtils.IsOverFootprint(line, position, slack)
end

return ShootingLine
