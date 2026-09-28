--[[
	AffordabilityService

	One place that answers "did this player just become able to afford the next
	thing feature X sells?" so the features themselves (treadmill/base upgrades,
	the axe shop, trails, auras) don't each reimplement the edge-triggering.

	A feature registers a key, its toast message and a getNext(player) that
	returns the id and Cash cost of the next thing it could sell that player
	(nil id = nothing left: max level, everything owned). This service keeps,
	per player and key, which target id is currently affordable and publishes
	it as the AffordabilityConfig.AttributeName(key) Player attribute (nil when
	nothing is) - AffordNoticeController turns that into the "!" billboards.

	The info toast fires only when a *cash change* makes a new target
	affordable, and only once the tutorial is done: its shop steps hand the
	player exactly the item's cost (TutorialService), so the toast would just
	repeat what the banner already says. The other two evaluation paths are
	deliberately silent:
	  * join - the marks show, but five toasts stacking on spawn is noise;
	  * Refresh - a feature just changed its own state (level went up, an item
	    was granted), so the attribute moves on to the next target and the "!"
	    re-pops on the client, but the player already got a "Purchased!" toast
	    for the action that caused it.

	Cash changes are observed through the CashMantissa/CashExponent attributes
	CurrencyService.SyncCash writes on every mutation - the same channel the
	client reads, so nothing in CurrencyService has to know about this. Both
	attributes are listened to because a x10 jump can move only the exponent;
	a change to both just evaluates twice, and the second pass is a no-op.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local AffordabilityConfig = require(ReplicatedStorage.Shared.Configs.AffordabilityConfig)

--//Modules
local BigNumber = require(ReplicatedStorage.Shared.Modules.BigNumber)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)

local AffordabilityService = {}

type GetNext = (player: Player) -> (string?, number?)
type Watcher = { message: string, getNext: GetNext }

local watchers: { [string]: Watcher } = {}

-- [player][key] = the affordable target's id, or false for "nothing
-- affordable". A missing key means the pair has never been evaluated.
local states: { [Player]: { [string]: string | false } } = {}

local function Evaluate(player: Player, key: string, notify: boolean)
	local watcher = watchers[key]
	local playerStates = states[player]
	if not watcher or not playerStates or not DataManager.GetData(player) then
		return -- unregistered, player gone, or profile not loaded yet (SetupPlayer re-runs once it is)
	end

	local id, cost = watcher.getNext(player)
	local affordable = id ~= nil
		and cost ~= nil
		and BigNumber.IsGreaterOrEqual(BigNumber.FromAny(DataManager.Get(player, "Cash")), BigNumber.New(cost))

	local newId: string | false = if affordable then id :: string else false
	if newId == playerStates[key] then
		return
	end
	playerStates[key] = newId
	player:SetAttribute(AffordabilityConfig.AttributeName(key), newId or nil)

	-- the "!" mark still moves during the tutorial; only the toast waits for it to end
	if notify and newId and DataManager.Get(player, "TutorialCompleted") then
		Notify.Send(player, "info", watcher.message)
	end
end

local function EvaluateAll(player: Player, notify: boolean)
	for key in watchers do
		Evaluate(player, key, notify)
	end
end

-- Registers a feature. Safe to call from any service's Start() regardless of
-- ordering: players already loaded get this key evaluated (silently) right
-- here, players still loading get it from their own SetupPlayer pass.
function AffordabilityService.Register(key: string, message: string, getNext: GetNext)
	if watchers[key] then
		warn(`AffordabilityService: Register called twice for "{key}" - overwriting previous watcher`)
	end
	watchers[key] = { message = message, getNext = getNext }

	for player in states do
		Evaluate(player, key, false)
	end
end

-- Silent re-evaluation for a feature that just changed the state its getNext
-- reads (level up, item granted) - moves the attribute on to the next target.
function AffordabilityService.Refresh(player: Player, key: string)
	Evaluate(player, key, false)
end

local function SetupPlayer(player: Player)
	states[player] = {}

	DataManager.YieldUntilLoadedOrReleased(player)
	if not player:IsDescendantOf(Players) or not states[player] then
		return
	end

	EvaluateAll(player, false)

	local function OnCashChanged()
		EvaluateAll(player, true)
	end
	player:GetAttributeChangedSignal("CashMantissa"):Connect(OnCashChanged)
	player:GetAttributeChangedSignal("CashExponent"):Connect(OnCashChanged)
end

function AffordabilityService.Start()
	for _, player in Players:GetPlayers() do
		task.spawn(SetupPlayer, player)
	end
	Players.PlayerAdded:Connect(SetupPlayer)
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
end

return AffordabilityService
