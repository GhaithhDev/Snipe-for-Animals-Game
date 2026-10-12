--[[
	AdminService

	Backs the AdminPanel GUI. Every command is validated here, on the server,
	regardless of what the client sent - the panel is in every player's
	StarterGui, so hiding it client-side is cosmetic and the whitelist check
	below is the only real gate.

	Two delivery shapes:

	  Server commands (Instant Night, Grow All Eggs, Speed Boost, Spawn Event,
	  Freeze Guards) run locally and broadcast to every other live server via
	  MessagingService, JobId-guarded so a server never re-processes its own
	  broadcast.

	  Player commands (cash, speed, levels, grants) target one player who may
	  be in another server or offline entirely. They are appended to a
	  DataStore queue keyed by UserId and a broadcast nudge is published;
	  whichever server holds that player drains the queue with UpdateAsync,
	  which hands back the entries and clears them in a single atomic
	  operation. That atomicity - not the broadcast - is what makes delivery
	  exactly-once. Offline targets drain the same queue on their next join.

	The Speed multiplier is server-wide rather than per-player, so its state
	lives as plain module-level variables (the same treatment
	ServerBoostService uses) and is synced to Workspace attributes for
	ActiveBoostsConfig's "AdminXpBoost" entry to render.
]]

local DataStoreService = game:GetService("DataStoreService")
local MessagingService = game:GetService("MessagingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local Workspace = game:GetService("Workspace")

--//Configs
local AdminConfig = require(ReplicatedStorage.Shared.Configs.AdminConfig)
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local AurasConfig = require(ReplicatedStorage.Shared.Configs.AurasConfig)
local BaseUpgradesConfig = require(ReplicatedStorage.Shared.Configs.BaseUpgradesConfig)
local EggGuardsConfig = require(ReplicatedStorage.Shared.Configs.EggGuardsConfig)
local EggsConfig = require(ReplicatedStorage.Shared.Configs.EggsConfig)
local EventsConfig = require(ReplicatedStorage.Shared.Configs.Events.EventsConfig)
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local TrailsConfig = require(ReplicatedStorage.Shared.Configs.TrailsConfig)
local TreadmillConfig = require(ReplicatedStorage.Shared.Configs.TreadmillConfig)

--//Modules
local BigNumber = require(ReplicatedStorage.Shared.Modules.BigNumber)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

local TOPIC = "AdminAction"
local SYNC_INTERVAL = 1
local PENDING_PREFIX = "Pending_"
local MAX_SCALE = 100
-- Announcement text is broadcast through MessagingService, whose messages are
-- capped at 1 KB, and shown on one line of the banner - so it's kept short.
local MAX_ANNOUNCEMENT_LENGTH = 200

local AdminService = {}

local pendingStore = DataStoreService:GetDataStore("AdminPendingCommands")

local xpMultiplier = 1
local xpExpiresAt = 0
local lastSyncedXpMultiplier: number? = nil
local lastSyncedXpRemaining: number? = nil

-- Injected in Start() from the Services table rather than require()d here,
-- the same way TreadmillService takes its own dependencies. Several of these
-- sit downstream of AdminService in the require graph.
local CurrencyService
local DataManager
local EggGuardsService
local EventsService
local GrowingEggsService
local InventoryService
local MonetizationService
local NestResetService
local PlotAssignment
local TreadmillService

function AdminService.GetXpMultiplier(): number
	return (os.time() < xpExpiresAt) and xpMultiplier or 1
end

------------------------------------------------------------------
-- Player commands
------------------------------------------------------------------

-- Parse turns the raw strings the panel collected into a validated payload
-- (or nil plus a reason shown to the admin); Apply runs on whichever server
-- ends up holding the target and returns the confirmation line.
local PLAYER_COMMANDS: { [string]: { Parse: (any) -> (any?, string?), Apply: (Player, any) -> string } } = {}

local function parsePositiveAmount(raw: any, label: string): (number?, string?)
	local amount = AdminConfig.ParseAmount(raw)
	if not amount or amount <= 0 then
		return nil, `Enter a valid {label} (e.g. 1B, 500M, 10K).`
	end
	return amount
end

local function parseLevel(raw: any, maxLevel: number): (number?, string?)
	local level = tonumber(raw)
	if not level then
		return nil, "Enter a valid level."
	end
	return math.clamp(math.floor(level), 1, maxLevel)
end

local function parseScale(raw: any): (number?, string?)
	local scale = tonumber(raw)
	if not scale or scale <= 0 then
		return nil, "Enter a valid scale (e.g. 1.5)."
	end
	return math.min(scale, MAX_SCALE)
end

PLAYER_COMMANDS.AddCash = {
	Parse = function(args)
		local amount, err = parsePositiveAmount(args.A, "amount")
		if not amount then return nil, err end
		return { Amount = amount }
	end,
	Apply = function(player, data)
		CurrencyService.Add(player, data.Amount)
		return `Gave ${NumberFormat.Format(data.Amount)}`
	end,
}

PLAYER_COMMANDS.SetCash = {
	Parse = function(args)
		local amount = AdminConfig.ParseAmount(args.A)
		if not amount or amount < 0 then
			return nil, "Enter a valid amount (e.g. 1B, 500M, 0)."
		end
		return { Amount = amount }
	end,
	Apply = function(player, data)
		CurrencyService.Set(player, BigNumber.New(data.Amount))
		return `Set Cash to ${NumberFormat.Format(data.Amount)}`
	end,
}

PLAYER_COMMANDS.AddSpeed = {
	Parse = function(args)
		local amount, err = parsePositiveAmount(args.A, "speed")
		if not amount then return nil, err end
		return { Amount = amount }
	end,
	Apply = function(player, data)
		DataManager.Add(player, "Speed", data.Amount)
		TreadmillService.ApplySpeed(player)
		return `Gave {NumberFormat.Format(data.Amount)} Speed`
	end,
}

PLAYER_COMMANDS.SetSpeed = {
	Parse = function(args)
		local amount = AdminConfig.ParseAmount(args.A)
		if not amount or amount < 1 then
			return nil, "Enter a valid speed (1 or higher)."
		end
		return { Amount = amount }
	end,
	Apply = function(player, data)
		DataManager.Set(player, "Speed", data.Amount)
		TreadmillService.ApplySpeed(player)
		return `Set Speed to {NumberFormat.Format(data.Amount)}`
	end,
}

PLAYER_COMMANDS.UpgradeTreadmill = {
	Parse = function(args)
		local level, err = parseLevel(args.A, TreadmillConfig.MAX_LEVEL)
		if not level then return nil, err end
		return { Level = level }
	end,
	Apply = function(player, data)
		DataManager.Set(player, "TreadmillLevel", data.Level)
		return `Set treadmill to level {data.Level}`
	end,
}

PLAYER_COMMANDS.UpgradeBase = {
	Parse = function(args)
		local level, err = parseLevel(args.A, BaseUpgradesConfig.MAX_LEVEL)
		if not level then return nil, err end
		return { Level = level }
	end,
	Apply = function(player, data)
		DataManager.Set(player, "BaseLevel", data.Level)
		PlotAssignment.RefreshPlotBase(player)
		return `Set base to level {data.Level}`
	end,
}

PLAYER_COMMANDS.GrantEgg = {
	Parse = function(args)
		if not EggsConfig.Eggs[args.A] then
			return nil, "Pick an egg first."
		end
		local scale, err = parseScale(args.B)
		if not scale then return nil, err end
		return { EggName = args.A, Scale = scale }
	end,
	Apply = function(player, data)
		InventoryService.GrantEgg(player, data.EggName, data.Scale)
		return `Gave {data.EggName} (scale {data.Scale})`
	end,
}

PLAYER_COMMANDS.GrantAnimal = {
	Parse = function(args)
		if not AnimalsConfig.Pets[args.A] then
			return nil, "Pick an animal first."
		end
		local scale, err = parseScale(args.B)
		if not scale then return nil, err end
		return { AnimalName = args.A, Scale = scale }
	end,
	Apply = function(player, data)
		InventoryService.GrantAnimal(player, data.AnimalName, data.Scale)
		return `Gave {data.AnimalName} (scale {data.Scale})`
	end,
}

-- The Passes picker sends "Category/PassId" because GamePasses is a nested
-- table and ownership is namespaced by category (see MonetizationService's
-- buildOwnedKey) - the bare pass name isn't enough to grant with.
PLAYER_COMMANDS.GrantPass = {
	Parse = function(args)
		local category, passId = tostring(args.A):match("^(.-)/(.+)$")
		local passes = category and MonetizationConfig.GamePasses[category]
		if not (passes and passes[passId]) then
			return nil, "Pick a pass first."
		end
		return { Category = category, PassId = passId }
	end,
	Apply = function(player, data)
		MonetizationService.GrantPass(player, data.Category, data.PassId)
		return `Granted {data.Category}/{data.PassId}`
	end,
}

local function buildCosmeticCommand(category: string, config, label: string)
	return {
		Parse = function(args)
			if not config.Items[args.A] then
				return nil, `Pick a {label} first.`
			end
			return { Id = args.A }
		end,
		Apply = function(player, data)
			MonetizationService.GrantPass(player, category, data.Id)
			return `Unlocked {config.Items[data.Id].Name}`
		end,
	}
end

PLAYER_COMMANDS.GiveTrail = buildCosmeticCommand("Trails", TrailsConfig, "trail")
PLAYER_COMMANDS.GiveAura = buildCosmeticCommand("Auras", AurasConfig, "aura")

------------------------------------------------------------------
-- Pending queue
------------------------------------------------------------------

local function applyPlayerCommand(player: Player, commandName: string, data: any)
	local command = PLAYER_COMMANDS[commandName]
	if not command then
		warn(`AdminService: queued unknown command "{tostring(commandName)}"`)
		return
	end

	local ok, result = pcall(command.Apply, player, data)
	if ok then
		Notify.Send(player, "success", `[Admin] {result}`)
	else
		warn(`AdminService: {commandName} failed for {player.Name}:`, result)
	end
end

local function enqueue(userId: number, commandName: string, data: any): (boolean, string?)
	local ok, err = pcall(function()
		pendingStore:UpdateAsync(PENDING_PREFIX .. userId, function(current)
			local list = current or {}
			table.insert(list, { Command = commandName, Data = data })
			return list
		end)
	end)
	if not ok then
		warn("AdminService: failed to queue command:", err)
		return false, "Couldn't reach the datastore - command not queued."
	end
	return true
end

-- UpdateAsync hands back the entries and clears them in one atomic write, so
-- if this runs concurrently anywhere else only one caller ever sees a given
-- entry. Returning {} rather than nil because a nil return aborts the update
-- instead of deleting the key.
local function drainQueue(player: Player)
	local pending
	local ok, err = pcall(function()
		pendingStore:UpdateAsync(PENDING_PREFIX .. player.UserId, function(current)
			pending = current
			return {}
		end)
	end)
	if not ok then
		warn(`AdminService: failed to drain queue for {player.Name}:`, err)
		return
	end
	if not pending or #pending == 0 then
		return
	end

	DataManager.YieldUntilLoadedOrReleased(player)
	if not player:IsDescendantOf(Players) then
		return
	end

	for _, entry in pending do
		applyPlayerCommand(player, entry.Command, entry.Data)
	end
end

------------------------------------------------------------------
-- Broadcast
------------------------------------------------------------------

-- Runs identically on every server that processes this action: the
-- originating one immediately, and every other live server through the
-- MessagingService subscription in Start.
local function handleAction(action: string, data: { [string]: any })
	if action == "DrainQueue" then
		local player = Players:GetPlayerByUserId(data.UserId)
		if player then
			task.spawn(drainQueue, player)
		end
	elseif action == "SpeedBoost" then
		xpMultiplier = data.Multiplier
		xpExpiresAt = os.time() + data.Duration
		Notify.All("success", `An admin activated a {data.Multiplier}x Speed boost!`)
	elseif action == "InstantNight" then
		task.spawn(NestResetService.RunNightEvent)
	elseif action == "SpawnEvent" then
		task.spawn(EventsService.StartEvent, data.Id, data.Duration)
	elseif action == "GrowAllEggs" then
		for _, player in Players:GetPlayers() do
			task.spawn(GrowingEggsService.GrowAllEggsNow, player)
		end
		Notify.All("info", "An admin grew everyone's eggs!")
	elseif action == "FreezeGuards" then
		-- Same effect as buying the FreezeGuards dev product, minus the Robux -
		-- the way to exercise the freeze while its ProductId is still a
		-- placeholder. FreezeGuardsService's sync loop picks up the countdown.
		EggGuardsService.FreezeAll(data.Duration)
		Notify.All("info", `An admin froze every guard for {data.Duration}s!`)
	elseif action == "Announce" then
		Net:RemoteEvent(RemoteConfig.Admin.AdminAnnouncement.Name):FireAllClients(data.Name, data.UserId, data.Text)
	end
end

local function broadcast(action: string, data: { [string]: any })
	local ok, err = pcall(function()
		MessagingService:PublishAsync(TOPIC, {
			Action = action,
			Data = data,
			JobId = game.JobId,
		})
	end)
	if not ok then
		warn("AdminService: failed to publish to MessagingService:", err)
	end
end

------------------------------------------------------------------
-- Server commands
------------------------------------------------------------------

local SERVER_COMMANDS = {
	InstantNight = function()
		return {}
	end,
	GrowAllEggs = function()
		return {}
	end,
	FreezeGuards = function()
		return { Duration = EggGuardsConfig.FREEZE_DURATION }
	end,
	-- Filtered here, once, on the admin's own server: TextService needs the
	-- author present, and every other server just shows the filtered result it
	-- receives (handleAction). Text shown to other players has to go through
	-- the filter, admin or not.
	Announce = function(args, player: Player)
		local text = typeof(args.A) == "string" and args.A:match("^%s*(.-)%s*$") or ""
		if text == "" then
			return nil, "Type a message first."
		end
		if utf8.len(text) == nil or utf8.len(text) > MAX_ANNOUNCEMENT_LENGTH then
			return nil, `Keep it under {MAX_ANNOUNCEMENT_LENGTH} characters.`
		end

		local ok, filtered = pcall(function()
			local result = TextService:FilterStringAsync(text, player.UserId, Enum.TextFilterContext.PublicChat)
			return result:GetNonChatStringForBroadcastAsync()
		end)
		if not ok then
			warn("AdminService: couldn't filter announcement:", filtered)
			return nil, "Couldn't check the message - try again."
		end
		return { Name = player.Name, UserId = player.UserId, Text = filtered }
	end,
	SpeedBoost = function(args)
		local multiplier = tonumber(args.A)
		local minutes = tonumber(args.B)
		if not multiplier or multiplier < 1 then
			return nil, "Enter a valid multiplier (1 or higher)."
		end
		if not minutes or minutes <= 0 then
			return nil, "Enter a valid duration in minutes."
		end
		return { Multiplier = multiplier, Duration = minutes * 60 }
	end,
	-- A is the event id from the Events picker; B is an optional duration in
	-- minutes, falling back to the event's DefaultDuration when left blank.
	SpawnEvent = function(args)
		local eventConfig = typeof(args.A) == "string" and EventsConfig.Events[args.A]
		if not eventConfig then
			return nil, "Pick an event first."
		end

		local duration = eventConfig.DefaultDuration
		if args.B and args.B ~= "" then
			local minutes = tonumber(args.B)
			if not minutes or minutes <= 0 then
				return nil, "Enter a valid duration in minutes (or leave it blank)."
			end
			duration = minutes * 60
		end
		return { Id = args.A, Duration = duration }
	end,
}

------------------------------------------------------------------
-- Remotes
------------------------------------------------------------------

local function isAdmin(player: Player): boolean
	if not AdminConfig.WHITELIST_ACTIVE then
		return true
	end
	return AdminConfig.IsWhitelisted(player)
end

local function onResolveTarget(player: Player, name: any)
	if not isAdmin(player) or typeof(name) ~= "string" or name == "" then
		return { State = "NotFound" }
	end

	local ok, userId = pcall(Players.GetUserIdFromNameAsync, Players, name)
	if not ok or not userId then
		return { State = "NotFound" }
	end

	-- Roblox exposes no cross-server presence lookup, and the queue makes
	-- "in another server" and "offline" behave identically anyway (queue,
	-- nudge, delivered by whoever holds them) - so they're reported as one
	-- honest state rather than a guess.
	local target = Players:GetPlayerByUserId(userId)
	return {
		UserId = userId,
		Name = target and target.Name or name,
		State = target and "ThisServer" or "Queued",
	}
end

local function onRunCommand(player: Player, commandName: any, args: any)
	if not isAdmin(player) then
		warn(`AdminService: {player.Name} ({player.UserId}) tried to run "{tostring(commandName)}" but isn't whitelisted`)
		return false, "You aren't an admin."
	end
	if typeof(args) ~= "table" then
		return false, "Malformed command."
	end
	print(commandName,args)
	local serverCommand = SERVER_COMMANDS[commandName]
	if serverCommand then
		local data, err = serverCommand(args, player)
		if not data then
			return false, err
		end
		handleAction(commandName, data)
		broadcast(commandName, data)
		return true, "Done - applied on every server."
	end

	local playerCommand = PLAYER_COMMANDS[commandName]
	if not playerCommand then
		return false, "Unknown command."
	end

	local userId = tonumber(args.UserId)
	if not userId then
		return false, "Set a target player first."
	end

	local data, err = playerCommand.Parse(args)
	if not data then
		return false, err
	end

	-- Queue first, then nudge: the datastore is the source of truth, so the
	-- target being in this very server still goes through the queue rather
	-- than taking a shortcut that could double-apply alongside a drain.
	local queued, queueErr = enqueue(userId, commandName, data)
	if not queued then
		return false, queueErr
	end

	handleAction("DrainQueue", { UserId = userId })
	broadcast("DrainQueue", { UserId = userId })

	local target = Players:GetPlayerByUserId(userId)
	return true, target and "Done." or "Queued - applies when they're online."
end

function AdminService.Start(Services)
	CurrencyService = Services.CurrencyService
	DataManager = Services.Manager
	EggGuardsService = Services.EggGuardsService
	EventsService = Services.EventsService
	GrowingEggsService = Services.GrowingEggsService
	InventoryService = Services.InventoryService
	MonetizationService = Services.MonetizationService
	NestResetService = Services.NestResetService
	PlotAssignment = Services.PlotAssignment
	TreadmillService = Services.TreadmillService

	Net:Handle(RemoteConfig.Admin.GetStatus.Name, isAdmin)
	Net:Handle(RemoteConfig.Admin.ResolveTarget.Name, onResolveTarget)

	-- Toast every outcome to the admin from here, so the panel itself needs no
	-- notification code. The target separately gets their own "[Admin] ..."
	-- toast from applyPlayerCommand.
	Net:Handle(RemoteConfig.Admin.RunCommand.Name, function(player: Player, commandName: any, args: any)
		local ok, message = onRunCommand(player, commandName, args)
		Notify.Send(player, ok and "success" or "error", message)
		return ok, message
	end)

	local ok, err = pcall(function()
		MessagingService:SubscribeAsync(TOPIC, function(message)
			local data = message.Data
			if data and data.Action and data.JobId ~= game.JobId then
				handleAction(data.Action, data.Data)
			end
		end)
	end)
	if not ok then
		warn("AdminService: failed to subscribe to MessagingService:", err)
	end

	-- Anything queued while they were offline lands on join.
	Players.PlayerAdded:Connect(function(player)
		task.spawn(drainQueue, player)
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(drainQueue, player)
	end

	task.spawn(function()
		while true do
			task.wait(SYNC_INTERVAL)

			local currentMultiplier = AdminService.GetXpMultiplier()
			if lastSyncedXpMultiplier ~= currentMultiplier then
				lastSyncedXpMultiplier = currentMultiplier
				Workspace:SetAttribute("AdminXpMultiplier", currentMultiplier)
			end

			-- Remaining-seconds attribute for ActiveBoostsConfig's "Server"
			-- scope entries - the same pattern ServerBoostService uses for
			-- its own countdown.
			local remaining = math.max(0, xpExpiresAt - os.time())
			if lastSyncedXpRemaining ~= remaining then
				lastSyncedXpRemaining = remaining
				Workspace:SetAttribute("AdminXpRemainingSeconds", remaining)
			end
		end
	end)
end

return AdminService
