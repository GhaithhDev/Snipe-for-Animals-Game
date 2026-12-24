--[[
	ClaimShowcaseController

	The client half of ClaimShowcase: a card pops up in ClaimShowcase.Row for
	every bit of cash, range or animal the server says the player just
	got. The row is its own ScreenGui rather than part of HUD, so it still shows
	while a popup has the HUD hidden - which is exactly when daily, playtime and
	index rewards are claimed.

	Each card is a clone of its kind's template under Assets.ClaimShowcase,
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

-- Match the HUD's studded button face and shaded base.
local function StyleCard(card: GuiObject, kind: string, rarity: string?)
	local accent = if kind == Kinds.Cash then Color3.fromRGB(56, 238, 122)
		elseif kind == Kinds.Range then Color3.fromRGB(255, 89, 79)
		elseif rarity == "Common" then Color3.fromRGB(166, 186, 212)
		elseif rarity == "Secret" then Color3.fromRGB(81, 75, 107)
		elseif rarity == "Legendary" then Color3.fromRGB(255, 188, 29)
		else RarityGradient.Color(rarity)
	local white = Color3.new(1, 1, 1)
	RarityGradient.Clear(card)
	local corner = card:FindFirstChildOfClass("UICorner")
	if corner then corner:Destroy() end
	card.BackgroundTransparency = 0
	card.BackgroundColor3 = accent:Lerp(Color3.new(), 0.58)
	local outline = card:FindFirstChildOfClass("UIStroke")
	if outline then
		outline.Thickness = 0.027
		outline.Color = Color3.new()
	end

	local face = Instance.new("Frame")
	face.Name = "Main"
	face.BackgroundColor3 = white
	face.BorderSizePixel = 0
	face.Size = UDim2.fromScale(1, 0.93)
	face.ZIndex = card.ZIndex
	face.Parent = card
	if rarity == "Eternal" and RarityGradient.Get(rarity) then
		RarityGradient.Apply(face, rarity)
	else
		local gradient = Instance.new("UIGradient")
		gradient.Rotation = 90
		gradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, accent:Lerp(white, 0.12)),
			ColorSequenceKeypoint.new(0.72, accent:Lerp(white, 0.32)),
			ColorSequenceKeypoint.new(1, accent:Lerp(white, 0.64)),
		})
		gradient.Parent = face
	end
	local studs = Instance.new("ImageLabel")
	studs.Name = "Texture"
	studs.BackgroundTransparency = 1
	studs.Size = UDim2.fromScale(1, 1)
	studs.Image = "rbxassetid://119262118039663"
	studs.ScaleType = Enum.ScaleType.Tile
	studs.TileSize = UDim2.fromScale(0.8, 0.86)
	studs.ImageTransparency = 0.32
	studs.ZIndex = face.ZIndex
	studs.Parent = face
end

local function Fill(card: GuiObject, kind: string, value: any, mutation: string?): boolean
	local label = card:FindFirstChild("Label")
	local icon = card:FindFirstChild("Icon")
	if kind == Kinds.Animal then
		if typeof(value) ~= "string" or not AnimalsConfig.Pets[value] or not (icon and icon:IsA("ImageLabel")) then
			return false
		end
		if label then label:Destroy() end
		icon.Image = AnimalsConfig.GetAnimalImage(value, mutation)
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(0.5, 0.465)
		icon.Size = UDim2.fromScale(0.92, 0.92)
		icon.ScaleType = Enum.ScaleType.Fit
		StyleCard(card, kind, AnimalsConfig.GetRarity(value))
		return true
	end
	if not (label and label:IsA("TextLabel")) or typeof(value) ~= "number" then
		return false
	end
	if kind == Kinds.Cash then
		label.Text = `+${NumberFormat.Format(value)}`
	elseif kind == Kinds.Range then
		label.Text = `+{NumberFormat.Format(value)}`
	else
		return false
	end
	label.Position = UDim2.fromScale(0.5, 0.79)
	StyleCard(card, kind, nil)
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
