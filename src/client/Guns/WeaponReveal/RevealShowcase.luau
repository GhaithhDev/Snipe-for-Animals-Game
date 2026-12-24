--!strict
--[[
	RevealShowcase

	Phase 3 of the gun reveal. The weapon snaps back from its punch and sways,
	tilted, in front of a turning sunburst, under the "NEW WEAPON!" banner,
	until the player presses anything.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

--//Configs
local REVEAL = require(ReplicatedStorage.Shared.Configs.GunRevealConfig)

--//Modules
local RevealBanner = require(script.Parent.RevealBanner)
local RevealCamera = require(script.Parent.RevealCamera)
local RevealDisplay = require(script.Parent.RevealDisplay)
local RevealState = require(script.Parent.RevealState)
local RevealSunburst = require(script.Parent.RevealSunburst)

local LOOK = REVEAL.LOOK

local RevealShowcase = {}

local function placeWeapon(reveal: RevealState.Reveal, shown: number)
	local display = reveal.Display
	if display then
		display.Spin = math.rad(REVEAL.SHOW_SWAY) * math.sin(shown * math.rad(REVEAL.SHOW_SWAY_SPEED))
	end
	-- Punched up big by the boom, snapping back to size.
	local popped = RevealState.Eased(math.min(1, shown / REVEAL.POP_TIME), Enum.EasingStyle.Back)
	local scale = REVEAL.POP_SCALE + (1 - REVEAL.POP_SCALE) * popped
	local bob = math.sin(shown * REVEAL.SHOW_BOB_SPEED) * REVEAL.SHOW_BOB
	RevealDisplay.Place(display, reveal.WeaponPosition + Vector3.yAxis * bob, scale)
end

local function placeSunburst(sunburst: RevealSunburst.Sunburst, shown: number)
	local grow = RevealState.Eased(math.min(1, shown / LOOK.SUNBURST_GROW_TIME), Enum.EasingStyle.Back)
	local breathe = 1 + LOOK.SUNBURST_BREATHE * math.sin(shown * LOOK.SUNBURST_BREATHE_SPEED)
	RevealSunburst.Place(sunburst, grow * breathe, REVEAL.RAY_SPIN_SPEED * shown)
end

-- Holds until the player presses on (or their character goes), then fades
-- the sunburst and the words. Returns false if the session ended.
function RevealShowcase.Play(reveal: RevealState.Reveal): boolean
	local character = reveal.Character
	local sunburst = RevealSunburst.new(reveal.Folder, reveal.WeaponPosition - RevealCamera.TOWARD * LOOK.SUNBURST_BEHIND)
	RevealSunburst.Fade(sunburst, true, LOOK.SUNBURST_FADE_IN)
	RevealBanner.Show(reveal.Session, reveal.WeaponId)
	local continued = false
	RevealBanner.AskToContinue(reveal.Session, function()
		continued = true
	end)

	local shown = 0
	while not continued and character.Parent and Players.LocalPlayer.Character == character do
		if not RevealState.IsCurrent(reveal.Session) then
			return false
		end
		shown += RunService.RenderStepped:Wait()
		placeWeapon(reveal, shown)
		placeSunburst(sunburst, shown)
	end
	if not RevealState.IsCurrent(reveal.Session) then
		return false
	end
	RevealBanner.Hide(false)
	RevealSunburst.Fade(sunburst, false, LOOK.SUNBURST_FADE_OUT)
	return true
end

return RevealShowcase
