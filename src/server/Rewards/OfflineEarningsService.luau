--[[
	OfflineEarningsService

	Pets keep earning while their owner is offline, for up to
	OfflineEarningsConfig.MAX_OFFLINE_SECONDS per absence. On join the absence is
	measured from LastOnlineAt and paid at the player's base income rate into
	PendingOfflineCash, which the OfflineEarnings popup claims.

	Pending earnings are saved, so a player who leaves without claiming keeps
	them - but they never add up past MAX_OFFLINE_SECONDS of income.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local OfflineEarningsConfig = require(ReplicatedStorage.Shared.Configs.OfflineEarningsConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local CurrencyService = require(ServerScriptService.Server.Currency.CurrencyService)
local DataManager = require(ServerScriptService.Server.Data.Manager)

local OfflineEarningsService = {}

-- Players whose absence has already been paid into PendingOfflineCash this
-- session. Both the join setup and the client's first GetStatus call
-- SettleAbsence, and whichever runs first does the work.
local settled: { [Player]: boolean } = {}

local function StampOnline(player: Player)
	if DataManager.GetData(player) then
		DataManager.Set(player, "LastOnlineAt", os.time())
	end
end

-- Base income, not the boosted one: a timed x2 running at join says nothing
-- about the hours the player was away.
local function SettleAbsence(player: Player)
	if settled[player] then
		return
	end
	DataManager.YieldUntilLoadedOrReleased(player)
	if settled[player] or not player:IsDescendantOf(Players) then
		return
	end
	settled[player] = true

	local lastOnlineAt = DataManager.Get(player, "LastOnlineAt") or 0
	StampOnline(player)
	if lastOnlineAt <= 0 then
		return -- first ever join
	end

	local seconds = math.min(os.time() - lastOnlineAt, OfflineEarningsConfig.MAX_OFFLINE_SECONDS)
	if seconds < OfflineEarningsConfig.MIN_OFFLINE_SECONDS then
		return
	end

	local perSecond = CurrencyService.GetBaseIncomePerSecond(player) * OfflineEarningsConfig.OFFLINE_RATE
	if perSecond <= 0 then
		return
	end

	local maxCash = perSecond * OfflineEarningsConfig.MAX_OFFLINE_SECONDS
	local pendingCash = math.min((DataManager.Get(player, "PendingOfflineCash") or 0) + perSecond * seconds, maxCash)
	local pendingSeconds = math.min(
		(DataManager.Get(player, "PendingOfflineSeconds") or 0) + seconds,
		OfflineEarningsConfig.MAX_OFFLINE_SECONDS
	)
	DataManager.Set(player, "PendingOfflineCash", pendingCash)
	DataManager.Set(player, "PendingOfflineSeconds", pendingSeconds)
end

local function OnGetStatus(player: Player)
	SettleAbsence(player)
	local cash = DataManager.Get(player, "PendingOfflineCash") or 0
	if cash <= 0 then
		return nil
	end
	return { Cash = cash, Seconds = DataManager.Get(player, "PendingOfflineSeconds") or 0 }
end

local function OnClaim(player: Player): boolean
	local cash = DataManager.Get(player, "PendingOfflineCash") or 0
	if cash <= 0 then
		return false
	end

	-- Cleared before paying, so two claims racing in can't both pay.
	DataManager.Set(player, "PendingOfflineCash", 0)
	DataManager.Set(player, "PendingOfflineSeconds", 0)
	CurrencyService.Add(player, cash)

	Notify.Send(player, "success", `Claimed {NumberFormat.Format(cash)} offline earnings!`)
	Net:RemoteEvent(RemoteConfig.Notifications.Confetti.Name):FireClient(player)
	return true
end

function OfflineEarningsService.Start()
	for _, player in Players:GetPlayers() do
		task.spawn(SettleAbsence, player)
	end
	Players.PlayerAdded:Connect(function(player)
		task.spawn(SettleAbsence, player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		if settled[player] then
			StampOnline(player)
		end
		settled[player] = nil
	end)

	-- Only stamps settled players: stamping first would overwrite the
	-- LastOnlineAt the absence is measured from.
	task.spawn(function()
		while true do
			task.wait(OfflineEarningsConfig.HEARTBEAT_SECONDS)
			for player in settled do
				StampOnline(player)
			end
		end
	end)

	Net:Handle(RemoteConfig.OfflineEarnings.GetStatus.Name, OnGetStatus)
	Net:Handle(RemoteConfig.OfflineEarnings.Claim.Name, OnClaim)
end

return OfflineEarningsService
