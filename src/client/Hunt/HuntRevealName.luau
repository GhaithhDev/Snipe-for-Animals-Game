--[[
	HuntRevealName

	The animal's name on the reveal card, spelled out while the camera pulls
	out in white capitals, a letter at a time, each one ticking a little higher
	and popping the name. On the last letter its mutation ("GOLD CHICKEN") takes
	its colours (MutationsConfig TitleColors) and the name pops big, bursting
	sparks in the rarity's colour.

	Reads from StarterGui.HuntGui:
	  Reveal   AnimalName (TextLabel), Spark (hidden GuiBurst template)
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

--//Configs
local HuntConfig = require(ReplicatedStorage.Shared.Configs.HuntConfig)
local MutationsConfig = require(ReplicatedStorage.Shared.Configs.MutationsConfig)

--//Packages
local RichText = require(ReplicatedStorage.Shared.Packages.RichText)
local GuiBurst = require(ReplicatedStorage.Shared.Packages.GuiBurst)
local GuiScaleUtils = require(ReplicatedStorage.Shared.Packages.GuiScaleUtils)
local RarityGradient = require(ReplicatedStorage.Shared.Packages.RarityGradient)
local TweenUtils = require(ReplicatedStorage.Shared.Packages.TweenUtils)

--//Modules
local HuntSounds = require(script.Parent.HuntSounds)
local HuntState = require(script.Parent.HuntState)

local HuntRevealName = {}

local revealFrame: GuiObject
local nameLabel: TextLabel
local nameScale: UIScale
local spark: GuiObject
local popTween: Tween? = nil

local function Letters(name: string): { string }
	local letters = {}
	for _, code in utf8.codes(name) do
		table.insert(letters, utf8.char(code))
	end
	return letters
end

-- The first `shown` of `letters` (spaces aside), as one string.
local function Masked(letters: { string }, shown: number): string
	local out, count = {}, 0
	for _, letter in letters do
		if letter == " " then
			table.insert(out, letter)
		else
			count += 1
			if count <= shown then
				table.insert(out, letter)
			end
		end
	end
	return table.concat(out)
end

local function CountLetters(letters: { string }): number
	local count = 0
	for _, letter in letters do
		if letter ~= " " then
			count += 1
		end
	end
	return count
end

-- Pops the name to `peak` and springs it back.
local function Pop(peak: number, duration: number)
	if popTween then
		popTween:Cancel()
	end
	nameScale.Scale = peak
	popTween = TweenUtils.Play(nameScale, duration, Enum.EasingStyle.Back, Enum.EasingDirection.Out, { Scale = 1 })
end

-- Letter `index` of `count` going up: the next one shown, a tick pitched
-- along REVEAL_LETTER_PITCH, a small pop.
local function ShowLetter(letters: { string }, index: number, count: number)
	nameLabel.Text = string.upper(Masked(letters, index))
	local pitch = HuntConfig.REVEAL_LETTER_PITCH
	local alpha = if count > 1 then (index - 1) / (count - 1) else 1
	HuntSounds.Play(HuntConfig.REVEAL_LETTER_SOUND, pitch.Min + (pitch.Max - pitch.Min) * alpha)
	Pop(HuntConfig.REVEAL_LETTER_POP, HuntConfig.REVEAL_LETTER_POP_TIME)
end

-- Sparks out of the name in `color`. GuiBurst clones the template as styled,
-- so it's tinted first.
local function BurstSparks(color: Color3)
	spark.BackgroundColor3 = color
	if spark:IsA("ImageLabel") then
		spark.ImageColor3 = color
	end
	GuiBurst.Play(spark, revealFrame, nameLabel.Position, { Count = HuntConfig.REVEAL_NAME_SPARKS, Distance = 0.7 })
end

function HuntRevealName.Bind(frame: GuiObject)
	revealFrame = frame
	nameLabel = frame:WaitForChild("AnimalName") :: TextLabel
	spark = frame:WaitForChild("Spark") :: GuiObject
	nameScale = GuiScaleUtils.Ensure(nameLabel)
	spark.Visible = false
end

-- All dashes, white.
function HuntRevealName.Reset(name: string)
	if popTween then
		popTween:Cancel()
		popTween = nil
	end
	nameLabel.RichText = false
	RarityGradient.Clear(nameLabel)
	nameScale.Scale = 1
	nameLabel.Text = Masked(Letters(name), 0)
end

-- Holds until `at` (os.clock) or a skip. Returns whether it was skipped.
local function WaitUntil(at: number, skipped: () -> boolean): boolean
	while os.clock() < at do
		if skipped() then
			return true
		end
		RunService.Heartbeat:Wait()
	end
	return skipped()
end

-- Spells `name` out evenly over `duration`, the last letter landing at the
-- end - or all of it at once as soon as `skipped` says so. Yields; returns
-- false if the reveal ended first.
function HuntRevealName.Spell(name: string, duration: number, skipped: () -> boolean): boolean
	local letters = Letters(name)
	local count = CountLetters(letters)
	local startedAt = os.clock()
	for index = 1, count do
		local skip = WaitUntil(startedAt + duration * (.28 + .72 * index / count), skipped)
		if not HuntState.Is("Reveal") then
			return false
		end
		ShowLetter(letters, if skip then count else index, count)
		if skip then
			break
		end
	end
	return true
end

-- The mutation's word at the front of the name takes its TitleColors, a letter each.
local function ColorMutation(mutation: string?)
	nameLabel.TextColor3 = Color3.new(1, 1, 1)
	local config = mutation and MutationsConfig.Mutations[mutation]
	if not config then
		return
	end
	local word = string.upper(config.DisplayName)
	if string.sub(nameLabel.Text, 1, #word) ~= word then
		return
	end
	local tinted = {}
	for index, letter in Letters(word) do
		local color = config.TitleColors[(index - 1) % #config.TitleColors + 1]
		table.insert(tinted, RichText.Colored(letter, color))
	end
	nameLabel.Text = table.concat(tinted) .. RichText.Escape(string.sub(nameLabel.Text, #word + 1))
	nameLabel.RichText = true
end

-- The full name lands: a big pop, sparks.
function HuntRevealName.Complete(rarity: string?, mutation: string?)
	ColorMutation(mutation)
	Pop(HuntConfig.REVEAL_NAME_POP, HuntConfig.REVEAL_NAME_POP_TIME)
	BurstSparks(RarityGradient.Color(rarity))
end

return HuntRevealName
