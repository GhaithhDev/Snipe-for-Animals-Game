--[[
	GlobalLeaderboardService

	Populates the world signboards under Workspace.Functional.LeaderBoards directly
	(they're Workspace instances, not per-player StarterGui, so normal replication
	shows the result to everyone - no remotes/client controller needed).

	Cross-server ranking uses DataStoreService:GetOrderedDataStore, one store per
	stat. Writes are rate-limit-safe: a periodic sync loop pushes each connected
	player's current stat only when it changed since the last push (bounded by
	player count / interval, not by how often the stat actually changes), and a
	separate, longer-interval loop re-fetches top N and repopulates the boards.

	Stats are stored as BigNumber ordered keys (BigNumber.ToOrderedKey), since an
	OrderedDataStore only takes integers and a stat may be a BigNumber table - the
	board rows decode the key back with BigNumber.FromOrderedKey for display.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local DataStoreService = game:GetService("DataStoreService")

local LeaderboardConfig = require(ReplicatedStorage.Shared.Configs.LeaderboardConfig)
local BigNumber = require(ReplicatedStorage.Shared.Modules.BigNumber)
local DataManager = require(ServerScriptService.Server.Data.Manager)

local CurrencyService

local GlobalLeaderboardService = {}

-- Resolved in Start() rather than at require time: init.server.luau requires
-- every service unprotected, so a missing board model here would take the whole
-- server bootstrap down with it.
--
-- GetValue is a function rather than a profile key because the ranked stat isn't
-- one: Cash/s is computed from the player's placed animals. It's the *base* rate,
-- with MoneyBoostService's timed x2 left out - a player who logged off mid-boost
-- would otherwise sit at a frozen double rank until they came back.
local BOARD_DEFINITIONS = {
	{
		-- Deliberately not the old "GlobalCashLeaderboard": that store holds
		-- cash-scale ordered keys, and leaving them in would pin lifetime balances
		-- above every real Cash/s entry forever. The old store is untouched, so the
		-- cash ranking is still there if it's ever wanted back.
		StoreName = "GlobalCashPerSecondLeaderboard_2",
		BoardPath = { "Functional", "LeaderBoards", "Cash", "BoardPart" },
		DataKey = "CashPerSecond",
		GetValue = function(player: Player): number
			return CurrencyService.GetBaseIncomePerSecond(player)
		end,
		ValueSuffix = "/s",
	},
}

local boards = {}

local lastSyncedValue: { [Player]: { [string]: number } } = {}
local nameCache: { [number]: string } = {}

local function getPlayerName(userId: number): string
	local connectedPlayer = Players:GetPlayerByUserId(userId)
	if connectedPlayer then
		return connectedPlayer.Name
	end

	local cached = nameCache[userId]
	if cached then
		return cached
	end

	local ok, name = pcall(Players.GetNameFromUserIdAsync, Players, userId)
	local resolved = ok and name or `Player{userId}`
	nameCache[userId] = resolved
	return resolved
end

local function syncPlayerStats()
	for _, player in Players:GetPlayers() do
		-- Every GetValue reads the profile, and a missing one reads as a zeroed
		-- stat rather than an error - without this guard a player whose profile is
		-- still loading (or already released) would overwrite their real standing
		-- with a 0.
		if not DataManager.GetData(player) then
			continue
		end

		lastSyncedValue[player] = lastSyncedValue[player] or {}

		for _, board in boards do
			local synced = lastSyncedValue[player]
			local stat = board.GetValue(player)
			-- FromAny accepts both a BigNumber and a plain number, so a board stat
			-- like Cash/s that never became a BigNumber still encodes correctly.
			local value = stat and BigNumber.ToOrderedKey(BigNumber.FromAny(stat))
			if value and synced[board.DataKey] ~= value then
				local ok, err = pcall(function()
					board.Store:SetAsync(tostring(player.UserId), value)
				end)
				if ok then
					-- player may have disconnected while SetAsync was yielding,
					-- clearing lastSyncedValue[player] via PlayerRemoving
					if lastSyncedValue[player] then
						lastSyncedValue[player][board.DataKey] = value
					end
				else
					warn(`GlobalLeaderboardService: failed to sync {board.DataKey} for {player.Name}:`, err)
				end
			end
		end
	end
end

local function clearRows(scrollingFrame: ScrollingFrame, template: Frame)
	for _, child in scrollingFrame:GetChildren() do
		if child:IsA("Frame") and child ~= template then
			child:Destroy()
		end
	end
end

local function refreshBoard(board)
	local ok, pages = pcall(function()
		return board.Store:GetSortedAsync(false, LeaderboardConfig.TopCount)
	end)
	if not ok then
		warn(`GlobalLeaderboardService: failed to fetch {board.DataKey} leaderboard:`, pages)
		return
	end

	local entries = pages:GetCurrentPage()
	local scrollingFrame = board.BoardPart.SurfaceGui.ScrollingFrame
	local template = scrollingFrame.UIGridLayout.Template
	clearRows(scrollingFrame, template)

	for rank, entry in entries do
		local userId = tonumber(entry.key)
		if not userId then continue end
		-- A zero is still written (so selling off every animal really does drop a
		-- player off the board), it just isn't drawn - otherwise a freshly created
		-- store would render a page of "0/s" rows. GetSortedAsync is descending, so
		-- the zeros are last and skipping them can't disturb the ranks above.
		if entry.value <= 0 then continue end

		local row = template:Clone()
		row.Name = entry.key
		row.Visible = true

		local rankLabel = row:FindFirstChild("TextLabel")
		local nameLabel = row:FindFirstChild("PlayerName")
		local valueLabel = row:FindFirstChild("AmountofCash")

		if rankLabel then rankLabel.Text = tostring(rank) end
		if nameLabel then nameLabel.Text = getPlayerName(userId) end
		if valueLabel then
			valueLabel.Text = BigNumber.Format(BigNumber.FromOrderedKey(entry.value)) .. (board.ValueSuffix or "")
		end

		row.Parent = scrollingFrame
	end
end

local function resolveBoards()
	for _, definition in BOARD_DEFINITIONS do
		local instance: Instance = workspace
		for _, segment in definition.BoardPath do
			instance = instance and instance:FindFirstChild(segment)
		end

		if not instance then
			warn(`GlobalLeaderboardService: no board part at workspace.{table.concat(definition.BoardPath, ".")} - skipping {definition.DataKey}`)
			continue
		end

		table.insert(boards, {
			Store = DataStoreService:GetOrderedDataStore(definition.StoreName),
			BoardPart = instance,
			DataKey = definition.DataKey,
			GetValue = definition.GetValue,
			ValueSuffix = definition.ValueSuffix,
		})
	end
end

function GlobalLeaderboardService.Start(Services)
	-- Injected rather than required at the top: init.server.luau registers every
	-- service synchronously before a single Start runs, so this can't be nil, and
	-- the board definitions only call GetValue from inside the sync loop.
	CurrencyService = Services.CurrencyService

	resolveBoards()

	syncPlayerStats()
	for _, board in boards do
		refreshBoard(board)
	end

	Players.PlayerRemoving:Connect(function(player)
		lastSyncedValue[player] = nil
	end)

	task.spawn(function()
		while true do
			task.wait(LeaderboardConfig.StatSyncInterval)
			syncPlayerStats()
		end
	end)

	task.spawn(function()
		while true do
			task.wait(LeaderboardConfig.DisplayRefreshInterval)
			for _, board in boards do
				refreshBoard(board)
			end
		end
	end)
end

return GlobalLeaderboardService
