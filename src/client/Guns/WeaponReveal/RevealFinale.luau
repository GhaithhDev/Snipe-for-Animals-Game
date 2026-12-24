--!strict
--[[
	RevealFinale

	Phase 4 of the gun reveal. The world comes back to colour as the weapon
	streaks into the player's hand, where the real one appears; a ring bursts
	at their feet, with confetti, and the camera eases back to where it was.

	Reads Shared.Assets.WeaponReveal.Trail (a Trail).
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

--//Configs
local REVEAL = require(ReplicatedStorage.Shared.Configs.GunRevealConfig)

--//Controllers
local ConfettiController = require(script.Parent.Parent.Parent.Confetti.ConfettiController)

--//Modules
local RevealCamera = require(script.Parent.RevealCamera)
local RevealDisplay = require(script.Parent.RevealDisplay)
local RevealEffects = require(script.Parent.RevealEffects)
local RevealParts = require(script.Parent.RevealParts)
local RevealState = require(script.Parent.RevealState)
local RevealTint = require(script.Parent.RevealTint)

local RevealFinale = {}

local function restoreWorld(reveal: RevealState.Reveal, backdrop: Frame)
	TweenService:Create(backdrop, TweenInfo.new(REVEAL.FLY_TIME), { BackgroundTransparency = 1 }):Play()
	TweenService:Create(reveal.Dim, TweenInfo.new(REVEAL.FADE_TIME), { Brightness = 0, Saturation = 0 }):Play()
end

local function addTrail(model: Model)
	local part = model.PrimaryPart
	if not part then
		return
	end
	local ends = {}
	for index, side in { 1, -1 } do
		local attachment = Instance.new("Attachment")
		attachment.Position = Vector3.new(0, side * part.Size.Y / 2, 0)
		attachment.Parent = part
		ends[index] = attachment
	end
	local trail = RevealParts.Clone("Trail")
	trail.Attachment0, trail.Attachment1 = ends[1], ends[2]
	trail.Color = ColorSequence.new(REVEAL.GLOW_COLOR)
	trail.Lifetime = REVEAL.TRAIL_LIFETIME
	trail.Parent = part
end

local function handPosition(reveal: RevealState.Reveal): Vector3
	local hand = reveal.Character:FindFirstChild("RightHand")
	return if hand and hand:IsA("BasePart") then hand.Position else reveal.Root.Position
end

local function flyToHand(reveal: RevealState.Reveal): boolean
	local display = reveal.Display
	return RevealState.Animate(reveal.Session, REVEAL.FLY_TIME, function(alpha, dt)
		if display then
			display.Spin += math.rad(REVEAL.CHARGE_SPIN_END) * dt
		end
		local flown = RevealState.Eased(alpha, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		local position = reveal.WeaponPosition:Lerp(handPosition(reveal), flown)
		RevealDisplay.Place(display, position, 1 + (REVEAL.FLY_END_SCALE - 1) * flown)
	end)
end

local function land(reveal: RevealState.Reveal)
	RevealEffects.Burst(handPosition(reveal), REVEAL.BURST_COLOR, REVEAL.LAND_PARTICLES)
	local feet = reveal.Root.Position - Vector3.yAxis * (reveal.Root.Size.Y / 2 + reveal.Humanoid.HipHeight)
	-- In the Workspace: the reveal's folder goes before the ring has spread.
	RevealParts.LandRing(Workspace, feet)
	if REVEAL.CONFETTI then
		ConfettiController.Play()
	end
	RevealEffects.PlaySound(REVEAL.LAND_SOUND)
	RevealEffects.Shake(REVEAL.LAND_SHAKE)
	RevealTint.Flash(reveal.Character, REVEAL.LAND_FLASH_COLOR, REVEAL.LAND_FLASH_TIME)
end

-- `showHeld` brings back the real weapon in the player's hand.
function RevealFinale.Play(reveal: RevealState.Reveal, backdrop: Frame, showHeld: () -> ())
	restoreWorld(reveal, backdrop)
	if reveal.Display then
		addTrail(reveal.Display.Model)
	end
	if not flyToHand(reveal) then
		return
	end
	if reveal.Display then
		reveal.Display.Model:Destroy()
	end
	showHeld()
	land(reveal)
	RevealCamera.Move(reveal.Session, reveal.View, reveal.StartView, REVEAL.CAMERA_OUT_TIME)
end

return RevealFinale
