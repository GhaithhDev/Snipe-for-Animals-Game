--[[
	FreezeGuardsService

	The FreezeGuards dev product: one purchase freezes every egg guard in the
	server for EggGuardsConfig.FREEZE_DURATION (EggGuardsService.FreezeAll -
	the guards, the ice crystals and the thaw timer all live there; this file
	only owns the product, the request remote and the HUD sync). Server-wide
	rather than per-player, like ServerBoostService: a second purchase mid-
	freeze restarts the window rather than being refused, and the remaining
	time is mirrored into a workspace attribute for the "Server" scope row in
	ActiveBoostsConfig so every player sees the same countdown.

	Free uses (the "FreezeGuards" reward from free gifts) are banked per player
	in FreeFreezeGuards; a request spends one of those before it ever prompts
	for Robux.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)
local EggGuardsConfig = require(ReplicatedStorage.Shared.Configs.EggGuardsConfig)
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local EggGuardsService = require(ServerScriptService.Server.NPCs.EggGuardsService)
local MonetizationService = require(ServerScriptService.Server.Monetization.MonetizationService)

local REMAINING_ATTRIBUTE = "GuardsFrozenRemainingSeconds" -- ActiveBoostsConfig.GuardsFrozen.ValueName
local FREE_USES_KEY = "FreeFreezeGuards"
local SYNC_INTERVAL = 1

local FreezeGuardsService = {}

local lastSyncedRemaining: number? = nil

-- Whole seconds, rounded up: the row formats with %d, and a freeze that has
-- 0.4s left should still read "0:01" rather than vanish early.
local function syncRemaining()
	local remaining = math.ceil(EggGuardsService.GetFreezeRemaining())
	if lastSyncedRemaining ~= remaining then
		lastSyncedRemaining = remaining
		Workspace:SetAttribute(REMAINING_ATTRIBUTE, remaining)
	end
end

local function freezeFor(player: Player)
	EggGuardsService.FreezeAll(EggGuardsConfig.FREEZE_DURATION)
	syncRemaining() -- show the row now, not up to SYNC_INTERVAL later
	Notify.All("info", `{player.DisplayName} froze every guard for {EggGuardsConfig.FREEZE_DURATION}s!`)
end

function FreezeGuardsService.GrantFreeUses(player: Player, amount: number)
	DataManager.Add(player, FREE_USES_KEY, amount)
end

local function onRequestFreezeGuards(player: Player)
	local freeUses = DataManager.Get(player, FREE_USES_KEY) or 0
	if freeUses > 0 then
		DataManager.Set(player, FREE_USES_KEY, freeUses - 1)
		freezeFor(player)
		return
	end

	local productId = MonetizationConfig.DevProducts.FreezeGuards
	if not productId or productId == 0 then
		warn("FreezeGuardsService: DevProducts.FreezeGuards is still a placeholder ProductId - replace it in MonetizationConfig before shipping")
		Notify.Send(player, "error", "Freezing guards isn't available yet!")
		return
	end

	MonetizationService.PromptPurchaseById(player, productId)
end

function FreezeGuardsService.Start()
	local productId = MonetizationConfig.DevProducts.FreezeGuards
	if productId and productId ~= 0 then
		MonetizationService.RegisterConsumable(productId, freezeFor)
	end

	Net:Connect(RemoteConfig.Shop.RequestFreezeGuards.Name, onRequestFreezeGuards)

	task.spawn(function()
		while true do
			task.wait(SYNC_INTERVAL)
			syncRemaining()
		end
	end)
end

return FreezeGuardsService
