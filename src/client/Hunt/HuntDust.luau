--!strict
--[[
	HuntDust

	A puff of dust kicked up off the ground: Shared.Assets.VFX.<POOF_VFX>, its
	dust tinted to the ground it lands on, lightened a little. The shot
	animal's poof and the egg's landing both use it.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local HuntConfig = require(ReplicatedStorage.Shared.Configs.HuntConfig)

--//Packages
local VFXUtils = require(ReplicatedStorage.Shared.Packages.VFXUtils)

--//Controllers
local WildAnimalsController = require(script.Parent.Parent.WildAnimals.WildAnimalsController)

--//Modules
local HuntProps = require(script.Parent.HuntProps)
local HuntWorld = require(script.Parent.HuntWorld)

local HuntDust = {}

-- A burst at `position` (already on the ground: callers place it with
-- AreaGround), `scale` times the template's particle count, tinted by what
-- it sits on. `exclude` keeps the tint ray off the models standing there; the
-- wild animals never count, as one faded out could be crossing that spot.
function HuntDust.Burst(position: Vector3, scale: number, exclude: { Instance }?)
	local template = HuntProps.GetVFX(HuntConfig.POOF_VFX)
	if not (template and template:IsA("Attachment")) then
		return
	end
	local ignored: { Instance } = { WildAnimalsController.Folder(), table.unpack(exclude or {}) }
	local hit = HuntWorld.GroundHit(position, ignored)
	local tint = hit and HuntWorld.GroundColor(hit):Lerp(Color3.new(1, 1, 1), HuntConfig.POOF_DUST_LIGHTEN)
	VFXUtils.Burst(template, CFrame.new(position + Vector3.yAxis * HuntConfig.DUST_LIFT), { Scale = scale, Tint = tint })
end

return HuntDust
