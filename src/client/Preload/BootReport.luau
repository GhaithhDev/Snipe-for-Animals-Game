--!strict
--[[
	BootReport

	Tells the loading screen how far init.client.luau has got, through
	LocalPlayer attributes (IntroConfig.ATTRIBUTES): the Inits fill the first
	part of "Starting up", the Starts the rest.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local IntroConfig = require(ReplicatedStorage.Shared.Configs.IntroConfig)

local LocalPlayer = Players.LocalPlayer
local INIT_SHARE = IntroConfig.BOOT.InitShare

local BootReport = {}

local lastBreath = os.clock()

local function SetProgress(fraction: number)
	LocalPlayer:SetAttribute(IntroConfig.ATTRIBUTES.BootProgress, fraction)
end

-- Gives the screen a frame now and then, so it doesn't freeze while a hundred
-- modules load back to back.
function BootReport.Breathe()
	if os.clock() - lastBreath >= IntroConfig.BOOT.YieldEvery then
		task.wait()
		lastBreath = os.clock()
	end
end

function BootReport.Initted(count: number, total: number)
	SetProgress(INIT_SHARE * count / math.max(total, 1))
end

-- A Start counts once it returned or errored.
function BootReport.Settled(count: number, total: number)
	SetProgress(INIT_SHARE + (1 - INIT_SHARE) * count / math.max(total, 1))
	if count >= total then
		LocalPlayer:SetAttribute(IntroConfig.ATTRIBUTES.BootDone, true)
	end
end

return BootReport
