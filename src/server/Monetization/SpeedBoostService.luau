--[[
	SpeedBoostService

	Sells a temporary 2x speed boost in tiers defined by
	src/shared/Configs/SpeedBoostConfig.luau (Shop's "x2 Speed" section).
	Tracked as a wall-clock expiry timestamp (DataManager "SpeedBoostExpiresAt"),
	not a session timer, so it survives disconnects - purchases stack
	additively on top of whatever time is already left, never discarding paid
	time. TreadmillService.TickSpeedGain reads GetMultiplierForPlayer server-side
	to apply the 2x; the replicated SpeedBoostRemainingSeconds drives the
	ActiveBoosts widget client-side.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local SpeedBoostConfig = require(ReplicatedStorage.Shared.Configs.SpeedBoostConfig)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local MonetizationService = require(ServerScriptService.Server.Monetization.MonetizationService)

local SYNC_INTERVAL = 1 -- seconds between remaining-time syncs to clients
local MULTIPLIER = 2 -- the Shop sells this as "x2 Speed"

local SpeedBoostService = {}

local lastSyncedRemaining: { [Player]: number } = {}

-- DevProducts.SpeedBoost is a plain array, positionally matched to
-- SpeedBoostConfig (index 1 <-> SpeedBoostConfig[1], etc.) rather than keyed by
-- duration - so a lookup either direction goes through SpeedBoostConfig's order.
local function findConfigIndexForDuration(durationMinutes: number): number?
	for index, item in SpeedBoostConfig do
		if item.DurationMinutes == durationMinutes then
			return index
		end
	end
	return nil
end

function SpeedBoostService.HasActiveBoost(player: Player): boolean
	local expiresAt = DataManager.Get(player, "SpeedBoostExpiresAt") or 0
	return os.time() < expiresAt
end

function SpeedBoostService.GetMultiplierForPlayer(player: Player): number
	return SpeedBoostService.HasActiveBoost(player) and MULTIPLIER or 1
end

local function onSpeedBoostPurchased(player: Player, durationMinutes: number)
	local currentExpiresAt = DataManager.Get(player, "SpeedBoostExpiresAt") or 0
	local newExpiresAt = math.max(currentExpiresAt, os.time()) + durationMinutes * 60
	DataManager.Set(player, "SpeedBoostExpiresAt", newExpiresAt)
	Notify.Send(player, "success", `2x Speed boost +{durationMinutes} minutes!`)
end

local function onRequestSpeedBoost(player: Player, durationMinutes: number)
	durationMinutes = tonumber(durationMinutes) :: number

	local configIndex = findConfigIndexForDuration(durationMinutes)
	local speedBoostProducts = MonetizationConfig.DevProducts.SpeedBoost
	local productId = configIndex and speedBoostProducts and speedBoostProducts[configIndex]
	if not productId or productId == 0 then
		warn(`SpeedBoostService: DevProducts.SpeedBoost has no valid ProductId for {durationMinutes} minutes (index {tostring(configIndex)}) - replace it in MonetizationConfig before shipping`)
		Notify.Send(player, "error", "That boost isn't available yet!")
		return
	end

	MonetizationService.PromptPurchaseById(player, productId)
end

function SpeedBoostService.Start()
	local speedBoostProducts = MonetizationConfig.DevProducts.SpeedBoost
	if speedBoostProducts then
		for index, productId in speedBoostProducts do
			local item = SpeedBoostConfig[index]
			if item and productId ~= 0 then
				local durationMinutes = item.DurationMinutes
				MonetizationService.RegisterConsumable(productId, function(player: Player)
					onSpeedBoostPurchased(player, durationMinutes)
				end)
			end
		end
	end

	Net:Connect("RequestSpeedBoost", onRequestSpeedBoost)

	task.spawn(function()
		while true do
			task.wait(SYNC_INTERVAL)
			for _, player in Players:GetPlayers() do
				local expiresAt = DataManager.Get(player, "SpeedBoostExpiresAt") or 0
				local remaining = math.max(0, math.floor(expiresAt - os.time()))
				if lastSyncedRemaining[player] ~= remaining then
					lastSyncedRemaining[player] = remaining
					DataManager.SyncToClient(player, "SpeedBoostRemainingSeconds", remaining)
				end
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastSyncedRemaining[player] = nil
	end)
end

return SpeedBoostService
