--!strict
--[[
	HuntEggController

	The size climb and the hatch. The egg that dropped out of the shot animal
	grows a step at a time, roll 1 up to the server's size roll: every whole
	step pops it bigger, ticks a little higher and updates the labels over and
	under it - "[1 in N]", the odds of a roll that big, and the size tier
	("BIG", "LARGE") in its colour. Reaching a new tier pops the tier label
	harder with sparks and a sparkle. The camera keeps the egg framed as it
	grows.

	Then it hatches: it rocks harder and harder, ticking, and bursts in a
	quick white flash with a VFX burst, a boom, a shake and a vibration. The
	reveal (HuntRevealController) starts on that frame.

	Reads from StarterGui.HuntGui:
	  Egg   Frame (hidden; centred, the camera keeps the egg in the middle of
	        it); Odds (TextLabel, above the egg), Size (TextLabel, under it),
	        Spark (hidden GuiBurst template)
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local HuntConfig = require(ReplicatedStorage.Shared.Configs.HuntConfig)

--//Packages
local GuiBurst = require(ReplicatedStorage.Shared.Packages.GuiBurst)
local GuiScaleUtils = require(ReplicatedStorage.Shared.Packages.GuiScaleUtils)
local HapticUtils = require(ReplicatedStorage.Shared.Packages.HapticUtils)
local ModelUtils = require(ReplicatedStorage.Shared.Packages.ModelUtils)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local TweenUtils = require(ReplicatedStorage.Shared.Packages.TweenUtils)
local VFXUtils = require(ReplicatedStorage.Shared.Packages.VFXUtils)

--//Controllers
local CameraShakeController = require(script.Parent.Parent.Camera.CameraShakeController)
local FlashScreen = require(script.Parent.Parent.UIEffects.FlashScreen)

--//Modules
local HuntCamera = require(script.Parent.HuntCamera)
local HuntImpactController = require(script.Parent.HuntImpactController)
local HuntProps = require(script.Parent.HuntProps)
local HuntSounds = require(script.Parent.HuntSounds)
local HuntState = require(script.Parent.HuntState)

local HuntEggController = {}

-- Where the egg was when it burst, for the reveal's pull-out.
export type Hatched = {
	Center: Vector3,
	Size: number,
}

type Tier = { MinRoll: number, Name: string, Color: Color3 }

local eggFrame: GuiObject
local oddsLabel: TextLabel
local sizeLabel: TextLabel
local spark: GuiObject
local oddsScale: UIScale
local sizeScale: UIScale

local labelTweens: { [UIScale]: Tween } = {}

local function PopLabel(scale: UIScale, peak: number)
	local running = labelTweens[scale]
	if running then
		running:Cancel()
	end
	scale.Scale = peak
	labelTweens[scale] = TweenUtils.Play(scale, HuntConfig.LABEL_POP_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out, { Scale = 1 })
end

local function Sparks(label: GuiObject, color: Color3)
	spark.BackgroundColor3 = color
	if spark:IsA("ImageLabel") then
		spark.ImageColor3 = color
	end
	GuiBurst.Play(spark, eggFrame, label.Position, { Count = HuntConfig.TIER_SPARKS, Distance = 0.4 })
end

-- The labels for whole roll `step`. Returns the tier it's in.
local function ShowStep(step: number): Tier
	local odds = AnimalsConfig.GetRollOdds(step)
	oddsLabel.Visible = odds > 1
	oddsLabel.Text = (HuntConfig.EGG_ODDS_TEXT:gsub("{odds}", NumberFormat.Format(odds)))
	local tier = AnimalsConfig.GetSizeTier(step)
	sizeLabel.Text = string.upper(tier.Name)
	sizeLabel.TextColor3 = tier.Color
	PopLabel(oddsScale, HuntConfig.LABEL_POP)
	return tier
end

local function NewTier(tier: Tier)
	PopLabel(sizeScale, HuntConfig.LABEL_POP * HuntConfig.LABEL_POP)
	Sparks(sizeLabel, tier.Color)
	HuntSounds.Play(HuntConfig.TIER_SOUND)
end

-- Grows the egg to `size`, starting EGG_STEP_POP bigger and settling, its
-- bottom kept on `ground`. Yields `duration`.
local function GrowTo(egg: Model, ground: Vector3, size: number, duration: number): boolean
	local pop = HuntConfig.EGG_STEP_POP - 1
	return HuntState.Animate("Playing", duration, function(alpha)
		local settle = TweenUtils.Ease(math.min(alpha * duration / HuntConfig.LABEL_POP_TIME, 1), Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		HuntProps.SetLength(egg, size * (1 + pop * (1 - settle)))
		ModelUtils.AlignModelBottom(egg, ground)
	end)
end

local function EggCenter(egg: Model): Vector3
	local boundingBox = egg:GetBoundingBox()
	return boundingBox.Position
end

local function EggSize(egg: Model): number
	local _, size = egg:GetBoundingBox()
	return math.max(size.X, size.Y, size.Z)
end

-- Keeps the growing egg framed from `facing`.
local function Frame(egg: Model, facing: Vector3)
	HuntCamera.FrameOn(function()
		return HuntCamera.Framing(EggCenter(egg), EggSize(egg), facing, HuntConfig.EGG_CAMERA_DISTANCE, HuntConfig.EGG_CAMERA_HEIGHT)
	end, function()
		return EggCenter(egg)
	end, HuntConfig.EGG_CAMERA_TIME)
end

-- Steps the egg from roll SCALE_ROLL_MIN up to `roll`.
local function Climb(egg: Model, ground: Vector3, roll: number): boolean
	local first = AnimalsConfig.SCALE_ROLL_MIN
	local last = math.max(math.floor(roll), first)
	local steps = last - first + 1
	local stepTime = math.min(HuntConfig.CLIMB_STEP_TIME, HuntConfig.CLIMB_MAX_TIME / steps)
	local tier: Tier? = nil
	for step = first, last do
		local stepTier = ShowStep(step)
		if tier and stepTier ~= tier then
			NewTier(stepTier)
		end
		tier = stepTier
		local alpha = if steps > 1 then (step - first) / (steps - 1) else 1
		HuntSounds.Play(HuntConfig.CLIMB_SOUND, HuntSounds.PitchAt(HuntConfig.CLIMB_PITCH, alpha))
		-- The last whole step grows straight to the exact roll.
		local size = HuntConfig.GetEggSize(if step == last then roll else step)
		if not GrowTo(egg, ground, size, stepTime) then
			return false
		end
	end
	return true
end

-- Rocks the egg about its bottom, harder and harder, ticking each swing.
local function Wobble(egg: Model, ground: Vector3, facing: Vector3): boolean
	local rest = egg:GetPivot()
	local fromGround = CFrame.new(ground):ToObjectSpace(rest)
	local lastSide = 0
	return HuntState.Animate("Playing", HuntConfig.HATCH_WOBBLE_TIME, function(alpha, elapsed)
		local swing = math.sin(2 * math.pi * HuntConfig.HATCH_WOBBLE_SPEED * elapsed)
		local angle = math.rad(HuntConfig.HATCH_WOBBLE_ANGLE) * alpha * alpha * swing
		egg:PivotTo(CFrame.new(ground) * CFrame.fromAxisAngle(facing, angle) * fromGround)
		local side = if swing >= 0 then 1 else -1
		if side ~= lastSide then
			lastSide = side
			HuntSounds.Play(HuntConfig.HATCH_SOUND, HuntSounds.PitchAt(HuntConfig.HATCH_PITCH, alpha))
		end
	end)
end

local function Burst(egg: Model)
	task.spawn(FlashScreen.Flash, HuntConfig.HATCH_FLASH)
	local template = HuntProps.GetVFX(HuntConfig.HATCH_VFX)
	if template and template:IsA("Attachment") then
		VFXUtils.Burst(template, CFrame.new(EggCenter(egg)), {
			Size = math.clamp(EggSize(egg) / HuntConfig.REVEAL_VFX_SIZE, 0.6, 3),
		})
	end
	HuntSounds.Play(HuntConfig.HATCH_BURST_SOUND)
	CameraShakeController.Shake(HuntConfig.HATCH_SHAKE)
	HapticUtils.Play(HuntConfig.HATCH_HAPTIC)
	egg:Destroy()
end

local function HideLabels()
	for _, tween in labelTweens do
		tween:Cancel()
	end
	table.clear(labelTweens)
	if eggFrame then
		eggFrame.Visible = false
	end
end

function HuntEggController.Bind(gui: ScreenGui)
	eggFrame = gui:WaitForChild("Egg") :: GuiObject
	oddsLabel = eggFrame:WaitForChild("Odds") :: TextLabel
	sizeLabel = eggFrame:WaitForChild("Size") :: TextLabel
	spark = eggFrame:WaitForChild("Spark") :: GuiObject
	oddsScale = GuiScaleUtils.Ensure(oddsLabel)
	sizeScale = GuiScaleUtils.Ensure(sizeLabel)
	spark.Visible = false
	eggFrame.Visible = false
end

-- Climbs `landing`'s egg to `result.Roll` and hatches it. Yields until it
-- bursts; nil if the hunt ended first. Without an egg model it hatches on
-- the spot.
function HuntEggController.Play(result: HuntConfig.Result, landing: HuntImpactController.Landing): Hatched?
	local egg = landing.Egg
	if not egg then
		return { Center = landing.Ground, Size = HuntConfig.EGG_START_SIZE }
	end
	Frame(egg, landing.Facing)
	eggFrame.Visible = true
	ShowStep(AnimalsConfig.SCALE_ROLL_MIN)
	task.wait(HuntConfig.CLIMB_START_DELAY)
	local climbed = HuntState.Is("Playing") and Climb(egg, landing.Ground, result.Roll)
	if not (climbed and Wobble(egg, landing.Ground, landing.Facing)) then
		HideLabels()
		return nil
	end
	HideLabels()
	local hatched = { Center = EggCenter(egg), Size = EggSize(egg) }
	Burst(egg)
	return hatched
end

function HuntEggController.Hide()
	HideLabels()
end

return HuntEggController
