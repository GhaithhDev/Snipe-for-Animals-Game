--!strict
--[[
	HuntImpactController

	The hit and what drops out of it. The bullet strikes: a burst in the
	animal's rarity colour (Shared.Assets.VFX.<HIT_VFX>), a shake, a vibration
	and a thud, and the camera settles on the spot from the side the shot came
	from. The animal keels over onto its side, squashing as it lands, lies
	there a moment and poofs away in a puff of ground-coloured dust - and its
	egg springs up out of the poof and lands with a squash and a softer puff,
	ready for the size climb (HuntEggController).
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local HuntConfig = require(ReplicatedStorage.Shared.Configs.HuntConfig)

--//Packages
local HapticUtils = require(ReplicatedStorage.Shared.Packages.HapticUtils)
local ModelSquash = require(ReplicatedStorage.Shared.Packages.ModelSquash)
local ModelUtils = require(ReplicatedStorage.Shared.Packages.ModelUtils)
local RarityGradient = require(ReplicatedStorage.Shared.Packages.RarityGradient)
local TweenUtils = require(ReplicatedStorage.Shared.Packages.TweenUtils)
local VFXUtils = require(ReplicatedStorage.Shared.Packages.VFXUtils)

--//Controllers
local CameraShakeController = require(script.Parent.Parent.Camera.CameraShakeController)

--//Modules
local AreaGround = require(ReplicatedStorage.Shared.Modules.AreaGround)
local HuntCamera = require(script.Parent.HuntCamera)
local HuntDust = require(script.Parent.HuntDust)
local HuntProps = require(script.Parent.HuntProps)
local HuntSounds = require(script.Parent.HuntSounds)
local HuntShotFX = require(script.Parent.HuntShotFX)
local HuntState = require(script.Parent.HuntState)

local HuntImpactController = {}

-- Where the egg ended up, for the climb and the reveal.
export type Landing = {
	Egg: Model?,
	Ground: Vector3, -- under the egg
	Facing: Vector3, -- flat, from the egg toward the camera
}

local function Hit(animal: Model, color: Color3)
	local template = HuntProps.GetVFX(HuntConfig.HIT_VFX)
	if template and template:IsA("Attachment") then
		local boundingBox = animal:GetBoundingBox()
		VFXUtils.Burst(template, CFrame.new(boundingBox.Position), { Tint = color })
	end
	CameraShakeController.Shake(HuntConfig.HIT_SHAKE)
	HapticUtils.Play(HuntConfig.HIT_HAPTIC)
	HuntSounds.Play(HuntConfig.HIT_SOUND)
	HuntCamera.SetFovTarget(0)
	HuntCamera.ResetFov()
end

-- Frames `getCenter()` from `facing`, sized by `getSize()`.
local function FrameOn(getCenter: () -> Vector3, getSize: () -> number, facing: Vector3)
	HuntCamera.FrameOn(function()
		return HuntCamera.Framing(getCenter(), getSize(), facing, HuntConfig.EGG_CAMERA_DISTANCE, HuntConfig.EGG_CAMERA_HEIGHT)
	end, getCenter, HuntConfig.EGG_CAMERA_TIME)
end

-- Tips the animal onto its side, falling faster as it goes and kept on the
-- ground the whole way, then squashes where it lands.
local function Fall(animal: Model, ground: Vector3): boolean
	local start = animal:GetPivot()
	local fallen = start * CFrame.Angles(0, 0, math.rad(90))
	local fell = HuntState.Animate("Playing", HuntConfig.FALL_TIME, function(alpha)
		local eased = TweenUtils.Ease(alpha, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		animal:PivotTo(start:Lerp(fallen, eased))
		ModelUtils.AlignModelBottom(animal, ground)
	end)
	if not fell then
		return false
	end
	HuntSounds.Play(HuntConfig.FALL_SOUND)
	local shape = ModelSquash.Capture(animal)
	local pivot = animal:GetPivot()
	return HuntState.Animate("Playing", HuntConfig.FALL_HOLD, function(_, elapsed)
		local amount = ModelSquash.Spring(HuntConfig.FALL_SQUASH, elapsed, HuntConfig.SQUASH_SPRING, HuntConfig.SQUASH_DAMPING)
		ModelSquash.Apply(shape, pivot, Vector3.yAxis, amount)
	end)
end

local function Poof(animal: Model, ground: Vector3)
	HuntDust.Burst(ground, 1, { animal })
	HuntSounds.Play(HuntConfig.POOF_SOUND)
	animal:Destroy()
end

-- Turns `animalName`'s egg so its front looks along `facing`.
local function EggRotation(animalName: string, facing: Vector3): CFrame
	local front = AnimalsConfig.GetEggFront(animalName)
	return CFrame.lookAlong(Vector3.zero, facing) * CFrame.lookAlong(Vector3.zero, front):Inverse()
end

-- The egg, turned by `rotation`, springs up out of the poof and lands with a squash.
local function PopEgg(egg: Model, ground: Vector3, rotation: CFrame): boolean
	local pivotHeight = egg:GetPivot().Position.Y - ModelUtils.GetModelBottom(egg)
	local rest = ground + Vector3.yAxis * pivotHeight
	local pivot = CFrame.new(rest) * rotation
	egg:PivotTo(pivot)
	egg.Parent = Workspace
	local landed = HuntState.Animate("Playing", HuntConfig.EGG_POP_TIME, function(alpha)
		egg:PivotTo(pivot + Vector3.yAxis * 4 * HuntConfig.EGG_POP_HEIGHT * alpha * (1 - alpha))
	end)
	if not landed then
		return false
	end
	HuntDust.Burst(ground, HuntConfig.EGG_LAND_DUST, { egg })
	HuntSounds.Play(HuntConfig.EGG_LAND_SOUND)
	local shape = ModelSquash.Capture(egg)
	local settled = HuntState.Animate("Playing", HuntConfig.FALL_HOLD, function(_, elapsed)
		local amount = ModelSquash.Spring(HuntConfig.EGG_LAND_SQUASH, elapsed, HuntConfig.SQUASH_SPRING, HuntConfig.SQUASH_DAMPING)
		ModelSquash.Apply(shape, pivot - Vector3.yAxis * pivotHeight * amount, Vector3.yAxis, amount)
	end)
	ModelSquash.Apply(shape, pivot, Vector3.yAxis, 0)
	return settled
end

-- Plays the hit on `animal` (the shot wild animal's model, handed over by
-- WildAnimalsController.Remove and already tracked by HuntController) from
-- `direction` (the bullet's flight). Yields until the egg has landed; nil if
-- the hunt ended first.
function HuntImpactController.Play(result: HuntConfig.Result, animal: Model, direction: Vector3): Landing?
	local color = RarityGradient.Color(AnimalsConfig.GetRarity(result.AnimalName))
	local flat = direction * Vector3.new(1, 0, 1)
	local facing = if flat.Magnitude > 1e-3 then -flat.Unit else Vector3.zAxis
	local boundingBox, size = animal:GetBoundingBox()
	local center = boundingBox.Position
	-- The floor it stood on, or its own feet while that floor hasn't streamed in.
	local ground = Vector3.new(center.X, AreaGround.Y(center, ModelUtils.GetModelBottom(animal)), center.Z)

	Hit(animal, color)
	local radius = math.clamp(math.max(size.X,size.Y,size.Z)*1.14,2.7,9.5)
	HuntState.Track(HuntShotFX.Burst(CFrame.lookAlong(center,-facing),radius,color,true))
	FrameOn(function()
		return center
	end, function()
		return math.max(size.X, size.Y, size.Z, HuntConfig.EGG_START_SIZE)
	end, facing)
	if not Fall(animal, ground) then
		return nil
	end
	Poof(animal, ground)

	local egg = HuntProps.BuildEgg(result.AnimalName, HuntConfig.EGG_START_SIZE, result.Mutation)
	if egg then
		HuntState.Track(egg)
		if not PopEgg(egg, ground, EggRotation(result.AnimalName, facing)) then
			return nil
		end
	end
	return { Egg = egg, Ground = ground, Facing = facing }
end

return HuntImpactController
