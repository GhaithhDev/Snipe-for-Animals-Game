--!strict
--[[
	WeaponRevealController

	The cutscene after buying a gun, wherever the player is. Ported from Kill
	Zombies. Movement locks, the game's screen steps aside for black bars, and
	the camera moves to look at a spot beside the player where the weapon will
	show. Then, each phase in its own module:

	  1. RevealCharge     a dark silhouette charges up, spinning ever faster
	  2. RevealBoom       flash, boom, and it bursts into its glowing colours
	  3. RevealShowcase   it sways under "NEW WEAPON!" until any press
	  4. RevealFinale     it streaks into the player's hand, with confetti

	The pieces they use: RevealState (the session), RevealCamera, RevealScreen,
	RevealBanner, RevealDisplay (the weapon on show), RevealHeldWeapon (hides
	the real one), RevealParts, RevealCore and RevealSunburst (effects),
	RevealEffects (shake, sounds) and RevealTint. Tuned in GunRevealConfig.

	A new purchase replaces a reveal still playing. It's skipped while something
	else has the screen (a hunt, or anything blocking popups) or the camera; the
	weapon is simply in hand. Everything is given back however it ends.
]]

--//Services
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

--//Configs
local REVEAL = require(ReplicatedStorage.Shared.Configs.GunRevealConfig)

--//Controllers
local PopupController = require(script.Parent.Parent.Parent.UI.PopupController)

--//Modules
local RevealBanner = require(script.Parent.RevealBanner)
local RevealBoom = require(script.Parent.RevealBoom)
local RevealCamera = require(script.Parent.RevealCamera)
local RevealCharge = require(script.Parent.RevealCharge)
local RevealCore = require(script.Parent.RevealCore)
local RevealDisplay = require(script.Parent.RevealDisplay)
local RevealFinale = require(script.Parent.RevealFinale)
local RevealHeldWeapon = require(script.Parent.RevealHeldWeapon)
local RevealParts = require(script.Parent.RevealParts)
local RevealScreen = require(script.Parent.RevealScreen)
local RevealShowcase = require(script.Parent.RevealShowcase)
local RevealState = require(script.Parent.RevealState)

local LOOK = REVEAL.LOOK

local WeaponRevealController = {}

-- Something other than a reveal of our own has the screen or the camera.
local function isBusy(): boolean
	return (PopupController.IsBlocked() and not RevealScreen.IsHeld()) or RevealCamera.IsTakenByOther()
end

local function newReveal(weaponId: string, character: Model, humanoid: Humanoid, root: BasePart): RevealState.Reveal
	local folder = Instance.new("Folder")
	folder.Name = "WeaponReveal"
	folder.Parent = Workspace
	local dim = Instance.new("ColorCorrectionEffect")
	dim.Name = "WeaponRevealDim"
	dim.Parent = Lighting
	local weaponPosition, view = RevealCamera.FindShot(root.Position)
	return {
		Session = RevealState.Begin(),
		WeaponId = weaponId,
		Character = character,
		Humanoid = humanoid,
		Root = root,
		Folder = folder,
		Dim = dim,
		Display = RevealDisplay.new(weaponId),
		WeaponPosition = weaponPosition,
		View = view,
		StartView = view,
	}
end

-- The camera moves to its spot while the world dims. Returns the backdrop, or
-- nil if the session ended.
local function enter(reveal: RevealState.Reveal): Frame?
	RevealScreen.Hold()
	local fromView, startView = RevealCamera.Take()
	reveal.StartView = startView
	local behind = reveal.WeaponPosition - RevealCamera.TOWARD * LOOK.BACKDROP_BEHIND
	local backdrop = RevealParts.Backdrop(reveal.Folder, behind)
	local dimming = TweenInfo.new(REVEAL.DIM_TIME)
	TweenService:Create(backdrop, dimming, { BackgroundTransparency = LOOK.BACKDROP_TRANSPARENCY }):Play()
	TweenService:Create(reveal.Dim, dimming, {
		Brightness = REVEAL.DIM_BRIGHTNESS,
		Saturation = REVEAL.DIM_SATURATION,
	}):Play()
	return if RevealCamera.Move(reveal.Session, fromView, reveal.View, REVEAL.CAMERA_IN_TIME) then backdrop else nil
end

-- Runs the phases in order, stopping at the first that says the session ended.
local function playPhases(reveal: RevealState.Reveal, showHeld: () -> ())
	local backdrop = enter(reveal)
	if not backdrop then
		return
	end
	local core = RevealCore.new(reveal.Folder, reveal.WeaponPosition)
	if not RevealCharge.Play(reveal, core) then
		return
	end
	RevealBoom.Play(reveal, core)
	if not RevealShowcase.Play(reveal) then
		return
	end
	RevealCore.FadeOut(core)
	RevealFinale.Play(reveal, backdrop, showHeld)
end

local function destroyReveal(reveal: RevealState.Reveal)
	if reveal.Display then
		reveal.Display.Model:Destroy()
	end
	reveal.Folder:Destroy()
	reveal.Dim:Destroy()
end

local function giveBack(instant: boolean)
	RevealCamera.Release()
	RevealScreen.Release()
	RevealBanner.Hide(instant)
end

-- Whether a reveal has the screen (the tutorial's banner and arrows step aside).
function WeaponRevealController.IsPlaying(): boolean
	return RevealScreen.IsHeld()
end

-- Plays the reveal of `weaponId`, yielding until it ends.
function WeaponRevealController.Play(weaponId: string)
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not character or not humanoid or humanoid.Health <= 0 or not (root and root:IsA("BasePart")) then
		return
	end
	if isBusy() then
		return
	end
	if not RevealParts.AreReady() then
		warn("[WeaponRevealController] no cutscene: Shared.Assets.WeaponReveal is missing from this place")
		return
	end

	-- The words of a reveal this one replaces.
	RevealBanner.Hide(true)
	local reveal = newReveal(weaponId, character, humanoid, root)
	local showHeld = RevealHeldWeapon.Hide(character, weaponId)
	-- Cut short by a death or an error, rather than by a newer reveal.
	local cutShort = false
	local diedConnection = humanoid.Died:Connect(function()
		if RevealState.IsCurrent(reveal.Session) then
			cutShort = true
			RevealState.Abandon()
		end
	end)

	local ok, message = xpcall(playPhases, debug.traceback, reveal, showHeld)
	if not ok then
		warn(message)
		if RevealState.IsCurrent(reveal.Session) then
			cutShort = true
			RevealState.Abandon()
		end
	end

	diedConnection:Disconnect()
	showHeld()
	destroyReveal(reveal)
	-- Otherwise a newer reveal owns the camera, movement and screen now.
	if cutShort or RevealState.IsCurrent(reveal.Session) then
		giveBack(cutShort)
	end
end

return WeaponRevealController
