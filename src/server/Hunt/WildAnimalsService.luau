--!strict
--[[
	WildAnimalsService

	Each player's own wild animals: HuntConfig.ANIMALS_PER_AREA in every area,
	each an animal AreasConfig.RollWildAnimal picked by its area's spawn weights
	crossing the valley from one gate to the gate opposite (WildCrossing).
	Nobody else sees them - each client draws only its own
	(WildAnimalsController). They carry no mutation: HuntService rolls it when
	one is shot.

	The one exception is the Eternal: every HuntConfig.ETERNAL_INTERVAL one
	random Eternal animal sets off for the whole server, announced to everyone
	and won by whoever shoots it first (Hunt.Claimed takes it off the others'
	screens). It isn't on any roster, and nothing replaces it.

	An area's gates come in pairs, one per lane (HuntConfig.CROSSING). Animals
	are shared out between the lanes, each lane runs one way, and neighbouring
	lanes run opposite ways.

	The roster lives only on the server and only for the session; it's built
	the first time the client asks for it (Hunt.Roster), once their data has
	loaded. An animal leaves it once, when it's shot (HuntService calls Take)
	or when it reaches the far gate, and a replacement sets off from the same
	gate HuntConfig.RESPAWN_DELAY later, sent on Hunt.Spawned.

	Reads Workspace.Map.Areas.<Area>.AnimalEntrances (the server has the whole
	map) and writes the countdown on Workspace.Functional.CountdownPart.
	SurfaceGui.Frame.EternalTimer.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local HuntConfig = require(ReplicatedStorage.Shared.Configs.HuntConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)
local WildCrossing = require(ReplicatedStorage.Shared.Modules.WildCrossing)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)

local CROSSING = HuntConfig.CROSSING

local WildAnimalsService = {}

type Lane = { West: Vector3, East: Vector3 }
type Roster = { [string]: HuntConfig.WildAnimal }

local rosters: { [Player]: Roster } = {}
local lanesByArea: { [string]: { Lane } } = {}
local rng = Random.new()
local nextId = 0
-- The Eternal crossing now, nil between them.
local eternal: HuntConfig.WildAnimal? = nil

-- The ground spot GATE_DEPTH studs behind a gate, `outward` being the way
-- out of the valley. Nil if the gate is missing or has no Exit.
local function GateSpot(gates: Instance?, name: string, outward: Vector3): Vector3?
	local gate = gates and gates:FindFirstChild(name)
	local exit = gate and gate:GetAttribute("Exit")
	return if typeof(exit) == "Vector3" then exit + outward * CROSSING.GATE_DEPTH else nil
end

-- An area's lanes, West1/East1 onward until a pair is missing. Read once -
-- the gates don't move.
local function GetLanes(area: string): { Lane }
	local cached = lanesByArea[area]
	if cached then
		return cached
	end
	local map = Workspace:FindFirstChild("Map")
	local areas = map and map:FindFirstChild("Areas")
	local folder = areas and areas:FindFirstChild(area)
	local gates = folder and folder:FindFirstChild(CROSSING.GATES_NAME)
	local lanes: { Lane } = {}
	while true do
		local number = #lanes + 1
		local west = GateSpot(gates, `West{number}`, -Vector3.xAxis)
		local east = GateSpot(gates, `East{number}`, Vector3.xAxis)
		if not (west and east) then
			break
		end
		table.insert(lanes, { West = west, East = east })
	end
	if #lanes == 0 then
		warn(`[WildAnimalsService] Map.Areas.{area}.{CROSSING.GATES_NAME} has no West1/East1 pair with Exit attributes; its animals can't spawn`)
	end
	lanesByArea[area] = lanes
	return lanes
end

-- Takes `id` off the roster; false if it had already gone.
local function Retire(roster: Roster, id: string): boolean
	if not roster[id] then
		return false
	end
	roster[id] = nil
	return true
end

-- The soonest time from `now` at least MIN_GAP away from every animal still
-- to leave `entrance`.
local function NextDeparture(roster: Roster, entrance: Vector3, now: number): number
	local departures = {}
	for _, animal in roster do
		if animal.Entrance == entrance then
			table.insert(departures, animal.StartsAt)
		end
	end
	table.sort(departures)
	local start = now
	for _, at in departures do
		if math.abs(start - at) < CROSSING.MIN_GAP then
			start = at + CROSSING.MIN_GAP
		end
	end
	return start
end

local Replace: (player: Player, roster: Roster, old: HuntConfig.WildAnimal) -> ()

-- A wild animal in `area`, setting off from `from` at server time `start`:
-- `forcedName`, or one picked by the area's spawn weights.
local function MakeAnimal(area: string, from: Vector3, to: Vector3, start: number, forcedName: string?): HuntConfig.WildAnimal
	nextId += 1
	local side = if rng:NextNumber() < 0.5 then -1 else 1
	local animal: HuntConfig.WildAnimal = {
		Id = tostring(nextId),
		AnimalName = forcedName or AreasConfig.RollWildAnimal(area, rng),
		Area = area,
		Entrance = from,
		Destination = to,
		Home = from:Lerp(to, 0.5),
		Sway = rng:NextNumber(CROSSING.SWAY.Min, CROSSING.SWAY.Max) * side,
		JumpAt = if rng:NextNumber() < CROSSING.JUMP_CHANCE
			then rng:NextNumber(CROSSING.JUMP_AT.Min, CROSSING.JUMP_AT.Max)
			else nil,
		StartsAt = start,
		EndsAt = start + WildCrossing.Duration(from, to),
	}
	return animal
end

-- The ends a lane is crossed between, first to last: each lane runs one way,
-- neighbouring lanes opposite ways.
local function LaneEnds(lane: Lane, areaIndex: number, laneIndex: number): (Vector3, Vector3)
	if (areaIndex + laneIndex) % 2 == 1 then
		return lane.East, lane.West
	end
	return lane.West, lane.East
end

type EternalChoice = { Area: string, AreaIndex: number, Name: string, Lanes: { Lane } }

-- Every Eternal animal that has an area with gates to cross.
local function EternalChoices(): { EternalChoice }
	local choices = {}
	for areaIndex, area in AreasConfig.AreaOrder do
		local lanes = GetLanes(area)
		if #lanes == 0 then
			continue
		end
		for _, entry in AreasConfig.Areas[area] do
			if AnimalsConfig.GetRarity(entry.Name) == "Eternal" then
				table.insert(choices, { Area = area, AreaIndex = areaIndex, Name = entry.Name, Lanes = lanes })
			end
		end
	end
	return choices
end

-- Sends a random Eternal off for the whole server. False if there's none to send.
local function SpawnEternal(): boolean
	local choices = EternalChoices()
	if #choices == 0 then
		return false
	end
	local pick = choices[rng:NextInteger(1, #choices)]
	local laneIndex = rng:NextInteger(1, #pick.Lanes)
	local from, to = LaneEnds(pick.Lanes[laneIndex], pick.AreaIndex, laneIndex)
	local now = Workspace:GetServerTimeNow()
	local wild = MakeAnimal(pick.Area, from, to, now, pick.Name)
	wild.EndsAt = now + HuntConfig.ETERNAL_CROSSING_TIME
	eternal = wild
	-- Arrived: kept ARRIVAL_GRACE longer for a shot already on its way.
	task.delay(HuntConfig.ETERNAL_CROSSING_TIME + HuntConfig.ARRIVAL_GRACE, function()
		if eternal == wild then
			eternal = nil
		end
	end)
	Net:RemoteEvent(RemoteConfig.Hunt.Spawned.Name):FireAllClients(wild)
	local toast = HuntConfig.ETERNAL_TOAST
	local message = `{toast.Before}{toast.Rarity} {pick.Name}{toast.After} {AreasConfig.DisplayName(pick.Area)}{toast.End}`
	Notify.All("eternal", message, { AnimalName = pick.Name, Area = pick.Area })
	return true
end

local function EternalTimerLabel(): TextLabel?
	local found: Instance? = Workspace:FindFirstChild("Functional")
	for _, name in { "CountdownPart", "SurfaceGui", "Frame", "EternalTimer" } do
		found = found and found:FindFirstChild(name)
	end
	return if found and found:IsA("TextLabel") then found else nil
end

-- Counts down to the next Eternal, on the sign and for real, for as long as
-- the server runs.
local function RunEternalTimer()
	local deadline = Workspace:GetServerTimeNow() + HuntConfig.ETERNAL_INTERVAL
	while true do
		local now = Workspace:GetServerTimeNow()
		local left = math.max(0, math.ceil(deadline - now))
		local label = EternalTimerLabel()
		if label then
			label.Text = string.format("Spawns in %02d:%02ds", left // 60, left % 60)
		end
		if left == 0 then
			local ok, result = pcall(SpawnEternal)
			if not ok then
				warn(`[WildAnimalsService] the Eternal didn't spawn: {result}`)
			end
			-- Also when there was none to send, so a map without one isn't
			-- asked again every second.
			deadline = now + HuntConfig.ETERNAL_INTERVAL
		end
		task.wait(1)
	end
end

-- A new animal on `player`'s roster, setting off at server time `start`.
local function Spawn(player: Player, roster: Roster, area: string, from: Vector3, to: Vector3, start: number): HuntConfig.WildAnimal
	local animal = MakeAnimal(area, from, to, start, nil)
	roster[animal.Id] = animal
	-- Arrived: kept ARRIVAL_GRACE longer for a shot already on its way.
	local lifetime = animal.EndsAt + HuntConfig.ARRIVAL_GRACE - Workspace:GetServerTimeNow()
	task.delay(math.max(0, lifetime), function()
		if rosters[player] == roster and Retire(roster, animal.Id) then
			Replace(player, roster, animal)
		end
	end)
	return animal
end

-- Sends `old`'s replacement off from the same gate, RESPAWN_DELAY from now.
function Replace(player: Player, roster: Roster, old: HuntConfig.WildAnimal)
	task.delay(HuntConfig.RESPAWN_DELAY, function()
		if rosters[player] ~= roster then
			return
		end
		local start = NextDeparture(roster, old.Entrance, Workspace:GetServerTimeNow())
		local animal = Spawn(player, roster, old.Area, old.Entrance, old.Destination, start)
		Net:RemoteEvent(RemoteConfig.Hunt.Spawned.Name):FireClient(player, animal)
	end)
end

-- One area's first animals: shared out between its lanes, each lane's spread
-- evenly over the time one of them takes to cross and be replaced.
local function FillArea(player: Player, roster: Roster, area: string, areaIndex: number, now: number)
	local lanes = GetLanes(area)
	for laneIndex, lane in lanes do
		local from, to = LaneEnds(lane, areaIndex, laneIndex)
		local count = (HuntConfig.ANIMALS_PER_AREA - laneIndex) // #lanes + 1
		local cycle = WildCrossing.Duration(from, to) + HuntConfig.ARRIVAL_GRACE + HuntConfig.RESPAWN_DELAY
		local first = now + (laneIndex - 1) * CROSSING.LANE_STAGGER
		for index = 0, count - 1 do
			Spawn(player, roster, area, from, to, first + index * cycle / count)
		end
	end
end

local function BuildRoster(player: Player): Roster
	local roster: Roster = {}
	local now = Workspace:GetServerTimeNow()
	for index, area in AreasConfig.AreaOrder do
		FillArea(player, roster, area, index, now)
	end
	return roster
end

local function ToList(roster: Roster): { HuntConfig.WildAnimal }
	local list = {}
	for _, animal in roster do
		table.insert(list, animal)
	end
	return list
end

-- Hunt.Roster: built on first ask, once the profile has loaded (a client can
-- ask before it has). The same roster comes back on every later ask.
local function OnRosterRequest(player: Player): { HuntConfig.WildAnimal }
	DataManager.YieldUntilLoadedOrReleased(player)
	if player.Parent ~= Players or not DataManager.GetData(player) then
		return {}
	end
	local roster = rosters[player]
	if not roster then
		roster = BuildRoster(player)
		rosters[player] = roster
	end
	local list = ToList(roster)
	if eternal then
		table.insert(list, eternal)
	end
	return list
end

-- The wild animal `id`, on `player`'s roster or the shared Eternal; nil if
-- there's no such animal.
function WildAnimalsService.Get(player: Player, id: string): HuntConfig.WildAnimal?
	local roster = rosters[player]
	if roster and eternal and eternal.Id == id then
		return eternal
	end
	return roster and roster[id]
end

-- Takes a shot animal off the roster and sends its replacement after it; the
-- Eternal goes for everyone instead.
function WildAnimalsService.Take(player: Player, id: string)
	local roster = rosters[player]
	if eternal and eternal.Id == id then
		eternal = nil
		for _, other in Players:GetPlayers() do
			if other ~= player then
				Net:RemoteEvent(RemoteConfig.Hunt.Claimed.Name):FireClient(other, id)
			end
		end
		return
	end
	local animal = roster and roster[id]
	if roster and animal and Retire(roster, id) then
		Replace(player, roster, animal)
	end
end

function WildAnimalsService.Start()
	Net:Handle(RemoteConfig.Hunt.Roster.Name, OnRosterRequest)
	task.spawn(RunEternalTimer)
	Players.PlayerRemoving:Connect(function(player)
		rosters[player] = nil
	end)
end

return WildAnimalsService
