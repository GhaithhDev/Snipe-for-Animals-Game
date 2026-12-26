--!strict
--[[
	HuntEggController

	The size climb and the hatch. The egg that dropped out of the shot animal
	grows a step at a time, roll 1 up to the server's size roll: every whole
	step pops it bigger, ticks a little higher and updates the labels over and
	under it - "[1 in N]", the odds of a roll that big, and the size tier
	("BIG", "LARGE") in its colour. Reaching a new tier pops the tier label
	harder with sparks and a sparkle, and a pulse in its colour bursts round
	the egg. The camera holds the egg at a set share of the screen as it grows.

	Then it hatches (HuntEggHatch), and the reveal (HuntRevealController)
	starts on the frame it bursts.

	Reads from StarterGui.HuntGui:
	  Egg   Frame (hidden; centred, the camera keeps the egg in the middle of
	        it); Odds (TextLabel, above the egg), Size (TextLabel, under it),
	        Spark (hidden GuiBurst template)
	Reads Shared.Assets.VFX.EggPulse, an Attachment built for VFXUtils.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local HuntConfig = require(ReplicatedStorage.Shared.Configs.HuntConfig)

--//Packages
local GuiBurst = require(ReplicatedStorage.Shared.Packages.GuiBurst)
local GuiScaleUtils = require(ReplicatedStorage.Shared.Packages.GuiScaleUtils)
local ModelUtils = require(ReplicatedStorage.Shared.Packages.ModelUtils)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local TweenUtils = require(ReplicatedStorage.Shared.Packages.TweenUtils)
local VFXUtils = require(ReplicatedStorage.Shared.Packages.VFXUtils)

--//Modules
local HuntCamera = require(script.Parent.HuntCamera)
local HuntEggHatch = require(script.Parent.HuntEggHatch)
local HuntImpactController = require(script.Parent.HuntImpactController)
local HuntProps = require(script.Parent.HuntProps)
local HuntRevealHype = require(script.Parent.HuntRevealHype)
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
	oddsLabel.TextColor3 = if step < 3 then Color3.new(1,1,1) else Color3.fromRGB(108,208,255)
	sizeLabel.Visible = tier.MinRoll > AnimalsConfig.SCALE_ROLL_MIN
	sizeLabel.Text = string.upper(tier.Name)
	sizeLabel.TextColor3 = tier.Color
	PopLabel(oddsScale, HuntConfig.LABEL_POP)
	return tier
end

local function NewTier(tier: Tier)
	PopLabel(sizeScale, HuntConfig.LABEL_POP * HuntConfig.LABEL_POP)
	Sparks(sizeLabel, tier.Color)
	local callout = sizeLabel:Clone()
	callout.Name = "TierCallout"
	callout.Text ..= "!"
	callout.Position = UDim2.fromScale(.5,.62)
	callout.Rotation = -12
	callout.Size = UDim2.fromScale(.57,.115)
	GuiScaleUtils.Ensure(callout).Scale = 1
	callout.Parent = eggFrame
	TweenUtils.Play(callout,.48,Enum.EasingStyle.Quad,Enum.EasingDirection.Out,{
		Position=UDim2.fromScale(.03,.49),TextTransparency=1,Rotation=-5})
	local stroke = callout:FindFirstChildOfClass("UIStroke")
	if stroke then TweenUtils.Play(stroke,.48,Enum.EasingStyle.Quad,Enum.EasingDirection.In,{Transparency=1}) end
	game:GetService("Debris"):AddItem(callout,.5)
	HuntSounds.Play(HuntConfig.TIER_SOUND)
end

-- Grows the egg to `size`, starting EGG_STEP_POP bigger and settling, its
-- bottom kept on `ground`. Yields `duration`.
local function GrowTo(egg: Model, ground: Vector3, size: number, duration: number): boolean
	local pop = HuntConfig.EGG_STEP_POP - 1
	return HuntState.Animate("Playing", duration, function(alpha)
		local settle = TweenUtils.Ease(math.min(alpha * duration / HuntConfig.LABEL_POP_TIME, 1), Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		HuntProps.SetLength(egg, size * (1 + pop * (1 - settle)))
		-- Keep the shell over the landing point even with an asymmetric tail.
		local pivot = egg:GetPivot()
		local height = pivot.Position.Y - ModelUtils.GetModelBottom(egg)
		egg:PivotTo(CFrame.new(ground + Vector3.yAxis * height) * pivot.Rotation)
	end)
end

local function EggCenter(egg: Model): Vector3
	local boundingBox = egg:GetBoundingBox()
	local body = egg:GetPivot().Position
	return Vector3.new(body.X, boundingBox.Position.Y, body.Z)
end

local function EggSize(egg: Model): number
	local _, size = egg:GetBoundingBox()
	return math.max(size.X, size.Y, size.Z)
end

-- A ring and stars round the egg in `color`, sized to where it's growing to.
local function Pulse(framed: HuntCamera.Framed, color: Color3)
	local template = HuntProps.GetVFX(HuntConfig.EGG_PULSE_VFX)
	if template and template:IsA("Attachment") then
		VFXUtils.Burst(template, CFrame.new(framed.Center), {
			Size = framed.Height / HuntConfig.EGG_PULSE_SIZE,
			Tint = color,
		})
	end
end

-- Steps the egg from roll SCALE_ROLL_MIN up to `roll`, `framed` (what the
-- camera follows) going straight to each step's settled size.
local function Climb(egg: Model, ground: Vector3, roll: number, framed: HuntCamera.Framed): boolean
	local first = AnimalsConfig.SCALE_ROLL_MIN
	local last = math.max(math.floor(roll), first)
	local steps = last - first + 1
	local stepTime = math.min(HuntConfig.CLIMB_STEP_TIME, HuntConfig.CLIMB_MAX_TIME / steps)
	local tier: Tier? = nil
	local startSize = EggSize(egg)
	local start = table.clone(framed)
	for step = first, last do
		local stepTier = ShowStep(step)
		-- The last whole step grows straight to the exact roll.
		local size = HuntConfig.GetEggSize(if step == last then roll else step)
		local ratio = size / startSize
		framed.Height = start.Height * ratio
		framed.Width = start.Width * ratio
		framed.Depth = start.Depth * ratio
		framed.Center = ground + Vector3.yAxis * framed.Height / 2
		if stepTier ~= tier then
			Pulse(framed, stepTier.Color)
			if tier then
				NewTier(stepTier)
			end
		end
		tier = stepTier
		local alpha = if steps > 1 then (step - first) / (steps - 1) else 1
		HuntSounds.Play(HuntConfig.CLIMB_SOUND, HuntSounds.PitchAt(HuntConfig.CLIMB_PITCH, alpha))
		if not GrowTo(egg, ground, size, stepTime) then
			return false
		end
	end
	return true
end

local function HideLabels()
	RunService:UnbindFromRenderStep("HuntEggLabels")
	if eggFrame and eggFrame.Visible then
		HuntRevealHype.Clear()
		for _,child in eggFrame:GetChildren() do
			if child.Name=="TierCallout" then child:Destroy() end
		end
	end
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
	local framed = HuntCamera.Measure(egg, EggCenter(egg), landing.Facing)
	HuntCamera.FillFrame(framed, landing.Facing, HuntConfig.EGG_FRAMING, HuntConfig.EGG_CAMERA_TIME)
	eggFrame.Visible = true
	HuntRevealHype.Rays(egg,true)
	oddsLabel.AnchorPoint = Vector2.new(.5,1)
	sizeLabel.AnchorPoint = Vector2.new(.5,0)
	sizeLabel.Size = UDim2.fromScale(.94,.092)
	oddsLabel.Size = UDim2.fromScale(1,.116)
	-- The odds ride just above the egg and the size just below it as it grows.
	RunService:BindToRenderStep("HuntEggLabels",Enum.RenderPriority.Camera.Value+6,function()
		local camera = workspace.CurrentCamera
		if not camera or not egg.Parent or eggFrame.AbsoluteSize.Y<1 then return end
		local box, bounds = egg:GetBoundingBox()
		local center = Vector3.new(framed.Center.X, box.Position.Y, framed.Center.Z)
		local half = camera.CFrame.UpVector * bounds.Y * 0.5
		-- Screen points, which leave out the top bar the way AbsolutePosition does.
		local top = camera:WorldToScreenPoint(center + half)
		local bottom = camera:WorldToScreenPoint(center - half)
		local y,h = eggFrame.AbsolutePosition.Y,eggFrame.AbsoluteSize.Y
		oddsLabel.Position = UDim2.fromScale(.5,math.clamp((top.Y-y)/h-.035,.025,.34))
		sizeLabel.Position = UDim2.fromScale(.5,math.clamp((bottom.Y-y)/h+.035,.66,1))
	end)
	ShowStep(AnimalsConfig.SCALE_ROLL_MIN)
	task.wait(HuntConfig.CLIMB_START_DELAY)
	local climbed = HuntState.Is("Playing") and Climb(egg, landing.Ground, result.Roll, framed)
	if not (climbed and HuntEggHatch.Wobble(egg, landing.Ground, landing.Facing, framed)) then
		HideLabels()
		return nil
	end
	HideLabels()
	local hatched = { Center = framed.Center, Size = EggSize(egg) }
	HuntEggHatch.Burst(egg, framed)
	return hatched
end

function HuntEggController.Hide()
	HideLabels()
end

return HuntEggController
