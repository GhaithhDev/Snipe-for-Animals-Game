--!strict
--[[
	HuntDice

	The luck dice at the top of the screen while the bullet flies: "Luck x1"
	over one die per die the gun rolls (GunsConfig), each in its die's colour.
	They pop in as the bullet leaves and tumble - the face flicking to a
	random one of its faces with a tick - then land one after another on the
	server's roll (HuntConfig.DICE_*): each landing pops the die, bursts
	sparks in its colour and plays a sound, higher for a higher face, and the
	total pops up to the faces multiplied so far. The total's colours climb
	through LUCK_COLORS. The luck goes into the egg's size roll.

	Reads from StarterGui.HuntGui:
	  Luck   Frame (its background takes the total's colour); Value
	         (TextLabel), Dice (Frame with a UIListLayout) holding Die (hidden
	         template: a Frame with a Face TextLabel), Spark (hidden GuiBurst
	         template)
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local GunsConfig = require(ReplicatedStorage.Shared.Configs.GunsConfig)
local HuntConfig = require(ReplicatedStorage.Shared.Configs.HuntConfig)

--//Packages
local GuiBurst = require(ReplicatedStorage.Shared.Packages.GuiBurst)
local GuiScaleUtils = require(ReplicatedStorage.Shared.Packages.GuiScaleUtils)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local TweenUtils = require(ReplicatedStorage.Shared.Packages.TweenUtils)

--//Modules
local HuntSounds = require(script.Parent.HuntSounds)

local HuntDice = {}

type Die = {
	Frame: GuiObject,
	Face: TextLabel,
	Scale: UIScale,
	Config: GunsConfig.Die,
	Result: number,
	Landed: boolean,
}

local luckFrame: GuiObject
local valueLabel: TextLabel
local diceRow: GuiObject
local dieTemplate: GuiObject
local spark: GuiObject
local luckScale: UIScale

local dice: { Die } = {}
local shownLuck = 1
local nextFlickAt = 0
local popTween: Tween? = nil
local rng = Random.new()

-- LUCK_COLORS' text and background colours at `luck`, blended between the
-- two tiers it sits between.
local function ColorsAt(luck: number): (Color3, Color3)
	local tiers = HuntConfig.LUCK_COLORS
	for index = #tiers, 1, -1 do
		local lower = tiers[index]
		if luck >= lower.Luck then
			local upper = tiers[index + 1]
			if not upper then
				return lower.Text, lower.Background
			end
			local alpha = (luck - lower.Luck) / (upper.Luck - lower.Luck)
			return lower.Text:Lerp(upper.Text, alpha), lower.Background:Lerp(upper.Background, alpha)
		end
	end
	return tiers[1].Text, tiers[1].Background
end

local function Display(luck: number)
	shownLuck = luck
	valueLabel.Text = `Luck x{NumberFormat.Format(luck)}`
	local text, background = ColorsAt(luck)
	valueLabel.TextColor3 = text
	luckFrame.BackgroundColor3 = background
end

-- Pops `scale` up to `peak` and springs it back.
local function Pop(scale: UIScale, peak: number): Tween
	scale.Scale = peak
	return TweenUtils.Play(scale, HuntConfig.DICE_LAND_POP_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out, { Scale = 1 })
end

-- How high `face` sits among its die's faces, 0 (lowest) to 1 (highest).
local function FaceRank(die: Die, face: number): number
	local below, total = 0, #die.Config.Faces
	for _, value in die.Config.Faces do
		if value < face then
			below += 1
		end
	end
	return if total > 1 then below / (total - 1) else 1
end

local function Land(die: Die)
	die.Landed = true
	die.Face.Text = tostring(die.Result)
	Pop(die.Scale, HuntConfig.DICE_LAND_POP)
	spark.BackgroundColor3 = die.Config.Color
	local center = die.Frame.AbsolutePosition + die.Frame.AbsoluteSize / 2 - luckFrame.AbsolutePosition
	local size = luckFrame.AbsoluteSize
	if size.X > 0 and size.Y > 0 then
		GuiBurst.Play(spark, luckFrame, UDim2.fromScale(center.X / size.X, center.Y / size.Y), {
			Count = HuntConfig.DICE_LAND_SPARKS,
			Distance = 0.5,
		})
	end
	HuntSounds.Play(HuntConfig.DICE_LAND_SOUND, HuntSounds.PitchAt(HuntConfig.DICE_LAND_PITCH, FaceRank(die, die.Result)))

	local luck = 1
	for _, other in dice do
		if other.Landed then
			luck *= other.Result
		end
	end
	Display(luck)
	if popTween then
		popTween:Cancel()
	end
	popTween = Pop(luckScale, HuntConfig.DICE_LAND_POP)
end

local function ClearDice()
	for _, die in dice do
		die.Frame:Destroy()
	end
	table.clear(dice)
end

function HuntDice.Bind(gui: ScreenGui)
	luckFrame = gui:WaitForChild("Luck") :: GuiObject
	valueLabel = luckFrame:WaitForChild("Value") :: TextLabel
	diceRow = luckFrame:WaitForChild("Dice") :: GuiObject
	dieTemplate = diceRow:WaitForChild("Die") :: GuiObject
	-- Waited for here, so every clone mid-flight already has it.
	dieTemplate:WaitForChild("Face")
	spark = luckFrame:WaitForChild("Spark") :: GuiObject
	luckScale = GuiScaleUtils.Ensure(luckFrame)
	dieTemplate.Visible = false
	spark.Visible = false
	luckFrame.Visible = false
end

-- Pops in with one tumbling die per entry of `result.DiceNames`.
function HuntDice.Show(result: HuntConfig.Result)
	ClearDice()
	Display(1)
	for index, dieName in result.DiceNames do
		local config = GunsConfig.Dice[dieName]
		local frame = dieTemplate:Clone()
		frame.BackgroundColor3 = config.Color
		frame.LayoutOrder = index
		frame.Visible = true
		frame.Parent = diceRow
		table.insert(dice, {
			Frame = frame,
			Face = frame:FindFirstChild("Face") :: TextLabel,
			Scale = GuiScaleUtils.Ensure(frame),
			Config = config,
			Result = result.Dice[index] or 1,
			Landed = false,
		})
	end
	luckFrame.Visible = true
	luckScale.Scale = 0
	if popTween then
		popTween:Cancel()
	end
	popTween = TweenUtils.Play(luckScale, HuntConfig.DICE_SHOW_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out, { Scale = 1 })
end

-- Call every frame of the flight with how far through it the bullet is (0
-- to 1): the dice still tumbling flick, and each lands at its moment.
function HuntDice.Update(progress: number)
	local flick = os.clock() >= nextFlickAt
	if flick then
		nextFlickAt = os.clock() + HuntConfig.DICE_FLICK_INTERVAL
	end
	local flicked = false
	for index, die in dice do
		if die.Landed then
			continue
		end
		local landAt = HuntConfig.DICE_FIRST_LAND + (index - 1) * HuntConfig.DICE_LAND_STAGGER
		if progress >= landAt then
			Land(die)
		elseif flick then
			die.Face.Text = tostring(die.Config.Faces[rng:NextInteger(1, #die.Config.Faces)])
			flicked = true
		end
	end
	if flicked then
		HuntSounds.Play(HuntConfig.DICE_FLICK_SOUND)
	end
end

-- Lands every die still tumbling (the bullet got there first).
function HuntDice.LandAll()
	for _, die in dice do
		if not die.Landed then
			Land(die)
		end
	end
end

-- The luck the landed dice add up to so far.
function HuntDice.Luck(): number
	return shownLuck
end

-- Shrinks away (the reverse of Show) once the egg takes over.
function HuntDice.Dismiss()
	if popTween then
		popTween:Cancel()
	end
	local shrink = TweenUtils.Play(luckScale, HuntConfig.DICE_SHOW_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.In, { Scale = 0 })
	popTween = shrink
	shrink.Completed:Once(function(state)
		if state == Enum.PlaybackState.Completed then
			HuntDice.Hide()
		end
	end)
end

function HuntDice.Hide()
	if popTween then
		popTween:Cancel()
		popTween = nil
	end
	ClearDice()
	if luckFrame then
		luckFrame.Visible = false
	end
end

return HuntDice
