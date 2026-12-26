--!strict
--[[
	IntroFinale

	How the loading screen leaves. At 100% the bar pops with a sound and a buzz
	and reads "Ready!"; then the game's black circle closes over the screen, the
	game is handed over behind it, and it opens on a camera easing in.

	Uses the client's own UIEffects.CircleTransition. If the client never got
	that far (a stage timed out), the screen just cuts to the game.
]]

--//Services
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

--//Configs
local IntroConfig = require(script.Parent:WaitForChild("IntroConfig") :: ModuleScript) :: any

--//Modules
local ClientModules = require(script.Parent:WaitForChild("ClientModules") :: ModuleScript) :: any
local IntroView = require(script.Parent:WaitForChild("IntroView") :: ModuleScript) :: any

local FINALE = IntroConfig.FINALE

local IntroFinale = {}

local function Buzz()
	local haptics = ClientModules.Shared({ "Packages", "HapticUtils" })
	if haptics then
		haptics.Play(FINALE.Haptic)
	end
end

-- Closes the circle and returns what opens it again.
local function CoverScreen(): () -> ()
	local transition = ClientModules.Controller({ "UIEffects", "CircleTransition" })
	if not transition then
		return function() end
	end
	return transition.Cover(FINALE.CoverTime)
end

local function EaseCameraIn()
	local camera = Workspace.CurrentCamera
	local resting = camera.FieldOfView
	camera.FieldOfView = resting + FINALE.FovKick
	local info = TweenInfo.new(FINALE.FovTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(camera, info, { FieldOfView = resting }):Play()
end

-- The payoff for a full bar. Yields while "Ready!" is up.
function IntroFinale.Celebrate()
	IntroView.SettleBar()
	IntroView.SetStatus(IntroConfig.TEXT.Ready)
	IntroView.PopBar()
	IntroView.PlaySound(IntroConfig.SOUNDS.Ready)
	Buzz()
	task.wait(FINALE.ReadyHold)
end

-- Swaps the loading screen for the game. handOver runs while the screen is
-- black. The circle opens again whatever goes wrong behind it.
function IntroFinale.Reveal(handOver: () -> ())
	IntroView.PlaySound(IntroConfig.SOUNDS.Reveal)
	local uncover = CoverScreen()
	IntroView.Destroy()
	task.wait(FINALE.CoverHold)
	local ok, problem = pcall(function()
		handOver()
		EaseCameraIn()
	end)
	uncover()
	if not ok then
		error(problem, 0)
	end
end

return IntroFinale
