--[[
	HuntFlightWind

	The wind loop while the bullet flies: faded in at launch and out at
	touchdown, its volume and pitch following how fast the bullet is going.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local HuntConfig = require(ReplicatedStorage.Shared.Configs.HuntConfig)

--//Modules
local HuntSounds = require(script.Parent.HuntSounds)
local HuntState = require(script.Parent.HuntState)

local HuntFlightWind = {}

local wind: Sound? = nil
local baseVolume = 0
local basePitch = 1
local startedAt = 0

function HuntFlightWind.Begin()
	wind = HuntSounds.PlayLoop(HuntConfig.FLIGHT_WIND_SOUND)
	if not wind then
		return
	end
	HuntState.Track(wind)
	baseVolume = wind.Volume * HuntConfig.FLIGHT_WIND_VOLUME
	basePitch = wind.PlaybackSpeed
	wind.Volume = 0
	startedAt = os.clock()
end

-- `speed` is the bullet's speed as a fraction of its fastest, 0 to 1.
function HuntFlightWind.Update(speed: number)
	if not wind then
		return
	end
	local fadeIn = math.min((os.clock() - startedAt) / HuntConfig.FLIGHT_WIND_FADE, 1)
	local quiet = HuntConfig.FLIGHT_WIND_QUIET
	local pitch = HuntConfig.FLIGHT_WIND_PITCH
	wind.Volume = baseVolume * fadeIn * (quiet + (1 - quiet) * speed)
	wind.PlaybackSpeed = basePitch * (pitch.Min + (pitch.Max - pitch.Min) * speed)
end

function HuntFlightWind.Stop()
	if wind then
		HuntSounds.FadeOut(wind, HuntConfig.FLIGHT_WIND_FADE)
		wind = nil
	end
end

return HuntFlightWind
