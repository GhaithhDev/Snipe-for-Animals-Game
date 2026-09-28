--[[
	MoneyBoostService

	A temporary multiplier on passive pet income, granted by the "MoneyBoost"
	reward type (see DailyRewardsConfig / RewardsService.Grant). The Speed twin
	of this is SpeedBoostService, and this follows it deliberately: a wall-clock
	expiry stamp in DataManager ("MoneyBoostExpiresAt") rather than a session
	timer, so the boost survives a disconnect and grants stack additively on top
	of whatever time is already left instead of discarding it.

	Scope matches the Money2x gamepass exactly - passive pet income only, not
	selling (see AnimalsService.GetAnimalMoneyPerSecond, where both are applied).

	The replicated MoneyBoostRemainingSeconds drives the ActiveBoosts HUD widget
	client-side; ActiveBoostsConfig is the only place that had to learn about it.
]]

local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)

local SYNC_INTERVAL = 1 -- seconds between remaining-time syncs to clients
local MULTIPLIER = 2 -- every source of this boost sells it as "x2 Money"

local EXPIRES_AT_KEY = "MoneyBoostExpiresAt"
local REMAINING_KEY = "MoneyBoostRemainingSeconds"

local MoneyBoostService = {}

local lastSyncedRemaining: { [Player]: number } = {}

local AnimalsService -- injected in Start

function MoneyBoostService.HasActiveBoost(player: Player): boolean
	local expiresAt = DataManager.Get(player, EXPIRES_AT_KEY) or 0
	return os.time() < expiresAt
end

function MoneyBoostService.GetMultiplierForPlayer(player: Player): number
	return MoneyBoostService.HasActiveBoost(player) and MULTIPLIER or 1
end

-- Every placed animal caches its rate in a MoneyPerSecond attribute, baked at
-- spawn, and that attribute is what the client's floating "+$" popups read. The
-- boost changes what CurrencyService.Tick actually pays the moment it starts and
-- again the moment it ends, so without this the popups would keep showing the
-- old rate and the player would watch the wrong number float past.
local function refreshAnimalRates(player: Player)
	if AnimalsService then
		AnimalsService.RefreshMoneyPerSecond(player)
	end
end

-- Adds to whatever time is left rather than replacing it, so a second grant
-- while one is running never costs the player the remainder of the first.
--
-- Deliberately silent: every caller reaches this through RewardsService.Grant,
-- and each of those flows already sends its own summary toast naming the whole
-- reward. A toast here would stack a second one on top of it. A future purchase
-- path that grants a boost on its own should notify at its own call site, the
-- way SpeedBoostService does.
function MoneyBoostService.Grant(player: Player, durationMinutes: number)
	if type(durationMinutes) ~= "number" or durationMinutes <= 0 then
		warn(`MoneyBoostService: refusing a {tostring(durationMinutes)}-minute grant for {player.Name}`)
		return
	end

	local currentExpiresAt = DataManager.Get(player, EXPIRES_AT_KEY) or 0
	local newExpiresAt = math.max(currentExpiresAt, os.time()) + durationMinutes * 60
	DataManager.Set(player, EXPIRES_AT_KEY, newExpiresAt)

	refreshAnimalRates(player)
end

function MoneyBoostService.Start(Services)
	AnimalsService = Services.AnimalsService

	task.spawn(function()
		while true do
			task.wait(SYNC_INTERVAL)
			for _, player in Players:GetPlayers() do
				local expiresAt = DataManager.Get(player, EXPIRES_AT_KEY) or 0
				local remaining = math.max(0, math.floor(expiresAt - os.time()))
				local previous = lastSyncedRemaining[player]
				if previous ~= remaining then
					lastSyncedRemaining[player] = remaining
					DataManager.SyncToClient(player, REMAINING_KEY, remaining)

					-- The tick the boost runs out on: the rates the animals are
					-- advertising are now 2x what they'll be paid.
					if remaining == 0 and previous and previous > 0 then
						refreshAnimalRates(player)
					end
				end
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastSyncedRemaining[player] = nil
	end)
end

return MoneyBoostService
