--[[
	ClaimShowcaseController

	The client half of ClaimShowcase: a card pops up in ClaimShowcase.Row for
	every bit of cash, range or animal the server says the player just
	got. The row is its own ScreenGui rather than part of HUD, so it still shows
	while a popup has the HUD hidden - which is exactly when daily, playtime and
	index rewards are claimed.

	Each card is a clone of its kind's template under Shared.Assets.ClaimShowcase
	(Cash and Range with a Label, Animal with an Icon, all with a studded face
	Main; an animal's card is tinted for its rarity),
	grows in from nothing to the template's size, stays DISPLAY_TIME and shrinks
	back out. Cards line up in arrival order; past MAX_VISIBLE the oldest leaves
	early to make room.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local ClaimShowcaseConfig = require(ReplicatedStorage.Shared.Configs.ClaimShowcaseConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local InstanceUtils = require(ReplicatedStorage.Shared.Packages.InstanceUtils)
local RarityGradient = require(ReplicatedStorage.Shared.Packages.RarityGradient)
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

--//Modules
local UIRef = require(script.Parent.UIRef)

local Kinds = ClaimShowcaseConfig.Kinds

local ClaimShowcaseController = {}

local row: Frame
local templates: Instance

-- Cards on screen and not yet leaving, oldest first.
local shown: { GuiObject } = {}
local nextLayoutOrder = 0

-- Tints an animal's card for its rarity.
local function TintCard(card: any, rarity: string)
	local color = ClaimShowcaseConfig.RARITY_COLORS[rarity] or RarityGradient.Color(rarity)
	card.BackgroundColor3 = color:Lerp(Color3.new(), ClaimShowcaseConfig.BASE_SHADE)
	if ClaimShowcaseConfig.GRADIENT_RARITIES[rarity] and RarityGradient.Get(rarity) then
		RarityGradient.Apply(card.Main, rarity)
		return
	end
	local points = {}
	for index, stop in ClaimShowcaseConfig.FACE_TINT do
		points[index] = ColorSequenceKeypoint.new(stop.At, color:Lerp(Color3.new(1, 1, 1), stop.Lighten))
	end
	card.Main.UIGradient.Color = ColorSequence.new(points)
end

local function FillAnimal(card: any, name: any, mutation: string?): boolean
	if typeof(name) ~= "string" or not AnimalsConfig.Pets[name] then
		return false
	end
	card.Icon.Image = AnimalsConfig.GetAnimalImage(name, mutation)
	TintCard(card, AnimalsConfig.GetRarity(name))
	return true
end

-- Returns false for a value the card can't show.
local function Fill(card: any, kind: string, value: any, mutation: string?): boolean
	if kind == Kinds.Animal then
		return FillAnimal(card, value, mutation)
	end
	if typeof(value) ~= "number" then
		return false
	end
	local amount = NumberFormat.Format(value)
	card.Label.Text = if kind == Kinds.Cash then `+${amount}` else `+{amount}`
	return true
end

local function PopOut(card: GuiObject)
	local index = table.find(shown, card)
	if not index then
		return -- already leaving
	end
	table.remove(shown, index)

	local tween = TweenService:Create(card, ClaimShowcaseConfig.POP_OUT_TWEEN, { Size = UDim2.new() })
	tween.Completed:Once(function()
		card:Destroy()
	end)
	tween:Play()
end

local function Show(kind: string, value: any, mutation: string?)
	local template = templates:FindFirstChild(kind)
	if not (template and template:IsA("GuiObject")) then
		return
	end

	local card = template:Clone()
	if not Fill(card, kind, value, mutation) then
		card:Destroy()
		return
	end

	local fullSize = card.Size
	card.Size = UDim2.new()
	nextLayoutOrder += 1
	card.LayoutOrder = nextLayoutOrder
	card.Parent = row
	TweenService:Create(card, ClaimShowcaseConfig.POP_IN_TWEEN, { Size = fullSize }):Play()

	table.insert(shown, card)
	while #shown > ClaimShowcaseConfig.MAX_VISIBLE do
		PopOut(shown[1])
	end
	task.delay(ClaimShowcaseConfig.DISPLAY_TIME, PopOut, card)
end

function ClaimShowcaseController.Start()
	row = UIRef.Await({ "ClaimShowcase", "Row" }) :: Frame
	templates = InstanceUtils.AwaitPath(ReplicatedStorage, { "Shared", "Assets", "ClaimShowcase" }, "ClaimShowcase")
	-- RarityGradient reads Assets.Gradients without waiting, so let it arrive first.
	InstanceUtils.AwaitPath(ReplicatedStorage, { "Shared", "Assets", "Gradients" }, "ClaimShowcase")

	Net:Connect(RemoteConfig.Notifications.ClaimShowcase.Name, Show)
end

return ClaimShowcaseController
