--!strict
--[[
	GunService

	Every player always holds one gun (port of Kill Zombies' WeaponService).
	It isn't a Tool: it's a model (Shared.Assets.Guns.<name>) welded into the
	right hand on every spawn, created here so everyone sees it. While the
	player holds a Tool (an animal) the gun is hidden. The client plays its
	hold pose and shoot animation (HeldGunController, HuntShotController).

	The gun decides a shot's luck dice (GunsConfig, HuntService reads
	GetEquipped). The ladder: GunsConfig.Ordered, each gun for its Price, and
	only the next one up can be bought (Guns.Buy, from the gun shop). Owned
	ones are saved in OwnedGuns (the starter is everyone's), the one in hand
	in EquippedGun; a purchase equips the new gun, and Guns.Equip switches to
	any owned one. Clients get the owned list on Guns.Owned (a table never
	reaches PlayerData) and the one in hand as the player's EquippedGun
	attribute. The "you can afford it" cue gets the next gun under "Gun"
	(AffordabilityService).
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local GunsConfig = require(ReplicatedStorage.Shared.Configs.GunsConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Signal = require(ReplicatedStorage.Shared.Packages.Signal)

--//Modules
local BigNumber = require(ReplicatedStorage.Shared.Modules.BigNumber)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local AffordabilityService = require(ServerScriptService.Server.Currency.AffordabilityService)
local CurrencyService = require(ServerScriptService.Server.Currency.CurrencyService)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local PainPointOffersService = require(ServerScriptService.Server.Monetization.PainPointOffersService)

local GUN_ATTRIBUTE = GunsConfig.GUN_ATTRIBUTE
local HIDDEN_ATTRIBUTE = GunsConfig.HIDDEN_ATTRIBUTE
local BASE_TRANSPARENCY_ATTRIBUTE = "BaseTransparency"
local HELD_MODEL_NAME = GunsConfig.HELD_MODEL_NAME
local OWNED_KEY = "OwnedGuns"
local EQUIPPED_KEY = GunsConfig.EQUIPPED_ATTRIBUTE
local AFFORD_KEY = "Gun"

local GunService = {}

-- (player, gunName): a gun was bought (Guns.Buy) - the tutorial listens.
GunService.Bought = Signal.new()

local equipped: { [Player]: string } = {}
-- Players whose saved guns are loaded (until then they hold the starter and
-- can't buy or switch).
local loaded: { [Player]: true } = {}
-- os.clock() of each player's last accepted Guns.Equip (GunsConfig.EQUIP_COOLDOWN).
local lastEquipAt: { [Player]: number } = {}

local function FindHeldModel(character: Model): Model?
	for _, child in character:GetChildren() do
		if child:IsA("Model") and child:GetAttribute(GUN_ATTRIBUTE) then
			return child
		end
	end
	return nil
end

local function IsToolHeld(character: Model): boolean
	return character:FindFirstChildOfClass("Tool") ~= nil
end

local function SetHidden(model: Model, hidden: boolean)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Transparency = if hidden then 1 else part:GetAttribute(BASE_TRANSPARENCY_ATTRIBUTE) or 0
		end
	end
	model:SetAttribute(HIDDEN_ATTRIBUTE, hidden)
end

-- An unanchored, non-colliding copy of `template`, its parts remembering
-- their transparency for SetHidden.
local function BuildHeldModel(template: Model, gunName: string): Model
	local model = template:Clone()
	-- Arrives on clients whole, so the muzzle attachment is there with it.
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = false
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.Massless = true
			part:SetAttribute(BASE_TRANSPARENCY_ATTRIBUTE, part.Transparency)
		end
	end
	model.Name = HELD_MODEL_NAME
	model:SetAttribute(GUN_ATTRIBUTE, gunName)
	return model
end

local function Attach(player: Player)
	local character = player.Character
	local humanoid = character and character:WaitForChild("Humanoid", 5) :: Humanoid?
	if not (character and humanoid) then
		return
	end

	local handName = if humanoid.RigType == Enum.HumanoidRigType.R15 then "RightHand" else "Right Arm"
	local hand = character:WaitForChild(handName, 5) :: BasePart?
	local grip = hand and hand:WaitForChild("RightGripAttachment", 5) :: Attachment?
	-- The waits can outlast the character, or a newer Attach.
	if not (hand and grip) or character.Parent == nil or player.Character ~= character then
		return
	end
	-- Picked and swapped only now, after the waits: two Attaches at spawn (the
	-- character appearing and the saved gun loading) both wait here, and
	-- whichever resumes last must still build the gun equipped by then.
	local gunName, gun = GunsConfig.Resolve(equipped[player])
	local guns = ReplicatedStorage.Shared.Assets:FindFirstChild("Guns")
	local template = guns and guns:FindFirstChild(gunName)
	if not (template and template:IsA("Model") and template.PrimaryPart) then
		warn(`[GunService] Shared.Assets.Guns has no model with a PrimaryPart named "{gunName}"`)
		return
	end
	local oldModel = FindHeldModel(character)
	if oldModel then
		oldModel:Destroy()
	end

	local model = BuildHeldModel(template, gunName)
	local primary = model.PrimaryPart :: BasePart
	-- Moved into place before welding: the model's own WeldConstraints lock in
	-- whatever offsets the parts have when they activate, so the whole model
	-- has to already be where the hand weld will hold it.
	local gripOffset = grip.CFrame * (gun.Grip or GunsConfig.DEFAULT_GRIP)
	model:PivotTo(hand.CFrame * gripOffset * primary.PivotOffset)

	local weld = Instance.new("Weld")
	weld.Part0 = hand
	weld.Part1 = primary
	weld.C0 = gripOffset
	weld.Parent = primary

	SetHidden(model, IsToolHeld(character))
	model.Parent = character
end

local function OnCharacterAdded(player: Player, character: Model)
	local function refreshHidden(child: Instance)
		if not child:IsA("Tool") then
			return
		end
		-- ChildRemoved fires before the Tool is fully gone from the character.
		task.defer(function()
			local model = FindHeldModel(character)
			if model then
				SetHidden(model, IsToolHeld(character))
			end
		end)
	end
	character.ChildAdded:Connect(refreshHidden)
	character.ChildRemoved:Connect(refreshHidden)

	Attach(player)
end

local function Equip(player: Player, gunName: string)
	equipped[player] = gunName
	player:SetAttribute(EQUIPPED_KEY, gunName)
	Attach(player)
end

-- The gun the player is holding (the starter until their data loads).
function GunService.GetEquipped(player: Player): (string, GunsConfig.Gun)
	return GunsConfig.Resolve(equipped[player])
end

------------------------------------------------------------------------
-- The ladder
------------------------------------------------------------------------

local function Owns(player: Player, gunName: string): boolean
	return gunName == GunsConfig.STARTER_GUN or DataManager.Owns(player, OWNED_KEY, gunName) == true
end

function GunService.Owns(player: Player, gunName: string): boolean
	return Owns(player, gunName)
end

-- The best gun the player owns (its Order), 1 at least.
local function BestOwnedOrder(player: Player): number
	local best = 1
	for index, gunName in GunsConfig.Ordered do
		if Owns(player, gunName) then
			best = index
		end
	end
	return best
end

local function SendOwned(player: Player, boughtName: string?)
	local list = {}
	for _, gunName in GunsConfig.Ordered do
		if Owns(player, gunName) then
			table.insert(list, gunName)
		end
	end
	Net:RemoteEvent(RemoteConfig.Guns.Owned.Name):FireClient(player, list, boughtName)
end

-- Holds the gun and remembers it for next time.
local function EquipAndSave(player: Player, gunName: string)
	DataManager.Set(player, EQUIPPED_KEY, gunName)
	if equipped[player] ~= gunName then
		task.spawn(Equip, player, gunName)
	end
end

-- The next gun up the ladder and its price, nil once every gun is owned (the
-- tutorial's BuyGun step grants that price).
function GunService.GetNextGun(player: Player): (string?, number?)
	local nextName = GunsConfig.Ordered[BestOwnedOrder(player) + 1]
	return nextName, nextName and GunsConfig.Guns[nextName].Price
end

-- What the "you can afford it" cue may offer: the next gun up the ladder.
local function GetCandidates(player: Player): { AffordabilityService.Candidate }
	if not loaded[player] then
		return {}
	end
	local nextName = GunsConfig.Ordered[BestOwnedOrder(player) + 1]
	if not nextName then
		return {}
	end
	return { { Id = nextName, Cost = GunsConfig.Guns[nextName].Price } }
end

local function OnBuy(player: Player, gunName: unknown): boolean
	if typeof(gunName) ~= "string" or not GunsConfig.Guns[gunName] or not loaded[player] then
		return false
	end
	if Owns(player, gunName) then
		return false
	end
	if GunsConfig.Guns[gunName].Order ~= BestOwnedOrder(player) + 1 then
		Notify.Send(player, "error", GunsConfig.TEXT.LOCKED)
		return false
	end

	local price = GunsConfig.Guns[gunName].Price
	if not CurrencyService.TrySpend(player, BigNumber.New(price)) then
		Notify.Send(player, "error", GunsConfig.TEXT.NOT_ENOUGH)
		PainPointOffersService.OfferCash(player, price)
		return false
	end

	DataManager.SetOwned(player, OWNED_KEY, gunName, true)
	EquipAndSave(player, gunName)
	AffordabilityService.Refresh(player, AFFORD_KEY)
	SendOwned(player, gunName)
	Notify.Send(player, "success", (GunsConfig.TEXT.BOUGHT:gsub("{gun}", gunName)))
	GunService.Bought:Fire(player, gunName)
	return true
end

local function OnEquip(player: Player, gunName: unknown): boolean
	if typeof(gunName) ~= "string" or not GunsConfig.Guns[gunName] or not loaded[player] then
		return false
	end
	if not Owns(player, gunName) or os.clock() - (lastEquipAt[player] or 0) < GunsConfig.EQUIP_COOLDOWN then
		return false
	end
	lastEquipAt[player] = os.clock()
	EquipAndSave(player, gunName)
	return true
end

-- Admin panel (GrantGun): owned and in hand, as if bought.
function GunService.Grant(player: Player, gunName: string): boolean
	if not (GunsConfig.Guns[gunName] and loaded[player]) then
		return false
	end
	DataManager.SetOwned(player, OWNED_KEY, gunName, true)
	EquipAndSave(player, gunName)
	AffordabilityService.Refresh(player, AFFORD_KEY)
	SendOwned(player, gunName)
	return true
end

local function SetupPlayer(player: Player)
	-- The starter until the saved guns load.
	equipped[player] = GunsConfig.STARTER_GUN
	player:SetAttribute(EQUIPPED_KEY, GunsConfig.STARTER_GUN)

	player.CharacterAdded:Connect(function(character)
		OnCharacterAdded(player, character)
	end)
	if player.Character then
		task.spawn(OnCharacterAdded, player, player.Character)
	end

	DataManager.YieldUntilLoadedOrReleased(player)
	if player.Parent ~= Players or not DataManager.GetData(player) then
		return
	end
	-- Keep old keys for rollback and grant each equivalent tier only once.
	for previous, current in GunsConfig.LegacyNames do
		if DataManager.Owns(player, OWNED_KEY, previous) and not Owns(player, current) then
			DataManager.SetOwned(player, OWNED_KEY, current, true)
		end
	end
	local saved = DataManager.Get(player, EQUIPPED_KEY)
	if typeof(saved) == "string" and GunsConfig.LegacyNames[saved] then
		saved = GunsConfig.LegacyNames[saved]
		DataManager.Set(player, EQUIPPED_KEY, saved)
	end
	loaded[player] = true
	if typeof(saved) == "string" and GunsConfig.Guns[saved] and Owns(player, saved) and saved ~= equipped[player] then
		Equip(player, saved)
	end
	SendOwned(player, nil)
	AffordabilityService.Refresh(player, AFFORD_KEY)
end

function GunService.Start()
	Net:Handle(RemoteConfig.Guns.Buy.Name, OnBuy)
	Net:Handle(RemoteConfig.Guns.Equip.Name, OnEquip)
	AffordabilityService.Register(AFFORD_KEY, GetCandidates)

	for _, player in Players:GetPlayers() do
		task.spawn(SetupPlayer, player)
	end
	Players.PlayerAdded:Connect(SetupPlayer)
	Players.PlayerRemoving:Connect(function(player)
		equipped[player] = nil
		loaded[player] = nil
		lastEquipAt[player] = nil
	end)
end

return GunService
