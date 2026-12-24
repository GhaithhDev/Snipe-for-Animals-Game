--!strict
--[[
	HuntDice

	The luck dice over the launch shot: "Luck x1" swells in the middle of the
	screen and docks at the top, one die per die the gun rolls tumbles in below
	it, they land one after another on the server's roll, and each result flies
	up into the total. The total's colours follow the best die counted so far.
	Update runs it all off the seconds since Show; nothing here decides a roll.
	Its timings and sizes are HuntConfig.DICE_SEQUENCE.

	The dice are drawn by DiceArt, the clovers beside the total by CloverArt.

	Reads from StarterGui.HuntGui.LuckSequence (hidden):
	  Shade            full-screen dark Frame
	  Title            Frame with a UIScale, the Total TextLabel (UIGradient,
	                   UIStroke) and the LeftClover and RightClover ImageLabels
	  Palettes         a UIGradient per die look: Normal, Gold, Rainbow
	  DieTemplate, ResultTemplate, SparkTemplate, CloverRowTemplate   hidden
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")

--//Configs
local GunsConfig = require(ReplicatedStorage.Shared.Configs.GunsConfig)
local HuntConfig = require(ReplicatedStorage.Shared.Configs.HuntConfig)

--//Packages
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)
local UIShine = require(ReplicatedStorage.Shared.Packages.UIShine)

--//Modules
local DiceArt = require(script.Parent.Parent.DiceArt)
local HuntSounds = require(script.Parent.HuntSounds)
local CloverArt = require(script.CloverArt)

local SEQ = HuntConfig.DICE_SEQUENCE
-- Die looks from plainest to best; a tier is a place in this list, from 0.
local LOOKS = { "Normal", "Gold", "Rainbow" }
local WHITE = Color3.new(1, 1, 1)

type Die = {
	Frame: any,
	Art: ImageLabel,
	Color: Color3,
	Faces: { number },
	Result: number,
	Tier: number,
	-- Seconds since Show: when it lands, and when its result joins the total.
	LandsAt: number,
	CountsAt: number,
	NextFlick: number,
	-- The "x5" that flies up, once it has landed.
	Tag: any?,
	Counted: boolean,
}

local HuntDice = {}

local root: any = nil
local dice: { Die } = {}
-- What this showing put on screen (nil while hidden).
local trove: any = nil
local bestTier = 0
-- The total's width as a share of its height.
local aspect = 3

local function smooth(alpha: number): number
	local a = math.clamp(alpha, 0, 1)
	return a * a * (3 - 2 * a)
end

local function tween(instance: Instance, duration: number, goal: { [string]: any }, style: Enum.EasingStyle?)
	TweenService:Create(instance, TweenInfo.new(duration, style or Enum.EasingStyle.Quad), goal):Play()
end

local function cloneShown(templateName: string): any
	local copy = trove:Clone(root:FindFirstChild(templateName))
	copy.Visible = true
	copy.Parent = root
	return copy
end

-- Outlines keep their weight on every screen, however big the text swells.
local function setOutline(label: any)
	local thickness = root.AbsoluteSize.Y * SEQ.OUTLINE
	label.UIStroke.Thickness = math.clamp(thickness, SEQ.OUTLINE_PIXELS.Min, SEQ.OUTLINE_PIXELS.Max)
end

local function setPalette(label: any, tier: number)
	local palette = root.Palettes:FindFirstChild(LOOKS[tier + 1])
	label.UIGradient.Color = palette.Color
	label.UIGradient.Rotation = palette.Rotation
end

------------------------------------------------------------------------
-- The total
------------------------------------------------------------------------

-- Keeps the clovers a fixed gap off either end of the text.
local function fitClovers()
	local gap = SEQ.CLOVER_GAP / aspect
	for icon, x in { [root.Title.LeftClover] = -gap, [root.Title.RightClover] = 1 + gap } do
		icon.Size = UDim2.fromScale(SEQ.CLOVER_SIZE / aspect, SEQ.CLOVER_SIZE)
		icon.Position = UDim2.fromScale(x, 0.5)
	end
end

local function showLuck(luck: number)
	local total = root.Title.Total
	total.Text = `Luck x{NumberFormat.Format(luck)}`
	local bounds = TextService:GetTextSize(total.Text, 100, Enum.Font.FredokaOne, Vector2.new(5000, 500))
	aspect = bounds.X / math.max(1, bounds.Y)
	setPalette(total, bestTier)
	fitClovers()
	CloverArt.Paint(root.Title.LeftClover, root.CloverRowTemplate, bestTier)
	CloverArt.Paint(root.Title.RightClover, root.CloverRowTemplate, bestTier)
end

-- `size` times its docked height, short of the screen's edges.
local function resizeTitle(size: number)
	local view = root.AbsoluteSize
	local height = math.min(view.Y * SEQ.TITLE_HEIGHT * size, view.X * SEQ.TITLE_MAX_WIDTH / (aspect + SEQ.TITLE_CLOVER_ROOM))
	root.Title.Size = UDim2.fromOffset(height * aspect, height)
end

local function placeTitle(t: number)
	local docked = smooth((t - SEQ.DOCK_START) / SEQ.DOCK_TIME)
	local size = SEQ.TITLE_SWELL + (1 - SEQ.TITLE_SWELL) * docked
	resizeTitle(size * smooth(t / SEQ.SWELL_TIME))
	root.Title.Position = UDim2.fromScale(0.5, SEQ.TITLE_START_Y + (SEQ.TITLE_Y - SEQ.TITLE_START_Y) * docked)
end

------------------------------------------------------------------------
-- The dice
------------------------------------------------------------------------

local function sparks(x: number, y: number, color: Color3)
	local look = SEQ.SPARKS
	local owner = trove
	for index = 1, look.Count do
		local angle = index * 2 * math.pi / look.Count
		local spark = cloneShown("SparkTemplate")
		spark.Position = UDim2.fromScale(x, y)
		spark.BackgroundColor3 = if index % 2 == 0 then color else WHITE
		tween(spark, look.Time, {
			Position = UDim2.fromScale(x + look.Spread.X * math.cos(angle), y + look.Spread.Y * math.sin(angle)),
			Rotation = spark.Rotation + 180,
			BackgroundTransparency = 1,
			Size = UDim2.new(),
		})
		task.delay(look.Time, function()
			owner:Remove(spark)
		end)
	end
end

local function newDie(name: string, result: number?, index: number, count: number): Die
	local config = GunsConfig.Dice[name]
	local frame = cloneShown("DieTemplate")
	frame.Visible = false
	local art: any = DiceArt.Mount(frame, config.Style, true)
	setOutline(art.Number)
	local order = (index - 1) / math.max(1, count - 1)
	return {
		Frame = frame,
		Art = art,
		Color = config.Color,
		Faces = config.Faces,
		Result = result or config.Faces[1],
		Tier = (table.find(LOOKS, config.Style) or 1) - 1,
		LandsAt = SEQ.FIRST_LAND + SEQ.LAND_SPREAD * order,
		CountsAt = SEQ.FIRST_COUNT + SEQ.COUNT_SPREAD * order,
		NextFlick = 0,
		Tag = nil,
		Counted = false,
	}
end

-- The share of the screen's width from one die to the next.
local function dieGap(): number
	local view = root.AbsoluteSize
	return math.min(SEQ.DIE_GAP, SEQ.DICE_ROW_WIDTH / math.max(1, #dice), SEQ.DIE_GAP_HEIGHT * view.Y / math.max(1, view.X))
end

local function placeDie(die: Die, index: number, t: number, x: number, gap: number)
	local frame = die.Frame
	frame.Visible = t > SEQ.ROLL_START and t < SEQ.DICE_LEAVE + SEQ.DICE_LEAVE_TIME
	local rolled = math.clamp((t - SEQ.ROLL_START) / (die.LandsAt - SEQ.ROLL_START), 0, 1)
	frame.Position = UDim2.fromScale(x, SEQ.DICE_Y - SEQ.DICE_HOP * math.sin(rolled * math.pi) ^ 4)
	local spun = 1 - (1 - rolled) ^ 2
	frame.Rotation = (if index % 2 == 0 then 1 else -1) * 360 * spun
	local squash = 0.5 + 0.5 * math.abs(math.cos(rolled * math.pi * SEQ.DICE_FLIPS))
	local grown = smooth((t - SEQ.ROLL_START) / SEQ.DICE_GROW_TIME) * (1 - smooth((t - SEQ.DICE_LEAVE) / SEQ.DICE_LEAVE_TIME))
	local height = SEQ.DIE_HEIGHT * grown
	frame.Size = UDim2.fromScale(gap * SEQ.DIE_WIDTH * squash, height * squash)
end

local function landDie(die: Die, x: number, gap: number, order: number)
	DiceArt.ShowFace(die.Art, die.Result)
	UIShine.die(die.Frame)
	sparks(x, SEQ.DICE_Y, die.Color)
	HuntSounds.Play(HuntConfig.DICE_LAND_SOUND, HuntSounds.PitchAt(HuntConfig.DICE_LAND_PITCH, order))
	local tag = cloneShown("ResultTemplate")
	tag.Size = UDim2.fromScale(gap, tag.Size.Y.Scale)
	tag.Text = `x{die.Result}`
	setOutline(tag)
	setPalette(tag, die.Tier)
	die.Tag = tag
end

-- Lifts off the die, then flies up into the total.
local function placeTag(die: Die, t: number, x: number)
	local flown = smooth((t - die.CountsAt + SEQ.TAG_FLY_TIME) / SEQ.TAG_FLY_TIME)
	local lifted = smooth((t - die.LandsAt) / SEQ.TAG_LIFT_TIME)
	local restY = SEQ.TAG_Y - SEQ.TAG_LIFT * lifted
	die.Tag.Position = UDim2.fromScale(x + (0.5 - x) * flown, restY + (SEQ.TITLE_Y - restY) * flown)
	die.Tag.Visible = t < die.CountsAt
end

local function countDie(die: Die, luck: number, isLast: boolean, t: number)
	die.Counted = true
	bestTier = math.max(bestTier, die.Tier)
	showLuck(luck)
	placeTitle(t)
	sparks(0.5, SEQ.TITLE_Y, die.Color)
	root.Title.UIScale.Scale = SEQ.COUNT_POP
	tween(root.Title.UIScale, SEQ.COUNT_POP_TIME, { Scale = 1 }, Enum.EasingStyle.Back)
	if isLast then
		tween(root.Shade, SEQ.SHADE_OUT_TIME, { BackgroundTransparency = 1 })
	end
end

------------------------------------------------------------------------

function HuntDice.Bind(gui: ScreenGui)
	HuntDice.Hide()
	root = gui:WaitForChild("LuckSequence")
	root.Visible = false
end

function HuntDice.Hide()
	if trove then
		trove:Destroy()
		trove = nil
	end
	if root then
		root.Visible = false
	end
	table.clear(dice)
end

-- Lays out the total and one hidden die per entry of `result.DiceNames`.
function HuntDice.Show(result: HuntConfig.Result)
	HuntDice.Hide()
	if not root then
		return
	end
	trove = Trove.new()
	root.Visible = true
	root.Shade.BackgroundTransparency = 1
	tween(root.Shade, SEQ.SHADE_IN_TIME, { BackgroundTransparency = SEQ.SHADE_TRANSPARENCY })
	root.Title.UIScale.Scale = 1
	setOutline(root.Title.Total)
	bestTier = 0
	for index, name in result.DiceNames do
		table.insert(dice, newDie(name, result.Dice[index], index, #result.DiceNames))
	end
	showLuck(1)
	placeTitle(0)
end

-- Call every frame of the launch with the seconds since Show.
function HuntDice.Update(t: number)
	if not trove then
		return
	end
	placeTitle(t)
	local gap = dieGap()
	local luck = 1
	local flicked = false
	for index, die in dice do
		luck *= die.Result
		local x = 0.5 + (index - (#dice + 1) / 2) * gap
		placeDie(die, index, t, x, gap)
		if t >= die.LandsAt and not die.Tag then
			landDie(die, x, gap, (index - 1) / math.max(1, #dice - 1))
		elseif not die.Tag and t > SEQ.ROLL_START and t > die.NextFlick then
			die.NextFlick = t + HuntConfig.DICE_FLICK_INTERVAL
			DiceArt.ShowFace(die.Art, die.Faces[math.random(#die.Faces)])
			flicked = true
		end
		if die.Tag then
			placeTag(die, t, x)
			if t >= die.CountsAt and not die.Counted then
				countDie(die, luck, index == #dice, t)
			end
		end
	end
	if flicked then
		HuntSounds.Play(HuntConfig.DICE_FLICK_SOUND)
	end
end

-- Slides the total away once the egg takes over.
function HuntDice.Dismiss()
	local showing = trove
	if not showing then
		return
	end
	tween(root.Title, SEQ.DISMISS_TIME, { Position = UDim2.fromScale(0.5, SEQ.DISMISS_Y) })
	task.delay(SEQ.DISMISS_TIME, function()
		-- Not if another shot's dice are up by now.
		if trove == showing then
			HuntDice.Hide()
		end
	end)
end

return HuntDice
