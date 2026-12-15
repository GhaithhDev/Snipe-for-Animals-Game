--!strict
--[[
	HeldGunController

	The local player's gun pose (the hold half of Kill Zombies'
	WeaponController). GunService welds the gun into the right hand; while it
	shows, this keeps its animation set's hold pose playing (GunsConfig
	AnimationSets, looped at Action priority, so the shoot animation at
	Action4 plays over it). When an animal Tool comes out GunService hides the
	gun and the hold stops, so the animal is held up instead of pointing at
	the ground. Animations replicate, so everyone sees the pose.

	Roblox can drop a looped track started the moment a respawned character
	appears without Stopped firing, so a dropped hold is restarted every
	frame while the gun shows.

	Fire plays one shot's look - the shoot animation and the muzzle flash -
	for whatever fires the gun (the hunt's shot, training at the dummy).

	Reads from the character: the held gun model (GunsConfig.HELD_MODEL_NAME,
	its GUN_ATTRIBUTE and HIDDEN_ATTRIBUTE attributes, its MUZZLE_NAME
	attachment). Reads Shared.Assets.VFX.<GunsConfig.MUZZLE_VFX>.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

--//Configs
local GunsConfig = require(ReplicatedStorage.Shared.Configs.GunsConfig)

--//Packages
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)
local VFXUtils = require(ReplicatedStorage.Shared.Packages.VFXUtils)

--//Controllers
local AnimationController = require(script.Parent.Parent.Animation.AnimationController)

local localPlayer = Players.LocalPlayer

local HeldGunController = {}

local character: Model? = nil
local holdTrack: AnimationTrack? = nil
local holdName: string? = nil

-- The gun model in `model`'s hand, nil if there's none.
local function FindGun(model: Model): Model?
	local gun = model:FindFirstChild(GunsConfig.HELD_MODEL_NAME)
	return if gun and gun:IsA("Model") and gun:GetAttribute(GunsConfig.GUN_ATTRIBUTE) then gun else nil
end

-- The animation set of the gun in `model`'s hand (the starter's without one).
local function AnimationSet(gun: Model?): { Hold: string, Shoot: string }
	local _, config = GunsConfig.Resolve(gun and gun:GetAttribute(GunsConfig.GUN_ATTRIBUTE))
	return GunsConfig.AnimationSets[config.Animations]
end

-- The hold animation the gun in hand wants, nil while no gun shows.
local function WantedHold(): string?
	local gun = character and FindGun(character)
	if not gun or gun:GetAttribute(GunsConfig.HIDDEN_ATTRIBUTE) == true then
		return nil
	end
	return AnimationSet(gun).Hold
end

local function StopHold()
	if holdTrack then
		holdTrack:Stop()
	end
	holdTrack, holdName = nil, nil
end

-- Plays the hold the gun wants, or stops it. AnimationController.Play can
-- wait for the Animator, so a result that's gone stale meanwhile is dropped.
local function Refresh()
	local wanted = WantedHold()
	if wanted == holdName then
		return
	end
	StopHold()
	if not wanted then
		return
	end
	holdName = wanted
	local forCharacter = character
	local track = AnimationController.Play(character, wanted, true, Enum.AnimationPriority.Action)
	if character ~= forCharacter or holdName ~= wanted then
		if track and track ~= holdTrack then
			track:Stop()
		end
		return
	end
	holdTrack = track
end

-- Restarts a hold Roblox dropped. Only replays a loaded track, so it never
-- yields.
local function KeepHold()
	if holdTrack and not holdTrack.IsPlaying and WantedHold() == holdName then
		holdTrack:Play()
	end
end

local function WatchGun(gun: Model, trove: any)
	trove:Connect(gun:GetAttributeChangedSignal(GunsConfig.HIDDEN_ATTRIBUTE), Refresh)
	trove:Connect(gun:GetAttributeChangedSignal(GunsConfig.GUN_ATTRIBUTE), Refresh)
end

local function OnCharacter(newCharacter: Model, trove: any)
	character = newCharacter
	StopHold()
	local gunTrove = trove:Extend()
	local function onChildAdded(child: Instance)
		if child:IsA("Model") and child.Name == GunsConfig.HELD_MODEL_NAME then
			gunTrove:Clean()
			WatchGun(child, gunTrove)
			task.spawn(Refresh)
		end
	end
	trove:Connect(newCharacter.ChildAdded, onChildAdded)
	trove:Connect(newCharacter.ChildRemoved, function(child: Instance)
		if child.Name == GunsConfig.HELD_MODEL_NAME then
			gunTrove:Clean()
			StopHold()
		end
	end)
	for _, child in newCharacter:GetChildren() do
		onChildAdded(child)
	end
end

-- The Muzzle attachment of the gun in `model`'s hand, nil without one.
function HeldGunController.GetMuzzle(model: Model): Attachment?
	local gun = FindGun(model)
	local muzzle = gun and gun:FindFirstChild(GunsConfig.MUZZLE_NAME, true)
	return if muzzle and muzzle:IsA("Attachment") then muzzle else nil
end

-- One shot from the gun in `model`'s hand: its shoot animation (over the
-- hold) and a muzzle flash. Returns the muzzle, nil without one.
function HeldGunController.Fire(model: Model): Attachment?
	AnimationController.Play(model, AnimationSet(FindGun(model)).Shoot, false, Enum.AnimationPriority.Action4)
	local muzzle = HeldGunController.GetMuzzle(model)
	local vfx = ReplicatedStorage.Shared.Assets:FindFirstChild("VFX")
	local template = vfx and vfx:FindFirstChild(GunsConfig.MUZZLE_VFX)
	if muzzle and template and template:IsA("Attachment") then
		VFXUtils.Burst(template, muzzle.WorldCFrame)
	end
	return muzzle
end

function HeldGunController.Start()
	local characterTrove = Trove.new()
	localPlayer.CharacterAdded:Connect(function(newCharacter)
		characterTrove:Clean()
		OnCharacter(newCharacter, characterTrove)
	end)
	localPlayer.CharacterRemoving:Connect(function()
		characterTrove:Clean()
		StopHold()
		character = nil
	end)
	if localPlayer.Character then
		task.spawn(OnCharacter, localPlayer.Character, characterTrove)
	end
	RunService.Heartbeat:Connect(KeepHold)
end

return HeldGunController
