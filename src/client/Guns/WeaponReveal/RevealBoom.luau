--!strict
--[[
	RevealBoom

	Phase 2 of the gun reveal, all in one instant: a soft flash, a boom and a
	camera kick, and the weapon bursts out of its silhouette into its glowing
	colours with sparks and two rings of light.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

--//Configs
local REVEAL = require(ReplicatedStorage.Shared.Configs.GunRevealConfig)

--//Modules
local RevealCore = require(script.Parent.RevealCore)
local RevealEffects = require(script.Parent.RevealEffects)
local RevealParts = require(script.Parent.RevealParts)
local RevealScreen = require(script.Parent.RevealScreen)
local RevealState = require(script.Parent.RevealState)
local RevealTint = require(script.Parent.RevealTint)

local LOOK = REVEAL.LOOK
local WHITE = Color3.new(1, 1, 1)

local RevealBoom = {}

local function hit()
	RevealScreen.Flash()
	RevealEffects.Push(REVEAL.KICK_PUSH, REVEAL.KICK_TIME, 0, REVEAL.KICK_RECOVER)
	RevealEffects.PlaySound(REVEAL.REVEAL_SOUND)
	RevealEffects.PlaySound(REVEAL.REVEAL_STING)
	RevealEffects.Shake(REVEAL.REVEAL_SHAKE)
end

-- The world flashes, then settles to a softer dim than the charge's, so the
-- weapon and its glow stand out while it's on show.
local function flashWorld(dim: ColorCorrectionEffect)
	dim.Brightness = REVEAL.FLASH_BRIGHTNESS
	dim.Saturation = 0
	TweenService:Create(dim, TweenInfo.new(REVEAL.FADE_TIME), {
		Brightness = REVEAL.SHOW_BRIGHTNESS,
		Saturation = REVEAL.SHOW_SATURATION,
	}):Play()
end

local function lightUpWeapon(reveal: RevealState.Reveal)
	local display = reveal.Display
	if display then
		RevealTint.SetGlow(display.Model, REVEAL.GLOW_COLOR, REVEAL.GLOW_TRANSPARENCY)
		RevealTint.Flash(display.Model, WHITE, REVEAL.FADE_TIME)
	end
end

local function sendRings(reveal: RevealState.Reveal)
	RevealParts.RingPulse(reveal.Folder, reveal.WeaponPosition, REVEAL.SHOCKWAVE_SIZE, REVEAL.GLOW_COLOR)
	task.delay(LOOK.SECOND_RING_DELAY, function()
		if RevealState.IsCurrent(reveal.Session) and reveal.Folder.Parent then
			RevealParts.RingPulse(reveal.Folder, reveal.WeaponPosition, REVEAL.SHOCKWAVE_SIZE * LOOK.SECOND_RING_SCALE, WHITE)
		end
	end)
end

function RevealBoom.Play(reveal: RevealState.Reveal, core: RevealCore.Core)
	hit()
	flashWorld(reveal.Dim)
	lightUpWeapon(reveal)
	RevealCore.Burst(core)
	sendRings(reveal)
end

return RevealBoom
