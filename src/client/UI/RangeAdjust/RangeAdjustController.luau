--!strict
--[[
	RangeAdjustController

	The gear beside the Range stat opens a panel where the player picks a
	shorter shooting range for this session (RangeChoice): dragging the
	slider moves the max-range wall the next aim shows. The bar is laid out
	in landing distance (the same curve as the range wall), with a tick at
	each area's edge tinted in that area's colours, and the area name the
	choice reaches above it. Max follows the player's Range as it grows.
	It closes when the HUD is hidden and while training (the training HUD
	holds it off screen). Tunables: RangeAdjustConfig.

	Reads from StarterGui.HUD (Studio-built):
	  RangeAdjust            the panel: Header.Main.Amount, Header.Main.X,
	                         AreaName, Slider (RangeAdjustSlider), MaxButton
	  Stats.Range.Adjust     the gear (placed by RangeAdjustGear)
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local RangeAdjustConfig = require(ReplicatedStorage.Shared.Configs.RangeAdjustConfig)
local HuntConfig = require(ReplicatedStorage.Shared.Configs.HuntConfig)
local TrainingConfig = require(ReplicatedStorage.Shared.Configs.TrainingConfig)

--//Packages
local GuiScaleUtils = require(ReplicatedStorage.Shared.Packages.GuiScaleUtils)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local TweenUtils = require(ReplicatedStorage.Shared.Packages.TweenUtils)

--//Controllers
local RangeChoice = require(script.Parent.Parent.Parent.Hunt.RangeChoice)
local HuntSounds = require(script.Parent.Parent.Parent.Hunt.HuntSounds)
local AreaGradient = require(script.Parent.Parent.AreaGradient)
local HideHUDController = require(script.Parent.Parent.HideHUDController)
local HUDGate = require(script.Parent.Parent.HUDGate)
local PlayerDataClient = require(script.Parent.Parent.Parent.Data.PlayerDataClient)
local UIRef = require(script.Parent.Parent.UIRef)
local RangeAdjustGear = require(script.Parent.RangeAdjustGear)
local RangeAdjustSlider = require(script.Parent.RangeAdjustSlider)

local RangeAdjustController = {}

local panel: GuiObject
local amount: TextLabel
local areaName: TextLabel
local isOpen = false
local shownArea: string? = nil
-- The full Range the ticks were laid out for.
local ticksFor: number? = nil

------------------------------------------------------------------------
-- Ratio along the bar <-> Range
------------------------------------------------------------------------

-- Landing distances at the bar's two ends: Range 0 and full Range.
local function Span(): (number, number)
	return HuntConfig.GetMaxDistance(0), HuntConfig.GetMaxDistance(RangeChoice.GetMax())
end

local function RatioOfDistance(distance: number): number
	local low, high = Span()
	if high <= low then
		return 1
	end
	return math.clamp((distance - low) / (high - low), 0, 1)
end

local function RangeAt(ratio: number): number
	local low, high = Span()
	return HuntConfig.GetRangeForDistance(low + (high - low) * ratio)
end

------------------------------------------------------------------------
-- Areas
------------------------------------------------------------------------

-- One tick on the edge of every area past the first that full Range reaches.
local function BuildTicks()
	local ticks: { RangeAdjustSlider.Tick } = {}
	for index, area in AreasConfig.AreaOrder do
		local ratio = RatioOfDistance(AreasConfig.GetAreaStart(area))
		if index > 1 and ratio > 0 and ratio < 1 then
			table.insert(ticks, { Ratio = ratio, Gradient = AreaGradient.Get(area) })
		end
	end
	RangeAdjustSlider.SetTicks(ticks)
end

local function PopArea(area: string)
	local index = AreasConfig.GetAreaIndex(area) or 1
	HuntSounds.Play(RangeAdjustConfig.AREA_SOUND, 1 + (index - 1) * RangeAdjustConfig.AREA_PITCH_STEP)
	local scale = GuiScaleUtils.Ensure(areaName)
	scale.Scale = RangeAdjustConfig.AREA_POP
	TweenUtils.Play(scale, RangeAdjustConfig.AREA_POP_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out, { Scale = 1 })
end

local function ShowArea(area: string)
	if area == shownArea then
		return
	end
	local first = shownArea == nil
	shownArea = area
	areaName.Text = AreasConfig.DisplayName(area)
	AreaGradient.Apply(areaName, area)
	if not first and RangeAdjustSlider.IsDragging() then
		PopArea(area)
	end
end

------------------------------------------------------------------------
-- Panel
------------------------------------------------------------------------

local function ShowAmount(range: number, max: number)
	amount.RichText = true
	amount.Text = `{NumberFormat.Format(range)} <font color="{RangeAdjustConfig.TOTAL_COLOR}">/ {NumberFormat.Format(max)}</font>`
end

local function Refresh()
	-- Only drawn while open; SetOpen redraws it from scratch on opening.
	if not isOpen then
		return
	end
	local range, max = RangeChoice.Get(), RangeChoice.GetMax()
	if ticksFor ~= max then
		ticksFor = max
		BuildTicks()
	end
	local distance = HuntConfig.GetMaxDistance(range)
	RangeAdjustSlider.SetRatio(RatioOfDistance(distance))
	ShowAmount(range, max)
	ShowArea(AreasConfig.GetAreaAtDistance(distance))
end

local function OnDrag(ratio: number)
	RangeChoice.Set(if ratio >= 1 - RangeAdjustConfig.SNAP_TO_MAX then nil else RangeAt(ratio))
end

local function OnMax()
	if not RangeChoice.IsMax() then
		HuntSounds.Play(RangeAdjustConfig.MAX_SOUND)
	end
	RangeChoice.Set(nil)
end

local function SetOpen(open: boolean)
	if open == isOpen then
		return
	end
	isOpen = open
	local scale = GuiScaleUtils.Ensure(panel)
	if open then
		if PlayerDataClient.Get(TrainingConfig.X2Boost.ON_TRAINING_VALUE) then
			isOpen = false
			return
		end
		-- Redrawn from scratch: HuntGui's banners (the gradients) may have
		-- arrived after the last draw.
		shownArea, ticksFor = nil, nil
		Refresh()
		-- Through HUDGate: the training HUD may hold the panel, and a direct
		-- hide while held would be lost.
		HUDGate.SetVisible(panel, true)
		scale.Scale = 0
		HuntSounds.Play(RangeAdjustConfig.OPEN_SOUND)
		TweenUtils.Play(scale, RangeAdjustConfig.OPEN_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out, { Scale = 1 })
		return
	end
	HuntSounds.Play(RangeAdjustConfig.CLOSE_SOUND)
	local shrink = TweenUtils.Play(scale, RangeAdjustConfig.CLOSE_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.In, { Scale = 0 })
	shrink.Completed:Once(function(state)
		if state == Enum.PlaybackState.Completed and not isOpen then
			HUDGate.SetVisible(panel, false)
		end
	end)
end

local function BindPanel(resolved: Instance)
	panel = resolved :: GuiObject
	HUDGate.SetVisible(panel, false)
	local headerMain = panel:WaitForChild("Header"):WaitForChild("Main")
	amount = headerMain:WaitForChild("Amount") :: TextLabel
	areaName = panel:WaitForChild("AreaName") :: TextLabel

	RangeAdjustSlider.Bind(panel:WaitForChild("Slider") :: GuiButton, OnDrag)
	;(headerMain:WaitForChild("X") :: GuiButton).Activated:Connect(function()
		SetOpen(false)
	end)
	;(panel:WaitForChild("MaxButton") :: GuiButton).Activated:Connect(OnMax)

	RangeChoice.Changed:Connect(Refresh)
	Refresh()
end

local function BindGear(stat: Instance)
	local gear = stat:WaitForChild("Adjust") :: GuiButton
	RangeAdjustGear.Bind(stat :: GuiObject, stat:WaitForChild("Amount") :: TextLabel, gear)
	gear.Activated:Connect(function()
		SetOpen(not isOpen)
	end)
end

function RangeAdjustController.Start()
	HideHUDController.Changed:Connect(function(hidden, held)
		if hidden or held then
			SetOpen(false)
		end
	end)
	PlayerDataClient.Observe(TrainingConfig.X2Boost.ON_TRAINING_VALUE, function(training)
		if training and panel then
			SetOpen(false)
		end
	end)
	UIRef.OnReady({ "HUD", "RangeAdjust" }, function(resolved)
		BindPanel(resolved)
		UIRef.OnReady({ "HUD", "Stats", "Range" }, BindGear)
	end)
end

return RangeAdjustController
