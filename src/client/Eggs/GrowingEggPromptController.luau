--[[
	GrowingEggPromptController

	Owns the world ProximityPrompt on every growing egg in the local player's
	own base (plot Owner attribute == LocalPlayer.UserId). Each egg carries
	exactly one prompt at a time, picked from its replicated state:

		still growing            -> "Instant Grow" -> RequestSkipEggGrowth
		Ready (fully grown)      -> "Hatch"        -> HatchEgg
		IsHatching               -> none

	Both prompts are pure clients of remotes the GrowingEggs UI already fires
	(the per-card SkipTime and Hatch buttons in GrowingEggsController.luau) -
	the server only replicates state via the Ready/IsHatching attributes (see
	GrowingEggsService.UpdateGrowingEgg/SkipEggGrowthNow/TryStartHatch) and
	remains the sole authority over whether anything actually happens
	(ownership + readiness guards; the instant grow is a Robux product prompt).
	The prompt itself is created, swapped, and torn down entirely here.

	The prompt hangs off an Attachment at the egg's bounding-box centre and its
	activation radius grows with the egg, because EggScale spans a wide range
	and most egg templates root on an off-centre shell fragment - a fixed radius
	measured from PrimaryPart leaves a large egg reachable from one side only.
	Model:ScaleTo (which GrowingEggScale.Apply runs on every growth step and
	ready pulse) scales the Attachment's position along with the parts, so the
	attachment stays centred for free - but it also scales the prompt's
	MaxActivationDistance, which would inflate the fixed clearance term, so that
	one is refit from the bounding box every time it moves (see
	FitMaxActivationDistance).
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")

--//Configs
local GrowingEggsConfig = require(ReplicatedStorage.Shared.Configs.GrowingEggsConfig)
local PlotConfig = require(ReplicatedStorage.Shared.Configs.PlotConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local ProximityPromptsUtils = require(ReplicatedStorage.Shared.Packages.ProximityPromptsUtils)

local GrowingEggPromptController = {}

type PromptKind = "Hatch" | "InstantGrow"

type PromptSpec = {
	name: string,
	actionText: string,
	holdDuration: number,
	maxDistance: number,
	remoteName: string,
}

local PROMPT_SPECS: { [PromptKind]: PromptSpec } = {
	Hatch = {
		name = "HatchPrompt",
		actionText = GrowingEggsConfig.HATCH_PROMPT_ACTION_TEXT,
		holdDuration = GrowingEggsConfig.HATCH_PROMPT_HOLD_DURATION,
		maxDistance = GrowingEggsConfig.HATCH_PROMPT_MAX_DISTANCE,
		remoteName = RemoteConfig.Eggs.HatchEgg.Name,
	},
	InstantGrow = {
		name = "InstantGrowPrompt",
		actionText = GrowingEggsConfig.INSTANT_GROW_PROMPT_ACTION_TEXT,
		holdDuration = GrowingEggsConfig.INSTANT_GROW_PROMPT_HOLD_DURATION,
		maxDistance = GrowingEggsConfig.INSTANT_GROW_PROMPT_MAX_DISTANCE,
		remoteName = RemoteConfig.Eggs.RequestSkipEggGrowth.Name,
	},
}

local trackedPrompts: { [Model]: { prompt: ProximityPrompt, kind: PromptKind } } = {}

-- Separate from trackedPrompts (which only holds eggs that currently show one)
-- so a model streaming back in isn't wired up a second time - with
-- workspace.StreamingEnabled on, DescendantAdded fires again for the same egg
-- every time the player returns to its base.
local trackedEggs: { [Model]: boolean } = {}

-- How long to wait before re-checking a prompt the player just triggered. Long
-- enough for the server's IsHatching to come back on a successful hatch, short
-- enough that a refused hatch - or a cancelled Robux purchase, which likewise
-- changes no attribute - is usable again almost immediately. A completed
-- purchase flips Ready, and the attribute listener swaps the prompt on its own.
local RETRIGGER_RECHECK_DELAY = 1

local UpdatePrompt

local function DestroyPrompt(eggModel: Model)
	local tracked = trackedPrompts[eggModel]
	if tracked then
		-- Read before the Destroy nils it out: the Attachment CreatePrompt hung
		-- the prompt on is ours too, and goes with it.
		local attachment = tracked.prompt.Parent
		tracked.prompt:Destroy()
		if attachment and attachment:IsA("Attachment") then
			attachment:Destroy()
		end
		trackedPrompts[eggModel] = nil
	end
end

-- The config value is the clearance past the egg's edge, so a big egg stays
-- reachable from every side rather than only from whichever side its root part
-- happens to face. Re-run whenever the property moves under us: Model:ScaleTo
-- multiplies MaxActivationDistance by the same factor as the parts, which
-- would turn the clearance into "clearance x growth so far" on a prompt born
-- at BABY_SCALE_FRACTION. The tolerance stops the refit re-firing itself.
local function FitMaxActivationDistance(prompt: ProximityPrompt, eggModel: Model, spec: PromptSpec)
	local _, size = eggModel:GetBoundingBox()
	local desired = spec.maxDistance + math.max(size.X, size.Z) / 2
	if math.abs(prompt.MaxActivationDistance - desired) > 0.01 then
		prompt.MaxActivationDistance = desired
	end
end

local function CreatePrompt(eggModel: Model, eggId: string, kind: PromptKind)
	if trackedPrompts[eggModel] then
		return
	end

	local primaryPart = eggModel.PrimaryPart
	if not primaryPart then
		-- Streaming delivers a model's parts progressively, so PrimaryPart is
		-- routinely nil for a frame or two after the model shows up. Ready is
		-- usually already true by then (a restored, fully-grown egg), and it
		-- never changes again - so without this the prompt would never appear.
		eggModel:GetPropertyChangedSignal("PrimaryPart"):Once(function()
			UpdatePrompt(eggModel)
		end)
		return
	end

	local spec = PROMPT_SPECS[kind]

	-- Hung off the bounding-box centre rather than PrimaryPart itself: most egg
	-- templates root on an arbitrary shell fragment sitting well off centre, and
	-- EggScale multiplies that offset along with the whole model.
	local boundingCFrame = eggModel:GetBoundingBox()
	local attachment = Instance.new("Attachment")
	attachment.Name = "GrowingEggPromptAttachment"
	attachment.Position = primaryPart.CFrame:PointToObjectSpace(boundingCFrame.Position)
	attachment.Parent = primaryPart

	local prompt = ProximityPromptsUtils.Create()
	prompt.Name = spec.name
	prompt.ActionText = spec.actionText
	prompt.ObjectText = eggModel.Name
	prompt.HoldDuration = spec.holdDuration
	prompt.RequiresLineOfSight = false
	FitMaxActivationDistance(prompt, eggModel, spec)
	prompt.Parent = attachment

	prompt:GetPropertyChangedSignal("MaxActivationDistance"):Connect(function()
		-- Deferred so the whole model has finished scaling before the bounding
		-- box is re-read, whatever the place's SignalBehavior.
		task.defer(function()
			if prompt.Parent then
				FitMaxActivationDistance(prompt, eggModel, spec)
			end
		end)
	end)

	prompt.Triggered:Connect(function()
		Net:RemoteEvent(spec.remoteName):FireServer(eggId)
		-- Disabled rather than destroyed: it still can't be triggered twice,
		-- but the server is free to refuse (ownership and readiness guards),
		-- and a refusal changes no attribute - so the re-check below is the
		-- only thing that can bring the prompt back.
		prompt.Enabled = false
		task.delay(RETRIGGER_RECHECK_DELAY, function()
			if prompt.Parent then
				prompt.Enabled = true
				UpdatePrompt(eggModel)
			end
		end)
	end)

	trackedPrompts[eggModel] = { prompt = prompt, kind = kind }
end

function UpdatePrompt(eggModel: Model)
	local eggId = eggModel:GetAttribute("EggId")
	local isReady = eggModel:GetAttribute("Ready") == true
	local isHatching = eggModel:GetAttribute("IsHatching") == true

	local desired: PromptKind? = nil
	if typeof(eggId) == "string" and not isHatching then
		desired = if isReady then "Hatch" else "InstantGrow"
	end

	local tracked = trackedPrompts[eggModel]
	if tracked and tracked.kind == desired then
		return -- already showing the right one; leaves its Enabled state alone
	end
	if tracked then
		DestroyPrompt(eggModel)
	end
	if desired then
		CreatePrompt(eggModel, eggId, desired)
	end
end

local function TrackEgg(eggModel: Model)
	if trackedEggs[eggModel] then
		return
	end
	trackedEggs[eggModel] = true

	eggModel:GetAttributeChangedSignal("Ready"):Connect(function()
		UpdatePrompt(eggModel)
	end)
	eggModel:GetAttributeChangedSignal("IsHatching"):Connect(function()
		UpdatePrompt(eggModel)
	end)
	eggModel.Destroying:Connect(function()
		trackedPrompts[eggModel] = nil
		trackedEggs[eggModel] = nil
	end)

	UpdatePrompt(eggModel)
end

-- Gated on the containing folder rather than on the EggId attribute: the
-- attribute is the thing that identifies the egg to the server, but reading it
-- here would mean rejecting - permanently, there's no retry - any model whose
-- attributes haven't landed yet. UpdatePrompt reads EggId at the point it's
-- actually needed instead.

local function IsOwner(base: Instance)
	local localPlayer = Players.LocalPlayer
	if not localPlayer then return end
	return base:GetAttribute(PlotConfig.OWNER_ATTRIBUTE) == localPlayer.UserId
end

local function OnDescendantAdded(descendant: Instance)
	if not descendant:IsA("Model") then
		return
	end
	if not descendant.Parent or descendant.Parent.Name ~= "GrowingEggs" then
		return
	end
	if not descendant.Parent.Parent or not IsOwner(descendant.Parent.Parent) then
		return
	end
	TrackEgg(descendant)
end

function GrowingEggPromptController.Start()
	local plotsFolder = Workspace:WaitForChild("Functional"):WaitForChild("Spawns"):WaitForChild("Plots")

	for _, descendant in plotsFolder:GetDescendants() do
		OnDescendantAdded(descendant)
	end
	plotsFolder.DescendantAdded:Connect(OnDescendantAdded)
end

return GrowingEggPromptController
