--!strict
--[[
	GunShopController

	Main.Frames.GunShop: every gun on the ladder as a tall card in a
	sideways-scrolling strip, cheapest first (port of Kill Zombies'
	WeaponShopController). Opening it scrolls to the next gun to buy (or the
	one in hand once everything is owned), or, through ShowGun (the "you can
	afford it" popup's button), to that gun.

	It opens from the HUD icon (the frame's ToggleButton ObjectValue points at
	it; CloseButton at its Header X, both wired by PopupController), or by
	walking into the gun stall (Workspace.Functional.OpenFrames.GunShop).

	A card is a clone of the hidden List.GunCard template. What it shows sits
	in its Content frame (the List's UIListLayout owns the card's own layout):
	  GunName          TextLabel
	  Preview          ViewportFrame: Shared.Assets.Guns.<gun> in side view (hidden when the gun has an Image)
	  Icon             ImageLabel: the gun's Image (GunsConfig), if it has one
	  LuckPill.Luck    the best luck its dice can roll
	  Dice             Frame with a UIListLayout holding Die (hidden template:
	                   a Frame with a Face TextLabel), one per die in its colour
	  Buy              the raised two-look Cash button (RaisedButton): the price
	                   on the next gun (green when affordable), LOCKED past it,
	                   EQUIP once owned; hidden on the one in hand
	  EquippedLabel    shown in Buy's place on the one in hand
	  Stroke,          the card's outline, swapped for the gold EquippedStroke
	  EquippedStroke   on the one in hand
	  UIGradient       the card's background, in its rarity's colour
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local GunShopConfig = require(ReplicatedStorage.Shared.Configs.GunShopConfig)
local GunsConfig = require(ReplicatedStorage.Shared.Configs.GunsConfig)

--//Packages
local GuiScrollUtils = require(ReplicatedStorage.Shared.Packages.GuiScrollUtils)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local RarityGradient = require(ReplicatedStorage.Shared.Packages.RarityGradient)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)
local ViewportPreview = require(ReplicatedStorage.Shared.Packages.ViewportPreview)

--//Controllers
local PopupController = require(script.Parent.Parent.UI.PopupController)
local RaisedButton = require(script.Parent.Parent.UI.RaisedButton)
local UIRef = require(script.Parent.Parent.UI.UIRef)
local GunLadderClient = require(script.Parent.GunLadderClient)

local localPlayer = Players.LocalPlayer

local CARD = GunShopConfig.CARD

local GunShopController = {}

local frame: Frame? = nil
local list: ScrollingFrame
local cards: { [string]: GuiObject } = {}
-- The gun ShowGun asked the next opening to scroll to.
local focusGun: string? = nil

local function Content(card: Instance): Instance
	return card:FindFirstChild("Content") or card
end

local function SetText(card: Instance, name: string, text: string)
	local label = Content(card):FindFirstChild(name, true)
	if label and label:IsA("TextLabel") then
		label.Text = text
	end
end

local function GetBuyButton(card: Instance?): GuiButton?
	local button = card and Content(card):FindFirstChild("Buy")
	return if button and button:IsA("GuiButton") then button else nil
end

-- The gold outline and the "Equipped" label on the one in hand; the plain
-- outline and the button everywhere else.
local function SetEquippedLook(card: Instance, button: GuiButton, equipped: boolean)
	local plain = Content(card):FindFirstChild("Stroke")
	local gold = Content(card):FindFirstChild("EquippedStroke")
	if plain and plain:IsA("UIStroke") and gold and gold:IsA("UIStroke") then
		plain.Enabled = not equipped
		gold.Enabled = equipped
	end
	button.Visible = not equipped
	local label = Content(card):FindFirstChild("EquippedLabel")
	if label and label:IsA("GuiObject") then
		label.Visible = equipped
	end
end

local function RefreshCard(gunName: string, card: GuiObject)
	local button = GetBuyButton(card)
	if not button then
		return
	end
	local equipped = gunName == GunLadderClient.GetEquipped()
	SetEquippedLook(card, button, equipped)
	if equipped then
		return
	elseif GunLadderClient.Owns(gunName) then
		RaisedButton.SetText(button, CARD.EQUIP_TEXT)
		RaisedButton.SetReady(button, true)
	elseif gunName ~= GunLadderClient.GetNext() then
		RaisedButton.SetText(button, CARD.LOCKED_TEXT)
		RaisedButton.SetReady(button, false)
	else
		local price = GunsConfig.Guns[gunName].Price
		local text = if GunLadderClient.IsBuying()
			then CARD.BUYING_TEXT
			else TextTemplate.Fill(CARD.PRICE_TEXT, { price = NumberFormat.Format(price) })
		RaisedButton.SetText(button, text)
		RaisedButton.SetReady(button, RaisedButton.CanAfford(price))
	end
end

local function Refresh()
	for gunName, card in cards do
		RefreshCard(gunName, card)
	end
end

local function OnCardClicked(gunName: string)
	if GunLadderClient.IsBuying() or gunName == GunLadderClient.GetEquipped() then
		return
	end
	if GunLadderClient.Owns(gunName) then
		GunLadderClient.Equip(gunName)
	elseif gunName == GunLadderClient.GetNext() then
		-- The purchase's flash and confetti want the screen, so the shop gets
		-- out of their way first.
		if RaisedButton.CanAfford(GunsConfig.Guns[gunName].Price) and frame then
			PopupController.Close(frame)
		end
		GunLadderClient.Buy(gunName)
	end
end

-- The gun ShowGun asked for, else the next one to buy, else the one in hand.
local function GunToShow(): string
	local focused = focusGun
	focusGun = nil
	return focused or GunLadderClient.GetNext() or GunLadderClient.GetEquipped()
end

local function ScrollToShown()
	local card = cards[GunToShow()]
	if card then
		-- Measured from the card's actual place in the strip, not its
		-- LayoutOrder, so gaps in the ordering don't throw it off.
		local step = card.AbsoluteSize.X + math.floor(list.AbsoluteWindowSize.X * CARD.CARD_GAP)
		local offset = card.AbsolutePosition.X - list.AbsolutePosition.X + list.CanvasPosition.X
		list.CanvasPosition = Vector2.new(math.max(0, offset - CARD.SCROLL_LEAD * step - math.floor(list.AbsoluteWindowSize.X * CARD.STRIP_EDGE)), 0)
	end
end

-- The card's background gradient and luck pill in the gun's rarity colour.
local function PaintRarity(card: GuiObject, gun: GunsConfig.Gun)
	local color = RarityGradient.Color(gun.Rarity)
	local black = Color3.new(0, 0, 0)
	local content = Content(card)
	local gradient = content:FindFirstChildOfClass("UIGradient")
	if gradient then
		gradient.Color = ColorSequence.new(color:Lerp(black, CARD.BACKGROUND_DARKEN), color)
	end
	local pill = content:FindFirstChild("LuckPill")
	if pill and pill:IsA("GuiObject") then
		pill.BackgroundColor3 = color:Lerp(black, CARD.PILL_DARKEN)
	end
end

-- One die per die the gun rolls, in its colour, showing its best face.
local function FillDice(card: GuiObject, gun: GunsConfig.Gun)
	local row = Content(card):FindFirstChild("Dice")
	local template = row and row:FindFirstChild("Die")
	if not (row and template and template:IsA("GuiObject")) then
		return
	end
	template.Visible = false
	for index, dieName in gun.Dice do
		local die = GunsConfig.Dice[dieName]
		local copy = template:Clone()
		copy.BackgroundColor3 = die.Color
		copy.LayoutOrder = index
		copy.Visible = true
		local face = copy:FindFirstChild("Face")
		if face and face:IsA("TextLabel") then
			face.Text = tostring(math.max(table.unpack(die.Faces)))
		end
		copy.Parent = row
	end
end

local function FillPicture(card: GuiObject, gunName: string, gun: GunsConfig.Gun)
	local icon = Content(card):FindFirstChild("Icon")
	local preview = Content(card):FindFirstChild("Preview")
	local hasImage = gun.Image ~= ""
	if icon and icon:IsA("ImageLabel") then
		icon.Visible = hasImage
		icon.Image = gun.Image
	end
	if preview and preview:IsA("ViewportFrame") then
		preview.Visible = not hasImage
		local guns = ReplicatedStorage.Shared.Assets:FindFirstChild("Guns")
		local template = guns and guns:FindFirstChild(gunName)
		if not hasImage and template and template:IsA("Model") then
			-- Gun models run along local Y with Z towards the sights.
			ViewportPreview.ShowSide(preview, template, CARD.PREVIEW)
		end
	end
end

local function FillCard(card: GuiObject, gunName: string)
	local gun = GunsConfig.Guns[gunName]
	PaintRarity(card, gun)
	SetText(card, "GunName", gunName)
	SetText(card, "Luck", TextTemplate.Fill(CARD.LUCK_TEXT, {
		luck = NumberFormat.Format(GunsConfig.MaxLuck(gun)),
		dice = #gun.Dice,
	}))
	FillDice(card, gun)
	FillPicture(card, gunName, gun)
end

-- The template sits hidden in the List itself (a hidden child takes no room in
-- the UIListLayout), so each copy is shown.
local function BuildCards()
	local template = list:WaitForChild("GunCard") :: GuiObject
	template.Visible = false
	for index, gunName in GunsConfig.Ordered do
		local card = template:Clone()
		card.Name = gunName
		card.LayoutOrder = index
		card.Visible = true
		FillCard(card, gunName)
		local button = GetBuyButton(card)
		if button then
			button.Activated:Connect(function()
				OnCardClicked(gunName)
			end)
		end
		card.Parent = list
		cards[gunName] = card
	end
end

-- The gun's card's raised Buy button, while it's for sale (the tutorial
-- spotlights it).
function GunShopController.GetBuyButton(gunName: string): GuiButton?
	local button = GetBuyButton(cards[gunName])
	return if button and button.Visible then button else nil
end

-- Opens the shop scrolled to `gunName` (the "you can afford it" popup).
function GunShopController.ShowGun(gunName: string)
	if not frame then
		return
	end
	focusGun = gunName
	if frame.Visible then
		ScrollToShown()
	else
		PopupController.Open(frame)
	end
end

function GunShopController.Start()
	UIRef.OnReady({ "Main", "Frames", "GunShop" }, function(resolved)
		local shopFrame = resolved :: Frame
		frame = shopFrame
		list = shopFrame:WaitForChild("List") :: ScrollingFrame
		local layout = list:WaitForChild("UIListLayout") :: UIListLayout
		local padding = list:WaitForChild("UIPadding") :: UIPadding
		BuildCards()
		-- CARDS_VISIBLE cards (and the gaps between them) fill the strip.
		local function fitCards()
			local width = list.AbsoluteWindowSize.X
			local gap = math.floor(width * CARD.CARD_GAP)
			local edge = math.floor(width * CARD.STRIP_EDGE)
			local visible = CARD.CARDS_VISIBLE
			local cardWidth = math.floor((width - 2 * edge - (visible - 1) * gap) / visible)
			for _, card in cards do
				card.Size = UDim2.new(0, cardWidth, CARD.CARD_HEIGHT, 0)
			end
		end
		list:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(fitCards)
		fitCards()
		GuiScrollUtils.FitSidewaysStrip(list, layout, padding, CARD.CARD_GAP, CARD.STRIP_EDGE)

		shopFrame:GetPropertyChangedSignal("Visible"):Connect(function()
			if shopFrame.Visible then
				Refresh()
				ScrollToShown()
			end
		end)
		Refresh()
	end)

	GunLadderClient.Changed:Connect(Refresh)
	-- Cash changing only moves the can-afford colour.
	localPlayer:GetAttributeChangedSignal("CashMantissa"):Connect(Refresh)
	localPlayer:GetAttributeChangedSignal("CashExponent"):Connect(Refresh)
end

return GunShopController
