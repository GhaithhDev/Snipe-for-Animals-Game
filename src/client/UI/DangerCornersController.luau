--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

--//Configs
local DangerCornersConfig = require(ReplicatedStorage.Shared.Configs.UIEffects.DangerCorners)
local UIRef = require(script.Parent.UIRef)


local DangerCornersController = {}

local cornersFolder: Instance?
local isDanger = false
local activeTweens: { Tween } = {}

local PULSE_TWEEN_INFO = TweenInfo.new(
	DangerCornersConfig.PulseTime,
	Enum.EasingStyle.Sine,
	Enum.EasingDirection.InOut,
	-1, -- loop forever
	true -- reverse, so .5 -> .9 -> .5 repeats like a heartbeat
)

local function StopPulse()
	for _, tween in activeTweens do
		tween:Cancel()
	end
	table.clear(activeTweens)
end

local function StartPulse()
	StopPulse()

	if not cornersFolder then
		return
	end

	for _, corner in cornersFolder:GetChildren() do
		if not corner:IsA("GuiObject") then
			continue
		end
		corner.Visible = true

		if corner:IsA("ImageLabel") or corner:IsA("ImageButton") then
			local image = corner :: ImageLabel | ImageButton
			image.ImageTransparency = DangerCornersConfig.MinTransparency

			local tween = TweenService:Create(image, PULSE_TWEEN_INFO, { ImageTransparency = DangerCornersConfig.MaxTransparency })
			tween:Play()
			table.insert(activeTweens, tween)
		end
	end
end

local function HideCorners()
	StopPulse()

	if not cornersFolder then
		return
	end

	for _, corner in cornersFolder:GetChildren() do
		if corner:IsA("GuiObject") then
			corner.Visible = false
		end
	end
end

local function Apply()
	if isDanger then
		StartPulse()
	else
		HideCorners()
	end
end

-- exposed so other controllers (e.g. CarryEggsController) can drive the danger state
function DangerCornersController.ToggleDangerCorners(isInDanger: boolean)
	if isInDanger == isDanger then
		return
	end
	isDanger = isInDanger
	Apply()
end

-- Resolved off the main bootstrap thread: Init is called inline for every
-- controller, so waiting on replication here froze every other controller's Init
-- and Start behind it. ToggleDangerCorners stays callable throughout - isDanger is
-- kept either way and applied as soon as the folder lands.
function DangerCornersController.Init()
	task.spawn(function()
		local mainGui = UIRef.Main()
		cornersFolder = mainGui:WaitForChild("DangerCorners")

		Apply()
	end)
end

return DangerCornersController
