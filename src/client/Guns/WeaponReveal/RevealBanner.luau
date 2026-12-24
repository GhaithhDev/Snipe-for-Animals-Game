--!strict
--[[
	RevealBanner

	The gun reveal's words: "NEW WEAPON!" and the gun's name slamming in at the
	top, under the black bar, and the "press anything" line at the bottom.

	Reads from StarterGui.WeaponReveal:
	  Banner     hidden CanvasGroup with a UIScale, Title and WeaponName TextLabels
	  Continue   hidden TextLabel (PressPrompt)
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

--//Configs
local REVEAL = require(ReplicatedStorage.Shared.Configs.GunRevealConfig)

--//Modules
local PressPrompt = require(script.Parent.Parent.Parent.UI.PressPrompt)
local UIRef = require(script.Parent.Parent.Parent.UI.UIRef)
local RevealEffects = require(script.Parent.RevealEffects)
local RevealState = require(script.Parent.RevealState)

local RevealBanner = {}

local banner: CanvasGroup? = nil
-- Where the banner was placed in Studio (it's moved below the black bar).
local home: UDim2? = nil

local continuePrompt = PressPrompt.new({
	Text = REVEAL.CONTINUE_TEXT,
	TouchText = REVEAL.CONTINUE_TEXT_TOUCH,
	FadeTime = REVEAL.CONTINUE_FADE_TIME,
	PulseSpeed = REVEAL.CONTINUE_PULSE_SPEED,
	PulseSize = REVEAL.CONTINUE_PULSE_SIZE,
	Sound = REVEAL.CONTINUE_SOUND,
})

local function setText(current: CanvasGroup, name: string, text: string)
	local label = current:FindFirstChild(name)
	if label and label:IsA("TextLabel") then
		label.Text = text
	end
end

-- How far down the screen (a share of it) the top black bar reaches.
local function topBarBottom(): number
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local bars = playerGui and playerGui:FindFirstChild("BlackBars")
	local top = bars and bars:FindFirstChild("Top")
	return if top and top:IsA("GuiObject") then top.Size.Y.Scale else 0
end

local function placeBelowBar(current: CanvasGroup)
	local authored = home or current.Position
	home = authored
	local y = math.max(authored.Y.Scale, topBarBottom() + REVEAL.BANNER_BAR_GAP)
	current.Position = UDim2.new(authored.X.Scale, authored.X.Offset, y, authored.Y.Offset)
end

function RevealBanner.Show(session: number, weaponId: string)
	local current = banner
	if not current then
		return
	end
	setText(current, "Title", REVEAL.BANNER_TITLE)
	setText(current, "WeaponName", weaponId)
	placeBelowBar(current)
	current.GroupTransparency = 0
	current.Visible = true
	local scale = current:FindFirstChildOfClass("UIScale")
	if scale then
		scale.Scale = REVEAL.BANNER_SLAM_SCALE
		local info = TweenInfo.new(REVEAL.BANNER_SLAM_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		TweenService:Create(scale, info, { Scale = 1 }):Play()
	end
	-- As the slam overshoots.
	task.delay(REVEAL.BANNER_SLAM_TIME * REVEAL.BANNER_SHAKE_AT, function()
		if RevealState.IsCurrent(session) then
			RevealEffects.Shake(REVEAL.BANNER_SHAKE)
		end
	end)
end

-- Calls `onContinue` on the player's press, once CONTINUE_DELAY has passed.
function RevealBanner.AskToContinue(session: number, onContinue: () -> ())
	task.delay(REVEAL.CONTINUE_DELAY, function()
		if RevealState.IsCurrent(session) then
			continuePrompt:Show(onContinue)
		end
	end)
end

local function hideBanner(instant: boolean)
	local current = banner
	if not current or not current.Visible then
		return
	end
	if instant then
		current.Visible = false
		return
	end
	local fade = TweenService:Create(current, TweenInfo.new(REVEAL.BANNER_FADE_TIME), { GroupTransparency = 1 })
	fade.Completed:Once(function(state)
		if state == Enum.PlaybackState.Completed then
			current.Visible = false
		end
	end)
	fade:Play()
end

-- Takes both away: the banner fades, or goes at once if `instant`.
function RevealBanner.Hide(instant: boolean)
	hideBanner(instant)
	continuePrompt:Hide()
end

function RevealBanner.Start()
	UIRef.OnReady({ "WeaponReveal", "Banner" }, function(resolved)
		banner = resolved :: CanvasGroup
		resolved.Visible = false
	end)
	UIRef.OnReady({ "WeaponReveal", "Continue" }, function(resolved)
		continuePrompt:Attach(resolved :: TextLabel)
	end)
end

return RevealBanner
