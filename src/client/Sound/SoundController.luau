--[[
	SoundController

	Single entry point for every non-positional local sound (UI/feedback cues).
	Each call clones sourceSound into SoundService so overlapping triggers layer
	instead of retriggering one shared instance, and the clone's Volume is scaled
	by the multiplier that the Settings SFX slider drives through SetVolume.

	A sound can be played into a group - a Studio-built SoundGroup under
	SoundService.Groups, by name - so a whole kind of sound can be silenced
	at once (SetGroupMuted, by key: the minigames mute "Training" while
	they're open). Muting drops the group's volume to 0, so sounds already
	playing go quiet too, and the last key lifting restores it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local SoundUtils = require(ReplicatedStorage.Shared.Packages.SoundUtils)

local SoundController = {}

local volumeMultiplier = 1
-- Per group: the keys holding it muted, and its authored volume to restore.
local groupMutes: { [string]: { Keys: { [string]: true }, Volume: number } } = {}

-- Found groups, cached; a missing one warns once, not on every play.
local foundGroups: { [string]: SoundGroup } = {}
local warnedGroups: { [string]: true } = {}

local function findGroup(name: string): SoundGroup?
	local cached = foundGroups[name]
	if cached and cached.Parent then
		return cached
	end
	local groups = SoundService:FindFirstChild("Groups")
	local group = groups and groups:FindFirstChild(name)
	if group and group:IsA("SoundGroup") then
		foundGroups[name] = group
		return group
	end
	if not warnedGroups[name] then
		warnedGroups[name] = true
		warn(`[SoundController] no SoundService.Groups.{name} SoundGroup`)
	end
	return nil
end

-- Mutes the group while any key holds it.
function SoundController.SetGroupMuted(name: string, key: string, muted: boolean)
	local group = findGroup(name)
	if not group then
		return
	end
	local state = groupMutes[name]
	if not state then
		state = { Keys = {}, Volume = group.Volume }
		groupMutes[name] = state
	end
	state.Keys[key] = if muted then true else nil
	group.Volume = if next(state.Keys) then 0 else state.Volume
end

function SoundController.SetVolume(multiplier: number)
	volumeMultiplier = math.clamp(multiplier, 0, 2)
end

function SoundController.GetVolume(): number
	return volumeMultiplier
end

-- A sound under SoundService.SFX by name or "Folder/Name" path, or a table
-- that also starts it StartAt seconds in, and stops it after Duration
-- seconds, fading out over FadeOut (for a long or looped sound used for a
-- moment: a few seconds of a three-minute sea track).
export type SoundSpec = string | { Path: string, StartAt: number?, Duration: number?, FadeOut: number? }

local warnedMissing: { [string]: true } = {}

local function findSound(path: string): Sound?
	local found: Instance? = SoundService:FindFirstChild("SFX")
	for _, part in string.split(path, "/") do
		found = found and found:FindFirstChild(part)
	end
	if found and found:IsA("Sound") then
		return found
	end
	if not warnedMissing[path] then
		warnedMissing[path] = true
		warn(`SoundController: no sound "{path}" under SoundService.SFX`)
	end
	return nil
end

-- Plays a Sound, or a SoundSpec looked up under SoundService.SFX, into the
-- named `group` if given. Returns the
-- playing clone (nil when there was nothing to play) for callers that want to
-- watch or stop it.
function SoundController.PlayLocalSound(source: Sound | SoundSpec | nil, group: string?): Sound?
	local sourceSound: Sound?, startAt: number?, duration: number?, fadeOut: number? = nil, nil, nil, nil
	if type(source) == "string" then
		sourceSound = findSound(source)
	elseif type(source) == "table" then
		sourceSound, startAt = findSound(source.Path), source.StartAt
		duration, fadeOut = source.Duration, source.FadeOut
	else
		sourceSound = source
	end
	if not sourceSound then
		return nil
	end

	local sound = sourceSound:Clone()
	sound.Volume = sound.Volume * volumeMultiplier
	local soundGroup = if group then findGroup(group) else nil
	if soundGroup then
		sound.SoundGroup = soundGroup
	end
	sound.Parent = SoundService
	sound:Play()
	if startAt then
		sound.TimePosition = startAt
	end

	sound.Ended:Once(function()
		sound:Destroy()
	end)
	if duration then
		task.delay(duration, SoundUtils.FadeOut, sound, fadeOut or 0)
	end
	return sound
end

-- Lets the server cue a UI/feedback sound for one player by SFX name or path.
function SoundController.Start()
	Net:Connect(RemoteConfig.Sounds.PlayLocalSound.Name, function(sfxName: string)
		SoundController.PlayLocalSound(sfxName)
	end)
end

return SoundController
