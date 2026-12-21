--!strict
--[[
	RangeCollect

	The "+X [range]" collect effect: a Shared.Packages.CollectEffect aimed at
	HUD.Stats.Range. When PlayerData.Range goes up while the player is being
	abducted by a UFO (UFOEventController.IsAbducting) or doing training on the bar
	(PlayerData.OnTraining), the gain bursts out of its source - the character for
	the UFO, the top of the training dummy model for the training dummy - and flies into the
	counter. The gain is split evenly across the source's frames and each frame
	shows its share. Any other Range gain plays nothing.

	The counter ticks up per landing: RangeDisplayController shows Range minus
	InFlightValue(), and listens to Changed, which fires only after the in-flight
	value is updated - so the display never sees the raw jump.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

--//Configs
local RangeCollectConfig = require(ReplicatedStorage.Shared.Configs.UIEffects.RangeCollect)
local TrainingConfig = require(ReplicatedStorage.Shared.Configs.TrainingConfig)

--//Packages
local CollectEffect = require(ReplicatedStorage.Shared.Packages.CollectEffect)
local ModelUtils = require(ReplicatedStorage.Shared.Packages.ModelUtils)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

--//Controllers
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local TrainingController = require(script.Parent.Parent.Plot.TrainingController)
local UFOEventController = require(script.Parent.Parent.Events.UFOEventController)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local GUI_NAME = "RangeCollect"
local GUI_DISPLAY_ORDER = 150 -- above Main (0), below confetti (199)

local RangeCollect = {}

-- Created at load, not in Start, so RangeDisplayController can connect to it whatever
-- order the bootstrap's task.spawn'd Starts happen to run in.
local changed = Instance.new("BindableEvent")
changed.Name = "RangeCollectChanged"
RangeCollect.Changed = changed.Event

--//Cache
local effect: any = nil
local hidden = false -- SetHidden: gains made meanwhile land in the counter without a burst
local localPlayer = Players.LocalPlayer

local function SfxSound(name: string?): Sound?
	if typeof(name) ~= "string" or name == "" then
		return nil
	end
	local sfx = SoundService:FindFirstChild("SFX")
	local sound = sfx and sfx:FindFirstChild(name)
	return if sound and sound:IsA("Sound") then sound else nil
end

-- Where a Range gain came from and where its frames should burst out of, or nil
-- for a gain this effect doesn't cover. The UFO wins: the training dummy can't be
-- running while the character is lifted into a ship.
local function SourceOf(onTraining: BoolValue): ({ Frames: number, BurstSound: boolean? }?, Vector3?)
	if UFOEventController.IsAbducting() then
		local character = localPlayer.Character
		return RangeCollectConfig.UFO, if character then ModelUtils.GetModelTop(character) else nil
	end
	if onTraining.Value then
		local training = TrainingController.GetTrainingModel()
		return RangeCollectConfig.Training, if training then ModelUtils.GetModelTop(training) else nil
	end
	return nil, nil
end

-- The Range still flying toward the counter.
function RangeCollect.InFlightValue(): number
	return if effect then effect:InFlightValue() else 0
end

-- Stops new bursts while any key holds them hidden (a minigame is up);
-- frames already flying just finish.
local hideKeys: { [string]: true } = {}
function RangeCollect.SetHidden(key: string, value: boolean)
	hideKeys[key] = if value then true else nil
	hidden = next(hideKeys) ~= nil
end

function RangeCollect.Start()
	local rangeFrame = UIRef.Await({ "HUD", "Stats", "Range" }) :: ImageLabel
	local rangeAmount = rangeFrame:WaitForChild("Amount") :: TextLabel

	local config = table.clone(RangeCollectConfig.Effect) :: any
	config.Name = GUI_NAME
	config.DisplayOrder = GUI_DISPLAY_ORDER
	config.LandSoundMinInterval = RangeCollectConfig.Sounds.LandMinInterval

	-- Stats.Range is the range icon itself, so it's both where the frames fly and
	-- the image they copy. Only the amount shakes, so nothing fights the Stats
	-- column's layout or HUDSlideController's slide.
	effect = CollectEffect.new({
		Target = rangeFrame,
		Icon = rangeFrame,
		AmountLabel = rangeAmount,
		ShakeTargets = { rangeAmount },
		Config = config,
		BurstSound = SfxSound(RangeCollectConfig.Sounds.Burst),
		LandSound = SfxSound(RangeCollectConfig.Sounds.Land),
		-- through SoundController so the Settings SFX slider still scales them
		PlaySound = function(sound: Sound)
			-- Into the training group, which the minigames mute.
			SoundController.PlayLocalSound(sound, TrainingConfig.SOUND_GROUP)
		end,
	})
	effect.Changed:Connect(function()
		changed:Fire()
	end)

	local rangeValue = PlayerDataClient.Await("Range") :: NumberValue
	local onTraining = PlayerDataClient.Await(TrainingConfig.X2Boost.ON_TRAINING_VALUE) :: BoolValue

	-- Seeded before connecting so the initial data sync's value doesn't read as a gain.
	local lastRange = rangeValue.Value
	rangeValue:GetPropertyChangedSignal("Value"):Connect(function()
		local delta = rangeValue.Value - lastRange
		lastRange = rangeValue.Value
		if delta > 0 and not hidden then
			local source, origin = SourceOf(onTraining)
			if source then
				local frames = math.max(source.Frames, 1)
				effect:Play(frames, origin, {
					Value = delta,
					Text = `+{NumberFormat.Format(delta / frames)}`,
					BurstSound = source.BurstSound,
				})
			end
		end
		-- always, so a spend (or a gain from another source) still refreshes the display
		changed:Fire()
	end)
end

return RangeCollect
