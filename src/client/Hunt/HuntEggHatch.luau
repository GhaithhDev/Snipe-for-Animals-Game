--!strict
--[[
	HuntEggHatch

	The hatch at the end of the size climb. The egg rocks harder and faster on
	its bottom, ticking each swing, while it slowly turns, heats up to an
	orange glow and the camera pushes in. Then it bursts in a quick white flash
	with a VFX burst, a boom, a shake and a vibration.

	The glow fills the outline Highlight the egg already wears, which
	WorldOutlineController gives every model with a WorldOutline attribute
	(HuntProps.BuildEgg sets it). Without one the egg hatches with no glow.

	Reads Shared.Assets.VFX.<HuntConfig.HATCH_VFX>, an Attachment built for
	VFXUtils.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local HuntConfig = require(ReplicatedStorage.Shared.Configs.HuntConfig)

--//Packages
local HapticUtils = require(ReplicatedStorage.Shared.Packages.HapticUtils)
local VFXUtils = require(ReplicatedStorage.Shared.Packages.VFXUtils)

--//Controllers
local CameraShakeController = require(script.Parent.Parent.Camera.CameraShakeController)
local FlashScreen = require(script.Parent.Parent.UIEffects.FlashScreen)

--//Modules
local HuntCamera = require(script.Parent.HuntCamera)
local HuntProps = require(script.Parent.HuntProps)
local HuntSounds = require(script.Parent.HuntSounds)
local HuntState = require(script.Parent.HuntState)

local HuntEggHatch = {}

-- Which way the egg leans, -1 to 1, swinging faster as the wobble goes on.
local function Swing(alpha: number, elapsed: number): number
	local start = HuntConfig.HATCH_WOBBLE_START
	-- The speed rises evenly, so the swings so far are its average times the time.
	local averageSpeed = HuntConfig.HATCH_WOBBLE_SPEED * (start + (1 - start) * alpha / 2)
	return math.sin(2 * math.pi * averageSpeed * elapsed)
end

-- Returns what sets how hot the egg glows, from 0 to 1.
local function Charger(egg: Model): (alpha: number) -> ()
	local glow = egg:FindFirstChildWhichIsA("Highlight", true)
	if not glow then
		return function() end
	end
	local color, transparency = glow.FillColor, glow.FillTransparency
	return function(alpha)
		glow.FillColor = color:Lerp(HuntConfig.HATCH_CHARGE_COLOR, alpha)
		glow.FillTransparency = transparency * (1 - HuntConfig.HATCH_CHARGE_FILL * alpha * alpha)
	end
end

-- Rocks `egg` about its bottom on `ground`, seen from `facing`, pushing the
-- camera in through `framed`. Yields; false if the hunt ended first.
function HuntEggHatch.Wobble(egg: Model, ground: Vector3, facing: Vector3, framed: HuntCamera.Framed): boolean
	local base = CFrame.new(ground)
	local fromGround = base:ToObjectSpace(egg:GetPivot())
	local charge = Charger(egg)
	local lastSide = 0
	return HuntState.Animate("Playing", HuntConfig.HATCH_WOBBLE_TIME, function(alpha, elapsed)
		local swing = Swing(alpha, elapsed)
		local build = alpha * alpha
		local lean = CFrame.fromAxisAngle(facing, math.rad(HuntConfig.HATCH_WOBBLE_ANGLE) * build * swing)
		local turn = CFrame.Angles(0, math.rad(HuntConfig.HATCH_TURN) * build, 0)
		egg:PivotTo(base * lean * turn * fromGround)
		framed.Push = HuntConfig.HATCH_PUSH_IN * alpha
		charge(alpha)
		local side = if swing >= 0 then 1 else -1
		if side ~= lastSide then
			lastSide = side
			HuntSounds.Play(HuntConfig.HATCH_SOUND, HuntSounds.PitchAt(HuntConfig.HATCH_PITCH, alpha))
		end
	end)
end

-- Bursts `egg` where it stands, and it's gone. Doesn't yield.
function HuntEggHatch.Burst(egg: Model, framed: HuntCamera.Framed)
	task.spawn(FlashScreen.Flash, HuntConfig.HATCH_FLASH)
	local template = HuntProps.GetVFX(HuntConfig.HATCH_VFX)
	if template and template:IsA("Attachment") then
		VFXUtils.Burst(template, CFrame.new(framed.Center), {
			Size = math.clamp(framed.Height / HuntConfig.REVEAL_VFX_SIZE, 0.6, 3),
		})
	end
	HuntSounds.Play(HuntConfig.HATCH_BURST_SOUND)
	CameraShakeController.Shake(HuntConfig.HATCH_SHAKE)
	HapticUtils.Play(HuntConfig.HATCH_HAPTIC)
	egg:Destroy()
end

return HuntEggHatch
