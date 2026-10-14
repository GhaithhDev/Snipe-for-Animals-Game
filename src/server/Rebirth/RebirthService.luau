--[[
	RebirthService

	A rebirth trades the player's Speed for a permanent treadmill multiplier.
	Each one needs the Speed stat to have reached that rebirth's SpeedRequired
	(RebirthConfig), then resets Speed back to a new player's and counts up
	PlayerData.Rebirths. TreadmillService.GetBaseSpeedPerSecond reads
	GetSpeedMultiplier, so the bonus applies everywhere treadmill gain does.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local RebirthConfig = require(ReplicatedStorage.Shared.Configs.RebirthConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)
local Template = require(ServerScriptService.Server.Data.Template)
local TreadmillService -- injected in Start

local RebirthService = {}

function RebirthService.GetSpeedMultiplier(player: Player): number
	return RebirthConfig.GetMultiplier(DataManager.Get(player, "Rebirths") or 0)
end

local function OnRequestRebirth(player: Player): boolean
	if not DataManager.GetData(player) then
		return false
	end

	local rebirths = DataManager.Get(player, "Rebirths") or 0
	local nextTier = RebirthConfig.GetNext(rebirths)
	if not nextTier then
		Notify.Send(player, "error", "You've reached the max rebirth!")
		return false
	end

	if (DataManager.Get(player, "Speed") or 0) < nextTier.SpeedRequired then
		Notify.Send(player, "error", `Reach {NumberFormat.Format(nextTier.SpeedRequired)} Speed to rebirth!`)
		return false
	end

	DataManager.Set(player, "Rebirths", rebirths + 1)
	DataManager.Set(player, "Speed", Template.Speed)
	TreadmillService.ApplySpeed(player)

	Notify.Send(player, "success", `Rebirthed! Treadmill Speed is now x{nextTier.Multiplier}`)
	Net:RemoteEvent(RemoteConfig.Notifications.Confetti.Name):FireClient(player)
	return true
end

function RebirthService.Start(Services)
	TreadmillService = Services.TreadmillService

	Net:Handle(RemoteConfig.Rebirth.RequestRebirth.Name, OnRequestRebirth)
end

return RebirthService
