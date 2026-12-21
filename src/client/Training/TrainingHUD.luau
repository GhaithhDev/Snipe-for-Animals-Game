--!strict
--[[
	TrainingHUD

	While training the screen clears down to what matters there: every HUD
	element and LeftIcons button is held off screen (HUDGate, key
	"TrainingView") except those named in TrainingConfig.HUD_KEEP and
	HUD_KEEP_LEFT_ICONS, and so is the Hide GUI button. Elements added later
	(a pack tile appearing) are held too.

	Reads from StarterGui.HUD (its children and LeftIcons) and
	StarterGui.HideGui.HideGUI.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local TrainingConfig = require(ReplicatedStorage.Shared.Configs.TrainingConfig)

--//Controllers
local HUDGate = require(script.Parent.Parent.UI.HUDGate)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local TrainingHUD = {}

local HOLD_KEY = "TrainingView"

local function ToSet(names: { string }): { [string]: boolean }
	local set = {}
	for _, name in names do
		set[name] = true
	end
	return set
end

-- Yields for the HUD; run in its own thread.
function TrainingHUD.Bind(onTraining: BoolValue)
	local hud = UIRef.HUD()
	local hideButton = UIRef.Await({ "HideGui", "HideGUI" }) :: GuiObject
	local leftIcons = hud:WaitForChild("LeftIcons")
	local keep = ToSet(TrainingConfig.HUD_KEEP)
	local keepLeft = ToSet(TrainingConfig.HUD_KEEP_LEFT_ICONS)

	local function update(child: Instance)
		if child.Parent == hud and keep[child.Name] then
			return
		end
		if child.Parent == leftIcons and keepLeft[child.Name] then
			return
		end
		if child:IsA("GuiObject") then
			HUDGate.Hold(HOLD_KEY, child, onTraining.Value)
		end
	end
	local function refresh()
		for _, child in hud:GetChildren() do
			update(child)
		end
		for _, icon in leftIcons:GetChildren() do
			update(icon)
		end
		update(hideButton)
	end

	leftIcons.ChildAdded:Connect(update)
	hud.ChildAdded:Connect(update)
	onTraining.Changed:Connect(refresh)
	refresh()
end

return TrainingHUD
