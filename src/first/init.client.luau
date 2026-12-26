--!strict
--[[
	The loading screen. Runs from ReplicatedFirst, so it's up before the rest of
	the game has replicated:

	  1. The bar fills as the stages in IntroConfig.STAGES finish. Skip, or a key
	     from IntroConfig.SKIP.Keys, cuts it short.
	  2. Either way the essential stages (data, controllers, menus) finish first,
	     so nobody lands in a HUD that doesn't work yet. Each has a time limit.
	  3. IntroFinale swaps it for the game.
	  4. The IntroFinished attribute turns true, which IntroGate reads to let the
	     HUD and popups in.

	Whatever goes wrong the game is handed over: a broken loading screen must
	never lock a player out.

	The GUI is ReplicatedFirst.IntroScreen (see IntroView). Ported from Throw
	Food for Animals.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

--//Configs
local IntroConfig = require(script:WaitForChild("IntroConfig") :: ModuleScript) :: any

--//Modules
local IntroFinale = require(script:WaitForChild("IntroFinale") :: ModuleScript) :: any
local IntroHold = require(script:WaitForChild("IntroHold") :: ModuleScript) :: any
local IntroView = require(script:WaitForChild("IntroView") :: ModuleScript) :: any
local LoadTracker = require(script:WaitForChild("LoadTracker") :: ModuleScript) :: any

local LocalPlayer = Players.LocalPlayer
local FINISHED = IntroConfig.ATTRIBUTES.Finished

local skipped = false

local function HandOver()
	IntroHold.Release()
	LocalPlayer:SetAttribute(FINISHED, true)
end

local function OnInput(input: InputObject, gameProcessed: boolean)
	if not gameProcessed and table.find(IntroConfig.SKIP.Keys, input.KeyCode) then
		IntroView.TriggerSkip()
	end
end

local function ShowProgress()
	LoadTracker.Tick()
	IntroView.SetProgress(LoadTracker.Overall())
	IntroView.SetStatus(if skipped then IntroConfig.TEXT.GettingReady else LoadTracker.Status())
end

-- Yields until everything is in, or the player skipped and the essentials are.
local function WaitForGame()
	local startedAt = os.clock()
	while true do
		ShowProgress()
		local elapsed = os.clock() - startedAt
		if skipped then
			if LoadTracker.EssentialsReady() then
				return
			end
		elseif LoadTracker.AllDone() and elapsed >= IntroConfig.MINIMUM_SECONDS then
			return
		elseif elapsed >= IntroConfig.SKIP.Delay then
			IntroView.ShowSkip()
		end
		RunService.Heartbeat:Wait()
	end
end

local function Run()
	IntroHold.Hold()
	IntroView.Show(LocalPlayer:WaitForChild("PlayerGui"), function()
		skipped = true
	end)
	ReplicatedFirst:RemoveDefaultLoadingScreen()

	LoadTracker.Start()
	local skipKeys = UserInputService.InputBegan:Connect(OnInput)
	WaitForGame()
	skipKeys:Disconnect()
	IntroView.HideSkip()

	if not skipped then
		IntroFinale.Celebrate()
	end
	IntroFinale.Reveal(HandOver)
end

if RunService:IsStudio() and not IntroConfig.SHOW_IN_STUDIO then
	LocalPlayer:SetAttribute(FINISHED, true)
	return
end

LocalPlayer:SetAttribute(FINISHED, false)
local ok, problem = xpcall(Run, debug.traceback)
if not ok then
	warn(`[Intro] failed, handing the game over: {problem}`)
	ReplicatedFirst:RemoveDefaultLoadingScreen()
	IntroView.Destroy()
	HandOver()
end
