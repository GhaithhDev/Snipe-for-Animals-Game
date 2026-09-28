--[[
	DayNightSoundsController

	Local soundscape for the recurring night event (see NestResetService).
	Day: Morning Birds Ambience on loop. Night: Night Ambience + Night Owl on
	loop and a CountdownBeep every second. The moment the wall starts to fall,
	the night loops stop and one Crowing plays. Driven purely by NestResetState
	attributes - EventEndsAt (night end while a night runs, 0 otherwise) and
	BarrierFalling (set by the server in the same frame it starts the fall
	tween, so the crow lands on the real fall rather than a predicted one) - so
	the admin Instant Night gets the same sounds as the scheduled one.

	The looping clones never fire Ended, so PlayLocalSound's self-cleanup
	doesn't apply to them - they're stopped and destroyed here when their phase
	ends. Night Ambience is longer than the pre-fall window and Night Owl
	shorter, so both loop and both get cut: each covers it and neither outlasts
	it.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

--//Configs
local NestResetConfig = require(ReplicatedStorage.Shared.Configs.NestResetConfig)

--//Controllers
local SoundController = require(script.Parent.SoundController)

local NIGHT_LENGTH = NestResetConfig.BARRIER_RISE_TIME
	+ NestResetConfig.BARRIER_HOLD_TIME
	+ NestResetConfig.BARRIER_FALL_TIME

local DayNightSoundsController = {}

local birdsSound: Sound?
local nightSounds: { Sound } = {}
local nightThread: thread?

local function PlayLooped(sfxName: string): Sound?
	local sound = SoundController.PlayLocalSound(SoundService.SFX:FindFirstChild(sfxName))
	if sound then
		sound.Looped = true
	end
	return sound
end

local function DestroySound(sound: Sound?)
	if sound then
		sound:Stop()
		sound:Destroy()
	end
end

-- Yields until an absolute server time; returns false (without yielding) when
-- it's more than LATE_TOLERANCE behind us, so a late joiner skips the cues
-- they missed instead of hearing them all at once. The tolerance is for the
-- first beep: EventEndsAt replicates a few frames after the night starts, so
-- its mark is always slightly in the past by the time we read it.
local LATE_TOLERANCE = 0.5

local function WaitUntil(serverTime: number): boolean
	local delay = serverTime - Workspace:GetServerTimeNow()
	if delay < -LATE_TOLERANCE then
		return false
	end
	if delay > 0 then
		task.wait(delay)
	end
	return true
end

local function StartDay()
	if not birdsSound then
		birdsSound = PlayLooped("Morning Birds Ambience")
	end
end

local function StopNightLoops()
	for _, sound in nightSounds do
		DestroySound(sound)
	end
	table.clear(nightSounds)
end

local function EndNight()
	if nightThread then
		task.cancel(nightThread)
		nightThread = nil
	end
	StopNightLoops()
end

-- barrierFalling is only true here for someone joining mid-fall: they skip
-- the night loops, since the moment those would have stopped already passed.
local function StartNight(eventEndsAt: number, barrierFalling: boolean)
	EndNight()
	DestroySound(birdsSound)
	birdsSound = nil

	if not barrierFalling then
		for _, sfxName in { "Night Ambience", "Night Owl" } do
			local sound = PlayLooped(sfxName)
			if sound then
				table.insert(nightSounds, sound)
			end
		end
	end

	-- Each beep waits on its own absolute deadline rather than chaining waits,
	-- so task.wait's overshoot can't drift them off the server's clock.
	local nightStartsAt = eventEndsAt - NIGHT_LENGTH
	nightThread = task.spawn(function()
		for second = 0, NIGHT_LENGTH - 1 do
			if WaitUntil(nightStartsAt + second) then
				--SoundController.PlayLocalSound(SoundService.SFX:FindFirstChild("CountdownBeep"))
			end
		end
		nightThread = nil
	end)
end

function DayNightSoundsController.Start()
	local resetState = ReplicatedStorage:WaitForChild("NestResetState") :: Configuration

	-- Night is "EventEndsAt is set", not "EventEndsAt is in the future": the
	-- server clears it only once the fall has actually finished, which can run
	-- past the predicted end when the event's own work is slow.
	local function ApplyEventState()
		local eventEndsAt = resetState:GetAttribute("EventEndsAt") or 0
		if eventEndsAt > 0 then
			StartNight(eventEndsAt, resetState:GetAttribute("BarrierFalling") == true)
		else
			EndNight()
			StartDay()
		end
	end

	resetState:GetAttributeChangedSignal("EventEndsAt"):Connect(ApplyEventState)
	resetState:GetAttributeChangedSignal("BarrierFalling"):Connect(function()
		if resetState:GetAttribute("BarrierFalling") ~= true then
			return
		end
		StopNightLoops()
		SoundController.PlayLocalSound(SoundService.SFX:FindFirstChild("Crowing"))
	end)
	ApplyEventState()
end

return DayNightSoundsController
