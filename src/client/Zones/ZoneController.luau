--!strict
--[[
	ZoneController

	The client mirror of the server's ZoneTrackerService: which side of
	workspace.Functional.ZoneBorders.AnimalsBasesAreas the local player is on,
	polled every ZoneConfig.CHECK_INTERVAL with the same rule the server uses
	(Z below the border = Animals, otherwise Bases).

	GetZone lets client-only UI gate itself on where the player is (e.g.
	PlaytimeRewardsController only auto-opens in Bases) without a round trip.

	ZoneChanged fires (newZone, oldZone) on every crossing after the first
	resolution. The first tick only records where the player already is, the
	way WalkInAreaController resolves its initial area, so joining the game in
	Bases doesn't count as "walking into" it. A character that respawns on the
	other side does fire - dying in Animals and spawning at base is a crossing.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local ZoneConfig = require(ReplicatedStorage.Shared.Configs.ZoneConfig)

local localPlayer = Players.LocalPlayer

local ZoneController = {}

-- Created at load, not in Start, so subscribers can connect whatever order the
-- bootstrap's task.spawn'd Starts happen to run in.
local zoneChanged = Instance.new("BindableEvent")
zoneChanged.Name = "ZoneChanged"
ZoneController.ZoneChanged = zoneChanged.Event

--//Cache
local borderPart: BasePart? = nil
local currentZone: string? = nil

-- Same split as ZoneTrackerService.GetZone, so the client and server never
-- disagree about which side a player is on.
local function GetZoneAtZ(z: number, borderZ: number): string
	if z < borderZ then
		return ZoneConfig.Zones.Animals
	end
	return ZoneConfig.Zones.Bases
end

local function GetRootPart(): BasePart?
	local character = localPlayer.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- The zone the local player is in right now. Falls back to computing it on the
-- spot when the poll hasn't ticked yet (Start order, a character that spawned in
-- the last CHECK_INTERVAL), so a caller gating on "are they in Animals" never
-- sees a spurious nil. nil only when there's no character or no border yet.
function ZoneController.GetZone(): string?
	if currentZone then
		return currentZone
	end

	local rootPart = GetRootPart()
	if not (rootPart and borderPart) then
		return nil
	end
	return GetZoneAtZ(rootPart.Position.Z, borderPart.Position.Z)
end

function ZoneController.Start()
	local border = Workspace:WaitForChild("Functional"):WaitForChild("ZoneBorders"):WaitForChild("AnimalsBasesAreas")
	if not border:IsA("BasePart") then
		warn(`[Zone] {border:GetFullName()} is a {border.ClassName}, not a BasePart - zone crossings won't be tracked`)
		return
	end
	borderPart = border

	task.spawn(function()
		while true do
			local rootPart = GetRootPart()
			if rootPart then
				local newZone = GetZoneAtZ(rootPart.Position.Z, border.Position.Z)
				local oldZone = currentZone
				if newZone ~= oldZone then
					currentZone = newZone
					if oldZone ~= nil then
						zoneChanged:Fire(newZone, oldZone)
					end
				end
			end

			task.wait(ZoneConfig.CHECK_INTERVAL)
		end
	end)
end

return ZoneController
