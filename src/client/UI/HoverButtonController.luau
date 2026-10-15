local HoverButtonController = {}

--// Services
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local SoundController = require(script.Parent.Parent.Sound.SoundController)

local HOVER_SCALE = 1.07
local HOVER_TIME = 0.12
local NORMAL_TIME = 0.1

local HOVER_TRANSPARENCY_OFFSET = -0.05 -- slightly more visible
local USE_SCALE = true -- requires UIScale (auto-created)

--// Internal cache
local active = {}

--// Helpers
local function getOrCreateScale(ui: GuiObject): UIScale?
	if not USE_SCALE then
		return nil
	end

	local scale = ui:FindFirstChildOfClass("UIScale")
	if not scale then
		scale = Instance.new("UIScale")
		scale.Scale = 1
		scale.Parent = ui
	end

	return scale
end

local function tween(obj: Instance, time: number, props: {[string]: any})
	local info = TweenInfo.new(
		time,
		Enum.EasingStyle.Quad,
		Enum.EasingDirection.Out
	)

	local t = TweenService:Create(obj, info, props)
	t:Play()
	return t
end

-- Children of an optional "Hovered" folder inside the button show only while
-- it's hovered.
local function setHoveredVisible(ui: GuiObject, visible: boolean)
	local hovered = ui:FindFirstChild("Hovered")
	if not hovered or not hovered:IsA("Folder") then
		return
	end
	for _, child in hovered:GetChildren() do
		if child:IsA("GuiObject") then
			child.Visible = visible
		end
	end
end

--// Setup one button
local function setup(ui: GuiObject)
	if active[ui] then
		return
	end
	active[ui] = true

	local scale = getOrCreateScale(ui)
	setHoveredVisible(ui, false)

	local originalTransparency = nil
	if ui:IsA("GuiObject") then
		originalTransparency = ui.BackgroundTransparency
	end

	-- Hover enter
	ui.MouseEnter:Connect(function()
		
		SoundController.PlayLocalSound(SoundService.SFX.Hover)
		setHoveredVisible(ui, true)
		if scale then
			tween(scale, HOVER_TIME, {
				Scale = HOVER_SCALE
			})
		end

		if originalTransparency then
			tween(ui, HOVER_TIME, {
				BackgroundTransparency =
					math.clamp(originalTransparency + HOVER_TRANSPARENCY_OFFSET, 0, 1)
			})
		end
	end)

	local function unhover()
		setHoveredVisible(ui, false)
		if scale then
			tween(scale, NORMAL_TIME, {
				Scale = 1
			})
		end

		if originalTransparency then
			tween(ui, NORMAL_TIME, {
				BackgroundTransparency = originalTransparency
			})
		end
	end

	ui.MouseLeave:Connect(unhover)

	-- MouseLeave never fires when the ScreenGui is disabled under the cursor
	-- (HUDSlideController does this after clicking a HUD button opens a panel)
	local screenGui = ui:FindFirstAncestorWhichIsA("LayerCollector")
	if screenGui then
		screenGui:GetPropertyChangedSignal("Enabled"):Connect(function()
			if not screenGui.Enabled then
				unhover()
			end
		end)
	end
end

--// Public Start (called by loader)
function HoverButtonController.Start(controllers)
	-- Existing tagged UI
	for _, ui in ipairs(CollectionService:GetTagged("HoverButton")) do
		if ui:IsA("GuiObject") then
			setup(ui)
		end
	end

	-- Future tagged UI
	CollectionService:GetInstanceAddedSignal("HoverButton"):Connect(function(inst)
		if inst:IsA("GuiObject") then
			setup(inst)
		end
	end)
end

return HoverButtonController