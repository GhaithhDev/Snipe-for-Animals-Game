--[[
	AdminPlayerCommands

	The panel's Player and Give rows: commands aimed at one player who may be
	in this server, another one, or offline. AdminService queues each in a
	DataStore and whichever server holds the player applies it, so these run
	exactly once, even on a later join.

	Each command has two halves:
	  Parse  on the admin's server: the raw panel strings (A = first box or
	         picked id, B = second box) into a validated payload, or nil plus a
	         reason shown to the admin.
	  Apply  on the target's server: does it, and returns the line the target
	         is toasted with.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AdminConfig = require(ReplicatedStorage.Shared.Configs.AdminConfig)
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local AurasConfig = require(ReplicatedStorage.Shared.Configs.AurasConfig)
local BaseUpgradesConfig = require(ReplicatedStorage.Shared.Configs.BaseUpgradesConfig)
local GunsConfig = require(ReplicatedStorage.Shared.Configs.GunsConfig)
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local TrailsConfig = require(ReplicatedStorage.Shared.Configs.TrailsConfig)
local TrainingConfig = require(ReplicatedStorage.Shared.Configs.TrainingConfig)

--//Modules
local BigNumber = require(ReplicatedStorage.Shared.Modules.BigNumber)
local ClaimShowcase = require(ReplicatedStorage.Shared.Modules.ClaimShowcase)

--//Packages
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

-- Injected in Start() from Services: several of these sit downstream of the
-- admin modules in the require graph.
local AnimalsService
local CurrencyService
local DataManager
local GunService
local InventoryService
local MonetizationService
local PlotAssignment

export type Command = {
	Parse: (args: { [string]: any }) -> (any?, string?),
	Apply: (player: Player, data: any) -> string,
}

local AdminPlayerCommands = {}

local Commands: { [string]: Command } = {}
AdminPlayerCommands.Commands = Commands

------------------------------------------------------------------
-- Parsing helpers
------------------------------------------------------------------

local function parsePositiveAmount(raw: any, label: string): (number?, string?)
	local amount = AdminConfig.ParseAmount(raw)
	if not amount or amount <= 0 then
		return nil, `Enter a valid {label} (e.g. 1B, 500M, 10K).`
	end
	return amount
end

local function parseLevel(raw: any, maxLevel: number): (number?, string?)
	local level = AdminConfig.ParseNumber(raw)
	if not level then
		return nil, "Enter a valid level."
	end
	return math.clamp(math.floor(level), 1, maxLevel)
end

local function parseScale(raw: any): (number?, string?)
	local scale = AdminConfig.ParseNumber(raw)
	if not scale or scale <= 0 then
		return nil, "Enter a valid scale (e.g. 1.5)."
	end
	return math.min(scale, AdminConfig.MAX_GRANT_SCALE)
end

-- Rows with nothing to parse (Clear Inventory, Reset Data).
local function noArgs(_args): (any?, string?)
	return {}
end

------------------------------------------------------------------
-- Economy
------------------------------------------------------------------

Commands.AddCash = {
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

Commands.SetCash = {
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

Commands.AddRange = {
	Parse = function(args)
		local amount, err = parsePositiveAmount(args.A, "range")
		if not amount then return nil, err end
		return { Amount = amount }
	end,
	Apply = function(player, data)
		DataManager.Add(player, "Range", data.Amount)
		ClaimShowcase.Range(player, data.Amount)
		return `Gave {NumberFormat.Format(data.Amount)} Range`
	end,
}

Commands.SetRange = {
	Parse = function(args)
		local amount = AdminConfig.ParseAmount(args.A)
		if not amount or amount < 0 then
			return nil, "Enter a valid range (0 or higher)."
		end
		return { Amount = amount }
	end,
	Apply = function(player, data)
		DataManager.Set(player, "Range", data.Amount)
		return `Set Range to {NumberFormat.Format(data.Amount)}`
	end,
}

Commands.UpgradeTraining = {
	Parse = function(args)
		local level, err = parseLevel(args.A, TrainingConfig.MAX_LEVEL)
		if not level then return nil, err end
		return { Level = level }
	end,
	Apply = function(player, data)
		DataManager.Set(player, "TrainingLevel", data.Level)
		return `Set training dummy to level {data.Level}`
	end,
}

Commands.UpgradeBase = {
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

------------------------------------------------------------------
-- Grants
------------------------------------------------------------------

Commands.GrantAnimal = {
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
Commands.GrantPass = {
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

local function buildCosmeticCommand(category: string, config, label: string): Command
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

-- Owned and in hand, as if bought (skipping the ladder's order).
Commands.GrantGun = {
	Parse = function(args)
		if not GunsConfig.Guns[args.A] then
			return nil, "Pick a gun first."
		end
		return { GunName = args.A }
	end,
	Apply = function(player, data)
		if not GunService.Grant(player, data.GunName) then
			return `Couldn't give {data.GunName} (data still loading)`
		end
		return `Gave {data.GunName}`
	end,
}

Commands.GiveTrail = buildCosmeticCommand("Trails", TrailsConfig, "trail")
Commands.GiveAura = buildCosmeticCommand("Auras", AurasConfig, "aura")

------------------------------------------------------------------
-- Debug
------------------------------------------------------------------

local function keysOf(map: { [string]: any }?): { string }
	local keys = {}
	for key in map or {} do
		table.insert(keys, key)
	end
	return keys
end

-- Every pet goes: the placed pets come off the base first (back into
-- the inventory), then every inventory entry and its Tool is removed.
Commands.ClearInventory = {
	Parse = noArgs,
	Apply = function(player)
		AnimalsService.UnequipAllBaseAnimals(player)
		local animalIds = keysOf(DataManager.Get(player, "InventoryAnimals"))
		for _, animalId in animalIds do
			InventoryService.RemoveAnimal(player, animalId)
		end
		return `Removed {#animalIds} pets`
	end,
}

-- A fresh save, then a kick: every service holds state built from the old
-- data, and only a fresh join rebuilds all of it. Robux purchases are kept
-- (AdminConfig.RESET_KEEP_KEYS). Deferred a frame so the toast from this
-- command goes out first.
Commands.ResetData = {
	Parse = noArgs,
	Apply = function(player)
		DataManager.Reset(player, AdminConfig.RESET_KEEP_KEYS)
		task.defer(function()
			player:Kick(AdminConfig.RESET_KICK_MESSAGE)
		end)
		return "Your data was reset"
	end,
}

function AdminPlayerCommands.Start(Services: { [string]: any })
	AnimalsService = Services.AnimalsService
	CurrencyService = Services.CurrencyService
	DataManager = Services.Manager
	GunService = Services.GunService
	InventoryService = Services.InventoryService
	MonetizationService = Services.MonetizationService
	PlotAssignment = Services.PlotAssignment
end

return AdminPlayerCommands
