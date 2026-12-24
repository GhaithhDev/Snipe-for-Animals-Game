--!strict
--[[
	IdlePause

	Holds an avatar's own idle animation still while code poses the body (the
	hunt's stance, the training pose). The track keeps playing at next to no
	weight rather than stopping, so the Animate script picks it up again
	without waiting for the player to move.
]]

-- Almost nothing: at 0 the Animate script would treat the track as finished.
local PAUSED_WEIGHT = 0.0001
-- Seconds the idle fades out over, and back in.
local FADE_OUT_TIME = 0.1
local FADE_IN_TIME = 0.15

local IdlePause = {}

local function IsBodyIdle(track: AnimationTrack, character: Model): boolean
	local animation = track.Animation
	local folder = animation and animation.Parent
	if folder and folder.Name:lower() == "idle" and folder.Parent == character:FindFirstChild("Animate") then
		return true
	end
	return track.Priority == Enum.AnimationPriority.Core and track.Name:lower() == "idle"
end

-- Pauses `character`'s idle, now and whenever it starts again, until the
-- returned function is called.
function IdlePause.Pause(character: Model): () -> ()
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		return function() end
	end
	local paused: { [AnimationTrack]: { Speed: number, Weight: number } } = {}
	local function mute(track: AnimationTrack)
		if not IsBodyIdle(track, character) then
			return
		end
		if not paused[track] then
			paused[track] = { Speed = track.Speed, Weight = track.WeightTarget }
		end
		track:AdjustSpeed(0)
		track:AdjustWeight(PAUSED_WEIGHT, FADE_OUT_TIME)
	end
	local connection = animator.AnimationPlayed:Connect(mute)
	for _, track in animator:GetPlayingAnimationTracks() do
		mute(track)
	end
	return function()
		connection:Disconnect()
		for track, state in paused do
			if track.IsPlaying then
				track:AdjustSpeed(state.Speed)
				track:AdjustWeight(state.Weight, FADE_IN_TIME)
			end
		end
		table.clear(paused)
	end
end

return IdlePause
