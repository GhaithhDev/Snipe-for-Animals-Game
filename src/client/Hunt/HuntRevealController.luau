--!strict
--[[
	HuntRevealController

	Reveal (port of Throw Food's ThrowRevealController). On the hatch's flash
	the animal is standing where the egg was (HuntRevealAnimal), and the
	camera cuts close on the egg's spot, then pulls slowly out to frame it
	(HuntCamera.RevealPull), a drum roll building under it. Higher rarities
	take longer (HuntRevealHype).

	The card (HuntGui.Reveal) comes up on the cut with only the name on it,
	spelling itself out over the pull-out (HuntRevealName), and "Tap
	to skip" under it: a press jumps straight to the end. When the last letter
	lands the moment is sold all at once: the mutation in the name takes its
	colours, sparks, a rarity-coloured burst on the animal and a glow under it, a
	camera kick and shake, a vibration, the rarity's sting and hype - and the
	animal hops for joy. The rest of the card follows (HuntRevealDetails), and
	once Continue is up a press ends the hunt.

	Reads from StarterGui.HuntGui:
	  Reveal   Frame; see HuntRevealName and HuntRevealDetails
	  Flash    Frame; see HuntRevealHype
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local HuntConfig = require(ReplicatedStorage.Shared.Configs.HuntConfig)
local MutationsConfig = require(ReplicatedStorage.Shared.Configs.MutationsConfig)

--//Packages
local HapticUtils = require(ReplicatedStorage.Shared.Packages.HapticUtils)
local RarityGradient = require(ReplicatedStorage.Shared.Packages.RarityGradient)
local TweenUtils = require(ReplicatedStorage.Shared.Packages.TweenUtils)

--//Controllers
local CameraShakeController = require(script.Parent.Parent.Camera.CameraShakeController)

--//Modules
local HuntCamera = require(script.Parent.HuntCamera)
local HuntEggController = require(script.Parent.HuntEggController)
local HuntImpactController = require(script.Parent.HuntImpactController)
local HuntInput = require(script.Parent.HuntInput)
local HuntRevealAnimal = require(script.Parent.HuntRevealAnimal)
local HuntRevealDetails = require(script.Parent.HuntRevealDetails)
local HuntRevealHype = require(script.Parent.HuntRevealHype)
local HuntRevealName = require(script.Parent.HuntRevealName)
local HuntSounds = require(script.Parent.HuntSounds)
local HuntState = require(script.Parent.HuntState)

local HuntRevealController = {}

local revealFrame: GuiObject

-- The card on the cut: just the name, all dashes.
local function OpenCard(result: HuntConfig.Result)
	HuntRevealDetails.Hide()
	HuntRevealHype.Clear()
	HuntRevealName.Reset(MutationsConfig.DisplayName(result.AnimalName, result.Mutation))
	revealFrame.Visible = true
end

-- A drum roll looping under the zoom, climbing in pitch over `duration`.
-- Tracked, so a cleanup mid-zoom silences it.
local function StartDrumroll(duration: number): Sound?
	local sound = HuntSounds.PlayLoop(HuntConfig.REVEAL_DRUMROLL_SOUND)
	if sound then
		HuntState.Track(sound)
		local pitch = HuntConfig.REVEAL_DRUMROLL_PITCH
		local base = sound.PlaybackSpeed
		sound.PlaybackSpeed = base * pitch.Min
		TweenUtils.Play(sound, duration, Enum.EasingStyle.Quad, Enum.EasingDirection.In, { PlaybackSpeed = base * pitch.Max })
	end
	return sound
end

-- Waits for a press in the background that skips the zoom. Returns whether
-- it came; HuntInput.Stop ends the wait.
local function ListenForSkip(skipCamera: () -> ()): () -> boolean
	local skipped = false
	task.spawn(function()
		if HuntInput.WaitForPress() then
			skipped = true
			skipCamera()
			HuntSounds.Play(HuntConfig.REVEAL_SKIP_SOUND)
		end
	end)
	return function()
		return skipped
	end
end

-- The camera, drum roll and name, from the cut until the last letter (or a
-- skip). Returns false if the reveal ended first.
local function PlayZoom(result: HuntConfig.Result, hatched: HuntEggController.Hatched, facing: Vector3, animal: Model?, zoomTime: number): boolean
	if animal then
		local skipCamera = HuntCamera.RevealPull(hatched.Center, hatched.Size, animal, facing, zoomTime)
		OpenCard(result)
		HuntRevealHype.Rays(animal)
		local drumroll = StartDrumroll(zoomTime)
		HuntRevealDetails.ShowSkip()
		local spelled = HuntRevealName.Spell(MutationsConfig.DisplayName(result.AnimalName, result.Mutation), zoomTime, ListenForSkip(skipCamera))
		HuntInput.Stop()
		if drumroll then
			HuntSounds.FadeOut(drumroll, HuntConfig.REVEAL_DRUMROLL_FADE)
		end
		HuntRevealDetails.HideSkip()
		return spelled
	end
	-- No model to pull out to: the name spells over the egg's spot.
	OpenCard(result)
	return HuntRevealName.Spell(MutationsConfig.DisplayName(result.AnimalName, result.Mutation), zoomTime, function()
		return false
	end)
end

-- The last letter landing.
local function Celebrate(rarity: string?, animal: Model?, mutation: string?)
	local color = RarityGradient.Color(rarity)
	HuntRevealName.Complete(rarity, mutation)
	HuntRevealHype.Play(rarity, color, animal)
	if animal then
		HuntRevealAnimal.Burst(animal, color)
		HuntRevealAnimal.Glow(animal, color)
		task.spawn(HuntRevealAnimal.Hop, animal)
	end
	HuntCamera.Punch(HuntConfig.REVEAL_FOV_PUNCH)
	CameraShakeController.Shake(HuntConfig.REVEAL_SHAKE)
	HapticUtils.Play(HuntConfig.REVEAL_HAPTIC)
end

function HuntRevealController.Bind(gui: ScreenGui)
	revealFrame = gui:WaitForChild("Reveal") :: GuiObject
	HuntRevealName.Bind(revealFrame)
	HuntRevealDetails.Bind(revealFrame)
	HuntRevealHype.Bind(gui, revealFrame)
	revealFrame.Visible = false
end

-- Plays the reveal for `result` where the egg hatched (`hatched`, on
-- `landing`'s ground, seen from its facing) and waits for the press. Returns
-- whether it was pressed - false if the sequence ended first.
function HuntRevealController.Play(result: HuntConfig.Result, landing: HuntImpactController.Landing, hatched: HuntEggController.Hatched): boolean
	if not HuntState.Is("Playing") then
		return false
	end
	HuntState.Phase = "Reveal"
	local rarity = AnimalsConfig.GetRarity(result.AnimalName)
	local animal = HuntRevealAnimal.Spawn(result, landing.Ground, landing.Facing)
	if not PlayZoom(result, hatched, landing.Facing, animal, HuntRevealHype.ZoomTime(rarity)) then
		return false
	end
	Celebrate(rarity, animal, result.Mutation)
	if not HuntRevealDetails.Show(result) then
		return false
	end
	return HuntInput.WaitForPress()
end

function HuntRevealController.Hide()
	HuntRevealDetails.Hide()
	HuntRevealHype.Clear()
	if revealFrame then
		revealFrame.Visible = false
	end
end

return HuntRevealController
