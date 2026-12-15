--This service tracks which side of the map (Animals area or Bases area) each
--player is on: Animals past the shooting line's border, Bases before it.
--Falling off the map (ZoneConfig.FALL_OUT_DEPTH under the ground) sends a
--player home rather than leaving them to die at FallenPartsDestroyHeight.

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local WorldConfig = require(ReplicatedStorage.Shared.Configs.WorldConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Configs.ZoneConfig)

--//Services
-- Injected in Start() from Services rather than require()d, so this module
-- stays free of PlayerTeleportService's require graph.
local PlayerTeleportService

local ZoneTrackerService = {}

local playerZones: { [Player]: string } = {}
-- Players being sent home after a fall: the teleport yields while their base
-- streams in, and the poll mustn't start a second one meanwhile.
local rescuing: { [Player]: true } = {}

-- Bound in Start; also read by GetPlayerZone so a caller asking about a player
-- the poll hasn't reached yet still gets a real answer instead of nil.
local borderPart: BasePart?

local function GetZone(rootPart: BasePart, borderZ: number): string
	if rootPart.Position.Z < borderZ then
		return ZoneConfig.Zones.Animals
	end
	return ZoneConfig.Zones.Bases
end

-- Snapshot of every player currently tracked as being in `zoneName`.
function ZoneTrackerService.GetPlayersInZone(zoneName: string): { Player }
	local players = {}
	for player, zone in playerZones do
		if zone == zoneName then
			table.insert(players, player)
		end
	end
	return players
end

-- Mirror of GetPlayersInZone for a single player. Falls back to computing the
-- zone right now when the CHECK_INTERVAL poll hasn't ticked for them yet (a
-- character that spawned in the last 0.05s), so callers gating an action on
-- "are they in Bases" never see a spurious nil.
function ZoneTrackerService.GetPlayerZone(player: Player): string?
	local cached = playerZones[player]
	if cached then
		return cached
	end

	local rig = player.Character
	local rootPart = rig and rig:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not rootPart or not borderPart then
		return nil
	end
	return GetZone(rootPart, borderPart.Position.Z)
end

function ZoneTrackerService.Start(Services)
	PlayerTeleportService = Services.PlayerTeleportService

	local border = workspace.Functional.ZoneBorders:WaitForChild("AnimalsBasesAreas") :: BasePart
	borderPart = border

	Players.PlayerRemoving:Connect(function(player)
		playerZones[player] = nil
		rescuing[player] = nil
	end)

	task.spawn(function()
		while true do
			task.wait(ZoneConfig.CHECK_INTERVAL)

			local borderZ = border.Position.Z
			for _, player in Players:GetPlayers() do
				local rig = player.Character
				local rootPart = rig and rig:FindFirstChild("HumanoidRootPart") :: BasePart?
				if not rig or not rootPart then
					continue
				end

				-- Fell off the map: send them home instead of waiting for the
				-- void to kill them. TeleportToBase yields (it streams the base in),
				-- so it runs on its own thread and this loop keeps polling everyone.
				if rootPart.Position.Y < WorldConfig.GroundHeight - ZoneConfig.FALL_OUT_DEPTH then
					local humanoid = rig:FindFirstChildOfClass("Humanoid")
					if humanoid and humanoid.Health > 0 and not rescuing[player] then
						rescuing[player] = true
						task.spawn(function()
							PlayerTeleportService.TeleportToBase(player)
							rescuing[player] = nil
						end)
					end
					continue
				end

				playerZones[player] = GetZone(rootPart, borderZ)
			end
		end
	end)
end

return ZoneTrackerService
