--[[
	EternalEggService

	Eternal eggs (EggsConfig Rarity "Eternal" - Kraken, T-Rex) never roll in a
	nest. One is placed on every Nth scheduled night instead, where
	N = EggsConfig.SECONDS_BETWEEN_ETERNAL_SPAWNS / NestResetConfig.RESET_INTERVAL
	(3 at 15 min / 5 min), and announced at the start of the morning that
	follows, together with that night's Secret eggs.

	NestResetService drives this: it reports the next scheduled night's start
	(SetNextNightAt), a scheduled night's end once known and again when its fall
	starts (SetScheduledNightEndsAt), and when one finishes (ScheduledNightFinished), and asks IsEternalNight /
	PickEternalEgg before resetting the nests. Admin Instant Nights never report
	in, so they don't count.

	Workspace.Functional.CountdownPart.SurfaceGui.Frame.EternalTimer counts
	down to that morning. It is recomputed every tick from the live schedule -
	the pending nights plus RESET_INTERVAL and the night's length, both read
	from NestResetConfig each time - so changing either keeps it right, and
	any drift (a slow teleport grace, a hitch) corrects itself next tick.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local EggsConfig = require(ReplicatedStorage.Shared.Configs.EggsConfig)
local NestResetConfig = require(ReplicatedStorage.Shared.Configs.NestResetConfig)

--//Packages
local TimeFormat = require(ReplicatedStorage.Shared.Packages.TimeFormat)

local TICK_INTERVAL = 1
local NEXT_ETERNAL_AT_ATTRIBUTE = "NextEternalAt"
local PUBLISH_TOLERANCE = 0.5

local EternalEggService = {}

local nightsPerEternal = 1
-- Scheduled nights until the Eternal one, counting a night in progress.
local nightsLeft = 1
-- Start of the next scheduled night, and the end of the one in progress once
-- NestResetService knows it (nil during the morning).
local nextNightAt = 0
local nightEndsAt: number? = nil
-- Whether the scheduled night in progress has started its fall - before
-- that, its end can't be sooner than a full fall from now.
local nightFalling = false

local timerLabel: TextLabel? = nil

local function GetNightLength(): number
	return NestResetConfig.BARRIER_RISE_TIME + NestResetConfig.BARRIER_HOLD_TIME + NestResetConfig.BARRIER_FALL_TIME
end

local function GetNightsPerEternal(): number
	local exact = EggsConfig.SECONDS_BETWEEN_ETERNAL_SPAWNS / NestResetConfig.RESET_INTERVAL
	local nights = math.max(1, math.round(exact))
	if nights ~= exact then
		warn(
			`EternalEggService: SECONDS_BETWEEN_ETERNAL_SPAWNS ({EggsConfig.SECONDS_BETWEEN_ETERNAL_SPAWNS}s) isn't a whole number of RESET_INTERVALs ({NestResetConfig.RESET_INTERVAL}s) - an Eternal spawns every {nights} nights`
		)
	end
	return nights
end

-- Server time of the morning the next Eternal is announced at.
local function GetEternalAt(now: number): number
	local nightLength = GetNightLength()
	-- A scheduled night whose start has passed but whose end isn't stamped yet
	-- (teleport grace) ends no earlier than a full night from now, and one
	-- whose nest reset overran its hold no earlier than a full fall from now.
	local currentNightEndsAt = nightEndsAt or (math.max(nextNightAt, now) + nightLength)
	if nightEndsAt and not nightFalling then
		currentNightEndsAt = math.max(currentNightEndsAt, now + NestResetConfig.BARRIER_FALL_TIME)
	end
	return currentNightEndsAt + (nightsLeft - 1) * (NestResetConfig.RESET_INTERVAL + nightLength)
end

-- The sign is built in Studio, so it may not exist (or not yet) - look it up
-- until found and skip quietly otherwise.
local function GetTimerLabel(): TextLabel?
	if timerLabel and timerLabel.Parent then
		return timerLabel
	end
	local functional = Workspace:FindFirstChild("Functional")
	local countdownPart = functional and functional:FindFirstChild("CountdownPart")
	local surfaceGui = countdownPart and countdownPart:FindFirstChild("SurfaceGui")
	local frame = surfaceGui and surfaceGui:FindFirstChild("Frame")
	timerLabel = frame and frame:FindFirstChild("EternalTimer") :: TextLabel?
	return timerLabel
end

-- Replicated for the HUD's SessionTime countdown. Only rewritten when it
-- actually moves, so a steady morning doesn't replicate every tick.
local function PublishEternalAt(eternalAt: number)
	local resetState = ReplicatedStorage:FindFirstChild("NestResetState")
	if not resetState then
		return
	end
	local published = resetState:GetAttribute(NEXT_ETERNAL_AT_ATTRIBUTE)
	if typeof(published) ~= "number" or math.abs(published - eternalAt) > PUBLISH_TOLERANCE then
		resetState:SetAttribute(NEXT_ETERNAL_AT_ATTRIBUTE, eternalAt)
	end
end

local function UpdateTimerLabel()
	local now = Workspace:GetServerTimeNow()
	local eternalAt = GetEternalAt(now)
	PublishEternalAt(eternalAt)
	local label = GetTimerLabel()
	if label then
		label.Text = `Spawns in {TimeFormat.FormatClock(eternalAt - now)}s`
	end
end

function EternalEggService.IsEternalNight(): boolean
	return nightsLeft <= 1
end

function EternalEggService.PickEternalEgg(): string?
	local eternalEggs = EggsConfig.GetEternalEggs()
	if #eternalEggs == 0 then
		return nil
	end
	return eternalEggs[math.random(#eternalEggs)].Name
end

function EternalEggService.SetNextNightAt(startsAt: number)
	nextNightAt = startsAt
	nightEndsAt = nil
	nightFalling = false
end

function EternalEggService.SetScheduledNightEndsAt(endsAt: number, falling: boolean)
	nightEndsAt = endsAt
	nightFalling = falling
end

function EternalEggService.ScheduledNightFinished()
	nightEndsAt = nil
	nightFalling = false
	nightsLeft -= 1
	if nightsLeft <= 0 then
		nightsLeft = nightsPerEternal
	end
	UpdateTimerLabel()
end

-- In Init, not Start: NestResetService's Start may report in before ours runs.
function EternalEggService.Init()
	nightsPerEternal = GetNightsPerEternal()
	nightsLeft = nightsPerEternal
end

function EternalEggService.Start()
	task.spawn(function()
		while true do
			UpdateTimerLabel()
			task.wait(TICK_INTERVAL)
		end
	end)
end

return EternalEggService
