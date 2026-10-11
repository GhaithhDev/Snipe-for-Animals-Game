--[[
	AnimalsService

	Spawns and wanders the animal a hatched egg turns into, inside the
	hatching player's own base. Animals are never persisted as world
	Instances between sessions - only PlayerData.BaseAnimals (species, scale,
	offset from the base's Root part) is saved, and SpawnBaseAnimal re-derives
	the world Model from that data every time a player's base is (re)assigned,
	exactly like GrowingEggsService.SpawnGrowingEgg re-derives growing eggs
	from PlayerData.GrowingEggs.

	Movement/spawn/despawn/loop plumbing lives in PathfindingAgent (shared
	with EggGuardsService and any future pathfinding NPC service); everything
	below is base-animal-specific: a plain 2-state Idle/Wandering FSM with a
	single Walk animation (there's deliberately no Run track wired up here at
	all - a base animal only ever walks).
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local PathfindingAgent = require(script.Parent.PathfindingAgent)

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local BaseUpgradesConfig = require(ReplicatedStorage.Shared.Configs.BaseUpgradesConfig)
local BoostPassesConfig = require(ReplicatedStorage.Shared.Configs.BoostPassesConfig)
local GrowingEggsConfig = require(ReplicatedStorage.Shared.Configs.GrowingEggsConfig)
local PlotConfig = require(ReplicatedStorage.Shared.Configs.PlotConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local WeightConfig = require(ReplicatedStorage.Shared.Configs.WeightConfig)

--//Packages
local AnimalStatsGui = require(ReplicatedStorage.Shared.Packages.AnimalStatsGui)
local ModelUtils = require(ReplicatedStorage.Shared.Packages.ModelUtils)
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)
local ReplicatedTween = require(ReplicatedStorage.Shared.Modules.ReplicatedTween)

--//Services
local AnimationService = require(ServerScriptService.Server.Animation.AnimationService)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local EquipService = require(ServerScriptService.Server.Inventory.EquipService)
local InventoryService = require(ServerScriptService.Server.Inventory.InventoryService)
local MonetizationService = require(ServerScriptService.Server.Monetization.MonetizationService)
-- Safe to require outright: MoneyBoostService takes AnimalsService through its
-- Start(Services) injection rather than requiring it back, so this stays one-way.
local MoneyBoostService = require(ServerScriptService.Server.Currency.MoneyBoostService)
local MountService = require(ServerScriptService.Server.Mount.MountService)
local SpawnsEggsService = require(ServerScriptService.Server.Eggs.SpawnsEggsService)
local TutorialService = require(ServerScriptService.Server.Tutorial.TutorialService)

local AnimalModels = ReplicatedStorage.Shared.Assets.Animals
local plotSpawns = Workspace:WaitForChild("Functional"):WaitForChild("Spawns"):WaitForChild("Plots")

-- Offset is stored as plain X/Y/Z numbers, not a Vector3 - DataStores can
-- only hold UTF-8/JSON-safe data, same reasoning as GrowingEggsService's
-- GrowingEggData.
--
-- OffsetIsLocal: true means Offset is base.PrimaryPart.CFrame:PointToObjectSpace(position)
-- (rotation-safe - restores to the same relative spot no matter which way the
-- assigned plot is facing). Missing/false means Offset predates this and is a
-- raw base.PrimaryPart.Position - position world-space delta, which silently
-- assumed every plot shared the same rotation - kept working exactly as
-- before for data saved under the old scheme rather than reinterpreting (and
-- likely relocating) it under the new one.
type BaseAnimalData = {
	AnimalName: string,
	Scale: number,
	Offset: { X: number, Y: number, Z: number },
	OffsetIsLocal: boolean?,
}

local AnimalsService = {}

-- Populated by SpawnBaseAnimal (via PathfindingAgent.SpawnNPC's opts.registry)
-- so UnequipBaseAnimal/DespawnBaseAnimalModel can look up a running animal's
-- state and despawn it properly (PathfindingAgent.DespawnNPC) instead of a
-- bare model:Destroy(), which would leave RunLoop's Trove connections dangling
-- until the loop notices model.Parent == nil on its next tick.
local baseAnimalStates: { [Model]: any } = {}

local function GetBase(plotFolder: Instance): Model?
	return plotFolder:FindFirstChildWhichIsA("Model")
end

local function GetBaseAnimalsFolder(plotFolder: Instance): Folder
	local folder = plotFolder:FindFirstChild("BaseAnimals")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "BaseAnimals"
		folder.Parent = plotFolder
	end
	return folder :: Folder
end

-- Transient holding folder for a hatch showcase's temporary model - kept
-- separate from GetBaseAnimalsFolder/GrowingEggs so this throwaway prop is
-- never mistaken for a real growing egg or base animal by either's own scan
-- loop.
local function GetShowcaseFolder(plotFolder: Instance): Folder
	local folder = plotFolder:FindFirstChild("HatchShowcase")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "HatchShowcase"
		folder.Parent = plotFolder
	end
	return folder :: Folder
end

local function FindOwnedPlotFolder(player: Player): Instance?
	for _, plotFolder in plotSpawns:GetChildren() do
		if plotFolder:GetAttribute(PlotConfig.OWNER_ATTRIBUTE) == player.UserId then
			return plotFolder
		end
	end
	return nil
end

local function CountBaseAnimals(baseAnimals): number
	local count = 0
	for _ in baseAnimals do
		count += 1
	end
	return count
end

-- Shared by both routes into BaseAnimals (in-world click and the EquipAnimals
-- UI) so a player can't get two different explanations for the same cap.
local BASE_FULL_MESSAGE = "Base is full! Upgrade your base to place more."

local function GetBaseCapacity(player: Player): number?
	local level = DataManager.Get(player, "BaseLevel") or 1
	local levelConfig = BaseUpgradesConfig.Levels[level]
	return levelConfig and levelConfig.AnimalCapacity
end

local function FindBaseAnimalModel(plotFolder: Instance, animalId: string): Model?
	for _, model in GetBaseAnimalsFolder(plotFolder):GetChildren() do
		if model:GetAttribute("AnimalId") == animalId then
			return model :: Model
		end
	end
	return nil
end

local function DespawnBaseAnimalModel(model: Model)
	local state = baseAnimalStates[model]
	if state then
		PathfindingAgent.DespawnNPC(state, baseAnimalStates)
	else
		model:Destroy()
	end
end

local function GetRig(player: Player): Model?
	local rig = player.Character
	if not rig or not rig.Parent or not rig:FindFirstChild("Humanoid") or rig.Humanoid.Health <= 0 then
		return nil
	end
	return rig
end

-- Is `position` inside `base`'s bounding box, kept back from the edge by
-- GrowingEggsConfig.EDGE_PADDING (X/Z only) - identical check to
-- GrowingEggsService.IsWithinBase, duplicated here rather than requiring
-- that service (which would create a require cycle, since GrowingEggsService
-- already requires AnimalsService).
local function IsWithinBase(base: Model, position: Vector3): boolean
	local cframe, size = base:GetBoundingBox()
	local relative = cframe:PointToObjectSpace(position)
	return math.abs(relative.X) <= size.X / 2 - GrowingEggsConfig.EDGE_PADDING
		and math.abs(relative.Z) <= size.Z / 2 - GrowingEggsConfig.EDGE_PADDING
end

-- Glues a Trail to `part` (own copy of GrowingEggsService.AddPartTrail's
-- Attachment+Trail technique - Attachments at its top/bottom so the trail
-- reads as a streak behind it, not a single point).
local function AddPartTrail(part: BasePart, lifetime: number): Trail
	local halfHeight = part.Size.Y / 2

	local attachment0 = Instance.new("Attachment")
	attachment0.Name = "TrailAttachment0"
	attachment0.Position = Vector3.new(0, halfHeight, 0)
	attachment0.Parent = part

	local attachment1 = Instance.new("Attachment")
	attachment1.Name = "TrailAttachment1"
	attachment1.Position = Vector3.new(0, -halfHeight, 0)
	attachment1.Parent = part

	local trail = Instance.new("Trail")
	trail.Attachment0 = attachment0
	trail.Attachment1 = attachment1
	trail.Lifetime = lifetime
	trail.Color = ColorSequence.new(Color3.new(1, 1, 1))
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new(1, 0)
	trail.Parent = part

	return trail
end

-- White highlight so the showcase model reads clearly against its
-- surroundings while it spins/flies - Adornee'd to the whole model rather
-- than one part.
local function AddShowcaseHighlight(model: Model): Highlight
	local highlight = Instance.new("Highlight")
	highlight.FillColor = Color3.new(1, 1, 1)
	highlight.OutlineColor = Color3.new(1, 1, 1)
	highlight.FillTransparency = AnimalsConfig.SHOWCASE_HIGHLIGHT_FILL_TRANSPARENCY
	highlight.OutlineTransparency = AnimalsConfig.SHOWCASE_HIGHLIGHT_OUTLINE_TRANSPARENCY
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.Adornee = model
	highlight.Parent = model
	return highlight
end

-- Chains `stepsLeft` partial Y-axis turns via ReplicatedTween (each covering
-- SHOWCASE_SPIN_SPEED * stepTime degrees), calling onDone() once they've all
-- played - see AnimalsConfig.SHOWCASE_SPIN_SPEED for why a single step's
-- rotation has to stay well under 360°. Position-preserving, same
-- "CFrame * CFrame.Angles(...)" trick GrowingEggsService's wiggle animations
-- already use.
local function SpinInPlace(primaryPart: BasePart, stepsLeft: number, stepTime: number, onDone: () -> ())
	if stepsLeft <= 0 or not primaryPart.Parent then
		onDone()
		return
	end

	local target = primaryPart.CFrame * CFrame.Angles(0, math.rad(AnimalsConfig.SHOWCASE_SPIN_SPEED * stepTime), 0)
	ReplicatedTween.Tween(primaryPart, TweenInfo.new(stepTime, Enum.EasingStyle.Linear), { CFrame = target })
	task.delay(stepTime, function()
		SpinInPlace(primaryPart, stepsLeft - 1, stepTime, onDone)
	end)
end

-- Never trust a computed wander point's raw Y - raycast straight down from
-- well above it to find the real floor there (same technique as
-- GrowingEggsService.SnapToGround / CarryEggsService.GetGroundPosition).
local function SnapToGround(position: Vector3, excludeModel: Instance): Vector3?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { excludeModel }

	local origin = Vector3.new(position.X, position.Y + 50, position.Z)
	local result = Workspace:Raycast(origin, Vector3.new(0, -100, 0), params)
	return result and result.Position or nil
end

-- (egg's overall size / animal template's own overall size) * SCALE_MULTIPLIER -
-- overall size is the cube root of bounding-box volume (ModelUtils.GetOverallSize),
-- not a footprint radius - a footprint-radius match only guarantees the animal's
-- longest horizontal axis equals the egg's diameter, leaving an elongated animal
-- (e.g. a Scorpion) badly undersized on its other two axes. Matching volume instead
-- is the closest a single uniform scale factor can get two differently-shaped
-- models to read as the same overall size.
local function ComputeAnimalScale(eggName: string, eggScale: number, animalName: string): number?
	local eggSize = SpawnsEggsService.GetEggOverallSize(eggName, eggScale)
	local template = AnimalModels:FindFirstChild(animalName)
	if not (eggSize and template and template:IsA("Model")) then
		return nil
	end

	local _, size = template:GetBoundingBox()
	local animalSize = ModelUtils.GetOverallSize(size)
	if animalSize <= 0 then
		return nil
	end

	return (eggSize / animalSize) * AnimalsConfig.SCALE_MULTIPLIER
end

-- Memoized: a pure function of static replicated assets (egg/animal template
-- bounding boxes never change at runtime), so it only ever needs computing
-- once per species.
local baselineScaleCache: { [string]: number } = {}

local function GetBaselineScale(animalName: string): number?
	local cached = baselineScaleCache[animalName]
	if cached then
		return cached
	end

	local petConfig = AnimalsConfig.Pets[animalName]
	local baseline = petConfig and ComputeAnimalScale(petConfig.HatchesFrom, 1, animalName)
	if baseline then
		baselineScaleCache[animalName] = baseline
	end
	return baseline
end

-- 1 at a common (EggScale = 1) roll, growing linearly with how much bigger
-- than that baseline this specific animal's roll turned out - mathematically
-- equal to the animal's raw EggScale roll (ComputeAnimalScale is linear in
-- eggScale, so the species-specific egg/animal-size-ratio constant cancels
-- out of this ratio), recovered here from the persisted Scale without
-- needing to persist EggScale separately.
function AnimalsService.GetSizeMoneyMultiplier(animalName: string, scale: number): number
	local baseline = GetBaselineScale(animalName)
	if not baseline or baseline <= 0 then
		return 1
	end
	return scale / baseline
end

-- What one placed animal earns per second: its species rate, scaled by how big
-- this particular animal rolled and by its owner's Money2x pass. The single
-- source of truth for both CurrencyService.Tick's real payout and the model's
-- MoneyPerSecond attribute, so the client's floating popup can't drift from
-- what's actually being paid.
--
-- Money2x is confined to this passive pet income on purpose - the shop tile
-- promises "Double your obtained Cash from Pets", so CurrencyService.Add (index
-- rewards, money packs) stays unmultiplied. MoneyBoostService's timed x2 is
-- scoped to match it, and applies here for the same reason.
--
-- Because the timed boost lands here, the sum of this over a player's animals
-- (CurrencyService.GetIncomePerSecond) is boosted too - and that figure sizes
-- every progress-scaled reward and pack. CurrencyService.GetBaseIncomePerSecond
-- is what divides it back out; see the note there.
function AnimalsService.GetAnimalMoneyPerSecond(player: Player, animalName: string, scale: number): number
	local petConfig = AnimalsConfig.Pets[animalName]
	if not petConfig then
		return 0
	end

	local perSecond = petConfig.MoneyPerSecond * AnimalsService.GetSizeMoneyMultiplier(animalName, scale)

	local money2x = BoostPassesConfig.Money2x
	if MonetizationService.OwnsPass(player, "Boosts", money2x.PassId) then
		perSecond *= money2x.Multiplier
	end

	perSecond *= MoneyBoostService.GetMultiplierForPlayer(player)

	return perSecond
end

-- Picks a uniform-random point inside `base`'s own bounding box, inset by
-- GrowingEggsConfig.EDGE_PADDING on X/Z (the same "3 studs from the edge"
-- padding GrowingEggsService.IsWithinBase uses for egg placement) - a
-- bigger/upgraded base naturally gives more room to roam since this is
-- computed straight from the base's real bounding box, not a fixed radius.
-- Retries a few times if a pick fails to ground-snap (e.g. lands over a
-- hole/prop), falling back to `fallback` if every attempt fails.
local function PickWanderTarget(base: Model, excludeModel: Instance, fallback: Vector3): Vector3
	local cframe, size = base:GetBoundingBox()
	local halfX = math.max(size.X / 2 - GrowingEggsConfig.EDGE_PADDING, 0)
	local halfZ = math.max(size.Z / 2 - GrowingEggsConfig.EDGE_PADDING, 0)

	for _ = 1, AnimalsConfig.WANDER_MAX_ATTEMPTS do
		local localPoint = Vector3.new((math.random() * 2 - 1) * halfX, 0, (math.random() * 2 - 1) * halfZ)
		local worldPoint = cframe:PointToWorldSpace(localPoint)
		local grounded = SnapToGround(worldPoint, excludeModel)
		if grounded then
			return grounded
		end
	end

	return fallback
end

local function getAgentRadius(model: Model): number
	return model:GetExtentsSize().X / 2
end

local function getAgentHeight(model: Model): number
	return model:GetExtentsSize().Y
end

-- Ignores Y, same reasoning as EggGuardsService.horizontalDistance - the
-- animal's root sits at a different height than the ground target it's
-- walking toward.
local function horizontalDistance(a: Vector3, b: Vector3): number
	return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end

-- Stops the outgoing mode's animation and resumes the incoming one, via
-- state.animations (only "Wandering" has an entry - Idle plays nothing).
local function setMode(state, newMode: string)
	if state.mode == newMode then
		return
	end

	local previousAnimation = state.animations[state.mode]
	local nextAnimation = state.animations[newMode]
	state.mode = newMode

	if previousAnimation and previousAnimation ~= nextAnimation then
		AnimationService.Stop(state.model, previousAnimation)
	end
	if nextAnimation then
		AnimationService.Resume(state.model, nextAnimation)
	end
end

local function think(state)
	local root = state.root
	if not root or not root.Parent then
		return
	end

	if state.mode == "Wandering" then
		if horizontalDistance(root.Position, state.wanderTarget) <= AnimalsConfig.ARRIVE_EPSILON then
			setMode(state, "Idle")
			state.nextWanderAt = os.clock()
				+ AnimalsConfig.WANDER_INTERVAL_MIN
				+ math.random() * (AnimalsConfig.WANDER_INTERVAL_MAX - AnimalsConfig.WANDER_INTERVAL_MIN)
		end
		return
	end

	if os.clock() >= state.nextWanderAt then
		local base = GetBase(state.plotFolder)
		if not base then
			return
		end
		state.wanderTarget = PickWanderTarget(base, state.model, state.spawnCenter)
		setMode(state, "Wandering")
	end
end

local function locomote(state)
	local root = state.root
	if not root or not root.Parent then
		return
	end
	local humanoid = state.humanoid
	if not humanoid or humanoid.Health <= 0 then
		return
	end

	if state.mode == "Wandering" then
		PathfindingAgent.MoveToward(state, state.wanderTarget, { repathDistance = AnimalsConfig.REPATH_DISTANCE })
	else
		PathfindingAgent.StopPath(state)
	end
end

-- A base animal's own billboard reads its own MoneyPerSecond attribute, so the
-- model is both the thing measured and the rate source. The held-Tool twin
-- (InventoryService.BuildAnimalModel) passes the Tool instead.
local function AddStatsGui(model: Model, animalName: string)
	AnimalStatsGui.Attach(model, animalName, model)

	local humanoid = model:FindFirstChildWhichIsA("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
end
-- Reusable spawn function used both for a fresh hatch and session-restore.
-- `data.Offset` (base.PrimaryPart.CFrame:PointToObjectSpace(spawnPosition),
-- captured once at hatch time) is the sole source of truth for where the
-- animal belongs, so both call sites resolve to the same spot regardless of
-- which way the assigned plot happens to be facing.
function AnimalsService.SpawnBaseAnimal(plotFolder: Instance, player: Player, animalId: string, data: BaseAnimalData): Model?
	local base = GetBase(plotFolder)
	if not (base and base.PrimaryPart) then
		return nil
	end

	local template = AnimalModels:FindFirstChild(data.AnimalName)
	if not template or not template:IsA("Model") then
		warn(`AnimalsService: no template found for animal "{data.AnimalName}" - skipping`)
		return nil
	end

	local offset = Vector3.new(data.Offset.X, data.Offset.Y, data.Offset.Z)
	local spawnPosition = if data.OffsetIsLocal
		then base.PrimaryPart.CFrame:PointToWorldSpace(offset)
		else base.PrimaryPart.Position - offset -- legacy world-space data, unchanged behavior

	local model = template:Clone()

	model:SetAttribute("MoneyPerSecond", AnimalsService.GetAnimalMoneyPerSecond(player, data.AnimalName, data.Scale))

	if data.Scale >= 1 then
		AddStatsGui(model, data.AnimalName)
	end
	model:ScaleTo(data.Scale)
	if data.Scale < 1 then
		AddStatsGui(model, data.AnimalName)
	end
	ModelUtils.AlignModelBottom(model, spawnPosition)

	ModelUtils.DisableDescendantsCollision(model, true)

	local agentParams = {
		AgentRadius = getAgentRadius(model),
		AgentHeight = getAgentHeight(model),
		AgentCanJump = true,
		AgentCanClimb = false,
		WaypointSpacing = 4,
	}

	-- Set before SpawnNPC, which is what parents the model: an attribute written
	-- after the model is already in the world replicates as its own delta, and
	-- WeightHoverController's ChildAdded gate reads AnimalId the moment the
	-- model appears with no retry if it isn't there yet. None of these depend on
	-- the model being parented - GetBoundingBox works unparented - so this is
	-- the same order SpawnBareEgg already uses for EggName/WeightKg.
	model:SetAttribute("AnimalId", animalId)

	-- Computed once here (covers both a fresh hatch-placement and every
	-- rejoin's RestoreBaseAnimals respawn) and cached as an Attribute so the
	-- client hover controller never has to touch GetBoundingBox() itself.
	local _, size = model:GetBoundingBox()
	model:SetAttribute("WeightKg", WeightConfig.ComputeWeight(size))

	local state = PathfindingAgent.SpawnNPC({
		model = model,
		name = data.AnimalName,
		parent = GetBaseAnimalsFolder(plotFolder),
		agentParams = agentParams,
		registry = baseAnimalStates,
	})

	state.mode = "Idle"
	state.plotFolder = plotFolder
	state.spawnCenter = spawnPosition
	state.wanderTarget = spawnPosition
	state.nextWanderAt = os.clock()
		+ AnimalsConfig.WANDER_INTERVAL_MIN
		+ math.random() * (AnimalsConfig.WANDER_INTERVAL_MAX - AnimalsConfig.WANDER_INTERVAL_MIN)
	state.animations = {
		Wandering = data.AnimalName .. "Walk",
	}

	if state.humanoid then
		state.humanoid.WalkSpeed = AnimalsConfig.WALK_SPEED
	end

	-- Warm up the Walk track once (forces it to load, lets a late joiner
	-- replay it correctly) then immediately silence it - Idle intentionally
	-- has no animation of its own, so "walk not run" is structural: there is
	-- no Run track wired up for a base animal at all.
	AnimationService.Play(state.model, state.animations.Wandering, true, Enum.AnimationPriority.Movement)
	AnimationService.Stop(state.model, state.animations.Wandering)

	task.spawn(
		PathfindingAgent.RunLoop,
		state,
		think,
		locomote,
		AnimalsConfig.THINK_INTERVAL,
		AnimalsConfig.LOCOMOTION_STEP
	)

	

	return model
end

-- Flight phase of the showcase: replicates a bezier from the spot the
-- animal just finished spinning at to a point in front of the player's
-- torso (see HatchShowcaseController.luau for the client-side evaluator),
-- then once the flight's had time to finish, destroys the temporary model
-- and actually grants the animal - InventoryService.GrantAnimal, not
-- BaseAnimals, since it's the player's to place from their inventory now.
local function StartShowcaseFlight(model: Model, primaryPart: BasePart, player: Player, animalName: string, scale: number)
	if not model.Parent then
		return
	end

	local rig = player.Character
	local hrp = rig and rig:FindFirstChild("HumanoidRootPart") :: BasePart?
	local startCFrame = primaryPart.CFrame
	local targetCFrame = if hrp
		then hrp.CFrame * CFrame.new(AnimalsConfig.SHOWCASE_TARGET_OFFSET)
		else startCFrame -- player left mid-animation; just hold in place, still finishes/grants below

	local peakPosition = (startCFrame.Position + targetCFrame.Position) / 2
		+ Vector3.new(0, AnimalsConfig.SHOWCASE_ARC_PEAK_HEIGHT, 0)
	local peakCFrame = CFrame.new(peakPosition) * (startCFrame - startCFrame.Position)

	AddPartTrail(primaryPart, AnimalsConfig.SHOWCASE_TRAIL_LIFETIME)

	primaryPart:SetAttribute("ShowcaseStart", startCFrame)
	primaryPart:SetAttribute("ShowcasePeak", peakCFrame)
	primaryPart:SetAttribute("ShowcaseTarget", targetCFrame)
	primaryPart:SetAttribute("ShowcaseStartTime", Workspace:GetServerTimeNow())

	task.delay(AnimalsConfig.SHOWCASE_FLIGHT_TIME, function()
		model:Destroy()
		InventoryService.GrantAnimal(player, animalName, scale)
	end)
end

-- "It hatched!": a temporary, non-wandering copy of the animal appears at
-- the egg's explosion point, spins in place, then flies to the player and
-- (once the flight's finished) is granted as an inventory Tool - see
-- StartShowcaseFlight. This model is never a real NPC (no PathfindingAgent,
-- no Humanoid) - it's a static prop being tweened/bezier-flown, exactly like
-- ExplodeEgg's own scattering parts.
local function PlayHatchShowcase(plotFolder: Instance, player: Player, animalName: string, scale: number, spawnPosition: Vector3)
	local template = AnimalModels:FindFirstChild(animalName)
	if not template or not template:IsA("Model") then
		warn(`AnimalsService: no template found for animal "{animalName}" - skipping showcase`)
		return
	end

	local model = template:Clone()
	model:ScaleTo(scale)
	ModelUtils.DisableDescendantsCollision(model, true)

	local primaryPart = model.PrimaryPart or model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not primaryPart then
		model:Destroy()
		return
	end
	model.PrimaryPart = primaryPart

	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid:Destroy()
	end

	
	-- while it's mid-spin.
	ModelUtils.AlignModelCenter(model, spawnPosition)
	model.PrimaryPart.Anchored = true
	model.Parent = GetShowcaseFolder(plotFolder)
	AddShowcaseHighlight(model)

	local stepTime = AnimalsConfig.SHOWCASE_SPIN_TIME / AnimalsConfig.SHOWCASE_SPIN_STEPS
	SpinInPlace(primaryPart, AnimalsConfig.SHOWCASE_SPIN_STEPS, stepTime, function()
		StartShowcaseFlight(model, primaryPart, player, animalName, scale)
	end)
end

-- Kicks off the hatch showcase for a freshly-hatched egg - called from
-- GrowingEggsService.ExplodeEgg's reward hook - `eggModel` is still parented
-- at that point (about to fade), so its EggName/EggScale attributes are read
-- directly off it; `explodeCenter` is ExplodeEgg's own `center` local
-- (the egg's bounding-box center, captured before it scattered).
function AnimalsService.SpawnAnimalFromHatch(eggModel: Model, plotFolder: Instance, player: Player, explodeCenter: Vector3)
	local eggName = eggModel:GetAttribute("EggName")
	local eggScale = eggModel:GetAttribute("EggScale")
	local animalName = eggName and AnimalsConfig.PetForEgg[eggName]
	if not (animalName and eggScale) then
		warn(`AnimalsService: no pet configured for egg "{tostring(eggName)}" - skipping animal spawn`)
		return
	end

	local scale = ComputeAnimalScale(eggName, eggScale, animalName)
	if not scale then
		return
	end

	local spinPosition = explodeCenter + AnimalsConfig.SHOWCASE_SPIN_POSITION_OFFSET
	PlayHatchShowcase(plotFolder, player, animalName, scale, spinPosition)
end

-- Equip-tool-and-click-in-base transfer: the animal-side twin of
-- GrowingEggsService.ValidatePlaceEgg. Moves the animal from
-- PlayerData.InventoryAnimals (+ its Tool) to PlayerData.BaseAnimals (+ a
-- wandering NPC), reusing the same animalId across both so nothing new
-- needs generating.
function AnimalsService.ValidatePlaceAnimal(player: Player, clickedPosition: Vector3)
	if typeof(clickedPosition) ~= "Vector3" then
		return
	end

	local rig = GetRig(player)
	if not rig then
		return
	end

	local tool = EquipService.GetEquippedTool(rig)
	local animalId = tool and tool:GetAttribute("AnimalId")
	if not animalId then
		return
	end

	local plotFolder = FindOwnedPlotFolder(player)
	local base = plotFolder and GetBase(plotFolder)
	if not (plotFolder and base and base.PrimaryPart) then
		return
	end

	local position = SnapToGround(clickedPosition, rig)
	if not position or not IsWithinBase(base, position) then
		-- Throttled, not Send: PlaceAnimal fires on every left-click while an
		-- animal Tool is equipped, so panning the camera over open ground
		-- would otherwise stack one toast per click.
		Notify.Throttled(player, "error", "Can't place pet here!")
		return -- outside the base, or too close to its edge
	end

	local baseAnimals = DataManager.Get(player, "BaseAnimals")
	if not baseAnimals then
		return
	end

	local capacity = GetBaseCapacity(player)
	if capacity and CountBaseAnimals(baseAnimals) >= capacity then
		Notify.Throttled(player, "error", BASE_FULL_MESSAGE)
		return -- base is full
	end

	local removed = InventoryService.RemoveAnimal(player, animalId)
	if not removed then
		return -- stale tool / already placed elsewhere
	end

	local offset = base.PrimaryPart.CFrame:PointToObjectSpace(position)
	local data: BaseAnimalData = {
		AnimalName = removed.AnimalName,
		Scale = removed.Scale,
		Offset = { X = offset.X, Y = offset.Y, Z = offset.Z },
		OffsetIsLocal = true,
	}
	baseAnimals[animalId] = data

	TutorialService.CompleteSection(player,"PlacePet")
	AnimalsService.SpawnBaseAnimal(plotFolder, player, animalId, data)
end

-- Re-spawns every base animal saved in this player's profile - called once
-- their plot/base is (re)assigned (join, respawn, rejoin).
function AnimalsService.RestoreBaseAnimals(plotFolder: Instance, player: Player)
	local baseAnimals = DataManager.Get(player, "BaseAnimals")
	if not baseAnimals then
		return
	end

	for animalId, data in baseAnimals do
		AnimalsService.SpawnBaseAnimal(plotFolder, player, animalId, data)
	end
end

-- Rewrites the cached MoneyPerSecond attribute on every animal already standing
-- in this player's base, plus the one in their hand. Needed because the
-- attribute is baked at spawn/equip: buying Money2x changes what
-- CurrencyService.Tick pays immediately, and without this the client's popups
-- and both stats billboards would keep showing the old rate until those animals
-- were respawned. Registered on the pass grant in Start().
function AnimalsService.RefreshMoneyPerSecond(player: Player)
	-- Ahead of the plot lookup below: a player holding an animal is not
	-- necessarily a player with a base to refresh.
	local rig = GetRig(player)
	local heldTool = rig and EquipService.GetEquippedTool(rig)
	local heldAnimalName = heldTool and heldTool:GetAttribute("AnimalName")
	if heldAnimalName then
		heldTool:SetAttribute(
			"MoneyPerSecond",
			AnimalsService.GetAnimalMoneyPerSecond(player, heldAnimalName, heldTool:GetAttribute("Scale"))
		)
	end

	local plotFolder = FindOwnedPlotFolder(player)
	local baseAnimals = plotFolder and DataManager.Get(player, "BaseAnimals")
	if not (plotFolder and baseAnimals) then
		return
	end

	for animalId, data in baseAnimals do
		local model = FindBaseAnimalModel(plotFolder, animalId)
		if model then
			model:SetAttribute("MoneyPerSecond", AnimalsService.GetAnimalMoneyPerSecond(player, data.AnimalName, data.Scale))
		end
	end
end

-- UI-driven twin of ValidatePlaceAnimal: same InventoryAnimals -> BaseAnimals
-- transfer, but there's no clicked position to place at (the request comes
-- from the EquipAnimals UI, not an in-world click), so the spot is picked the
-- same way the wander FSM already does via PickWanderTarget - a uniform
-- random, ground-snapped point inside the base's own bounding box.
function AnimalsService.EquipAnimalFromInventory(player: Player, animalId: string)
	local plotFolder = FindOwnedPlotFolder(player)
	local base = plotFolder and GetBase(plotFolder)
	if not (plotFolder and base and base.PrimaryPart) then
		return
	end

	local baseAnimals = DataManager.Get(player, "BaseAnimals")
	if not baseAnimals then
		return
	end

	-- Send, not Throttled: this comes from a deliberate button press in the
	-- EquipAnimals UI, one per click, so there's nothing to de-spam.
	local capacity = GetBaseCapacity(player)
	if capacity and CountBaseAnimals(baseAnimals) >= capacity then
		Notify.Send(player, "error", BASE_FULL_MESSAGE)
		return -- base is full
	end

	local removed = InventoryService.RemoveAnimal(player, animalId)
	if not removed then
		return -- stale id / already placed elsewhere
	end

	-- nil excludeModel: SnapToGround's FilterDescendantsInstances = {nil} is
	-- effectively empty, i.e. "exclude nothing" - correct here since (unlike
	-- the wander loop) there's no NPC model yet to avoid self-hitting.
	local position = PickWanderTarget(base, nil :: any, base.PrimaryPart.Position)
	local offset = base.PrimaryPart.CFrame:PointToObjectSpace(position)
	local data: BaseAnimalData = {
		AnimalName = removed.AnimalName,
		Scale = removed.Scale,
		Offset = { X = offset.X, Y = offset.Y, Z = offset.Z },
		OffsetIsLocal = true,
	}
	baseAnimals[animalId] = data

	AnimalsService.SpawnBaseAnimal(plotFolder, player, animalId, data)
end

-- Mirror of EquipAnimalFromInventory: moves one animal back out of the base -
-- despawns its wandering NPC (via DespawnBaseAnimalModel) and re-grants it as
-- an inventory Tool with the same animalId (InventoryService.GrantAnimalWithId).
function AnimalsService.UnequipBaseAnimal(player: Player, animalId: string)
	local plotFolder = FindOwnedPlotFolder(player)
	if not plotFolder then
		return
	end

	local baseAnimals = DataManager.Get(player, "BaseAnimals")
	local data = baseAnimals and baseAnimals[animalId]
	if not data then
		return
	end

	baseAnimals[animalId] = nil
	-- After the entry is gone, so the dismount has nothing to respawn.
	MountService.DismountIfRiding(player, animalId)

	local model = FindBaseAnimalModel(plotFolder, animalId)
	if model then
		DespawnBaseAnimalModel(model)
	end

	InventoryService.GrantAnimalWithId(player, animalId, data.AnimalName, data.Scale)
end

-- MountService takes a placed pet out of the base while it's ridden and puts
-- it back on dismount. Its BaseAnimals entry is left alone both ways, so the
-- slot stays taken for the ride.
function AnimalsService.DespawnRiddenBaseAnimal(player: Player, animalId: string)
	local plotFolder = FindOwnedPlotFolder(player)
	local model = plotFolder and FindBaseAnimalModel(plotFolder, animalId)
	if model then
		DespawnBaseAnimalModel(model)
	end
end

function AnimalsService.RespawnRiddenBaseAnimal(player: Player, animalId: string)
	local plotFolder = FindOwnedPlotFolder(player)
	local baseAnimals = DataManager.Get(player, "BaseAnimals")
	local data = baseAnimals and baseAnimals[animalId]
	if not (plotFolder and data) or FindBaseAnimalModel(plotFolder, animalId) then
		return
	end
	AnimalsService.SpawnBaseAnimal(plotFolder, player, animalId, data)
end

-- "Unequip All" button: snapshots BaseAnimals' keys first since
-- UnequipBaseAnimal mutates that same table on every call.
function AnimalsService.UnequipAllBaseAnimals(player: Player)
	local baseAnimals = DataManager.Get(player, "BaseAnimals")
	if not baseAnimals then
		return
	end

	local ids = {}
	for animalId in baseAnimals do
		table.insert(ids, animalId)
	end

	for _, animalId in ids do
		AnimalsService.UnequipBaseAnimal(player, animalId)
	end
end

-- "Equip Best" button: ranks InventoryAnimals by AnimalsConfig's
-- MoneyPerSecond (highest first) and equips down the list until the base's
-- capacity for the player's current BaseLevel is reached.
function AnimalsService.EquipBestAnimals(player: Player)
	AnimalsService.UnequipAllBaseAnimals(player)
	local baseAnimals = DataManager.Get(player, "BaseAnimals")
	local inventoryAnimals = DataManager.Get(player, "InventoryAnimals")
	local capacity = GetBaseCapacity(player)
	if not (baseAnimals and inventoryAnimals and capacity) then
		return
	end

	local candidates = {}
	for animalId, data in inventoryAnimals do
		local petConfig = AnimalsConfig.Pets[data.AnimalName]
		table.insert(candidates, { Id = animalId, MoneyPerSecond = petConfig and petConfig.MoneyPerSecond or 0 })
	end
	if #candidates == 0 then
		Notify.Send(player, "error", "You don't have any pets to equip!")
		return
	end
	table.sort(candidates, function(a, b)
		return a.MoneyPerSecond > b.MoneyPerSecond
	end)

	for _, candidate in candidates do
		if CountBaseAnimals(baseAnimals) >= capacity then
			break
		end
		AnimalsService.EquipAnimalFromInventory(player, candidate.Id)
	end

	local equipped = CountBaseAnimals(baseAnimals)
	Notify.Send(player, "success", `Equipped your {equipped} best pet{equipped == 1 and "" or "s"}!`)
end

function AnimalsService.Start(Services)
	Net:Connect(RemoteConfig.Animals.PlaceAnimal.Name, AnimalsService.ValidatePlaceAnimal)

	Net:Connect(RemoteConfig.Animals.EquipAnimal.Name, function(player: Player, animalId)
		if typeof(animalId) ~= "string" then
			return
		end
		AnimalsService.EquipAnimalFromInventory(player, animalId)
	end)

	Net:Connect(RemoteConfig.Animals.UnequipAnimal.Name, function(player: Player, animalId)
		if typeof(animalId) ~= "string" then
			return
		end
		AnimalsService.UnequipBaseAnimal(player, animalId)
	end)

	Net:Connect(RemoteConfig.Animals.EquipBestAnimals.Name, AnimalsService.EquipBestAnimals)

	-- Toast here, not in UnequipAllBaseAnimals: EquipBestAnimals calls that
	-- too and reports its own result, so a toast inside it would fire twice.
	Net:Connect(RemoteConfig.Animals.UnequipAllAnimals.Name, function(player: Player)
		local baseAnimals = DataManager.Get(player, "BaseAnimals")
		local count = if baseAnimals then CountBaseAnimals(baseAnimals) else 0
		if count == 0 then
			Notify.Send(player, "error", "No pets in your base to unequip!")
			return
		end
		AnimalsService.UnequipAllBaseAnimals(player)
		Notify.Send(player, "success", `Unequipped {count} pet{count == 1 and "" or "s"}!`)
	end)

	MonetizationService.RegisterPassGrantedHandler("Boosts", BoostPassesConfig.Money2x.PassId, AnimalsService.RefreshMoneyPerSecond)
end

return AnimalsService
