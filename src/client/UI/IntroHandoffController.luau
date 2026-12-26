--!strict
--[[
	IntroHandoffController

	Keeps popups shut and the HUD away while the loading screen is up. As the
	game appears, the HUD slides in from the screen's edges and
	panels can open. Rewards that open by themselves wait a moment longer
	(IntroGate.IsSettled).
]]

--//Controllers
local HUDSlideController = require(script.Parent.HUDSlideController)
local HideHUDController = require(script.Parent.HideHUDController)
local IntroGate = require(script.Parent.IntroGate)
local PopupController = require(script.Parent.PopupController)

local HOLD = "Intro"

local IntroHandoffController = {}

function IntroHandoffController.Init()
	if not IntroGate.IsActive() then
		return
	end
	PopupController.SetBlocked(HOLD, true)
	IntroGate.WhenFinished(function()
		PopupController.SetBlocked(HOLD, false)
		HideHUDController.SetHold(HOLD, false)
	end)
end

function IntroHandoffController.Start()
	HUDSlideController.WaitUntilLaidOut()
	if IntroGate.IsActive() then
		HideHUDController.SetHold(HOLD, true)
	end
end

return IntroHandoffController
