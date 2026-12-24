--!strict
--[[
	HuntService

	The server half of a hunt. The client (HuntController) plays the whole
	thing - aiming down the valley, the bullet cam, the egg's size climb,
	the hatch and reveal - but everything that decides what the player wins
	is rolled here, on Hunt.Shoot:

	  target  one of the player's own wild animals or the shared Eternal
	          (WildAnimalsService), within reach of their Range (HuntConfig.GetMaxDistance) where
	          its crossing has it now, with them on the shooting line
	  luck    the equipped gun's dice (GunsConfig.RollDice), multiplied
	  size    AnimalsConfig.RollScale with that luck
	  mutation  MutationsConfig.Roll with that luck
	  new     whether the animal was missing from DiscoveredAnimals before
	          this shot (the reveal's NEW! badge)

	The animal is saved into InventoryAnimals right away, so leaving
	mid-reveal can't lose it, but its Tool and claim card wait for
	Hunt.Finish (the reveal dismissed), so the reveal stays a surprise.
	Finish sends the player home, hands over the Tool and puts it in their
	hand, ready to place in their pen.

	A player counts as mid-hunt from Shoot until Finish, a death, or
	HuntConfig.MAX_SEQUENCE_TIME if Finish never comes (the Tool is handed
	over then instead, and a late Finish still sends them home) - a second
	Shoot inside that window is refused, as is one with the inventory full
	(InventoryConfig.MAX_ANIMALS). So is any Shoot before
	HuntConfig.GetMinSequenceTime after the last one, even if Finish came
	early: the soonest a real client could play the whole sequence.

	Hunt.TooFar (an animal clicked past the player's reach) feeds the Range
	pack offer (PainPointOffersService.OfferRange).
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local GunsConfig = require(ReplicatedStorage.Shared.Configs.GunsConfig)
local HuntConfig = require(ReplicatedStorage.Shared.Configs.HuntConfig)
local MutationsConfig = require(ReplicatedStorage.Shared.Configs.MutationsConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Modules
local ShootingLine = require(ReplicatedStorage.Shared.Modules.ShootingLine)
local WildCrossing = require(ReplicatedStorage.Shared.Modules.WildCrossing)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)
local FunnelAnalytics = require(ServerScriptService.Server.Analytics.FunnelAnalytics)
local GunService = require(ServerScriptService.Server.Hunt.GunService)
local InventoryService = require(ServerScriptService.Server.Inventory.InventoryService)
local PainPointOffersService = require(ServerScriptService.Server.Monetization.PainPointOffersService)
local TutorialService = require(ServerScriptService.Server.Tutorial.TutorialService)
local WildAnimalsService = require(ServerScriptService.Server.Hunt.WildAnimalsService)
-- Injected in Start() from Services, the way InventoryService takes them -
-- both sit on the far side of require cycles through InventoryService.
local AnimalsService
local PlayerTeleportService

local HuntService = {}

-- ToolGiven: the timeout already handed the Tool over (the entry is kept
-- for a late Finish).
type Pending = { AnimalId: string, ToolGiven: boolean? }

local pending: { [Player]: Pending } = {}
-- os.clock() before which the player's next Shoot is refused.
local nextShotAt: { [Player]: number } = {}
local lastTooFarAt: { [Player]: number } = {}

local rng = Random.new()

-- Under Server Authority a fired remote proves nothing about where the player
-- is standing, so the line's box (plus LINE_SLACK) is re-checked here.
local function IsOnLine(player: Player): boolean
	local character = player.Character
	local line = ShootingLine.Get()
	if not (character and line) then
		return false
	end
	return ShootingLine.IsOn(line, character:GetPivot().Position, HuntConfig.LINE_SLACK)
end

-- How far down the line `wild` is now. Nil before it sets off and once it's
-- gone (ARRIVAL_GRACE after reaching the far gate).
local function DistanceTo(wild: HuntConfig.WildAnimal): number?
	local line = ShootingLine.Get()
	if not line then
		return nil
	end
	local now = Workspace:GetServerTimeNow()
	if now < wild.StartsAt or now > wild.EndsAt + HuntConfig.ARRIVAL_GRACE then
		return nil
	end
	return ShootingLine.Distance(line, (WildCrossing.Sample(wild, now)))
end

local function IsInRange(player: Player, wild: HuntConfig.WildAnimal, selected: unknown?): boolean
	local distance = DistanceTo(wild)
	local range = DataManager.Get(player, "Range") or 0
	if selected ~= nil then
		if typeof(selected) ~= "number" or selected ~= selected then return false end
		range = math.clamp(selected, 0, range)
	end
	return distance ~= nil and distance <= HuntConfig.GetMaxDistance(range) + HuntConfig.RANGE_SLACK
end

-- A hunt whose Tool went out on the timeout no longer blocks the next one.
local function IsMidHunt(player: Player): boolean
	local current = pending[player]
	return current ~= nil and not current.ToolGiven
end

-- The hunt's Tool and claim card, handed over once: a later call (a Finish
-- after the timeout) just finds the Tool, so the card can't show twice.
local function HandOver(player: Player, entry: Pending): Tool?
	if entry.ToolGiven then
		return InventoryService.FindAnimalTool(player, entry.AnimalId)
	end
	entry.ToolGiven = true
	return InventoryService.GiveSavedAnimalTool(player, entry.AnimalId)
end

-- MAX_SEQUENCE_TIME passed without a Finish (an AFK player still on the
-- reveal card, or a hung client): hand the animal over anyway. The entry
-- stays, so a late press of the reveal still takes them home holding it.
local function ExpireIfStill(player: Player, entry: Pending)
	if pending[player] == entry then
		HandOver(player, entry)
	end
end

-- Dying or resetting ends the hunt wherever the client was, even in a phase
-- that never sends Finish. The respawn rebuilds the Tool from the profile;
-- this only makes sure the claim card shows now instead of on the timeout.
local function OnCharacterRemoving(player: Player)
	local current = pending[player]
	if current then
		pending[player] = nil
		HandOver(player, current)
	end
end

local function CanShoot(player: Player): boolean
	if IsMidHunt(player) or os.clock() < (nextShotAt[player] or 0) then
		return false
	end
	return DataManager.GetData(player) ~= nil and not InventoryService.IsFull(player) and IsOnLine(player)
end

-- The dice, the size and the save. Nil if the profile couldn't take it.
local function Roll(player: Player, wild: HuntConfig.WildAnimal): HuntConfig.Result?
	local _, gun = GunService.GetEquipped(player)
	local dice, luck = GunsConfig.RollDice(gun, rng)
	local mutation = MutationsConfig.Roll(rng, luck)
	local roll = AnimalsConfig.RollScale(luck)
	local scale = AnimalsConfig.GetScaleForRoll(wild.AnimalName, roll)

	-- Read before SaveAnimal, which marks it discovered.
	local isNew = not DataManager.Owns(player, "DiscoveredAnimals", wild.AnimalName)
	-- Saved only: the Tool and claim card come on Finish, after the reveal.
	local animalId = InventoryService.SaveAnimal(player, wild.AnimalName, scale, mutation)
	if not animalId then
		return nil
	end
	return {
		WildId = wild.Id,
		AnimalName = wild.AnimalName,
		Mutation = mutation,
		Area = wild.Area,
		Dice = dice,
		DiceNames = table.clone(gun.Dice),
		Luck = luck,
		Roll = roll,
		Scale = scale,
		AnimalId = animalId,
		MoneyPerSecond = AnimalsService.GetAnimalMoneyPerSecond(player, wild.AnimalName, scale, mutation),
		IsNew = isNew,
	}
end

-- Wild animals being won right now. The Eternal is shared, so two players can
-- shoot it at once: the first keeps it while their reward is saved.
local claiming: { [string]: true? } = {}

local function OnShoot(player: Player, wildId: unknown, selected: unknown?): HuntConfig.Result?
	if typeof(wildId) ~= "string" or #wildId > 32 or not CanShoot(player) then
		return nil
	end
	local wild = WildAnimalsService.Get(player, wildId)
	if not (wild and IsInRange(player, wild, selected)) then
		return nil
	end

	if claiming[wildId] then
		return nil
	end
	claiming[wildId] = true
	local ok, result = pcall(Roll, player, wild)
	claiming[wildId] = nil
	if not ok then
		warn(`[HuntService] the reward failed: {result}`)
		return nil
	end
	if not result then
		return nil
	end

	WildAnimalsService.Take(player, wildId)
	nextShotAt[player] = os.clock() + HuntConfig.GetMinSequenceTime(math.max(DistanceTo(wild) or 0, 0))
	local entry: Pending = { AnimalId = result.AnimalId }
	pending[player] = entry
	task.delay(HuntConfig.MAX_SEQUENCE_TIME, ExpireIfStill, player, entry)
	FunnelAnalytics.LogAnimalShot(player, wild.Area)
	TutorialService.CompleteSection(player, "Hunt")
	return result
end

-- Answers whether the player was sent home, once they're there.
local function OnFinish(player: Player): boolean
	local current = pending[player]
	if not current then
		return false
	end
	pending[player] = nil

	local moved = PlayerTeleportService.TeleportToBase(player)

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local tool = HandOver(player, current)
	if humanoid and tool then
		humanoid:EquipTool(tool)
	end
	return moved
end

-- An animal clicked past the player's reach: offer the Range pack that gets
-- there. Rate limited, and only for a real animal of theirs that really is
-- out of reach.
local function OnTooFar(player: Player, wildId: unknown)
	if typeof(wildId) ~= "string" or #wildId > 32 then
		return
	end
	if os.clock() - (lastTooFarAt[player] or 0) < HuntConfig.TOO_FAR_REPORT_INTERVAL then
		return
	end
	lastTooFarAt[player] = os.clock()
	local wild = WildAnimalsService.Get(player, wildId)
	local distance = wild and DistanceTo(wild)
	if wild and distance and not IsInRange(player, wild) then
		PainPointOffersService.OfferRange(player, distance)
	end
end

local function WatchCharacter(player: Player)
	player.CharacterRemoving:Connect(function()
		OnCharacterRemoving(player)
	end)
end

function HuntService.Start(Services)
	AnimalsService = Services.AnimalsService
	PlayerTeleportService = Services.PlayerTeleportService

	Net:Handle(RemoteConfig.Hunt.Shoot.Name, OnShoot)
	Net:Handle(RemoteConfig.Hunt.Finish.Name, OnFinish)
	Net:Connect(RemoteConfig.Hunt.TooFar.Name, OnTooFar)

	Players.PlayerAdded:Connect(WatchCharacter)
	for _, player in Players:GetPlayers() do
		WatchCharacter(player)
	end

	Players.PlayerRemoving:Connect(function(player)
		pending[player] = nil
		nextShotAt[player] = nil
		lastTooFarAt[player] = nil
	end)
end

return HuntService
