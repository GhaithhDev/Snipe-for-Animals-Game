--!strict
--[[
	HuntSounds

	Plays a hunt's sounds - SoundService.SFX entries named in HuntConfig -
	through SoundController, so the Settings SFX volume applies.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

--//Packages
local TweenUtils = require(ReplicatedStorage.Shared.Packages.TweenUtils)

--//Controllers
local SoundController = require(script.Parent.Parent.Sound.SoundController)

local HuntSounds = {}

-- `pitch` multiplies the sound's own PlaybackSpeed and `volume` its Volume;
-- `group` is a SoundController group to play it into. Returns the playing
-- copy, or nil if SFX has no such sound.
function HuntSounds.Play(name: string, pitch: number?, volume: number?, group: string?): Sound?
	local sfx = SoundService:FindFirstChild("SFX")
	local sound = SoundController.PlayLocalSound(sfx and sfx:FindFirstChild(name) :: Sound?, group)
	if sound then
		sound.PlaybackSpeed *= pitch or 1
		sound.Volume *= volume or 1
	end
	return sound
end

-- `range`'s value `alpha` (0 to 1) of the way from Min to Max - a pitch that
-- climbs through a sequence.
function HuntSounds.PitchAt(range: NumberRange, alpha: number): number
	return range.Min + (range.Max - range.Min) * math.clamp(alpha, 0, 1)
end

-- A looping copy. A loop never ends by itself, so the caller stops it
-- (FadeOut).
function HuntSounds.PlayLoop(name: string): Sound?
	local sound = HuntSounds.Play(name)
	if sound then
		sound.Looped = true
	end
	return sound
end

-- Fades `sound` out over `duration`, then destroys it.
function HuntSounds.FadeOut(sound: Sound, duration: number)
	local fade = TweenUtils.Play(sound, duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, { Volume = 0 })
	fade.Completed:Once(function()
		sound:Destroy()
	end)
end

return HuntSounds
