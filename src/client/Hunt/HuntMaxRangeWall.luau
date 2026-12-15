--!strict
--[[
	HuntMaxRangeWall

	The "MAX RANGE" wall standing across the valley where the player's reach
	ends while they aim: a local copy of Shared.Assets.Hunt.<MAX_RANGE_WALL>
	(a Model, pivot at its bottom middle, front facing back up the valley),
	stood on the line's axis straight ahead of the player. Flash lights it up
	in TOO_FAR_COLOR when they click an animal past it.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local HuntConfig = require(ReplicatedStorage.Shared.Configs.HuntConfig)

--//Packages
local TweenUtils = require(ReplicatedStorage.Shared.Packages.TweenUtils)

--//Modules
local AreaGround = require(ReplicatedStorage.Shared.Modules.AreaGround)
local ShootingLine = require(ReplicatedStorage.Shared.Modules.ShootingLine)
local HuntProps = require(script.Parent.HuntProps)

local HuntMaxRangeWall = {}

local wall: Model? = nil
local highlight: Highlight? = nil
local flashTween: Tween? = nil

-- Stands the wall `maxDistance` down the line (0 = GreenFields' start), on
-- the ground in the middle of the valley. Nothing past the last area's end.
function HuntMaxRangeWall.Show(line: BasePart, maxDistance: number)
	HuntMaxRangeWall.Hide()
	if maxDistance >= AreasConfig.LINE_LENGTH then
		return
	end
	local hunt = ReplicatedStorage.Shared.Assets:FindFirstChild("Hunt")
	local template = hunt and hunt:FindFirstChild(HuntConfig.MAX_RANGE_WALL)
	local model = template and HuntProps.BuildProp(template)
	if not model then
		warn(`[HuntMaxRangeWall] Shared.Assets.Hunt has no "{HuntConfig.MAX_RANGE_WALL}" model`)
		return
	end
	local spot = ShootingLine.Ahead(line, line.Position, maxDistance)
	local ground = Vector3.new(spot.X, AreaGround.Y(spot, spot.Y), spot.Z)
	-- Its front looks back up the valley, at the player.
	model:PivotTo(CFrame.lookAt(ground, ground - ShootingLine.Direction(line)))
	model.Parent = Workspace

	local glow = Instance.new("Highlight")
	glow.FillColor = HuntConfig.TOO_FAR_COLOR
	glow.OutlineTransparency = 1
	glow.FillTransparency = 1
	glow.DepthMode = Enum.HighlightDepthMode.Occluded
	glow.Parent = model
	wall, highlight = model, glow
end

-- Lights it up red and lets it fade.
function HuntMaxRangeWall.Flash()
	local glow = highlight
	if not glow then
		return
	end
	if flashTween then
		flashTween:Cancel()
	end
	glow.FillTransparency = 0.2
	flashTween = TweenUtils.Play(glow, HuntConfig.TOO_FAR_FLASH_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, {
		FillTransparency = 1,
	})
end

function HuntMaxRangeWall.Hide()
	if flashTween then
		flashTween:Cancel()
		flashTween = nil
	end
	if wall then
		wall:Destroy()
		wall, highlight = nil, nil
	end
end

return HuntMaxRangeWall
