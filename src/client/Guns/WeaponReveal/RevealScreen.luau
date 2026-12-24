--!strict
--[[
	RevealScreen

	The game's screen during the gun reveal: Hold takes away the HUD, Main (and
	a popup's blur), the backpack, the top bar, the touch controls and the core
	UI, blocks popups and slides black bars in; Release gives back exactly what
	was taken. Flash is the white flash as the weapon is revealed.

	Reads from StarterGui.WeaponReveal (a ScreenGui one above Main, disabled;
	enabled while the screen is held):
	  Flash   a full-screen white Frame
]]

--//Services
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

--//Configs
local REVEAL = require(ReplicatedStorage.Shared.Configs.GunRevealConfig)

--//Controllers
local BlackBars = require(script.Parent.Parent.Parent.UIEffects.BlackBars)
local InventoryController = require(script.Parent.Parent.Parent.Inventory.InventoryController)
local HideHUDController = require(script.Parent.Parent.Parent.UI.HideHUDController)
local PopupController = require(script.Parent.Parent.Parent.UI.PopupController)

--//Modules
local UIRef = require(script.Parent.Parent.Parent.UI.UIRef)

local HOLD_KEY = "WeaponReveal"
local POPUP_BLUR = "PopupBlur"

type Held = { CoreGui: { Enum.CoreGuiType }, Main: ScreenGui?, Blur: BlurEffect?, Modal: boolean }

local RevealScreen = {}

local revealGui: ScreenGui? = nil
local flash: Frame? = nil
-- What Hold took away (nil while nothing is held).
local held: Held? = nil

function RevealScreen.IsHeld(): boolean
	return held ~= nil
end

local function hideCoreGui(): { Enum.CoreGuiType }
	local hidden = {}
	for _, coreGuiType in REVEAL.HIDDEN_CORE_GUI do
		if StarterGui:GetCoreGuiEnabled(coreGuiType) then
			StarterGui:SetCoreGuiEnabled(coreGuiType, false)
			table.insert(hidden, coreGuiType)
		end
	end
	return hidden
end

local function hideMain(): ScreenGui?
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local main = playerGui and playerGui:FindFirstChild("Main")
	if main and main:IsA("ScreenGui") and main.Enabled then
		main.Enabled = false
		return main
	end
	return nil
end

local function hidePopupBlur(): BlurEffect?
	local blur = Lighting:FindFirstChild(POPUP_BLUR)
	if blur and blur:IsA("BlurEffect") and blur.Enabled then
		blur.Enabled = false
		return blur
	end
	return nil
end

local function setHolds(on: boolean)
	PopupController.SetBlocked(HOLD_KEY, on)
	InventoryController.SetBackpackHold(HOLD_KEY, on)
	HideHUDController.SetHold(HOLD_KEY, on)
	if revealGui then
		revealGui.Enabled = on
	end
end

function RevealScreen.Hold()
	if held then
		return
	end
	held = {
		CoreGui = hideCoreGui(),
		Main = hideMain(),
		Blur = hidePopupBlur(),
		Modal = UserInputService.ModalEnabled,
	}
	setHolds(true)
	-- Hides the touch joystick and jump button.
	UserInputService.ModalEnabled = true
	BlackBars.Show()
end

function RevealScreen.Release()
	local taken = held
	if not taken then
		return
	end
	held = nil
	for _, coreGuiType in taken.CoreGui do
		StarterGui:SetCoreGuiEnabled(coreGuiType, true)
	end
	if taken.Main then
		taken.Main.Enabled = true
	end
	if taken.Blur then
		taken.Blur.Enabled = true
	end
	setHolds(false)
	UserInputService.ModalEnabled = taken.Modal
	BlackBars.Hide()
end

function RevealScreen.Flash()
	local frame = flash
	if not frame then
		return
	end
	frame.BackgroundTransparency = REVEAL.FLASH_TRANSPARENCY
	frame.Visible = true
	local info = TweenInfo.new(REVEAL.FLASH_FADE, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local fade = TweenService:Create(frame, info, { BackgroundTransparency = 1 })
	fade.Completed:Once(function(state)
		if state == Enum.PlaybackState.Completed then
			frame.Visible = false
		end
	end)
	fade:Play()
end

function RevealScreen.Start()
	UIRef.OnReady({ "WeaponReveal" }, function(resolved)
		revealGui = resolved :: ScreenGui
	end)
	UIRef.OnReady({ "WeaponReveal", "Flash" }, function(resolved)
		flash = resolved :: Frame
	end)
end

return RevealScreen
