--!strict
--[[
	HuntRevealDetails

	The rest of the reveal card (port of Throw Food's ThrowRevealDetails).
	While the zoom plays only Skip ("Tap to skip") shows under the name; once
	the name is spelled out it goes and the rest comes in one after another
	(REVEAL_DETAIL_STAGGER apart):
	  Rarity    fades in under the name in its rarity gradient
	  Income    pops in and counts up from $0 to the animal's $/s
	  Size      pops in: the size tier ("LARGE") in the tier's colour, nothing
	            for the smallest
	  New       badge, only the first time this animal's been had: bursts in
	            from nothing, spinning into its designed tilt, with sparks
	  Continue  fades in, then keeps breathing until the card goes

	Reads from StarterGui.HuntGui:
	  Reveal   Rarity, Income, Size, Continue, Skip (TextLabels); New (badge
	           Frame, centre-anchored); Spark (hidden GuiBurst template)
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local HuntConfig = require(ReplicatedStorage.Shared.Configs.HuntConfig)

--//Packages
local GuiBurst = require(ReplicatedStorage.Shared.Packages.GuiBurst)
local GuiCountUp = require(ReplicatedStorage.Shared.Packages.GuiCountUp)
local GuiFadeUtils = require(ReplicatedStorage.Shared.Packages.GuiFadeUtils)
local GuiScaleUtils = require(ReplicatedStorage.Shared.Packages.GuiScaleUtils)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local RarityGradient = require(ReplicatedStorage.Shared.Packages.RarityGradient)
local TweenUtils = require(ReplicatedStorage.Shared.Packages.TweenUtils)

--//Modules
local HuntSounds = require(script.Parent.HuntSounds)
local HuntState = require(script.Parent.HuntState)

local HuntRevealDetails = {}

type Element = {
	Gui: GuiObject,
	Scale: UIScale,
	Fade: { GuiFadeUtils.FadableProperty },
	Rotation: number, -- as designed
}

local revealFrame: GuiObject
local spark: GuiObject
local rarityElement: Element
local income: Element
local size: Element
local new: Element
local continue: Element
local skip: Element

local tweens: { Tween } = {}

local function Track(tween: Tween): Tween
	table.insert(tweens, tween)
	return tween
end

local function CancelTweens()
	for _, tween in tweens do
		tween:Cancel()
	end
	table.clear(tweens)
end

local function Element(name: string): Element
	local gui = revealFrame:WaitForChild(name) :: GuiObject
	return {
		Gui = gui,
		Scale = GuiScaleUtils.Ensure(gui),
		Fade = GuiFadeUtils.CollectFadableProperties(gui),
		Rotation = gui.Rotation,
	}
end

-- Back to its designed look, hidden.
local function Reset(element: Element)
	element.Gui.Visible = false
	element.Gui.Rotation = element.Rotation
	element.Scale.Scale = 1
	for _, entry in element.Fade do
		(entry.instance :: any)[entry.property] = entry.original
	end
end

-- Grows in from nothing, overshooting a little.
local function PopIn(element: Element, duration: number): Tween
	element.Gui.Visible = true
	element.Scale.Scale = 0
	return Track(TweenUtils.Play(element.Scale, duration, Enum.EasingStyle.Back, Enum.EasingDirection.Out, { Scale = 1 }))
end

-- Fades from clear to its designed look (or back out, hiding it after).
local function Fade(element: Element, visible: boolean, duration: number)
	if visible then
		GuiFadeUtils.SnapFadableProperties(element.Fade, 1)
		element.Gui.Visible = true
	end
	local fades = GuiFadeUtils.TweenFadableProperties(element.Fade, function(entry)
		return if visible then entry.original else 1
	end, duration)
	for _, fade in fades do
		Track(fade)
	end
	if not visible and fades[1] then
		fades[1].Completed:Once(function(state)
			if state == Enum.PlaybackState.Completed then
				Reset(element)
			end
		end)
	end
end

local function Sparks(origin: UDim2, color: Color3, count: number, distance: number)
	spark.BackgroundColor3 = color
	if spark:IsA("ImageLabel") then
		spark.ImageColor3 = color
	end
	GuiBurst.Play(spark, revealFrame, origin, { Count = count, Distance = distance })
end

-- The rarity's gradient, lightened a little so it reads over the sunburst.
local function StyleRarity(label: TextLabel, rarity: string?)
	RarityGradient.Apply(label, rarity)
	local gradient = label:FindFirstChildOfClass("UIGradient")
	if gradient then
		local stops = {}
		for i, point in gradient.Color.Keypoints do
			stops[i] = ColorSequenceKeypoint.new(point.Time, point.Value:Lerp(Color3.new(1,1,1), 0.26))
		end
		gradient.Color = ColorSequence.new(stops)
	end
end

local function ShowRarity(rarity: string?)
	local label = rarityElement.Gui :: TextLabel
	label.Text = rarity or ""
	StyleRarity(label, rarity)
	Fade(rarityElement, true, HuntConfig.REVEAL_RARITY_FADE_TIME)
end

local function FormatIncome(moneyPerSecond: number): string
	return (HuntConfig.REVEAL_INCOME_TEXT:gsub("{money}", NumberFormat.FormatTenths(moneyPerSecond)))
end

-- Counts the income label up from 0 to `target`, quick then settling.
local function CountUp(target: number)
	GuiCountUp.Run(income.Gui :: TextLabel, target, HuntConfig.REVEAL_INCOME_COUNT_TIME, FormatIncome, function()
		return HuntState.Is("Reveal")
	end)
end

local function ShowIncome(moneyPerSecond: number)
	(income.Gui :: TextLabel).Text = FormatIncome(0)
	PopIn(income, HuntConfig.REVEAL_INCOME_POP_TIME)
	HuntSounds.Play(HuntConfig.REVEAL_INCOME_SOUND)
	task.spawn(CountUp, moneyPerSecond)
end

local function ShowSize(roll: number)
	local tier = AnimalsConfig.GetSizeTier(roll)
	local label = size.Gui :: TextLabel
	if tier.MinRoll == AnimalsConfig.SCALE_ROLL_MIN then
		return
	end
	label.Text = string.upper(tier.Name)
	label.TextColor3 = tier.Color:Lerp(Color3.new(1, 1, 1), 0.22)
	PopIn(size, HuntConfig.REVEAL_SIZE_POP_TIME)
	HuntSounds.Play(HuntConfig.REVEAL_SIZE_SOUND)
end

-- Bursts the badge in from nothing, overshooting, spinning REVEAL_BADGE_SPIN
-- degrees into its designed tilt, with sparks.
local function BurstBadge(element: Element, color: Color3, sound: string)
	local gui = element.Gui
	gui.Rotation = element.Rotation - HuntConfig.REVEAL_BADGE_SPIN
	PopIn(element, HuntConfig.REVEAL_BADGE_TIME)
	local info = TweenInfo.new(HuntConfig.REVEAL_BADGE_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	Track(TweenService:Create(gui, info, { Rotation = element.Rotation })):Play()
	Sparks(gui.Position, color, HuntConfig.REVEAL_BADGE_SPARKS, 0.25)
	HuntSounds.Play(sound)
end

-- Fades in, then breathes.
local function ShowContinue()
	Fade(continue, true, HuntConfig.REVEAL_CONTINUE_FADE_TIME)
	HuntSounds.Play(HuntConfig.REVEAL_CONTINUE_SOUND)
	local pulse = TweenInfo.new(HuntConfig.REVEAL_CONTINUE_PULSE_TIME / 2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
	Track(TweenService:Create(continue.Scale, pulse, { Scale = HuntConfig.REVEAL_CONTINUE_PULSE })):Play()
end

local function Stagger(): boolean
	task.wait(HuntConfig.REVEAL_DETAIL_STAGGER)
	return HuntState.Is("Reveal")
end

function HuntRevealDetails.Bind(frame: GuiObject)
	revealFrame = frame
	spark = frame:WaitForChild("Spark") :: GuiObject
	rarityElement = Element("Rarity")
	income = Element("Income")
	size = Element("Size")
	new = Element("New")
	continue = Element("Continue")
	skip = Element("Skip")
	spark.Visible = false
	HuntRevealDetails.Hide()
end

function HuntRevealDetails.Hide()
	CancelTweens()
	for _, element in { rarityElement, income, size, new, continue, skip } do
		Reset(element)
	end
end

-- "Tap to skip", while the zoom plays.
function HuntRevealDetails.ShowSkip()
	Fade(skip, true, HuntConfig.REVEAL_SKIP_FADE_TIME)
end

function HuntRevealDetails.HideSkip()
	if skip.Gui.Visible then
		Fade(skip, false, HuntConfig.REVEAL_SKIP_FADE_TIME)
	end
end

-- Brings the details in one after another. Yields until Continue is up;
-- returns false if the reveal ended first.
function HuntRevealDetails.Show(result: HuntConfig.Result): boolean
	local rarity = AnimalsConfig.GetRarity(result.AnimalName)
	ShowRarity(rarity)
	if not Stagger() then
		return false
	end
	ShowIncome(result.MoneyPerSecond)
	if not Stagger() then
		return false
	end
	ShowSize(result.Roll)
	if not Stagger() then
		return false
	end
	if result.IsNew then
		BurstBadge(new, RarityGradient.Color(rarity), HuntConfig.REVEAL_NEW_SOUND)
		if not Stagger() then
			return false
		end
	end
	ShowContinue()
	return true
end

return HuntRevealDetails
