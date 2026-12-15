--[[
	RangeBoostService

	Sells a temporary 2x range boost in tiers defined by
	src/shared/Configs/RangeBoostConfig.luau (Shop's "x2 Range" section), and
	pays the "RangeBoost" reward type (free gifts) at any multiplier.
	Tracked as wall-clock expiry timestamps, not a session timer, so it
	survives disconnects - grants stack additively on top of whatever time is
	already left, never discarding paid time. Each multiplier keeps its own
	stamp (x2 in "RangeBoostExpiresAt", higher ones in the
	"RangeBoostTierExpiresAt" table) and only the highest one still running
	applies, so a free x3 runs on top of a paid x2 without eating into it.
	TrainingService.TickRangeGain reads GetMultiplierForPlayer server-side;
	the replicated RangeBoostRemainingSeconds / RangeBoostMultiplier drive the
	ActiveBoosts widget client-side.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local RangeBoostConfig = require(ReplicatedStorage.Shared.Configs.RangeBoostConfig)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local MonetizationService = require(ServerScriptService.Server.Monetization.MonetizationService)

local SYNC_INTERVAL = 1 -- seconds between remaining-time syncs to clients
local DEFAULT_MULTIPLIER = 2 -- the Shop sells this as "x2 Range"

local EXPIRES_AT_KEY = "RangeBoostExpiresAt"
local TIER_EXPIRES_AT_KEY = "RangeBoostTierExpiresAt"
local REMAINING_KEY = "RangeBoostRemainingSeconds"
local MULTIPLIER_KEY = "RangeBoostMultiplier"

local RangeBoostService = {}

local lastSyncedRemaining: { [Player]: number } = {}
local lastSyncedMultiplier: { [Player]: number } = {}

-- DevProducts.RangeBoost is a plain array, positionally matched to
-- RangeBoostConfig (index 1 <-> RangeBoostConfig[1], etc.) rather than keyed by
-- duration - so a lookup either direction goes through RangeBoostConfig's order.
local function findConfigIndexForDuration(durationMinutes: number): number?
	for index, item in RangeBoostConfig do
		if item.DurationMinutes == durationMinutes then
			return index
		end
	end
	return nil
end

-- The highest multiplier still running and the seconds it has left.
local function getActive(player: Player): (number, number)
	local now = os.time()
	local best, remaining = 1, 0
	local x2ExpiresAt = DataManager.Get(player, EXPIRES_AT_KEY) or 0
	if x2ExpiresAt > now then
		best, remaining = DEFAULT_MULTIPLIER, x2ExpiresAt - now
	end
	for multiplierKey, expiresAt in DataManager.Get(player, TIER_EXPIRES_AT_KEY) or {} do
		local multiplier = tonumber(multiplierKey) or 1
		if expiresAt > now and multiplier > best then
			best, remaining = multiplier, expiresAt - now
		end
	end
	return best, remaining
end

function RangeBoostService.HasActiveBoost(player: Player): boolean
	return (getActive(player)) > 1
end

function RangeBoostService.GetMultiplierForPlayer(player: Player): number
	return (getActive(player))
end

-- Silent, like MoneyBoostService.Grant: the purchase path below and
-- RewardsService.Grant each send their own toast.
function RangeBoostService.Grant(player: Player, durationMinutes: number, multiplier: number?)
	multiplier = multiplier or DEFAULT_MULTIPLIER
	if type(durationMinutes) ~= "number" or durationMinutes <= 0 or type(multiplier) ~= "number" or multiplier <= 1 then
		warn(`RangeBoostService: refusing a {tostring(durationMinutes)}-minute x{tostring(multiplier)} grant for {player.Name}`)
		return
	end

	local now = os.time()
	if multiplier == DEFAULT_MULTIPLIER then
		local currentExpiresAt = DataManager.Get(player, EXPIRES_AT_KEY) or 0
		DataManager.Set(player, EXPIRES_AT_KEY, math.max(currentExpiresAt, now) + durationMinutes * 60)
	else
		local tiers = table.clone(DataManager.Get(player, TIER_EXPIRES_AT_KEY) or {})
		local key = tostring(multiplier)
		tiers[key] = math.max(tiers[key] or 0, now) + durationMinutes * 60
		DataManager.Set(player, TIER_EXPIRES_AT_KEY, tiers)
	end
end

local function onRangeBoostPurchased(player: Player, durationMinutes: number)
	RangeBoostService.Grant(player, durationMinutes)
	Notify.Send(player, "success", `2x Range boost +{durationMinutes} minutes!`)
end

local function onRequestRangeBoost(player: Player, durationMinutes: number)
	durationMinutes = tonumber(durationMinutes) :: number

	local configIndex = findConfigIndexForDuration(durationMinutes)
	local rangeBoostProducts = MonetizationConfig.DevProducts.RangeBoost
	local productId = configIndex and rangeBoostProducts and rangeBoostProducts[configIndex]
	if not productId or productId == 0 then
		warn(`RangeBoostService: DevProducts.RangeBoost has no valid ProductId for {durationMinutes} minutes (index {tostring(configIndex)}) - replace it in MonetizationConfig before shipping`)
		Notify.Send(player, "error", "That boost isn't available yet!")
		return
	end

	MonetizationService.PromptPurchaseById(player, productId)
end

function RangeBoostService.Start()
	local rangeBoostProducts = MonetizationConfig.DevProducts.RangeBoost
	if rangeBoostProducts then
		for index, productId in rangeBoostProducts do
			local item = RangeBoostConfig[index]
			if item and productId ~= 0 then
				local durationMinutes = item.DurationMinutes
				MonetizationService.RegisterConsumable(productId, function(player: Player)
					onRangeBoostPurchased(player, durationMinutes)
				end)
			end
		end
	end

	Net:Connect("RequestRangeBoost", onRequestRangeBoost)

	task.spawn(function()
		while true do
			task.wait(SYNC_INTERVAL)
			for _, player in Players:GetPlayers() do
				if not DataManager.GetData(player) then
					continue
				end
				local multiplier, remaining = getActive(player)
				remaining = math.floor(remaining)
				if lastSyncedRemaining[player] ~= remaining then
					lastSyncedRemaining[player] = remaining
					DataManager.SyncToClient(player, REMAINING_KEY, remaining)
				end
				if lastSyncedMultiplier[player] ~= multiplier then
					lastSyncedMultiplier[player] = multiplier
					DataManager.SyncToClient(player, MULTIPLIER_KEY, multiplier)
				end
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastSyncedRemaining[player] = nil
		lastSyncedMultiplier[player] = nil
	end)
end

return RangeBoostService
