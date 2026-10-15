local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MarketplaceService = game:GetService("MarketplaceService")

local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local TrailsConfig = require(ReplicatedStorage.Shared.Configs.TrailsConfig)
local AurasConfig = require(ReplicatedStorage.Shared.Configs.AurasConfig)
local UIRef = require(script.Parent.UIRef)

local LocalPlayer = Players.LocalPlayer

local TrailsAndAurasController = {}

local EQUIP_COLOR = Color3.fromRGB(80, 200, 60)
local UNEQUIP_COLOR = Color3.fromRGB(220, 60, 60)

-- The raised buttons keep their text inside Main; the older flat ones held it
-- directly.
local function buttonLabel(button: GuiButton): TextLabel?
	local main = button:FindFirstChild("Main")
	return (main and main:FindFirstChildOfClass("TextLabel")) or button:FindFirstChildOfClass("TextLabel")
end

-- The first descendant called `name`, yielding until one exists - the tab
-- buttons sit in Header on the flat frame and in Tabs on the raised one.
local function awaitDescendant(root: Instance, name: string): Instance
	local found = root:FindFirstChild(name, true)
	while not found do
		root.DescendantAdded:Wait()
		found = root:FindFirstChild(name, true)
	end
	return found
end

local function tryShowLivePrice(button: TextButton, productId: number)
	local label = buttonLabel(button)
	if not label then return end

	task.spawn(function()
		local ok, info = pcall(function()
			return MarketplaceService:GetProductInfo(productId, Enum.InfoType.Product)
		end)
		if ok and info and info.PriceInRobux then
			label.Text = tostring(info.PriceInRobux)
		end
		-- On failure (e.g. still-placeholder product), leave the existing
		-- static label text untouched.
	end)
end

-- Category = the Net-remote "Trail"/"Aura" string TrailsAndAurasService expects;
-- GamePassCategory = the plural MonetizationConfig.GamePasses/status key,
-- also the name of the frame's ScrollingFrame (Inventory.Trails,
-- Inventory.Auras - item cards are direct children, no nested folder).
local CATEGORIES = {
	{ Category = "Trail", GamePassCategory = "Trails", Config = TrailsConfig },
	{ Category = "Aura", GamePassCategory = "Auras", Config = AurasConfig },
}

function TrailsAndAurasController.Start()
	local inventoryFrame = UIRef.Await({ "Main", "Frames", "Aura/Trail" })

	local lastStatus = nil
	local refreshStatus -- forward-declared: button handlers below close over this
	local cardsByProductId: { [number]: Frame } = {}
	local cardsByCategory: { [string]: { [string]: Frame } } = {}

	local function applyCardState(card: Frame, owned: boolean, equipped: boolean)
		local buyCashFrame = card:FindFirstChild("BuywithCash")
		local buyRobuxFrame = card:FindFirstChild("BuywithRobux")
		local equipFrame = card:FindFirstChild("Equip")

		if buyCashFrame then
			buyCashFrame.Visible = not owned
		end
		if buyRobuxFrame then
			buyRobuxFrame.Visible = not owned
		end

		if equipFrame then
			equipFrame.Visible = owned

			local equipButton = equipFrame:FindFirstChildOfClass("TextButton")
			local main = equipButton and equipButton:FindFirstChild("Main")
			if main then
				-- raised button: green Equip is its Ready look, red UnEquip its NotReady one
				main.TextLabel.Text = equipped and "UnEquip" or "Equip"
				main.ReadyColor.Enabled = not equipped
				main.NotReadyColor.Enabled = equipped
				equipButton.ReadyShade.Visible = not equipped
				equipButton.NotReadyShade.Visible = equipped
			elseif equipButton then
				equipButton.TextLabel.Text = equipped and "UnEquip" or "Equip"
				equipButton.BackgroundColor3 = equipped and UNEQUIP_COLOR or EQUIP_COLOR
				equipButton.BackgroundTransparency = 0
			end
		end
	end

	local function buildCard(categoryEntry, itemId: string, scrollingFrame: Instance): Frame?
		local card = scrollingFrame:FindFirstChild(itemId)
		if not card then return nil end

		local item = categoryEntry.Config.Items[itemId]

		local buyCashFrame = card:FindFirstChild("BuywithCash")
		local buyCashButton = buyCashFrame and buyCashFrame:FindFirstChildOfClass("TextButton")
		if buyCashButton then
			local priceLabel = buttonLabel(buyCashButton)
			if priceLabel then
				priceLabel.Text = `${NumberFormat.Format(item.CashCost)}`
			end

			buyCashButton.Activated:Connect(function()
				Net:Invoke(RemoteConfig.Inventory.BuyWithCash.Name, categoryEntry.Category, itemId)
				refreshStatus()
			end)
		end

		local buyRobuxFrame = card:FindFirstChild("BuywithRobux")
		local buyRobuxButton = buyRobuxFrame and buyRobuxFrame:FindFirstChildOfClass("TextButton")
		if buyRobuxButton then
			buyRobuxButton.Activated:Connect(function()
				Net:RemoteEvent(RemoteConfig.Inventory.RequestRobuxPurchase.Name):FireServer(categoryEntry.Category, itemId)
			end)

			local passes = MonetizationConfig.GamePasses[categoryEntry.GamePassCategory]
			local productId = passes and passes[itemId]
			if productId and productId ~= 0 then
				tryShowLivePrice(buyRobuxButton, productId)
				cardsByProductId[productId] = card
			end
		end

		-- Server toggles equip/unequip on the same remote based on current
		-- equipped state, so the button always just re-invokes EquipItem.
		local equipFrame = card:FindFirstChild("Equip")
		local equipButton = equipFrame and equipFrame:FindFirstChildOfClass("TextButton")
		if equipButton then
			equipButton.Activated:Connect(function()
				Net:Invoke(RemoteConfig.Inventory.EquipItem.Name, categoryEntry.Category, itemId)
				refreshStatus()
			end)
		end

		return card
	end

	for _, categoryEntry in CATEGORIES do
		local scrollingFrame = inventoryFrame:WaitForChild(categoryEntry.GamePassCategory)
		cardsByCategory[categoryEntry.Category] = {}

		for itemId in categoryEntry.Config.Items do
			local card = buildCard(categoryEntry, itemId, scrollingFrame)
			if card then
				cardsByCategory[categoryEntry.Category][itemId] = card
			end
		end
	end

	local function applyStatus()
		if not lastStatus then return end

		for _, categoryEntry in CATEGORIES do
			local statusList = lastStatus[categoryEntry.GamePassCategory] or {}
			local statusById = {}
			for _, statusItem in statusList do
				statusById[statusItem.Id] = statusItem
			end

			local equippedId = categoryEntry.Category == "Trail" and lastStatus.EquippedTrail or lastStatus.EquippedAura

			for itemId, card in cardsByCategory[categoryEntry.Category] do
				local statusItem = statusById[itemId]
				local owned = statusItem ~= nil and statusItem.Owned
				applyCardState(card, owned, owned and itemId == equippedId)
			end
		end
	end

	refreshStatus = function()
		lastStatus = Net:Invoke(RemoteConfig.Inventory.GetInventoryStatus.Name)
		applyStatus()
	end

	-- Robux purchases resolve async via Roblox's own purchase-finished signal
	-- (already fired natively) - refresh so the card flips to Owned without
	-- the player needing to close/reopen Inventory.
	MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId, productId, isPurchased)
		if not isPurchased or userId ~= LocalPlayer.UserId then return end
		if cardsByProductId[productId] then
			refreshStatus()
		end
	end)

	-- The frame's ToggleButton ObjectValue is unset (it's opened via its
	-- CloseButton/"Exist button" through PopupController), so hook the refresh
	-- to the frame actually becoming visible instead - works however it opens.
	inventoryFrame:GetPropertyChangedSignal("Visible"):Connect(function()
		if inventoryFrame.Visible then
			refreshStatus()
		end
	end)

	local trailsPanel = inventoryFrame:WaitForChild("Trails")
	local aurasPanel = inventoryFrame:WaitForChild("Auras")
	local openTrailButton = awaitDescendant(inventoryFrame, "OpenTrailButton"):WaitForChild("TextButton")
	local openAurasButton = awaitDescendant(inventoryFrame, "OpenAurasButton"):WaitForChild("TextButton")

	-- Two-way tab: each button shows its own panel and hides the other.
	local function showPanel(panel: Instance)
		trailsPanel.Visible = panel == trailsPanel
		aurasPanel.Visible = panel == aurasPanel
	end

	if openTrailButton then
		openTrailButton.Activated:Connect(function()
			showPanel(trailsPanel)
		end)
	end

	if openAurasButton then
		openAurasButton.Activated:Connect(function()
			showPanel(aurasPanel)
		end)
	end

	showPanel(trailsPanel)
	refreshStatus()
end

return TrailsAndAurasController
