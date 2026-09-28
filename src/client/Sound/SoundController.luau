--[[
	SoundController

	Single entry point for every non-positional local sound (UI/feedback cues).
	Each call clones sourceSound into SoundService so overlapping triggers layer
	instead of retriggering one shared instance, and the clone's Volume is scaled
	by the multiplier that the Settings SFX slider drives through SetVolume.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local Net = require(ReplicatedStorage.Shared.Packages.Net)

local SoundController = {}

local volumeMultiplier = 1

function SoundController.SetVolume(multiplier: number)
	volumeMultiplier = math.clamp(multiplier, 0, 2)
end

function SoundController.GetVolume(): number
	return volumeMultiplier
end

-- Returns the playing clone (nil when there was nothing to play) for callers
-- that want to watch or stop it.
function SoundController.PlayLocalSound(sourceSound: Sound?): Sound?
	if not sourceSound then
		return nil
	end

	local sound = sourceSound:Clone()
	sound.Volume = sound.Volume * volumeMultiplier
	sound.Parent = SoundService
	sound:Play()

	sound.Ended:Once(function()
		sound:Destroy()
	end)
	return sound
end

-- Lets the server cue a UI/feedback sound for one player by SFX name (e.g.
-- EggGuardsService's alert when a guard wakes up on them).
function SoundController.Start()
	Net:Connect(RemoteConfig.Sounds.PlayLocalSound.Name, function(sfxName: string)
		SoundController.PlayLocalSound(SoundService.SFX:FindFirstChild(sfxName))
	end)
end

return SoundController
