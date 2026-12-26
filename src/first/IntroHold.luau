--!strict
--[[
	IntroHold

	Keeps the player still and Roblox's own UI away behind the loading screen,
	and gives both back.

	The controls are switched off rather than the Humanoid's speed zeroed: the
	server sets WalkSpeed once the save loads, and putting back a speed read
	before that would undo it. PlayerModule can arrive after this runs, so the
	wanted state is applied whenever it turns up.
]]

--//Services
local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")

--//Configs
local IntroConfig = require(script.Parent:WaitForChild("IntroConfig") :: ModuleScript) :: any

local IntroHold = {}

local controls: any = nil
local holding = false
local hiddenCoreGui: { Enum.CoreGuiType } = {}

local function ApplyControls()
	if not controls then
		return
	end
	if holding then
		controls:Disable()
	else
		controls:Enable()
	end
end

local function FindControls()
	local playerScripts = Players.LocalPlayer:WaitForChild("PlayerScripts", IntroConfig.CONTROLS_TIMEOUT)
	local playerModule = playerScripts and playerScripts:WaitForChild("PlayerModule", IntroConfig.CONTROLS_TIMEOUT)
	if not (playerModule and holding) then
		return
	end
	local ok, result = pcall(function()
		return (require :: any)(playerModule):GetControls()
	end)
	if ok and result then
		controls = result
		ApplyControls()
	end
end

function IntroHold.Hold()
	holding = true
	for _, coreGuiType in IntroConfig.HIDDEN_CORE_GUI do
		if StarterGui:GetCoreGuiEnabled(coreGuiType) then
			StarterGui:SetCoreGuiEnabled(coreGuiType, false)
			table.insert(hiddenCoreGui, coreGuiType)
		end
	end
	task.spawn(FindControls)
end

function IntroHold.Release()
	if not holding then
		return
	end
	holding = false
	ApplyControls()
	for _, coreGuiType in hiddenCoreGui do
		StarterGui:SetCoreGuiEnabled(coreGuiType, true)
	end
	table.clear(hiddenCoreGui)
end

return IntroHold
